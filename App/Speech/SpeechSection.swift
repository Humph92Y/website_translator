import SwiftUI

/// 리포트: 음성 인식 상태와 최근 확정 문장(화면 표시용으로만 잠깐 보관)
struct SpeechSection: View {
    @ObservedObject var speech: SpeechEngine

    var body: some View {
        Section(L("음성 인식 (기기 내)")) {
            Text(speech.status).font(.caption).foregroundStyle(speech.status.hasPrefix(L("오류")) ? .red : .secondary)
            if !speech.volatileText.isEmpty {
                Text(speech.volatileText).foregroundStyle(.secondary).italic()
            }
            ForEach(speech.finals.prefix(5)) { line in
                VStack(alignment: .leading, spacing: 2) {
                    Text(line.text)
                    Text(String(format: L("확정까지 %.1f초"), line.lagSeconds)).font(.caption2).foregroundStyle(.secondary)
                }
            }
            metric(L("입력된 오디오"), String(format: L("%.1f초"), speech.fedSeconds))
            metric(L("첫 결과까지"), speech.firstResultSeconds.map { String(format: L("%.1f초"), $0) } ?? "-")
            metric(L("확정 문장"), L("%ld개", speech.finalCount))
            metric(L("확정 지연 (평균/최대)"), speech.averageLagSeconds.map { String(format: L("%.1f / %.1f초"), $0, speech.maxLagSeconds) } ?? "-")
        }
    }

    private func metric(_ title: String, _ value: String) -> some View {
        HStack { Text(title).font(.caption); Spacer(); Text(value).font(.caption).foregroundStyle(.secondary) }
    }
}
