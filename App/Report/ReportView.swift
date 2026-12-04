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
                Section("지금 상태") {
                    row("진행", session.state.title)
                    row("소리 캡처", model.captureConnected || model.sckRunning ? "연결됨" : "꺼짐")
                    row("음성 인식", speech.running ? "\(speech.language.title) 인식 중" : "꺼짐")
                    row("번역", "\(speech.language.title) → \(translation.target.title) · \(translation.pack.text)")
                    row("자막 창", pip.isActive ? "켜짐" : "꺼짐")
                }

                SpeechSection(speech: speech)
                TranslationSection(translation: translation)

                Section("소리 캡처 점검") {
                    verdictRow("앱 오디오 버퍼 수신", ok: (model.stats?.appAudioBuffers ?? 0) > 0)
                    verdictRow("실제 소리 감지 (최대 Peak > -40 dBFS)", ok: model.stats?.hasNonSilentAudio == true,
                               detail: model.stats.map { String(format: "원본 %.0f dBFS / 변환 후 %.0f dBFS", $0.sourceMaxPeakDBFS, $0.maxPeakDBFS) })
                    verdictRow("마이크 미사용", ok: model.stats != nil, detail: "마이크 버퍼 \(model.stats?.micAudioBuffersIgnored ?? 0)개는 읽지 않고 폐기")
                    verdictRow("앱으로 PCM 전달", ok: model.hostReceivedSeconds > 0,
                               detail: String(format: "%.1f초 수신", model.hostReceivedSeconds))
                }

                if let s = model.stats {
                    Section("소리 캡처 측정값") {
                        row("경로", s.backend == .replayKitBroadcast ? "ReplayKit 확장" : "ScreenCaptureKit")
                        row("원본 형식", s.sourceFormatSummary)
                        row("앱 오디오 버퍼", "\(s.appAudioBuffers)")
                        row("받은 오디오 (원본 기준)", String(format: "%.1f초", s.sourceSeconds))
                        row("변환된 오디오", String(format: "%.1f초 (16 kHz mono)", s.convertedSeconds))
                        row("원본 최대 Peak", String(format: "%.0f dBFS", s.sourceMaxPeakDBFS))
                        row("현재 음량 RMS / Peak", String(format: "%.0f / %.0f dBFS", s.lastLevel.rmsDBFS, s.lastLevel.peakDBFS))
                        row("변환 후 최대 Peak", String(format: "%.0f dBFS", s.maxPeakDBFS))
                        row("무음 버퍼", "\(s.silentBuffers)")
                        row("마지막 타임스탬프", s.lastPTS.map { String(format: "%.2f초", $0) } ?? "-")
                        row("끊김(gap) / 최대", String(format: "%d회 / %.2f초", s.gapCount, s.maxGapSeconds))
                        row("역행(Seek 등)", "\(s.backwardJumps)")
                        row("변환 실패", "\(s.conversionFailures)")
                        row("전송 대기열 폐기", "\(s.droppedChunks)")
                        row("메모리 (현재/최대)", String(format: "%.1f / %.1f MB", s.memoryFootprintMB, s.peakMemoryFootprintMB))
                        row("영상 버퍼(폐기)", "\(s.videoBuffersIgnored)")
                        row("마지막 갱신", s.updatedAt.formatted(date: .omitted, time: .standard))
                    }
                }

                Section("기록") {
                    if model.statusLines.isEmpty { Text("아직 없음").foregroundStyle(.secondary) }
                    ForEach(model.statusLines, id: \.self) { Text($0).font(.caption.monospaced()) }
                    Button("초기화", role: .destructive) { model.resetCounters() }
                }
            }
            }
            .navigationTitle("리포트")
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
