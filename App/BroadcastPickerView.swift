import SwiftUI
import ReplayKit

/// 시스템 방송 선택 버튼(ReplayKit). 누르면 iOS가 "방송 시작" 화면을 띄웁니다.
/// iOS 27에서 deprecated(대체: ScreenCaptureKit의 SCContentSharingPicker)지만 계속 동작한다고 알려져 있습니다.
struct BroadcastPickerView: UIViewRepresentable {
    func makeUIView(context: Context) -> RPSystemBroadcastPickerView {
        let view = RPSystemBroadcastPickerView(frame: CGRect(x: 0, y: 0, width: 60, height: 60))
        view.preferredExtension = (Bundle.main.bundleIdentifier ?? "") + ".BroadcastExtension"
        view.showsMicrophoneButton = false // 마이크는 사용하지 않음
        return view
    }

    func updateUIView(_ uiView: RPSystemBroadcastPickerView, context: Context) {}
}
