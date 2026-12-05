import CaptureCore
import Foundation

/// 자막 모양 설정을 기기 안(UserDefaults)에만 저장합니다. 외부로 보내지 않습니다.
@MainActor
final class SubtitleSettings: ObservableObject {
    private static let key = "subtitleStyle.v1"

    @Published var style: SubtitleStyle {
        didSet {
            if let data = try? JSONEncoder().encode(style) { UserDefaults.standard.set(data, forKey: Self.key) }
            onChange?(style)
        }
    }
    var onChange: ((SubtitleStyle) -> Void)?

    @Published var shape: SubtitleWindowShape {
        didSet {
            UserDefaults.standard.set(shape.rawValue, forKey: Self.shapeKey)
            onShapeChange?(shape)
        }
    }
    var onShapeChange: ((SubtitleWindowShape) -> Void)?
    private static let shapeKey = "subtitleWindowShape.v1"

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode(SubtitleStyle.self, from: data) {
            style = saved
        } else {
            style = .default
        }
        shape = SubtitleWindowShape(rawValue: UserDefaults.standard.string(forKey: Self.shapeKey) ?? "") ?? .auto
    }

    func reset() { style = .default; shape = .auto }
}
