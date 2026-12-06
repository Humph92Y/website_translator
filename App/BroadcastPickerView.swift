import ReplayKit
import SwiftUI
import UIKit

/// 시스템 방송 선택 화면(ReplayKit)을 여는 도우미.
/// iOS는 방송 시작을 반드시 사용자가 시스템 화면에서 직접 누르게 합니다(보안).
/// 우리 앱의 "시작" 버튼을 누르면 이 화면을 대신 열어 주고, 사용자는 '방송 시작'만 누르면 됩니다.
/// iOS 27에서 deprecated(대체: ScreenCaptureKit의 SCContentSharingPicker)지만 계속 동작한다고 알려져 있습니다.
@MainActor
final class BroadcastLauncher: ObservableObject {
    let picker: RPSystemBroadcastPickerView = {
        let view = RPSystemBroadcastPickerView(frame: CGRect(x: 0, y: 0, width: 44, height: 44))
        view.preferredExtension = (Bundle.main.bundleIdentifier ?? "") + ".BroadcastExtension"
        view.showsMicrophoneButton = false // 마이크는 사용하지 않음
        return view
    }()

    /// 방송 시작/중지 시스템 화면을 엽니다.
    private var lastPresentedAt = Date.distantPast
    func present() {
        // 짧은 시간에 여러 번 열면 시스템 방송 화면이 겹칠 수 있어 2초 안의 중복 요청은 무시
        guard Date().timeIntervalSince(lastPresentedAt) > 2 else { return }
        lastPresentedAt = Date()
        for case let button as UIButton in picker.subviews {
            button.sendActions(for: .touchUpInside)
            return
        }
    }
}

/// 화면에 보이지 않게(아주 작게) 붙여 두는 방송 선택 버튼. 화면에 붙어 있어야 시스템 화면을 열 수 있습니다.
struct BroadcastPickerHost: UIViewRepresentable {
    let launcher: BroadcastLauncher

    func makeUIView(context: Context) -> UIView {
        let host = UIView(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
        host.alpha = 0.011
        host.isUserInteractionEnabled = false
        host.addSubview(launcher.picker)
        return host
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}
