#!/usr/bin/env bash
# ============================================================================
# check_boundaries.sh — 경계 규칙 기계 검사
#
# 무엇을 하나:
#   [1] 🔴 실패: ui_* 패키지의 pubspec.yaml 에 금지 패키지가 의존으로 있는가
#   [2] 🔴 실패: ui_* 패키지의 lib/ 코드가 금지 패키지를 import 하는가
#   [3] 🔴 실패: domain_contracts 가 Flutter·엔진·DB를 의존하는가(순수 Dart 원칙)
#   [4] 🟡 경고: ui_* 의 lib/l10n/labels.dart 밖에서 한국어 «문자열 리터럴»이
#              발견되는가 (사유 문구 생성 후보 — 사람이 봐야 판정 가능)
#   [5] 🔴 실패: ui_* 의 lib/ 코드 줄에 링크 리터럴(`aaq://`·`handbook://`)이 있는가 (01 §4-4 · 계약 v1.1)
#   [5b] 🔴 실패: ui_* 의 lib/ 코드 줄이 **파라미터 라우트 상수**(`AppRoutes.*` 중 값에 `/:` 가 든 것)를
#              참조하는가 — 패턴에 값을 끼워 링크를 조립하는 길(규칙 ③). 목록은 app_links.dart 에서 뽑는다
#              (🆕 계약 v1.5 · 01 §15-3) — 🔵 셸(ui_shell)은 제외: 라우트 테이블·파서가 그 상수를 쓰는 유일한 자리다 ·
#              같은 대상에서 `AppLinkSchemes` 참조도 실패(스킴 보간으로 링크를 조립하는 길)
#   [5c] 🔴 실패: ui_* 의 test/ Dart 코드 줄에 링크 리터럴이 있는가 — 테스트도 링크를 픽스처 값으로
#              비교한다(02 §3-1 ⓕ 의 기계화 · 🆕 계약 v1.5 · 01 §15-3) — 🔵 셸(ui_shell)은 제외: 라우트 표본은
#              `AppRoutes.all` 패턴에서 만든다(C-17·C-18)
#   [6] 🔴 실패: viewer 조립 앱(apps/app_viewer_*/lib)이 J-3 사전 저널 폼 `package:ui_journal/journal_draft.dart`
#              (또는 그 안쪽 `src/journal_draft/`)를 import 하는가 (🆕 설계 13 §8 R351 · 01 §8 미결 393 · docs/TARGETS.md T-3)
#   [7] 🔴 실패: viewer 조립 앱(apps/app_viewer_*/lib)이 `package:ui_analytics/planner.dart` 를
#              import 하는가 (🆕 계약 v1.4 · 01 §14-1 · docs/TARGETS.md T-4)
#   [8] 🔴 실패: viewer 조립 앱(apps/app_viewer_*)의 **전이 의존 그래프**(pubspec `dependencies:` 의 `path:` 를
#              재귀로 따라감 · dev_dependencies 제외)에 core_engine · broker_gateway · trading_runtime · data_sync ·
#              sqlite3 가 있는가 (🆕 설계 13 §8 R53 I3 · 지도 D1 · 01 §1-1 · docs/TARGETS.md)
#   [9] 🔴 실패: read_model_client(뷰어 전용 읽기 패키지)의 pubspec 직접 의존 · lib/ import 에 엔진 · 주문 · 원장 ·
#              decimal · flutter 가 있는가 (🆕 설계 13 §8 R53 I3)
#   🔵 [6][8][9] 자가 시험 = tool/check_boundaries_selftest.sh(저장소 사본에 경우를 꾸며 돌린다 · CI 경계 잡이 돌린다 · R53 I6 · 🆕 R351 [6])
#
# 왜 있나: 위반이 「잘못된 화면」이 아니라 「빌드 실패」로 나타나야 리뷰가
#   병목이 되지 않는다(청사진 §9-2 · 00_README §5 · 01 §7 C-3/C-5).
#
# 어떻게 부르나:  melos run check:boundaries     (또는)  bash tool/check_boundaries.sh
# 어디서 도나:    저장소 루트. Git Bash(Windows)·Ubuntu(CI) 둘 다.
#
# 🔴 이 스크립트를 통과시키려고 금지 목록을 줄이지 말 것. 목록이 틀렸다고
#    생각되면 01 §1-1(의존성 규칙 표)을 먼저 고치고, 그 커밋에서 여기를 고친다.
# ============================================================================

