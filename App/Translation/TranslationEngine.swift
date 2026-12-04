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
    /// SwiftUI `.translationTask`에 넘겨 언어 팩 다운로드 동의 화면을 띄우는 설정
    @Published var downloadConfiguration: TranslationSession.Configuration?

    private var sourceCode = "ja"
    private var session: TranslationSession?
    private var queue: [String] = []
    private var busy = false
    private var totalMS: Double = 0
    private var count = 0
    private var lastTranslatedSource = ""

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

    /// 확정된 원문 문장을 번역 대기열에 넣습니다.
    func enqueue(_ text: String) {
        guard pack == .installed else { return }
        guard text != lastTranslatedSource else { return } // 같은 문장 중복 번역 방지
        queue.append(text)
        if queue.count > 3 { skipped += queue.count - 3; queue.removeFirst(queue.count - 3) }
        pump()
    }

    func clear() {
        queue.removeAll(); lines.removeAll(); averageMS = nil; skipped = 0; totalMS = 0; count = 0
        lastTranslatedSource = ""; lastError = nil
    }

    private func pump() {
        guard !busy, !queue.isEmpty else { return }
        let text = queue.removeFirst()
        busy = true
        if session == nil { session = TranslationSession(installedSource: sourceLanguage, target: targetLanguage) }
        guard let session else { busy = false; return }
        let began = Date()
        Task {
            do {
                let response = try await session.translate(text)
                let ms = Date().timeIntervalSince(began) * 1000
                self.lastTranslatedSource = text
                self.count += 1; self.totalMS += ms; self.averageMS = self.totalMS / Double(self.count)
                self.lines.insert(Line(source: text, translated: response.targetText, milliseconds: ms), at: 0)
                if self.lines.count > 12 { self.lines.removeLast() } // 기록은 화면 표시용으로만 잠깐 보관
            } catch {
                self.lastError = error.localizedDescription
                self.session = nil
            }
            self.busy = false
            self.pump()
        }
    }
}
