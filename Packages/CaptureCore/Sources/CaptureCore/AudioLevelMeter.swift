import Foundation

/// 16-bit PCM 샘플의 음량(RMS, Peak)을 dBFS 단위로 계산합니다.
/// dBFS: 0 dBFS = 최대 음량, 값이 작을수록(음수) 조용함. 완전 무음은 `silenceFloor`로 표시.
public struct AudioLevel: Codable, Equatable, Sendable {
    public var rmsDBFS: Double
    public var peakDBFS: Double

    public init(rmsDBFS: Double, peakDBFS: Double) {
        self.rmsDBFS = rmsDBFS
        self.peakDBFS = peakDBFS
    }

    public static let silenceFloor: Double = -120
    public static let silent = AudioLevel(rmsDBFS: silenceFloor, peakDBFS: silenceFloor)
}

public enum AudioLevelMeter {
    /// 이 값보다 RMS가 낮으면 "무음 버퍼"로 집계합니다. (-60 dBFS ≈ 매우 작은 배경 소음)
    public static let silenceThresholdDBFS: Double = -60
    /// 이 값보다 Peak가 크면 "들리는 소리"로 판정 (영상 대사는 보통 -30 ~ -6 dBFS)
    public static let audibleThresholdDBFS: Double = -40

    public static func level(int16 samples: UnsafeBufferPointer<Int16>) -> AudioLevel {
        guard !samples.isEmpty else { return .silent }
        var sumSquares: Double = 0
        var peak: Int32 = 0
        for s in samples {
            let v = Int32(s)
            let a = v < 0 ? -v : v
            if a > peak { peak = a }
            let d = Double(v)
            sumSquares += d * d
        }
        let rms = (sumSquares / Double(samples.count)).squareRoot() / 32768.0
        let peakLinear = Double(peak) / 32768.0
        return AudioLevel(rmsDBFS: toDBFS(rms), peakDBFS: toDBFS(peakLinear))
    }

    public static func level(int16 samples: [Int16]) -> AudioLevel {
        samples.withUnsafeBufferPointer { level(int16: $0) }
    }

    /// 리틀엔디언 Int16 PCM 바이트에서 직접 계산 (전송된 데이터 검증용)
    public static func level(pcm16LE data: Data) -> AudioLevel {
        let count = data.count / 2
        guard count > 0 else { return .silent }
        var samples = [Int16](repeating: 0, count: count)
        _ = samples.withUnsafeMutableBytes { data.copyBytes(to: $0, count: count * 2) }
        if Int16(littleEndian: 1) != 1 { // 빅엔디언 기기 대비 (iOS는 리틀엔디언)
            samples = samples.map { Int16(littleEndian: $0) }
        }
        return level(int16: samples)
    }

    public static func toDBFS(_ linear: Double) -> Double {
        guard linear > 0 else { return AudioLevel.silenceFloor }
        return max(AudioLevel.silenceFloor, 20 * log10(linear))
    }
}
