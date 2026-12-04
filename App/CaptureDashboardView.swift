import SwiftUI
import CaptureCore

/// Phase 1 PoC 화면: "Safari 영상의 내부 오디오가 실제로 들어오는가?"만 확인합니다.
struct CaptureDashboardView: View {
    @EnvironmentObject var model: CaptureDashboardModel
    @EnvironmentObject var speech: SpeechEngine
    @EnvironmentObject var translation: TranslationEngine
    @EnvironmentObject var pip: SubtitlePiPController
    @EnvironmentObject var settings: SubtitleSettings

    var body: some View {
        NavigationStack {
            List {
                // PiP 미리보기 레이어가 화면에 있어야 PiP를 켤 수 있어 맨 위에 둡니다.
                SubtitleSection(pip: pip, settings: settings, translation: translation)

                Section("1. 캡처 시작") {
                    HStack {
                        BroadcastPickerView().frame(width: 50, height: 50)
                        VStack(alignment: .leading) {
                            Text("ReplayKit 방송 (iOS 26 이상)").font(.headline)
                            Text("버튼 → 'LiveSubtitle Audio' 선택 → 방송 시작").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    if model.isScreenCaptureKitAvailable {
                        Button(model.sckRunning ? "ScreenCaptureKit 중지" : "ScreenCaptureKit으로 시작 (iOS 27 이상)") {
                            model.sckRunning ? model.stopScreenCaptureKit() : model.startScreenCaptureKit()
                        }
                    } else {
                        Text("ScreenCaptureKit 경로는 iOS 27 이상에서만 표시됩니다.").font(.caption).foregroundStyle(.secondary)
                    }
                    Text("그다음 Safari에서 영상을 재생하고, 잠시 후 이 앱으로 돌아와 결과를 확인하세요.")
                        .font(.caption)
                }

                SpeechSection(speech: speech)
                TranslationSection(translation: translation, speech: speech)

                Section("2. 판정") {
                    verdictRow("앱 오디오 버퍼 수신", ok: (model.stats?.appAudioBuffers ?? 0) > 0)
                    verdictRow("실제 소리 감지 (최대 Peak > -40 dBFS)", ok: model.stats?.hasNonSilentAudio == true,
                               detail: model.stats.map { String(format: "원본 %.0f dBFS / 변환 후 %.0f dBFS", $0.sourceMaxPeakDBFS, $0.maxPeakDBFS) })
                    verdictRow("마이크 미사용", ok: model.stats != nil, detail: "마이크 버퍼 \(model.stats?.micAudioBuffersIgnored ?? 0)개는 읽지 않고 폐기")
                    verdictRow("앱으로 PCM 전달", ok: model.hostReceivedSeconds > 0,
                               detail: String(format: "%.1f초 수신", model.hostReceivedSeconds))
                }

                if let s = model.stats {
                    Section("3. 측정값") {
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

                Section("4. 로그") {
                    if model.statusLines.isEmpty { Text("아직 없음").foregroundStyle(.secondary) }
                    ForEach(model.statusLines, id: \.self) { Text($0).font(.caption.monospaced()) }
                    Button("초기화", role: .destructive) { model.resetCounters() }
                }
            }
            .navigationTitle("오디오 캡처 · 음성 인식")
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