set -u   # 미정의 변수는 오류. (set -e 는 쓰지 않는다 — grep의 «없음»=1 이 정상이라)

# 저장소 루트로 이동 — 어디서 불러도 같게 돌게.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$ROOT_DIR" || exit 1

FAIL=0
WARN=0

# ── 금지 목록 (01 §1-1 · 07 §9 기계 검사 1과 같은 집합) ──────────────────────
# ui_* 는 domain_contracts · flutter · riverpod 만 의존한다.
# 🆕 계약 v1.2(01 §12-1) — 저장 패키지 7종(shared_preferences … sqlite3). 입력 초안은 포트(DraftStore)로만.
FORBIDDEN_UI='core_engine|decimal|broker_gateway|trading_runtime|data_sync|sqflite|supabase|http|dio|shared_preferences|flutter_secure_storage|path_provider|hive|isar|drift|sqlite3'
# domain_contracts 는 순수 Dart. decimal 은 허용(금액 타입의 근거),
# flutter_lints 도 허용(규칙 YAML만 담은 순수 Dart 패키지 — analysis_options 주석 참조).
# 그래서 flutter 계열은 접두 일치로 뭉뚱그리지 않고 아래 [3]에서 따로 본다.
FORBIDDEN_CONTRACTS='core_engine|broker_gateway|trading_runtime|data_sync|sqflite|sqlite3|supabase'
FLUTTER_DEP_RE='^[[:space:]]+flutter(_test|_localizations)?[[:space:]]*:'

say()  { printf '%s\n' "$*"; }
fail() { printf '🔴 %s\n' "$*"; FAIL=1; }
warn() { printf '🟡 %s\n' "$*"; WARN=1; }

say "── 경계 규칙 검사 (root: $ROOT_DIR)"

# ── [1][2] ui_* 패키지 ──────────────────────────────────────────────────────
UI_PKGS=$(ls -d packages/ui_* 2>/dev/null || true)

if [ -z "$UI_PKGS" ]; then
  say "ℹ️  packages/ui_* 가 아직 없다 — [1][2][4] 건너뜀 (스캐폴드 단계에서는 정상)"
else
  for pkg in $UI_PKGS; do
    name="$(basename "$pkg")"

    # [1] pubspec 의존 — dependencies/dev_dependencies 블록 전체를 본다.
    #     "금지 이름이 pubspec 어디에도 없을 것"이 규칙이므로 블록 파싱은 하지
    #     않는다(주석에 적힌 금지어도 잡히지만, 그건 지우면 되는 소음이다).
    if [ -f "$pkg/pubspec.yaml" ]; then
      # 접두 일치로 본다 — supabase_flutter·sqflite_common 처럼 이름이 늘어난
      # 변종이 규칙을 빠져나가지 못하게.
      hits=$(grep -nE "^[[:space:]]+($FORBIDDEN_UI)[A-Za-z0-9_]*[[:space:]]*:" "$pkg/pubspec.yaml" || true)
      if [ -n "$hits" ]; then
        fail "[C-3] $name/pubspec.yaml 에 금지 의존이 있다 — ui_* 는 domain_contracts·flutter·riverpod 만:"
        printf '     %s\n' "$hits"
      fi
    else
      warn "$pkg 에 pubspec.yaml 이 없다"
    fi

    # [2] import 그래프
    if [ -d "$pkg/lib" ]; then
      hits=$(grep -rnE "package:($FORBIDDEN_UI)[A-Za-z0-9_]*/" "$pkg/lib" || true)
      if [ -n "$hits" ]; then
        fail "[C-3] $name/lib 이 금지 패키지를 import 한다:"
        printf '     %s\n' "$hits"
      fi
    fi
  done
