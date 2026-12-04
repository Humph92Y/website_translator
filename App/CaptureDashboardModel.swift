import Foundation
import SwiftUI
import CaptureCore

/// Phase 1 화면의 상태. 두 가지 캡처 경로 중 하나에서 들어온 통계를 표시합니다.
@MainActor
final class CaptureDashboardModel: ObservableObject {
    @Published var stats: CaptureStats?
    @Published var statusLines: [String] = []
    /// 앱이 직접 받은 PCM으로 다시 계산한 음량 — 전송된 데이터가 손상되지 않았는지 교차 확인용
    @Published var hostReceivedSeconds: Double = 0
    @Published var hostLastLevel: AudioLevel = .silent
    @Published var sckRunning = false

    private let receiver = LoopbackReceiver()
    private var sckSource: AnyObject?

    var isScreenCaptureKitAvailable: Bool {
        if #available(iOS 27.0, *) { return true }
        return false
    }

    private let feeder: AnalyzerFeeder

    init(feeder: AnalyzerFeeder) {
        self.feeder = feeder
        receiver.onStats = { [weak self] s in Task { @MainActor in self?.stats = s } }
        receiver.onAudio = { [weak self, feeder] _, pcm in
            feeder.append(pcm16LE: pcm)   // Phase 2: 음성 인식기로 전달 (인식 중일 때만 사용됨)
            let level = AudioLevelMeter.level(pcm16LE: pcm)
            let seconds = Double(pcm.count / 2) / 16_000
            Task { @MainActor in
                self?.hostReceivedSeconds += seconds
                self?.hostLastLevel = level
            }
        }
        receiver.onState = { [weak self] s in Task { @MainActor in self?.log(s) } }
    }

    func appBecameActive() {
        receiver.start() // 백그라운드에서 소켓이 정리됐을 수 있으므로 활성화될 때마다 재확인
    }

    func startScreenCaptureKit() {
        #if canImport(ScreenCaptureKit)
        guard #available(iOS 27.0, *) else { return }
        let source = (sckSource as? ScreenCaptureKitAudioSource) ?? ScreenCaptureKitAudioSource()
        source.onStats = { [weak self] s in Task { @MainActor in self?.stats = s } }
        source.onState = { [weak self] s in Task { @MainActor in self?.log(s) } }
        source.onAudio = { [weak self, feeder] _, pcm in
            feeder.append(pcm16LE: pcm)
            let seconds = Double(pcm.count / 2) / 16_000
            let level = AudioLevelMeter.level(pcm16LE: pcm)
            Task { @MainActor in
                self?.hostReceivedSeconds += seconds
                self?.hostLastLevel = level
            }
        }
        sckSource = source
        source.presentPicker()
        sckRunning = true
        #endif
    }

    func stopScreenCaptureKit() {
        #if canImport(ScreenCaptureKit)
        if #available(iOS 27.0, *), let source = sckSource as? ScreenCaptureKitAudioSource { source.stop() }
        #endif
        sckRunning = false
    }

    func resetCounters() {
        stats = nil
        hostReceivedSeconds = 0
        hostLastLevel = .silent
        statusLines.removeAll()
    }

    private func log(_ s: String) {
        let time = Date().formatted(date: .omitted, time: .standard)
        statusLines.insert("\(time)  \(s)", at: 0)
        if statusLines.count > 30 { statusLines.removeLast() }
    }
}
