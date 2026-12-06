// swift-tools-version:5.9
// CaptureCore: 플랫폼 의존성이 없는 순수 Swift 로직 (오디오 레벨 계산, 타임스탬프 간격 감지,
// 프로세스 간 전송 프레임 인코딩/디코딩, 캡처 통계). macOS에서 `swift test`로 단위 테스트 가능.
import PackageDescription

let package = Package(
    name: "CaptureCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "CaptureCore", targets: ["CaptureCore"])],
    targets: [
        .target(name: "CaptureCore"),
        .testTarget(name: "CaptureCoreTests", dependencies: ["CaptureCore"]),
    ]
)