fi

# ── [3] domain_contracts 순수성 ─────────────────────────────────────────────
DC="packages/domain_contracts"
if [ -f "$DC/pubspec.yaml" ]; then
  hits=$(grep -nE "^[[:space:]]+($FORBIDDEN_CONTRACTS)[A-Za-z0-9_]*[[:space:]]*:" "$DC/pubspec.yaml" || true)
  hits="$hits$(grep -nE "$FLUTTER_DEP_RE" "$DC/pubspec.yaml" || true)"
  if [ -n "$hits" ]; then
    fail "[01 §1-1] domain_contracts 는 순수 Dart 여야 한다(Flutter·엔진·DB 미의존 — flutter_lints·decimal 은 예외):"
    printf '     %s\n' "$hits"
  fi
  if [ -d "$DC/lib" ]; then
    hits=$(grep -rnE "package:(($FORBIDDEN_CONTRACTS)[A-Za-z0-9_]*|flutter|flutter_test)/" "$DC/lib" || true)
    if [ -n "$hits" ]; then
      fail "[01 §1-1] domain_contracts/lib 이 금지 패키지를 import 한다:"
      printf '     %s\n' "$hits"
    fi
  fi
fi

# ── [4] 한국어 문자열 리터럴 (경고만) ───────────────────────────────────────
# 🔴 왜 경고인가: 이 검사는 «정적 UI 라벨»과 «사유 문구»를 구별하지 못한다
#    (01 §1-5 · 07 §10-4). 기계가 할 수 있는 것은 «labels.dart 밖에 한국어
#    문자열이 있다»까지고, 그것이 위반인지는 사람이 본다(검수 4항 ②).
#    주석·문서 주석의 한국어는 정상이므로 «따옴표 안»만 본다 — 그래도 한국어
#    주석 안에 따옴표가 있으면 오탐이 난다. 그래서 실패가 아니라 경고다.
KOREAN_RE="['\"][^'\"]*[가-힣][^'\"]*['\"]"

# 자기 점검: 로케일이 UTF-8이 아니면 위 문자 범위가 조용히 아무것도 못 잡는다.
# 「검사를 돌렸는데 0건」과 「검사가 죽어서 0건」은 다르므로 여기서 구별한다.
KOREAN_SCAN="$UI_PKGS"
if ! printf "%s\n" "'테스트'" | grep -qE "$KOREAN_RE" 2>/dev/null; then
  warn "[C-5] 한국어 리터럴 검사를 건너뛴다 — 이 셸의 로케일(LANG=${LANG:-미설정})에서 한글 범위 매칭이 동작하지 않는다. CI에서는 LANG=C.UTF-8 로 돈다."
  KOREAN_SCAN=""
fi

if [ -n "$KOREAN_SCAN" ]; then
  for pkg in $KOREAN_SCAN; do
    [ -d "$pkg/lib" ] || continue
    hits=$(grep -rnE "$KOREAN_RE" "$pkg/lib" 2>/dev/null \
           | grep -v '/lib/l10n/labels\.dart:' \
           | grep -vE '^[^:]+:[0-9]+:[[:space:]]*(//|///|\*)' \
           || true)
    if [ -n "$hits" ]; then
      warn "[C-5] $(basename "$pkg"): lib/l10n/labels.dart 밖에 한국어 문자열이 있다 — 정적 라벨인지 사유 문구인지 사람이 판정할 것:"
      printf '     %s\n' "$hits" | head -40
      cnt=$(printf '%s\n' "$hits" | wc -l | tr -d ' ')
      [ "$cnt" -gt 40 ] && printf '     … 외 %s건\n' "$((cnt - 40))"
    fi
  done
fi

