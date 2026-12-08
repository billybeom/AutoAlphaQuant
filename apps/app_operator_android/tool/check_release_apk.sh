#!/usr/bin/env bash
# R288 — 운영 폰에 깔기 전 release APK 점검(읽기만 · 설계 13 §8 R288 · 절차 = docs/SETUP.md §8).
#
#   bash tool/check_release_apk.sh [<apk>] [<처음 설치한 서명 SHA-256>]
#
# 보는 것: 앱 id(접미 0) · INTERNET 권한 · debuggable 아님 · debug 키 서명 아님 · 판 번호가 1 이 아님(R332) ·
#        (주면) 서명이 처음 설치한 것과 같은가.
# 하나라도 어긋나면 끝값 1 — 그 APK 는 폰에 깔지 않는다. 🔴 키 · 비밀번호를 읽지 않는다.
set -u
APK="${1:-build/app/outputs/flutter-apk/app-release.apk}"
WANT="$(printf '%s' "${2:-}" | tr -d ': ' | tr 'A-F' 'a-f')"
ID=com.billybeom.autoalphaquant.operator
SDK="${ANDROID_HOME:-${LOCALAPPDATA:-$HOME/Android}/Android/Sdk}"
SDK="${SDK//\\//}"
BT="$(ls -d "$SDK"/build-tools/* 2>/dev/null | sort -V | tail -1)"
AAPT="$BT/aapt2"
[ -f "$AAPT.exe" ] && AAPT="$AAPT.exe"
SIGNER="$BT/lib/apksigner.jar"
JAVA="/c/Program Files/Android/Android Studio/jbr/bin/java.exe"
command -v java >/dev/null 2>&1 && JAVA=java
[ -n "${JAVA_HOME:-}" ] && JAVA="$JAVA_HOME/bin/java"
bad=0
ok() { echo "  ok   $1"; }
no() { echo "  NG   $1"; bad=1; }
die() { echo "NG $1"; exit 1; }

[ -f "$APK" ] || die "APK 가 없습니다: $APK"
[ -f "$AAPT" ] && [ -f "$SIGNER" ] || die "Android build-tools 를 찾지 못했습니다: $SDK"
BADGE="$("$AAPT" dump badging "$APK" 2>&1)" || die "APK 를 읽지 못했습니다"
CERT="$("$JAVA" -jar "$SIGNER" verify --print-certs "$APK" 2>&1)" || die "서명을 확인하지 못했습니다(서명 없음 · 깨짐)"
BADGE="$(printf '%s\n' "$BADGE" | tr -d '\r')"
CERT="$(printf '%s\n' "$CERT" | tr -d '\r')"

echo "# $APK"
got="$(printf '%s\n' "$BADGE" | sed -n "s/^package: name='\([^']*\)'.*/\1/p")"
if [ "$got" = "$ID" ]; then ok "앱 id = $ID"; else no "앱 id = $got (운영 앱 = $ID)"; fi
if printf '%s\n' "$BADGE" | grep -q "^uses-permission: name='android.permission.INTERNET'"; then
  ok "INTERNET 권한"
else
  no "INTERNET 권한 없음 — KIS · Supabase 에 닿지 못합니다"
fi
if printf '%s\n' "$BADGE" | grep -q '^application-debuggable'; then no "debuggable 빌드"; else ok "debuggable 아님"; fi
vc="$(printf '%s\n' "$BADGE" | sed -n "s/^package: .* versionCode='\([0-9]*\)'.*/\1/p")"
vn="$(printf '%s\n' "$BADGE" | sed -n "s/^package: .* versionName='\([^']*\)'.*/\1/p")"
if [ -n "$vc" ] && [ "$vc" -gt 1 ]; then ok "판 = $vn (번호 $vc)"; else no "판 번호 = ${vc:-없음} — 커밋 수로 매긴 판이 아닙니다(낮은 판 덮어 깔기를 막지 못함)"; fi
shas="$(printf '%s\n' "$CERT" | sed -n 's/.*certificate SHA-256 digest: *//p' | sort -u)"
n="$(printf '%s\n' "$shas" | grep -c .)"
if [ "$n" = 1 ]; then ok "서명자 하나"; else no "서명자 수 = $n"; fi
if printf '%s\n' "$CERT" | grep -qi 'CN=Android Debug'; then no "debug 키로 서명됨"; else ok "debug 키 아님"; fi
echo "  서명 SHA-256 = $shas"
if [ -n "$WANT" ]; then
  if [ "$shas" = "$WANT" ]; then ok "처음 설치한 서명과 같음"; else no "처음 설치한 서명과 다름 — 깔려면 폰의 앱을 지워야 합니다(원장 · 키가 사라짐)"; fi
fi
if [ "$bad" = 0 ]; then echo "OK 깔아도 됩니다 — adb install -r \"$APK\""; else echo "NG 깔지 마십시오"; fi
exit "$bad"
