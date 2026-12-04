import AVFoundation
import Speech

/// 캡처 스레드(백그라운드)에서 들어오는 16 kHz mono Int16 PCM을 SpeechAnalyzer 입력 스트림으로 넘깁니다.
/// 메인 스레드를 거치지 않도록 잠금(lock)으로 보호되는 독립 객체입니다.
final class AnalyzerFeeder: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: AsyncStream<AnalyzerInput>.Continuation?
    private var converter: AVAudioConverter?
    private var analyzerFormat: AVAudioFormat?
    private var fedFrames: Int64 = 0
    private let sourceFormat = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16_000, channels: 1, interleaved: false)!

    /// 지금까지 분석기에 넣은 오디오 길이(초) — 인식 지연 계산 기준
    var fedSeconds: Double {
        lock.lock(); defer { lock.unlock() }
        return Double(fedFrames) / 16_000
    }

    var pcmFormat: AVAudioFormat { sourceFormat }

    func attach(_ continuation: AsyncStream<AnalyzerInput>.Continuation, analyzerFormat: AVAudioFormat) {
        lock.lock(); defer { lock.unlock() }
        self.continuation = continuation
        self.analyzerFormat = analyzerFormat
        self.converter = analyzerFormat == sourceFormat ? nil : AVAudioConverter(from: sourceFormat, to: analyzerFormat)
        fedFrames = 0
    }

    func detach() {
        lock.lock(); defer { lock.unlock() }
        continuation?.finish()
        continuation = nil
        converter = nil
        analyzerFormat = nil
    }

    func append(pcm16LE data: Data) {
        lock.lock(); defer { lock.unlock() }
        guard let continuation, let analyzerFormat else { return }
        let frames = data.count / 2
        guard frames > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: sourceFormat, frameCapacity: AVAudioFrameCount(frames)),
              let dest = buffer.int16ChannelData?[0] else { return }
        buffer.frameLength = AVAudioFrameCount(frames)
        data.withUnsafeBytes { raw in
            if let base = raw.baseAddress { memcpy(dest, base, frames * 2) }
        }
        let start = CMTime(value: fedFrames, timescale: 16_000)
        fedFrames += Int64(frames)

        if let converter {
            let capacity = AVAudioFrameCount(Double(frames) * analyzerFormat.sampleRate / 16_000) + 32
            guard let out = AVAudioPCMBuffer(pcmFormat: analyzerFormat, frameCapacity: capacity) else { return }
            var supplied = false
            var error: NSError?
            converter.convert(to: out, error: &error) { _, status in
                if supplied { status.pointee = .noDataNow; return nil }
                supplied = true; status.pointee = .haveData; return buffer
            }
            guard error == nil, out.frameLength > 0 else { return }
            continuation.yield(AnalyzerInput(buffer: out, bufferStartTime: start))
        } else {
            continuation.yield(AnalyzerInput(buffer: buffer, bufferStartTime: start))
        }
    }
}
