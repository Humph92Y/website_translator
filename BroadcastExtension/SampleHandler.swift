import ReplayKit
import Network
import CaptureCore

/// iOS 26용 경로: ReplayKit Broadcast Upload Extension.
///
/// 사용자가 제어센터/앱의 방송 버튼으로 "LiveSubtitle 오디오"를 선택하면 시스템이 이 확장을
/// 별도 프로세스로 실행하고, 화면 영상·앱 오디오·마이크 버퍼를 전달합니다.
///
/// Phase 1 목표: 앱 오디오(.audioApp)가 실제로 들어오는지 측정만 합니다.
/// - 영상(.video)과 마이크(.audioMic) 버퍼는 내용을 읽지 않고 개수만 세고 버립니다.
/// - 아무것도 디스크에 저장하지 않습니다.
/// - 메인 앱이 127.0.0.1 로컬 포트에서 기다리고 있으면 통계와 16 kHz PCM을 보냅니다.
///   앱이 백그라운드에서 멈춰 있어도 확장은 계속 측정하고, 앱이 돌아오면 재연결해 누적 통계를 보냅니다.
///
/// 구조 참고: yuxino/osu (MIT) — loopback TCP로 앱에 전달하는 방식, 앱 그룹 미사용.
final class SampleHandler: RPBroadcastSampleHandler {
    private let queue = DispatchQueue(label: "livesubtitle.broadcast")
    private let converter = AudioSampleConverter()
    private var gaps = TimestampGapDetector()
    private var stats = CaptureStats(backend: .replayKitBroadcast)
    private var pcmQueue = BoundedChunkQueue(maxBytes: 16_000 * 2 * 3) // 최대 약 3초 분량만 보관
    private var connection: NWConnection?
    private var authenticated = false
    private var sending = false
    private var decoder = LoopbackWire.Decoder()
    private var statsTimer: DispatchSourceTimer?
    private var reconnectPending = false
    private var finished = false
    /// 재연결 간격 (0.5초에서 시작해 최대 4초까지 늘림)
    private var retryDelay: TimeInterval = 0.5
    private var nextConnectAt = Date.distantPast
    /// 마지막으로 앱과 연결돼 있던 시각 — 앱이 꺼진 채 오래 지나면 방송을 스스로 멈춤
    private var lastAppContactAt = Date()
    private let appGoneTimeout: TimeInterval = 30

    // MARK: Broadcast lifecycle

    override func broadcastStarted(withSetupInfo setupInfo: [String: NSObject]?) {
        queue.async {
            self.stats = CaptureStats(backend: .replayKitBroadcast)
            self.lastAppContactAt = Date()
            self.connect()
            let timer = DispatchSource.makeTimerSource(queue: self.queue)
            timer.schedule(deadline: .now() + 0.5, repeating: .milliseconds(500))
            timer.setEventHandler { [weak self] in self?.tick() }
            timer.resume()
            self.statsTimer = timer
        }
    }

    override func broadcastPaused() {}
    override func broadcastResumed() {}

    override func broadcastFinished() {
        queue.sync {
            finished = true
            statsTimer?.cancel(); statsTimer = nil
            connection?.cancel(); connection = nil
            pcmQueue.removeAll()
        }
    }

    // MARK: Samples

    override func processSampleBuffer(_ sampleBuffer: CMSampleBuffer, with sampleBufferType: RPSampleBufferType) {
        switch sampleBufferType {
        case .video:
            queue.async { self.stats.videoBuffersIgnored += 1 }
            return
        case .audioMic:
            queue.async { self.stats.micAudioBuffersIgnored += 1 }
            return
        case .audioApp:
            break
        @unknown default:
            return
        }
        // ReplayKit은 이 메서드가 끝나면 버퍼를 회수하므로, 여기서 즉시 변환하고 작은 PCM만 남깁니다.
        let result: Result<AudioSampleConverter.Output, Error> = autoreleasepool {
            Result { try converter.convert(sampleBuffer) }
        }
        let summary = converter.sourceSummary
        let sourceRate = converter.sourceSampleRate
        let sourceChannels = converter.sourceChannels
        queue.async {
            guard !self.finished else { return }
            self.stats.appAudioBuffers += 1
            switch result {
            case .success(let out):
                self.stats.sourceFormatSummary = summary
                self.stats.sourceSampleRate = sourceRate
                self.stats.sourceChannels = sourceChannels
                self.gaps.observe(pts: out.pts, duration: out.duration)
                self.stats.record(level: out.level, frames: out.frames, sampleRate: 16_000)
                self.stats.record(sourcePeakDBFS: out.sourcePeakDBFS, sourceDuration: out.duration)
                if self.authenticated {
                    self.pcmQueue.push(LoopbackWire.audioPayload(pts: out.pts, pcm16LE: out.pcm16LE))
                    self.pump()
                }
            case .failure:
                self.stats.conversionFailures += 1
            }
        }
    }

