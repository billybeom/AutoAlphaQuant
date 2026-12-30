#!/usr/bin/env bash
# ============================================================================
# check_style_selftest.sh — 화면 스타일 검사(check_style.sh) 자가 시험
#
# 무엇을 하나: 작은 가짜 저장소를 임시 폴더에 만들고 세 번 돌린다 —
#   A 바른 화면 = 통과 · B 규칙마다 하나씩 어긴 화면 = 아홉 항목이 모두 그 번호와 그 자리로 실패 ·
#   C 까닭 적은 예외 = 통과, 까닭이 빈 예외 = 실패.
# 어떻게 부르나: bash tool/check_style_selftest.sh   (성공 = exit 0 · 저장소 파일은 건드리지 않는다)
# ============================================================================
set -u
TOOL="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/check_style.sh"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
BAD=0
ok()  { printf '✓ %s\n' "$1"; }
no()  { printf '✗ %s\n' "$1"; BAD=1; }
has() { case "$OUT" in *"$2"*) ok "$1";; *) no "$1 — «$2» 가 나와야 한다";; esac; }

UI="$WORK/packages/ui_x"; APP="$WORK/apps/app_x/lib"
mkdir -p "$WORK/packages/ui_shell/lib/src/theme" "$UI/lib/src" "$UI/test/golden/goldens" "$APP"
printf 'const Color pine = Color(0xFF007253);\nfinal t = ThemeData(useMaterial3: true);\n' > "$WORK/packages/ui_shell/lib/src/theme/aaq_theme.dart"
printf 'final app = MaterialApp(\n  theme: AaqTheme.light(),\n  darkTheme: AaqTheme.dark(),\n);\n' > "$APP/main.dart"
printf 'void main() => shoot(const GoodScreen(), const AlsoScreen());\n' > "$UI/test/golden/good_golden_test.dart"
: > "$UI/test/golden/goldens/good_light.png"; : > "$UI/test/golden/goldens/good_dark.png"
cat > "$UI/lib/src/good_screen.dart" <<'DART'
// 주석 속 Color(0xFF000000) · fontSize: 11 · ElevatedButton 은 보지 않는다.
class GoodScreen extends StatelessWidget {
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final PerfChartColors c = PerfChartColors.fromScheme(theme.colorScheme);
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(16),
      child: const Center(
        child: CircularProgressIndicator(),
      ),
    );
  }
}
DART

OUT=$(bash "$TOOL" "$WORK" 2>&1); RC=$?
[ $RC -eq 0 ] && ok 'A 바른 화면 = 통과' || { no "A 바른 화면이 실패했다"; echo "$OUT"; }

cat > "$UI/lib/src/bad_screen.dart" <<'DART'
class BadScreen extends StatelessWidget {
  final a = const Color(0xFF112233);
  final b = Colors.red;
  final c = const TextStyle(fontSize: 13);
  final d = ElevatedButton(onPressed: null);
  final e = Theme.of(context).brightness == Brightness.dark;
  final f = BorderRadius.circular(10.0);
  final g = const Center(
    child: Text('맨 글자'),
  );
}
DART
: > "$UI/test/golden/goldens/lone_light.png"
mkdir -p "$WORK/apps/app_y/lib"; printf 'final app = MaterialApp(\n  home: x,\n);\n' > "$WORK/apps/app_y/lib/main.dart"
OUT=$(bash "$TOOL" "$WORK" 2>&1); RC=$?
[ $RC -ne 0 ] && ok 'B 어긴 화면 = 실패' || no 'B 어긴 화면이 통과했다'
for n in 1 2 3 4 5 6 7 8 9; do has "B [$n] 이 잡는다" "🔴 [$n] "; done
has 'B [1] 자리(색 값)' 'bad_screen.dart:2 '; has 'B [1] 자리(Colors)' 'bad_screen.dart:3 '
has 'B [5] 자리(소수 적은 모서리)' 'bad_screen.dart:7 '; has 'B [6] 자리(두 줄)' 'bad_screen.dart:9 '
has 'B [7] 짝 없는 사진' 'lone  (어두운 쪽이 없다)'; has 'B [8] 사진 없는 화면' 'BadScreen'; has 'B [9] 테마 없는 앱' 'apps/app_y/lib/main.dart:1'
case "$OUT" in *good_screen*) no 'B 바른 화면까지 잡았다';; *) ok 'B 바른 화면은 잡지 않는다';; esac

rm -r "$WORK/apps/app_y" "$UI/lib/src/bad_screen.dart" "$UI/test/golden/goldens/lone_light.png"
printf 'final a = [\n  // style-ok: 카메라가 읽는 흑백\n  Color(0xFF000000),\n  Color(0xFFFFFFFF), // style-ok: 카메라가 읽는 흑백\n];\n' > "$UI/lib/src/qr.dart"
OUT=$(bash "$TOOL" "$WORK" 2>&1); RC=$?
[ $RC -eq 0 ] && ok 'C 까닭 적은 예외 = 통과' || { no 'C 까닭 적은 예외가 실패했다'; echo "$OUT"; }
printf 'final a = [\n  // style-ok:\n  Color(0xFF000000),\n  Color(0xFF111111),\n];\n' > "$UI/lib/src/qr.dart"
OUT=$(bash "$TOOL" "$WORK" 2>&1); RC=$?
{ [ $RC -ne 0 ]; } && has 'C 까닭이 빈 예외 = 실패' 'qr.dart:3 ' || no 'C 까닭이 빈 예외가 통과했다'

echo; [ $BAD -eq 0 ] && echo '✅ 화면 스타일 검사 자가 시험 통과' || echo '❌ 자가 시험 실패'
exit $BAD
