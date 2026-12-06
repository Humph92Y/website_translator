import XCTest
@testable import CaptureCore

final class AudioLevelMeterTests: XCTestCase {
    func testSilenceIsFloor() {
        let level = AudioLevelMeter.level(int16: [Int16](repeating: 0, count: 1600))
        XCTAssertEqual(level, .silent)
    }

    func testFullScaleSquareWaveIsNearZeroDBFS() {
        let samples: [Int16] = (0..<1600).map { $0 % 2 == 0 ? Int16.max : Int16.min }
        let level = AudioLevelMeter.level(int16: samples)
        XCTAssertEqual(level.peakDBFS, 0, accuracy: 0.01)
        XCTAssertEqual(level.rmsDBFS, 0, accuracy: 0.01)
    }

    func testHalfAmplitudeIsAboutMinus6DBFS() {
        let samples: [Int16] = (0..<1600).map { $0 % 2 == 0 ? 16384 : -16384 }
        let level = AudioLevelMeter.level(int16: samples)
        XCTAssertEqual(level.peakDBFS, -6.02, accuracy: 0.05)
    }

    func testPCMBytesMatchSamples() {
        let samples: [Int16] = [1000, -2000, 3000, -4000]
        let data = samples.withUnsafeBufferPointer { Data(buffer: $0) }
        XCTAssertEqual(AudioLevelMeter.level(pcm16LE: data), AudioLevelMeter.level(int16: samples))
    }
}

final class TimestampGapDetectorTests: XCTestCase {
    func testContinuousBuffersHaveNoGap() {
        var d = TimestampGapDetector()
        for i in 0..<100 { d.observe(pts: Double(i) * 0.02, duration: 0.02) }
        XCTAssertEqual(d.gapCount, 0)
        XCTAssertEqual(d.spanSeconds, 2.0, accuracy: 1e-9)
    }

    func testDetectsGapAndBackwardJump() {
        var d = TimestampGapDetector(gapThreshold: 0.25)
        d.observe(pts: 0, duration: 0.02)
        XCTAssertEqual(d.observe(pts: 1.02, duration: 0.02), 1.0, accuracy: 1e-9)
        d.observe(pts: 0.1, duration: 0.02) // 역행 (예: Seek)
        XCTAssertEqual(d.gapCount, 1)
        XCTAssertEqual(d.backwardJumps, 1)
        XCTAssertEqual(d.maxGapSeconds, 1.0, accuracy: 1e-9)
    }
}

final class LoopbackWireTests: XCTestCase {
    func testRoundTripAcrossArbitrarySplits() throws {
        let pcm = Data((0..<3200).map { UInt8($0 % 251) })
        let frames = [
            LoopbackWire.Frame(kind: .hello, payload: Data("key".utf8)),
            LoopbackWire.Frame(kind: .audio, payload: LoopbackWire.audioPayload(pts: 12.345, pcm16LE: pcm)),
            LoopbackWire.Frame(kind: .stats, payload: Data("{}".utf8)),
        ]
        let stream = frames.map(LoopbackWire.encode).reduce(Data(), +)
        var decoder = LoopbackWire.Decoder()
        var out: [LoopbackWire.Frame] = []
        var i = 0
        while i < stream.count { // 7바이트씩 잘라 넣어 네트워크 분할 수신을 흉내
            let end = min(i + 7, stream.count)
            out += try decoder.append(stream.subdata(in: i..<end))
            i = end
        }
        XCTAssertEqual(out, frames)
        let audio = try XCTUnwrap(LoopbackWire.parseAudio(out[1].payload))
        XCTAssertEqual(audio.pts, 12.345)
        XCTAssertEqual(Data(audio.pcm16LE), pcm)
    }

    func testRejectsUnknownKindAndHugePayload() {
        var d1 = LoopbackWire.Decoder()
        XCTAssertThrowsError(try d1.append(Data([99, 0, 0, 0, 0])))
        var d2 = LoopbackWire.Decoder()
        XCTAssertThrowsError(try d2.append(Data([3, 0x7f, 0xff, 0xff, 0xff])))
    }
}

final class BoundedChunkQueueTests: XCTestCase {
    func testDropsOldestWhenOverLimit() {
        var q = BoundedChunkQueue(maxBytes: 10)
        q.push(Data(count: 4)); q.push(Data(count: 4)); q.push(Data(count: 4))
        XCTAssertEqual(q.dropped, 1)
        XCTAssertEqual(q.bytes, 8)
        XCTAssertEqual(q.count, 2)
    }
}

