import Combine
import Foundation
import Speech
import UIKit

/// "시작" 버튼 하나로 전체 흐름을 자동 진행합니다.
/// 1) 번역 언어 팩 확인 → 2) 음성 인식 준비 → 3) 소리 캡처(방송) 시작 화면 열기 → 4) 연결되면 자막 창(PiP) 켜기
@MainActor
final class LiveSession: ObservableObject {
    enum State: Equatable {
        case idle
        case preparing
        case needsLanguagePack
        case waitingForCapture
        case live
        case failed(String)

        var title: String {
            switch self {
            case .idle: return L("준비됨")
            case .preparing: return L("준비 중…")
            case .needsLanguagePack: return L("번역 언어 팩을 받아 주세요")
            case .waitingForCapture: return L("기다리는 중…")
            case .live: return L("실행 중")
            case .failed: return L("시작하지 못했어요")
            }
        }

        var detail: String {
            switch self {
            case .idle: return L("영상 언어와 자막 언어를 고르고 시작을 누르세요.")
            case .preparing: return L("음성 인식과 번역을 준비하고 있어요.")
            case .needsLanguagePack: return L("처음 한 번만 받으면 이후에는 인터넷 없이 동작해요.")
            case .waitingForCapture: return L("열린 화면에서 'LiveSub'가 선택된 상태로 '방송 시작'을 누르면 소리 캡처가 시작돼요.")
            case .live: return L("Safari로 가서 영상을 재생하세요. 자막 창은 끌어서 옮길 수 있어요.")
            case .failed(let message): return message
            }
        }
    }

    @Published private(set) var state: State = .idle {
        // 시작을 누른 뒤(기다리는 중·실행 중)에만 "앱을 나가면 자막 창 자동 표시" 허용
        didSet { pip.setAutoStart(state == .waitingForCapture || state == .live) }
    }
    /// 소리 캡처 연결을 오래 기다리는 중인지 (도움말·다시 열기 버튼 표시용)
    @Published private(set) var captureSlow = false
    private var slowTimer: DispatchWorkItem?
    var isActive: Bool { state == .preparing || state == .waitingForCapture || state == .live }

    let speech: SpeechEngine
    let translation: TranslationEngine
    let capture: CaptureDashboardModel
    let pip: SubtitlePiPController
    let launcher: BroadcastLauncher
    private var cancellables = Set<AnyCancellable>()

    init(speech: SpeechEngine, translation: TranslationEngine, capture: CaptureDashboardModel,
         pip: SubtitlePiPController, launcher: BroadcastLauncher) {
        self.speech = speech
        self.translation = translation
        self.capture = capture
        self.pip = pip
        self.launcher = launcher

        capture.$captureConnected
            .removeDuplicates()
            .sink { [weak self] connected in self?.captureChanged(connected) }
            .store(in: &cancellables)
    }

    func toggle() {
        if isActive { stop() } else { Task { await start() } }
    }

    func start() async {
        state = .preparing
        // 1) 번역 언어 팩
        await translation.refresh(speechLocale: speech.language.rawValue)
        switch translation.pack {
        case .installed: break
        case .needsDownload:
            translation.requestDownload()
            state = .needsLanguagePack
            return
        case .sameLanguage:
            state = .failed(L("영상 언어와 자막 언어가 같아요. 자막 언어를 바꿔 주세요."))
            return
        default:
            state = .failed(L("이 언어 조합은 기기 번역에서 지원하지 않아요."))
            return
        }
        // 2)+3) 음성 인식 준비와 소리 캡처(방송) 화면을 동시에 진행.
        //  예전에는 음성 인식 준비가 끝난 뒤에야 방송 화면을 열어서 몇 초가 그냥 지나갔음.
        //  권한을 아직 묻지 않은 첫 실행만 기존 순서(권한 창과 방송 화면이 겹치지 않게).
        capture.appBecameActive()
        translation.clear()
        startedAt = Date()
        capture.note(L("시작 누름"))
        let permissionReady = SFSpeechRecognizer.authorizationStatus() == .authorized
        if permissionReady && !capture.captureConnected {
            openCapture()
        }
        await speech.start()
        capture.note("음성 인식 준비 완료 (+\(elapsed()))")
        // 준비하는 사이 사용자가 중단을 눌렀으면 여기서 멈춤
        guard state == .preparing || state == .waitingForCapture else { speech.stop(); return }
        guard speech.running else {
            state = .failed(speech.status.replacingOccurrences(of: L("오류: "), with: ""))
            return
        }
        if capture.captureConnected {
            goLive()
        } else if state != .waitingForCapture {
            openCapture()
        }
    }

    private var startedAt: Date?
    private func elapsed() -> String {
        guard let startedAt else { return "-" }
        return String(format: L("%.1f초"), Date().timeIntervalSince(startedAt))
    }

    /// 실기기에서 검증된 ReplayKit 방송 경로를 사용 (iOS 27에서도 동작 확인).
    /// ScreenCaptureKit 경로는 실기기 검증 전이라 자동 시작에는 쓰지 않음.
    private func openCapture() {
        state = .waitingForCapture
        launcher.present()
        capture.note("방송 화면 열림 (+\(elapsed()))")
        scheduleSlowHint()
    }

    /// 방송 시작 화면을 다시 엽니다 (사용자가 닫았거나 못 본 경우)
    func reopenCapturePicker() {
        launcher.present()
        scheduleSlowHint()
    }

    private func scheduleSlowHint() {
        captureSlow = false
        slowTimer?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.state == .waitingForCapture else { return }
            self.captureSlow = true
        }
        slowTimer = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 12, execute: work)
    }

    func stop() {
        slowTimer?.cancel(); captureSlow = false
        let wasCapturing = capture.captureConnected
        speech.stop()
        pip.stop()
        translation.clear()
        if capture.sckRunning { capture.stopScreenCaptureKit() }
        state = .idle
        // 방송은 iOS 정책상 사용자가 시스템 화면에서 직접 멈춰야 함 → 그 화면을 대신 열어 줌
        if wasCapturing { launcher.present() }
    }

    /// 앱으로 돌아올 때마다: 언어 팩을 기다리던 중이면 설치됐는지 다시 확인하고, 됐으면 이어서 시작
    /// (다운로드 중에 앱을 나가면 완료 알림을 못 받아 "언어 팩 필요"에 멈춰 있던 문제 대응)
    func appBecameActive() {
        guard state == .needsLanguagePack else { return }
        Task {
            await translation.refresh(speechLocale: speech.language.rawValue)
            if translation.pack == .installed, state == .needsLanguagePack { await start() }
        }
    }

    /// 언어 팩 다운로드가 끝나면 이어서 자동 시작
    func languagePackFinished() {
        guard state == .needsLanguagePack else { return }
        Task { await start() }
    }

    private func captureChanged(_ connected: Bool) {
        if connected { capture.note("소리 캡처 연결됨 (+\(elapsed()))") }
        if connected, state == .waitingForCapture, speech.running { goLive() }
        if !connected, state == .live, !capture.sckRunning {
            // 사용자가 제어 센터 등에서 방송을 멈춘 경우
            speech.stop()
                pip.stop()
            state = .idle
        }
    }

    private func goLive() {
        slowTimer?.cancel(); captureSlow = false
        state = .live
        // 방송 시작 화면이 닫힐 시간을 조금 준 뒤 자막 창을 띄움
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            guard let self, self.state == .live else { return }
            // 앱이 화면 앞에 있을 때만 직접 띄움. 뒤에 있으면 자동 시작 설정이 대신 띄움
            if UIApplication.shared.applicationState == .active { self.pip.start() }
        }
    }
}
