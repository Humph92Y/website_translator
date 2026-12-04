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

    /// 글자 정렬: 왼쪽(실시간 자막처럼 문장이 위로 밀려 올라감) / 가운데(영화 자막)
    public enum Alignment: String, Codable, CaseIterable, Sendable {
        case leading, center
    }

    /// 글자 크기 (pt). 범위를 벗어나면 clamp.
    public var fontSize: Double { didSet { fontSize = Self.clampFont(fontSize) } }
    public var textColor: RGBA
    public var backgroundColor: RGBA
    /// 배경 불투명도 0(투명) ~ 1(불투명)
    public var backgroundOpacity: Double { didSet { backgroundOpacity = min(1, max(0, backgroundOpacity)) } }
    public var position: Position
    /// 최대 줄 수 (1~3)
    public var maxLines: Int { didSet { maxLines = Self.clampLines(maxLines) } }
    public var alignment: Alignment

    public static let fontRange: ClosedRange<Double> = 14...48

    public init(fontSize: Double = 22, textColor: RGBA = .white, backgroundColor: RGBA = .black,
                backgroundOpacity: Double = 0.6, position: Position = .bottom, maxLines: Int = 2,
                alignment: Alignment = .center) {
        self.fontSize = Self.clampFont(fontSize)
        self.textColor = textColor
        self.backgroundColor = backgroundColor
        self.backgroundOpacity = min(1, max(0, backgroundOpacity))
        self.position = position
        self.maxLines = Self.clampLines(maxLines)
        self.alignment = alignment
    }

    /// 예전 버전에서 저장한 설정(새 항목 없음)도 읽을 수 있게 직접 해석
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let base = SubtitleStyle.liveCaptions
        self.init(fontSize: try c.decodeIfPresent(Double.self, forKey: .fontSize) ?? base.fontSize,
                  textColor: try c.decodeIfPresent(RGBA.self, forKey: .textColor) ?? base.textColor,
                  backgroundColor: try c.decodeIfPresent(RGBA.self, forKey: .backgroundColor) ?? base.backgroundColor,
                  backgroundOpacity: try c.decodeIfPresent(Double.self, forKey: .backgroundOpacity) ?? base.backgroundOpacity,
                  position: try c.decodeIfPresent(Position.self, forKey: .position) ?? base.position,
                  maxLines: try c.decodeIfPresent(Int.self, forKey: .maxLines) ?? base.maxLines,
                  alignment: try c.decodeIfPresent(Alignment.self, forKey: .alignment) ?? base.alignment)
    }

    /// Apple 실시간 자막 느낌: 어두운 회색 배경, 흰 글씨, 왼쪽 정렬, 최대 3줄 (기본값)
    public static let liveCaptions = SubtitleStyle(fontSize: 20, textColor: .white, backgroundColor: RGBA(0.11, 0.11, 0.12),
                                                   backgroundOpacity: 0.95, position: .bottom, maxLines: 3, alignment: .leading)
    /// 영화 자막: 검은 배경, 흰 글씨, 가운데 정렬, 최대 2줄
    public static let movie = SubtitleStyle(fontSize: 22, textColor: .white, backgroundColor: .black,
                                            backgroundOpacity: 1, position: .bottom, maxLines: 2, alignment: .center)
    /// 잘 보이는 노란 글씨
    public static let highContrast = SubtitleStyle(fontSize: 24, textColor: .yellow, backgroundColor: .black,
                                                   backgroundOpacity: 1, position: .bottom, maxLines: 2, alignment: .center)

    public static let `default` = liveCaptions

    private static func clampLines(_ v: Int) -> Int { min(3, max(1, v)) }
    private static func clampFont(_ v: Double) -> Double { min(fontRange.upperBound, max(fontRange.lowerBound, v)) }
}
