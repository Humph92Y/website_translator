#!/bin/sh
# 최신 코드 받기 (Mac 터미널에서 실행): ./scripts/update.sh
# - 처음 실행 시: 지금 프로젝트에 설정된 앱 고유 이름과 서명 팀을 Config/Local.xcconfig에 옮겨 저장
# - 그다음: 프로젝트 파일을 원래대로 되돌린 뒤 최신 코드를 받음 (충돌 방지)
set -e
cd "$(dirname "$0")/.."
PBX=LiveSubtitle.xcodeproj/project.pbxproj
if [ ! -f Config/Local.xcconfig ]; then
  TEAM=$(grep -o 'DEVELOPMENT_TEAM = [A-Z0-9]*;' "$PBX" | head -1 | sed 's/DEVELOPMENT_TEAM = //; s/;//' || true)
  PREFIX=$(grep -o 'BUNDLE_ID_PREFIX = [^;]*;' "$PBX" | head -1 | sed 's/BUNDLE_ID_PREFIX = //; s/;//' || true)
  [ -z "$PREFIX" ] && PREFIX=com.example
  printf 'BUNDLE_ID_PREFIX = %s\nDEVELOPMENT_TEAM = %s\n' "$PREFIX" "$TEAM" > Config/Local.xcconfig
  echo "개인 설정 저장: Config/Local.xcconfig (앱 이름 접두어: $PREFIX, 팀: ${TEAM:-없음})"
fi
for p in LiveSubtitle.xcodeproj project.yml Config/App-Info.plist Config/Broadcast-Info.plist; do git checkout -- "$p" 2>/dev/null || true; done
git pull --ff-only
./scripts/generate-wire-key.sh
echo "완료. Xcode에서 ▶︎ 를 누르세요. (Xcode가 파일이 바뀌었다고 물으면 'Revert' 또는 'Read From Disk')"
