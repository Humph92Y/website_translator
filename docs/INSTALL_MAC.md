# Mac으로 iPhone에 설치하기 (처음 하시는 분용)

준비물: Mac, iPhone(iOS 26 이상), USB 케이블, Apple ID. 처음 한 번은 30~40분 정도 걸립니다(Xcode 다운로드 시간 포함).

## 1단계. Xcode 설치 (한 번만)
1. Mac의 **App Store**에서 "Xcode"를 검색해 설치합니다(무료, 용량이 커서 오래 걸립니다).
2. Xcode를 한 번 실행합니다. 약관 동의 창이 뜨면 동의하고, "iOS" 구성 요소를 설치하라고 하면 설치합니다.
3. Xcode 상단 메뉴 **Xcode → Settings… → Accounts** → 왼쪽 아래 **+** → **Apple ID**를 선택하고 로그인합니다.

## 2단계. 터미널에서 프로젝트 준비 (한 번만)
1. `⌘ + Space`를 누르고 "터미널"을 입력해 실행합니다.
2. 아래 줄을 **한 줄씩** 복사해서 붙여 넣고 Enter를 누릅니다.

Homebrew 설치(Mac용 무료 프로그램 설치 도구, 이미 있으면 건너뜀). 설치 중에 Mac 로그인 비밀번호를 물으면 입력합니다(입력해도 화면에는 안 보이는 것이 정상입니다).
```sh
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
```
```sh
echo 'eval "$(/opt/homebrew/bin/brew shellenv)"' >> ~/.zprofile && eval "$(/opt/homebrew/bin/brew shellenv)"
```

프로젝트 생성 도구 설치:
```sh
brew install xcodegen
```

프로젝트 내려받기 (아직 검토 중인 PR 브랜치를 받습니다. PR이 병합되면 `-b ...` 부분 없이 받아도 됩니다):
```sh
cd ~/Desktop && git clone -b claude/project-thread-mw01d2 https://github.com/Humph92Y/website_translator.git && cd website_translator
```

앱 고유 이름 정하기 — 아래 `myname`을 **영어 소문자로 된 본인만의 단어**(예: 이름 영문)로 바꿔서 실행합니다.
```sh
sed -i '' 's/com\.example/com.myname/g' project.yml
```

Xcode 프로젝트 만들고 열기:
```sh
./scripts/generate-wire-key.sh && xcodegen generate && open LiveSubtitle.xcodeproj
```

## 3단계. Xcode에서 서명 설정 (한 번만)
1. 왼쪽 맨 위 파란 아이콘 **LiveSubtitle**을 클릭합니다.
2. 가운데 화면의 **TARGETS** 목록에서 **LiveSubtitle**을 선택 → 위쪽 탭 **Signing & Capabilities**.
3. **Automatically manage signing**이 체크되어 있는지 확인하고, **Team**에서 본인 이름 **(Personal Team)**을 선택합니다.
4. TARGETS에서 **LiveSubtitleBroadcast**를 선택하고 똑같이 Team을 선택합니다.
5. 빨간 오류가 남아 있으면 그 문구를 캡처해서 보내 주세요.

## 4단계. iPhone 준비 (한 번만)
1. iPhone을 케이블로 Mac에 연결하고, iPhone에 "이 컴퓨터를 신뢰하겠습니까?"가 뜨면 **신뢰**를 누릅니다.
2. iPhone **설정 → 개인정보 보호 및 보안 → 개발자 모드**를 켜고 재시동합니다. (이 메뉴는 iPhone을 Xcode에 한 번 연결한 뒤에 나타납니다.)

## 5단계. 설치
1. Xcode 상단 가운데의 기기 선택 칸에서 **본인 iPhone**을 고릅니다.
2. 왼쪽 위 **▶︎** 버튼을 누릅니다.
3. iPhone에 "신뢰하지 않는 개발자"라고 뜨면: **설정 → 일반 → VPN 및 기기 관리 → (본인 Apple ID) → 신뢰**를 누른 뒤 ▶︎를 다시 누릅니다.
4. iPhone에 **LiveSubtitle** 앱이 생기면 설치 성공입니다.

> 무료 Apple 계정은 7일 뒤 앱이 열리지 않습니다. 그때는 iPhone을 연결하고 5단계의 ▶︎만 다시 누르면 됩니다.

## 6단계. Phase 1 테스트 (약 5분)
1. AirPods를 연결합니다.
2. LiveSubtitle 앱을 열고 동그란 **방송 버튼**을 누릅니다 → 목록에서 **LiveSubtitle Audio** 선택 → **방송 시작**.
   (iOS 27이라면 "ScreenCaptureKit으로 시작" 버튼도 따로 시험해 주세요.)
3. Safari로 가서 아무 영상이나 30초 정도 재생합니다. **영상 소리가 AirPods로 평소처럼 들리는지** 확인합니다.
4. LiveSubtitle 앱으로 돌아와서 화면 전체를 캡처합니다(측면 버튼 + 볼륨 업).
5. 화면 왼쪽 위의 빨간 표시(또는 제어 센터의 화면 기록 버튼)를 눌러 방송을 중지합니다.
6. 캡처한 화면을 이 대화에 올려 주세요. 판정 칸의 ✅ 개수와 숫자를 보고 다음 단계로 넘어갑니다.

## 막히면
- 오류 문구나 화면을 그대로 캡처해서 보내 주세요. 고쳐서 다시 안내해 드립니다.
- 나중에 코드가 업데이트되면 터미널에서: `cd ~/Desktop/website_translator && git pull && xcodegen generate` 후 Xcode에서 ▶︎.