# ── [5] 링크 리터럴 (01 §4-4 내비게이션 계약 · 계약 v1.1) ────────────────────
# 🔴 「링크는 데이터로 온다」 — 화면(ui_*)은 링크를 만들지 않으므로 `aaq://`·`handbook://`
#    문자열이 화면 코드에 있을 이유가 없다. 있으면 그것이 곧 «화면이 목적지를 지어냈다»다.
#    고정 목적지가 필요하면 `AppRoutes.*` 상수를 쓴다(화면 명세가 그 버튼을 명시한 경우만).
#    주석 줄은 건너뛴다(설명은 정상) — 코드 줄의 따옴표 안 리터럴만 잡는다.
LINK_RE="['\"](aaq|handbook)://"
for pkg in $UI_PKGS; do
  [ -d "$pkg/lib" ] || continue
  hits=$(grep -rnE "$LINK_RE" "$pkg/lib" 2>/dev/null \
         | grep -vE '^[^:]+:[0-9]+:[[:space:]]*(//|///|\*)' \
         || true)
  if [ -n "$hits" ]; then
    fail "[§4-4] $(basename "$pkg"): 화면 코드에 링크 리터럴이 있다 — 링크는 DTO 가 준 값을 AppLinkOpener 에 그대로 넘긴다:"
    printf '     %s\n' "$hits" | head -20
  fi
done

# ── [5b] 파라미터 라우트 상수 · 스킴 (🆕 계약 v1.5 · 01 §15-3 · 01 §4-4 규칙 ②③) ──
# 🔴 [5] 는 리터럴만 잡는다 — `AppRoutes.journalDecision.replaceAll(':decisionId', id)` 처럼 **상수로**
#    링크를 조립하면 [5] 를 지난다. 파라미터가 든 링크는 언제나 엔진이 완성해서 주므로 화면 코드가
#    파라미터 라우트 상수를 참조할 이유가 없다(고정 목적지 상수는 규칙 ④ 대로 허용 — 여기서 보지 않는다).
#    목록은 손으로 적지 않는다 — app_links.dart 에서 값에 `/:` 가 든 상수 이름을 뽑는다.
#    선언이 두 줄로 나뉘어도(dart format 80열) 이어 읽는다. 뽑힌 목록에 두 줄 선언의 견본
#    `rebalanceEvent`·`journalRebalance`(🆕 v1.5)·`ledgerExecutionGapMonth`(🆕 v1.6 · 01 §15-4)가 없으면
#    추출이 낡은 것이다 — 일부만 뽑혀도 공허하게 통과하지 않게 실패시킨다.
#    같은 대상에서 `AppLinkSchemes` 참조도 실패: `'${AppLinkSchemes.app}://rebalance/event/$id'` 처럼 스킴을
#    보간하면 [5](리터럴)·상수 검사를 둘 다 지난다. 화면은 링크를 파싱·조립하지 않으므로 스킴을 쓸 일이 없다.
#    🔵 셸(ui_shell)은 대상이 아니다 — 라우트 테이블에 패턴을 등록하고 파라미터를 꺼내는 일이 셸 몫이다
#       (01 §4-4 · 04 §1-2). 화면 패키지만 본다.
SCREEN_PKGS=$(ls -d packages/ui_* 2>/dev/null | grep -v '/ui_shell$' || true)
ROUTES_FILE='packages/domain_contracts/lib/src/navigation/app_links.dart'
if [ -f "$ROUTES_FILE" ]; then
  PARAM_ROUTES=$(tr '\n' ' ' < "$ROUTES_FILE" \
                 | grep -oE "static const String [A-Za-z0-9_]+ =[[:space:]]*'aaq://[^']*/:[^']*'" \
                 | sed -E 's/static const String ([A-Za-z0-9_]+).*/\1/' \
                 | paste -sd'|' -)
else
  PARAM_ROUTES=''
fi
MISSING_SAMPLES=''
for sample in rebalanceEvent journalRebalance ledgerExecutionGapMonth; do
  printf '%s\n' "$PARAM_ROUTES" | tr '|' '\n' | grep -qx "$sample" \
    || MISSING_SAMPLES="$MISSING_SAMPLES $sample"