final class CaptureStatsTests: XCTestCase {
    func testCodableRoundTripAndNonSilentFlag() throws {
        var s = CaptureStats(backend: .replayKitBroadcast, sessionID: "t", startedAt: Date(timeIntervalSince1970: 0))
        XCTAssertFalse(s.hasNonSilentAudio)
        s.record(level: AudioLevel(rmsDBFS: -30, peakDBFS: -12), frames: 1600, sampleRate: 16000)
        XCTAssertTrue(s.hasNonSilentAudio)
        XCTAssertEqual(s.convertedSeconds, 0.1, accuracy: 1e-9)
        let data = try JSONEncoder().encode(s)
        XCTAssertEqual(try JSONDecoder().decode(CaptureStats.self, from: data), s)
    }
}

final class SubtitleStyleTests: XCTestCase {
    func testDefaultsAndClamping() throws {
        var s = SubtitleStyle.default
        XCTAssertEqual(s.textColor, .white)
        XCTAssertEqual(s.position, .bottom)
        s.fontSize = 100; s.backgroundOpacity = -1; s.maxLines = 5
        XCTAssertEqual(s.fontSize, SubtitleStyle.fontRange.upperBound)
        XCTAssertEqual(s.backgroundOpacity, 0)
        XCTAssertEqual(s.maxLines, 4)
        let data = try JSONEncoder().encode(s)
        XCTAssertEqual(try JSONDecoder().decode(SubtitleStyle.self, from: data), s)
    }

    func testDecodesOlderSavedStyleWithoutNewKeys() throws {
        let old = #"{"fontSize":30,"textColor":{"r":1,"g":1,"b":0,"a":1},"backgroundColor":{"r":0,"g":0,"b":0,"a":1},"backgroundOpacity":0.5,"position":"top","maxLines":2}"#
        let s = try JSONDecoder().decode(SubtitleStyle.self, from: Data(old.utf8))
        XCTAssertEqual(s.fontSize, 30)
        XCTAssertEqual(s.position, .top)
        XCTAssertEqual(s.alignment, SubtitleStyle.liveCaptions.alignment)
    }
}

final class RawPCMDecoderTests: XCTestCase {
    private func bytes16(_ values: [Int16], bigEndian: Bool) -> [UInt8] {
        values.flatMap { v -> [UInt8] in
            let u = UInt16(bitPattern: v)
            return bigEndian ? [UInt8(u >> 8), UInt8(u & 0xff)] : [UInt8(u & 0xff), UInt8(u >> 8)]
        }
    }

    func testBigEndianInt16StereoInterleaved() throws {
        // L=16384(0.5), R=-16384(-0.5) → mono 0, peak 0.5
        let raw = bytes16([16384, -16384, 16384, 16384], bigEndian: true)
        let f = RawPCMDecoder.Format(channels: 2, bitsPerChannel: 16, isFloat: false, isBigEndian: true, isNonInterleaved: false)
        let out = try raw.withUnsafeBytes { try RawPCMDecoder.decodeMono($0, frames: 2, format: f) }
        XCTAssertEqual(out.mono[0], 0, accuracy: 1e-6)
        XCTAssertEqual(out.mono[1], 0.5, accuracy: 1e-6)
        XCTAssertEqual(out.peak, 0.5, accuracy: 1e-6)
    }

    func testReadingBigEndianAsLittleEndianWouldBeWrong() throws {
        let raw = bytes16([16384], bigEndian: true)
        let le = RawPCMDecoder.Format(channels: 1, bitsPerChannel: 16, isFloat: false, isBigEndian: false, isNonInterleaved: false)
        let out = try raw.withUnsafeBytes { try RawPCMDecoder.decodeMono($0, frames: 1, format: le) }
        XCTAssertNotEqual(out.mono[0], 0.5, accuracy: 1e-3) // 0x4000을 0x0040으로 잘못 읽음 → 거의 무음
    }

    func testFloat32NonInterleaved() throws {
        let values: [Float] = [0.25, 0.75, -0.25, 0.25] // L: 0.25, 0.75 / R: -0.25, 0.25
        let raw = values.flatMap { v -> [UInt8] in withUnsafeBytes(of: v.bitPattern.littleEndian) { Array($0) } }
        let f = RawPCMDecoder.Format(channels: 2, bitsPerChannel: 32, isFloat: true, isBigEndian: false, isNonInterleaved: true)
        let out = try raw.withUnsafeBytes { try RawPCMDecoder.decodeMono($0, frames: 2, format: f) }
        XCTAssertEqual(out.mono, [0, 0.5])
        XCTAssertEqual(out.peak, 0.75)
    }
}
