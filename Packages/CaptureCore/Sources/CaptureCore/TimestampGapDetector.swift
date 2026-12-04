import Foundation

/// 오디오 버퍼의 표시 시각(PTS)을 추적해 끊김(gap)과 역행을 감지합니다.
/// 예: 영상을 일시정지하거나 Seek하면 ReplayKit이 무음을 보내거나 시간이 건너뛸 수 있습니다.
public struct TimestampGapDetector: Sendable {
    public private(set) var firstPTS: Double?
    public private(set) var lastPTS: Double?
    public private(set) var expectedNextPTS: Double?
    public private(set) var gapCount = 0
    public private(set) var maxGapSeconds: Double = 0
    public private(set) var backwardJumps = 0

    /// 이 값(초)보다 큰 공백을 gap으로 간주
    public let gapThreshold: Double

    public init(gapThreshold: Double = 0.25) {
        self.gapThreshold = gapThreshold
    }

    /// - Parameters:
    ///   - pts: 버퍼 시작 시각(초)
    ///   - duration: 버퍼 길이(초)
    /// - Returns: 이번 버퍼 직전에 발생한 공백(초). 공백이 없으면 0.
    @discardableResult
    public mutating func observe(pts: Double, duration: Double) -> Double {
        defer {
            lastPTS = pts
            expectedNextPTS = pts + duration
            if firstPTS == nil { firstPTS = pts }
        }
        guard let expected = expectedNextPTS else { return 0 }
        let delta = pts - expected
        if delta < -gapThreshold {
            backwardJumps += 1
            return 0
        }
        if delta > gapThreshold {
            gapCount += 1
            maxGapSeconds = max(maxGapSeconds, delta)
            return delta
        }
        return 0
    }

    public var spanSeconds: Double {
        guard let f = firstPTS, let e = expectedNextPTS else { return 0 }
        return e - f
    }
}