done
if [ -n "$MISSING_SAMPLES" ]; then
  fail "[5b] $ROUTES_FILE 에서 파라미터 라우트 상수를 제대로 뽑지 못했다(없음:$MISSING_SAMPLES · 뽑힌 것: ${PARAM_ROUTES:-없음}) — 경로나 선언 모양이 바뀌었다(검사가 공허해진다)."
else
  for pkg in $SCREEN_PKGS; do
    [ -d "$pkg/lib" ] || continue
    hits=$(grep -rnE "AppRoutes\.($PARAM_ROUTES)\b" "$pkg/lib" 2>/dev/null \
           | grep -vE '^[^:]+:[0-9]+:[[:space:]]*(//|///|\*)' \
           || true)
    if [ -n "$hits" ]; then
      fail "[5b] $(basename "$pkg"): 화면 코드가 파라미터 라우트 상수를 참조한다 — 파라미터가 든 링크는 엔진이 완성해서 준다(01 §4-4 규칙 ③):"
      printf '     %s\n' "$hits" | head -20
    fi
  done
fi
for pkg in $SCREEN_PKGS; do
  [ -d "$pkg/lib" ] || continue
  hits=$(grep -rnE "AppLinkSchemes\." "$pkg/lib" 2>/dev/null \
         | grep -vE '^[^:]+:[0-9]+:[[:space:]]*(//|///|\*)' \
         || true)
  if [ -n "$hits" ]; then
    fail "[5b] $(basename "$pkg"): 화면 코드가 AppLinkSchemes 를 참조한다 — 스킴 보간으로 링크를 조립하는 길이다(01 §4-4 규칙 ②③):"
    printf '     %s\n' "$hits" | head -20
  fi
done

# ── [5c] 테스트의 링크 리터럴 (🆕 계약 v1.5 · 01 §15-3 · 02 §3-1 ⓕ) ───────────────
# 🔴 화면 테스트는 링크를 **픽스처 값**과 비교한다(`RecordingLinkOpener.opened` == 픽스처의 deep_link).
#    테스트에 `'aaq://…'` 를 적으면 계약(픽스처)과 갈라진 기대값이 생긴다. `.dart` 의 코드 줄만 본다
#    (골든 README 같은 설명문·주석 줄은 건너뛴다).
for pkg in $SCREEN_PKGS; do
  [ -d "$pkg/test" ] || continue
  hits=$(grep -rnE --include='*.dart' "$LINK_RE" "$pkg/test" 2>/dev/null \
         | grep -vE '^[^:]+:[0-9]+:[[:space:]]*(//|///|\*)' \
         || true)
  if [ -n "$hits" ]; then
    fail "[5c] $(basename "$pkg"): 테스트 코드에 링크 리터럴이 있다 — 링크는 픽스처 값으로 비교한다(02 §3-1 ⓕ):"
    printf '     %s\n' "$hits" | head -20
  fi
done

