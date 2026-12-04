# Phase 0 기술 타당성 보고서 — iPhone 실시간 번역 자막

작성일: 2026-12-04 · 작성 환경: 클라우드 Linux (Xcode·iPhone 없음)

> **읽는 법**: 각 항목은 "결론 → 근거 → 주의할 점" 순서입니다.
> 표기 규칙 — ✅ 공식 문서나 실제 소스코드로 확인함 · 🟡 개발자 포럼/제3자 자료로만 확인함 · ❓ 실기기 테스트 전까지 알 수 없음

---

## 한 장 요약 (바쁘신 분용)

| 질문 | 답 |
|---|---|
| 만들 수 있나? | **가능성이 높습니다.** 다만 "Safari 확장 프로그램"이 아니라 **별도 iPhone 앱 + 떠 있는 자막 창(PiP)** 형태가 현실적입니다. |
| 유료 API 없이? | **예.** 음성 인식·번역 모두 Apple이 iPhone에 내장한 무료 기능(iOS 26 이상)으로 가능합니다. |
| 일본어 → 한국어? | Apple 번역 기능은 일본어·한국어를 지원합니다 ✅. 실제 품질은 ❓ (기기 테스트 필요). |
| 기반으로 쓸 코드? | **Osu**(MIT 라이선스)가 가장 가깝고 재사용 가능합니다. 이미 "다른 앱 소리 캡처 → 기기 내 인식 → 기기 내 번역 → PiP 자막"을 실기기에서 2분간 동작시킨 기록이 있습니다. |
| 가장 큰 변수 | ① 2026년 9월 나온 **iOS 27에서 화면 캡처 방식이 바뀜**(ScreenCaptureKit 도입) — 오히려 유리할 수 있음 ② 영상과 자막의 정확한 동기화는 구조적으로 어려움 ③ DRM(유료 OTT) 영상은 보장 불가 |
| 비용 | API 비용 0원. 단, 앱을 iPhone에 설치하려면 **Mac 1대 + Xcode(무료)** 가 필요. 무료 Apple 계정은 7일마다 재설치, 연 $99 개발자 계정이면 1년 유지 + TestFlight 가능. |
| 지금 한 일 | 분석 완료, 문서 작성, **Phase 1 오디오 캡처 테스트 앱 코드 작성**(컴파일은 GitHub의 macOS 클라우드에서 확인 예정, 실기기 테스트는 아직 안 됨). |

---

## 1. 가장 적합한 기존 GitHub 저장소

