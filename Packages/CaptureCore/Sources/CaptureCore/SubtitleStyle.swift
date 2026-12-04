import Foundation

/// 사용자가 고르는 자막 모양 설정 (Phase 4에서 PiP 자막 창 그리기에 사용).
/// UI 프레임워크에 의존하지 않도록 색은 RGBA 값으로 저장합니다.
public struct SubtitleStyle: Codable, Equatable, Sendable {
    public struct RGBA: Codable, Equatable, Sendable {
        public var r: Double, g: Double, b: Double, a: Double
        public init(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) {
            self.r = r; self.g = g; self.b = b; self.a = a
        }
        public static let white = RGBA(1, 1, 1)
        public static let black = RGBA(0, 0, 0)
        public static let yellow = RGBA(1, 0.92, 0.23)
        public static let cyan = RGBA(0.4, 0.9, 1)
        public static let green = RGBA(0.5, 1, 0.5)
    }

    public enum Position: String, Codable, CaseIterable, Sendable {
        case bottom, middle, top
    }

    /// 글자 크기 (pt). 범위를 벗어나면 clamp.
    public var fontSize: Double { didSet { fontSize = Self.clampFont(fontSize) } }
    public var textColor: RGBA
    public var backgroundColor: RGBA
    /// 배경 불투명도 0(투명) ~ 1(불투명)
    public var backgroundOpacity: Double { didSet { backgroundOpacity = min(1, max(0, backgroundOpacity)) } }
    public var position: Position
    /// 최대 줄 수 (1~2)
    public var maxLines: Int { didSet { maxLines = min(2, max(1, maxLines)) } }

    public static let fontRange: ClosedRange<Double> = 14...48

    public init(fontSize: Double = 22, textColor: RGBA = .white, backgroundColor: RGBA = .black,
                backgroundOpacity: Double = 0.6, position: Position = .bottom, maxLines: Int = 2) {
        self.fontSize = Self.clampFont(fontSize)
        self.textColor = textColor
        self.backgroundColor = backgroundColor
        self.backgroundOpacity = min(1, max(0, backgroundOpacity))
        self.position = position
        self.maxLines = min(2, max(1, maxLines))
    }

    /// 기본값: 영화 자막처럼 흰 글씨 + 검은 반투명 배경, 하단 중앙, 최대 2줄
    public static let `default` = SubtitleStyle()

    private static func clampFont(_ v: Double) -> Double { min(fontRange.upperBound, max(fontRange.lowerBound, v)) }
}
