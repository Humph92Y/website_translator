import SwiftUI

@main
struct LiveSubtitleApp: App {
    @StateObject private var speech: SpeechEngine
    @StateObject private var model: CaptureDashboardModel
    @StateObject private var translation: TranslationEngine
    @StateObject private var pip: SubtitlePiPController
    @StateObject private var settings: SubtitleSettings
    @StateObject private var launcher: BroadcastLauncher
    @StateObject private var session: LiveSession
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let speech = SpeechEngine()
        let model = CaptureDashboardModel(feeder: speech.feeder)
        let translation = TranslationEngine()
        let pip = SubtitlePiPController()
        let settings = SubtitleSettings()
        let launcher = BroadcastLauncher()

        // 음성 인식 → 번역 (확정 문장 + 말하는 중 미리 번역)
        speech.onFinal = { [weak translation] text in translation?.enqueue(text) }
        speech.onVolatile = { [weak translation] text in translation?.preview(text) }
        // 번역 자막 → 자막 창, 자막 설정 → 자막 창 모양
        pip.apply(style: settings.style)
        pip.apply(shape: settings.shape)
        settings.onChange = { [weak pip] style in pip?.apply(style: style) }
        settings.onShapeChange = { [weak pip] shape in pip?.apply(shape: shape) }
        translation.onSubtitle = { [weak pip] lines in pip?.update(lines: lines) }

        _speech = StateObject(wrappedValue: speech)
        _model = StateObject(wrappedValue: model)
        _translation = StateObject(wrappedValue: translation)
        _pip = StateObject(wrappedValue: pip)
        _settings = StateObject(wrappedValue: settings)
        _launcher = StateObject(wrappedValue: launcher)
        _session = StateObject(wrappedValue: LiveSession(speech: speech, translation: translation, capture: model,
                                                         pip: pip, launcher: launcher))
    }

    @AppStorage(AppLanguage.storageKey) private var appLanguage = AppLanguage.system.rawValue

    var body: some Scene {
        WindowGroup {
            TabView {
                LiveView()
                    .tabItem { Label(L("자막"), systemImage: "captions.bubble.fill") }
                ReportView()
                    .tabItem { Label(L("리포트"), systemImage: "chart.bar.doc.horizontal") }
            }
            .tint(Theme.brandColor)
            // 앱 언어를 바꾸면 화면 전체를 새 언어로 다시 그림
            .id(appLanguage)
            .environment(\.locale, Locale(identifier: AppLanguage.effectiveCode))
            .environmentObject(model)
            .environmentObject(speech)
            .environmentObject(translation)
            .environmentObject(pip)
            .environmentObject(settings)
            .environmentObject(launcher)
            .environmentObject(session)
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    model.appBecameActive()
                    session.appBecameActive()
                }
            }
            .onAppear { model.appBecameActive() }
        }
    }
}
