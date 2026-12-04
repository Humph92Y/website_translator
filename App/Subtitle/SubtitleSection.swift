import AVKit
import CaptureCore
import SwiftUI
import UIKit

/// Phase 4 화면: PiP 자막 창 켜기/끄기 + 자막 모양 설정 + 미리보기
struct SubtitleSection: View {
    @ObservedObject var pip: SubtitlePiPController
    @ObservedObject var settings: SubtitleSettings
    @ObservedObject var translation: TranslationEngine

    var body: some View {
        Section {
            // 미리보기 = 실제 PiP 창에 들어가는 그림. 이 레이어가 화면에 있어야 PiP를 시작할 수 있습니다.
            SampleBufferLayerView(layer: pip.displayLayer)
                .frame(height: 90)
                .listRowInsets(EdgeInsets())
                .onAppear { pip.setUp() }

            Button {
                pip.toggle()
            } label: {
                Label(pip.isActive ? "자막 창(PiP) 끄기" : "자막 창(PiP) 켜기",
                      systemImage: pip.isActive ? "captions.bubble.fill" : "captions.bubble")
            }
            .disabled(!pip.isPossible && !pip.isActive)
            if !pip.isPossible && !pip.isActive {
                Text("PiP 준비 중… 잠시 기다려도 안 켜지면 앱을 다시 실행해 주세요.").font(.caption).foregroundStyle(.secondary)
            }
            if let error = pip.lastError {
                Text(error).font(.caption).foregroundStyle(.red)
            }
            HStack {
                Text("미리 번역(임시 문장)").font(.caption); Spacer()
                Text("\(translation.previewCount)회").font(.caption).foregroundStyle(.secondary)
            }
        } header: {
            Text("Phase 4 · 영상 위 자막 창")
        } footer: {
            Text("자막 창을 켠 뒤 Safari로 가서 영상을 일반 또는 전체 화면으로 재생하세요. iPhone은 PiP 창이 하나만 뜨므로 Safari 영상은 PiP로 만들지 마세요. 자막 창은 손가락으로 원하는 곳으로 옮기고, 두 손가락으로 크기를 바꿀 수 있습니다. iOS 제약으로 자막 창은 투명하게 만들 수 없어, 배경색이 창 전체에 칠해집니다.")
        }

        Section("자막 설정") {
            Picker("위치 (자막 창 안)", selection: $settings.style.position) {
                Text("아래").tag(SubtitleStyle.Position.bottom)
                Text("가운데").tag(SubtitleStyle.Position.middle)
                Text("위").tag(SubtitleStyle.Position.top)
            }
            .pickerStyle(.segmented)
            VStack(alignment: .leading) {
                Text("글자 크기 \(Int(settings.style.fontSize))pt").font(.caption)
                Slider(value: $settings.style.fontSize, in: SubtitleStyle.fontRange, step: 1)
            }
            Stepper("최대 줄 수: \(settings.style.maxLines)줄", value: $settings.style.maxLines, in: 1...2)
            ColorPicker("글자색", selection: colorBinding(\.textColor), supportsOpacity: false)
            ColorPicker("배경색", selection: colorBinding(\.backgroundColor), supportsOpacity: false)
            VStack(alignment: .leading) {
                Text("배경 불투명도 \(Int(settings.style.backgroundOpacity * 100))%").font(.caption)
                Slider(value: $settings.style.backgroundOpacity, in: 0...1, step: 0.05)
            }
            Button("기본값으로 되돌리기", role: .destructive) { settings.reset() }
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
