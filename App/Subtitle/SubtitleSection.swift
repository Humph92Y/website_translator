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
                Text("미리보기")
            }

            Section("스타일") {
                presetButton("실시간 자막 (기본)", .liveCaptions)
                presetButton("영화 자막", .movie)
                presetButton("노란 글씨 (잘 보이게)", .highContrast)
            }

            Section {
                Picker("자막 창 모양", selection: $settings.shape) {
                    ForEach(SubtitleWindowShape.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
            } header: {
                Text("자막 창 모양")
            } footer: {
                Text("자동: 아이폰을 가로로 돌리면 한 줄짜리 넓고 얇은 창으로 바뀌어요. 창 크기는 두 손가락으로 벌려 키울 수 있어요. iOS 제약으로 자막 창은 투명하게 만들 수 없어요.")
            }

            Section("글자") {
                Picker("정렬", selection: $settings.style.alignment) {
                    Text("왼쪽").tag(SubtitleStyle.Alignment.leading)
                    Text("가운데").tag(SubtitleStyle.Alignment.center)
                }
                .pickerStyle(.segmented)
                Picker("위치 (창 안)", selection: $settings.style.position) {
                    Text("아래").tag(SubtitleStyle.Position.bottom)
                    Text("가운데").tag(SubtitleStyle.Position.middle)
                    Text("위").tag(SubtitleStyle.Position.top)
                }
                .pickerStyle(.segmented)
                VStack(alignment: .leading) {
                    Text("글자 크기 \(Int(settings.style.fontSize))pt").font(.caption)
                    Slider(value: $settings.style.fontSize, in: SubtitleStyle.fontRange, step: 1)
                }
                Stepper("세로 보기 최대 줄 수: \(settings.style.maxLines)줄", value: $settings.style.maxLines, in: 1...3)
                ColorPicker("글자색", selection: colorBinding(\.textColor), supportsOpacity: false)
            }

            Section("배경") {
                ColorPicker("배경색", selection: colorBinding(\.backgroundColor), supportsOpacity: false)
                VStack(alignment: .leading) {
                    Text("배경 진하기 \(Int(settings.style.backgroundOpacity * 100))%").font(.caption)
                    Slider(value: $settings.style.backgroundOpacity, in: 0...1, step: 0.05)
                }
            }

            Section {
                Button("기본값으로 되돌리기", role: .destructive) { settings.reset() }
            }
        }
        .navigationTitle("자막 모양")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// 같은 그리기 코드로 만든 미리보기 그림 (실제 자막 창과 동일한 모양)
    private var stylePreview: some View {
        var height: CGFloat = 0
        let wide = settings.shape == .landscape
        let sample = ["네, 그 점검이 끝나면 연락드리겠습니다.", "주방은 어디에 있나요?", "아, 그게 오늘이었나요?"]
        let image = SubtitlePiPController.drawSubtitle(lines: wide ? [sample[2]] : sample, style: settings.style,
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
            settings.style = preset
        } label: {
            HStack {
                Text(title).foregroundStyle(.primary)
                Spacer()
                if settings.style == preset { Image(systemName: "checkmark").foregroundStyle(Theme.brandColor) }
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
