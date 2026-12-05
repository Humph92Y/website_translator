import Foundation
import FoundationModels

/// 실험 기능: Apple Intelligence의 기기 내 언어 모델로, 이미 번역된 자막을 더 자연스럽게 다듬습니다.
/// - 인터넷·서버를 쓰지 않습니다 (Apple 문서: on-device foundation model).
/// - Apple Intelligence를 지원하는 기기에서만 동작하고, 그 외에는 원래 번역을 그대로 씁니다.
/// - 다듬기가 늦거나 실패하면 원래 번역을 유지합니다 (자막이 멈추지 않게).
@MainActor
final class TranslationRefiner {
    private var busy = false

    /// 지금 이 기기에서 쓸 수 있는지와 그 이유
    static func status(targetCode: String) -> (available: Bool, reason: String) {
        let model = SystemLanguageModel.default
        switch model.availability {
        case .available:
            guard model.supportsLocale(Locale(identifier: targetCode)) else {
                return (false, L("기기 AI가 이 자막 언어를 지원하지 않아요"))
            }
            return (true, L("사용 가능"))
        case .unavailable(.deviceNotEligible):
            return (false, L("이 기기는 Apple Intelligence를 지원하지 않아요"))
        case .unavailable(.appleIntelligenceNotEnabled):
            return (false, L("설정에서 Apple Intelligence를 켜면 쓸 수 있어요"))
        case .unavailable(.modelNotReady):
            return (false, L("기기 AI 모델을 내려받는 중이에요"))
        case .unavailable:
            return (false, L("지금은 기기 AI를 쓸 수 없어요"))
        }
    }

    /// 다듬은 문장을 돌려줍니다. 바쁘거나 실패하면 nil (원래 번역 유지).
    func refine(source: String, draft: String, previous: [String], targetName: String) async -> String? {
        guard !busy else { return nil }   // 밀리면 건너뜀 (최신 자막 우선)
        busy = true
        defer { busy = false }

        let instructions = """
        You polish machine-translated video subtitles into natural, fluent \(targetName). \
        Keep the original meaning exactly. Do not add, explain, or omit information. \
        Keep it short like a subtitle. Reply with the polished \(targetName) subtitle only.
        """
        let context = previous.suffix(2).joined(separator: " / ")
        let prompt = """
        Previous subtitles: \(context.isEmpty ? "(none)" : context)
        Original speech: \(source)
        Machine translation: \(draft)
        Polished subtitle:
        """
        do {
            let session = LanguageModelSession(instructions: instructions)
            let response = try await session.respond(to: prompt, options: GenerationOptions(temperature: 0.2))
            let text = response.content
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .trimmingCharacters(in: CharacterSet(charactersIn: "\"“”「」"))
            // 이상한 결과(빈 값, 지나치게 긺, 여러 줄 설명)는 버림
            guard !text.isEmpty, text.count <= max(draft.count * 2, draft.count + 20), !text.contains("\n") else { return nil }
            return text
        } catch {
            return nil
        }
    }
}
