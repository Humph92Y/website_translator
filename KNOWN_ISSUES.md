# KNOWN_ISSUES

표기: ✅ 공식 확인 · 🟡 포럼/제3자 · ❓ 미검증

## iOS 제약
- **다른 앱 위에 직접 그리기 불가** → 자막은 PiP 창으로 표시 (Safari 영상 "안"에 합성 불가).
- **캡처 시작은 매번 사용자 동작 필요** (방송 시작 / 화면 공유 선택) ✅. 자동 시작 불가.
- **iOS 27: ReplayKit 방송 API deprecated** ✅ (`RPBroadcastSampleHandler` 가용성 "~27.0"). 당분간 동작 🟡, 장기적으로 ScreenCaptureKit 경로로 일원화 필요.
- **iOS 27 ScreenCaptureKit 오디오가 다른 앱 소리를 포함하는지** ❓ — 문서에 `capturesAudio`·`.audio`는 있으나, iOS 샘플은 화면+마이크만 보여 줌. Phase 1 실기기에서 반드시 확인.
- **Broadcast Extension 메모리 약 50 MB** 🟡 → AI 추론은 확장에서 하지 않음.
- **iOS 26 경로: 앱 본체가 백그라운드에서 정지**하면 확장→앱 전달이 끊김. Phase 1에서는 확장이 통계를 계속 누적하고 앱 복귀 시 재연결. Phase 4에서 PiP로 앱 유지 예정 (Osu 실측 약 2분 🟡, 장시간 ❓).
- **iPhone 미러링과 동시 사용 불가** 🟡.
- **SpeechTranscriber 지원 기종 비공개** ✅ → 런타임 확인 + DictationTranscriber 대체.
- **시뮬레이터에서 SpeechTranscriber 동작 안 함** 🟡 → 실기기 필수.

## Safari 제약
- 교차 출처 영상의 Web Audio 출력은 무음 (Web Audio 보안 정책, BelliedMonkey 실측 주장 🟡).
- iOS Safari HLS 영상 `createMediaElementSource` 데이터 0 (WebKit 231656) 🟡.
- iOS 앱 → Safari 확장 JS 푸시 메시지 불가 ✅ (`dispatchMessage` macOS 전용).
- → Safari 확장 방식은 MVP에서 제외.

## DRM 제약
- FairPlay 등 보호 콘텐츠의 소리가 캡처되는지는 보장하지 않음 ❓. **보호 우회는 시도하지 않음.** 캡처되지 않으면 "지원 안 됨"으로 문서화.

## 백그라운드 처리
- 장시간(영화 2시간) 연속 동작 ❓.
- 인식 엔진 장시간 세션 안정성(SFSpeech는 약 1분 제한으로 Osu가 45초마다 재시작; SpeechAnalyzer는 ❓).

## 지연(Latency)
- 목표 1~3초 — **달성 여부 미측정** ❓.
- 일본어는 문장 끝에서 의미가 확정되므로 확정 결과만 번역 → 문장 길이만큼 지연 발생 가능.
- 영상 재생 위치·배속·Seek를 직접 알 수 없음 (소리만 받음) → 정확한 동기화 불가, 타임스탬프 끊김/역행으로 추정.

## 기기 호환
- iOS/iPadOS 26.0 미만 지원 불가 (Apple 기기 내 번역 API 요구사항).
- iOS 27 경로는 Xcode 27로 빌드해야 포함됨.

## 보안
- 확장↔앱 로컬 TCP(127.0.0.1)는 같은 기기의 다른 앱도 이론상 접속 시도 가능. 빌드별 무작위 키로 앱을 인증한 뒤에만 데이터 전송(Osu 방식). 키는 앱 바이너리에 포함되므로 강한 보안은 아님.

## 미해결
- 자동 언어 감지(로컬) 방법 미정.
- 무료 Apple 계정에서 iOS 27 `screen-capture` 백그라운드 모드·방송 확장 사용 가능 여부 ❓.
- 배경음악이 큰 영화 장면의 인식 정확도 ❓.

## Phase 4 (실기기 검증 전 — 확인 필요)
- iPhone은 PiP 창이 하나뿐: Safari 영상을 PiP로 만들면 자막 창과 충돌. Safari 영상은 일반/전체 화면으로 재생해야 함.
- PiP 창 바깥 영역이 투명하게 보이는지 미확인 (iOS가 검은 배경으로 그릴 가능성 높음).
- Safari에서 영상 재생 시작 시 자막 PiP가 닫히지 않는지 미확인.
- PiP 동안 앱이 백그라운드에서 계속 실행되는지(인식·번역 지속) 미확인.
- 미리 번역은 문장 중간을 번역하므로 확정 번역과 뜻이 조금 다를 수 있음(확정 시 교체).
