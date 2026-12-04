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
    /// 말이 없을 때 보여줄 표시 (사용자 요청: 안내 문구 대신 점만)
    private let placeholder = "…"
    /// 가로 영상용 넓고 얇은 창인지
    private var wide = false
    private var orientationTimer: Timer?
    /// 자막 창 모양 선택: 자동(기기 방향), 세로용, 가로용
    private var shape: SubtitleWindowShape = .auto

    override init() {
        super.init()
        displayLayer.videoGravity = .resizeAspect
        displayLayer.backgroundColor = UIColor.black.cgColor
        UIDevice.current.beginGeneratingDeviceOrientationNotifications()
        NotificationCenter.default.addObserver(self, selector: #selector(orientationChanged),
                                               name: UIDevice.orientationDidChangeNotification, object: nil)
        // 백그라운드에서 알림이 늦을 수 있어 1초마다 한 번 더 확인 (값이 같으면 아무것도 안 함)
        orientationTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.orientationChanged()
        }
    }

    func apply(shape newShape: SubtitleWindowShape) {
        DispatchQueue.main.async {
            self.shape = newShape
            self.orientationChanged(force: true)
        }
    }

    @objc private func orientationChanged() { orientationChanged(force: false) }

    private func orientationChanged(force: Bool) {
        let newWide: Bool
        switch shape {
        case .portrait: newWide = false
        case .landscape: newWide = true
        case .auto:
            let o = UIDevice.current.orientation
            if o.isLandscape { newWide = true } else if o.isPortrait { newWide = false } else { newWide = wide } // 평평하게 놓으면 유지
        }
        guard force || newWide != wide else { return }
        wide = newWide
        render()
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

    func start() {
        guard let pip else { setUp(); return }
        guard !pip.isPictureInPictureActive else { return }
        activateAudioSession()
        render()
        pip.startPictureInPicture()
    }

    func stop() {
        pip?.stopPictureInPicture()
    }

    func update(text newText: String) {
        DispatchQueue.main.async {
            guard newText != self.text else { return }   // 같은 내용이면 다시 그리지 않음(배터리 절약)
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
        guard let image = Self.drawSubtitle(shown, style: style, dim: isPlaceholder, wide: wide, height: &canvasHeight),
              let buffer = Self.sampleBuffer(from: image) else { return }
        let renderer = displayLayer.sampleBufferRenderer   // iOS 18+ 권장 방식
        if renderer.status == .failed { renderer.flush() }
        renderer.enqueue(buffer)
    }

    /// 자막 글자를 그림으로 만듭니다. 길면 마지막 줄들(최대 maxLines)만 남깁니다.
    static func drawSubtitle(_ text: String, style: SubtitleStyle, dim: Bool, wide: Bool, height: inout CGFloat) -> CGImage? {
        let fontSize = CGFloat(style.fontSize) * fontScale
        let font = UIFont.systemFont(ofSize: fontSize, weight: .semibold)
        let lineHeight = font.lineHeight * 1.15
        let padding = fontSize * 0.45
        // 가로 영상: 한 줄짜리 넓고 얇은 창 (화면 양옆으로 길게 보이도록 가로세로 비율 약 8:1)
        let maxLines = wide ? 1 : CGFloat(style.maxLines)
        let canvasHeight = ceil(lineHeight * maxLines + padding * 1.2)
        let width = wide ? max(canvasWidth, ceil(canvasHeight * 8)) : canvasWidth
        // 창 높이를 최대 줄 수에 딱 맞춤 (실기기 테스트: 여유 줄이 영상을 불필요하게 가림)
        let canvas = CGSize(width: width, height: canvasHeight)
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
        let textHeight = ceil(textRect.height)
        // 위치: 글자가 최대 줄 수보다 적을 때 창 안에서 위/가운데/아래 정렬
        let y: CGFloat
        switch style.position {
        case .top: y = padding * 0.6
        case .middle: y = (canvas.height - textHeight) / 2
        case .bottom: y = canvas.height - textHeight - padding * 0.6
        }

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: canvas, format: format).image { ctx in
            // PiP 창은 투명하게 보이지 않음(실기기 확인) → 검은 바탕 위에 배경색을 불투명도만큼 칠함
            UIColor.black.setFill()
            ctx.fill(CGRect(origin: .zero, size: canvas))
            style.backgroundColor.uiColor.withAlphaComponent(CGFloat(style.backgroundOpacity)).setFill()
            ctx.fill(CGRect(origin: .zero, size: canvas))
            let drawRect = CGRect(x: (canvas.width - maxTextWidth) / 2, y: y, width: maxTextWidth, height: textHeight)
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

/// 자막 창 모양
enum SubtitleWindowShape: String, CaseIterable, Identifiable {
    case auto, portrait, landscape
    var id: String { rawValue }
    var title: String {
        switch self {
        case .auto: return "자동"
        case .portrait: return "세로 보기"
        case .landscape: return "가로 보기"
        }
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
