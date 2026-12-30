#!/usr/bin/env bash
# ============================================================================
# check_goldens.sh — 정답지(골든) 위조 방지 (🆕 설계 13 §8 R470 · 미결 670 ⓐ — 전에는 ci.yml 안에 있었다)
#
# 무엇을 하나: 두 커밋 사이에서 정답지가 «고쳐지거나 지워졌는지» 본다.
#   추가 = 통과 · 고침 / 지움 / 이름 바꿈 = 실패(승인 라벨이 있으면 통과) · 비교를 못 함 = 실패.
# 정답지 = 아래 GUARDED — ① 화면 그림(PNG) ② 매매 규칙 정답지(골든벡터 · 원장 해시 · 거래일 표)
#   ③ 26년 재현의 입력 · 정답지 ④ 계약 시험의 정답지.
# 왜 있나: 엔진 계산과 그 정답지를 함께 고친 PR 은 시험도 폰의 골든 자가검사도 모두 통과한다. 여기서만 드러난다.
#
# 🔴 화면 표본(packages/domain_contracts/fixtures/**)은 넣지 않는다 — 계약 창을 열 때마다 판 번호가 다시 찍혀
#    그때마다 라벨을 달아야 하고, 그러면 라벨이 뜻을 잃는다(2026-12-30 최근 병합 60개 중 약 30개가 고쳤다).
# 🔴 vectors/SOURCES.md · README.md · *.dart(하네스)도 정답지가 아니다(2026-09-17 PR #2 오탐).
#
# 부르는 법: bash tool/check_goldens.sh <밑동 커밋> <머리 커밋> [승인 라벨 있음 = true]
# 자가 시험: bash tool/check_goldens_selftest.sh
# 나가는 값: 0 통과 · 1 정답지가 고쳐짐 · 2 비교를 못 함
# ============================================================================
set -euo pipefail

BASE="${1:?밑동 커밋이 비었다}"
HEAD="${2:?머리 커밋이 비었다}"
APPROVED="${3:-false}"

GUARDED=(
  '*.golden.json'
  '*/test/golden/*.png'
  '*/goldens/*'
  'packages/core_engine/test/golden/vectors/*.json'
  'packages/core_engine/test/vectors/*.json'
  'packages/core_engine/test/replay/data/*'
  'packages/core_engine/test/replay/fixtures/*'
  'packages/domain_contracts/test/contracts/support/golden/*'
)

# 🔴 세 점(...) = 두 커밋의 **공통 조상**부터 비교한다(07 §9-4). 두 점이면 PR 이 열린 뒤 main 에 들어간 남의
#    고침까지 이 PR 의 것으로 잡힌다. 이름 바꿈은 «지움 + 추가»로 본다(--no-renames).
# 🔴 비교가 실패하면 «변경 없음»이 아니라 실패다 — 모르면 통과시키지 않는다(리뷰 6차 O1-N1).
if ! CHANGED=$(git diff --name-status --no-renames "$BASE...$HEAD" -- "${GUARDED[@]}"); then
  echo "❌ 두 커밋을 비교하지 못했다($BASE...$HEAD) — 정답지가 그대로인지 알 수 없다."
  echo "   공통 조상이 없거나 이력을 덜 받았을 때 난다(checkout 의 fetch-depth: 0 을 본다)."
  exit 2
fi

if [ -z "$CHANGED" ]; then
  echo "✅ 정답지 변경 없음"
  exit 0
fi
echo "── 정답지 변경 목록(A 추가 · M 고침 · D 지움)"
echo "$CHANGED"

TOUCHED=$(awk '$1 != "A"' <<<"$CHANGED")
if [ -z "$TOUCHED" ]; then
  echo "✅ 새로 더한 것만 있다 — 허용(01 §7 «최초 생성»)"
  exit 0
fi
echo "── 고쳐지거나 지워진 정답지:"
echo "$TOUCHED"
if [ "$APPROVED" = "true" ]; then
  echo "🟡 라벨 golden:approved 가 붙어 있어 통과시킨다. PR 본문에 «무엇이 왜 바뀌었는가»가 적혀 있어야 한다."
  exit 0
fi
echo "❌ 있던 정답지가 고쳐지거나 지워졌다."
echo "   시험이 깨졌다고 정답지를 맞추는 것은 위조다(01 §7 · packages/core_engine/test/golden/README.md)."
echo "   일부러 바꾼 것이면 PR 에 라벨 golden:approved 를 붙이고, 본문에 무엇을 왜 바꿨는지 적는다."
echo "   라벨을 붙인 뒤에는 PR 을 닫았다 다시 열어야 이 검사가 라벨을 읽는다(다시 돌리기만으로는 옛 라벨을 본다)."
exit 1
