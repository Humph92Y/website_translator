import AVKit
import CaptureCore
import SwiftUI
import UIKit

/// 자막 모양 설정 화면: 창 모양, 위치, 글자 크기, 줄 수, 글자색, 배경색, 배경 불투명도
struct SubtitleStyleView: View {
    @ObservedObject var settings: SubtitleSettings

    var body: some View {
        Form {
            Section {
                stylePreview
                    .listRowInsets(EdgeInsets())
            } header: {
                Text(L("미리보기"))
            }

            Section(L("스타일")) {
                presetButton(L("실시간 자막 (기본)"), .liveCaptions)
                presetButton(L("영화 자막"), .movie)
                presetButton(L("노란 글씨 (잘 보이게)"), .highContrast)
            }

            Section {
                Picker(L("자막 창 모양"), selection: $settings.shape) {
                    ForEach(SubtitleWindowShape.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
            } header: {
                Text(L("자막 창 모양"))
            } footer: {
                Text(L("자동: 아이폰을 가로로 돌리면 넓고 얇은 창으로 바뀌어요. iOS 제약으로 자막 창은 투명하게 만들 수 없어요."))
            }

            Section {
                Stepper(L("세로 화면 줄 수: %ld줄", settings.style.maxLines),
                        value: $settings.style.maxLines, in: SubtitleStyle.linesRange)
                Stepper(L("가로 화면 줄 수: %ld줄", settings.style.landscapeLines),
                        value: $settings.style.landscapeLines, in: SubtitleStyle.landscapeLinesRange)
                Stepper(value: $settings.style.landscapeAspect, in: SubtitleStyle.aspectRange, step: 2) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("가로 화면 창 폭: %@", widthLabel))
                        Text(L("가로:세로 = %ld:1", Int(settings.style.landscapeAspect)))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text(L("자막 창 크기"))
            } footer: {
                Text(L("줄 수를 늘리면 창이 세로로 커지고, 글자 크기를 키우면 창과 글자가 함께 커져요. 폭을 좁히면 창이 덜 납작해져서 더 크게 보여요. 실제 화면 속 크기는 자막 창을 두 손가락으로 벌리거나 오므려 맞추세요(최대 크기는 iOS가 정해요). 창을 화면 옆 끝으로 밀면 숨겨지고, 화살표를 당기면 다시 나와요."))
            }

            Section(L("글자")) {
                Picker(L("정렬"), selection: $settings.style.alignment) {
                    Text(L("왼쪽")).tag(SubtitleStyle.Alignment.leading)
                    Text(L("가운데")).tag(SubtitleStyle.Alignment.center)
                }
                .pickerStyle(.segmented)
                Picker(L("위치 (창 안)"), selection: $settings.style.position) {
                    Text(L("아래")).tag(SubtitleStyle.Position.bottom)
                    Text(L("가운데")).tag(SubtitleStyle.Position.middle)
                    Text(L("위")).tag(SubtitleStyle.Position.top)
                }
                .pickerStyle(.segmented)
                VStack(alignment: .leading) {
                    Text(L("글자 크기 %ldpt", Int(settings.style.fontSize))).font(.caption)
                    Slider(value: $settings.style.fontSize, in: SubtitleStyle.fontRange, step: 1)
                }
                ColorPicker(L("글자색"), selection: colorBinding(\.textColor), supportsOpacity: false)
            }

            Section(L("배경")) {
                ColorPicker(L("배경색"), selection: colorBinding(\.backgroundColor), supportsOpacity: false)
                VStack(alignment: .leading) {
                    Text(L("배경 진하기 %ld%%", Int(settings.style.backgroundOpacity * 100))).font(.caption)
                    Slider(value: $settings.style.backgroundOpacity, in: 0...1, step: 0.05)
                }
            }

            Section {
                Button(L("기본값으로 되돌리기"), role: .destructive) { settings.reset() }
            }
        }
        .navigationTitle(L("자막 모양"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private var widthLabel: String {
        switch settings.style.landscapeAspect {
        case ..<7: return L("좁게")
        case ..<11: return L("보통")
        case ..<15: return L("넓게")
        default: return L("아주 넓게")
        }
    }

    /// 같은 그리기 코드로 만든 미리보기 그림 (실제 자막 창과 동일한 모양)
    private var stylePreview: some View {
        var height: CGFloat = 0
        let wide = settings.shape == .landscape
        let sample = [L("네, 그 점검이 끝나면 연락드리겠습니다."), L("주방은 어디에 있나요?"), L("아, 그게 오늘이었나요?")]
        let image = SubtitlePiPController.drawSubtitle(lines: wide ? Array(sample.suffix(settings.style.landscapeLines)) : sample, style: settings.style,
                                                       dim: false, wide: wide, height: &height)
        return Group {
            if let image {
                Image(uiImage: UIImage(cgImage: image)).resizable().scaledToFit()
            } else {
                Color.black.frame(height: 70)
            }
        }
        .background(Color.black)
    }

    private func presetButton(_ title: String, _ preset: SubtitleStyle) -> some View {
        Button {
            settings.style = settings.style.applyingLook(of: preset)
        } label: {
            HStack {
                Text(title).foregroundStyle(.primary)
                Spacer()
                if settings.style.sameLook(as: preset) { Image(systemName: "checkmark").foregroundStyle(Theme.brandColor) }
            }
        }
    }

    private func colorBinding(_ keyPath: WritableKeyPath<SubtitleStyle, SubtitleStyle.RGBA>) -> Binding<Color> {
        Binding(
            get: { Color(uiColor: settings.style[keyPath: keyPath].uiColor) },
            set: { settings.style[keyPath: keyPath] = SubtitleStyle.RGBA(UIColor($0)) }
        )
    }
}

/// AVSampleBufferDisplayLayer를 SwiftUI에 붙이는 뷰
struct SampleBufferLayerView: UIViewRepresentable {
    let layer: AVSampleBufferDisplayLayer

    func makeUIView(context: Context) -> LayerHostView {
        let view = LayerHostView()
        view.backgroundColor = .black
        view.hosted = layer
        view.layer.addSublayer(layer)
        return view
    }

    func updateUIView(_ uiView: LayerHostView, context: Context) {}

    final class LayerHostView: UIView {
        var hosted: CALayer?
        override func layoutSubviews() {
            super.layoutSubviews()
            hosted?.frame = bounds
        }
    }
}
