#!/usr/bin/env bash
# ============================================================================
# check_goldens_selftest.sh — 정답지 위조 방지(tool/check_goldens.sh) 자가 시험(🆕 설계 13 §8 R470)
#
# 무엇을 하나: 임시 폴더의 빈 git 저장소에 커밋을 합성해(파일을 꺼내지 않는다) 경우마다 검사를 돌린다 —
#   고침 · 지움 · 이름 바꿈 = 실패(1) · 추가 · 정답지 아닌 파일 = 통과 · 라벨 = 통과 · 비교 못 함 = 실패(2).
#   지키는 자리마다 이 저장소의 실제 파일 하나로 본다(폴더가 옮겨져 검사가 헛돌면 여기서 드러난다).
# 언제 도나: CI «경계 규칙» 잡 · check_goldens.sh 를 고칠 때 손으로. 성공 = exit 0.
# 🔴 저장소 파일은 건드리지 않는다(임시 저장소만 고친다 · 내용은 base · edited 같은 합성 글자뿐).
# ============================================================================
set -u
SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
BAD=0
export GIT_AUTHOR_NAME=selftest GIT_AUTHOR_EMAIL=selftest@example.invalid
export GIT_COMMITTER_NAME=selftest GIT_COMMITTER_EMAIL=selftest@example.invalid

V=packages/core_engine/test/golden/vectors
# 지키는 자리마다 하나 — 실제 파일이어야 한다.
GUARDED_FILES=(
  "$V/gv31_breaker_vectors.json"
  "$V/ledger_hash_v1.json"
  "$V/sessions_xkrx.json"
  packages/core_engine/test/vectors/saf309_vector.json
  packages/core_engine/test/replay/data/spy.csv.gz
  packages/core_engine/test/replay/fixtures/regime_parity.json
  packages/domain_contracts/test/contracts/support/golden/aftertax_full_S7.json
  "$(cd "$SRC" && git ls-files 'packages/ui_*/goldens/*.png' | head -n 1)"
)
# 지키지 않는 자리 — 계약 창마다 다시 찍히는 화면 표본 · 설명 글 · 하네스.
FREE_FILES=(
  packages/domain_contracts/fixtures/m9/allocation_editor.json
  "$V/SOURCES.md"
  packages/core_engine/test/golden/golden_vectors.dart
)
for f in "${GUARDED_FILES[@]}" "${FREE_FILES[@]}"; do
  [ -n "$f" ] && [ -f "$SRC/$f" ] && continue
  echo "✗ 표본 파일이 저장소에 없다: «$f» — 지키는 자리가 옮겨졌는가"; BAD=1
done

cd "$WORK" && git init -q .
blob() { printf '%s\n' "$1" | git hash-object -w --stdin; }
OLD=$(blob base); NEW=$(blob edited)
put() { local b="$1" f; shift; for f in "$@"; do printf '100644 %s\t%s\n' "$b" "$f"; done | git update-index --add --index-info; }
drop() { git update-index --force-remove "$1"; }
commit() { git commit-tree "$(git write-tree)" "$@" -m case </dev/null; }

put "$OLD" "${GUARDED_FILES[@]}" "${FREE_FILES[@]}"
BASE=$(commit)

# want <이름> <기대 값> [밑동] [라벨] — 지금 색인을 PR 커밋 하나로 보고 견준 뒤 색인을 밑동으로 되돌린다.
want() {
  local name="$1" code="$2" base="${3:-$BASE}" label="${4:-false}" out rc
  out=$(bash "$SRC/tool/check_goldens.sh" "$base" "$(commit -p "$BASE")" "$label" 2>&1 </dev/null); rc=$?
  if [ "$rc" -eq "$code" ]; then echo "✓ $name"; else echo "✗ $name: $code 이어야 하는데 $rc"; echo "$out" | tail -n 5; BAD=1; fi
  git read-tree "$BASE"
}

want '바뀐 것 없음 = 통과' 0
for f in "${GUARDED_FILES[@]}"; do put "$NEW" "$f"; want "고침 = 실패 — $f" 1; done
put "$NEW" "${FREE_FILES[@]}"
want '표본 · 설명 글 · 하네스 고침 = 통과' 0
put "$NEW" "$V/gv99_new.json"
want '새 정답지 추가 = 통과' 0
put "$NEW" "$V/gv99_new.json" "$V/gv31_breaker_vectors.json"
want '추가에 고침이 섞임 = 실패' 1
drop "$V/gv31_breaker_vectors.json"
want '지움 = 실패' 1
drop "$V/gv31_breaker_vectors.json"; put "$OLD" "$V/gv31_renamed.json"
want '이름 바꿈 = 실패' 1
put "$NEW" "$V/gv31_breaker_vectors.json"
want '고침 + 승인 라벨 = 통과' 0 "$BASE" true

# 밑동이 앞으로 나갔어도(남의 PR 이 정답지를 고침) 이 PR 이 고친 것이 아니면 통과한다.
put "$NEW" "$V/sessions_xkrx.json"
OTHER=$(commit -p "$BASE"); git read-tree "$BASE"
want 'main 에서 남이 고친 것은 이 PR 의 고침이 아니다' 0 "$OTHER"

NONE=0123456789012345678901234567890123456789
want '비교 실패(없는 커밋) = 실패' 2 "$NONE"
want '비교 실패는 라벨로도 못 지나간다' 2 "$NONE" true
want '공통 조상 없음 = 실패' 2 "$(commit -m orphan)"

if [ $BAD -ne 0 ]; then echo "== 자가 시험 실패"; exit 1; fi
echo "== 자가 시험 통과"
exit 0
