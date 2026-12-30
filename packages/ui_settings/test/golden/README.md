# `test/golden/` — 위젯 골든 스냅샷 (~~**아직 비어 있다**~~ → ~~**6장** · R6a 병합 PR #146 `9840603` · 2026-11-14~~ → ~~**14장** · R6b 병합 PR #155 `f58e2f9` · 2026-11-14~~ → ~~**26장** · R6c1 병합 PR #168 `b3b759c` · 2026-11-14~~ → ~~**28장** · R6c2 병합 PR #176 `02099df` · 2026-11-15 · 🏁 R6 · ✅ R6 test-only 병합 뒤 **28장 그대로**(PR #184 `e36a310` · 테스트 파일만 · PNG 0 변경)~~ → ~~**36장** · R7a 병합 PR #197 `18d241b` · 2026-11-15(🔁 통합 대행)~~ → ~~**44장** · R7b 병합 PR #210 `6195b88` · 2026-11-17~~ → ~~**50장** · R7c 병합 PR #216 `2faf253` · 2026-11-17 · 🏁 R7 · ✅ R7 test-only 병합 뒤 **50장 그대로**(PR #219 `5e80280` · #220 `684347d` · 테스트 파일 · lib 주석만 · PNG 0 변경)~~ → ~~**58장** · R8a 병합 PR #236 `9af1e8a` · 2026-11-18(1회차 반려 → 재제출 → 2회차 merge · 기존 50장 무변경)~~ → ~~**66장** · R9a 병합 PR #240 `050c44d` · 2026-11-18(1회차 반려 → 재제출 = 보고 글만 · 커밋 0 → 2회차 merge · 기존 58장 무변경)~~ → ~~**74장** · R9b 병합 PR #243 `f2dbab7` · 2026-11-19(1회차 merge · C4 정정 0 · 기존 66장 무변경)~~ → ~~**80장** · R9c 병합 PR #251 `09003ec` · 2026-11-19(1회차 merge-with-fixes · C4 정정 = PR 본문 표기 기록 1 · 기존 74장 무변경 · 🏁 R9 · ✅ R8·R9 test-only 병합 뒤 **80장 그대로**(PR #253 `4bed845` · 2026-11-19 · 테스트 파일만 · PNG 0 변경)~~ → **84장** · R8b 병합 PR #307 `30d67a82` · 2026-11-21(1회차 merge · C4 정정 0 · 기존 80장 무변경 · 🏁 R8))

정본: 01_M2_도메인계약 **§7** · 07_AI어시스턴트_배포프롬프트 **§9** 기계 검사 4

## 🔴 «최초 생성»과 «재생성»은 다르다

| 구분 | 누가 | 규칙 |
|---|---|---|
| **뷰모델 골든** `*.golden.json`(C-1) | 🔴 M2(Claude) 소유 | 화면 담당은 **읽기만**. 깨지면 표시 계약이 바뀐 것이므로 **고치지 말고 질문 목록에 올린다** |
| **위젯 골든 PNG**(C-2) | 화면 담당 | **신규 화면의 최초 베이스라인은 그 화면을 만드는 PR에서 함께 커밋**한다. 이후 **픽스처가 그대로인데 다시 찍는 것은 위조**이며 반려 |

병합 검사는 `git diff --name-status`로 **A(추가)**와 **M(수정)**을 구별한다.

## 하네스

