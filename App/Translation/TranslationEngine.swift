import Foundation
import SwiftUI
import Translation

/// Phase 3: Apple Translation(기기 내)으로 확정 문장만 번역합니다.
/// - 일본어는 문장 끝에서 뜻이 정해지므로, 임시(volatile) 문장은 번역하지 않습니다.
/// - 한 번에 하나씩 번역하고, 밀리면 오래된 문장은 건너뜁니다(최신 자막 우선).
/// Apple 문서: "All translations using the TranslationSession class are processed on the user's device."
@MainActor
final class TranslationEngine: ObservableObject {
    /// 자막(번역 결과) 언어. 목록은 기기의 Apple 번역이 지원하는 언어 전체에서 가져옵니다.
    struct Target: Hashable, Identifiable {
        /// 언어 식별자 (예: "ko", "zh-Hans")
        let id: String
        var rawValue: String { id }
        var title: String { LanguageNames.display(id) }
        var englishName: String { Locale(identifier: "en").localizedString(forIdentifier: id) ?? id }

        static let korean = Target(id: "ko")
        static let english = Target(id: "en")
        static let japanese = Target(id: "ja")
        static let chinese = Target(id: "zh-Hans")
        static let defaults = [korean, english, japanese, chinese]
    }

    enum PackState: Equatable {
        case unknown, checking, installed, needsDownload, unsupported, sameLanguage
        var text: String {
            switch self {
            case .unknown: return L("확인 전")
            case .checking: return L("확인 중…")
            case .installed: return L("언어 팩 준비됨 ✅")
            case .needsDownload: return L("언어 팩 다운로드 필요")
            case .unsupported: return L("이 언어 조합은 지원되지 않음")
            case .sameLanguage: return L("영상 언어와 자막 언어가 같음")
            }
        }
    }

    struct Line: Identifiable {
        let id = UUID()
        let source: String
        let translated: String
        let milliseconds: Double
    }

    private static let targetKey = "subtitleLanguage"
    @Published var target = Target(id: UserDefaults.standard.string(forKey: TranslationEngine.targetKey) ?? Target.korean.id) {
        didSet { UserDefaults.standard.set(target.id, forKey: Self.targetKey) }
    }
    /// 이 기기에서 고를 수 있는 자막 언어 전체
    @Published private(set) var availableTargets: [Target] = Target.defaults
    @Published private(set) var pack: PackState = .unknown
    @Published private(set) var lines: [Line] = []
    @Published private(set) var averageMS: Double?
    @Published private(set) var skipped = 0
    @Published private(set) var lastError: String?
    /// 지금 화면(PiP)에 띄울 자막 한 덩어리
    @Published private(set) var currentSubtitle = ""
    @Published private(set) var previewCount = 0
    /// 실험 기능: 기기 내 AI로 확정 번역 다듬기
    @Published var refineEnabled = UserDefaults.standard.bool(forKey: "refineEnabled") {
        didSet { UserDefaults.standard.set(refineEnabled, forKey: "refineEnabled") }
    }
    @Published private(set) var refinedCount = 0
    private let refiner = TranslationRefiner()
    /// 자막이 바뀔 때마다 호출 (PiP 창은 앱이 뒤에 있어도 갱신돼야 하므로 SwiftUI 대신 콜백 사용)
    /// 줄 목록: 앞쪽은 이미 확정된 이전 문장들, 마지막은 지금 말하는 문장
    var onSubtitle: (([String]) -> Void)?
    /// 실시간 자막처럼 위로 밀려 올라가는 이전 문장들 (최대 3개, 화면 표시용으로만 보관)
    private var committed: [String] = []
    private var live = ""
    /// SwiftUI `.translationTask`에 넘겨 언어 팩 다운로드 동의 화면을 띄우는 설정
    @Published var downloadConfiguration: TranslationSession.Configuration?

    private var sourceCode = "ja-JP"
    private var session: TranslationSession?
    private var queue: [String] = []
    private var busy = false
    private var totalMS: Double = 0
    private var count = 0
    private var lastTranslatedSource = ""
    // 미리 번역(임시 문장)
    private var pendingPreview: String?
    private var lastPreviewSource = ""
    private var lastPreviewAt = Date.distantPast
    private var finalGeneration = 0
    private var clearTask: Task<Void, Never>?
    /// 임시 문장 미리 번역 최소 간격(초)
    private let previewInterval: TimeInterval = 0.7
    /// 자막을 지우기까지 대기 시간(초) — 새 말이 없으면 화면을 비움
    private let holdSeconds: UInt64 = 6

