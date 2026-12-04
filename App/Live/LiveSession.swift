import Combine
import Foundation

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
            case .idle: return "준비됨"
            case .preparing: return "준비 중…"
            case .needsLanguagePack: return "번역 언어 팩을 받아 주세요"
            case .waitingForCapture: return "'방송 시작'을 눌러 주세요"
            case .live: return "자막 켜짐"
            case .failed: return "시작하지 못했어요"
            }
        }

        var detail: String {
            switch self {
            case .idle: return "영상 언어와 자막 언어를 고르고 시작을 누르세요."
            case .preparing: return "음성 인식과 번역을 준비하고 있어요."
            case .needsLanguagePack: return "처음 한 번만 받으면 이후에는 인터넷 없이 동작해요."
            case .waitingForCapture: return "열린 화면에서 'LiveSub'가 선택된 상태로 '방송 시작'을 누르세요."
            case .live: return "Safari로 가서 영상을 재생하세요. 자막 창은 끌어서 옮길 수 있어요."
            case .failed(let message): return message
            }
        }
    }

    @Published private(set) var state: State = .idle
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
            state = .failed("영상 언어와 자막 언어가 같아요. 자막 언어를 바꿔 주세요.")
            return
        default:
            state = .failed("이 언어 조합은 기기 번역에서 지원하지 않아요.")
            return
        }
        // 2) 음성 인식
        await speech.start()
        guard speech.running else {
            state = .failed(speech.status.replacingOccurrences(of: "오류: ", with: ""))
            return
        }
        // 3) 소리 캡처
        capture.appBecameActive()
        translation.clear()
        if capture.captureConnected || capture.sckRunning {
            goLive()
        } else {
            state = .waitingForCapture
            if capture.isScreenCaptureKitAvailable {
                capture.startScreenCaptureKit()   // iOS 27+: 앱 안에서 바로 캡처
                goLive()
            } else {
                launcher.present()                // iOS 26: 시스템 방송 화면
            }
        }
    }

    func stop() {
        let wasCapturing = capture.captureConnected
        speech.stop()
        pip.stop()
        translation.clear()
        if capture.sckRunning { capture.stopScreenCaptureKit() }
        state = .idle
        // 방송은 iOS 정책상 사용자가 시스템 화면에서 직접 멈춰야 함 → 그 화면을 대신 열어 줌
        if wasCapturing { launcher.present() }
    }

    /// 언어 팩 다운로드가 끝나면 이어서 자동 시작
    func languagePackFinished() {
        guard state == .needsLanguagePack else { return }
        Task { await start() }
    }

    private func captureChanged(_ connected: Bool) {
        if connected, state == .waitingForCapture { goLive() }
        if !connected, state == .live, !capture.sckRunning {
            // 사용자가 제어 센터 등에서 방송을 멈춘 경우
            speech.stop()
            pip.stop()
            state = .idle
        }
    }

    private func goLive() {
        state = .live
        // 방송 시작 화면이 닫힐 시간을 조금 준 뒤 자막 창을 띄움
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            guard let self, self.state == .live else { return }
            self.pip.start()
        }
    }
}
