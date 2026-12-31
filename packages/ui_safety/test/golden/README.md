# `test/golden/` — 위젯 골든 스냅샷 (🆕 2026-11-20 R180 · 하네스 = `ui_analytics` 원본 사본(`../flutter_test_config.dart` · `shift_tolerant_compare.dart` · `golden_support.dart` · `comparator_test.dart` — 글자 그대로 · 바꾸면 원본과 함께) · PNG = M5-1 7꼴 · M5-2 8꼴 · 셸 자리 2꼴(R182) · M5-5 차단 보드 4꼴(R185 · `block_board_golden_test.dart`) · X2 리포트 3꼴 · 게이트 2꼴(R186 · `resume_golden_test.dart`) · M5-9 규칙 변경 게이트 3꼴(R188 · `rule_change_golden_test.dart`) · M5-5 RECON 해제 폼 1꼴(R189 · `block_board_recon_golden_test.dart`) · 🆕 M5-11 simToAuto 위저드 6꼴(R191 · `handover_wizard_golden_test.dart`) × light/dark = 72장)

정본: 01_M2_도메인계약 **§7** · 07_AI어시스턴트_배포프롬프트 **§9** 기계 검사 4

## 🔴 «최초 생성»과 «재생성»은 다르다

| 구분 | 누가 | 규칙 |
|---|---|---|
| **뷰모델 골든** `*.golden.json`(C-1) | M2(Claude) 소유 | 깨지면 표시 계약이 바뀐 것이다. **기대값을 고쳐서 통과시키지 않는다** |
| **위젯 골든 PNG**(C-2) | 이 패키지는 Claude가 소유·작성한다 | 신규 화면의 최초 베이스라인은 그 화면 PR에서 함께 커밋한다. 이후 **픽스처가 그대로인데 다시 찍는 것은 위조**다 |

> 소유자가 Claude여도 위조 금지는 그대로다. 「스냅샷이 깨져서 다시 찍었다」는 안전 화면에서 특히 위험하다 — **마찰이 조용히 얇아진 것**이 그렇게 통과한다.

## 🔴 여기 골든이 지켜야 할 것

`safety_states.json`(normal·alert·reduced·halted·stopped) 다섯 상태와 해제 게이트 진행 프레임을 모두 찍는다. 골든이 확인하는 것은 «예쁜가»가 아니라 다음이다.

1. **해제 게이트의 단계가 실제로 순차인가** — 건너뛸 수 있는 컨트롤이 프레임에 없는가.
2. **킬스위치 발동에 확인 대화가 붙지 않았는가**(즉시 발동이 사양이다).
3. **카운트다운·잔여 시간이 엔진 문자열 그대로인가** — 화면이 계산한 숫자가 아닌가.
4. **`clearInstruction`이 플래그마다 다르게 나오는가** — 한 문구로 뭉뜽그려지지 않았는가.

light / dark 두 벌을 찍고, 렌더 입력은 `packages/domain_contracts/fixtures/`의 합성 픽스처뿐이다.

- 🆕 2026-12-23 요즘 앱처럼(`design/modern-ui` · 모양만 · 키 · 글자 · 순서 그대로) — 안전 골든 다시 찍기(`golden:approved` 필요) · 캔버스 크기 그대로 · 사다리의 지금 단계 = 짙은 면.
- 🆕 2026-12-24 글자를 쉬운 말로(계약 1.60.0 · 미결 420 · R399 · 글자만 · 키 · 순서 · 모양 그대로) — 안전 골든 다시 찍기(`golden:approved` 필요).
- 🆕 2026-12-24 X1 새 폰의 «증권사 키» 링크(계약 1.61.0 · 미결 531 · R412) — `x1r_gap_violation` · `x1r_gate_biometric` 다시 찍기 + 새 `x1r_keys_missing`(`golden:approved` 필요) · 나머지 사진 그대로.
- 🆕 2026-12-27 X2 안전 정지 확인(계약 1.65.0 · 미결 579 · R446) — `x2rr_recovery` 다시 찍기(머리 꼬리 한 문장) + 새 `x2rg_safety_stop`(`golden:approved` 필요) · 나머지 사진 그대로.
- 🆕 2026-12-29 읽기에 실패해도 남는 비상 단추(설계 13 §8 R465) — 새 `ks_slot_kill_switch_read_failed` · `m51_kill_switch_read_failed` × light/dark = 4장(추가만 · 이미 있던 사진 그대로).
- 🆕 2026-12-30 화면 스타일 맞추기(`docs/UI_STYLE.md` · 모양만 · 글자 · 키 · 순서 그대로) — `m51_kill_switch_read_failed` · `x2rg_safety_stop` 다시 찍기(`golden:approved` 필요) + 새 `m59_cancel_confirm` · `m513_self_audit_open` · `m513_self_audit_held_blocked`.
- 🆕 2026-12-31 새 문구 다듬기(설계 13 §8 R492 · 글자만 · 키 · 순서 · 모양 그대로) — `m51_kill_switch_{off,locked,stale}` · `x2rg_safety_stop` × light/dark = 8장 다시 찍기(`golden:approved` 필요) · 나머지 사진 그대로.