    // MARK: Transport (extension → host app)

    private func tick() {
        stats.apply(gaps)
        stats.droppedChunks = pcmQueue.dropped
        stats.record(memoryMB: MemoryFootprint.currentMB())
        stats.updatedAt = Date()
        if authenticated { lastAppContactAt = Date(); retryDelay = 0.5 }
        // 앱이 강제 종료되는 등으로 30초 넘게 연결이 없으면 화면 녹화를 계속 붙잡지 않고 방송을 끝냄
        if Date().timeIntervalSince(lastAppContactAt) > appGoneTimeout {
            finished = true
            let error = NSError(domain: "LiveSub", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "LiveSub 앱과 연결이 끊겨 방송을 멈췄어요. / LiveSub stopped broadcasting because the app was closed.",
            ])
            finishBroadcastWithError(error)
            return
        }
        if connection == nil, Date() >= nextConnectAt { connect() }
        guard authenticated, let json = try? JSONEncoder().encode(stats) else { return }
        send(LoopbackWire.Frame(kind: .stats, payload: json))
    }

    private func connect() {
        guard !finished, connection == nil else { return }
        let c = NWConnection(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: LoopbackWire.port)!, using: .tcp)
        connection = c
        authenticated = false
        sending = false
        decoder = LoopbackWire.Decoder()
        c.stateUpdateHandler = { [weak self, weak c] state in
            guard let self, let c, self.connection === c else { return }
            switch state {
            case .ready:
                self.receive(on: c)
                // 앱이 멈춰 있을 때 iOS가 연결만 받아 두는 경우가 있음 → 2초 안에 앱 인사가 없으면 끊고 다시 연결
                self.queue.asyncAfter(deadline: .now() + 2) { [weak self, weak c] in
                    guard let self, let c, self.connection === c, !self.authenticated else { return }
                    self.dropConnection()
                }
            case .failed, .cancelled:
                self.dropConnection()
            case .waiting:
                // 앱이 아직 수신 대기 중이 아님(백그라운드 정지 등). 잠시 후 다시 시도.
                self.dropConnection()
            default:
                break
            }
        }
        c.start(queue: queue)
    }

    private func dropConnection() {
        if !authenticated {
            nextConnectAt = Date().addingTimeInterval(retryDelay)
            retryDelay = min(retryDelay * 2, 4)
        }
        connection?.cancel()
        connection = nil
        authenticated = false
        sending = false
        pcmQueue.removeAll()
    }

    private func receive(on c: NWConnection) {
        c.receive(minimumIncompleteLength: 1, maximumLength: 4096) { [weak self, weak c] data, _, complete, error in
            guard let self, let c, self.connection === c else { return }
            if let data, !data.isEmpty {
                do {
                    for frame in try self.decoder.append(data) where frame.kind == .hello {
                        // 앱이 보낸 키가 일치할 때만 데이터 전송 시작
                        self.authenticated = String(decoding: frame.payload, as: UTF8.self) == WireKey.value
                        if !self.authenticated { self.dropConnection(); return }
                    }
                } catch {
                    self.dropConnection(); return
                }
            }
            if complete || error != nil { self.dropConnection() } else { self.receive(on: c) }
        }
    }

    private func pump() {
        guard authenticated, !sending, let payload = pcmQueue.pop() else { return }
        send(LoopbackWire.Frame(kind: .audio, payload: payload))
    }

    private func send(_ frame: LoopbackWire.Frame) {
        guard let c = connection else { return }
        if frame.kind == .audio { sending = true }
        c.send(content: LoopbackWire.encode(frame), completion: .contentProcessed { [weak self, weak c] error in
            guard let self, let c, self.connection === c else { return }
            if frame.kind == .audio { self.sending = false }
            if error != nil { self.dropConnection(); return }
            self.pump()
        })
    }
}