    private var sourceLanguage: Locale.Language { Locale.Language(identifier: sourceCode) }
    private var targetLanguage: Locale.Language { Locale.Language(identifier: target.rawValue) }

    /// - Parameter speechLocale: 예: "ja-JP" → "ja"
    func refresh(speechLocale: String) async {
        sourceCode = speechLocale
        session = nil
        guard sourceLanguage.languageCode != targetLanguage.languageCode else { pack = .sameLanguage; return }
        pack = .checking
        let status = await LanguageAvailability().status(from: sourceLanguage, to: targetLanguage)
        switch status {
        case .installed: pack = .installed
        case .supported: pack = .needsDownload
        case .unsupported: pack = .unsupported
        @unknown default: pack = .unsupported
        }
    }

    /// 지원 자막 언어 목록을 불러옵니다 (인터넷 불필요)
    func loadTargets() async {
        let languages = await LanguageAvailability().supportedLanguages
        var seen = Set<String>()
        let list = languages.map { Target(id: Self.identifier(for: $0)) }
            .filter { seen.insert($0.id).inserted }
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        if !list.isEmpty { availableTargets = list }
        // 저장된 값("ko")과 목록 표기("ko-KR")가 다르면 같은 언어 항목으로 맞춤
        if !availableTargets.contains(target) {
            let code = Locale.Language(identifier: target.id).languageCode
            if let match = availableTargets.first(where: { Locale.Language(identifier: $0.id).languageCode == code }) {
                target = match
            }
        }
    }

    /// "zh-Hans"/"zh-Hant"처럼 문자 체계가 중요한 언어는 그것까지, 나머지는 언어(+지역) 코드로
    private static func identifier(for language: Locale.Language) -> String {
        guard let code = language.languageCode?.identifier else { return language.minimalIdentifier }
        if code == "zh" {
            // 중국어는 간체/번체를 항상 명시 (설치 상태 확인이 어긋나지 않게)
            if let script = language.script?.identifier { return "zh-\(script)" }
            let region = language.region?.identifier
            return (region == "TW" || region == "HK" || region == "MO") ? "zh-Hant" : "zh-Hans"
        }
        if let region = language.region?.identifier { return "\(code)-\(region)" }
        return code
    }

    func requestDownload() {
        let config = TranslationSession.Configuration(source: sourceLanguage, target: targetLanguage)
        if let current = downloadConfiguration, current.source == config.source, current.target == config.target {
            // 같은 조합을 다시 요청하면(앱을 나갔다 와서 다시 누른 경우 등) 값이 같아 화면이 안 뜨므로 강제로 다시 띄움
            downloadConfiguration?.invalidate()
        } else {
            downloadConfiguration = config
        }
    }

    func downloadFinished(speechLocale: String) {
        downloadConfiguration = nil
        Task { await refresh(speechLocale: speechLocale) }
    }

    /// 확정 전 임시 문장: 일정 간격으로 마지막 부분만 미리 번역해 자막을 먼저 띄웁니다.
    func preview(_ text: String) {
        guard pack == .installed else { return }
        let tail = Self.tail(of: text)
        guard tail.count >= 2, tail != lastPreviewSource else { return }
        pendingPreview = tail
        pump()
    }

    /// 확정된 원문 문장을 번역 대기열에 넣습니다.
    func enqueue(_ text: String) {
        guard pack == .installed else { return }
        finalGeneration += 1
        pendingPreview = nil
        guard text != lastTranslatedSource else { return } // 같은 문장 중복 번역 방지
        queue.append(text)
        if queue.count > 3 { skipped += queue.count - 3; queue.removeFirst(queue.count - 3) }
        pump()
    }

    func clear() {
        pendingPreview = nil; lastPreviewSource = ""; previewCount = 0
        committed.removeAll(); live = ""
        publishCaption()
        queue.removeAll(); lines.removeAll(); averageMS = nil; skipped = 0; totalMS = 0; count = 0
        lastTranslatedSource = ""; lastError = nil
    }

