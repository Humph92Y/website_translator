import Foundation
import SwiftUI
import Translation

/// Phase 3: Apple Translation(기기 내)으로 확정 문장만 번역합니다.
/// - 일본어는 문장 끝에서 뜻이 정해지므로, 임시(volatile) 문장은 번역하지 않습니다.
/// - 한 번에 하나씩 번역하고, 밀리면 오래된 문장은 건너뜁니다(최신 자막 우선).
/// Apple 문서: "All translations using the TranslationSession class are processed on the user's device."
@MainActor
final class TranslationEngine: ObservableObject {
    enum Target: String, CaseIterable, Identifiable {
        case korean = "ko", english = "en", japanese = "ja", chinese = "zh-Hans"
        var id: String { rawValue }
        var title: String {
            switch self {
            case .korean: return "한국어"
            case .english: return "영어"
            case .japanese: return "일본어"
            case .chinese: return "중국어"
            }
        }
    }

    enum PackState: Equatable {
        case unknown, checking, installed, needsDownload, unsupported, sameLanguage
        var text: String {
            switch self {
            case .unknown: return "확인 전"
            case .checking: return "확인 중…"
            case .installed: return "언어 팩 준비됨 ✅"
            case .needsDownload: return "언어 팩 다운로드 필요"
            case .unsupported: return "이 언어 조합은 지원되지 않음"
            case .sameLanguage: return "영상 언어와 자막 언어가 같음"
            }
        }
    }

    struct Line: Identifiable {
        let id = UUID()
        let source: String
        let translated: String
        let milliseconds: Double
    }

    @Published var target: Target = .korean
    @Published private(set) var pack: PackState = .unknown
    @Published private(set) var lines: [Line] = []
    @Published private(set) var averageMS: Double?
    @Published private(set) var skipped = 0
    @Published private(set) var lastError: String?
    /// 지금 화면(PiP)에 띄울 자막 한 덩어리
    @Published private(set) var currentSubtitle = ""
    @Published private(set) var previewCount = 0
    /// 자막이 바뀔 때마다 호출 (PiP 창은 앱이 뒤에 있어도 갱신돼야 하므로 SwiftUI 대신 콜백 사용)
    var onSubtitle: ((String) -> Void)?
    /// SwiftUI `.translationTask`에 넘겨 언어 팩 다운로드 동의 화면을 띄우는 설정
    @Published var downloadConfiguration: TranslationSession.Configuration?

    private var sourceCode = "ja"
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
    private let holdSeconds: UInt64 = 5

    private var sourceLanguage: Locale.Language { Locale.Language(identifier: sourceCode) }
    private var targetLanguage: Locale.Language { Locale.Language(identifier: target.rawValue) }

    /// - Parameter speechLocale: 예: "ja-JP" → "ja"
    func refresh(speechLocale: String) async {
        sourceCode = String(speechLocale.prefix(2))
        session = nil
        guard !target.rawValue.hasPrefix(sourceCode) else { pack = .sameLanguage; return }
        pack = .checking
        let status = await LanguageAvailability().status(from: sourceLanguage, to: targetLanguage)
        switch status {
        case .installed: pack = .installed
        case .supported: pack = .needsDownload
        case .unsupported: pack = .unsupported
        @unknown default: pack = .unsupported
        }
    }

    func requestDownload() {
        downloadConfiguration = TranslationSession.Configuration(source: sourceLanguage, target: targetLanguage)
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
        setSubtitle("")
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
                    self.setSubtitle(response.targetText)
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
                self.setSubtitle(response.targetText)
            }
            self.busy = false
            self.pump()
        }
    }

    private func setSubtitle(_ text: String) {
        currentSubtitle = text
        onSubtitle?(text)
        clearTask?.cancel()
        guard !text.isEmpty else { return }
        let hold = holdSeconds
        clearTask = Task {
            try? await Task.sleep(nanoseconds: hold * 1_000_000_000)
            guard !Task.isCancelled else { return }
            self.currentSubtitle = ""
            self.onSubtitle?("")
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