- 🆕 계약 v1.18(01 §27 · K-y) — `golden_support.dart` = M2 가 `ui_shell` 판을 복사해 두었다(픽스처 → DTO · 고정 크기 폰 · light/dark) ·
  비교기(`flutter_test_config.dart`·`shift_tolerant_compare.dart`) = R6a 첫 카드가 첫 골든과 함께 `ui_shell` 판을 옮긴다(✅ 옮김 · R6a 병합 PR #146 `9840603` · 2026-11-14).

## 규칙

- 렌더 입력은 `packages/domain_contracts/fixtures/`다. **화면 담당은 픽스처를 수정하지 않는다.**
- light / dark 두 벌.
- 임계 조정은 M2가 한다.
- 🔴 골든에 **실키·실계좌번호가 절대 들어가지 않게** 한다. 렌더 입력은 합성 픽스처뿐이고, 계좌는 별칭만 보인다. 뷰어 빌드 프레임에서는 시크릿 컨트롤이 **아예 없는 것**이 정답이다.

## 🆕 R6(계약 v1.18 전제 · 🔀 3분할 ✅ 확정) — `S01`(R6a) · `S07`(R6b) · `S05`(R6c) (2026-11-13 조립 · ✅ 선행 = 계약 v1.18 병합 PR #142 squash `b582c49` · ✅ R6a 병합 PR #146 `9840603` 2026-11-14(1회차 반려 → 재제출 → 2회차 merge) · ✅ R6b 병합 PR #155 `f58e2f9` 2026-11-14(1회차 반려 → 재제출 → 2회차 merge) · ~~R6c 조립 전(선행 = 계약 v1.19)~~ ✅ 계약 v1.19 병합 PR #163 `6b8ed02` · R6c 🔀 2분할 · ✅ R6c1 병합 PR #168 `b3b759c` 2026-11-14(1회차 merge-with-fixes) · ~~R6c2 ▶ 「푸시해」 뒤~~ ✅ R6c2 병합 PR #176 `02099df` 2026-11-15(1회차 반려 → 재제출 → 2회차 merge) · 🏁 R6 · ✅ R6 test-only PR #184 `e36a310` 2026-11-15(테스트 3파일만 · 골든 0 변경 · 28장 그대로))

- 카드 = `docs/ai-context/send/_완료/R6a-Bob-M9S01.md`(R6a · ✅ 병합 PR #146 `9840603` 2026-11-14 · 1회차 반려 → 재제출 `_완료/R6a-Bob-M9S01-재제출.md` → 2회차 merge) · R6b = `docs/ai-context/send/_완료/R6b-Bob-M9S07.md`(✅ 병합 PR #155 `f58e2f9` 2026-11-14 · 1회차 반려 → 재제출 `_완료/R6b-Bob-M9S07-재제출.md` → 2회차 merge) · R6c `R6c-Bob-M9S05` = ~~조립 전(선행 = 계약 v1.19)~~ 🔀 2분할 — R6c1 = `docs/ai-context/send/_완료/R6c1-Bob-M9S05a.md`(✅ 병합 PR #168 `b3b759c` 2026-11-14 · 1회차 merge-with-fixes) · R6c2 = `docs/ai-context/send/_완료/R6c2-Bob-M9S05b.md`(✅ 병합 PR #176 `02099df` 2026-11-15 · 1회차 반려 → 재제출 `_완료/R6c2-Bob-M9S05b-재제출.md` → 2회차 merge · `m9s05_hold_keys` + R6c1 PNG 12 다시 찍기 · `golden:approved`).
- 이 절은 통합 담당이 쓴다(화면 담당 무수정 — 카드 «고치면 반려» 목록에 `test/golden/README.md`). 다음 카드는 이 절 끝에 줄을 더한다(새 절 0).

### 1. 골든 이름 — R6a 3이름 × 2 = 6장

| 이름 | 장수 | 테스트 파일 | 입력 · 크기 · 위치 전제(맨 아래 · 머리) |
|---|---|---|---|
| `m9s01_home` | 2 | `test/golden/m9s01_golden_test.dart` | `m9/settings_home`(묶음 3 · 카드 11 · 칩 = 관찰 중 + 승격 줄 · 연간 리뷰 링크) · 390×1120(`_kM9s01Tall` · 키 큰 판 · 발주자 확인 ①) · 맨 아래 `Key('m9s01-asof')` dy **1048** < 1120 · 머리 `Key('m9s01-chip')` dy 0.0 |
| `m9s01_no_review` | 2 | 〃 | `m9/settings_home_no_review`(리뷰 링크 0 · 승격 줄 0) · 390×1120 · `m9s01-asof` dy **964** < 1120 · 머리 0.0 |
| `m9s01_viewer` | 2 | 〃 | `m9/settings_home_viewer`(뷰어 판 · 폰 전용 행 0 · 카드 3) · 390×844(`kGoldenPhoneSize` 무수정) · `m9s01-asof` dy **516** < 844 · 머리 0.0 |

- 공통: 흐름 = 클로저 칸 non-null(`(WidgetTester t) async {}`) · 가짜 = testWidgets 안에서 새로 · 시계 `FixedClock(kGoldenNowUtc)` · 탭을 찍는 골든 0 · 골든 높이 = 재량 + 기록 확장 ⓐ~ⓔ(12 §3).
- 🆕 **R6a 병합본 실측**(PR #146 squash `9840603` · 2026-11-14 · Bob `7c5ac34`(커밋 7) + 재제출 `60803aa`(테스트 파일 +11 · lib·PNG 0) · C4 재실측 일치(`lessThan(0.0)` 임시 · 이름마다 `--plain-name` · 1회차 · 2회차) · light = dark · 머리 dy 0.0): `m9s01_home` **1048** · `m9s01_no_review` **964**(390×1120) · `m9s01_viewer` **516**(390×844) — 드라이런 dy 와 같음 · PNG = 드라이런과 바이트 다름(리뷰 행 · 묶음 머리 Row 정렬 기본값 · 재량 · dy 영향 0 · 12 §3 ⓐ · ⓒ · ⓔ · C4Q-10 기록만 · 🔵 드라이런 가지 `dry/r6a` 골든 높이는 1080 = 카드 확정 1120 이전 판 · C4Q-12 · R6b 드라이런 밑동 = 이 병합본(C4r6a-9)) · 비교기 = `test/flutter_test_config.dart` · `test/golden/shift_tolerant_compare.dart`(`ui_shell` 판 복사) · `ui_settings` 테스트 **23**(뷰 16 · 골든 6 · 자리표시 1) · `git ls-tree` PNG **6** · 질문 파일 `docs/ai-context/inbox/M9S01_questions.md` A1~A3 ✅.

### 2. 장수(계획)

- R6 시작 **0장** → R6a 병합 뒤 **6장**(+ `m9s01_*` 6 · ✅ 2026-11-14 PR #146 `9840603` · `git ls-tree` 6) → R6b 병합 뒤 **14장**(+ `m9s07_connections` · `m9s07_telegram` · `m9s07_locked` · `m9s07_viewer` × 2 · ✅ 2026-11-14 PR #155 `f58e2f9` · `git ls-tree` 14) → R6c(`m9s05_*` · v1.19 표본 · 계획) → R6c1 병합 뒤 **26장**(+ `m9s05_*` 12 · ✅ 2026-11-14 PR #168 `b3b759c`) → R6c2 병합 뒤 **28장**(+ `m9s05_hold_keys` 2 · R6c1 12장 다시 찍기 · ✅ 2026-11-15 PR #176 `02099df` · `git ls-tree` 28) → R6 test-only PR 병합 뒤 **28장 그대로**(✅ 2026-11-15 PR #184 `e36a310` · 테스트 파일만 · 장수 변화 0 · `git ls-tree` `fef59a3` 28) → R7a 병합 뒤 **36장**(+ `m9s02_*` 8 · ✅ 2026-11-15 PR #197 `18d241b` · `git ls-tree` 36) → R7b 병합 뒤 **44장**(+ `m9s06_*` 8 · ✅ 2026-11-17 PR #210 `6195b88` · `git ls-tree` 44) → R7c 병합 뒤 **50장**(+ `m9s03_*` 6 · ✅ 2026-11-17 PR #216 `2faf253` · `git ls-tree` 50) → R7 test-only PR 병합 뒤 **50장 그대로**(✅ 2026-11-17 PR #219 `5e80280` · #220 `684347d` · 테스트 파일 · lib 주석만 · 장수 변화 0 · `git ls-tree` `684347d` 50) → R8a 병합 뒤 **58장**(+ `m9s13_*` 8 · ✅ 2026-11-18 PR #236 `9af1e8a` · `git ls-tree` 58) → R9a · R9b · R9c 병합 뒤 **80장**(«🆕 R9» 절 · ✅ 2026-11-19 PR #251 `09003ec` · `git ls-tree` 80) → R8·R9 test-only PR 병합 뒤 **80장 그대로**(✅ 2026-11-19 PR #253 `4bed845` · 테스트 파일만 · 장수 변화 0 · `git ls-tree` `4bed845` 80).

### 3. 골든 이름 — R6b 4이름 × 2 = 8장(✅ 병합 PR #155 `f58e2f9` · 2026-11-14)

| 이름 | 장수 | 테스트 파일 | 입력 · 동작 주입 · 크기 · 위치 전제(맨 아래 · 머리) |
|---|---|---|---|
| `m9s07_connections` | 2 | `test/golden/m9s07_golden_test.dart` | `m9/connections` · operator(`UnimplementedSettingsActions` · 버튼 있음) · 390×1040(`_kM9s07Tall` · 키 큰 판 · 발주자 확인 ①) · 맨 아래 `Key('m9s07-asof')` dy **956** < 1040 · 머리 `ValueKey('m9s07-row-0')` dy 0.0 |
| `m9s07_telegram` | 2 | 〃 | `m9/connections_telegram` · operator · 390×844(`kGoldenPhoneSize` 무수정) · `m9s07-asof` dy **788** < 844 · 머리 `m9s07-row-0` 0.0 |
| `m9s07_locked` | 2 | 〃 | `m9/connections_locked` · operator · 390×844 · `m9s07-asof` dy **796** < 844 · 머리 `Key('m9s07-locked')` 0.0 |
| `m9s07_viewer` | 2 | 〃 | `m9/connections`(`m9s07_connections` 와 같은 표본) · null(뷰어 = 버튼 부재) · 390×844 · `m9s07-asof` dy **740** < 844 · 머리 `m9s07-row-0` 0.0 |

- 공통: 흐름 = 클로저 칸 non-null(`(WidgetTester t) async {}`) · 가짜 = testWidgets 안에서 새로(`FakeSettingsOpsStatusRepository` · `RecordingLinkOpener`) · 시계 `FixedClock(kGoldenNowUtc)` · 탭을 찍는 골든 0.
- 🆕 **R6b 병합본 실측**(PR #155 squash `f58e2f9` · 2026-11-14 · Bob `be89e09`(커밋 6) + 재제출 `30704c9`(테스트 파일 +11/−5 · lib·PNG 0) · C4 재실측 일치(이름마다 `--plain-name` · 1회차 · 2회차) · light = dark · 머리 dy 0.0): `m9s07_connections` **956**(390×1040 · `_kM9s07Tall`) · `m9s07_telegram` **788** · `m9s07_locked` **796** · `m9s07_viewer` **740**(390×844) — 드라이런 dy 와 같음 · PNG 8 = 드라이런과 바이트 같음 · 동작 주입 = operator 3이름(`UnimplementedSettingsActions`) · viewer = null · `ui_settings` 테스트 **60**(R6a 23 + `connections_test` 29 + 골든 8) · `git ls-tree` PNG **14**(`m9s01` 6 + `m9s07` 8) · 질문 파일 `docs/ai-context/inbox/M9S07_questions.md` A1~A4 ✅.

### 4. 골든 이름 — R6c1 6이름 × 2 = 12장(✅ 병합 PR #168 `b3b759c` · 2026-11-14 · 🔵 R6c2 가 12장 다시 찍음 — 새 dy = §5)

| 이름 | 장수 | 테스트 파일 | 입력 · 동작 주입 · 크기 · 위치 전제(맨 아래 · 머리) |
|---|---|---|---|
| `m9s05_sim_auto` | 2 | `test/golden/m9s05_golden_test.dart` | `m9/operations_sim_auto` · operator(`UnimplementedSettingsActions`) · 390×2160(`_kM9s05Tall` · 카드 확정값) · 맨 아래 `Key('m9s05-asof')` dy **1072** < 2160 · 머리 `Key('m9s05-chip')` dy 0.0 |
| `m9s05_sim_complete` | 2 | 〃 | `m9/operations_sim_complete` · operator · 390×2160 · `m9s05-asof` dy **1104** < 2160 · 머리 `m9s05-chip` 0.0 |
| `m9s05_live_observe` | 2 | 〃 | `m9/operations_live_observe` · operator · 390×2160 · `m9s05-asof` dy **636** < 2160 · 머리 `m9s05-chip` 0.0 |
| `m9s05_live_promotable` | 2 | 〃 | `m9/operations_live_promotable` · operator · 390×2160 · `m9s05-asof` dy **692** < 2160 · 머리 `m9s05-chip` 0.0 |
| `m9s05_advisory` | 2 | 〃 | `m9/operations_advisory` · operator · 390×2160 · `m9s05-asof` dy **624** < 2160 · 머리 `m9s05-chip` 0.0 |
| `m9s05_locked` | 2 | 〃 | `m9/operations_locked` · operator · 390×2160 · `m9s05-asof` dy **692** < 2160 · 머리 `Key('m9s05-locked')` 0.0 |

- 공통: 흐름 = 클로저 칸 non-null(`(WidgetTester t) async {}`) · 가짜 = testWidgets 안에서 새로(`FakeSettingsOperationsRepository` · `RecordingLinkOpener`) · 시계 `FixedClock(kGoldenNowUtc)` · 탭을 찍는 골든 0 · 높이 한 값 `_kM9s05Tall`(R6c2 와 같은 값).
- 🆕 **R6c1 병합본 실측**(PR #168 squash `b3b759c` · Bob `00668d3`(커밋 4) · C4 재실측 일치(이름마다 `--plain-name`) · 병합 기록 재실측 일치(`lessThan(0.0)` 임시 · 되돌림) · light = dark): `m9s05_sim_auto` **1072** · `m9s05_sim_complete` **1104** · `m9s05_live_observe` **636** · `m9s05_live_promotable` **692** · `m9s05_advisory` **624** · `m9s05_locked` **692** — 드라이런 dy 와 같음 · PNG 12 = 드라이런과 바이트 같음 · R6c2 가 12장을 다시 찍는다(`golden:approved`) · `ui_settings` 테스트 **110**(R6b 60 + `operations_test` 38 + 골든 12) · `git ls-tree` PNG **26**(`m9s01` 6 + `m9s07` 8 + `m9s05` 12) · 질문 파일 `docs/ai-context/inbox/M9S05_questions.md` A1~A6 ✅.

### 5. 골든 이름 — R6c2 1이름 × 2 = 2장 + R6c1 12장 다시 찍기(✅ 병합 PR #176 `02099df` · 2026-11-15)

| 이름 | 장수 | 테스트 파일 | 입력 · 동작 주입 · 크기 · 위치 전제(맨 아래 · 머리) |
|---|---|---|---|
| `m9s05_sim_auto` | 2(다시 찍기) | `test/golden/m9s05_golden_test.dart` | `m9/operations_sim_auto` · operator · 390×2160(`_kM9s05Tall`) · `m9s05-asof` dy **2064** < 2160 · 머리 `m9s05-chip` 0.0 |
| `m9s05_sim_complete` | 2(다시 찍기) | 〃 | `m9/operations_sim_complete` · operator · 390×2160 · `m9s05-asof` dy **1828** < 2160 · 머리 `m9s05-chip` 0.0 |
| `m9s05_live_observe` | 2(다시 찍기) | 〃 | `m9/operations_live_observe` · operator · 390×2160 · `m9s05-asof` dy **1540** < 2160 · 머리 `m9s05-chip` 0.0 |
| `m9s05_live_promotable` | 2(다시 찍기) | 〃 | `m9/operations_live_promotable` · operator · 390×2160 · `m9s05-asof` dy **1596** < 2160 · 머리 `m9s05-chip` 0.0 |
| `m9s05_advisory` | 2(다시 찍기) | 〃 | `m9/operations_advisory` · operator · 390×2160 · `m9s05-asof` dy **1508** < 2160 · 머리 `m9s05-chip` 0.0 |
| `m9s05_locked` | 2(다시 찍기) | 〃 | `m9/operations_locked` · operator · 390×2160 · `m9s05-asof` dy **1476** < 2160 · 머리 `Key('m9s05-locked')` 0.0 |
| `m9s05_hold_keys` | 2(새) | `test/golden/m9s05_board_golden_test.dart` | `m9/operations_live_hold_keys` · operator(`UnimplementedSettingsActions`) · 390×2160 · `m9s05-asof` dy **1424** < 2160 · 머리 `m9s05-chip` 0.0 |

- 🆕 **R6c2 병합본 실측**(PR #176 squash `02099df` · 2026-11-15 · Bob `d500433`(커밋 5) + 재제출 `7cc7ea8`(테스트 파일 +7/−9 · lib·PNG 0) · C4 재실측 일치(이름마다 `--plain-name` · 1회차 · 2회차) · 병합 기록 재실측 일치(`lessThan(0.0)` 임시 · 되돌림) · light = dark · 머리 dy 0.0): PNG **28**(`m9s01` 6 + `m9s07` 8 + `m9s05` 14) · 다시 찍은 R6c1 12장(`m9s05_sim_auto` **2064** · `m9s05_sim_complete` **1828** · `m9s05_live_observe` **1540** · `m9s05_live_promotable` **1596** · `m9s05_advisory` **1508** · `m9s05_locked` **1476**) · 새 2장 `m9s05_hold_keys` **1424**(`test/golden/m9s05_board_golden_test.dart`) · 390×2160(`_kM9s05Tall`) — 드라이런 dy 와 같음 · PNG 14 = 드라이런 `0465cbda` 와 바이트 같음 · `golden:approved`(통합 담당) · `ui_settings` 테스트 **140**(R6c1 110 + `operations_board_test` 28 + 골든 2) · 질문 파일 `docs/ai-context/inbox/M9S05_questions.md` A7~A13 ✅ · 🏁 R6.
- 🆕 **R6 test-only PR 실측**(PR #184 squash `e36a310` · 2026-11-15 · 통합 담당 · 밑동 `b46aff7` · head `04ffef0` · 테스트 파일 3개만 +119/−67 — `settings_home_test` · `connections_test` · `operations_board_test` · 골든 테스트·PNG·lib·픽스처·fakes 0 변경 · 같은 날 lib 주석 PR #185 `fef59a3` = `operations.dart` 주석 2줄 · 골든 영향 0): `*.png` diff 0 · `git ls-tree` `fef59a3` = `goldens/` **28장 그대로**(장수 변화 0) · 골든 포함 `flutter test` **+141** 통과(140 + 1 · 골든 재생성 0 · `--update-goldens` 0 · PR 실측 · 병합본 재실행 0 · CI 3/3) · `domain_contracts` **+466 ~30** · 근거 변이 H1(S01 리뷰 줄 겹침) = 밑동 `b46aff7` 판에선 골든 `m9s01_home` · `m9s01_viewer` 만 잡던 것 → 뷰 KILLED · H2(S01 오래됨 배너 겹침) · C1(S07 loading 뼈대 주입 null 일 때만) = 전체 SURVIVED(오래됨 · loading 골든 없음) → 뷰 KILLED.

## 🆕 R7(계약 v1.20 전제 · 🔀 3분할) — `S02`(R7a) · `S06`(R7b) · `S03`(R7c) · ✅ R7 test-only PR #219 `5e80280` · #220 `684347d` 2026-11-17(테스트 3파일 · lib 주석만 · 골든 0 변경 · 50장 그대로)

카드 = `docs/ai-context/send/_완료/R7a-Bob-M9S02.md`(✅ 병합 PR #197 squash `18d241b` · 2026-11-15 · 1회차 merge · 🔁 통합 대행 — lib = Bob `f2fa385c` · 테스트·골든 = 통합 담당 · 발주자 예외 1회) · R7b(`S06`) = `docs/ai-context/send/_완료/R7b-Bob-M9S06.md`(✅ 병합 PR #210 squash `6195b88` · 2026-11-17 · 1회차 merge · Bob 구현 · PR 대행 게시) · ~~R7b(`S06`) · R7c(`S03`) = 조립 전(R7b 선행 ✅ 계약 v1.21 PR #189 `81bf79c`)~~ · R7c(`S03`) = `docs/ai-context/send/_완료/R7c-Bob-M9S03.md`(✅ 병합 PR #216 squash `2faf253` · 2026-11-17 · 1회차 merge · Bob 구현 · PR 대행 게시 · 🏁 R7) · ~~R7c(`S03`) = 조립 전(선행 ✅ R7b 병합 · ⬜ 계약 1.22.0 창)~~.

### 6. 골든 이름 — R7a 4이름 × 2 = 8장(✅ 병합 PR #197 `18d241b` · 2026-11-15)

| 이름 | 장수 | 테스트 파일 | 입력 · 동작 주입 · 슬롯 · 크기 · 위치 전제(맨 아래 · 머리) |
|---|---|---|---|
| `m9s02_live` | 2 | `test/golden/m9s02_golden_test.dart` | `credentials.json` · operator(`UnimplementedSettingsActions`) · 슬롯 = `FakeSettingsSlotRecorder().build`(테두리 상자) · 390×960(`_kM9s02Tall` · 카드 확정값) · 맨 아래 `Key('m9s02-asof')` dy **824** < 960 · 머리 `ValueKey('m9s02-card-0')` dy 0.0 |
| `m9s02_sim_sealed` | 2 | 〃 | `credentials_sim_sealed.json` · operator · 슬롯 같음 · ~~390×960 · `m9s02-asof` dy **824** < 960~~ 🔵 v1.67 390×1240(`_kM9s02Sim` · «키 바꾸기» 단추 둘) · 머리 `Key('m9s02-notice')` 0.0 |
| 🆕 `m9s02_sim_same_account` | 2 | 〃 | v1.67(01 §75 · R464) `credentials_sim_same_account.json` · 390×1240 · 두 카드의 경고 줄 · WATCH · 머리 같음 |
| 🆕 `m9s02_change_open` | 2 | 〃 | v1.67(01 §75 · R464) `credentials_sim_sealed.json` 에서 카드 0 의 «키 바꾸기»를 누른 모습(안내 · 칸 · 검증 · 취소) · 390×1240 · 머리 같음 |
| `m9s02_advisory` | 2 | 〃 | `credentials_advisory.json` · operator · 슬롯 같음 · 390×960 · `m9s02-asof` dy **848** < 960 · 머리 `m9s02-card-0` 0.0 |
| `m9s02_locked` | 2 | 〃 | `credentials_locked.json` · operator · 슬롯 같음 · 390×960 · `m9s02-asof` dy **616** < 960 · 머리 `Key('m9s02-locked')` 0.0 |

- 공통: 뷰어 골든 0(K24 — 뷰어 = 동작 주입 null · 버튼 부재) · 탭을 찍는 골든 0 · 높이 한 값 `_kM9s02Tall`(최댓값 848 → 40 배수 880 + 80).
- 🆕 **R7a 병합본 실측**(PR #197 squash `18d241b` · 2026-11-15 · Bob lib `f2fa385c` + 통합 대행 (2)~(5) · head `4caef654` · C4 재실측 일치(이름마다 `--plain-name` · 합친 트리) · 병합 기록 재실측 일치(`lessThan(0.0)` 임시 · 되돌림) · light = dark · 머리 dy 0.0): `m9s02_live` **824** · `m9s02_sim_sealed` **824** · `m9s02_advisory` **848** · `m9s02_locked` **616**(390×960) — 드라이런 dy 와 같음 · PNG 8 = 드라이런 `2cc47e92` 와 바이트 같음 · 기존 28장 무변경(`golden:approved` 없음) · `ui_settings` 테스트 **188**(141 + `credentials_test` 39 + 골든 8) · `git ls-tree` PNG **36**(`m9s01` 6 + `m9s07` 8 + `m9s05` 14 + `m9s02` 8) · 질문 파일 `docs/ai-context/inbox/M9S02_questions.md` A1~A4 ✅.

### 7. 골든 이름 — R7b 4이름 × 2 = 8장(✅ 병합 PR #210 `6195b88` · 2026-11-17)

| 이름 | 장수 | 테스트 파일 | 입력 · 동작 주입 · 슬롯 · 크기 · 위치 전제(맨 아래 · 머리) |
|---|---|---|---|
| `m9s06_devices` | 2 | `test/golden/m9s06_golden_test.dart` | `device_access.json` · operator(`UnimplementedSettingsActions`) · 슬롯 = `FakeSettingsSlotRecorder().build`(테두리 상자) · 390×960(`_kM9s06Tall` · 카드 확정값) · 맨 아래 `Key('m9s06-asof')` dy **796** < 960 · 머리 `Key('m9s06-pairing')` dy 0.0 |
| `m9s06_ticket` | 2 | 〃 | `device_access_ticket.json` · operator · 슬롯 같음(QR 자리 = 테두리 상자) · 390×960 · `m9s06-asof` dy **844** < 960 · 머리 `m9s06-pairing` 0.0 |
| `m9s06_no_viewers` | 2 | 〃 | `device_access_no_viewers.json` · operator · 슬롯 같음 · 390×960 · `m9s06-asof` dy **412** < 960 · 머리 `m9s06-pairing` 0.0 |
| `m9s06_locked` | 2 | 〃 | `device_access_locked.json` · operator · 슬롯 같음 · 390×960 · `m9s06-asof` dy **636** < 960 · 머리 `Key('m9s06-locked')` 0.0 |
| 🆕 `m9s06_list_failed` | 2 | 〃 | `device_access_list_failed.json`(계약 v1.55 · R376 · PR [#451](https://github.com/billybeom/AutoAlphaQuant/pull/451)) · operator · 슬롯 같음 · 390×960 · `m9s06-asof` dy **508** < 960 · 머리 `m9s06-pairing` 0.0 |
| 🆕 `m9s06_list_held` | 2 | 〃 | `device_access_list_held.json`(계약 v1.55 · R376) · operator · 슬롯 같음 · 390×960 · `m9s06-asof` dy **948** < 960(높이 값 그대로 — 있던 8장 다시 찍기 0) · 머리 `m9s06-pairing` 0.0 |

- 공통: 뷰어 골든 0(K24 — 뷰어 = 동작 주입 null · 버튼·펼침 부재) · 탭 · 펼침을 찍는 골든 0(펼침 확인 = 위젯 테스트 `devices_test`) · 높이 한 값 `_kM9s06Tall`(최댓값 844 → 40 배수 880 + 80).
- 🆕 **R7b 병합본 실측**(PR #210 squash `6195b88` · 2026-11-17 · Bob 구현(쓰기 단계 19 답 · 커밋 4) · head `45fb4471` · C4 재실측 일치(이름마다 `--plain-name` · 합친 트리 `fb2b1b21`) · 병합 기록 재실측 일치(`lessThan(0.0)` 임시 · 되돌림) · light = dark · 머리 dy 0.0): `m9s06_devices` **796** · `m9s06_ticket` **844** · `m9s06_no_viewers` **412** · `m9s06_locked` **636**(390×960) — 드라이런 dy 와 같음 · PNG 8 = 드라이런 `788ae501` 과 바이트 같음 · 기존 36장 무변경(`golden:approved` 없음) · `ui_settings` 테스트 **238**(188 + `devices_test` 42 + 골든 8) · `git ls-tree` PNG **44**(`m9s01` 6 + `m9s07` 8 + `m9s05` 14 + `m9s02` 8 + `m9s06` 8) · 질문 파일 `docs/ai-context/inbox/M9S06_questions.md` A1~A4 ✅.

### 8. 골든 이름 — R7c 3이름 × 2 = 6장(✅ 병합 PR #216 `2faf253` · 2026-11-17)

| 이름 | 장수 | 테스트 파일 | 입력 · 동작 주입 · 크기 · 흐름 · 위치 전제(맨 아래 · 머리) |
|---|---|---|---|
| `m9s03_mapped` | 2 | `test/golden/m9s03_golden_test.dart` | `account_mapping.json` · operator(`UnimplementedSettingsActions`) · 390×1640(`_kM9s03Tall` · 카드 확정값) · 흐름 없음(펼침 확인 = 위젯 테스트) · 맨 아래 `Key('m9s03-asof')` dy **1460** < 1640 · 머리 `ValueKey('m9s03-account-0')` dy 0.0 |
| `m9s03_unmapped` | 2 | 〃 | `account_mapping_unmapped.json` · operator · 390×1640 · 흐름 없음 · `m9s03-asof` dy **1556** < 1640 · 머리 `m9s03-account-0` 0.0 |
| `m9s03_locked` | 2 | 〃 | `account_mapping_locked.json` · operator · 390×1640 · 흐름 없음 · `m9s03-asof` dy **1172** < 1640 · 머리 `Key('m9s03-locked')` 0.0 |

- 공통: 뷰어 골든 0(K24 · S03 폰 전용 — 뷰어 = 동작 주입 null · 버튼 · 펼침 부재) · 탭 · 펼침을 찍는 골든 0(펼침 확인 = 위젯 테스트 `accounts_test`) · 높이 한 값 `_kM9s03Tall`(최댓값 1556 → 40 배수 1560 + 80) · 선택 표시는 테스트 글꼴에서 같은 네모로 보인다(구분은 M9S03-04 가 잡음).
- 🆕 **R7c 병합본 실측**(PR #216 squash `2faf253` · 2026-11-17 · Bob 구현(쓰기 단계 19 답 · 커밋 4) · head `e68f9a4a` · C4 재실측 일치(이름마다 `--plain-name` · 합친 트리 `682d68ff` + `e68f9a4a`) · 병합 기록 재실측 일치(`lessThan(0.0)` 임시 · 되돌림) · light = dark · 머리 dy 0.0): `m9s03_mapped` **1460** · `m9s03_unmapped` **1556** · `m9s03_locked` **1172**(390×1640) — 드라이런 dy 와 같음 · PNG 6 = 드라이런 `54e3f46c` 과 바이트 같음 · 기존 44장 무변경(`golden:approved` 없음) · `ui_settings` 테스트 **287**(238 + `accounts_test` 43 + 골든 6) · `git ls-tree` PNG **50**(`m9s01` 6 + `m9s07` 8 + `m9s05` 14 + `m9s02` 8 + `m9s06` 8 + `m9s03` 6) · 질문 파일 `docs/ai-context/inbox/M9S03_questions.md` A1~A3 ✅.
- 🆕 **R7 test-only PR 실측**(PR #219 squash `5e80280` · 2026-11-17 · 통합 담당 · 밑동 `901dcd1` · head `5a366eee` · 테스트 파일 3개만 +199/−2 — `credentials_test` · `devices_test` · `accounts_test` · 골든 테스트·PNG·lib·픽스처·fakes 0 변경 · 같은 날 lib 주석 PR #220 `684347d` = `accounts.dart` +16/−12(주석 «sleeve» · `_OptionTile.slot` → `optionIndex` · Key 글자 그대로 · 동작 0) · 골든 영향 0): `*.png` diff 0 · `git ls-tree` `684347d` = `goldens/` **50장 그대로**(장수 변화 0) · 골든 포함 `flutter test` **+290** 통과(287 + 새 testWidgets 3 · 골든 재생성 0 · `--update-goldens` 0 · PR 실측 · 병합본 재실행 0 · CI 3/3) · `domain_contracts` **+524 ~30** · 근거 변이 m56c(S02 기다리는 동안 회전 링크만 막기) · x06r(S02 잠김이면 런북 링크 무시) · ref_s02 · ref_s06 · ref_s03(결과가 있으면 잠김 줄 숨기기) = 전체 SURVIVED(골든·뷰 모두 못 잡음) → 뷰 KILLED · x06 글자 그대로(잠김 카드 링크만 막기) = locked 표본 카드 `rotate_link` 모두 null → 표본 없음 · 기록만.

## 🆕 R8(계약 v1.23 전제 · 🔀 2분할) — `S13`(R8a) · `S04`(R8b · ~~⏸ 엔진 결정 대기~~ ✅ 병합 PR #307 `30d67a82` 2026-11-21 · 🏁 R8) · ✅ R8 test-only PR #253 `4bed845` 2026-11-19(R9 test-only 와 한 PR · `contribution_test` 만 · 골든 0 변경)

카드 = `docs/ai-context/send/_완료/R8a-Bob-M9S13.md`(✅ 병합 PR #236 squash `9af1e8a` · 2026-11-18 · 1회차 반려(② C4X-1 — 테스트 가짜 공장 글자) → 재제출 `_완료/R8a-Bob-M9S13-재제출.md`(테스트 파일만 · PNG 0) → 2회차 merge · Bob 구현 · PR 대행 게시) · R8b(`S04`) = ~~조립 전(⏸ 엔진 결정 대기 — 01 §8 미결 190~194 · K87 → R9 먼저 · «정확히 N» = 자기 조립 때 재측정 — v1.24 K124)~~ → 카드 = `docs/ai-context/send/_완료/R8b-Bob-M9S04.md`(✅ 병합 PR #307 squash `30d67a82` · 2026-11-21 · 1회차 merge · C4 정정 0 · 코드 정정 0 · Bob 구현 · PR 대행 게시 · 첫 판 = 보기 전용 · «정확히 N» = R8 끝 · 보고 설계 `10_리뷰/2026-11-21_R8b_C4_보고.md`).

### 9. 골든 이름 — R8a 4이름 × 2 = 8장(✅ 병합 PR #236 `9af1e8a` · 2026-11-18)

| 이름 | 장수 | 테스트 파일 | 입력 · 동작 주입 · 크기 · 흐름 · 위치 전제(맨 아래 · 머리) |
|---|---|---|---|
| `m9s13_default` | 2 | `test/golden/m9s13_golden_test.dart` | `monthly_contribution.json` · operator(`UnimplementedSettingsActions`) · 390×440(`_kM9s13Tall` · 카드 확정값) · 흐름 없음(입력 · 누름 = 위젯 테스트) · 맨 아래 `Key('m9s13-asof')` dy **352** < 440 · 머리 `Key('m9s13-setting')` dy 0.0 |
| `m9s13_pending` | 2 | 〃 | `monthly_contribution_pending.json` · operator · 390×440 · 흐름 없음 · `m9s13-asof` dy **352** < 440 · 머리 `m9s13-setting` 0.0 |
| `m9s13_no_limit_note` | 2 | 〃 | `monthly_contribution_no_limit_note.json` · operator · 390×440 · 흐름 없음 · `m9s13-asof` dy **312** < 440 · 머리 `m9s13-setting` 0.0 |
| `m9s13_locked` | 2 | 〃 | `monthly_contribution_locked.json` · operator · 390×440 · 흐름 없음 · `m9s13-asof` dy **276** < 440 · 머리 `Key('m9s13-locked')` 0.0 |

- 공통: 뷰어 골든 0(뷰어 = 동작 주입 null · 입력칸·버튼 부재) · 입력 · 누름을 찍는 골든 0(위젯 테스트 `contribution_test`) · 높이 한 값 `_kM9s13Tall`(최댓값 352 → 40 배수 360 + 80) · 입력칸 글자·이름 글자는 테스트 글꼴(네모)로 그려진다(밑줄 = 입력칸 표지).
- 🆕 **R8a 병합본 실측**(PR #236 squash `9af1e8a` · 2026-11-18 · Bob `1a4f8528`(커밋 4) + 재제출 `b2ba3adb`(테스트 파일 +3/−8 · lib·PNG 0) · C4 재실측 일치(이름마다 `--plain-name` · 1회차 · 2회차) · 병합 기록 재실측 일치(`lessThan(0.0)` 임시 · 되돌림) · light = dark · 머리 dy 0.0): PNG **58**(앞 50 + `m9s13` 8) · `m9s13_default` **352** · `m9s13_pending` **352** · `m9s13_no_limit_note` **312** · `m9s13_locked` **276**(`test/golden/m9s13_golden_test.dart` · 390×440 `_kM9s13Tall`) — 드라이런 dy 와 같음 · PNG 8 = 드라이런 `5ed60110` 과 바이트 같음 · 기존 50장 무변경(`golden:approved` 없음) · `ui_settings` 테스트 **334**(290 + `contribution_test` 36 + 골든 8) · `git ls-tree` PNG **58**(`m9s01` 6 + `m9s07` 8 + `m9s05` 14 + `m9s02` 8 + `m9s06` 8 + `m9s03` 6 + `m9s13` 8) · 질문 파일 `docs/ai-context/inbox/M9S13_questions.md` A1~A4 ✅.

### 9b. 골든 이름 — R8b 2이름 × 2 = 4장(✅ 병합 PR #307 `30d67a82` · 2026-11-21)

| 이름 | 장수 | 테스트 파일 | 입력 · 동작 주입 · 크기 · 흐름 · 위치 전제(맨 아래 · 머리) |
|---|---|---|---|
| `m9s04_default` | 2 | `test/golden/m9s04_golden_test.dart` | `m9/allocation_editor.json` · `allocationOverrides`(`FakeSettingsAllocationRepository` · `UnimplementedSettingsActions` · `RecordingLinkOpener` — 화면 미참조) · 시계 = `kGoldenNowUtc` · 390×1600(`_kM9s04Tall` · 카드 확정값) · 흐름 없음 · 맨 아래 `Key('m9s04-asof')` dy **1444** < 1600 · 머리 `Key('m9s04-current')` |
| `m9s04_stale` | 2 | 〃 | `m9/allocation_editor_stale.json` · 같은 주입 · 시계 = asOf + `staleAfter` + 1초 · 390×1600 · 흐름 없음 · `m9s04-asof` dy **1512** < 1600 · 머리 `Key('m9s04-stale')`(오래됨 배너) |

- 공통: 뷰어 골든 0 · 누를 곳 0(탭 · 링크 · 쓰기를 찍는 골든 0) · 높이 한 값 `_kM9s04Tall` · 🆕 M9 첫 낡음 골든 `m9s04_stale`(오래됨 배너 = 맨 위 블록).
- 🆕 2026-12-28 R455(배분 카드 글을 나눔 · 두 문단 사이 8): 카드가 길어져 `m9s04_stale` 맨 아래 dy = **1606** · 캔버스 390×1600 → **390×1640** · PNG 4 다시 찍음.
- 🆕 **R8b 병합본 실측**(PR #307 squash `30d67a82` · 2026-11-21 · Bob `c26f0ade`(커밋 4) · 1회차 merge(C4 정정 0 · 코드 정정 0) · C4 실측 = Bob `r8b_dy1~4` «Actual» 1444.0 · 1444.0 · 1512.0 · 1512.0(light = dark) = 질문 파일 · 보고 ③ 표 · 병합 기록 재실측 0(C4 보고 `10_리뷰/2026-11-21_R8b_C4_보고.md` 인용)): PNG **84**(앞 80 + `m9s04` 4) · `m9s04_default` **1444** · `m9s04_stale` **1512**(`test/golden/m9s04_golden_test.dart` · 390×1600 `_kM9s04Tall`) — PNG 4 = 견본 · 드라이런 `62acc184` 과 바이트 같음(C4) · 기존 80장 무변경(`golden:approved` 없음) · `ui_settings` 테스트 **464**(449 + `strategy_allocation_test` 11 + 골든 4) · `git ls-tree` PNG **84**(`m9s01` 6 + `m9s07` 8 + `m9s05` 14 + `m9s02` 8 + `m9s06` 8 + `m9s03` 6 + `m9s13` 8 + `m9s09` 8 + `m9s10` 8 + `m9s12` 6 + `m9s04` 4) · 질문 파일 `docs/ai-context/inbox/M9S04_questions.md` A1 · A2 ✅.
- 🏁 **R8 끝**(2026-11-21 · R8b 병합 PR #307 `30d67a82`): R8 2장 = R8a 8 · R8b 4 · PNG «정확히» 84(T37) — 다음 M9 카드(R9d · R9e · S04 편집기 판)의 시작 기준.

## 🆕 R9(계약 v1.24 전제 · 🔀 3분할) — `S09`(R9a) · `S10`(R9b) · `S12`(R9c · «정확히 N») · ⏸ `S08`(R9d) · ⏸ `S11`(R9e) · ✅ R8·R9 test-only PR #253 `4bed845` 2026-11-19(테스트 3파일만 · 골든 0 변경 · 80장 그대로)

카드 = `docs/ai-context/send/_완료/R9a-Bob-M9S09.md`(✅ 병합 PR #240 squash `050c44d` · 2026-11-18 · 1회차 반려(② 거짓 C4Y-1 · C4Y-2 — 보고 글 수 두 줄) → 재제출 `_완료/R9a-Bob-M9S09-재제출.md`(보고 글만 · 커밋 0 · PNG 0) → 2회차 merge · Bob 구현 · PR 대행 게시) · `docs/ai-context/send/_완료/R9b-Bob-M9S10.md`(✅ 병합 PR #243 squash `f2dbab7` · 2026-11-19 · 1회차 merge · C4 정정 0 · 코드 정정 0 · Bob 구현 · PR 대행 게시) · `docs/ai-context/send/_완료/R9c-Bob-M9S12.md`(✅ 병합 PR #251 squash `09003ec` · 2026-11-19 · 1회차 merge-with-fixes · C4 정정 = PR 본문 표기 기록 1(② 상자 뒤 빈 줄) · 코드 정정 0 · Bob 구현 · PR 대행 게시 · «정확히 N» · 🏁 R9) · ⏸ R9d · R9e = 카드 없음.

### 10. 골든 이름 — R9a 4이름 × 2 = 8장(✅ 병합 PR #240 `050c44d` · 2026-11-18)

| 이름 | 장수 | 테스트 파일 | 입력 · 동작 주입 · 크기 · 흐름 · 위치 전제(맨 아래 · 머리) |
|---|---|---|---|
| `m9s09_default` | 2 | `test/golden/m9s09_golden_test.dart` | `m9/backup.json` · operator(`UnimplementedSettingsActions`) · 390×520(`_kM9s09Tall` · 카드 확정값) · 흐름 없음(누름 = 위젯 테스트) · 맨 아래 `Key('m9s09-asof')` dy **416** < 520 · 머리 `Key('m9s09-last')` dy 0.0 |
| `m9s09_age_warn` | 2 | 〃 | `m9/backup_age_warn.json` · operator · 390×520 · 흐름 없음 · `m9s09-asof` dy **364** < 520 · 머리 `m9s09-last` 0.0 |
| `m9s09_sim` | 2 | 〃 | `m9/backup_sim.json` · operator · 390×520 · 흐름 없음 · `m9s09-asof` dy **176** < 520 · 머리 `m9s09-last` 0.0 |
| `m9s09_locked` | 2 | 〃 | `m9/backup_locked.json` · operator · 390×520 · 흐름 없음 · `m9s09-asof` dy **368** < 520 · 머리 `Key('m9s09-locked')` 0.0 |

- 공통: 뷰어 골든 0 · 누름 · 결과를 찍는 골든 0(위젯 테스트 `backup_test`) · 높이 한 값 `_kM9s09Tall`(최댓값 416 → 40 배수 440 + 80) · 복원 버튼 0(복원 = X1 링크만).
- 🆕 **R9a 병합본 실측**(PR #240 squash `050c44d` · 2026-11-18 · Bob `96118af0`(커밋 6 = 카드 4 + (5)(6) 테스트 레코드 이름 맞춤) · 재제출 = 보고 글만(커밋 0) · C4 재실측 일치(이름마다 `--plain-name`) · 병합 기록 재실측 일치(`lessThan(0.0)` 임시 · 되돌림) · light = dark · 머리 dy 0.0): PNG **66**(앞 58 + `m9s09` 8) · `m9s09_default` **416** · `m9s09_age_warn` **364** · `m9s09_sim` **176** · `m9s09_locked` **368**(`test/golden/m9s09_golden_test.dart` · 390×520 `_kM9s09Tall`) — 드라이런 dy 와 같음 · PNG 8 = 드라이런 `19bcbce3` 과 바이트 같음 · 기존 58장 무변경(`golden:approved` 없음) · `ui_settings` 테스트 **379**(334 + `backup_test` 37 + 골든 8) · `git ls-tree` PNG **66**(`m9s01` 6 + `m9s07` 8 + `m9s05` 14 + `m9s02` 8 + `m9s06` 8 + `m9s03` 6 + `m9s13` 8 + `m9s09` 8) · 질문 파일 `docs/ai-context/inbox/M9S09_questions.md` A1~A4 ✅.

### 11. 골든 이름 — R9b 4이름 × 2 = 8장(✅ 병합 PR #243 `f2dbab7` · 2026-11-19)

| 이름 | 장수 | 테스트 파일 | 입력 · 동작 주입 · 크기 · 흐름 · 위치 전제(맨 아래 · 머리) |
|---|---|---|---|
| `m9s10_default` | 2 | `test/golden/m9s10_golden_test.dart` | `m9/diagnostics_screen.json` · operator(`UnimplementedSettingsActions`) · 390×680(`_kM9s10Tall` · 카드 확정값) · 흐름 없음(누름 = 위젯 테스트) · 맨 아래 `Key('m9s10-asof')` dy **512** < 680 · 머리 `Key('m9s10-recommend')` dy 0.0 |
| `m9s10_diff` | 2 | 〃 | `m9/diagnostics_screen_diff.json` · operator · 390×680 · 흐름 없음 · `m9s10-asof` dy **580** < 680 · 머리 `Key('m9s10-golden')` 0.0 |
| `m9s10_running` | 2 | 〃 | `m9/diagnostics_screen_running.json` · operator · 390×680 · 흐름 없음 · `m9s10-asof` dy **436** < 680 · 머리 `m9s10-golden` 0.0 |
| `m9s10_locked` | 2 | 〃 | `m9/diagnostics_screen_locked.json` · operator · 390×680 · 흐름 없음 · `m9s10-asof` dy **508** < 680 · 머리 `Key('m9s10-locked')` 0.0 |

- 공통: 뷰어 골든 0 · 누름 · 결과를 찍는 골든 0(위젯 테스트 `diagnostics_test`) · 높이 한 값 `_kM9s10Tall`(최댓값 580 → 680) · 보드 = 받은 칸 그대로(칸 색 = `level`) · 차이 링크 = 잠김에도 남음(K138).
- 🆕 **R9b 병합본 실측**(PR #243 squash `f2dbab7` · 2026-11-19 · Bob `b33b20fc`(커밋 4) · 1회차 merge · C4 재실측 일치(이름마다 `--plain-name`) · 병합 기록 재실측 일치(`lessThan(0.0)` 임시 · 되돌림) · light = dark · 머리 dy 0.0): PNG **74**(앞 66 + `m9s10` 8) · `m9s10_default` **512** · `m9s10_diff` **580** · `m9s10_running` **436** · `m9s10_locked` **508**(`test/golden/m9s10_golden_test.dart` · 390×680 `_kM9s10Tall`) — 드라이런 dy 와 같음 · PNG 8 = 드라이런 `c7b77473` 과 바이트 같음 · 기존 66장 무변경(`golden:approved` 없음) · `ui_settings` 테스트 **426**(379 + `diagnostics_test` 39 + 골든 8) · `git ls-tree` PNG **74**(`m9s01` 6 + `m9s07` 8 + `m9s05` 14 + `m9s02` 8 + `m9s06` 8 + `m9s03` 6 + `m9s13` 8 + `m9s09` 8 + `m9s10` 8) · 질문 파일 `docs/ai-context/inbox/M9S10_questions.md` A1~A4 ✅.

### 12. 골든 이름 — R9c 3이름 × 2 = 6장(✅ 병합 PR #251 `09003ec` · 2026-11-19)

| 이름 | 장수 | 테스트 파일 | 입력 · 동작 주입 · 크기 · 흐름 · 위치 전제(맨 아래 · 머리) |
|---|---|---|---|
| `m9s12_open` | 2 | `test/golden/m9s12_golden_test.dart` | `m9/annual_review_index_open.json` · ops(`FakeSettingsAnnualReviewRepository`) · operator(`UnimplementedSettingsActions` — 화면 미참조) · 390×400(`_kM9s12Tall` · 카드 확정값) · 흐름 없음(탭 = 위젯 테스트) · 맨 아래 `Key('m9s12-asof')` dy **300** < 400 · 머리 `Key('m9s12-head')` dy 0.0 |
| `m9s12_closed` | 2 | 〃 | `m9/annual_review_index_closed.json` · 같은 주입 · 390×400 · 흐름 없음 · `m9s12-asof` dy **280** < 400 · 머리 `m9s12-head` 0.0 |
| `m9s12_first_year` | 2 | 〃 | `m9/annual_review_index_first_year.json` · 같은 주입 · 390×400 · 흐름 없음 · `m9s12-asof` dy **180** < 400 · 머리 `m9s12-head` 0.0 |

- 공통: 뷰어 골든 0 · 탭 · 링크 open 을 찍는 골든 0(위젯 테스트 `annual_review_test`) · 높이 한 값 `_kM9s12Tall`(최댓값 300 → 40 배수 320 + 80) · 버튼 0 · 서약 진입 줄 = OPEN 표본(`m9s12_open`)만 · 오래됨 표본(`annual_review_index_stale`) = 위젯 테스트만.
- 🆕 **R9c 병합본 실측**(PR #251 squash `09003ec` · 2026-11-19 · Bob `040fbf14`(커밋 4) · 1회차 merge-with-fixes(C4 정정 = PR 본문 표기 기록 1 · 코드 정정 0) · C4 재실측 일치(이름마다 `--plain-name`) · 병합 기록 재실측 일치(`lessThan(0.0)` 임시 · 되돌림) · light = dark · 머리 dy 0.0): PNG **80**(앞 74 + `m9s12` 6) · `m9s12_open` **300** · `m9s12_closed` **280** · `m9s12_first_year` **180**(`test/golden/m9s12_golden_test.dart` · 390×400 `_kM9s12Tall`) — 드라이런 dy 와 같음 · PNG 6 = 드라이런 `30c733ea` 과 바이트 같음 · 기존 74장 무변경(`golden:approved` 없음) · `ui_settings` 테스트 **449**(426 + `annual_review_test` 17 + 골든 6) · `git ls-tree` PNG **80**(`m9s01` 6 + `m9s07` 8 + `m9s05` 14 + `m9s02` 8 + `m9s06` 8 + `m9s03` 6 + `m9s13` 8 + `m9s09` 8 + `m9s10` 8 + `m9s12` 6) · 질문 파일 `docs/ai-context/inbox/M9S12_questions.md` A1~A3 ✅.
- 🏁 **R9 끝**(2026-11-19 · R9c 병합 PR #251 `09003ec`): R9 3장 = PNG 58 → 80(R9a 8 · R9b 8 · R9c 6) · «정확히» 80(T37) — 다음 M9 카드(R8b · R9d · R9e)의 시작 기준.
- 🆕 **R8·R9 test-only PR 실측**(PR #253 squash `4bed845` · 2026-11-19 · 통합 담당 · 밑동 `8298082` · head `1de2491e` · 커밋 6 · 테스트 파일 3개만 +45/−19 — `contribution_test`(R8 #1 · #2) · `backup_test`(R9 #1 · #2 · #3) · `diagnostics_test`(R9 #4) · 골든 테스트 · PNG · lib · 픽스처 · fakes 0): PNG **80 그대로**(`*.png` diff 0 · `--update-goldens` 없이 전부 통과 · `git ls-tree` `4bed845` 80) · `ui_settings` **449 → 449**(새 testWidgets 0 · 파일별 36 · 37 · 39 그대로 · PR 실측 · 병합본 재실행 0 · CI 3/3) · `domain_contracts` **+554 ~30** · 근거 변이 R8a X06(결과 뒤 입력칸 막기) · X07(누를 때 앞 실패 지움) · R9a X06(결과 뒤 링크 숨김) · R9b X08(누를 때 앞 결과·실패 지움) = 전 SURVIVED(449/0) → 후 KILLED(440/9 · 448/1 · 439/10 · 446/3) · R9 #4 = 대기 기준점 한 줄 더함(PR 본문 «R9 #4 의 몫»).

- 🆕 2026-12-22 화면별 다듬기(`design/screens-polish` · 모양만 · 키 · 글자 · 순서 그대로) — 설정 골든 다시 찍기(`golden:approved` 필요) · 캔버스 `_kM9s05Tall` 2160 → **2400**(`m9s05-asof` dy 2358) · `_kM9s06Tall` 960 → **1240** · `m9s07` 첫 행은 카드 안이라 머리 dy 0.0 → **5.0**(카드 위 여백).
- 🆕 2026-12-23 요즘 앱처럼(`design/modern-ui` · 모양만 · 키 · 글자 · 순서 그대로) — 설정 골든 다시 찍기(`golden:approved` 필요) · 캔버스 `_kM9s01Tall` 1120 → **1500** · `_kM9s03Tall` 1640 → **2000** · `_kM9s05Tall` 2400 → **3000** · `m9s07` 첫 행 머리 dy 5.0 → **6.0**(카드 위 여백).
- 🆕 2026-12-24 글자를 쉬운 말로(계약 1.60.0 · 미결 420 · R399 · 글자만 · 키 · 순서 · 모양 그대로) — 설정 골든 다시 찍기(`golden:approved` 필요) · 캔버스 `_kM9s10Tall` 680 → **720**(카드 여백이 커진 뒤 끝 줄이 12px 모자람).
- 🆕 2026-12-30 화면 스타일 맞추기(`docs/UI_STYLE.md` · 모양만 · 글자 · 키 · 순서 그대로) — `m9s02_sim_same_account` 다시 찍기(«같은 계좌» 경고를 옅은 붓꽃 면으로)(`golden:approved` 필요) · 나머지 사진 그대로.
