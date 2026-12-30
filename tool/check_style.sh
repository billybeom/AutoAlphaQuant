#!/usr/bin/env bash
# ============================================================================
# check_style.sh — 화면 스타일 기계 검사 («상태가 곧 색» · 규칙 글 = docs/UI_STYLE.md)
#
# 무엇을 하나 (대상 = packages/ui_*/lib · apps/*/lib 의 손으로 쓴 .dart — 새 패키지 · 앱도 저절로 들어온다):
#   [1] 색     — 테마 밖 색(`Color(0x…)` · `Colors.*` …). 색은 `Theme.of(context).colorScheme` 에서만.
#   [2] 글자   — `fontSize:` · `fontFamily:` · 기울임. 글자는 `textTheme` 단계에서만.
#   [3] 옛 모양 — ElevatedButton · elevation · 그림자 · 그라데이션 · withOpacity.
#   [4] 모드   — 화면이 밝기를 직접 갈라 보거나 테마를 따로 만드는가. 두 모드는 색 역할이 알아서 가른다.
#   [5] 모서리 — 정한 단계(12 · 13 · 14 · 16 · 18 · 20 · 24 · 28 · 99) 밖의 값.
#   [6] 맨 글자 — 화면 한가운데 글자 하나뿐인 상태(`Center > Text`). 빈 · 읽지 못함 상태는 공용 조각으로.
#   [7] 짝     — 골든 사진에 밝은 쪽 · 어두운 쪽이 다 있는가.
#   [8] 사진   — 새 화면(`class …Screen`)이 골든 시험에 나오는가(= 두 모드 사진이 있는가).
#   [9] 앱     — `MaterialApp` 을 세우는 앱이 공용 테마 두 벌(`AaqTheme.light()` · `.dark()`)을 쓰는가.
#
# 까닭 있는 예외 = 그 줄 또는 바로 윗줄에  // style-ok: 까닭  (까닭이 비면 예외가 아니다).
#
# 왜 있나: 새 화면이 밝은 · 어두운 모드에서 같은 모양을 따라가는지를 사람 눈이 아니라 빌드가 지킨다.
# 어떻게 부르나:  melos run check:style   (또는)  bash tool/check_style.sh [저장소 폴더]
# 어디서 도나:    Git Bash(Windows) · Ubuntu(CI) 둘 다 · SDK 불필요.
# 자가 시험:      bash tool/check_style_selftest.sh
#
# 🔴 통과시키려고 허용 값을 늘리지 말 것 — 모양을 바꾸려면 aaq_theme.dart 와 docs/UI_STYLE.md 를 먼저 고친다.
# ============================================================================
set -u -o pipefail   # (set -e 는 쓰지 않는다 — grep 의 «없음»=1 이 정상이라)
ROOT="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
cd "$ROOT" || exit 1

FAIL=0
bad() { FAIL=1; printf '🔴 %s\n' "$1"; [ -n "${2:-}" ] && printf '%s\n' "$2" | sed 's/^/     /'; }
# 검사 도구가 돌지 못한 것을 «통과»로 읽지 않는다.
broken() { bad "$1 검사 자체가 돌지 못했다 — 위 오류를 본다"; }

