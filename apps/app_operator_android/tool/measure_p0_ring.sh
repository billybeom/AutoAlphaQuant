#!/usr/bin/env bash
# R476(설계 01 §8 미결 664 ⓐ · 711) — 긴급(P0) 알림이 자리마다 몇 번 울리나를 에뮬레이터에서 잰다(약 3분).
#
#   flutter build apk --debug --target-platform android-x64 -t integration_test/p0_ring_probe.dart
#   bash tool/measure_p0_ring.sh emulator-5554 build/app/outputs/flutter-apk/app-debug.apk [<결과 파일>]
#
# `ONLY=blocked` 를 앞에 주면 막힘(⑬ ⑭)만(약 40초) · `ONLY=daily` 는 날이 바뀔 때(⑮ ~ ⑳)만 잰다(약 1분).
# ⑮ ~ ⑳ 은 에뮬레이터의 시계를 옮긴다 — 끝나면(중간에 멈춰도) 이 PC 의 시각으로 되돌린다.
# 읽는 것 = Android 이벤트 로그 `notification_alert`(알림 하나를 올릴 때마다 한 줄 · 소리나 진동이 1 이면 울림).
# 🔴 에뮬레이터에서만 돈다(기기 id 가 `emulator-` 로 시작하지 않으면 멈춘다) — 운영 폰에는 설치 · 지우기를 하지 않는다.
# 🔴 debug 앱(…operator.debug)만 만진다 · 키 · 계좌 · 원장 0(연습 글자).
set -u
DEV="${1:?adb 기기 id}"
APK="${2:?잴 debug APK}"
OUT="${3:-p0_ring_$(date +%Y%m%d_%H%M%S).txt}"
case "$DEV" in emulator-*) ;; *) echo "에뮬레이터에서만 잰다: $DEV" >&2; exit 2 ;; esac
ADB="${ADB:-adb}"
APP=com.billybeom.autoalphaquant.operator
PKG="$APP.debug"
FAIL=0

dev() { "$ADB" -s "$DEV" "$@" | tr -d '\r'; }
say() { echo "$*" | tee -a "$OUT"; }

# 지금까지의 이벤트를 버린다.
mark() { dev logcat -b events,main,crash -c; }

# 그 까닭의 깨어남이 [수]번 끝날 때까지(최대 30초) · 그 뒤 울림이 적힐 틈.
woke() {
  local i
  for i in $(seq 1 60); do
    [ "$(dev logcat -d -s flutter | grep -c "P0RING wake=$1 ")" -ge "$2" ] && break
    sleep 0.5
  done
  sleep 1.5
}

# 표시 뒤 이 앱의 상시 알림이 올라간 수 · 울린 수(소리나 진동).
rings() {
  dev logcat -b events -d -v brief | grep 'notification_alert' | grep "|$PKG|1|" \
    | sed 's/.*\[//; s/\].*//' \
    | awk -F, '{ n++; if ($2 + $3 > 0) r++ } END { printf "%d %d", n + 0, r + 0 }'
}

# 한 칸 — 이름 · 바라는 울림 수 · 할 일.
step() {
  local name="$1" want="$2"
  shift 2
  mark
  "$@"
  local got posts rung
  got="$(rings)"
  posts="${got% *}"
  rung="${got#* }"
  if [ "$rung" = "$want" ]; then
    say "ok   $name — 울림 $rung (올림 $posts)"
  else
    say "DIFF $name — 울림 $rung · 바라는 값 $want (올림 $posts)"
    FAIL=1
  fi
}

# 상태를 바꾸고 깨어남 한 번(Dart 가 바뀐 것만 올린다).
tell() { dev shell "am start -a android.intent.action.VIEW -d 'aaq://probe/$1' -n $PKG/$APP.MainActivity" >/dev/null 2>&1; woke app 1; }

# 실제 정확 알람 [수]번을 하나씩(수신기 → 서비스 → Dart) — 5초보다 이른 알람은 OS 가 5초로 늦춘다.
alarms() {
  local k
  for k in $(seq 1 "$1"); do
    dev shell am broadcast -n "$PKG/$APP.ops.ProbeReceiver" --el delayMs 5000 >/dev/null
    woke alarm "$k"
  done
}

home() { dev shell input keyevent KEYCODE_HOME; sleep 1; }

# 프로세스를 죽이고 시스템이 서비스를 되살릴 때까지(START_STICKY) 기다린다.
revive() { dev shell "run-as $PKG kill -9 $(dev shell pidof "$PKG")"; woke revived 1; }

off() { dev shell "am start -a android.intent.action.VIEW -d 'aaq://probe/off' -n $PKG/$APP.MainActivity" >/dev/null 2>&1; sleep 1.5; }
off_then() { off; tell "$1"; }

# 뒤에 있는 앱이 서비스를 «보통 시작»한다 → OS 가 앞에 세우기를 막는다(화면을 떠난 지 10초는 봐준다).
blocked() { dev shell am broadcast -n "$PKG/$APP.ops.ProbeReceiver" --ez plain true >/dev/null; woke start 1; sleep 2; }

# 사실 한 줄 — 이름 · 바라는 값 · 잰 값.
fact() {
  if [ "$3" = "$2" ]; then say "ok   $1 — $3"; else say "DIFF $1 — $3 · 바라는 값 $2"; FAIL=1; fi
}
denied() { dev shell "run-as $PKG cat shared_prefs/aaq_ops.xml" | sed -n 's/.*fgs_start_denied" value="\([0-9]*\)".*/\1/p'; }
foreground() { dev shell dumpsys activity services "$PKG" | grep -c 'isForeground=true'; }
crashes() { dev logcat -b crash -d | grep -c 'ForegroundServiceStartNotAllowedException'; }

