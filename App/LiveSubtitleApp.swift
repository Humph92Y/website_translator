import SwiftUI

@main
struct LiveSubtitleApp: App {
    @StateObject private var speech: SpeechEngine
    @StateObject private var model: CaptureDashboardModel
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let speech = SpeechEngine()
        _speech = StateObject(wrappedValue: speech)
        _model = StateObject(wrappedValue: CaptureDashboardModel(feeder: speech.feeder))
    }

    var body: some Scene {
        WindowGroup {
            CaptureDashboardView()
                .environmentObject(model)
                .environmentObject(speech)
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { model.appBecameActive() }
                }
                .onAppear { model.appBecameActive() }
        }
    }
}
