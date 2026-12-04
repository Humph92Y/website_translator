import AVFoundation
import AVKit
import CaptureCore
import CoreMedia
import UIKit

/// Phase 4: 번역 자막을 iOS 화면 속 화면(PiP) 창에 그립니다.
/// - 자막 글자를 그림(픽셀 버퍼)으로 만들어 AVSampleBufferDisplayLayer에 넣고, 그 레이어를 PiP로 띄웁니다.
///   (Osu 프로젝트의 SubtitlePicture 방식과 같은 원리, MIT)
/// - PiP 창은 다른 앱(Safari) 위에 떠 있고, PiP가 켜져 있는 동안 iOS가 이 앱을 계속 실행시켜 줍니다.
/// - iPhone에서는 PiP 창이 한 번에 하나뿐이므로, Safari 영상은 PiP가 아닌 일반/전체 화면으로 재생해야 합니다.
final class SubtitlePiPController: NSObject, ObservableObject {
    /// PiP 창의 내용 크기(픽셀). 가로로 긴 자막 띠 모양.
    static let canvasWidth: CGFloat = 1280
    /// 설정의 글자 크기(pt)를 PiP 창 크기에 맞게 키우는 비율 (PiP 창은 화면 폭의 약 1/4~2/3로 줄어 보임)
    static let fontScale: CGFloat = 3.2

    let displayLayer = AVSampleBufferDisplayLayer()
    @Published private(set) var isPossible = false
    @Published private(set) var isActive = false
    @Published private(set) var lastError: String?

    private var pip: AVPictureInPictureController?
    private var possibleObservation: NSKeyValueObservation?
    private var style = SubtitleStyle.default
    private var text = ""
    private var canvasHeight: CGFloat = 360
    private let placeholder = "자막 대기 중…"

    override init() {
        super.init()
        displayLayer.videoGravity = .resizeAspect
        displayLayer.backgroundColor = UIColor.black.cgColor
    }

    /// 화면에 레이어가 붙은 뒤 한 번 호출합니다.
    func setUp() {
        guard pip == nil else { return }
        guard AVPictureInPictureController.isPictureInPictureSupported() else {
            lastError = "이 기기는 PiP(화면 속 화면)를 지원하지 않습니다"
            return
        }
        activateAudioSession()
        render()
        let source = AVPictureInPictureController.ContentSource(sampleBufferDisplayLayer: displayLayer,
                                                                playbackDelegate: self)
        let controller = AVPictureInPictureController(contentSource: source)
        controller.delegate = self
        controller.requiresLinearPlayback = true          // 재생/건너뛰기 버튼 숨김
        controller.canStartPictureInPictureAutomaticallyFromInline = true // 앱을 나가면 자동으로 PiP 시작
        pip = controller
        possibleObservation = controller.observe(\.isPictureInPicturePossible, options: [.initial, .new]) { [weak self] c, _ in
            DispatchQueue.main.async { self?.isPossible = c.isPictureInPicturePossible }
        }
    }

    func toggle() {
        guard let pip else { setUp(); return }
        if pip.isPictureInPictureActive {
            pip.stopPictureInPicture()
        } else {
            activateAudioSession()
            render()
            pip.startPictureInPicture()
        }
    }

    func update(text newText: String) {
        DispatchQueue.main.async {
            self.text = newText
            self.render()
        }
    }

    func apply(style newStyle: SubtitleStyle) {
        DispatchQueue.main.async {
            self.style = newStyle
            self.render()
        }
    }

