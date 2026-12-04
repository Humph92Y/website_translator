# REFERENCES — 참고 자료와 검증 결과

검증일: 2026-12-04. "확인 방법"이 *소스 클론*인 항목은 저장소를 실제로 내려받아 코드·라이선스 파일·커밋 기록을 직접 확인했습니다.

## 1. GitHub 저장소

| 저장소 | 라이선스 (LICENSE 파일 확인) | 최근 커밋 | 커밋 수(확인 범위) | 확인 방법 | 결론 |
|---|---|---|---|---|---|
| [yuxino/osu](https://github.com/yuxino/osu) | MIT (Copyright (c) 2019 Gavin Phang) | 2026-09-28 `345e26d` | 52 | 소스 클론 | **주 참고·일부 재사용** |
| [duj12/LiveTransX](https://github.com/duj12/LiveTransX) | LICENSE 파일 없음 | 2026-08-17 `cf00adb` | 40 | 소스 클론 | 앱 소스 없음(README·이미지·웹사이트만). 재사용 불가 |
| [belliedmonkey/belliedmonkey-translator](https://github.com/belliedmonkey/belliedmonkey-translator) | GPL-3.0 | 2026-12-03 `3d97cf4` | 74(얕은 클론 기준) | 소스 클론 | 지식 참고만. 코드 미복사 |
| [iamwilliamli/LiveTranscriber](https://github.com/iamwilliamli/LiveTranscriber) | LiveTranscriber Source Available License 1.0 (OSI 아님) | 2026-10-13 `282a89a` | 50 | 소스 클론 | SpeechAnalyzer 사용법 참고만 |
| [senoldogann/Live-Translate](https://github.com/senoldogann/Live-Translate) | MIT | 2026-08-30 `9566f40` | 117 | 소스 클론 | iOS 기기오디오 경로가 외부 서버 의존 → 구조 미채택. VAD 로직 참고 가능 |
| [open-subs/opensubs](https://github.com/open-subs/opensubs) | AGPL-3.0 | 2026-11-28 `3106b88` | 50 | 소스 클론 | Safari/iOS 실시간 경로 없음 |
| [argmaxinc/WhisperKit](https://github.com/argmaxinc/WhisperKit) | MIT | 2026-10-10 `9f99b5c` | - | LICENSE만 확인 | Apple 인식 불가 시 대안 |
| [ggml-org/whisper.cpp](https://github.com/ggml-org/whisper.cpp) | MIT | 2026-12-01 `1978877` | - | LICENSE만 확인 | 대안 |

### Osu 상세 확인 (요구사항 체크리스트)

| 확인 항목 | 결과 | 근거 파일 |
|---|---|---|
| ReplayKit 내부 오디오 캡처 | ✅ `.audioApp`만 처리 | `native/ios/SampleHandler.swift` |
| Broadcast Upload Extension 구조 | ✅ | 동일 + `scripts/configure-ios-prototype.rb` |
| 오디오 버퍼 처리 | ✅ AVAudioConverter → 16 kHz mono Int16, 상한 백로그 | `SampleHandler.swift`, `PCMBacklog.swift` |
| 기기 내 음성 인식 | ✅ `SFSpeechRecognizer` + `requiresOnDeviceRecognition = true` (SpeechAnalyzer 아님) | `MimiPrototypeController.swift` |
| 기기 내 번역 | ✅ `TranslationSession(installedSource:target:)`, iOS 26 필요 | 동일 |
| PiP 자막 | ✅ `AVSampleBufferDisplayLayer` + `AVPictureInPictureController` | `SubtitlePicture.swift` |
| 백그라운드 처리 | ✅ PiP + `.playback`/`.mixWithOthers` 오디오 세션, 백그라운드 작업 | `MimiPrototypeController.swift` |
| IPC 방식 | ✅ 127.0.0.1:49371 TCP, 빌드별 무작위 키, **App Group 미사용** | `AudioReceiver.swift` |
| 일본어 인식 | 🟡 로컬 모드는 `SFSpeechRecognizer.supportedLocales()` 중 기기 지원 언어를 런타임 선택. 일본어 실기기 기록은 알리바바(클라우드) 모드만 있음 | `docs/acceptance/2026-09-19.md` |
| 일본어→한국어 번역 | 🟡 런타임 `LanguageAvailability`로 목록 생성(하드코딩 없음). 실기기 기록 없음 | `docs/languages-and-diagnostics.md` |
| 완전 로컬 모드 | ✅ Apple 모드 존재. 단 자동 언어 감지는 클라우드 모드 전용 | README |
| 라이선스·재사용 | ✅ MIT — 저작권 표시 유지 시 자유 사용 | `LICENSE` |
| 현재 iOS 호환 | 🟡 배포 대상 iOS 18, 번역은 iOS 26. iOS 26.4 실기기 기록 있음. iOS 27 기록 없음 | `CONTRIBUTING.md`, `docs/iphone-prototype.md` |

### BelliedMonkey 확인 요약
- Safari Web Extension(manifest `host_permissions: <all_urls>`), iOS/macOS 앱(Xcode 변환기로 생성).
- `extension/content/asr-source.js` 주석: Safari에는 `captureStream`이 없고 `createMediaElementSource()`는 **교차 출처 미디어에서 무음** 출력. MSE `blob:`은 같은 출처라 연결 가능. (해당 프로젝트의 실측 주장 🟡)
- `docs/domain-design.md`: Safari가 페이지에서 무음 처리하는 MSE/HLS 소스는 **앱 본체의 시스템 오디오 캡처(ReplayKit)** 로 다룬다고 설계 — 우리 결론과 일치.
- 번역·STT 기본 경로가 사용자 API 키(LLM/클라우드) → 로컬 대체는 가능하나 GPL 의무 발생.

## 2. Apple 공식 문서 (확인한 사실)

| 문서 | 확인한 내용 |
|---|---|
| [SpeechAnalyzer](https://developer.apple.com/documentation/speech/speechanalyzer) | iOS/iPadOS 26.0+. 모듈 기반, AsyncSequence 입력/출력, `AssetInventory`로 모델 설치, `bestAvailableAudioFormat`, `prepareToAnalyze`, `finalize(through:)`, volatile range |
| [SpeechTranscriber](https://developer.apple.com/documentation/speech/speechtranscriber) | iOS 26.0+. `isAvailable`(하드웨어 지원 여부), `supportedLocales`/`installedLocales`. 미지원 시 `DictationTranscriber` 권장 |
| [TranslationSession](https://developer.apple.com/documentation/translation/translationsession) | 클래스 iOS 18.0+. "All translations ... are processed on the user's device." 사용량 지표(번들 ID, 언어)는 수집 가능, 내용은 미수집 |
| [init(installedSource:target:)](https://developer.apple.com/documentation/translation/translationsession/init(installedsource:target:)) | **iOS 26.0+**. 언어 미설치 시 오류. UI 없이 사용 가능 |
| [init(installedSource:target:preferredStrategy:)](https://developer.apple.com/documentation/translation/translationsession/init(installedsource:target:preferredstrategy:)) | iOS 26.4+. `.highFidelity`(Apple Intelligence 모델, 없으면 lowLatency) / `.lowLatency` |
| [RPBroadcastSampleHandler](https://developer.apple.com/documentation/replaykit/rpbroadcastsamplehandler) | 가용성 표기 "iOS 10.0 – 27.0" (iOS 27에서 deprecated 표기) |
| [processSampleBuffer(_:with:)](https://developer.apple.com/documentation/replaykit/rpbroadcastsamplehandler/processsamplebuffer(_:with:)) | 순차 호출, 버퍼는 메서드 반환 전까지만 유효 |
| [ScreenCaptureKit](https://developer.apple.com/documentation/screencapturekit) | **iOS 27.0+**. "ScreenCaptureKit replaces ReplayKit for screen streaming and mirroring. A broadcast extension is no longer necessary." `NSScreenCaptureUsageDescription` 필요 |
| [Capturing screen content on iOS](https://developer.apple.com/documentation/screencapturekit/capturing-screen-content-on-ios) | `SCContentSharingPicker.present()`(전체 화면) / `presentForCurrentApplication()`. 백그라운드 모드 `screen-capture` |
| [SCStreamConfiguration.capturesAudio](https://developer.apple.com/documentation/screencapturekit/scstreamconfiguration/capturesaudio) / [excludesCurrentProcessAudio](https://developer.apple.com/documentation/screencapturekit/scstreamconfiguration/excludescurrentprocessaudio) / [SCStreamOutputType](https://developer.apple.com/documentation/screencapturekit/scstreamoutputtype) | 모두 iOS 27.0+. `.audio` 출력 타입 존재 |
| [SFSafariApplication.dispatchMessage](https://developer.apple.com/documentation/safariservices/sfsafariapplication/dispatchmessage(withname:toextensionwithidentifier:userinfo:completionhandler:)) | **macOS 전용** — iOS 앱은 Safari 확장 JS로 메시지를 밀어 보낼 수 없음 |

## 3. 개발자 포럼·버그 트래커 (공식 문서 아님, 🟡)

| 자료 | 내용 |
|---|---|
| [Apple Forums 651367](https://developer.apple.com/forums/thread/651367) | 개발자들이 Broadcast Extension "50 MB 하드 리밋" 보고 (Apple 직원 답변 없음) |
| [Apple Forums 802863](https://developer.apple.com/forums/thread/802863) | Apple DTS: SpeechTranscriber 지원 기종 목록은 공개하지 않음, 런타임 `isAvailable` 확인 권장 |
| [Apple Forums 813109](https://developer.apple.com/forums/thread/813109) | iOS 18: 상태 `.installed`인데 번역 시 Code 16 "Offline models not available" |
| [Apple Forums 694697](https://developer.apple.com/forums/thread/694697) / [WebKit 231656](https://bugs.webkit.org/show_bug.cgi?id=231656) | iOS Safari HLS 영상에서 `createMediaElementSource` 데이터가 0 |
| [Apple Forums 816464](https://developer.apple.com/forums/thread/816464) | iOS Safari 화면 녹화 시 FairPlay 콘텐츠 오디오가 녹음된다는 개발자 보고 (답변 없음). **본 프로젝트는 DRM 우회를 시도하지 않음** |
| [Fora Soft 블로그](https://www.forasoft.com/blog/article/how-to-implement-screen-sharing-in-ios-1193) | iOS 27(2026-09-14 출시)에서 ScreenCaptureKit 도입, ReplayKit 확장은 deprecated지만 계속 동작 |
| [livekit/client-sdk-swift PR 1135](https://github.com/livekit/client-sdk-swift/pull/1135) | iOS 27 ScreenCaptureKit 화면 공유 구현 사례(확장·App Group 불필요) |
| [Wikipedia: Translate (Apple)](https://en.wikipedia.org/wiki/Translate_(Apple)) | 일본어·한국어·중국어(간/번) 지원, 기기 내 처리 |
| [addpipe 블로그](https://blog.addpipe.com/apple-speechanalyzer-api/) | SpeechTranscriber 출시 시 지원 언어에 일본어·한국어·중국어 포함 |

## 4. 재사용한 코드

| 우리 파일 | 출처 | 방식 | 라이선스 의무 |
|---|---|---|---|
| `Shared/AudioSampleConverter.swift` | Osu `native/ios/SampleHandler.swift` 변환 부분 | 구조 참고 후 재작성 | MIT 저작권 표시 (README·이 문서) |
| `BroadcastExtension/SampleHandler.swift`, `App/LoopbackReceiver.swift` | Osu `SampleHandler.swift`, `AudioReceiver.swift` | loopback TCP 설계 차용, 프레임 형식·코드는 새로 작성 | 동일 |
| `scripts/generate-wire-key.sh` | Osu `scripts/configure-ios-prototype.rb` | 아이디어 차용 | 동일 |

Osu MIT 라이선스 원문: https://github.com/yuxino/osu/blob/main/LICENSE — "Copyright (c) 2019 Gavin Phang"

## 5. 모델·의존성

| 항목 | 현재 사용 | 비고 |
|---|---|---|
| Apple Speech (SpeechAnalyzer) | Phase 2 예정 | OS 내장, 모델은 시스템이 다운로드 |
| Apple Translation | Phase 3 예정 | OS 내장, 언어 팩 다운로드 |
| CaptureCore (자체) | 사용 중 | 외부 의존성 없음 |
| XcodeGen | 빌드 도구 | MIT, 앱에 포함되지 않음 |
| 외부 API / SDK | **없음** | |
