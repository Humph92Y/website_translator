#!/bin/sh
# 앱 ↔ Broadcast Extension 로컬 연결용 인증 키를 빌드마다 무작위로 생성합니다.
# (Osu의 configure 스크립트 방식 참고. 키 파일은 git에 올리지 않습니다.)
set -e
cd "$(dirname "$0")/.."
OUT=Shared/WireKey.swift
if [ ! -f "$OUT" ]; then
  KEY=$(openssl rand -hex 32)
  printf 'enum WireKey { static let value = "%s" }\n' "$KEY" > "$OUT"
  echo "생성됨: $OUT"
else
  echo "이미 있음: $OUT"
fi
