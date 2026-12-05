import AVFoundation
import Speech
import SwiftUI

/// Phase 2: Apple SpeechAnalyzer + SpeechTranscriber(iOS 26+)로 기기 안에서 음성 인식.
/// - volatile(임시) 결과: 말하는 중간에 계속 바뀌는 문장
/// - final(확정) 결과: 더 이상 바뀌지 않는 문장 → Phase 3에서 이것만 번역
/// 외부 서버를 사용하지 않습니다. (언어 모델 최초 다운로드 제외)
@MainActor
final class SpeechEngine: ObservableObject {
    struct Line: Identifiable {
        let id = UUID()
        let text: String
        let audioEnd: Double     // 오디오 타임라인상 문장 끝(초)
        let lagSeconds: Double   // 문장 끝 → 확정 결과 도착까지 걸린 시간(초)
    }

    /// 영상(말하는) 언어. 목록은 기기의 SpeechTranscriber가 지원하는 언어 전체에서 가져옵니다.
    struct Language: Hashable, Identifiable {
        /// BCP-47 식별자 (예: "ja-JP")
        let id: String
        var rawValue: String { id }
        var title: String { LanguageNames.display(id) }

        static let japanese = Language(id: "ja-JP")
        static let english = Language(id: "en-US")
        static let korean = Language(id: "ko-KR")
        static let chinese = Language(id: "zh-CN")
        /// 목록을 불러오기 전에 보여 줄 기본 언어
        static let defaults = [japanese, english, korean, chinese]
    }

    private static let languageKey = "speechLanguage"
    @Published var language = Language(id: UserDefaults.standard.string(forKey: SpeechEngine.languageKey) ?? Language.japanese.id) {
        didSet { UserDefaults.standard.set(language.id, forKey: Self.languageKey) }
    }
    /// 이 기기에서 고를 수 있는 영상 언어 전체
    @Published private(set) var availableLanguages: [Language] = Language.defaults
    /// 인식 모델이 이미 내려받아져 있는 언어 (인터넷 없이 바로 사용 가능)
    @Published private(set) var installedLanguageIDs: Set<String> = []
    /// 내려받는 중인 언어와 진행률(0~1)
    @Published private(set) var modelDownloads: [String: Double] = [:]
    @Published private(set) var modelError: String?
    @Published private(set) var running = false
    @Published private(set) var status = L("대기 중")
    @Published private(set) var volatileText = ""
    @Published private(set) var finals: [Line] = []
    @Published private(set) var firstResultSeconds: Double?
    @Published private(set) var finalCount = 0
    @Published private(set) var averageLagSeconds: Double?
    @Published private(set) var maxLagSeconds: Double = 0
    @Published private(set) var fedSeconds: Double = 0

    let feeder = AnalyzerFeeder()
    /// 확정 문장이 나올 때마다 호출 (Phase 3 번역으로 전달)
    var onFinal: ((String) -> Void)?
    /// 임시(확정 전) 문장이 바뀔 때마다 호출 (Phase 4: 미리 번역해 지연 단축)
    var onVolatile: ((String) -> Void)?
    private var analyzer: SpeechAnalyzer?
    private var analyzerTask: Task<Void, Never>?
    private var resultsTask: Task<Void, Never>?
    private var meterTask: Task<Void, Never>?
    private var startedAt = Date()
    private var lagSum: Double = 0
    /// 임시 문장이 마지막으로 바뀐 시각 — 오래 멈춰 있으면 강제로 확정시킴
    private var volatileChangedAt = Date()
    private var finalizing = false
    /// 임시 문장이 이 시간(초) 동안 그대로면 강제 확정 (예: 10초 건너뛰기로 말이 중간에 끊긴 경우)
    private let staleVolatileSeconds: TimeInterval = 1.2

    /// 지원 언어 목록과 설치 상태를 불러옵니다 (인터넷 불필요)
    func loadLanguages() async {
        let supported = await SpeechTranscriber.supportedLocales
        let installed = await SpeechTranscriber.installedLocales
        installedLanguageIDs = Set(installed.map { $0.identifier(.bcp47) })
        var seen = Set<String>()
        let list = supported.map { Language(id: $0.identifier(.bcp47)) }
            .filter { seen.insert($0.id).inserted }
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        if !list.isEmpty { availableLanguages = list }
        if !availableLanguages.contains(language), let first = availableLanguages.first(where: { $0.id.hasPrefix("ja") }) ?? availableLanguages.first {
            language = first
        }
    }

    func isInstalled(_ lang: Language) -> Bool { installedLanguageIDs.contains(lang.id) }

