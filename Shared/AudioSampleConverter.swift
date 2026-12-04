import AVFoundation
import CoreMedia
import CaptureCore

/// CMSampleBuffer(원본: 보통 44.1/48 kHz, 스테레오, Float 또는 Int16) →
/// 16 kHz · mono · Int16 PCM으로 변환합니다. 음성 인식 엔진 입력에 맞춘 형식입니다.
///
/// 변환 로직은 yuxino/osu (MIT) `native/ios/SampleHandler.swift`의
/// AVAudioConverter 사용 방식을 참고해 재작성했습니다. (REFERENCES.md 참고)
final class AudioSampleConverter {
    struct Output {
        let pcm16LE: Data
        let frames: Int
        let pts: Double
        let duration: Double
        let level: AudioLevel
    }

    enum Failure: Error {
        case noFormat, bufferAllocation, copyFailed(OSStatus), conversion(Error?)
    }

    let outputFormat = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16_000, channels: 1, interleaved: true)!
    private(set) var sourceFormat: AVAudioFormat?
    private var converter: AVAudioConverter?

    func convert(_ sampleBuffer: CMSampleBuffer) throws -> Output {
        guard let description = CMSampleBufferGetFormatDescription(sampleBuffer) else { throw Failure.noFormat }
        let format = AVAudioFormat(cmAudioFormatDescription: description)
        let frameCount = AVAudioFrameCount(CMSampleBufferGetNumSamples(sampleBuffer))
        guard frameCount > 0, let input = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else {
            throw Failure.bufferAllocation
        }
        input.frameLength = frameCount
        let status = CMSampleBufferCopyPCMDataIntoAudioBufferList(
            sampleBuffer, at: 0, frameCount: Int32(frameCount), into: input.mutableAudioBufferList)
        guard status == noErr else { throw Failure.copyFailed(status) }

        if sourceFormat != format {
            sourceFormat = format
            converter = AVAudioConverter(from: format, to: outputFormat)
        }
        let ratio = outputFormat.sampleRate / format.sampleRate
        guard let converter,
              let output = AVAudioPCMBuffer(pcmFormat: outputFormat,
                                            frameCapacity: AVAudioFrameCount(Double(frameCount) * ratio) + 32)
        else { throw Failure.bufferAllocation }

        var supplied = false
        var error: NSError?
        converter.convert(to: output, error: &error) { _, inputStatus in
            if supplied { inputStatus.pointee = .noDataNow; return nil }
            supplied = true
            inputStatus.pointee = .haveData
            return input
        }
        guard error == nil, output.frameLength > 0, let channel = output.int16ChannelData?[0] else {
            throw Failure.conversion(error)
        }
        let frames = Int(output.frameLength)
        let samples = UnsafeBufferPointer(start: channel, count: frames)
        let level = AudioLevelMeter.level(int16: samples)
        let data = Data(buffer: samples)

        let ptsTime = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        let pts = ptsTime.isValid ? ptsTime.seconds : 0
        let duration = Double(frameCount) / format.sampleRate
        return Output(pcm16LE: data, frames: frames, pts: pts, duration: duration, level: level)
    }

    var sourceSummary: String {
        guard let f = sourceFormat else { return "-" }
        let kind: String
        switch f.commonFormat {
        case .pcmFormatFloat32: kind = "Float32"
        case .pcmFormatInt16: kind = "Int16"
        case .pcmFormatInt32: kind = "Int32"
        case .pcmFormatFloat64: kind = "Float64"
        default: kind = "기타"
        }
        return "\(Int(f.sampleRate)) Hz · \(f.channelCount)ch · \(kind)\(f.isInterleaved ? " · interleaved" : "")"
    }
}
