import Foundation

/// Broadcast Extension(별도 프로세스) → 메인 앱 사이의 로컬(127.0.0.1) 전송 형식.
///
/// 프레임 = [1바이트 종류][4바이트 길이(빅엔디언)][본문]
/// - hello: 앱이 먼저 보내는 인증 키. 확장은 올바른 키를 받기 전에는 아무것도 보내지 않습니다.
/// - stats: CaptureStats JSON
/// - audio: [8바이트 PTS(Double, 빅엔디언 비트패턴)] + 16 kHz mono Int16 리틀엔디언 PCM
///
/// 설계 참고: yuxino/osu (MIT)의 loopback TCP 방식. Osu는 JSON+base64를 쓰지만 여기서는
/// 메모리/CPU 절약을 위해 바이너리 길이-접두 프레임을 사용합니다.
public enum LoopbackWire {
    public static let port: UInt16 = 49_517
    public static let maxPayload = 256 * 1024

    public enum Kind: UInt8, Sendable {
        case hello = 1
        case stats = 2
        case audio = 3
    }

    public struct Frame: Equatable, Sendable {
        public var kind: Kind
        public var payload: Data
        public init(kind: Kind, payload: Data) {
            self.kind = kind
            self.payload = payload
        }
    }

    public enum DecodeError: Error, Equatable {
        case unknownKind(UInt8)
        case payloadTooLarge(Int)
    }

    public static func encode(_ frame: Frame) -> Data {
        var out = Data(capacity: 5 + frame.payload.count)
        out.append(frame.kind.rawValue)
        var len = UInt32(frame.payload.count).bigEndian
        withUnsafeBytes(of: &len) { out.append(contentsOf: $0) }
        out.append(frame.payload)
        return out
    }

    public static func audioPayload(pts: Double, pcm16LE: Data) -> Data {
        var out = Data(capacity: 8 + pcm16LE.count)
        var bits = pts.bitPattern.bigEndian
        withUnsafeBytes(of: &bits) { out.append(contentsOf: $0) }
        out.append(pcm16LE)
        return out
    }

    public static func parseAudio(_ payload: Data) -> (pts: Double, pcm16LE: Data)? {
        guard payload.count >= 8 else { return nil }
        var bits: UInt64 = 0
        for b in payload.prefix(8) { bits = (bits << 8) | UInt64(b) }
        return (Double(bitPattern: bits), payload.dropFirst(8))
    }

    /// 스트림으로 들어오는 바이트를 프레임 단위로 잘라내는 디코더
    public struct Decoder: Sendable {
        private var buffer = Data()
        public init() {}

        public mutating func append(_ data: Data) throws -> [Frame] {
            buffer.append(data)
            var frames: [Frame] = []
            while buffer.count >= 5 {
                let start = buffer.startIndex
                let kindByte = buffer[start]
                guard let kind = Kind(rawValue: kindByte) else { throw DecodeError.unknownKind(kindByte) }
                var len = 0
                for i in 1...4 { len = (len << 8) | Int(buffer[start + i]) }
                guard len <= LoopbackWire.maxPayload else { throw DecodeError.payloadTooLarge(len) }
                guard buffer.count >= 5 + len else { break }
                let payload = Data(buffer[(start + 5)..<(start + 5 + len)])
                frames.append(Frame(kind: kind, payload: payload))
                buffer.removeSubrange(start..<(start + 5 + len))
            }
            return frames
        }
    }
}

/// 상한이 있는 PCM 대기열. 앱이 느리거나 백그라운드에서 멈춰도 메모리가 무한히 늘지 않도록
/// 가장 오래된 조각부터 버립니다(확장 메모리 한도 보호).
public struct BoundedChunkQueue: Sendable {
    public let maxBytes: Int
    public private(set) var bytes = 0
    public private(set) var dropped = 0
    private var chunks: [Data] = []

    public init(maxBytes: Int) { self.maxBytes = maxBytes }

    public var isEmpty: Bool { chunks.isEmpty }
    public var count: Int { chunks.count }

    public mutating func push(_ chunk: Data) {
        chunks.append(chunk)
        bytes += chunk.count
        while bytes > maxBytes, !chunks.isEmpty {
            bytes -= chunks.removeFirst().count
            dropped += 1
        }
    }

    public mutating func pop() -> Data? {
        guard !chunks.isEmpty else { return nil }
        let c = chunks.removeFirst()
        bytes -= c.count
        return c
    }

    public mutating func removeAll() {
        chunks.removeAll()
        bytes = 0
    }
}
