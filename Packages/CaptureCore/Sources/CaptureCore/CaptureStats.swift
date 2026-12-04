import Foundation

/// Phase 1 PoC의 핵심 측정값. 확장(Extension) 또는 앱 내부 캡처가 주기적으로 갱신하고,
/// 앱 화면에 그대로 표시합니다. 음성/자막 내용은 포함하지 않습니다(개인정보 보호).
public struct CaptureStats: Codable, Equatable, Sendable {
    public enum Backend: String, Codable, Sendable {
        case replayKitBroadcast   // iOS 26: ReplayKit Broadcast Upload Extension
        case screenCaptureKit     // iOS 27+: 앱 내부 ScreenCaptureKit
    }

    public var backend: Backend
    public var sessionID: String
    public var startedAt: Date
    public var updatedAt: Date

    // 수신한 버퍼 개수
    public var appAudioBuffers = 0           // 다른 앱(Safari 등)의 내부 오디오
    public var micAudioBuffersIgnored = 0    // 마이크 버퍼: 처리하지 않고 즉시 폐기
    public var videoBuffersIgnored = 0       // 화면 영상 버퍼: 처리하지 않고 즉시 폐기

    // 원본 오디오 형식
    public var sourceSampleRate: Double = 0
    public var sourceChannels = 0
    public var sourceFormatSummary = ""

    // 변환 결과 (16 kHz, mono, Int16)
    public var convertedFrames = 0
    public var convertedSeconds: Double = 0
    public var conversionFailures = 0

    // 음량
    public var lastLevel = AudioLevel.silent
    public var maxPeakDBFS = AudioLevel.silenceFloor
    public var silentBuffers = 0
    /// 변환 전 원본 오디오의 최대 Peak — 원본이 무음인지, 변환 과정 문제인지 구분
    public var sourceMaxPeakDBFS = AudioLevel.silenceFloor
    /// 원본 기준 받은 오디오 길이(초)
    public var sourceSeconds: Double = 0

    // 타임스탬프
    public var firstPTS: Double?
    public var lastPTS: Double?
    public var gapCount = 0
    public var maxGapSeconds: Double = 0
    public var backwardJumps = 0

    // 전송 / 자원
    public var droppedChunks = 0
    public var memoryFootprintMB: Double = 0
    public var peakMemoryFootprintMB: Double = 0

    public init(backend: Backend, sessionID: String = UUID().uuidString, startedAt: Date = Date()) {
        self.backend = backend
        self.sessionID = sessionID
        self.startedAt = startedAt
        self.updatedAt = startedAt
    }

    /// 영상 속 대사·음악 수준의 소리를 받은 적이 있는가 = "실제 소리가 캡처되었다"는 증거
    /// (2026-12-04 실기기에서 최대 -56 dBFS의 거의 무음이 '감지'로 표시된 문제 → 기준을 -40 dBFS로 상향)
    public var hasNonSilentAudio: Bool { maxPeakDBFS > AudioLevelMeter.audibleThresholdDBFS }

    public mutating func record(sourcePeakDBFS: Double, sourceDuration: Double) {
        sourceMaxPeakDBFS = max(sourceMaxPeakDBFS, sourcePeakDBFS)
        sourceSeconds += sourceDuration
    }

    public mutating func record(level: AudioLevel, frames: Int, sampleRate: Double) {
        lastLevel = level
        maxPeakDBFS = max(maxPeakDBFS, level.peakDBFS)
        if level.rmsDBFS < AudioLevelMeter.silenceThresholdDBFS { silentBuffers += 1 }
        convertedFrames += frames
        if sampleRate > 0 { convertedSeconds += Double(frames) / sampleRate }
    }

    public mutating func apply(_ gaps: TimestampGapDetector) {
        firstPTS = gaps.firstPTS
        lastPTS = gaps.lastPTS
        gapCount = gaps.gapCount
        maxGapSeconds = gaps.maxGapSeconds
        backwardJumps = gaps.backwardJumps
    }

    public mutating func record(memoryMB: Double) {
        memoryFootprintMB = memoryMB
        peakMemoryFootprintMB = max(peakMemoryFootprintMB, memoryMB)
    }
}
