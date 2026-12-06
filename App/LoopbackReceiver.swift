import Foundation
import Network
import CaptureCore

/// 메인 앱 쪽: 127.0.0.1 로컬 포트에서 Broadcast Extension의 연결을 기다립니다.
/// 외부 네트워크와는 무관하며, 기기 밖으로 어떤 데이터도 나가지 않습니다.
final class LoopbackReceiver {
    var onStats: ((CaptureStats) -> Void)?
    /// (PTS, 16 kHz mono Int16 PCM) — Phase 2에서 음성 인식기로 연결할 지점
    var onAudio: ((Double, Data) -> Void)?
    var onState: ((String) -> Void)?
    /// 방송 확장 연결/끊김 (자동 시작 흐름에서 사용)
    var onConnected: ((Bool) -> Void)?

    private let queue = DispatchQueue(label: "livesubtitle.receiver")
    private var listener: NWListener?
    private var peer: NWConnection?
    private var decoder = LoopbackWire.Decoder()

    func start() {
        queue.async { self.bind() }
    }

    func stop() {
        queue.async {
            self.peer?.cancel(); self.peer = nil
            self.listener?.cancel(); self.listener = nil
        }
    }

    private func bind() {
        // 앱이 뒤에 있는 동안 iOS가 소켓을 정리하면 수신 대기가 조용히 죽어 있을 수 있음 → 정상(ready)이 아니면 새로 염
        if let existing = listener {
            if case .ready = existing.state { return }
            existing.cancel()
            listener = nil
        }
        do {
            let parameters = NWParameters.tcp
            parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1",
                                                         port: NWEndpoint.Port(rawValue: LoopbackWire.port)!)
            parameters.allowLocalEndpointReuse = true
            let l = try NWListener(using: parameters)
            listener = l
            l.stateUpdateHandler = { [weak self, weak l] state in
                guard let self, let l, self.listener === l else { return }
                switch state {
                case .ready: self.report("수신 대기 중 (127.0.0.1:\(LoopbackWire.port))")
                case .waiting(let error), .failed(let error):
                    self.report("수신 대기 실패: \(error.localizedDescription) — 1초 후 재시도")
                    self.listener = nil
                    self.queue.asyncAfter(deadline: .now() + 1) { self.bind() }
                default: break
                }
            }
            l.newConnectionHandler = { [weak self] c in self?.accept(c) }
            l.start(queue: queue)
        } catch {
            report("수신 대기 생성 실패: \(error.localizedDescription)")
        }
    }

    private func accept(_ c: NWConnection) {
        peer?.cancel()
        peer = c
        decoder = LoopbackWire.Decoder()
        c.stateUpdateHandler = { [weak self, weak c] state in
            guard let self, let c, self.peer === c else { return }
            switch state {
            case .ready:
                self.report("방송 확장 연결됨"); self.onConnected?(true)
                let hello = LoopbackWire.Frame(kind: .hello, payload: Data(WireKey.value.utf8))
                c.send(content: LoopbackWire.encode(hello), completion: .idempotent)
                self.read(c)
            case .failed, .cancelled:
                self.peer = nil
                self.report("방송 확장 연결 끊김"); self.onConnected?(false)
            default: break
            }
        }
        c.start(queue: queue)
    }

    private func read(_ c: NWConnection) {
        c.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self, weak c] data, _, complete, error in
            guard let self, let c, self.peer === c else { return }
            if let data, !data.isEmpty {
                do {
                    for frame in try self.decoder.append(data) {
                        switch frame.kind {
                        case .stats:
                            if let s = try? JSONDecoder().decode(CaptureStats.self, from: frame.payload) { self.onStats?(s) }
                        case .audio:
                            if let a = LoopbackWire.parseAudio(frame.payload) { self.onAudio?(a.pts, Data(a.pcm16LE)) }
                        case .hello:
                            break
                        }
                    }
                } catch {
                    self.report("잘못된 데이터 수신 — 연결 종료")
                    c.cancel(); self.peer = nil; return
                }
            }
            if complete || error != nil { c.cancel(); self.peer = nil; self.report("방송 확장 연결 끊김"); self.onConnected?(false) }
            else { self.read(c) }
        }
    }

    private func report(_ s: String) { onState?(s) }
}
