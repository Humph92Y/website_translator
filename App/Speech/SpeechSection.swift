import SwiftUI

/// Phase 2 테스트 화면: 캡처한 소리를 기기 안에서 문장으로 바꿔 보여 줍니다.
struct SpeechSection: View {
    @ObservedObject var speech: SpeechEngine

    var body: some View {
        Section("Phase 2 · 음성 인식 (기기 내)") {
            Picker("영상 언어", selection: $speech.language) {
                ForEach(SpeechEngine.Language.allCases) { Text($0.title).tag($0) }
            }
            .disabled(speech.running)

            Button(speech.running ? "인식 중지" : "인식 시작") {
                if speech.running { speech.stop() } else { Task { await speech.start() } }
            }
            Text(speech.status).font(.caption).foregroundStyle(speech.status.hasPrefix("오류") ? .red : .secondary)

            if !speech.volatileText.isEmpty {
                Text(speech.volatileText).foregroundStyle(.secondary).italic()
            }
            ForEach(speech.finals) { line in
                VStack(alignment: .leading, spacing: 2) {
                    Text(line.text)
                    Text(String(format: "확정까지 %.1f초", line.lagSeconds)).font(.caption2).foregroundStyle(.secondary)
                }
            }

            metric("입력된 오디오", String(format: "%.1f초", speech.fedSeconds))
            metric("첫 결과까지", speech.firstResultSeconds.map { String(format: "%.1f초", $0) } ?? "-")
            metric("확정 문장", "\(speech.finalCount)개")
            metric("확정 지연 (평균/최대)", speech.averageLagSeconds.map { String(format: "%.1f / %.1f초", $0, speech.maxLagSeconds) } ?? "-")
        }
    }

    private func metric(_ title: String, _ value: String) -> some View {
        HStack { Text(title).font(.caption); Spacer(); Text(value).font(.caption).foregroundStyle(.secondary) }
    }
}
