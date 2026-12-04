import Foundation
import SwiftUI
import CaptureCore

/// 소리 캡처 상태. 두 가지 캡처 경로 중 하나에서 들어온 통계를 표시합니다.
@MainActor
final class CaptureDashboardModel: ObservableObject {
    @Published var stats: CaptureStats?
    @Published var statusLines: [String] = []
    /// 앱이 직접 받은 PCM으로 다시 계산한 음량 — 전송된 데이터가 손상되지 않았는지 교차 확인용
    @Published var hostReceivedSeconds: Double = 0
    @Published var hostLastLevel: AudioLevel = .silent
    @Published var sckRunning = false
    /// 소리 캡처(방송 확장)가 연결돼 있는지
    @Published private(set) var captureConnected = false

    private let receiver = LoopbackReceiver()
    private var sckSource: AnyObject?

    var isScreenCaptureKitAvailable: Bool {
        if #available(iOS 27.0, *) { return true }
        return false
    }

    private let feeder: AnalyzerFeeder
    /// 오디오 조각마다(초당 수십 번) 화면을 갱신하면 배터리를 쓰므로, 모아서 0.5초마다 한 번만 반영
    private let meter = HostAudioMeter()
    private var meterTimer: Timer?

    init(feeder: AnalyzerFeeder) {
        self.feeder = feeder
        receiver.onStats = { [weak self] s in Task { @MainActor in self?.stats = s } }
        receiver.onAudio = { [meter, feeder] _, pcm in
            feeder.append(pcm16LE: pcm)   // 음성 인식기로 전달 (인식 중일 때만 사용됨)
            meter.add(pcm)
        }
        receiver.onState = { [weak self] s in Task { @MainActor in self?.log(s) } }
        meterTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.flushMeter() }
        }
        receiver.onConnected = { [weak self] on in Task { @MainActor in self?.captureConnected = on } }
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
        source.onAudio = { [meter, feeder] _, pcm in
            feeder.append(pcm16LE: pcm)
            meter.add(pcm)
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

    private func flushMeter() {
        guard let (seconds, level) = meter.drain() else { return }
        hostReceivedSeconds += seconds
        hostLastLevel = level
    }

    func resetCounters() {
        stats = nil
        hostReceivedSeconds = 0
        hostLastLevel = .silent
        statusLines.removeAll()
    }

    /// 시작 과정 시간 기록 (리포트 탭 로그에 표시, 느린 단계 찾기용)
    func note(_ s: String) { log(s) }

    private func log(_ s: String) {
        let time = Date().formatted(date: .omitted, time: .standard)
        statusLines.insert("\(time)  \(s)", at: 0)
        if statusLines.count > 30 { statusLines.removeLast() }
    }
}

/// 오디오 스레드에서 받은 양과 마지막 음량을 모아 두는 작은 상자 (잠금으로 보호)
final class HostAudioMeter: @unchecked Sendable {
    private let lock = NSLock()
    private var seconds: Double = 0
    private var level: AudioLevel?

    func add(_ pcm: Data) {
        let s = Double(pcm.count / 2) / 16_000
        let l = AudioLevelMeter.level(pcm16LE: pcm)
        lock.lock(); seconds += s; level = l; lock.unlock()
    }

    func drain() -> (Double, AudioLevel)? {
        lock.lock(); defer { lock.unlock() }
        guard let level, seconds > 0 else { return nil }
        let out = (seconds, level)
        seconds = 0
        return out
    }
}
