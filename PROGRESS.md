# PROGRESS

## 2026-12-04 — Phase 0 완료, Phase 1 코드 작성

### 완료한 작업
- 작업 저장소 확인: 비어 있는 저장소(커밋 없음)에서 시작.
- 개발 환경 확인: 클라우드 Linux, Xcode·Swift 없음, iPhone 없음 → iOS 빌드/기기 테스트 불가. GitHub Actions macOS 컴파일 확인으로 대체.
- 참고 저장소 8곳 실제 클론·소스·라이선스·커밋 확인 → [REFERENCES.md](REFERENCES.md).
- Apple 공식 문서 확인: SpeechAnalyzer, SpeechTranscriber, TranslationSession, ReplayKit, **iOS 27 ScreenCaptureKit**.
- 타당성 보고서 작성 → [docs/FEASIBILITY_REPORT.md](docs/FEASIBILITY_REPORT.md).
- Phase 1 오디오 캡처 PoC 코드 작성 (iOS 26 ReplayKit 경로 + iOS 27 ScreenCaptureKit 경로).

### 추가/수정한 파일과 이유

| 파일 | 이유 |
|---|---|
| `Packages/CaptureCore/*` | 기기 없이도 테스트 가능한 순수 로직 분리 (음량, 끊김 감지, 전송 프레임, 상한 대기열, 통계) + 단위 테스트 |
| `Shared/AudioSampleConverter.swift` | CMSampleBuffer → 16 kHz mono Int16 (음성 인식 입력 형식) |
| `Shared/MemoryFootprint.swift` | 확장 메모리 50 MB 한도 감시 |
| `BroadcastExtension/SampleHandler.swift` | iOS 26 ReplayKit 앱오디오 수신, 영상·마이크 폐기 |
| `App/LoopbackReceiver.swift` | 확장 → 앱 로컬 수신 |
| `App/ScreenCaptureKitAudioSource.swift` | iOS 27 앱 내부 오디오 캡처 (확장 불필요) |
| `App/CaptureDashboardView.swift`, `CaptureDashboardModel.swift`, `BroadcastPickerView.swift`, `LiveSubtitleApp.swift` | Phase 1 측정 화면 |
| `project.yml`, `scripts/generate-wire-key.sh` | Mac에서 Xcode 프로젝트 생성, 빌드별 인증 키 |
| `.github/workflows/ios-build.yml` | macOS 클라우드에서 단위 테스트 + 컴파일 자동 확인 |
| 문서 6종 + 보고서 | 요구사항 15장 |

### 성공한 테스트
- `project.yml`, 워크플로 YAML 문법 검사 (Linux, Python yaml) — 통과.
- GitHub Actions macOS (Xcode 26.6, iOS SDK 26.5), 2026-12-04: CaptureCore 단위 테스트 10개 통과, 앱 + 방송 확장 빌드 성공(Simulator SDK, Device SDK, 서명 없음). [실행 기록](https://github.com/Humph92Y/website_translator/actions/runs/47365043222)
- 주의: CI의 SDK가 iOS 26.5라서 iOS 27 ScreenCaptureKit 코드는 Xcode 27에서 따로 컴파일 확인이 필요합니다.

### 실패한 테스트
- 없음 (실기기 테스트는 아직 수행하지 않음).

### 2026-12-04 오후 — Phase 1 실기기 통과, Phase 2 코드 작성
- 실기기 1차: 앱 오디오 수신 성공, 그러나 -56 dBFS 거의 무음 → ReplayKit 앱 오디오가 **빅엔디언 Int16**임을 확인, `RawPCMDecoder`로 수정.
- 실기기 2차 (AirPods 착용): 원본 최대 -10 dBFS, 48초 수신, 끊김 0, 메모리 최대 7.3 MB, Safari 재생 끊김 없음(사용자 확인) → **Phase 1 통과**.
- 사용자 결정: 영상 언어는 **직접 선택**(자동 감지 없음, 발열 방지). 주 사용: 일본어·영어 영상 → 한국어 자막.
- Phase 2 코드: `App/Speech/` (SpeechAnalyzer + SpeechTranscriber, volatile/final 표시, 첫 결과·확정 지연 측정). CI 빌드 통과, 실기기 미검증.
- 인텔 Mac(Homebrew 불가) 대응: Xcode 프로젝트 커밋, 개인 설정은 `Config/Local.xcconfig`, 업데이트는 `scripts/update.sh`.

### 요구사항 추가 (2026-12-04, 사용자 요청)
- 자막 **위치·크기·글자 색·배경(색, 투명도)** 선택 기능 → `SubtitleStyle` 설정 모델과 단위 테스트를 먼저 추가했습니다. 화면(UI)은 Phase 4에서 만듭니다.

### 다음 단계
1. Mac 설치 안내 작성 → [docs/INSTALL_MAC.md](docs/INSTALL_MAC.md).
2. **실기기 Phase 1 테스트** (Mac + iPhone 필요) → TEST_REPORT.md 기록.
3. Phase 1 통과 시 Phase 2: SpeechAnalyzer 일본어 인식 연결 (`App/Speech/`).

### 2026-12-04 오후 — Phase 2 실기기 통과, Phase 3 코드 작성
- Phase 2: 일본어 인식 정상(확정 4문장), 단 확정 지연 평균 6.9초/최대 11.7초 → 개선 과제.
- Phase 3: `App/Translation/` (TranslationSession(installedSource:target:), 확정 문장만 번역, 최대 3개 대기·밀리면 건너뜀). CI 통과, 실기기 미검증.
- 다음: 사용자 Phase 3 실기기 테스트 → Phase 4 PiP 자막 + 설정 + 지연 개선.

### 2026-12-04 오후 — Phase 3 실기기 통과, Phase 4 코드 작성
- Phase 3 실기기: 일본어→한국어 번역 자연스러움, 평균 231 ms, 건너뜀 0, 전송 폐기 0. 병목은 인식 확정 지연(평균 10.4초/최대 18.3초).
- Phase 4 코드(CI 빌드 통과, 실기기 미검증):
  - 지연: SpeechTranscriber `.fastResults` 추가(Apple progressiveTranscription 프리셋 조합), 임시 문장 마지막 부분(최대 60자)을 0.7초 간격으로 미리 번역해 자막에 먼저 표시. 확정 문장이 오면 확정 번역으로 교체. 5초간 새 말이 없으면 자막 지움.
  - PiP 자막 창: `App/Subtitle/SubtitlePiPController.swift` (AVSampleBufferDisplayLayer + AVPictureInPictureController, Osu SubtitlePicture 방식). 오디오 세션 `.playback + .mixWithOthers`, UIBackgroundModes `audio` 추가.
  - 자막 설정: 위치(창 안 위/가운데/아래), 글자 크기, 최대 줄 수, 글자색, 배경색, 배경 불투명도. 기기 안(UserDefaults)에만 저장.