    /// PiP는 오디오 세션이 있어야 동작합니다. 다른 앱(Safari) 소리를 끊지 않도록 섞어 쓰기로 설정.
    /// 이 앱은 소리를 재생하지 않고, 마이크도 쓰지 않습니다.
    private func activateAudioSession() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .moviePlayback, options: [.mixWithOthers])
            try session.setActive(true)
        } catch {
            lastError = "오디오 세션 설정 실패: \(error.localizedDescription)"
        }
    }

    // MARK: - 그리기

    private func render() {
        let shown = text.isEmpty ? placeholder : text
        let isPlaceholder = text.isEmpty
        guard let image = Self.drawSubtitle(shown, style: style, dim: isPlaceholder, height: &canvasHeight),
              let buffer = Self.sampleBuffer(from: image) else { return }
        if displayLayer.status == .failed { displayLayer.flush() }
        displayLayer.enqueue(buffer)
    }

    /// 자막 글자를 그림으로 만듭니다. 길면 마지막 줄들(최대 maxLines)만 남깁니다.
    static func drawSubtitle(_ text: String, style: SubtitleStyle, dim: Bool, height: inout CGFloat) -> CGImage? {
        let fontSize = CGFloat(style.fontSize) * fontScale
        let font = UIFont.systemFont(ofSize: fontSize, weight: .semibold)
        let lineHeight = font.lineHeight * 1.15
        let padding = fontSize * 0.45
        let maxLines = CGFloat(style.maxLines)
        // 창 높이: 최대 줄 수 + 위치(위/가운데/아래)가 보이도록 한 줄 여유
        let canvas = CGSize(width: canvasWidth, height: ceil(lineHeight * (maxLines + 1) + padding * 2))
        height = canvas.height

        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineBreakMode = .byWordWrapping
        let color = style.textColor.uiColor.withAlphaComponent(dim ? 0.5 : CGFloat(style.textColor.a))
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color, .paragraphStyle: paragraph]
        let maxTextWidth = canvas.width - padding * 4
        let maxTextHeight = lineHeight * maxLines + 1

        // 넘치면 앞부분을 잘라 최신 내용이 보이게 함
        var visible = text
        func measure(_ s: String) -> CGRect {
            (s as NSString).boundingRect(with: CGSize(width: maxTextWidth, height: .greatestFiniteMagnitude),
                                         options: [.usesLineFragmentOrigin], attributes: attributes, context: nil)
        }
        if measure(visible).height > maxTextHeight {
            var low = 0, high = text.count
            while low < high {
                let mid = (low + high) / 2
                if measure("…" + String(text.suffix(text.count - mid))).height > maxTextHeight { low = mid + 1 } else { high = mid }
            }
            visible = "…" + String(text.suffix(text.count - low))
        }
        let textRect = measure(visible)
        let box = CGSize(width: min(canvas.width, ceil(textRect.width) + padding * 2),
                         height: ceil(textRect.height) + padding)
        let y: CGFloat
        switch style.position {
        case .top: y = padding * 0.5
        case .middle: y = (canvas.height - box.height) / 2
        case .bottom: y = canvas.height - box.height - padding * 0.5
        }
        let boxRect = CGRect(x: (canvas.width - box.width) / 2, y: y, width: box.width, height: box.height)

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let image = UIGraphicsImageRenderer(size: canvas, format: format).image { ctx in
            UIColor.clear.setFill()
            ctx.fill(CGRect(origin: .zero, size: canvas))
            style.backgroundColor.uiColor.withAlphaComponent(CGFloat(style.backgroundOpacity)).setFill()
            UIBezierPath(roundedRect: boxRect, cornerRadius: padding * 0.6).fill()
            let drawRect = CGRect(x: (canvas.width - maxTextWidth) / 2, y: boxRect.minY + padding / 2,
                                  width: maxTextWidth, height: ceil(textRect.height))
            (visible as NSString).draw(with: drawRect, options: [.usesLineFragmentOrigin], attributes: attributes, context: nil)
        }
        return image.cgImage
    }

    /// 그림 → 픽셀 버퍼 → CMSampleBuffer (즉시 표시)
    static func sampleBuffer(from image: CGImage) -> CMSampleBuffer? {
        let width = image.width, height = image.height
        var pixelBuffer: CVPixelBuffer?
        let attrs: [CFString: Any] = [
            kCVPixelBufferCGImageCompatibilityKey: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey: true,
            kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary,
        ]
        guard CVPixelBufferCreate(kCFAllocatorDefault, width, height, kCVPixelFormatType_32BGRA,
                                  attrs as CFDictionary, &pixelBuffer) == kCVReturnSuccess,
              let pixelBuffer else { return nil }
        CVPixelBufferLockBaseAddress(pixelBuffer, [])
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, []) }
        guard let context = CGContext(data: CVPixelBufferGetBaseAddress(pixelBuffer), width: width, height: height,
                                      bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(pixelBuffer),
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        else { return nil }
        context.clear(CGRect(x: 0, y: 0, width: width, height: height))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))

        var formatDescription: CMVideoFormatDescription?
        guard CMVideoFormatDescriptionCreateForImageBuffer(allocator: kCFAllocatorDefault, imageBuffer: pixelBuffer,
                                                           formatDescriptionOut: &formatDescription) == noErr,
              let formatDescription else { return nil }
        var timing = CMSampleTimingInfo(duration: .invalid,
                                        presentationTimeStamp: CMClockGetTime(CMClockGetHostTimeClock()),
                                        decodeTimeStamp: .invalid)
        var sampleBuffer: CMSampleBuffer?
        guard CMSampleBufferCreateReadyWithImageBuffer(allocator: kCFAllocatorDefault, imageBuffer: pixelBuffer,
                                                       formatDescription: formatDescription, sampleTiming: &timing,
                                                       sampleBufferOut: &sampleBuffer) == noErr,
              let sampleBuffer else { return nil }
        if let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: true),
           CFArrayGetCount(attachments) > 0 {
            let dict = unsafeBitCast(CFArrayGetValueAtIndex(attachments, 0), to: CFMutableDictionary.self)
            CFDictionarySetValue(dict, Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(),
                                 Unmanaged.passUnretained(kCFBooleanTrue).toOpaque())
        }
        return sampleBuffer
    }
}

