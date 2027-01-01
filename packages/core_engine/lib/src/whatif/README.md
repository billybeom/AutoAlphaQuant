# `lib/src/whatif/` — M3 What-if 시뮬레이션

> 🟢 **들어온 것(E7a1)** — `after_tax.dart`(세후 산식 · 정본 `09_백테스트/백테스트6/exp/tax_lib.py` · 무납입 전용) · `after_tax_ladder.dart`(`AfterTaxLadder` 조립 · §8 미결 18 확정 전에는 늘 골든 참고치). 🟢 **E7a2-1** — 입력 포트(`what_if_state.dart` · `WhatIfStateSource`) · 설정(`what_if_config.dart`) · 표시 글자(`what_if_text.dart`) · 금액 입력 판정(`amount_input.dart`) · 차단 표(`what_if_gates.dart` · D21 · H64 — 설계 13 §8 R18). 🟢 **E7a2-2** — 입금 미리보기 계산(`deposit_plan.dart` · D-1 «대기 자리» 초안). 🟢 **E7a2-3** — `EngineWhatIfApi`(`engine_what_if_api.dart` · `simulateDeposit` · `findPlan`(등록 불가·만료 다시 판정) · `estimateCosts`) · 계획 스냅샷 저장소(`plan_store.dart` · 메모리 · planId `pl_<한국 날짜>_<순번>`). 🟢 **E7a3-2** — `previewRebalance`(`rebalance_preview.dart` · 월말 계획기 `planMonthEnd` 그대로 · H64 관문 · 결과 캐시 0). 🟢 **E7b1** — 입력 원값 `plan_inputs.dart`(inputs JSON v2 · 🆕 R421 — A 몫의 ISA 계좌 칸 · 저장된 v1 도 읽는다 · SQLite 판 = data_sync `SqlitePlanSnapshotStore`). 🟢 **E7b2** — 실입금 등록 판정 `deposit_register.dart`(`judgeDepositRegistration` · 판정 순서 = `DepositRegisterRejectCodes.precedence` · 만료 = 명령 `requested_at` · 기록 값 = 스냅샷 금액 · 계좌별 · 등록 시점 기준일 · 접수증 — 한 트랜잭션 기록기는 data_sync `SqliteDepositRegistrar` · 형식 `DEP-{plan_id}` · `P0S` = 설계 13 §8 R12 DEPOSIT 행 확정 2026-10-22). 🟢 **E7b3** — 연금 한도 재검사(`DEPOSIT_PENSION_QUOTA_CHANGED` · 남은 한도 < B 몫 · `findPlan` «금액 범위» 문장) · 연금 납입 누계 `pensionUsedInYear`(연금 계좌 입금 합 + 시스템 밖 신고값 `PensionDeclarationSource` · 처리 시점 KST 연도) · «계획 대비 실제» `depositPlanVsActual`(계좌별 차이만 · «실제» 공급 = E10·E18). 🟡 `simulateWithdrawal` 은 인출 규칙 결정 뒤.

정본: 01_M2_도메인계약 **§4-1 `WhatIfApi`** · **§2-6 `DepositPlan`** · 🆕 **§14 계약 v1.4**(R11 선행) · 전략 `06_시스템설계/00_SPEC.md` **v2.32**

담을 것: `WhatIfApi` 구현 — 시그니처(계약 v1.4 · `domain_contracts/lib/src/repositories/what_if_api.dart` 가 정본)

```dart
Future<DepositPreviewResult> simulateDeposit({required String amountInput}); // 🆕 v1.4
Future<WithdrawalPlan> simulateWithdrawal({required Decimal amount});         // ⏸ 인출 규칙 결정 뒤 첫 minor 에서 바뀐다
Future<RebalancePreviewResult> previewRebalance({TradeDate? plannedDate}); // 🆕 v1.6 — 초안 | 차단
Future<CostEstimate> estimateCosts(String planId);
Future<DepositPlan?> findPlan(String planId);
```

