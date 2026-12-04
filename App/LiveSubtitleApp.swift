import SwiftUI

@main
struct LiveSubtitleApp: App {
    @StateObject private var speech: SpeechEngine
    @StateObject private var model: CaptureDashboardModel
    @StateObject private var translation: TranslationEngine
    @StateObject private var pip: SubtitlePiPController
    @StateObject private var settings: SubtitleSettings
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let speech = SpeechEngine()
        _speech = StateObject(wrappedValue: speech)
        _model = StateObject(wrappedValue: CaptureDashboardModel(feeder: speech.feeder))
        let translation = TranslationEngine()
        _translation = StateObject(wrappedValue: translation)
        speech.onFinal = { [weak translation] text in translation?.enqueue(text) }
        speech.onVolatile = { [weak translation] text in translation?.preview(text) }

        // Phase 4: 번역 자막 → PiP 자막 창, 자막 설정 → PiP 모양
        let pip = SubtitlePiPController()
        let settings = SubtitleSettings()
        _pip = StateObject(wrappedValue: pip)
        _settings = StateObject(wrappedValue: settings)
        pip.apply(style: settings.style)
        settings.onChange = { [weak pip] style in pip?.apply(style: style) }
        translation.onSubtitle = { [weak pip] text in pip?.update(text: text) }
    }

    var body: some Scene {
        WindowGroup {
            CaptureDashboardView()
                .environmentObject(model)
                .environmentObject(speech)
                .environmentObject(translation)
                .environmentObject(pip)
                .environmentObject(settings)
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { model.appBecameActive() }
                }
                .onAppear { model.appBecameActive() }
        }
    }
}