# ── [6] J-3 사전 저널 폼은 operator 전용 (🆕 설계 13 §8 R351 · 01 §8 미결 393 · docs/TARGETS.md T-3) ──
# 🔴 J-3 폼(+ X7 폼 셋 · 초안 포트 · 명령 주입)은 배럴 밖 라이브러리 `package:ui_journal/journal_draft.dart` 에 있고
#    **operator 앱만** import 한다(결정 9b «폰 전용»). viewer 가 가져오면 throw 기본값 프로바이더가 들어와 폼이 에러로만 뜨고
#    저널 쓰기 길이 viewer 빌드에 실린다 — iOS 셸 가드는 `journalDraft` 를 읽기 뷰(`journalRead`)로 돌린다.
#    같은 규칙을 계약 시험 C-35 ⑥(viewer 앱 import 0 · ui_journal 안쪽 방향)과 앱 시험 `viewer_lib_guard_test`(R347)도 본다 —
#    [7](플래너) + C-35 ⑥ 이 두 겹인 것과 같은 모양이고, 이 검사는 SDK 없이 경계 잡에서 먼저 거른다.
#    그 안쪽(`package:ui_journal/src/journal_draft/…`)으로 바로 들어가는 길도 같은 실패다. 주석 줄은 건너뛴다(설명은 정상).
JOURNAL_DRAFT_RE="['\"]package:ui_journal/(journal_draft\.dart|src/journal_draft/[^'\"]*)['\"]"
for app in apps/app_viewer_*; do
  [ -d "$app/lib" ] || continue
  hits=$(grep -rnE "$JOURNAL_DRAFT_RE" "$app/lib" 2>/dev/null \
         | grep -vE '^[^:]+:[0-9]+:[[:space:]]*(//|///|\*)' \
         || true)
  if [ -n "$hits" ]; then
    fail "[6] $(basename "$app"): viewer 앱이 J-3 사전 저널 폼(package:ui_journal/journal_draft.dart)을 import 한다 — 폼은 operator 전용이다(결정 9b · TARGETS T-3):"
    printf '     %s\n' "$hits" | head -20
  fi
done

# ── [7] 플래너는 operator 전용 (🆕 계약 v1.4 · 01 §14-1 · docs/TARGETS.md T-4) ──
# 🔴 S7-4 입금 플래너는 배럴 밖 라이브러리 `package:ui_analytics/planner.dart` 에 있고
#    **operator 앱만** import 한다(`DEPOSIT_REGISTER` = operator 전용 · 뷰어 미리보기는 v1 제외).
#    viewer 가 가져오면 throw 기본값 프로바이더가 들어와 플래너가 에러로만 뜬다 — 셸은 `planDeposit` 라우트를
#    «폰에서만 쓸 수 있습니다» 부재 안내로 등록한다(01 §14 · 미결 62).
#    같은 규칙을 `ui_analytics/lib` 안쪽 방향(planner 밖 파일이 planner 를 import 0)까지 C-35 ⑥ 이 본다.
#    주석 줄은 건너뛴다(설명은 정상).
PLANNER_RE="['\"]package:ui_analytics/planner\.dart['\"]"
for app in apps/app_viewer_*; do
  [ -d "$app/lib" ] || continue
  hits=$(grep -rnE "$PLANNER_RE" "$app/lib" 2>/dev/null \
         | grep -vE '^[^:]+:[0-9]+:[[:space:]]*(//|///|\*)' \
         || true)
  if [ -n "$hits" ]; then
    fail "[7] $(basename "$app"): viewer 앱이 플래너(package:ui_analytics/planner.dart)를 import 한다 — 플래너는 operator 전용이다(01 §14-1 · TARGETS T-4):"
    printf '     %s\n' "$hits" | head -20
  fi
done

