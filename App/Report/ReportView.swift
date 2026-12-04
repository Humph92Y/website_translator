import CaptureCore
import SwiftUI

/// 두 번째 탭 "리포트": 지금 상황과 성능 측정값을 보는 곳 (모두 기기 안에서만 계산, 저장하지 않음)
struct ReportView: View {
    @EnvironmentObject var model: CaptureDashboardModel
    @EnvironmentObject var speech: SpeechEngine
    @EnvironmentObject var translation: TranslationEngine
    @EnvironmentObject var session: LiveSession
    @EnvironmentObject var pip: SubtitlePiPController

    var body: some View {
        NavigationStack {
            List {
                Section(L("지금 상태")) {
                    row(L("진행"), session.state.title)
                    row(L("소리 캡처"), model.captureConnected || model.sckRunning ? L("연결됨") : L("꺼짐"))
                    row(L("음성 인식"), speech.running ? L("%@ 인식 중", speech.language.title) : L("꺼짐"))
                    row(L("번역"), "\(speech.language.title) → \(translation.target.title) · \(translation.pack.text)")
                    row(L("자막 창"), pip.isActive ? L("켜짐") : L("꺼짐"))
                }

                SpeechSection(speech: speech)
                TranslationSection(translation: translation)

                Section(L("소리 캡처 점검")) {
                    verdictRow(L("앱 오디오 버퍼 수신"), ok: (model.stats?.appAudioBuffers ?? 0) > 0)
                    verdictRow(L("실제 소리 감지 (최대 Peak > -40 dBFS)"), ok: model.stats?.hasNonSilentAudio == true,
                               detail: model.stats.map { String(format: L("원본 %.0f dBFS / 변환 후 %.0f dBFS"), $0.sourceMaxPeakDBFS, $0.maxPeakDBFS) })
                    verdictRow(L("마이크 미사용"), ok: model.stats != nil, detail: L("마이크 버퍼 %ld개는 읽지 않고 폐기", model.stats?.micAudioBuffersIgnored ?? 0))
                    verdictRow(L("앱으로 PCM 전달"), ok: model.hostReceivedSeconds > 0,
                               detail: String(format: L("%.1f초 수신"), model.hostReceivedSeconds))
                }

                if let s = model.stats {
                    Section(L("소리 캡처 측정값")) {
                        row(L("경로"), s.backend == .replayKitBroadcast ? L("ReplayKit 확장") : "ScreenCaptureKit")
                        row(L("원본 형식"), s.sourceFormatSummary)
                        row(L("앱 오디오 버퍼"), "\(s.appAudioBuffers)")
                        row(L("받은 오디오 (원본 기준)"), String(format: L("%.1f초"), s.sourceSeconds))
                        row(L("변환된 오디오"), String(format: L("%.1f초 (16 kHz mono)"), s.convertedSeconds))
                        row(L("원본 최대 Peak"), String(format: "%.0f dBFS", s.sourceMaxPeakDBFS))
                        row(L("현재 음량 RMS / Peak"), String(format: "%.0f / %.0f dBFS", s.lastLevel.rmsDBFS, s.lastLevel.peakDBFS))
                        row(L("변환 후 최대 Peak"), String(format: "%.0f dBFS", s.maxPeakDBFS))
                        row(L("무음 버퍼"), "\(s.silentBuffers)")
                        row(L("마지막 타임스탬프"), s.lastPTS.map { String(format: L("%.2f초"), $0) } ?? "-")
                        row(L("끊김(gap) / 최대"), String(format: L("%d회 / %.2f초"), s.gapCount, s.maxGapSeconds))
                        row(L("역행(Seek 등)"), "\(s.backwardJumps)")
                        row(L("변환 실패"), "\(s.conversionFailures)")
                        row(L("전송 대기열 폐기"), "\(s.droppedChunks)")
                        row(L("메모리 (현재/최대)"), String(format: "%.1f / %.1f MB", s.memoryFootprintMB, s.peakMemoryFootprintMB))
                        row(L("영상 버퍼(폐기)"), "\(s.videoBuffersIgnored)")
                        row(L("마지막 갱신"), s.updatedAt.formatted(date: .omitted, time: .standard))
                    }
                }

                Section(L("기록")) {
                    if model.statusLines.isEmpty { Text(L("아직 없음")).foregroundStyle(.secondary) }
                    ForEach(model.statusLines, id: \.self) { Text($0).font(.caption.monospaced()) }
                    Button(L("초기화"), role: .destructive) { model.resetCounters() }
                }
            }
            .navigationTitle(L("리포트"))
        }
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).foregroundStyle(.secondary).multilineTextAlignment(.trailing)
        }
    }

    private func verdictRow(_ title: String, ok: Bool, detail: String? = nil) -> some View {
        HStack {
            Image(systemName: ok ? "checkmark.circle.fill" : "circle.dashed")
                .foregroundStyle(ok ? .green : .secondary)
            VStack(alignment: .leading) {
                Text(title)
                if let detail { Text(detail).font(.caption).foregroundStyle(.secondary) }
            }
        }
    }
}
