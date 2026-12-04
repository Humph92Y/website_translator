# ARCHITECTURE

## 1. 전체 구조

**선택: 네이티브 iOS 앱 + 시스템 오디오 캡처 + PiP 자막 창 (Option B)**
선정 이유는 [docs/FEASIBILITY_REPORT.md §6](docs/FEASIBILITY_REPORT.md#6-추천-아키텍처와-선정-이유) 참고.

```
┌──────────── iPhone ─────────────────────────────────────────────────────┐
│                                                                         │
│  Safari (영상 재생) ──소리──▶ iOS 시스템 캡처                              │
│                              │                                          │
│        ┌─────────────────────┴───────────────────────┐                  │
│        ▼ iOS 27+                                       ▼ iOS 26          │
│  ScreenCaptureKit (앱 프로세스 내부)      ReplayKit Broadcast Upload Ext.   │
│  App/ScreenCaptureKitAudioSource          BroadcastExtension/SampleHandler│
│        │                                       │  (별도 프로세스, ~50MB)   │
│        │                                       │  127.0.0.1 TCP          │
│        │                                       ▼                         │
│        │                               App/LoopbackReceiver              │
│        └──────────────┬────────────────────────┘                         │
│                       ▼                                                  │
│      16 kHz mono Int16 PCM + PTS (Shared/AudioSampleConverter)           │
│                       ▼                                                  │
│  [Phase 2] VAD/무음 감지 → SpeechAnalyzer + SpeechTranscriber(ja-JP 등)    │
│                       ▼   volatile(부분) / final(확정) 결과               │
│  [Phase 3] 확정 문장 큐 → TranslationSession(installedSource:target:)      │
│                       ▼                                                  │
│  [Phase 4] 자막 상태기계(중복 제거, 만료) → AVSampleBufferDisplayLayer → PiP │
└─────────────────────────────────────────────────────────────────────────┘
          외부 네트워크 전송 없음 (언어 팩 최초 다운로드 제외)
```

## 2. 컴포넌트별 역할

| 컴포넌트 | 위치 | 역할 | 상태 |
|---|---|---|---|
| CaptureCore (Swift Package) | `Packages/CaptureCore` | 음량(dBFS) 계산, 타임스탬프 끊김/역행 감지, 전송 프레임 인코딩, 상한 대기열, 통계 구조체 | ✅ 작성 + 단위 테스트 |
| AudioSampleConverter | `Shared/` | CMSampleBuffer → 16 kHz mono Int16 변환 | ✅ 작성 (기기 미검증) |
| MemoryFootprint | `Shared/` | 프로세스 메모리 측정 (확장 50 MB 감시) | ✅ 작성 |
| SampleHandler | `BroadcastExtension/` | iOS 26 ReplayKit 앱오디오 수신, 영상·마이크 폐기, 앱에 전달 | ✅ 작성 (기기 미검증) |
| LoopbackReceiver | `App/` | 확장 연결 수신, 키 인증, 통계·PCM 수신 | ✅ 작성 |
| ScreenCaptureKitAudioSource | `App/` | iOS 27 앱 내부 오디오 캡처 | ✅ 작성 (기기 미검증) |
| CaptureDashboardView/Model | `App/` | Phase 1 측정 화면 | ✅ 작성 |
| SpeechEngine | `App/Speech/` | SpeechAnalyzer 스트리밍 인식 | Phase 2 |
| TranslationEngine | `App/Translation/` | Apple Translation | Phase 3 |
| SubtitlePiP | `App/Subtitle/` | PiP 자막 창 (Osu `SubtitlePicture` 이식 예정) | Phase 4 |

## 3. Audio Data Flow

1. **수신**: ReplayKit `processSampleBuffer(_:with:)` 또는 ScreenCaptureKit `stream(_:didOutputSampleBuffer:of:)`.
   - `.audioApp` / `.audio`만 처리. `.video`/`.screen`, `.audioMic`/`.microphone`은 **내용을 읽지 않고** 개수만 셉니다.
   - ScreenCaptureKit 경로는 화면 출력 자체를 등록하지 않아 영상 프레임을 받지 않습니다.
2. **변환**: `AVAudioConverter`로 원본(보통 44.1/48 kHz 스테레오) → 16 kHz mono Int16. 샘플레이트·채널 변환을 동시에 수행.
3. **측정**: RMS/Peak dBFS, 무음 버퍼(-60 dBFS 미만), PTS 끊김(>0.25초)·역행.
4. **전달**: (iOS 26) `[종류][길이][본문]` 바이너리 프레임으로 127.0.0.1:49517에 전송. 앱이 키를 먼저 보내야 전송 시작. 대기열은 최대 약 3초 분량, 넘으면 오래된 것부터 폐기(backpressure).
5. **저장**: 없음. 디스크에 오디오를 쓰지 않습니다.

## 4. Speech Recognition Flow (Phase 2 설계)

- `SpeechTranscriber.isAvailable` 확인 → 불가 시 `DictationTranscriber`로 대체.
- `AssetInventory`로 언어 모델 설치 상태 확인 → 필요 시 다운로드 요청.
- `SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith:)`로 입력 형식 확인 → 필요 시 `AnalyzerInputConverter`.
- `prepareToAnalyze(in:)`로 예열(첫 결과 지연 감소).
- 결과 스트림: volatile(바뀔 수 있는 부분 결과) → final(확정). **final만 번역 큐로.**
- 무음이 길면 `finalize(through:)`로 강제 확정.

## 5. Translation Flow (Phase 3 설계)

- `LanguageAvailability().status(from:to:)` → `.installed`/`.supported`(다운로드 필요)/`.unsupported`.
- 다운로드는 SwiftUI `.translationTask` 또는 `prepareTranslation()`의 시스템 동의 화면.
- 실행 중에는 `TranslationSession(installedSource:target:)` (UI 불필요, iOS 26).
- 직렬 큐: 한 번에 하나, 새 문장이 쌓이면 오래된 미번역 문장은 폐기(최신 우선).
- 동일 문장 재번역 방지(최근 N개 해시).

## 6. Subtitle Rendering Flow (Phase 4 설계)

- 한국어 번역문만, 1~2줄, 하단 중앙, 흰 글씨 + 검은 반투명 배경.
- `AVPictureInPictureController(contentSource: .init(sampleBufferDisplayLayer:playbackDelegate:))`로 텍스트를 프레임으로 그려 PiP에 표시 (Osu 방식, 실기기 검증 사례 있음).
- 표시 규칙: 최소 표시 시간, 일정 시간 무음이면 숨김, 같은 문장 재표시 금지.
- 사용자 설정 (`CaptureCore/SubtitleStyle.swift`, 앱에 저장):
  - **글자 크기** 14~48pt
  - **글자 색** (흰색·노랑·하늘·초록 등 프리셋 + 직접 선택)
  - **배경 색** + **배경 투명도** 0~100%
  - **위치**: 하단/가운데/상단 (PiP 창 안에서의 위치)
  - 최대 줄 수 1~2줄
- PiP 창 자체는 iOS가 관리합니다: 사용자가 손가락으로 **화면 아무 모서리로 끌어 옮기고, 두 손가락으로 크기를 조절**할 수 있지만, 앱이 화면상 절대 위치를 지정할 수는 없습니다 ✅(시스템 동작).

## 7. 아키텍처 선정 이유 요약

| 옵션 | 판정 | 핵심 이유 |
|---|---|---|
| A. Safari 확장 | ✗ | 교차 출처·HLS 영상에서 오디오 PCM을 얻을 수 없음, 앱→확장 실시간 푸시 불가(iOS) |
| B. 네이티브 + 시스템 캡처 + PiP | ✅ 채택 | 웹사이트 구조와 무관, Osu 실기기 선례, Apple 기기 내 인식·번역 사용 가능 |
| C. 하이브리드 | 보류 | B의 MVP 완성 후 Safari 내 자막 표시를 재검토 |
