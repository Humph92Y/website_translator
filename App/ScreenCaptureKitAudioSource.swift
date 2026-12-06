#if canImport(ScreenCaptureKit)
import ScreenCaptureKit
import CaptureCore

/// iOS 27+ 경로: 앱 프로세스 안에서 ScreenCaptureKit으로 기기 전체 화면의 "오디오"만 받습니다.
///
/// Apple 문서(ScreenCaptureKit 개요): "ScreenCaptureKit replaces ReplayKit for screen streaming
/// and mirroring. A broadcast extension is no longer necessary."
/// → 별도 확장 프로세스가 없으므로 50 MB 메모리 제한·프로세스 간 통신 문제가 사라질 수 있습니다.
///
/// ⚠️ 실기기 미검증 항목:
///  - iOS에서 전체 화면(full display) 캡처 시 `.audio` 출력에 Safari 등 다른 앱의 소리가 실제로 포함되는지
///  - 영상(.screen) 출력을 추가하지 않아도 스트림이 정상 동작하는지
///  - 백그라운드 모드 `screen-capture`가 무료(개인) 개발자 계정에서도 허용되는지
@available(iOS 27.0, *)
final class ScreenCaptureKitAudioSource: NSObject, SCStreamOutput, SCStreamDelegate, SCContentSharingPickerObserver {
    var onStats: ((CaptureStats) -> Void)?
    var onAudio: ((Double, Data) -> Void)?
    var onState: ((String) -> Void)?

    private let sampleQueue = DispatchQueue(label: "livesubtitle.sck.audio")
    private let converter = AudioSampleConverter()
    private var gaps = TimestampGapDetector()
    private var stats = CaptureStats(backend: .screenCaptureKit)
    private var stream: SCStream?
    private var timer: DispatchSourceTimer?
    private let picker = SCContentSharingPicker.shared

    func presentPicker() {
        var config = SCContentSharingPickerConfiguration()
        config.showsMicrophoneControl = false   // 마이크는 사용하지 않음
        picker.defaultConfiguration = config
        picker.add(self)
        picker.isActive = true
        picker.present()                        // 전체 화면(다른 앱 포함) 캡처 선택
    }

    func stop() {
        let s = stream
        stream = nil
        timer?.cancel(); timer = nil
        Task { try? await s?.stopCapture() }
        picker.isActive = false
        picker.remove(self)
        onState?("ScreenCaptureKit 중지됨")
    }

    // MARK: SCContentSharingPickerObserver

    func contentSharingPicker(_ picker: SCContentSharingPicker, didUpdateWith filter: SCContentFilter, for stream: SCStream?) {
        start(with: filter)
    }

    func contentSharingPicker(_ picker: SCContentSharingPicker, didCancelFor stream: SCStream?) {
        onState?("사용자가 화면 공유 선택을 취소함")
    }

    func contentSharingPickerStartDidFailWithError(_ error: any Error) {
        onState?("화면 공유 선택 실패: \(error.localizedDescription)")
    }

    // MARK: Stream

    private func start(with filter: SCContentFilter) {
        if let old = stream { Task { try? await old.stopCapture() } }
        let config = SCStreamConfiguration()
        config.capturesAudio = true
        config.excludesCurrentProcessAudio = true   // 우리 앱 자신의 소리는 제외
        config.sampleRate = 48_000
        config.channelCount = 2
        let s = SCStream(filter: filter, configuration: config, delegate: self)
        do {
            // 오디오 출력만 등록합니다. 화면(.screen) 출력은 등록하지 않으므로 영상 프레임을 받지 않습니다.
            try s.addStreamOutput(self, type: .audio, sampleHandlerQueue: sampleQueue)
        } catch {
            onState?("오디오 출력 등록 실패: \(error.localizedDescription)")
            return
        }
        stream = s
        sampleQueue.async {
            self.stats = CaptureStats(backend: .screenCaptureKit)
            self.gaps = TimestampGapDetector()
        }
        startTimer()
        Task {
            do {
                try await s.startCapture()
                self.onState?("ScreenCaptureKit 캡처 시작됨")
            } catch {
                self.onState?("캡처 시작 실패: \(error.localizedDescription)")
            }
        }
    }

    private func startTimer() {
        timer?.cancel()
        let t = DispatchSource.makeTimerSource(queue: sampleQueue)
        t.schedule(deadline: .now() + 0.5, repeating: .milliseconds(500))
        t.setEventHandler { [weak self] in
            guard let self else { return }
            self.stats.apply(self.gaps)
            self.stats.record(memoryMB: MemoryFootprint.currentMB())
            self.stats.updatedAt = Date()
            self.onStats?(self.stats)
        }
        t.resume()
        timer = t
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        switch type {
        case .audio: break
        case .screen: stats.videoBuffersIgnored += 1; return
        case .microphone: stats.micAudioBuffersIgnored += 1; return
        @unknown default: return
        }
        stats.appAudioBuffers += 1
        do {
            let out = try converter.convert(sampleBuffer)
            stats.sourceFormatSummary = converter.sourceSummary
            stats.sourceSampleRate = converter.sourceSampleRate
            stats.sourceChannels = converter.sourceChannels
            gaps.observe(pts: out.pts, duration: out.duration)
            stats.record(level: out.level, frames: out.frames, sampleRate: 16_000)
            stats.record(sourcePeakDBFS: out.sourcePeakDBFS, sourceDuration: out.duration)
            onAudio?(out.pts, out.pcm16LE)
        } catch {
            stats.conversionFailures += 1
        }
    }

    func stream(_ stream: SCStream, didStopWithError error: any Error) {
        onState?("캡처가 중단됨: \(error.localizedDescription)")
    }
}
#endif