    private func pump() {
        guard !busy else { return }
        if session == nil, pack == .installed {
            session = TranslationSession(installedSource: sourceLanguage, target: targetLanguage)
        }
        guard let session else { return }

        // 1순위: 확정 문장
        if !queue.isEmpty {
            let text = queue.removeFirst()
            busy = true
            let began = Date()
            Task {
                do {
                    let response = try await session.translate(text)
                    let ms = Date().timeIntervalSince(began) * 1000
                    self.lastTranslatedSource = text
                    self.count += 1; self.totalMS += ms; self.averageMS = self.totalMS / Double(self.count)
                    self.lines.insert(Line(source: text, translated: response.targetText, milliseconds: ms), at: 0)
                    if self.lines.count > 12 { self.lines.removeLast() } // 화면 표시용으로만 잠깐 보관
                    self.commit(response.targetText)
                    self.refineInBackground(source: text, draft: response.targetText)
                } catch {
                    self.lastError = error.localizedDescription
                    self.session = nil
                }
                self.busy = false
                self.pump()
            }
            return
        }

        // 2순위: 임시 문장 미리 번역 (간격 제한)
        guard let text = pendingPreview else { return }
        let wait = previewInterval - Date().timeIntervalSince(lastPreviewAt)
        if wait > 0 {
            Task {
                try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
                self.pump()
            }
            return
        }
        pendingPreview = nil
        lastPreviewSource = text
        lastPreviewAt = Date()
        let generation = finalGeneration
        busy = true
        Task {
            if let response = try? await session.translate(text),
               generation == self.finalGeneration {   // 그사이 확정 문장이 오면 미리 번역은 버림
                self.previewCount += 1
                self.live = response.targetText
                self.publishCaption()
            }
            self.busy = false
            self.pump()
        }
    }

    /// 확정 번역: 지금 줄을 확정 문장으로 바꾸고, 이전 문장들은 위로 밀어 올림
    private func commit(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        live = ""
        if !trimmed.isEmpty {
            committed.append(trimmed)
            if committed.count > 3 { committed.removeFirst(committed.count - 3) }
        }
        publishCaption()
    }

    /// 확정 번역을 먼저 보여 준 뒤, 기기 AI가 다듬은 문장이 오면 같은 줄을 조용히 바꿔 끼움
    private func refineInBackground(source: String, draft: String) {
        guard refineEnabled, TranslationRefiner.status(targetCode: target.rawValue).available else { return }
        let previous = Array(committed.dropLast())
        let targetName = target.englishName
        Task {
            guard let better = await refiner.refine(source: source, draft: draft, previous: previous, targetName: targetName),
                  better != draft,
                  let index = self.committed.lastIndex(of: draft) else { return }
            self.committed[index] = better
            self.refinedCount += 1
            self.publishCaption()
        }
    }

    private func publishCaption() {
        var lines = committed
        if !live.isEmpty { lines.append(live) }
        currentSubtitle = lines.joined(separator: "\n")
        onSubtitle?(lines)
        clearTask?.cancel()
        guard !lines.isEmpty else { return }
        let hold = holdSeconds
        clearTask = Task {
            try? await Task.sleep(nanoseconds: hold * 1_000_000_000)
            guard !Task.isCancelled else { return }
            self.committed.removeAll(); self.live = ""
            self.currentSubtitle = ""
            self.onSubtitle?([])
        }
    }

    /// 길어진 임시 문장에서 지금 말하는 부분(마지막 문장, 최대 60자)만 잘라냅니다.
    static func tail(of text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let enders: Set<Character> = ["。", "？", "！", ".", "?", "!"]
        var body = Substring(trimmed)
        while let last = body.last, enders.contains(last) { body = body.dropLast() }
        var current = body
        if let idx = body.lastIndex(where: { enders.contains($0) }) {
            let after = body[body.index(after: idx)...]
            // 마지막 문장이 너무 짧으면 앞 문장까지 포함
            current = after.count >= 6 ? after : body
        }
        let s = String(current).trimmingCharacters(in: .whitespacesAndNewlines)
        return s.count > 60 ? String(s.suffix(60)) : s
    }
}