# 시계를 KST [날 시각]으로 옮긴다 → 앱은 `time_set` 으로 깨어난다(알람과 같은 길 = 서비스가 다시 올리고 Dart 가 돈다).
clock() { dev shell cmd alarm set-time "$(date -d "$1 +0900" +%s)000" >/dev/null; }
at() { clock "$1"; woke time_set 1; }
at_then() { at "$1"; shift; "$@"; }
# 프로세스도 알림도 없는 채 [날 시각]이 되어 깨어난다(폰을 다시 켠 아침 꼴) — 기억한 알림과 Dart 의 알림이 잇달아 올라가도 한 번만 울려야
# 한다. 🔴 서비스를 먼저 내린다 — 그대로 죽이면 시스템이 1초 만에(시계를 옮기기 앞에) 되살려 어제 몫으로 한 번 울린다.
dead_until() { off; home; dev shell "run-as $PKG kill -9 $(dev shell pidof "$PKG")"; sleep 2; at "$1"; }
clock_back() {
  dev shell cmd alarm set-time "$(date +%s)000" >/dev/null
  dev shell settings put global auto_time 1
}

say "# R476 긴급 알림 울림 · $(date -Iseconds) · $DEV · API $(dev shell getprop ro.build.version.sdk) · $(basename "$APK")"
dev install -r -g "$APK" >/dev/null || { echo "설치 실패" >&2; exit 1; }
# 되살림이 «뒤에서 시작» 제한에 막히지 않게(운영 폰은 온보딩에서 배터리 예외를 켠다).
dev shell dumpsys deviceidle whitelist "+$PKG" >/dev/null
dev shell am force-stop "$PKG"
# 앞 실측이 남긴 연습 상태 · 기억한 알림을 지운다(debug 앱의 두 파일뿐).
dev shell "run-as $PKG rm -f files/p0_ring_probe.json shared_prefs/aaq_ops.xml"
sleep 1

if [ "${ONLY:-all}" = all ]; then
step "① 상시 상태(정상)" 0 tell "say?recon=0912"
step "② 상시 상태 — 깨어남 한 번" 0 alarms 1
step "③ 상시 → 새 긴급 A" 1 tell "say?ids=A&head=first&recon=0912"
home
step "④ 긴급 A 그대로 — 깨어남 세 번" 0 alarms 3
step "⑤ 긴급 A 그대로 — 대조 시각만 바뀜" 0 tell "say?ids=A&head=first&recon=1545"
step "⑥ 긴급 A 의 내용이 바뀜" 1 tell "say?ids=A&head=changed&recon=1545"
step "⑦ A 를 확인하기 전에 새 긴급 B" 1 tell "say?ids=A,B&head=changed&recon=1545"
home
step "⑧ 그대로 — 깨어남 한 번" 0 alarms 1
step "⑨ 서비스가 꺼진 채 새 긴급 C" 1 off_then "say?ids=C&head=third&recon=1545"
home
step "⑩ 프로세스가 죽었다 되살아남(같은 긴급)" 1 revive
step "⑪ 되살아난 뒤 — 깨어남 한 번" 0 alarms 1
step "⑫ 긴급 확인 → 정상" 0 tell "say?recon=1545"
fi

if [ "${ONLY:-all}" != daily ]; then
# 앞에 세우기가 막힐 때(미결 676 `I1-N1`) — 배터리 예외가 없는 폰.
dev shell dumpsys deviceidle whitelist "-$PKG" >/dev/null
tell "say?ids=D&head=fourth&recon=1545"
off
home
sleep 12
before="$(denied)"
step "⑬ 앞에 세우기가 막힌 깨어남 — 그래도 긴급은 뜨고 울린다" 1 blocked
fact "⑬ 죽은 횟수" 0 "$(crashes)"
fact "⑬ 막힌 횟수(하나 늘어남)" 1 "$(( $(denied) - ${before:-0} ))"
fact "⑬ 깨어남이 끝나면 서비스가 내려간다(남은 서비스)" 0 "$(dev shell dumpsys activity services "$PKG" | grep -c 'ServiceRecord{.*EngineService')"
step "⑭ 다음 알람 — 같은 긴급이라 조용하다" 0 alarms 1
fact "⑭ 서비스가 다시 앞에 섰다" 1 "$(foreground)"
fi

if [ "${ONLY:-all}" != blocked ]; then
# 확인하지 않은 긴급은 하루 한 번 다시 울린다(미결 711) — 하루 = 07:00 KST 부터.
dev shell dumpsys deviceidle whitelist "+$PKG" >/dev/null
trap clock_back EXIT
dev shell settings put global auto_time 0
clock "2027-01-24 23:50"
tell "say?ids=E&head=fifth&recon=2345"
home
step "⑮ 긴급 E 그대로 — 자정을 넘긴 깨어남(00:10)" 0 at "2027-01-25 00:10"
step "⑯ 그대로 — 아침 앞 깨어남(06:59)" 0 at "2027-01-25 06:59"
step "⑰ 그대로 — 그날 첫 깨어남(07:00)" 1 at "2027-01-25 07:00"
step "⑱ 그대로 — 같은 날 깨어남 두 번(09:10 과 알람)" 0 at_then "2027-01-25 09:10" alarms 1
step "⑲ 프로세스도 알림도 없이 다음 날 첫 깨어남 — 한 번만" 1 dead_until "2027-01-26 07:00"
tell "say?recon=0700"
home
step "⑳ 확인한 뒤의 다음 날 아침 — 조용하다" 0 at "2027-01-27 07:00"
fi

dev shell am force-stop "$PKG"
exit $FAIL
