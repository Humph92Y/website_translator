# LiveSubtitle — iPhone 실시간 번역 자막 (개발 중)

iPhone·iPad의 Safari에서 **자막 없는 영상**(예: 일본어 영화)을 볼 때, 기기 안에서 음성을 인식하고 번역해
**선택한 언어(예: 한국어) 자막만** 띄워 주는 앱입니다.

- 유료 API 없음 · 외부 서버 없음 · 구독 없음
- 음성 인식: Apple SpeechAnalyzer (기기 내) — Phase 2 예정
- 번역: Apple Translation (기기 내) — Phase 3 예정
- 자막 표시: Picture-in-Picture 떠 있는 창 — Phase 4 예정

> **현재 상태: Phase 1 (내부 오디오 캡처 검증) 코드 작성 단계.** 실기기 테스트는 아직 하지 않았습니다.
> 분석 결과는 [docs/FEASIBILITY_REPORT.md](docs/FEASIBILITY_REPORT.md)를 먼저 읽어 주세요.

## 시스템 요구 사항

| 항목 | 요구 |
|---|---|
| iPhone / iPad | iOS / iPadOS **26.0 이상** (iOS 27 이상이면 ScreenCaptureKit 경로도 테스트 가능) |
| 빌드용 컴퓨터 | Mac + Xcode 26 이상 (iOS 27 경로 포함 빌드는 Xcode 27) |
| 도구 | [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`) |
| 계정 | Apple ID (무료 계정 가능, 단 7일마다 재설치) |

## 설치 및 빌드 (Mac에서)

처음이라면 단계별 안내 [docs/INSTALL_MAC.md](docs/INSTALL_MAC.md)를 따라 하세요.

```sh
git clone https://github.com/Humph92Y/website_translator.git
cd website_translator
./scripts/generate-wire-key.sh   # 앱↔확장 로컬 연결 키 생성 (최초 1회)
xcodegen generate                 # LiveSubtitle.xcodeproj 생성
open LiveSubtitle.xcodeproj
```

Xcode에서:
1. `project.yml`의 `com.example`을 본인 고유 값으로 바꾸거나, Xcode에서 두 타깃(LiveSubtitle, LiveSubtitleBroadcast)의 Bundle Identifier를 변경합니다.
2. 두 타깃 모두 **Signing & Capabilities → Team**에서 본인 Apple ID 팀을 선택합니다.
3. iPhone을 연결하고 ▶︎ 실행. (최초 실행 시 iPhone 설정 → 일반 → VPN 및 기기 관리에서 개발자 신뢰 필요)

## 사용 방법 (Phase 1 테스트 앱)

1. 앱을 엽니다.
2. **iOS 26**: 방송 버튼(동그란 아이콘) → "LiveSubtitle Audio" 선택 → "방송 시작".
   **iOS 27**: "ScreenCaptureKit으로 시작" → 시스템 화면에서 전체 화면 공유 선택.
3. Safari로 가서 영상을 재생합니다 (30초 정도).
4. 앱으로 돌아오면 "판정" 칸에 ✅ 표시가 생기는지 확인합니다.
5. 끝나면 상단 빨간 상태 표시줄(또는 제어 센터)에서 방송/화면 공유를 중지합니다.

자세한 테스트 순서: [TEST_REPORT.md](TEST_REPORT.md)

## 문서

| 문서 | 내용 |
|---|---|
| [docs/FEASIBILITY_REPORT.md](docs/FEASIBILITY_REPORT.md) | Phase 0 타당성 보고서 (15개 항목) |
| [ARCHITECTURE.md](ARCHITECTURE.md) | 구조와 데이터 흐름 |
| [REFERENCES.md](REFERENCES.md) | 참고 저장소·공식 문서·라이선스 검증 결과 |
| [PROGRESS.md](PROGRESS.md) | 진행 상황 |
| [KNOWN_ISSUES.md](KNOWN_ISSUES.md) | 제약과 미해결 문제 |
| [TEST_REPORT.md](TEST_REPORT.md) | 테스트 결과 기록 |

## 라이선스

아직 정하지 않았습니다. 일부 코드는 [yuxino/osu](https://github.com/yuxino/osu) (MIT, Copyright (c) 2019 Gavin Phang)의 구조를 참고해 재작성했습니다 — [REFERENCES.md](REFERENCES.md) 참고.
