import SwiftUI
import Translation

/// Phase 3 테스트 화면: 확정된 문장의 번역 결과(선택한 자막 언어만)를 보여 줍니다.
struct TranslationSection: View {
    @ObservedObject var translation: TranslationEngine
    @ObservedObject var speech: SpeechEngine

    var body: some View {
        Section("Phase 3 · 번역 (기기 내)") {
            Picker("자막 언어", selection: $translation.target) {
                ForEach(TranslationEngine.Target.allCases) { Text($0.title).tag($0) }
            }
            .disabled(speech.running)
            HStack {
                Text(translation.pack.text).font(.caption)
                Spacer()
                if translation.pack == .needsDownload {
                    Button("다운로드") { translation.requestDownload() }
                } else {
                    Button("다시 확인") { Task { await translation.refresh(speechLocale: speech.language.rawValue) } }
                        .font(.caption)
                }
            }
            if let error = translation.lastError {
                Text("번역 오류: \(error)").font(.caption).foregroundStyle(.red)
            }
            ForEach(translation.lines) { line in
                VStack(alignment: .leading, spacing: 2) {
                    Text(line.translated).font(.headline)
                    Text(String(format: "번역 %.0f ms", line.milliseconds)).font(.caption2).foregroundStyle(.secondary)
                }
            }
            HStack {
                Text("평균 번역 시간").font(.caption); Spacer()
                Text(translation.averageMS.map { String(format: "%.0f ms", $0) } ?? "-").font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Text("밀려서 건너뛴 문장").font(.caption); Spacer()
                Text("\(translation.skipped)").font(.caption).foregroundStyle(.secondary)
            }
        }
        .translationTask(translation.downloadConfiguration) { session in
            // 시스템의 언어 팩 다운로드 동의 화면을 띄움 (처음 한 번)
            try? await session.prepareTranslation()
            await MainActor.run { translation.downloadFinished(speechLocale: speech.language.rawValue) }
        }
        .task(id: "\(speech.language.rawValue)-\(translation.target.rawValue)") {
            await translation.refresh(speechLocale: speech.language.rawValue)
        }
    }
}