THEME='packages/ui_shell/lib/src/theme/aaq_theme.dart'
LIBS=$(find packages/ui_*/lib apps/*/lib -name '*.dart' ! -name '*.g.dart' ! -name '*.freezed.dart' 2>/dev/null | grep -vxF "$THEME" | sort)
if [ -z "$LIBS" ] || [ ! -f "$THEME" ]; then
  bad '검사할 화면 코드나 공용 테마를 찾지 못했다 — 폴더가 바뀌었으면 이 검사도 함께 고친다.'
  exit 1
fi

# ── [1]~[6] 줄 검사 — 주석은 떼고 본다([9] 의 재료도 같이 모은다) ───────────────────────────────────────
HITS=$(printf '%s\n' "$LIBS" | tr '\n' '\0' | xargs -0 awk '
  function hit(n, what) { printf "[%s] %s:%d  %s\n", n, FILENAME, FNR, what }
  FNR == 1 { prev = ""; carry = 0 }
  {
    sub(/\r$/, "")
    marked = ($0 ~ /\/\/ *style-ok: *[^ ]/)
    code = $0; sub(/\/\/.*/, "", code)
    blank = (code ~ /^[ \t]*$/)
    if (blank) { if (marked) carry = 1; next }
    shown = code; gsub(/^[ \t]+|[ \t]+$/, "", shown)
    if (!marked && !carry) {
      c = code; gsub(/Colors\.transparent/, "", c)
      if (c ~ /(^|[^A-Za-z0-9_])(Color\((0x|[0-9])|Color\.from[A-Z(]*|Colors\.|CupertinoColors\.|HS[LV]Color)/) hit(1, shown)
      if (code ~ /fontSize:|fontFamily:|FontStyle\.italic/) hit(2, shown)
      if (code ~ /ElevatedButton|elevation:|[bB]oxShadow|shadowColor:|(Linear|Radial|Sweep)Gradient|withOpacity\(/) hit(3, shown)
      if (code ~ /(^|[^A-Za-z0-9_])ThemeData(\.[a-z]+)?\(|Brightness\.(light|dark)|platformBrightness/) hit(4, shown)
      rest = code
      while (match(rest, /circular\([0-9.]+\)/)) {
        v = substr(rest, RSTART + 9, RLENGTH - 10) + 0
        if (v != 12 && v != 13 && v != 14 && v != 16 && v != 18 && v != 20 && v != 24 && v != 28 && v != 99) hit(5, shown)
        rest = substr(rest, RSTART + RLENGTH)
      }
      if (code ~ /Center\(child: *(const +)?Text\(/ || (prev ~ /Center\([ \t]*$/ && code ~ /^[ \t]*child: *(const +)?Text\(/)) hit(6, shown)
    }
    if (FILENAME ~ /^apps\//) {
      split(FILENAME, d, "/")
      if (code ~ /AaqTheme\.light\(\)/) print "[light] " d[2]
      if (code ~ /AaqTheme\.dark\(\)/) print "[dark] " d[2]
      if (!marked && !carry && code ~ /(^|[^A-Za-z0-9_])MaterialApp(\.router)?\(/) print "[app] " d[2] " " FILENAME ":" FNR
    }
    carry = 0; prev = code
  }
') || broken '[1]~[6]'
name() { case $1 in
  1) echo '테마 밖 색 — Theme.of(context).colorScheme 의 역할 색을 쓴다';;
  2) echo '글자 크기 · 글꼴 직접 지정 — Theme.of(context).textTheme 단계를 쓴다';;
  3) echo '옛 모양(띄운 단추 · 그림자 · 그라데이션) — FilledButton · OutlinedButton · 면 색으로 나눈다';;
  4) echo '화면이 밝기를 직접 가른다 — 색 역할이 두 모드를 가른다';;
  5) echo '정한 단계 밖의 모서리 — 12 · 13 · 14 · 16 · 18 · 20 · 24 · 28 · 99';;
  6) echo '한가운데 맨 글자 — 묶음의 공용 조각(…ErrorView · …Empty · SafetyReadFailed)을 쓴다';;
esac; }
for n in 1 2 3 4 5 6; do
  H=$(printf '%s\n' "$HITS" | grep -F "[$n] " | cut -c5-)
  [ -n "$H" ] && bad "[$n] $(name $n)" "$H"
done

# ── [7] 골든 짝 ──────────────────────────────────────────────────────────────
PNGS=$(find packages/ui_*/test -path '*/goldens/*.png' ! -path '*/zz_preview/*' ! -path '*/failures/*' 2>/dev/null | sort)
LONE=$(printf '%s\n' "$PNGS" | awk '
  /_light\.png$/ { k = $0; sub(/_light\.png$/, "", k); L[k] = 1; next }
  /_dark\.png$/  { k = $0; sub(/_dark\.png$/,  "", k); D[k] = 1; next }
  NF { print $0 "  (이름 끝에 _light · _dark 가 없다)" }
  END { for (k in L) if (!(k in D)) print k "  (어두운 쪽이 없다)"
        for (k in D) if (!(k in L)) print k "  (밝은 쪽이 없다)" }') || broken '[7]'
[ -n "$LONE" ] && bad '[7] 골든 사진의 짝이 없다 — 밝은 쪽 · 어두운 쪽을 함께 찍는다' "$LONE"

# ── [8] 새 화면의 사진 ───────────────────────────────────────────────────────
SHOT=$(find packages/ui_*/test/golden -name '*.dart' 2>/dev/null | tr '\n' '\0' | xargs -0 cat 2>/dev/null | grep -oE '[A-Z][A-Za-z0-9]*Screen' | sort -u | tr '\n' ' ')
DEFS=$(printf '%s\n' "$LIBS" | grep '^packages/' | tr '\n' '\0' | xargs -0 grep -noE '^class [A-Z][A-Za-z0-9]*Screen ' /dev/null)
MISS=$(printf '%s\n' "$DEFS" | awk -v shot="$SHOT" '
  BEGIN { n = split(shot, a, " "); for (i = 1; i <= n; i++) S[a[i]] = 1 }
  NF { split($0, p, "class "); c = p[2]; gsub(/ /, "", c); if (!(c in S)) print p[1] " " c }') || broken '[8]'
[ -n "$MISS" ] && bad '[8] 두 모드 사진이 없는 화면 — 그 묶음의 test/golden 에 골든 시험을 더한다' "$MISS"

# ── [9] 앱의 테마 ────────────────────────────────────────────────────────────
NAKED=$(printf '%s\n' "$HITS" | awk '
  $1 == "[light]" { L[$2] = 1 } $1 == "[dark]" { D[$2] = 1 } $1 == "[app]" { A[$3] = $2 }
  END { for (k in A) if (!(A[k] in L) || !(A[k] in D)) print k }') || broken '[9]'
[ -n "$NAKED" ] && bad '[9] 공용 테마 두 벌을 쓰지 않는 앱 — theme: AaqTheme.light() · darkTheme: AaqTheme.dark()' "$NAKED"

if [ $FAIL -ne 0 ]; then
  echo
  echo '❌ 화면 스타일 검사 실패 — 고치는 법 = docs/UI_STYLE.md · 까닭이 있으면 그 줄 위에  // style-ok: 까닭'
  exit 1
fi
echo "✅ 화면 스타일 — 코드 $(printf '%s\n' "$LIBS" | grep -c .)개 · 골든 $(printf '%s\n' "$PNGS" | grep -c .)장"