**결론: [yuxino/osu](https://github.com/yuxino/osu) — MIT 라이선스, 2026-09-28 최종 커밋, 52개 커밋.**

근거 (소스코드 직접 확인 ✅):
- `native/ios/SampleHandler.swift` — ReplayKit 방송 확장에서 **앱 오디오(.audioApp)만** 받고, 영상·마이크 버퍼는 버림. 16 kHz mono로 변환.
- `native/ios/AudioReceiver.swift` — 확장 → 앱 전달을 **127.0.0.1 로컬 TCP**로 처리 (App Group 미사용).
- `native/ios/MimiPrototypeController.swift` — `SFSpeechRecognizer` + `requiresOnDeviceRecognition = true`(기기 내 인식 강제), `TranslationSession(installedSource:target:)`(기기 내 번역, iOS 26).
- `native/ios/SubtitlePicture.swift` — `AVSampleBufferDisplayLayer` 기반 **PiP 자막 창**.
- `docs/iphone-prototype.md` — iPhone 17 / iOS 26.4 실기기에서 **약 2분간 다른 앱 소리 수신·인식·번역·PiP 표시** 기록 (영어 고정 음원, 정확도·지연은 미측정이라고 스스로 명시).

단점:
- 앱 껍데기가 **React Native/Expo**(복잡한 빌드: Node, Ruby, CocoaPods 필요).
- 기본값이 **알리바바 클라우드(유료 API)** 모드. Apple 로컬 모드는 있으나 자동 언어 감지는 클라우드 모드에서만 지원.
- 음성 인식이 구형 `SFSpeechRecognizer`(45초마다 재시작). 신형 `SpeechAnalyzer` 미사용.
- Safari에서의 동작 기록 없음(테스트는 별도 테스트 앱·Bilibili 앱).

→ **Osu를 통째로 포크하지 않고**, 순수 Swift 네이티브 앱으로 새로 구성하면서 Osu의 검증된 부분(오디오 캡처·로컬 전송·PiP 방식)을 MIT 표기와 함께 옮겨오는 방식을 추천합니다.

## 2. 각 저장소에서 실제로 구현된 기능 (소스 확인 결과)

| 저장소 | 라이선스 | 실제 소스 공개 | 실제 구현 (소스로 확인) | 이 프로젝트 적합도 |
|---|---|---|---|---|
| **yuxino/osu** | MIT ✅ | 예 | ReplayKit 앱오디오 캡처, 로컬 TCP 전달, SFSpeech 로컬 인식, Apple 번역(iOS 26), PiP 자막, 알리바바 클라우드 | ★★★★★ |
| **duj12/LiveTransX** | **표기 없음** | **아니오** — README·스크린샷·웹사이트만 있음 | 확인 불가. README상 SpeechAnalyzer·Apple 번역 사용, PiP·화면공유 번역은 **유료(Pro 구독)** | ✗ 코드 재사용 불가 |
| **belliedmonkey-translator** | **GPL-3.0** | 예 (대형 JS 프로젝트) | Safari/Chrome 확장, `SpeechAnalyzer`/`DictationTranscriber` 사용 코드(`app/native/speech-bridge.swift`), Safari 영상 오디오 캡처 시도(`extension/content/asr-source.js`). 번역은 주로 **사용자 LLM API 키** 사용 | ★★ (지식 참고용. GPL이라 코드 복사 시 우리 앱도 GPL 공개 의무) |
| **iamwilliamli/LiveTranscriber** | 소스 공개 전용 라이선스(OSI 오픈소스 아님) | 일부 (본 개발은 비공개로 이동했다고 명시) | `SpeechAnalyzer` 실사용 코드, Apple 번역, 녹음 앱 | ★★ (SpeechAnalyzer 사용 예시 참고만) |
| **senoldogann/Live-Translate** | MIT ✅ | 예 | macOS 앱 + iOS 앱. iOS 기기 오디오 경로는 **외부 LTS 서버로 전송**(조건 위반). whisper.cpp 마이크 인식, VAD·문장 조립 로직 | ★★★ (VAD·문장 조립 로직만 참고 가능) |
| **open-subs/opensubs** | **AGPL-3.0** | 예 | 웹/데스크톱 자막 생성기. Chrome/Edge/Firefox 확장. **Safari·iOS 실시간 캡처 없음** | ★ |
| argmaxinc/WhisperKit | MIT ✅ | 예 | Core ML Whisper | 대안 엔진 |
| ggml-org/whisper.cpp | MIT ✅ | 예 | C/C++ Whisper | 대안 엔진 |

## 3. 그대로 재사용할 수 있는 코드

| 출처 | 내용 | 방법 |
|---|---|---|
| Osu `SampleHandler.swift` | CMSampleBuffer → AVAudioConverter → 16 kHz mono Int16 변환 방식 | **재작성하여 사용 중** (`Shared/AudioSampleConverter.swift`, MIT 표기) |
| Osu `AudioReceiver.swift` | 127.0.0.1 로컬 TCP 수신, 키 인증 | **설계 차용** (`App/LoopbackReceiver.swift`) |
| Osu `scripts/configure-ios-prototype.rb` | 빌드마다 무작위 인증 키 생성 | **아이디어 차용** (`scripts/generate-wire-key.sh`) |
| Osu `SubtitlePicture.swift` | PiP 자막 창 | Phase 4에서 이식 예정 |

## 4. 수정이 필요한 코드

- Osu의 음성 인식(`SFSpeechRecognizer`) → **`SpeechAnalyzer`/`SpeechTranscriber`로 교체** (긴 영상에 유리, 부분/확정 결과 구분이 명확).
- Osu의 JSON+base64 전송 → **바이너리 프레임으로 교체** (메모리·CPU 절약). ← Phase 1에서 완료.
- Osu의 자막 표시(원문+번역 2줄 "가사형") → **번역문만 1~2줄** 표시로 변경.
- Osu의 알리바바 클라우드 코드 → **전부 제외**.

## 5. 새로 개발해야 하는 기능

1. iOS 27용 **ScreenCaptureKit 캡처 경로** (Osu에 없음) ← Phase 1에서 코드 작성.
2. SpeechAnalyzer 기반 일본어 스트리밍 인식 + 부분/확정 결과 처리.
3. 자막 안정화: 문장 단위 확정, 중복 제거, 오래된 자막 제거, 깜빡임 방지.
4. 설정 UI: CC ON/OFF, 원본/목표 언어, 글자 크기, 위치, 배경 투명도.
5. 언어 팩 다운로드 안내 화면 (번역·인식 모델).
6. (선택) 자동 언어 감지 — Apple 로컬 API에는 음성 언어 자동 감지 기능이 확인되지 않음 ❓. 대안 검토 필요.

## 6. 추천 아키텍처와 선정 이유

**추천: Option B — 네이티브 iOS 앱 + 시스템 화면/오디오 캡처 + 떠 있는 PiP 자막 창**

```
Safari에서 영상 재생
   │ (iOS 시스템이 기기 내부 소리를 전달 — 마이크 아님)
   ▼
[iOS 27+] ScreenCaptureKit (앱 안에서 직접)     [iOS 26] ReplayKit 방송 확장 (별도 프로세스)
   │                                                │ 127.0.0.1 로컬 전송
   └──────────────┬─────────────────────────────────┘
                  ▼
     16 kHz mono 변환 → 무음 감지 → SpeechAnalyzer(일본어, 기기 내)
                  ▼
     문장 확정 → TranslationSession(일본어→한국어, 기기 내)
                  ▼
     PiP 자막 창 (Safari 영상 위에 떠 있음, 한국어만 1~2줄)
```

이유:
- **Option A (Safari 확장) 불가 판정**: Safari에서 다른 도메인(CDN)에서 오는 영상의 소리를 Web Audio로 꺼내면 **무음이 나옵니다** (Web Audio 표준의 교차 출처 보호, BelliedMonkey 소스 주석에 실측 기록 🟡). HLS(.m3u8, 대부분의 스트리밍) 영상은 iOS에서 `createMediaElementSource`가 0만 반환하는 **WebKit 버그 231656**이 2021년부터 열려 있음 🟡. 또 iOS에서는 앱이 Safari 확장으로 메시지를 **밀어 보낼 수 없습니다** (`dispatchMessage`는 macOS 전용 ✅).
- **Option C (하이브리드) 보류**: 위 메시지 제약 때문에 자막을 실시간으로 Safari 페이지 안에 넣는 경로가 불안정합니다. MVP 이후 재검토.
- **Option B**: 웹사이트 구조와 무관하게 "iPhone에서 나는 소리"를 받으므로 블로그·iframe·HLS 모두 동일하게 처리될 가능성이 높습니다. Osu가 실기기로 일부 입증.

## 7. iOS에서 불가능하거나 제약이 있는 부분

| 제약 | 내용 | 근거 |
|---|---|---|
| 자막을 Safari 영상 "안"에 그리기 | 일반 앱은 다른 앱 화면 위에 직접 그릴 수 없음 → **PiP 창**으로 대체 | iOS 샌드박스 (Osu도 PiP 사용) |
| 시작할 때마다 사용자 동의 | 방송/화면공유 시작은 시스템 화면에서 사용자가 직접 눌러야 함 (자동 시작 불가) | ReplayKit / `SCContentSharingPicker` ✅ |
| 영상 재생 위치·일시정지·속도 접근 불가 | 소리만 받으므로 Seek·배속을 직접 알 수 없음. 소리 끊김/역행으로 **추정만** 가능 | 구조적 제약 |
| 방송 확장 메모리 약 50 MB | 넘으면 강제 종료. **AI 모델은 확장 안에서 돌리지 않고** 앱 본체에서 실행해야 함 | 개발자 포럼 🟡 (Apple 공식 수치 없음) |
| iOS 26에서 앱 본체 백그라운드 유지 | 앱이 멈추면 인식 중단. Osu는 PiP + 오디오 세션으로 유지 (실측 약 2분) | Osu 문서 🟡 / ❓ 장시간 |
| iOS 27 ReplayKit 지원 중단 예고 | `RPBroadcastSampleHandler` 등 iOS 27에서 deprecated 표기, ScreenCaptureKit 권장 | Apple 문서 ✅ |
| 화면 미러링 동시 사용 불가 | iPhone 미러링 중에는 화면 녹화 불가 | Apple 지원 문서 (Osu 인용) 🟡 |
| DRM(넷플릭스 등) | 보호 콘텐츠의 소리 캡처 여부는 보장 불가. **우회하지 않음** | ❓ |
| 시뮬레이터 | SpeechTranscriber는 시뮬레이터에서 동작 안 함 → 반드시 실기기 | Apple 포럼 🟡 |
| 기종 제한 | `SpeechTranscriber.isAvailable` 기종 목록을 Apple이 공개하지 않음 → 실행 시 확인 + `DictationTranscriber` 대체 | Apple DTS 답변 ✅ |

## 8. 일본어 → 한국어 로컬 번역 가능 여부

**결론: 가능할 것으로 판단 (품질·지연은 ❓).**
- Apple `TranslationSession`: "All translations ... are processed on the user's device" (공식 문서 ✅). 앱 UI 없이 쓰는 `init(installedSource:target:)`는 **iOS 26.0+** ✅.
- Apple 번역 지원 언어에 일본어·한국어·중국어(간체/번체)·영어 포함 (Apple Translate 앱 기준, Wikipedia 🟡). 앱에서는 실행 시 `LanguageAvailability`로 일본어→한국어 쌍이 `installed/supported`인지 확인해야 함.
- 언어 팩은 최초 1회 다운로드 필요 (사용자 동의 화면).
- 알려진 문제: 상태가 `.installed`인데도 "오프라인 모델 없음(Code 16)" 오류 사례 (iOS 18, 포럼 🟡) → 오류 시 재다운로드 안내 필요.
- 음성 인식: Apple 문서상 SpeechTranscriber 출시 지원 언어에 일본어·한국어·중국어 포함 🟡(제3자 정리). 실제 기기에서 `supportedLocales`로 확인 필요.
- 대안(필요 시): MarianMT/OPUS-MT, NLLB — **NLLB는 CC-BY-NC(비상업) 라이선스**로 주의. 현재는 검토만, 채택 안 함.

## 9. API 비용 없이 구현 가능한가

**예.**
- 인식: Apple SpeechAnalyzer (무료, 기기 내).
- 번역: Apple Translation (무료, 기기 내; Apple이 사용량 통계 — 앱 ID·언어쌍 — 를 수집할 수 있으나 원문/번역문은 수집하지 않는다고 명시 ✅).
- 서버: 없음. 앱↔확장 통신도 기기 내부 127.0.0.1.
- **별도 비용(API 아님)**: Mac 필요. Apple 개발자 계정 — 무료(7일마다 재설치, 일부 기능 제한) 또는 연 $99(약 14만 원, App Store/TestFlight 배포 가능). 무료 계정에서 iOS 27 `screen-capture` 백그라운드 모드가 허용되는지는 ❓.

## 10. 개발 및 빌드에 필요한 환경

| 항목 | 필요 사양 |
|---|---|
| 컴퓨터 | Mac (Apple Silicon 권장) |
| 개발 도구 | Xcode 26 이상 (iOS 27 경로까지 빌드하려면 Xcode 27), XcodeGen (`brew install xcodegen`) |
| 테스트 기기 | iPhone, **iOS 26 이상** (iOS 27 권장 — 두 경로 모두 테스트 가능) |
| 계정 | Apple ID (무료 가능) |
| 현재 클라우드 환경 | Linux — **iOS 빌드·실기기 테스트 불가**. 대신 GitHub Actions의 macOS 클라우드로 "컴파일 확인"만 자동 수행하도록 구성함 |

## 11. 단계별 구현 계획

| 단계 | 목표 | 완료 기준 | 상태 |
|---|---|---|---|
| 0 | 분석 | 이 보고서 | ✅ 완료 |
| 1 | 내부 오디오 캡처 PoC | Safari MP4 재생 시 앱오디오 버퍼·음량·타임스탬프 확인, 마이크 미사용, 영상 재생 끊김 없음, AirPods 사용 시에도 수신 | 🛠 코드 작성 완료 / 실기기 ❓ |
| 2 | 로컬 음성 인식 | 일본어·영어 부분/확정 결과, 실시간 비율 측정 | 대기 |
| 3 | 로컬 번역 | 일→한, 영→한, 지연 측정, 중복 처리 | 대기 |
| 4 | PiP 자막 + 설정 | CC ON/OFF, 언어, 글자 크기·위치·투명도 | 대기 |
| 5 | Safari 통합 | 기술적으로 가능할 때만 (현재 판단: MVP 범위 밖) | 보류 |
| 6 | 테스트·최적화 | TEST_REPORT.md 항목 전체 | 대기 |

## 12. 프로젝트 파일 구조

```
website_translator/
├── README.md, ARCHITECTURE.md, REFERENCES.md, PROGRESS.md, KNOWN_ISSUES.md, TEST_REPORT.md
├── docs/FEASIBILITY_REPORT.md        ← 이 문서
├── project.yml                       ← XcodeGen 설정 (Mac에서 Xcode 프로젝트 생성)
├── App/                              ← 메인 앱 (SwiftUI)
│   ├── LiveSubtitleApp.swift
│   ├── CaptureDashboardView.swift     Phase 1 측정 화면
│   ├── CaptureDashboardModel.swift
│   ├── BroadcastPickerView.swift      ReplayKit 방송 버튼
│   ├── LoopbackReceiver.swift         확장 → 앱 로컬 수신
│   └── ScreenCaptureKitAudioSource.swift  iOS 27 경로
├── BroadcastExtension/SampleHandler.swift   iOS 26 경로 (별도 프로세스)
├── Shared/                           ← 앱·확장 공용 (AVFoundation 변환, 메모리 측정)
├── Packages/CaptureCore/             ← 순수 로직 + 단위 테스트 (음량, 끊김 감지, 전송 형식)
├── scripts/generate-wire-key.sh
└── .github/workflows/ios-build.yml   ← macOS 클라우드 컴파일 확인
```
(Phase 2~4에서 `App/Speech/`, `App/Translation/`, `App/Subtitle/` 추가 예정)

## 13. 예상 기술 문제와 해결 방안

| 문제 | 해결 방안 |
|---|---|
| iOS 26에서 앱이 백그라운드로 가면 정지 | PiP 활성 + `.playback`/`.mixWithOthers` 오디오 세션 (Osu 방식). Safari 소리를 끊지 않도록 mixWithOthers 필수 |
| 확장 메모리 50 MB | 확장은 변환·전달만, 대기열 상한 3초, 메모리 실측값 화면 표시 (Phase 1 구현) |
| 일본어는 문장 끝(동사)이 마지막에 옴 → 중간 번역 시 의미 왜곡 | **확정(final) 결과만 번역**, 부분 결과는 번역하지 않거나 "…"로 표시. 문장 길이 상한 시 강제 확정 |
| 배경음악·효과음 | SpeechAnalyzer 자체 처리에 의존 + 무음/음량 기반 VAD. 개선 효과는 ❓ |
| 지연 1~3초 목표 | SpeechAnalyzer `prepareToAnalyze`(예열), 번역 비동기 큐, 오래된 문장 폐기 (backpressure). 달성 여부 ❓ |
| 자막 깜빡임·중복 | 같은 문장 재표시 금지, 최소 표시 시간, 다음 문장 도착 시 교체 |
| Seek/일시정지 | 무음 지속 시 자막 숨김, 타임스탬프 역행 감지 시 대기열 비우기 |
| 언어 팩 미설치 | 시작 전 상태 확인 → 다운로드 화면 안내 |
| 자동 언어 감지 | Apple 로컬 API에 음성 언어 감지 기능 미확인 → 1차는 수동 선택, 추후 Whisper 언어 감지 등 검토 |

## 14. 실제 기기 테스트 계획

Phase 1 (사용자 또는 Mac 보유 협력자가 수행):
1. Mac에서 README의 빌드 절차대로 설치.
2. **iOS 26 경로**: 앱의 방송 버튼 → "LiveSubtitle Audio" → 방송 시작 → Safari에서 MP4 영상 30초 재생 → 앱으로 복귀해 화면 캡처.
3. **iOS 27 경로**(iOS 27 기기일 때): "ScreenCaptureKit으로 시작" → 전체 화면 선택 → 동일 절차.
4. 같은 절차를 **AirPods 연결 상태**에서 반복.
5. 확인 항목: ① 앱 오디오 버퍼 > 0 ② "실제 소리 감지" 체크 ③ 마이크 버퍼는 폐기만 ④ Safari 영상이 끊기거나 소리가 줄지 않음 ⑤ 메모리 최대값(ReplayKit 경로 50 MB 미만인지) ⑥ 일시정지/Seek 시 gap·역행 카운트 변화.
6. 결과를 TEST_REPORT.md 표에 기록.

테스트 영상 종류: 일반 MP4 → 블로그 임베드 → iframe(YouTube 외) → HLS 스트리밍 → Safari 전체화면.

## 15. 현재 환경에서 직접 수행할 수 없는 작업

- iOS 앱 빌드·서명·설치 (Xcode는 macOS 전용) → GitHub Actions macOS로 **컴파일 확인만** 대체.
- 실기기 오디오 캡처, 인식·번역 정확도, 지연, 배터리, 발열, 메모리 측정.
- Safari·AirPods·DRM·장시간 재생 테스트.
- 언어 팩 다운로드 및 일본어 인식 가능 여부의 실기기 확인.
- Apple 개발자 계정 설정, App Store 심사.

---
출처 목록은 [REFERENCES.md](../REFERENCES.md)에 있습니다.
