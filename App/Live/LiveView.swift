import SwiftUI
import Translation

/// 첫 번째 탭 "자막": 언어 고르기 + 시작 버튼 하나.
struct LiveView: View {
    @EnvironmentObject var session: LiveSession
    @EnvironmentObject var speech: SpeechEngine
    @EnvironmentObject var translation: TranslationEngine
    @EnvironmentObject var pip: SubtitlePiPController
    @EnvironmentObject var settings: SubtitleSettings
    @EnvironmentObject var launcher: BroadcastLauncher

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    header
                    languageCard
                    refineCard
                    startButton
                    statusCard
                    previewCard
                    NavigationLink {
                        LanguagePacksView()
                    } label: {
                        Label(L("언어 다운로드 관리"), systemImage: "arrow.down.circle")
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(.background, in: RoundedRectangle(cornerRadius: 16))
                    }
                    .buttonStyle(.plain)
                    .disabled(session.isActive)
                    NavigationLink {
                        SubtitleStyleView(settings: settings)
                    } label: {
                        Label(L("자막 모양 바꾸기"), systemImage: "textformat.size")
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(.background, in: RoundedRectangle(cornerRadius: 16))
                    }
                    .buttonStyle(.plain)
                    privacyNote
                }
                .padding(20)
            }
            .background(Theme.backdrop.ignoresSafeArea())
            .overlay(alignment: .topLeading) { BroadcastPickerHost(launcher: launcher).frame(width: 1, height: 1) }
            .navigationBarHidden(true)
            .task {
                // 기기가 지원하는 언어 전체를 불러옴 (인터넷 불필요)
                await speech.loadLanguages()
                await translation.loadTargets()
            }
        }
        .translationTask(translation.downloadConfiguration) { tsession in
            // 시스템의 언어 팩 다운로드 동의 화면 (처음 한 번)
            try? await tsession.prepareTranslation()
            await MainActor.run {
                translation.downloadFinished(speechLocale: speech.language.rawValue)
                session.languagePackFinished()
            }
        }
    }

    private var header: some View {
        VStack(spacing: 6) {
            Image(systemName: "captions.bubble.fill")
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 64, height: 64)
                .background(Theme.brand, in: RoundedRectangle(cornerRadius: 16))
            Text(AppInfo.name).font(.largeTitle.bold())
            Text(L("영상 속 말을 실시간 번역 자막으로")).font(.subheadline).foregroundStyle(.secondary)
        }
        .padding(.top, 12)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .topTrailing) { appLanguageMenu }
    }

    /// 앱 화면 언어 (자막 언어와는 별개)
    @AppStorage(AppLanguage.storageKey) private var appLanguage = AppLanguage.system.rawValue
    private var appLanguageMenu: some View {
        Menu {
            Picker(L("앱 언어"), selection: $appLanguage) {
                ForEach(AppLanguage.allCases) { Text($0.displayName).tag($0.rawValue) }
            }
        } label: {
            Image(systemName: "globe")
                .font(.title3)
                .foregroundStyle(Theme.brandColor)
                .padding(10)
                .background(.background, in: Circle())
        }
        .disabled(session.isActive)
        .accessibilityLabel(L("앱 언어"))
    }

    private var languageCard: some View {
        HStack(spacing: 12) {
            languageMenu(title: L("영상 언어")) {
                Picker(L("영상 언어"), selection: $speech.language) {
                    ForEach(speech.availableLanguages) { lang in
                        Label(lang.title, systemImage: speech.isInstalled(lang) ? "checkmark.circle" : "arrow.down.circle")
                            .tag(lang)
                    }
                }
            } value: { speech.language.title }
            Image(systemName: "arrow.right")
                .font(.headline)
                .foregroundStyle(.secondary)
            languageMenu(title: L("자막 언어")) {
                Picker(L("자막 언어"), selection: $translation.target) {
                    ForEach(translation.availableTargets) { Text($0.title).tag($0) }
                }
            } value: { translation.target.title }
        }
        .disabled(session.isActive)
        .opacity(session.isActive ? 0.6 : 1)
    }

    /// 실험 기능: 기기 내 AI로 번역 다듬기 (Apple Intelligence 지원 기기만)
    private var refineCard: some View {
        // 모델 내려받기가 끝나면 자동으로 반영되도록 5초마다 상태를 다시 확인
        TimelineView(.periodic(from: .now, by: 5)) { _ in
            refineCardContent(TranslationRefiner.status(targetCode: translation.target.rawValue))
        }
    }

    private func refineCardContent(_ status: (available: Bool, reason: String)) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Toggle(isOn: $translation.refineEnabled) {
                Label(L("AI로 번역 다듬기 (실험)"), systemImage: "sparkles")
            }
            .disabled(!status.available)
            .tint(Theme.brandColor)
            Text(status.available ? L("기기 안의 Apple Intelligence가 번역을 더 자연스럽게 고쳐요. 인터넷을 쓰지 않아요.")
                                  : status.reason)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding()
        .background(.background, in: RoundedRectangle(cornerRadius: 16))
    }

    private func languageMenu<Content: View>(title: String, @ViewBuilder content: () -> Content,
                                             value: () -> String) -> some View {
        Menu {
            content()
        } label: {
            VStack(spacing: 4) {
                Text(title).font(.caption).foregroundStyle(.secondary)
                HStack(spacing: 4) {
                    Text(value()).font(.title3.weight(.semibold))
                    Image(systemName: "chevron.up.chevron.down").font(.caption2).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(.background, in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }

    private var startButton: some View {
        Button {
            session.toggle()
        } label: {
            VStack(spacing: 10) {
                Image(systemName: session.isActive ? "stop.fill" : "play.fill")
                    .font(.system(size: 44, weight: .bold))
                Text(session.isActive ? L("중단") : L("시작")).font(.title2.bold())
                if session.state == .live {
                    Text(L("실행 중")).font(.caption).opacity(0.85)
                } else if session.state == .waitingForCapture || session.state == .preparing {
                    HStack(spacing: 4) {
                        ProgressView().tint(.white).scaleEffect(0.7)
                        Text(L("기다리는 중…")).font(.caption)
                    }
                }
            }
            .foregroundStyle(.white)
            .frame(width: 180, height: 180)
            .background(
                Circle().fill(session.isActive ? Theme.stop : Theme.brand)
                    .shadow(color: .black.opacity(0.25), radius: 16, y: 8)
            )
            .overlay(
                Circle().stroke(.white.opacity(0.35), lineWidth: 6).padding(6)
            )
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.impact, trigger: session.isActive)
        .padding(.vertical, 6)
        .accessibilityLabel(session.isActive ? L("자막 중단") : L("자막 시작"))
    }

    private var statusCard: some View {
        HStack(alignment: .top, spacing: 12) {
            Circle().fill(statusColor).frame(width: 12, height: 12).padding(.top, 5)
            VStack(alignment: .leading, spacing: 4) {
                Text(session.state.title).font(session.state == .live ? .subheadline.weight(.semibold) : .headline)
                Text(session.state.detail).font(.subheadline).foregroundStyle(.secondary)
                if session.state == .needsLanguagePack {
                    Button(L("언어 팩 받기")) { translation.requestDownload() }
                        .buttonStyle(.borderedProminent)
                        .tint(Theme.brandColor)
                        .padding(.top, 4)
                }
                if session.state == .waitingForCapture, session.captureSlow {
                    Text(L("방송 화면이 안 보이면 아래 버튼을 눌러 주세요. 'LiveSub'가 선택됐는지, '방송 시작'을 눌렀는지 확인해 주세요."))
                        .font(.caption)
                        .foregroundStyle(.orange)
                    Button(L("방송 화면 다시 열기")) { session.reopenCapturePicker() }
                        .buttonStyle(.borderedProminent)
                        .tint(Theme.brandColor)
                        .padding(.top, 4)
                }
                if session.state == .live, !pip.isActive {
                    Button(L("자막 창 다시 띄우기")) { pip.start() }
                        .buttonStyle(.bordered)
                        .padding(.top, 4)
                }
            }
            Spacer(minLength: 0)
        }
        .padding()
        .background(.background, in: RoundedRectangle(cornerRadius: 16))
    }

    private var statusColor: Color {
        switch session.state {
        case .live: return .green
        case .failed: return .red
        case .idle: return .gray
        default: return .orange
        }
    }

    /// 자막 창 미리보기. 이 화면이 앱에 보여야 iOS가 자막 창(PiP)을 띄울 수 있습니다.
    private var previewCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("자막 미리보기")).font(.caption).foregroundStyle(.secondary)
            SampleBufferLayerView(layer: pip.displayLayer)
                .frame(height: 64)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .onAppear { pip.setUp() }
            if let error = pip.lastError {
                Text(error).font(.caption).foregroundStyle(.red)
            }
        }
        .padding()
        .background(.background, in: RoundedRectangle(cornerRadius: 16))
    }

    private var privacyNote: some View {
        Label(L("소리, 대사, 자막은 모두 이 기기 안에서만 처리되고 저장되지 않아요."), systemImage: "lock.shield")
            .font(.footnote)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
    }
}

enum AppInfo {
    static let name = "LiveSub"
}

enum Theme {
    static let brandColor = Color(red: 0.16, green: 0.32, blue: 0.55)
    static let brand = LinearGradient(colors: [Color(red: 0.29, green: 0.47, blue: 0.66), Color(red: 0.07, green: 0.17, blue: 0.32)],
                                      startPoint: .top, endPoint: .bottom)
    static let stop = LinearGradient(colors: [Color(red: 0.93, green: 0.36, blue: 0.36), Color(red: 0.70, green: 0.15, blue: 0.20)],
                                     startPoint: .top, endPoint: .bottom)
    static let backdrop = Color(uiColor: .systemGroupedBackground)
}
