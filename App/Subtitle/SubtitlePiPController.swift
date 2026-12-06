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
    private var lines: [String] = []
    private var canvasHeight: CGFloat = 360
    /// 말이 없을 때 보여줄 표시 (사용자 요청: 안내 문구 대신 점만)
    private let placeholder = "…"
    /// 가로 영상용 넓고 얇은 창인지
    private var wide = false
    private var orientationTimer: Timer?
    private var pendingWide: Bool?
    private var pendingSince = Date()
    /// 그리기 횟수 제한 (초당 최대 약 8번) — 시스템 PiP 창에 프레임을 너무 자주 보내지 않게
    private var lastRenderAt = Date.distantPast
    private var renderScheduled = false
    private let minRenderInterval: TimeInterval = 0.12
    /// 자막 창 모양 선택: 자동(기기 방향), 세로용, 가로용
    private var shape: SubtitleWindowShape = .auto

    override init() {
        super.init()
        displayLayer.videoGravity = .resizeAspect
        displayLayer.backgroundColor = UIColor.black.cgColor
        UIDevice.current.beginGeneratingDeviceOrientationNotifications()
        NotificationCenter.default.addObserver(self, selector: #selector(deviceOrientationDidChange),
                                               name: UIDevice.orientationDidChangeNotification, object: nil)
        // 백그라운드에서 알림이 늦을 수 있어 1초마다 한 번 더 확인 (값이 같으면 아무것도 안 함)
        orientationTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.updateShape(force: false)
        }
    }

    func apply(shape newShape: SubtitleWindowShape) {
        DispatchQueue.main.async {
            self.shape = newShape
            self.updateShape(force: true)
        }
    }

    @objc private func deviceOrientationDidChange() { updateShape(force: false) }

    private func updateShape(force: Bool) {
        let newWide: Bool
        switch shape {
        case .portrait: newWide = false
        case .landscape: newWide = true
        case .auto:
            let o = UIDevice.current.orientation
            if o.isLandscape { newWide = true } else if o.isPortrait { newWide = false } else { newWide = wide } // 평평하게 놓으면 유지
        }
        guard force || newWide != wide else { pendingWide = nil; return }
        if !force {
            // 방향이 1.5초 이상 그대로일 때만 창 모양을 바꿈 (흔들릴 때마다 시스템 PiP 창 크기가 계속 바뀌지 않게)
            if pendingWide != newWide { pendingWide = newWide; pendingSince = Date(); return }
            guard Date().timeIntervalSince(pendingSince) >= 1.5 else { return }
        }
        pendingWide = nil
        wide = newWide
        render()
    }

    /// 화면에 레이어가 붙은 뒤 한 번 호출합니다.
    func setUp() {
        guard pip == nil else { return }
        guard AVPictureInPictureController.isPictureInPictureSupported() else {
            lastError = L("이 기기는 PiP(화면 속 화면)를 지원하지 않습니다")
            return
        }
        render()
        let source = AVPictureInPictureController.ContentSource(sampleBufferDisplayLayer: displayLayer,
                                                                playbackDelegate: self)
        let controller = AVPictureInPictureController(contentSource: source)
        controller.delegate = self
        controller.requiresLinearPlayback = true          // 재생/건너뛰기 버튼 숨김
        // 시작 전에는 앱을 나가도 PiP가 뜨지 않게 꺼 둠. 시작을 누른 뒤에만 켬 (setAutoStart)
        controller.canStartPictureInPictureAutomaticallyFromInline = autoStart
        pip = controller
        possibleObservation = controller.observe(\.isPictureInPicturePossible, options: [.initial, .new]) { [weak self] c, _ in
            DispatchQueue.main.async { self?.isPossible = c.isPictureInPicturePossible }
        }
    }

    /// 자막이 켜져 있는 동안만 "앱을 나가면 자동으로 자막 창 띄우기"를 허용
    private var autoStart = false
    fileprivate var retriedStart = false
    func setAutoStart(_ on: Bool) {
        autoStart = on
        pip?.canStartPictureInPictureAutomaticallyFromInline = on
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
        // 자막을 끄면 오디오 세션도 놓아줌 (쓰지 않는 동안 시스템 자원을 붙잡고 있지 않게)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self, !self.autoStart, !(self.pip?.isPictureInPictureActive ?? false) else { return }
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    /// 자막 줄 갱신: 앞쪽 줄은 이전 문장(흐리게), 마지막 줄은 지금 말하는 문장
    func update(lines newLines: [String]) {
        DispatchQueue.main.async {
            guard newLines != self.lines else { return }   // 같은 내용이면 다시 그리지 않음(배터리 절약)
            self.lines = newLines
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
            lastError = L("오디오 세션 설정 실패: %@", error.localizedDescription)
        }
    }

    // MARK: - 그리기

    private func render() {
        let wait = minRenderInterval - Date().timeIntervalSince(lastRenderAt)
        guard wait <= 0 else {
            if !renderScheduled {
                renderScheduled = true
                DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in
                    self?.renderScheduled = false
                    self?.render()
                }
            }
            return
        }
        lastRenderAt = Date()
        let isPlaceholder = lines.isEmpty
        guard let image = Self.drawSubtitle(lines: isPlaceholder ? [placeholder] : lines, style: style,
                                            dim: isPlaceholder, wide: wide, height: &canvasHeight),
              let buffer = Self.sampleBuffer(from: image) else { return }
        let renderer = displayLayer.sampleBufferRenderer   // iOS 18+ 권장 방식
        if renderer.status == .failed { renderer.flush() }
        renderer.enqueue(buffer)
    }

    /// 자막 글자를 그림으로 만듭니다.
    /// 실시간 자막처럼 최신 문장이 아래에 오고, 공간이 모자라면 오래된 문장부터 위로 밀려 사라집니다.
    static func drawSubtitle(lines: [String], style: SubtitleStyle, dim: Bool, wide: Bool, height: inout CGFloat) -> CGImage? {
        let fontSize = CGFloat(style.fontSize) * fontScale
        let font = UIFont.systemFont(ofSize: fontSize, weight: .semibold)
        let lineHeight = font.lineHeight * 1.15
        let padding = fontSize * 0.5
        // 가로 영상: 넓고 얇은 띠 모양 창. 줄 수와 가로:세로 비율은 사용자가 설정(기본 1줄, 12:1).
        // iOS가 PiP 최대 크기를 제한하므로, 비율이 넓을수록 화면 폭을 더 쓰고 낮을수록 창이 커 보임.
        let maxLines = CGFloat(wide ? style.landscapeLines : style.maxLines)
        let canvasHeight = ceil(lineHeight * maxLines + padding * 1.2)
        let width = wide ? min(2048, max(canvasWidth, ceil(canvasHeight * CGFloat(style.landscapeAspect)))) : canvasWidth
        let canvas = CGSize(width: width, height: canvasHeight)
        height = canvas.height

        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = (style.alignment == .center || (wide && style.landscapeLines == 1)) ? .center : .left
        paragraph.lineBreakMode = .byWordWrapping
        paragraph.lineSpacing = lineHeight - font.lineHeight
        let base = style.textColor.uiColor
        let maxTextWidth = canvas.width - padding * 2.4
        let maxTextHeight = lineHeight * maxLines + 1

        func attributed(_ items: [String]) -> NSAttributedString {
            let out = NSMutableAttributedString()
            for (i, item) in items.enumerated() {
                let isCurrent = i == items.count - 1
                let alpha: CGFloat = dim ? 0.5 : (isCurrent ? CGFloat(style.textColor.a) : 0.6)
                out.append(NSAttributedString(string: (i > 0 ? "\n" : "") + item, attributes: [
                    .font: font, .foregroundColor: base.withAlphaComponent(alpha), .paragraphStyle: paragraph,
                ]))
            }
            return out
        }
        func measure(_ a: NSAttributedString) -> CGFloat {
            ceil(a.boundingRect(with: CGSize(width: maxTextWidth, height: .greatestFiniteMagnitude),
                                options: [.usesLineFragmentOrigin], context: nil).height)
        }

        // 1) 넘치면 오래된 문장부터 버림  2) 그래도 넘치면 지금 문장의 앞부분을 잘라 최신 내용이 보이게 함
        var items = lines
        while items.count > 1, measure(attributed(items)) > maxTextHeight { items.removeFirst() }
        if let current = items.last, measure(attributed(items)) > maxTextHeight {
            var low = 0, high = current.count
            while low < high {
                let mid = (low + high) / 2
                let candidate = "…" + String(current.suffix(current.count - mid))
                if measure(attributed([candidate])) > maxTextHeight { low = mid + 1 } else { high = mid }
            }
            items = ["…" + String(current.suffix(current.count - low))]
        }
        let text = attributed(items)
        let textHeight = min(measure(text), canvas.height)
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
            // PiP 창은 투명하게 보이지 않음(실기기 확인) → 검은 바탕 위에 배경색을 진하기만큼 칠함
            UIColor.black.setFill()
            ctx.fill(CGRect(origin: .zero, size: canvas))
            style.backgroundColor.uiColor.withAlphaComponent(CGFloat(style.backgroundOpacity)).setFill()
            ctx.fill(CGRect(origin: .zero, size: canvas))
            text.draw(with: CGRect(x: (canvas.width - maxTextWidth) / 2, y: y, width: maxTextWidth, height: textHeight),
                      options: [.usesLineFragmentOrigin], context: nil)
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
        DispatchQueue.main.async { self.isActive = true; self.lastError = nil; self.retriedStart = false }
    }

    func pictureInPictureControllerDidStopPictureInPicture(_ controller: AVPictureInPictureController) {
        DispatchQueue.main.async { self.isActive = false }
    }

    func pictureInPictureController(_ controller: AVPictureInPictureController,
                                    failedToStartPictureInPictureWithError error: Error) {
        DispatchQueue.main.async {
            // 방송 화면이 막 닫히는 중이면 실패할 수 있어 1초 뒤 한 번만 다시 시도
            if !self.retriedStart, UIApplication.shared.applicationState == .active {
                self.retriedStart = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.start() }
                return
            }
            self.lastError = L("자막 창을 띄우지 못했어요. '자막 창 다시 띄우기'를 눌러 주세요.")
        }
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
        case .auto: return L("자동")
        case .portrait: return L("세로 보기")
        case .landscape: return L("가로 보기")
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