- 🔴 **부작용 0의 로컬 재계산이다.** 원장·명령 테이블에 쓰지 않는다(결정 2 파생). 그래서 리포지토리 목록과 분리돼 있다. 계획 스냅샷(`plan_snapshot`)은 등록 대조용 **엔진 로컬 캐시**이며 이 조문과 모순되지 않는다(01 §14-8 · 06 M3-1).
- 🆕 v1.4 — `simulateDeposit` 은 **입력칸 글자 그대로**(`amountInput`)를 받는다. 파싱·빈칸·0·음수·범위 판정과 차단(재개 미완·복구·원장 무결성·계좌 매핑 미완) 판정, 계좌 라우팅은 전부 이 구현이 한다. 결과는 `DepositPreviewResult` 의 세 갈래 중 **정확히 하나**다 — `plan` · `inputRejectedText`(입력 거부 문장) · `blockedText`(+ 선택 `blockedAction`). `Future` 에러는 «계산을 못 했다»(인프라)만 뜻한다.
- 🆕 **R432(설계 01 §8 미결 577 · 발주자 결정 R431 OD1)** — 입금을 나눌 때만 연금저축에서 노는 돈은 B, ISA 에서 노는 돈은 A 의 현재값으로 센다(`WhatIfState.beforeDeposit` · 원천 `accountCash` · POT 현금은 이미 A 라 뺀다). 주문이 계좌마다 그 계좌의 현금 안에서만 사기 때문이다. 월말 계획 · 주문 · 리밸런싱 미리보기의 비중은 그대로다(노는 돈 = C · 미결 506). 계좌마다의 현금을 모르면(`null` — 수기 체결 등) 옛 뜻대로 나누고 `warningLines` 한 줄로 말한다.
- 🆕 **R499(미결 732 · 733 · 668)** — ① 슬리브에 나누고 남은 돈의 줄도 넣을 계좌를 말한다(`DepositPlanTexts.residual` · 화면의 계좌별 합 = `depositAccountSplit`). ② 입금 화면의 «올해»(누계 · 개시 금액 · 남은 날) = 오늘(한국 날짜)의 해 = 등록이 세는 해 · 월말 계획의 누계는 판정하는 달의 해 그대로. ③ 리밸런싱 미리보기 = 월말 작업과 같은 계층 B 자금 상한(`WhatIfState.riskCaps` · null = 모름을 말한다) + 슬리브 A 축소 매도 경고 한 줄(`sleeveATrims`). 입금 배분의 셈은 그대로다.
- 🔴 계획에는 **유효기한**(`expiresAt`)이 있다. 이 계획으로 등록할 수 없으면(만료·정합 불일치·원장 정정 중·금액 범위 등) 엔진이 `DepositPlan.registerBlockedText` 문장으로 미리 말하고, 그래도 오면 등록을 거부한다. 등록 인자는 `DepositRegistration(planId:)` **하나**이고 금액·기준일은 이 스냅샷에서 가져온다(06 M3-2). `planId` 가 «계획 대비 실제» 대조의 앵커다.
- 🔴 미리보기 고지 문구(`previewNotice`)도 **엔진이 만든다** — 화면이 「미리보기입니다」를 적지 않는다. v1.4 부터 이 필드는 **고지 전용**이며 경고는 `warningLines` 로 싣는다.
- 🔴 표시 글자(`depositAmountText`·`residualKrwCashText`·`sideLabel`·`quantityText`·`limitPriceText` · 한도 카드 `PensionLimitVm` 등)는 전부 여기서 만든다 — 화면은 원값 필드를 읽지 않는다(C-38 ⑩).
- 🆕 **SPEC v2.32 `PENSION_FUNDING`** — C 원화현금이 연금 납입액에 모자라면 C 방어자산 매도로 조달하고, 그 단계를 `DepositPlan.fundingSteps` 에 실행 순서대로 싣는다(0원 단계는 만들지 않는다 · 조달이 없으면 null). `RebalancePreview.fundingSteps` 도 같은 규칙이다.
- ⚠️ 이름은 `WhatIfApi`가 정본이다. 구 `PlannerRepository`는 폐기됐다(01 §4-1).