# ── [8] viewer 전이 의존 그래프 (🆕 설계 13 §8 R53 I3 · 지도 D1 · 01 §1-1) ─────────────────
# 🔴 viewer 에는 엔진 · 주문 · 원장 코드가 «컴파일되지 않아야» 한다 — 직접 의존만 보면 data_sync → core_engine
#    같은 전이 통로를 놓친다(지도 X1). pubspec 의 `dependencies:` 블록만 읽고(dev 제외) `path:` 를 재귀로 따라간다.
#    CI 잡에 SDK 가 없어 pub 해석기를 쓰지 않는다 — 호스티드 의존은 이름만 본다(그 아래는 저장소 밖).
VIEWER_FORBIDDEN_RE='^(core_engine|broker_gateway|trading_runtime|data_sync|sqlite3)([A-Za-z0-9_]*)$'
pubspec_deps() {  # $1 = pubspec.yaml → 줄마다 «N 이름» 또는 «P 이름 경로»
  awk '
    /^dependencies:[[:space:]]*$/ { inb = 1; next }
    /^[^[:space:]#]/ { inb = 0 }
    inb && /^  [A-Za-z0-9_]+:/ { n = $1; sub(/:.*/, "", n); print "N " n; cur = n; next }
    inb && /^    path:[[:space:]]*/ { p = $2; print "P " cur " " p }
  ' "$1"
}
declare -A GRAPH_SEEN
graph_walk() {  # $1 = 패키지 폴더(절대) → 줄마다 «의존이름 들여온패키지»
  local dir="$1" kind a b sub
  [ -f "$dir/pubspec.yaml" ] || return 0
  while read -r kind a b; do
    if [ "$kind" = "N" ]; then
      printf '%s %s\n' "$a" "$(basename "$dir")"
    elif [ "$kind" = "P" ]; then
      sub="$(cd "$dir/$b" 2>/dev/null && pwd)" || continue
      if [ -z "${GRAPH_SEEN[$sub]:-}" ]; then
        GRAPH_SEEN[$sub]=1
        graph_walk "$sub"
      fi
    fi
  done < <(pubspec_deps "$dir/pubspec.yaml")
}
for app in apps/app_viewer_*; do
  [ -f "$app/pubspec.yaml" ] || continue
  GRAPH_SEEN=()
  abs="$(cd "$app" && pwd)"
  GRAPH_SEEN[$abs]=1
  hits=$(graph_walk "$abs" | awk -v re="$VIEWER_FORBIDDEN_RE" '$1 ~ re { print $1 " ← " $2 }' | sort -u || true)
  if [ -n "$hits" ]; then
    fail "[8] $(basename "$app"): viewer 의 전이 의존 그래프에 엔진 · 주문 · 원장 패키지가 있다 — viewer 는 read_model_client 로만 읽는다(01 §1-1 · 설계 13 §8 R53):"
    printf '     %s\n' "$hits" | head -20
  fi
done

# ── [9] read_model_client 금지 의존 · import (🆕 설계 13 §8 R53 I3) ─────────────────────
RMC=packages/read_model_client
RMC_FORBIDDEN='core_engine|broker_gateway|trading_runtime|data_sync|sqlite3|decimal|flutter'
if [ -f "$RMC/pubspec.yaml" ]; then
  hits=$(pubspec_deps "$RMC/pubspec.yaml" | awk -v re="^($RMC_FORBIDDEN)([A-Za-z0-9_]*)$" '$1 == "N" && $2 ~ re { print $2 }' || true)
  if [ -n "$hits" ]; then
    fail "[9] read_model_client: pubspec dependencies 에 금지 패키지가 있다(01 §1-1):"
    printf '     %s\n' "$hits" | head -20
  fi
  if [ -d "$RMC/lib" ]; then
    hits=$(grep -rnE "['\"]package:($RMC_FORBIDDEN)[A-Za-z0-9_]*/" "$RMC/lib" 2>/dev/null \
           | grep -vE '^[^:]+:[0-9]+:[[:space:]]*(//|///|\*)' \
           || true)
    if [ -n "$hits" ]; then
      fail "[9] read_model_client: lib/ 가 금지 패키지를 import 한다(01 §1-1):"
      printf '     %s\n' "$hits" | head -20
    fi
  fi
else
  fail "[9] packages/read_model_client 가 없다 — viewer 의 유일한 읽기 통로다(설계 13 §8 R53)"
fi

# ── 결과 ────────────────────────────────────────────────────────────────────
say "──"
if [ "$FAIL" -ne 0 ]; then
  say "❌ 경계 규칙 위반이 있다. 위 🔴 항목을 고치기 전에는 병합할 수 없다."
  say "   근거: 11_앱설계/01_M2_도메인계약 §1-1·§7(C-3) · 00_README §5"
  exit 1
fi
if [ "$WARN" -ne 0 ]; then
  say "✅ 실패 항목 없음. 🟡 경고는 사람이 판정한다(검수 4항 ② 사유 문구)."
else
  say "✅ 경계 규칙 통과."
fi
exit 0
