import SwiftUI

/// 언어 다운로드 관리: 영상 언어(음성 인식 모델)와 자막 언어(번역 언어 팩)를 미리 받아 둡니다.
/// 다운로드는 Apple 서버에서 한 번만 받고, 이후에는 인터넷 없이 기기 안에서 동작합니다.
struct LanguagePacksView: View {
    @EnvironmentObject var speech: SpeechEngine
    @EnvironmentObject var translation: TranslationEngine

    var body: some View {
        List {
            Section {
                HStack {
                    Text(L("지금 조합"))
                    Spacer()
                    Text("\(speech.language.title) → \(translation.target.title)")
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.trailing)
                }
                HStack {
                    Text(translation.pack.text).foregroundStyle(.secondary)
                    Spacer()
                    if translation.pack == .needsDownload {
                        Button(L("받기")) { translation.requestDownload() }
                            .buttonStyle(.borderedProminent)
                            .tint(Theme.brandColor)
                    }
                }
            } header: {
                Text(L("번역 언어 팩"))
            } footer: {
                Text(L("번역 언어 팩은 '영상 언어 → 자막 언어' 조합마다 받아요. 첫 화면에서 언어를 바꾼 뒤 여기서 받거나, 시작을 누르면 자동으로 받으라고 안내해요. 받은 번역 언어 팩은 iOS 설정의 '번역' 앱 항목에서 지울 수 있어요."))
            }

            Section {
                if let error = speech.modelError {
                    Text(error).font(.caption).foregroundStyle(.red)
                }
                ForEach(speech.availableLanguages) { lang in
                    speechRow(lang)
                }
            } header: {
                Text(L("영상 언어 (음성 인식 모델)"))
            } footer: {
                Text(L("받아 둔 언어는 인터넷 없이 바로 쓸 수 있어요. 받지 않은 언어도 시작을 누르면 자동으로 받아요. '삭제'를 누르면 iOS가 적당한 때에 저장 공간을 정리해요."))
            }
        }
        .navigationTitle(L("언어 다운로드"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await speech.loadLanguages()
            await translation.loadTargets()
            await translation.refresh(speechLocale: speech.language.rawValue)
        }
    }

    @ViewBuilder
    private func speechRow(_ lang: SpeechEngine.Language) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(lang.title)
                if let progress = speech.modelDownloads[lang.id] {
                    ProgressView(value: progress)
                        .tint(Theme.brandColor)
                        .frame(maxWidth: 160)
                }
            }
            Spacer()
            if speech.modelDownloads[lang.id] != nil {
                ProgressView()
            } else if speech.isInstalled(lang) {
                Label(L("받음"), systemImage: "checkmark.circle.fill")
                    .labelStyle(.titleAndIcon)
                    .font(.caption)
                    .foregroundStyle(.green)
                Button(L("삭제"), role: .destructive) { Task { await speech.removeModel(lang) } }
                    .buttonStyle(.borderless)
                    .font(.caption)
                    .disabled(speech.running && speech.language == lang)
            } else {
                Button(L("받기")) { Task { await speech.downloadModel(lang) } }
                    .buttonStyle(.bordered)
                    .tint(Theme.brandColor)
            }
        }
    }
}
