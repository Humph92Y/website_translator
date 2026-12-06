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
    /// 세로 화면 자막 창의 최대 줄 수 (1~4). 많을수록 창이 세로로 커짐
    public var maxLines: Int { didSet { maxLines = Self.clampLines(maxLines) } }
    public var alignment: Alignment
    /// 가로 화면 자막 창의 줄 수 (1~3)
    public var landscapeLines: Int { didSet { landscapeLines = Self.clampLandscapeLines(landscapeLines) } }
    /// 가로 화면 자막 창의 가로:세로 비율 (4~10, 너무 납작한 창은 시스템 PiP에 부담이 될 수 있어 제한). 클수록 넓고 얇은 띠
    public var landscapeAspect: Double { didSet { landscapeAspect = Self.clampAspect(landscapeAspect) } }

    public static let fontRange: ClosedRange<Double> = 14...48
    public static let linesRange: ClosedRange<Int> = 1...4
    public static let landscapeLinesRange: ClosedRange<Int> = 1...3
    public static let aspectRange: ClosedRange<Double> = 4...10

    public init(fontSize: Double = 22, textColor: RGBA = .white, backgroundColor: RGBA = .black,
                backgroundOpacity: Double = 0.6, position: Position = .bottom, maxLines: Int = 2,
                alignment: Alignment = .center, landscapeLines: Int = 1, landscapeAspect: Double = 8) {
        self.fontSize = Self.clampFont(fontSize)
        self.textColor = textColor
        self.backgroundColor = backgroundColor
        self.backgroundOpacity = min(1, max(0, backgroundOpacity))
        self.position = position
        self.maxLines = Self.clampLines(maxLines)
        self.alignment = alignment
        self.landscapeLines = Self.clampLandscapeLines(landscapeLines)
        self.landscapeAspect = Self.clampAspect(landscapeAspect)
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
                  alignment: try c.decodeIfPresent(Alignment.self, forKey: .alignment) ?? base.alignment,
                  landscapeLines: try c.decodeIfPresent(Int.self, forKey: .landscapeLines) ?? base.landscapeLines,
                  landscapeAspect: try c.decodeIfPresent(Double.self, forKey: .landscapeAspect) ?? base.landscapeAspect)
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

    /// 창 크기 항목(줄 수·비율)은 빼고 겉모양(색·글자·정렬)만 같은지 — 프리셋 체크 표시용
    public func sameLook(as other: SubtitleStyle) -> Bool {
        var a = self, b = other
        a.maxLines = 1; b.maxLines = 1
        a.landscapeLines = 1; b.landscapeLines = 1
        a.landscapeAspect = 8; b.landscapeAspect = 8
        return a == b
    }

    /// 겉모양은 프리셋으로 바꾸고, 사용자가 맞춘 창 크기(줄 수·비율)는 유지
    public func applyingLook(of preset: SubtitleStyle) -> SubtitleStyle {
        var out = preset
        out.maxLines = maxLines
        out.landscapeLines = landscapeLines
        out.landscapeAspect = landscapeAspect
        return out
    }

    private static func clampLines(_ v: Int) -> Int { min(linesRange.upperBound, max(linesRange.lowerBound, v)) }
    private static func clampLandscapeLines(_ v: Int) -> Int { min(landscapeLinesRange.upperBound, max(landscapeLinesRange.lowerBound, v)) }
    private static func clampAspect(_ v: Double) -> Double { min(aspectRange.upperBound, max(aspectRange.lowerBound, v)) }
    private static func clampFont(_ v: Double) -> Double { min(fontRange.upperBound, max(fontRange.lowerBound, v)) }
}
