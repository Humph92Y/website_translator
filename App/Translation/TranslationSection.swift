import SwiftUI

/// 리포트: 번역 결과와 속도 (화면 표시용으로만 잠깐 보관)
struct TranslationSection: View {
    @ObservedObject var translation: TranslationEngine

    var body: some View {
        Section(L("번역 (기기 내)")) {
            if let error = translation.lastError {
                Text(L("번역 오류: %@", String(describing: error))).font(.caption).foregroundStyle(.red)
            }
            ForEach(translation.lines.prefix(5)) { line in
                VStack(alignment: .leading, spacing: 2) {
                    Text(line.translated).font(.headline)
                    Text(String(format: L("번역 %.0f ms"), line.milliseconds)).font(.caption2).foregroundStyle(.secondary)
                }
            }
            metric(L("평균 번역 시간"), translation.averageMS.map { String(format: "%.0f ms", $0) } ?? "-")
            metric(L("미리 번역 (말하는 중)"), L("%ld회", translation.previewCount))
            metric(L("밀려서 건너뛴 문장"), "\(translation.skipped)")
            metric(L("AI로 다듬은 문장"), translation.refineEnabled ? L("%ld개", translation.refinedCount) : L("꺼짐"))
        }
    }

    private func metric(_ title: String, _ value: String) -> some View {
        HStack { Text(title).font(.caption); Spacer(); Text(value).font(.caption).foregroundStyle(.secondary) }
    }
}