    /// 인식 모델을 미리 내려받습니다 (Apple 서버에서 한 번만, 이후 오프라인)
    func downloadModel(_ lang: Language) async {
        guard modelDownloads[lang.id] == nil else { return }
        modelError = nil
        let transcriber = SpeechTranscriber(locale: Locale(identifier: lang.id), transcriptionOptions: [],
                                            reportingOptions: [], attributeOptions: [])
        do {
            if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
                modelDownloads[lang.id] = 0
                let progress = request.progress
                let watcher = Task { @MainActor [weak self] in
                    while !Task.isCancelled {
                        self?.modelDownloads[lang.id] = progress.fractionCompleted
                        try? await Task.sleep(nanoseconds: 300_000_000)
                    }
                }
                defer { watcher.cancel() }
                try await request.downloadAndInstall()
            }
        } catch {
            modelError = L("%@ 모델을 받지 못했어요: %@", lang.title, error.localizedDescription)
        }
        modelDownloads[lang.id] = nil
        await loadLanguages()
    }

    /// 모델 예약을 풀어 iOS가 저장 공간을 정리할 수 있게 합니다 (실제 삭제 시점은 iOS가 결정)
    func removeModel(_ lang: Language) async {
        _ = await AssetInventory.release(reservedLocale: Locale(identifier: lang.id))
        await loadLanguages()
    }

    func start() async {
        guard !running else { return }
        reset()
        running = true

        // 1) 기기 지원 확인 (Apple은 지원 기종 목록을 공개하지 않음 → 실행 시 확인)
        guard SpeechTranscriber.isAvailable else {
            fail(L("이 기기는 SpeechTranscriber를 지원하지 않습니다 (DictationTranscriber 대체는 다음 단계에서 추가)"))
            return
        }
        // 2) 음성 인식 권한
        let auth = await withCheckedContinuation { (c: CheckedContinuation<SFSpeechRecognizerAuthorizationStatus, Never>) in
            SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0) }
        }
        guard auth == .authorized else { fail(L("음성 인식 권한이 필요합니다 (설정 → LiveSubtitle)")); return }

        // 3) 언어 확인
        let supported = await SpeechTranscriber.supportedLocales
        guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: language.rawValue)),
              supported.contains(where: { $0.identifier(.bcp47) == locale.identifier(.bcp47) }) else {
            fail(L("%@는 이 기기의 SpeechTranscriber에서 지원되지 않습니다", language.title))
            return
        }

        let transcriber = SpeechTranscriber(locale: locale,
                                            transcriptionOptions: [],
                                            reportingOptions: [.volatileResults, .fastResults], // fastResults: Apple 'progressiveTranscription' 프리셋과 같은 조합(지연 단축)
                                            attributeOptions: [.audioTimeRange])
        do {
            // 4) 언어 모델 다운로드 (처음 한 번, 인터넷 필요)
            if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
                status = L("%@ 인식 모델 다운로드 중… (처음 한 번)", language.title)
                try await request.downloadAndInstall()
            }
            // 5) 입력 형식 결정 + 예열
            let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber],
                                                                       considering: feeder.pcmFormat) ?? feeder.pcmFormat
            let analyzer = SpeechAnalyzer(modules: [transcriber],
                                          options: SpeechAnalyzer.Options(priority: .userInitiated, modelRetention: .whileInUse))
            self.analyzer = analyzer
            try await analyzer.prepareToAnalyze(in: format)

            let (stream, continuation) = AsyncStream.makeStream(of: AnalyzerInput.self, bufferingPolicy: .bufferingNewest(400))
            feeder.attach(continuation, analyzerFormat: format)
            startedAt = Date()

            analyzerTask = Task {
                do { try await analyzer.start(inputSequence: stream) }
                catch { await MainActor.run { self.fail(L("분석기 오류: %@", error.localizedDescription)) } }
            }
            resultsTask = Task {
                do {
                    for try await result in transcriber.results {
                        let text = String(result.text.characters)
                        let end = result.range.end.seconds
                        await MainActor.run { self.handle(text: text, isFinal: result.isFinal, audioEnd: end) }
                    }
                } catch {
                    await MainActor.run { self.fail(L("인식 결과 오류: %@", error.localizedDescription)) }
                }
            }
            meterTask = Task {
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 400_000_000)
                    await MainActor.run {
                        self.fedSeconds = self.feeder.fedSeconds
                        self.finalizeIfStale()
                    }
                }
            }
            status = L("%@ 인식 중 (%ld Hz 입력)", language.title, Int(format.sampleRate))
        } catch {
            fail(L("준비 실패: %@", error.localizedDescription))
        }
    }

    func stop() {
        feeder.detach()
        meterTask?.cancel(); meterTask = nil
        let analyzer = self.analyzer
        self.analyzer = nil
        Task {
            await analyzer?.cancelAndFinishNow()
        }
        analyzerTask?.cancel(); analyzerTask = nil
        resultsTask?.cancel(); resultsTask = nil
        running = false
        if !status.hasPrefix(L("오류")) { status = L("중지됨") }
    }

    private func handle(text: String, isFinal: Bool, audioEnd: Double) {
        if firstResultSeconds == nil, !text.isEmpty { firstResultSeconds = Date().timeIntervalSince(startedAt) }
        guard isFinal else {
            if text != volatileText { volatileChangedAt = Date() }
            volatileText = text
            onVolatile?(text)
            return
        }
        volatileText = ""
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let lag = audioEnd.isFinite ? max(0, feeder.fedSeconds - audioEnd) : 0
        finalCount += 1
        lagSum += lag
        averageLagSeconds = lagSum / Double(finalCount)
        maxLagSeconds = max(maxLagSeconds, lag)
        finals.insert(Line(text: trimmed, audioEnd: audioEnd, lagSeconds: lag), at: 0)
        onFinal?(trimmed)
        if finals.count > 12 { finals.removeLast() }  // 전체 대본은 저장하지 않음
    }

    /// 말이 끊겨 임시 문장이 확정되지 않고 남아 있으면, 지금까지 들어온 소리 기준으로 확정시킵니다.
    private func finalizeIfStale() {
        guard running, !finalizing, let analyzer,
              !volatileText.isEmpty,
              Date().timeIntervalSince(volatileChangedAt) >= staleVolatileSeconds else { return }
        finalizing = true
        Task {
            try? await analyzer.finalize(through: nil)
            await MainActor.run {
                self.finalizing = false
                self.volatileChangedAt = Date()
            }
        }
    }

    private func fail(_ message: String) {
        status = L("오류: ") + message
        stop()
    }

    private func reset() {
        volatileText = ""; finals = []; firstResultSeconds = nil
        finalCount = 0; averageLagSeconds = nil; maxLagSeconds = 0; lagSum = 0; fedSeconds = 0
    }
}
