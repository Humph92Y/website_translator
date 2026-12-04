import SwiftUI

@main
struct LiveSubtitleApp: App {
    @StateObject private var speech: SpeechEngine
    @StateObject private var model: CaptureDashboardModel
    @StateObject private var translation: TranslationEngine
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let speech = SpeechEngine()
        _speech = StateObject(wrappedValue: speech)
        _model = StateObject(wrappedValue: CaptureDashboardModel(feeder: speech.feeder))
        let translation = TranslationEngine()
        _translation = StateObject(wrappedValue: translation)
        speech.onFinal = { [weak translation] text in translation?.enqueue(text) }
    }

    var body: some Scene {
        WindowGroup {
            CaptureDashboardView()
                .environmentObject(model)
                .environmentObject(speech)
                .environmentObject(translation)
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { model.appBecameActive() }
                }
                .onAppear { model.appBecameActive() }
        }
    }
}
