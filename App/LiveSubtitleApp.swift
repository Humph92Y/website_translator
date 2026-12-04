import SwiftUI

@main
struct LiveSubtitleApp: App {
    @StateObject private var model = CaptureDashboardModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            CaptureDashboardView()
                .environmentObject(model)
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { model.appBecameActive() }
                }
                .onAppear { model.appBecameActive() }
        }
    }
}