// MARK: - PiP 델리게이트 (재생 컨트롤이 없는 "항상 재생 중" 콘텐츠로 보고)

extension SubtitlePiPController: AVPictureInPictureControllerDelegate {
    func pictureInPictureControllerDidStartPictureInPicture(_ controller: AVPictureInPictureController) {
        DispatchQueue.main.async { self.isActive = true; self.lastError = nil }
    }

    func pictureInPictureControllerDidStopPictureInPicture(_ controller: AVPictureInPictureController) {
        DispatchQueue.main.async { self.isActive = false }
    }

    func pictureInPictureController(_ controller: AVPictureInPictureController,
                                    failedToStartPictureInPictureWithError error: Error) {
        DispatchQueue.main.async { self.lastError = "PiP 시작 실패: \(error.localizedDescription)" }
    }
}

extension SubtitlePiPController: AVPictureInPictureSampleBufferPlaybackDelegate {
    func pictureInPictureController(_ controller: AVPictureInPictureController, setPlaying playing: Bool) {}

    func pictureInPictureControllerTimeRangeForPlayback(_ controller: AVPictureInPictureController) -> CMTimeRange {
        CMTimeRange(start: .negativeInfinity, duration: .positiveInfinity) // 실시간(라이브) 콘텐츠
    }

    func pictureInPictureControllerIsPlaybackPaused(_ controller: AVPictureInPictureController) -> Bool { false }

    func pictureInPictureController(_ controller: AVPictureInPictureController,
                                    didTransitionToRenderSize newRenderSize: CMVideoDimensions) {}

    func pictureInPictureController(_ controller: AVPictureInPictureController,
                                    skipByInterval skipInterval: CMTime,
                                    completion completionHandler: @escaping () -> Void) {
        completionHandler()
    }
}

extension SubtitleStyle.RGBA {
    var uiColor: UIColor { UIColor(red: r, green: g, blue: b, alpha: a) }
    init(_ color: UIColor) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        self.init(Double(r), Double(g), Double(b), Double(a))
    }
}
