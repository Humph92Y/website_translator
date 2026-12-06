import AVFoundation
import CoreMedia
import CaptureCore

/// CMSampleBuffer(원본: 보통 44.1/48 kHz, 스테레오, 형식은 기기마다 다름) →
/// 16 kHz · mono · Int16 PCM으로 변환합니다. 음성 인식 엔진 입력에 맞춘 형식입니다.
///
/// 1) 원본 바이트를 형식 플래그(엔디언, 정수/실수, 채널 배치)대로 직접 풀어 mono Float로 만들고
///    (RawPCMDecoder — 빅엔디언 ReplayKit 오디오 대응)
/// 2) AVAudioConverter로 16 kHz Int16으로 리샘플링합니다.
/// 변환 구조는 yuxino/osu (MIT) `native/ios/SampleHandler.swift`를 참고했습니다.
final class AudioSampleConverter {
    struct Output {
        let pcm16LE: Data
        let frames: Int
        let pts: Double
        let duration: Double
        let level: AudioLevel        // 변환 후(16 kHz mono) 음량
        let sourcePeakDBFS: Double   // 변환 전 원본 음량 — 변환 문제와 원본 무음을 구분
    }

    enum Failure: Error {
        case noFormat, noData, copyFailed(OSStatus), unsupported(String), conversion(Error?)
    }

    let outputFormat = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16_000, channels: 1, interleaved: true)!
    private(set) var sourceSampleRate: Double = 0
    private(set) var sourceChannels = 0
    private(set) var sourceSummary = "-"
    private var monoFormat: AVAudioFormat?
    private var converter: AVAudioConverter?

    func convert(_ sampleBuffer: CMSampleBuffer) throws -> Output {
        guard let description = CMSampleBufferGetFormatDescription(sampleBuffer),
              let asbdPointer = CMAudioFormatDescriptionGetStreamBasicDescription(description) else { throw Failure.noFormat }
        let asbd = asbdPointer.pointee
        let flags = asbd.mFormatFlags
        let format = RawPCMDecoder.Format(
            channels: Int(asbd.mChannelsPerFrame),
            bitsPerChannel: Int(asbd.mBitsPerChannel),
            isFloat: flags & kAudioFormatFlagIsFloat != 0,
            isBigEndian: flags & kAudioFormatFlagIsBigEndian != 0,
            isNonInterleaved: flags & kAudioFormatFlagIsNonInterleaved != 0,
            isSignedInteger: flags & kAudioFormatFlagIsSignedInteger != 0)
        guard asbd.mFormatID == kAudioFormatLinearPCM else { throw Failure.unsupported("formatID \(asbd.mFormatID)") }

        let frames = CMSampleBufferGetNumSamples(sampleBuffer)
        guard frames > 0, let block = CMSampleBufferGetDataBuffer(sampleBuffer) else { throw Failure.noData }
        let length = CMBlockBufferGetDataLength(block)
        var raw = [UInt8](repeating: 0, count: length)
        let status = raw.withUnsafeMutableBytes { CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: length, destination: $0.baseAddress!) }
        guard status == kCMBlockBufferNoErr else { throw Failure.copyFailed(status) }

        let decoded: (mono: [Float], peak: Float)
        do {
            decoded = try raw.withUnsafeBytes { try RawPCMDecoder.decodeMono($0, frames: frames, format: format) }
        } catch {
            throw Failure.unsupported(format.summary)
        }

        let rate = asbd.mSampleRate
        if rate != sourceSampleRate || monoFormat == nil {
            sourceSampleRate = rate
            monoFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate, channels: 1, interleaved: false)
            converter = monoFormat.flatMap { AVAudioConverter(from: $0, to: outputFormat) }
        }
        sourceChannels = format.channels
        sourceSummary = "\(Int(rate)) Hz · \(format.summary)"

        guard let monoFormat, let converter,
              let input = AVAudioPCMBuffer(pcmFormat: monoFormat, frameCapacity: AVAudioFrameCount(frames)),
              let output = AVAudioPCMBuffer(pcmFormat: outputFormat,
                                            frameCapacity: AVAudioFrameCount(Double(frames) * 16_000 / rate) + 32),
              let dest = input.floatChannelData?[0]
        else { throw Failure.conversion(nil) }
        input.frameLength = AVAudioFrameCount(frames)
        decoded.mono.withUnsafeBufferPointer { dest.update(from: $0.baseAddress!, count: frames) }

        var supplied = false
        var error: NSError?
        converter.convert(to: output, error: &error) { _, inputStatus in
            if supplied { inputStatus.pointee = .noDataNow; return nil }
            supplied = true
            inputStatus.pointee = .haveData
            return input
        }
        guard error == nil, let channel = output.int16ChannelData?[0] else { throw Failure.conversion(error) }
        let outFrames = Int(output.frameLength)
        let samples = UnsafeBufferPointer(start: channel, count: outFrames)

        let ptsTime = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        return Output(pcm16LE: Data(buffer: samples),
                      frames: outFrames,
                      pts: ptsTime.isValid ? ptsTime.seconds : 0,
                      duration: Double(frames) / rate,
                      level: AudioLevelMeter.level(int16: samples),
                      sourcePeakDBFS: AudioLevelMeter.toDBFS(Double(decoded.peak)))
    }
}
