import Foundation

/// 원본 오디오 바이트(ReplayKit/ScreenCaptureKit가 주는 그대로)를 mono Float(-1...1)로 풉니다.
///
/// 이유: ReplayKit 앱 오디오는 기기에 따라 **빅엔디언 16비트** 등 표준이 아닌 형식으로 올 수 있어
/// (2026-12-04 실기기: 44.1 kHz · 2ch · "기타 형식"으로 표시됨) AVAudioConverter에 바로 넘기면
/// 소리가 사라지거나 깨질 수 있습니다. 형식 플래그를 직접 해석해 안전하게 변환합니다.
public enum RawPCMDecoder {
    public struct Format: Equatable, Sendable {
        public var channels: Int
        public var bitsPerChannel: Int
        public var isFloat: Bool
        public var isBigEndian: Bool
        public var isNonInterleaved: Bool
        public var isSignedInteger: Bool

        public init(channels: Int, bitsPerChannel: Int, isFloat: Bool, isBigEndian: Bool,
                    isNonInterleaved: Bool, isSignedInteger: Bool = true) {
            self.channels = channels
            self.bitsPerChannel = bitsPerChannel
            self.isFloat = isFloat
            self.isBigEndian = isBigEndian
            self.isNonInterleaved = isNonInterleaved
            self.isSignedInteger = isSignedInteger
        }

        public var bytesPerSample: Int { bitsPerChannel / 8 }

        public var summary: String {
            let kind = isFloat ? "Float\(bitsPerChannel)" : "Int\(bitsPerChannel)"
            return "\(channels)ch · \(kind) · \(isBigEndian ? "빅엔디언" : "리틀엔디언")\(isNonInterleaved ? " · 채널분리" : " · interleaved")"
        }
    }

    public enum Failure: Error, Equatable {
        case unsupported(String)
        case tooShort
    }

    /// - Returns: mono 샘플 (채널 평균), 원본 채널 중 최대 절대값(peak, 0...1)
    public static func decodeMono(_ bytes: UnsafeRawBufferPointer, frames: Int, format f: Format) throws -> (mono: [Float], peak: Float) {
        guard f.channels > 0, frames > 0 else { return ([], 0) }
        guard (f.isFloat && (f.bitsPerChannel == 32 || f.bitsPerChannel == 64))
                || (!f.isFloat && (f.bitsPerChannel == 16 || f.bitsPerChannel == 32)) else {
            throw Failure.unsupported(f.summary)
        }
        let bps = f.bytesPerSample
        guard bytes.count >= frames * f.channels * bps else { throw Failure.tooShort }

        func sample(_ index: Int) -> Float {
            let offset = index * bps
            switch (f.isFloat, f.bitsPerChannel) {
            case (true, 32):
                var raw = bytes.loadUnaligned(fromByteOffset: offset, as: UInt32.self)
                raw = f.isBigEndian ? UInt32(bigEndian: raw) : UInt32(littleEndian: raw)
                return Float(bitPattern: raw)
            case (true, _):
                var raw = bytes.loadUnaligned(fromByteOffset: offset, as: UInt64.self)
                raw = f.isBigEndian ? UInt64(bigEndian: raw) : UInt64(littleEndian: raw)
                return Float(Double(bitPattern: raw))
            case (false, 16):
                var raw = bytes.loadUnaligned(fromByteOffset: offset, as: UInt16.self)
                raw = f.isBigEndian ? UInt16(bigEndian: raw) : UInt16(littleEndian: raw)
                return Float(Int16(bitPattern: raw)) / 32768
            default:
                var raw = bytes.loadUnaligned(fromByteOffset: offset, as: UInt32.self)
                raw = f.isBigEndian ? UInt32(bigEndian: raw) : UInt32(littleEndian: raw)
                return Float(Int32(bitPattern: raw)) / 2_147_483_648
            }
        }

        var mono = [Float](repeating: 0, count: frames)
        var peak: Float = 0
        let scale = 1 / Float(f.channels)
        for i in 0..<frames {
            var sum: Float = 0
            for ch in 0..<f.channels {
                let index = f.isNonInterleaved ? ch * frames + i : i * f.channels + ch
                let s = sample(index)
                let a = abs(s)
                if a > peak { peak = a }
                sum += s
            }
            mono[i] = sum * scale
        }
        return (mono, peak)
    }
}
