// C-38 플래너 표시 계약 — 01 §14-1~§14-8 · §7 표 C-38(🆕 계약 v1.4 · 설계 Δ4 · D3·D5·D9·D20).
//
// 정의: 「S7-4 입금 플래너 화면이 **받은 글자를 받은 자리에** 그리기만 하면 되게, 엔진이 보내는
//        `DepositPreviewResult`·`DepositPlan` 이 스스로 완결되고 서로 맞는다」.
// 픽스처 면(대상 = `DepositPreviewResult` 행 전부 + 코어 `DepositPlan` 2건 · 등록부가 타입으로 고른다):
//   ① 래퍼는 `plan`·`input_rejected_text`·`blocked_text` 가운데 **정확히 하나** non-null ·
//      `blocked_action` 은 `blocked_text` 가 있을 때만.
//   ② `*_text`·`*_label`·`label`·제목·고지가 비지 않는다 · `residual_krw_cash_text == null ⇔
//      residual_krw_cash == 0` · `orders_empty_text != null ⇔ order_drafts == []` ·
//      `limit_price_text == null ⇔ limit_price == null`.
//   ③ DepositPlan 픽스처 전부의 `preview_notice` 가 «미리보기입니다»로 시작하고 **같은 문자열**이다
//      (고지 전용 · 01 §14-5). 🔴 인출(`WithdrawalPlan`)은 인출 규칙 결정 뒤 첫 minor 이라 대상이 아니다.
//   ④ `funding_steps` 는 null 이거나 비지 않는다 · order 는 1부터 연속 · expected_proceeds > 0.
//   ⑤ Σ allocations.amount + residual_krw_cash == deposit_amount.
//   ⑥ 슬리브별 Σ(수량 × 지정가, BUY 초안) ≤ 그 슬리브 충당액.
//   ⑦ 슬리브 B 행(충당·초안)의 `account_alias` ∈ `kFixturePensionAccountAliases` · 계획의 모든
//      `account_alias` ∈ `kFixtureAccountAliases`(정본 = `fixtures/README.md` «픽스처 계좌 별칭 표» · D9 ⑧).
//   ⑧ 사유 칩 코드 ∈ `ContractCodes`.
//   ⑨ 입금 등록 접수증 픽스처의 전 행이 `DEPOSIT_REGISTER` 다 · 🆕 v1.11 거부 행의 사유 코드는
//      `deposit_register_reject` 사전 안이고 그 밖의 행은 사유 코드가 없다.
// ui 스캔(🔴 CI 계약 테스트 안에서 돈다 · 정규식 자체 검증 스니펫 포함):
//   ⑩ 플래너 파일(`lib/planner.dart`·`lib/src/planner/**`)이 «읽지 않는 필드»(D5 목록 = DTO 의
//      `/// 🔴 ui 미참조(C-38 ⑩)` 표식 + `ReasonChip.detailDeepLink`(D20 · 플래너 한정))를 참조하지 않는다
//      (점 접근 + 패턴 분해 두 정규식 · 🆕 가드 = 플래너 DTO·창구를 말하는 파일은 이 대상 안에만).
//   ⑪ 플래너 파일이 `estimateCosts`·`findPlan`·`previewRebalance` 를 부르지 않는다(D8 호출 표).
//   ⑫ `ui_analytics/lib` 전체(`labels.dart`·주석 포함)에 세율·기대 수치 리터럴과 월 납입 금액 리터럴이
//      없다(C-32 정의에 맞춘 판 · 01 §14-13).
// 🔴 플래너 파일이 아직 없으면(R11a 전) ⑩⑪ 은 통과한다 — 없는 파일로 실패시키지 않는다.
// 🔴 테스트 쪽 산술(⑤⑥ 의 Decimal 합)은 여기(domain_contracts/test)에서만 한다 — 화면은 하지 않는다.
// 🔴 검사마다 **망가뜨린 사본**(메모리 안)으로 실패하는 것을 맨 끝 테스트가 고정한다.
// 🆕 E7a0(2026-10-21 · 설계 13 §8 R18 D-12) — ①~⑧ 의 판정 함수는 `package:domain_contracts/testing.dart`
//    (`src/testing/what_if_rules.dart`)로 옮겼다 — 실엔진 출력(core_engine What-if 시험)에 같은 판정을 걸기 위해서다.
//    이 파일은 대상 고르기 · 픽스처 표본 · ui 스캔 · 자체 검증(망가뜨린 사본)을 그대로 갖는다.
// 🆕 v1.11 E7b0(설계 13 §8 R22 D14 · 01 §20) — ⑨ 판정도 `testing.dart`(`depositReceiptViolations`)로 옮겼다 —
//    실엔진 접수증(E7b2)에 같은 판정을 건다. 행 순서·상태 집합 단언은 여기 남는다.

import 'dart:convert';
import 'dart:io';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:domain_contracts/testing.dart';
import 'package:test/test.dart';

import 'c00_fixture_registry.dart';
import 'c00_support.dart';
import 'support/fixture_accounts.dart';

/// 입력 바닥 — 래퍼 픽스처(6)와 계획을 싣는 픽스처(래퍼 4 + 코어 2).
/// 🔴 검사는 이 목록이 아니라 등록부가 **타입으로 고른 것**을 본다 — 이 목록은 «찾은 것이 줄지 않았는가».
const List<String> _knownWrapperFixtures = <String>[
  FixturePaths.m7M7DepositPlanBlocked,
  FixturePaths.m7M7DepositPlanDefault,
  FixturePaths.m7M7DepositPlanExpired,
  FixturePaths.m7M7DepositPlanFunding,
  FixturePaths.m7M7DepositPlanInputRejected,
  FixturePaths.m7M7DepositPlanLimit,
  FixturePaths.m7DepositPlanLimitIsa,
];
const List<String> _knownCorePlanFixtures = <String>[
  FixturePaths.depositPlan1,
  FixturePaths.depositPlanFunding1,
];

/// ⑩ «읽지 않는 필드» — D5 목록과 **같은 목록**(`plan.dart`·`settings.dart` 의 `ui 미참조(C-38 ⑩)` 표식 +
/// `ReasonChip.detailDeepLink`). `\b` 때문에 `amountText`·`amountInputText`·`quantityText`·`sideLabel`·
/// `totalText`·`depositAmountText`·`limitPriceText`·`residualKrwCashText` 는 걸리지 않는다.
/// 🆕 검토 반영 — 수신자가 `…Labels` 인 라벨 상수(`AnalyticsLabels.total` · 선례 `JournalLabels.tax`)는
/// 원값이 아니므로 뺀다(`(?<!Labels)`).
final RegExp _unreadField = RegExp(
  r'(?<!Labels)\.(expiresAt|computedAt|asOfTradeDate|depositAmount|residualKrwCash|'
  r'pensionLimitConsumed|quantity|limitPrice|side|commission|tax|total|'
  r'expectedProceeds|sourceSleeve|ruleCited|amount|detailDeepLink)\b',
);

/// ⑩ 둘째 — 패턴 분해로 읽는 원값(`final DepositPlan(:depositAmount) = p;` ·
/// `case OrderDraft(quantity: final q):`). 점(`.`)이 없어 [_unreadField] 가 못 잡는다
/// (🆕 검토 반영 · 선례 = C-36 ⑦ `perfValuePattern`).
final RegExp _unreadPattern = RegExp(
  r'\b(DepositPreviewResult|DepositPlan|OrderDraft|SleeveAllocation|CostEstimate|'
  r'FundingStep|ReasonChip|ContributionSetting|PensionLimitVm)\s*\([^)]*\b'
  r'(expiresAt|computedAt|asOfTradeDate|depositAmount|residualKrwCash|'
  r'pensionLimitConsumed|quantity|limitPrice|side|commission|tax|total|'
  r'expectedProceeds|sourceSleeve|ruleCited|amount|detailDeepLink)\b',
);

/// ⑩ 가드 — 플래너 DTO·창구를 말하는 `ui_analytics/lib` 파일은 플래너 대상 안에만 있어야 한다
/// (🆕 검토 반영 · 대상 밖 경로에 같은 화면 코드를 두면 ⑩⑪ 이 공허 통과하는 구멍을 막는다).
///
/// 🆕 2026-10-07(01 §15-2 · 리뷰 2차 F05) — `OrderDraft` 는 뺐다. `DepositPlan`·`WithdrawalPlan`·
/// `RebalancePreview` 가 함께 쓰는 공유 타입이라 R12 `S7-6c`(리밸런싱 미리보기)가 플래너 밖 파일에서
/// 이 이름을 쓰면 거짓 양성이 된다. 플래너 파일의 원값 스캔([_unreadPattern])에는 그대로 있다.
final RegExp _plannerMention = RegExp(
  r'\b(DepositPreviewResult|DepositPlan|DepositRegistration|'
  r'simulateDeposit|registerDeposit)\b',
);

/// ⑪ 플래너가 부르지 않는 창구(D8).
final RegExp _forbiddenCall = RegExp(
  r'\b(estimateCosts|findPlan|previewRebalance)\b',
);

/// ⑫ 세율·기대 수치 리터럴(C-32 정의에 맞춘 판 · 설계 Δ4 ⑫).
final RegExp _rateLiteral = RegExp(
  r'(?<![0-9.])(16\.5|0\.165|9\.7|10\.2|10\.63|10\.85|10\.91|10\.96|11\.13|'
  r'12\.5[0-9]|12\.60)(?![0-9])',
);

/// ⑫ 월 납입 금액 리터럴(C-32 · 01:2733 — 100000·90000·97000·124000(+`_` 형)·'10만'·'9.7만' 을 넓힌 판).
/// 🆕 검토 반영 — 쉼표 원 단위(`100,000원`·`97,000`) · 띄어 쓴 만(`10 만원`) · 쉼표 만 단위
/// (`2,000만`·`1,800만` = 목표·연금 한도)도 잡는다.
final List<RegExp> _amountLiterals = <RegExp>[
  RegExp(r'(?<![0-9,])(100|90|97|124)[_,]?000(?![0-9]|[_,][0-9])'),
  RegExp(r'(?<![0-9.])(10|9|9\.7|12\.4)\s*만'),
  RegExp(r'(?<![0-9.,])[0-9]{1,3}(,[0-9]{3})+\s*만'),
  RegExp(r'[0-9,]+만\s*원'),
  RegExp(r'[0-9]+억'),
];

/// ⑩ 자체 검증 — 반드시 걸려야 하는 것.
const List<String> _unreadPositives = <String>[
  'final d = plan.expiresAt;',
  'plan.computedAt.isAfter(now)',
  'Text(plan.asOfTradeDate.yyyyMmDd)',
  'final a = plan.depositAmount;',
  'if (plan.residualKrwCash == Decimal.zero) {}',
  'plan.pensionLimitConsumed',
  r"Text('${o.quantity}주')",
  'o.limitPrice!',
  'o.side == OrderSide.buy',
  'plan.costs.commission',
  'plan.costs.tax',
  'plan.costs.total',
  'step.expectedProceeds',
  'step.sourceSleeve',
  'Text(step.ruleCited)',
  'alloc.amount',
  'setting.amount',
  'opener.open(chip.detailDeepLink!)',
];

/// ⑩ 둘째 자체 검증 — 반드시 걸려야 하는 것(패턴 분해).
const List<String> _unreadPatternPositives = <String>[
  'final DepositPlan(:depositAmount) = p;',
  'case OrderDraft(quantity: final q):',
  'final DepositPlan(costs: CostEstimate(:total)) = p;',
  'if (s case ContributionSetting(:amount)) {}',
];

/// ⑩ 둘째 자체 검증 — 통과해야 하는 것.
const List<String> _unreadPatternNegatives = <String>[
  'final DepositPlan(:depositAmountText) = p;',
  'case OrderDraft(sideLabel: final s, quantityText: final q):',
  'final ReasonChip(:label, :tone) = chip;',
];

/// ⑩ 자체 검증 — 통과해야 하는 것(같은 뜻의 표시 필드).
const List<String> _unreadNegatives = <String>[
  'Text(plan.depositAmountText)',
  'Text(o.quantityText)',
  'Text(o.sideLabel)',
  'Text(plan.costs.totalText)',
  'controller.text = setting.amountInputText;',
  'Text(alloc.amountText)',
  'Text(o.limitPriceText ?? o.pendingNoteText!)',
  'Text(limit.taxCreditText)',
  'Text(plan.residualKrwCashText!)',
  'Text(chip.label)',
  'Text(step.label)',
  'Text(plan.asOf.label)',
  // 🆕 검토 반영 — 라벨 상수(원값 아님 · 선례 ui_journal `JournalLabels.tax`·`.commission`).
  'Text(AnalyticsLabels.total)',
  'Text(AnalyticsLabels.tax)',
  r"Text('${JournalLabels.commission}: ${o.commissionText}')",
];

/// ⑫ 자체 검증.
const List<String> _literalPositives = <String>[
  'const int kDefault = 100000;',
  'const int k = 100_000;',
  "static const String a = '9.7만';",
  "static const String b = '월 10만원 납입';",
  "static const String c = '연 10.2% 안팎';",
  '// 세율 16.5% 를 가정',
  "static const String d = '1억 원';",
  "static const String e = '2,000만 원';",
  'final r = 0.165;',
  "static const String f = '12.55%';",
  // 🆕 검토 반영 — 쉼표 원 단위 · 띄어 쓴 만 · 쉼표 만 단위.
  "static const String h = '월 100,000원 납입';",
  "static const String i = '97,000';",
  "static const String j = '월 10 만원';",
  "static const String k = '연 1,800만 한도';",
  "static const String l = '목표 2,000만';",
];
const List<String> _literalNegatives = <String>[
  'const SizedBox(height: 10)',
  'final int n = 1000000;',
  "static const String v = 'v1.10.2';",
  'final double w = 12.5;',
  'final double x = 110.2;',
  "static const String g = '만원 단위';",
  'final double y = 0.1650;',
  "static const String z = '1,000,000';",
  "static const String q = '2,100,000';",
];

/// ⑩⑪ 의 대상 — `packages/ui_analytics` 기준 상대 경로.
const String _plannerLib = 'lib/planner.dart';
const String _plannerDir = 'lib/src/planner/';

void main() {
  group('C-38 플래너 표시 계약 (01 §14 · 계약 v1.4)', () {
    test('C-38 대상 — 래퍼·계획 픽스처와 갈래 표본을 빠짐없이 찾았다', () {
      final List<_WrapperRow> wrappers = _wrapperRows();
      final List<_PlanRow> plans = _planRows();
      expect(
        <String>{for (final _WrapperRow r in wrappers) r.path},
        containsAll(_knownWrapperFixtures),
        reason: '래퍼 픽스처가 검사 입력에서 빠졌다 — 입력 없는 검사는 늘 통과한다.',
      );
      expect(
        <String>{for (final _PlanRow r in plans) r.path},
        containsAll(<String>[
          ..._knownCorePlanFixtures,
          FixturePaths.m7M7DepositPlanDefault,
          FixturePaths.m7M7DepositPlanLimit,
          FixturePaths.m7DepositPlanLimitIsa,
          FixturePaths.m7M7DepositPlanExpired,
          FixturePaths.m7M7DepositPlanFunding,
        ]),
      );
      // 갈래 표본 — 없으면 해당 조항이 아무것도 보지 않는다.
      final List<DepositPreviewResult> w = <DepositPreviewResult>[
        for (final _WrapperRow r in wrappers) r.result,
      ];
      expect(w.where((DepositPreviewResult r) => r.plan != null), isNotEmpty);
      expect(
        w.where((DepositPreviewResult r) => r.inputRejectedText != null),
        isNotEmpty,
      );
      expect(
        w.where((DepositPreviewResult r) => r.blockedText != null),
        hasLength(greaterThanOrEqualTo(2)),
        reason: '차단 표본 2(이동 버튼 없음 · 있음).',
      );
      expect(
        w.where((DepositPreviewResult r) => r.blockedAction != null),
        isNotEmpty,
      );
      final List<DepositPlan> p = <DepositPlan>[
        for (final _PlanRow r in plans) r.plan,
      ];
      expect(p.where((DepositPlan x) => x.ordersEmptyText != null), isNotEmpty);
      expect(
        p.where((DepositPlan x) => x.residualKrwCashText == null),
        isNotEmpty,
      );
      expect(
        p.where((DepositPlan x) => x.registerBlockedText != null),
        isNotEmpty,
      );
      expect(
        p.where(
          (DepositPlan x) => (x.fundingSteps ?? <FundingStep>[]).isNotEmpty,
        ),
        isNotEmpty,
      );
      expect(
        p
            .expand((DepositPlan x) => x.orderDrafts)
            .where((OrderDraft o) => o.limitPrice == null),
        isNotEmpty,
        reason: '지정가 없는 초안(«limitPriceText null 행») 표본.',
      );
    });

    test('C-38 ① 래퍼는 plan·입력 거부·차단 가운데 정확히 하나다', () {
      final List<String> bad = <String>[
        for (final _WrapperRow r in _wrapperRows())
          ...depositPreviewResultViolations(r.where, r.result),
      ];
      expect(bad, isEmpty, reason: bad.join('\n'));
    });

    test('C-38 ② 글자가 비지 않고 null 짝(잔여·빈 초안·지정가)이 맞다', () {
      _expectCleanPlans(depositPlanTextViolations);
    });

    test('C-38 ③ DepositPlan 의 preview_notice 는 «미리보기입니다…» 한 문장이다', () {
      final List<String> bad = depositPreviewNoticeViolations(
        <(String, DepositPlan)>[
          for (final _PlanRow r in _planRows()) (r.where, r.plan),
        ],
      );
      expect(bad, isEmpty, reason: bad.join('\n'));
    });

    test('C-38 ④ 조달 단계는 null 이거나 1부터 연속이고 매각 대금이 0 보다 크다', () {
      _expectCleanPlans(depositFundingViolations);
    });

    test('C-38 ⑤ 충당액 합 + 잔여 == 입금액', () {
      _expectCleanPlans(depositSumViolations);
    });

    test('C-38 ⑥ 슬리브별 매수 초안 합 ≤ 그 슬리브 충당액', () {
      _expectCleanPlans(depositBuyWithinAllocationViolations);
    });

    test('C-38 ⑦ 슬리브 B 는 연금 계좌 · 모든 별칭은 픽스처 별칭 표 안', () {
      _expectCleanPlans(_accountViolations);
    });

    test('C-38 ⑧ 사유 칩 코드는 계약 코드 사전에 있다', () {
      _expectCleanPlans(depositReasonCodeViolations);
    });

    test('C-38 ⑨ 입금 등록 접수증 픽스처는 전 행 DEPOSIT_REGISTER 다 · 거부 사유는 deposit_register_reject', () {
      final List<CommandReceipt> rows = _receipts(
        FixturePaths.m7M7DepositRegisterReceipts5,
      );
      expect(depositReceiptViolations('receipts', rows), isEmpty);
      // 입력 확인 — 행 순서가 뜻인 다섯 상태(요청 → 기록 / 만료 / 무결성 보류 / 🆕 v1.11 거부).
      expect(rows.map((CommandReceipt r) => r.state).toList(), <CommandState>[
        CommandState.requested,
        CommandState.executed,
        CommandState.expired,
        CommandState.heldForIntegrity,
        CommandState.rejected,
      ]);
      expect(
        rows.last.rejectReasonCode,
        DepositRegisterRejectCodes.planExpired,
        reason:
            'M3-2 «만료 거부»의 장면 — 계획 TTL(24h)과 명령 TTL(30분)은 다른 시계다(01 §14-7).',
      );
    });

    test('C-38 ⑨ 거부 사전 6종 · 판정 순서 · 결정 사유 DEPOSIT_REGISTERED', () {
      // 🆕 v1.11(01 §20 · 설계 13 §8 R22 D4·D5·D13).
      expect(DepositRegisterRejectCodes.values, hasLength(6));
      expect(
        ContractCodes.byDomain['deposit_register_reject'],
        DepositRegisterRejectCodes.values,
      );
      expect(
        DepositRegisterRejectCodes.precedence.toSet(),
        DepositRegisterRejectCodes.values,
        reason: '판정 순서는 사전 전량을 한 번씩 담는다.',
      );
      expect(DepositRegisterRejectCodes.precedence, hasLength(6));
      expect(
        DepositRegisterRejectCodes.precedence.sublist(2, 5),
        <String>[
          DepositRegisterRejectCodes.reconPending,
          DepositRegisterRejectCodes.ledgerFixPending,
          DepositRegisterRejectCodes.planExpired,
        ],
        reason: 'registerBlockedText 와 같은 순서(대조 > 정정 > 만료) — 화면 문장과 거부 코드가 엇갈리지 않는다.',
      );
      expect(
        DepositRegisterRejectCodes.values.where(
          (String c) => c.contains('INTEGRITY'),
        ),
        isEmpty,
        reason: '무결성 점검은 거부가 아니라 보류(heldForIntegrity)다.',
      );
      expect(
        DecisionReasonCodes.values,
        contains(DecisionReasonCodes.depositRegistered),
      );
      expect(
        PlannerReasonCodes.values,
        isNot(contains(DecisionReasonCodes.depositRegistered)),
        reason: '결정 사유와 칩 코드는 다른 도메인이다.',
      );
    });

    test('C-38 ⑩ 플래너 파일이 «읽지 않는 필드»를 참조하지 않는다', () {
      for (final String s in _unreadPositives) {
        expect(_unreadField.hasMatch(s), isTrue, reason: '양성 스니펫을 못 잡았다: $s');
      }
      for (final String s in _unreadNegatives) {
        expect(_unreadField.hasMatch(s), isFalse, reason: '음성 스니펫을 잘못 잡았다: $s');
      }
      for (final String s in _unreadPatternPositives) {
        expect(_unreadPattern.hasMatch(s), isTrue, reason: '양성 스니펫을 못 잡았다: $s');
      }
      for (final String s in _unreadPatternNegatives) {
        expect(
          _unreadPattern.hasMatch(s),
          isFalse,
          reason: '음성 스니펫을 잘못 잡았다: $s',
        );
      }
      expect(_isPlannerTarget(_plannerLib), isTrue);
      expect(_isPlannerTarget('lib/src/planner/deposit_step_two.dart'), isTrue);
      expect(
        _isPlannerTarget('lib/src/screens/monthly_report_screen.dart'),
        isFalse,
      );
      expect(_isPlannerTarget('lib/ui_analytics.dart'), isFalse);
      // 스캔 함수 자체 검증 — 주석 속 언급은 통과, 문자열 보간 안의 참조는 걸린다.
      expect(
        _scanAny(
          <String, String>{
            'a.dart': '// plan.expiresAt 를 시계와 비교하지 않는다\nText(plan.depositAmountText);\n',
            'b.dart':
                r"Text('${o.quantity}');"
                '\n',
            'c.dart': 'final DepositPlan(:depositAmount) = p;\n',
          },
          <RegExp>[_unreadField, _unreadPattern],
        ),
        <String>['b.dart', 'c.dart'],
      );
      // 🆕 가드 — 플래너 DTO·창구를 말하는 파일은 플래너 대상 안에만 있다(경로 밖 우회 차단).
      expect(
        _plannerMentionsOutside(<String, String>{
          'lib/src/planner/a.dart': 'final DepositPlan p = r.plan!;\n',
          'lib/src/planner_steps/b.dart': 'void f(DepositPlan plan) {}\n',
          'lib/src/screens/c.dart': '// DepositPlan 은 플래너만 말한다\n',
          // 🆕 공유 타입 `OrderDraft` 는 플래너 밖에서도 쓴다(R12 S7-6c · 01 §15-2).
          'lib/src/rebalance/d.dart': 'void f(OrderDraft d) {}\n',
        }),
        <String>['lib/src/planner_steps/b.dart'],
      );
      expect(
        _plannerMentionsOutside(_uiAnalyticsLibSources()),
        isEmpty,
        reason:
            '플래너 DTO·창구(`DepositPlan`·`DepositPreviewResult`·`DepositRegistration`·`simulateDeposit`·'
            '`registerDeposit`)를 말하는 파일은 `lib/planner.dart`·`lib/src/planner/**` 안에만 둔다 — '
            '밖에 두면 ⑩⑪ 스캔이 그 파일을 보지 않는다(01 §14-1 · 03 §9 ⓑ).',
      );
      // 🔴 대상 파일이 아직 없으면(R11a 전) 통과한다.
      expect(
        _scanAny(_plannerSources(), <RegExp>[_unreadField, _unreadPattern]),
        isEmpty,
        reason:
            '플래너는 엔진이 만든 `*Text`·`*Label` 만 그린다 — 원값(금액·수량·지정가·시각·비용 내역)과 '
            '사유 칩의 핸드북 링크는 읽지 않는다(01 §14-4 · D5 · D20).',
      );
    });

    test(
      'C-38 ⑪ 플래너 파일이 estimateCosts·findPlan·previewRebalance 를 부르지 않는다',
      () {
        for (final String s in <String>[
          'await api.estimateCosts(drafts)',
          'final p = await api.findPlan(id);',
          'api.previewRebalance()',
        ]) {
          expect(_forbiddenCall.hasMatch(s), isTrue, reason: '양성 스니펫: $s');
        }
        for (final String s in <String>[
          'await api.simulateDeposit(amountInput: text)',
          'final plans = findPlanner;',
        ]) {
          expect(_forbiddenCall.hasMatch(s), isFalse, reason: '음성 스니펫: $s');
        }
        expect(
          _scan(_plannerSources(), _forbiddenCall),
          isEmpty,
          reason:
              '플래너는 `simulateDeposit` 과 `registerDeposit` 만 부른다(01 §14-8 호출 표 · D8) — 비용·계획 '
              '조회·리밸런스 미리보기는 부르지 않는다.',
        );
      },
    );

    test('C-38 ⑫ ui_analytics/lib 에 세율·기대 수치·월 납입 금액 리터럴이 없다', () {
      final List<RegExp> all = <RegExp>[_rateLiteral, ..._amountLiterals];
      for (final String s in _literalPositives) {
        expect(
          all.any((RegExp r) => r.hasMatch(s)),
          isTrue,
          reason: '양성 스니펫을 못 잡았다: $s',
        );
      }
      for (final String s in _literalNegatives) {
        expect(
          all.where((RegExp r) => r.hasMatch(s)),
          isEmpty,
          reason: '음성 스니펫을 잘못 잡았다: $s',
        );
      }
      final Directory lib = Directory(
        '${repoRoot.path}/packages/ui_analytics/lib',
      );
      final List<File> files = dartSourcesIn(lib);
      expect(files, isNotEmpty, reason: 'ui_analytics/lib 를 못 읽었다 — 경로가 낡았다.');
      expect(
        files.map(shortPath),
        contains(endsWith('lib/l10n/labels.dart')),
        reason: '🔴 labels.dart 도 대상이다(01 §14-13 · C-32 ui 면).',
      );
      final List<String> hits = <String>[
        for (final File f in files)
          ..._literalHits(shortPath(f), f.readAsStringSync(), all),
      ];
      expect(
        hits,
        isEmpty,
        reason:
            '세율·정직 기대·월 납입 금액은 엔진이 문장으로 준다 — 화면(labels.dart·주석 포함)에 숫자로 '
            '적지 않는다(01 §2-6 · §14-13 · C-32).\n${hits.join('\n')}',
      );
    });

    test('C-38 자체 검증 — 망가뜨린 사본은 검사에 걸린다', () {
      final _WrapperRow blocked = _wrapperRow(
        FixturePaths.m7M7DepositPlanBlocked,
      );
      final _WrapperRow rejected = _wrapperRow(
        FixturePaths.m7M7DepositPlanInputRejected,
      );
      final _WrapperRow def = _wrapperRow(FixturePaths.m7M7DepositPlanDefault);
      final _PlanRow dp = _planRow(FixturePaths.m7M7DepositPlanDefault);
      final _PlanRow limit = _planRow(FixturePaths.m7M7DepositPlanLimit);
      final _PlanRow funding = _planRow(FixturePaths.m7M7DepositPlanFunding);
      final _PlanRow core = _planRow(FixturePaths.depositPlan1);

      // ① 래퍼.
      final List<
        (String, String, _WrapperRow, void Function(Map<String, Object?>))
      >
      wrapperCases =
          <(String, String, _WrapperRow, void Function(Map<String, Object?>))>[
            (
              '① 둘이 함께 non-null',
              '정확히 하나',
              rejected,
              (Map<String, Object?> j) {
                j['blocked_text'] = '미리보기를 계산하지 않습니다.';
              },
            ),
            (
              '① 셋 다 null',
              '정확히 하나',
              rejected,
              (Map<String, Object?> j) {
                j.remove('input_rejected_text');
              },
            ),
            (
              '① 차단 없이 이동 버튼',
              'blocked_action',
              def,
              (Map<String, Object?> j) {
                j['blocked_action'] = <String, Object?>{
                  'label': '재개 리포트 보기',
                  'deep_link': 'aaq://x2/resume-report',
                };
              },
            ),
          ];
      for (final (
            String name,
            String hit,
            _WrapperRow row,
            void Function(Map<String, Object?>) edit,
          )
          in wrapperCases) {
        expect(
          depositPreviewResultViolations(row.where, row.result),
          isEmpty,
          reason: name,
        );
        expect(
          depositPreviewResultViolations(row.where, row.mutated(edit)),
          contains(contains(hit)),
          reason: '$name — 망가뜨렸는데 검사가 통과한다.',
        );
      }
      expect(
        depositPreviewResultViolations(blocked.where, blocked.result),
        isEmpty,
      );

      final List<_Mutation> mutations = <_Mutation>[
        // ②
        _Mutation('② 빈 초안 글자', 'quantity_text', depositPlanTextViolations, dp, (
          Map<String, Object?> j,
        ) {
          _objs(j, 'order_drafts')[0]['quantity_text'] = ' ';
        }),
        _Mutation(
          '② 빈 경고 줄',
          'warning_lines[0]',
          depositPlanTextViolations,
          limit,
          (Map<String, Object?> j) {
            (j['warning_lines']! as List<Object?>)[0] = '';
          },
        ),
        _Mutation(
          '② 잔여가 있는데 잔여 글자 없음',
          'residual_krw_cash_text',
          depositPlanTextViolations,
          dp,
          (Map<String, Object?> j) {
            j.remove('residual_krw_cash_text');
          },
        ),
        _Mutation(
          '② 잔여 0 인데 잔여 글자',
          'residual_krw_cash_text',
          depositPlanTextViolations,
          funding,
          (Map<String, Object?> j) {
            j['residual_krw_cash_text'] = '원화 현금으로 대기합니다.';
          },
        ),
        _Mutation(
          '② 초안이 있는데 빈 초안 문장',
          'orders_empty_text',
          depositPlanTextViolations,
          dp,
          (Map<String, Object?> j) {
            j['orders_empty_text'] = '주문 초안이 없습니다.';
          },
        ),
        _Mutation(
          '② 초안이 없는데 빈 초안 문장 없음',
          'orders_empty_text',
          depositPlanTextViolations,
          limit,
          (Map<String, Object?> j) {
            j.remove('orders_empty_text');
          },
        ),
        _Mutation(
          '② 지정가 글자만 있다',
          'limit_price_text',
          depositPlanTextViolations,
          funding,
          (Map<String, Object?> j) {
            _objs(j, 'order_drafts')[3]['limit_price_text'] = '10,250원';
          },
        ),
        _Mutation(
          '② 지정가만 있고 글자 없음',
          'limit_price_text',
          depositPlanTextViolations,
          dp,
          (Map<String, Object?> j) {
            _objs(j, 'order_drafts')[1].remove('limit_price_text');
          },
        ),
        // ④
        _Mutation('④ 조달 단계 빈 목록', '빈 목록', depositFundingViolations, funding, (
          Map<String, Object?> j,
        ) {
          j['funding_steps'] = <Object?>[];
        }),
        _Mutation('④ 조달 순서가 2부터', 'order', depositFundingViolations, funding, (
          Map<String, Object?> j,
        ) {
          _objs(j, 'funding_steps')[0]['order'] = 2;
        }),
        _Mutation(
          '④ 0원 조달',
          'expected_proceeds',
          depositFundingViolations,
          funding,
          (Map<String, Object?> j) {
            _objs(j, 'funding_steps')[0]['expected_proceeds'] = '0';
          },
        ),
        // ⑤
        _Mutation('⑤ 충당 합이 모자란다', '≠ 입금액', depositSumViolations, dp, (
          Map<String, Object?> j,
        ) {
          _objs(j, 'allocations')[2]['amount'] = '31000';
        }),
        // ⑥
        _Mutation(
          '⑥ 매수 초안이 충당을 넘는다',
          '슬리브 B',
          depositBuyWithinAllocationViolations,
          dp,
          (Map<String, Object?> j) {
            _objs(j, 'order_drafts')[1]['quantity'] = 3;
          },
        ),
        _Mutation(
          '⑥ 충당 없는 슬리브의 매수 초안',
          '슬리브 B',
          depositBuyWithinAllocationViolations,
          limit,
          (Map<String, Object?> j) {
            (j['order_drafts']! as List<Object?>).add(
              _deepCopy(_objs(dp.json, 'order_drafts')[1]),
            );
            j.remove('orders_empty_text');
          },
        ),
        // 🆕 E7a0 — 판정 함수를 옮기며 변이로 찾은 빈자리 둘(지정가 없는 매수 · 1원 경계).
        _Mutation(
          '⑥ 지정가 없는 매수 초안',
          '지정가가 없다',
          depositBuyWithinAllocationViolations,
          dp,
          (Map<String, Object?> j) {
            _objs(j, 'order_drafts')[0]
              ..remove('limit_price')
              ..remove('limit_price_text');
          },
        ),
        _Mutation(
          '⑥ 매수 초안이 충당을 1원 넘는다',
          '슬리브 B',
          depositBuyWithinAllocationViolations,
          dp,
          (Map<String, Object?> j) {
            // 슬리브 B 매수 초안 합 = 2주 × 16,380 + 1주 × 8,940 = 41,700 — 충당을 그보다 1원 적게.
            _objs(j, 'allocations')[1]['amount'] = '41699';
          },
        ),
        // ⑦
        _Mutation('⑦ 슬리브 B 가 일반 계좌', '슬리브 B', _accountViolations, dp, (
          Map<String, Object?> j,
        ) {
          _objs(j, 'allocations')[1]['account_alias'] = '일반';
        }),
        _Mutation('⑦ 표 밖 별칭', '표 밖', _accountViolations, core, (
          Map<String, Object?> j,
        ) {
          _objs(j, 'order_drafts')[3]['account_alias'] = 'DC';
        }),
        // ⑧
        _Mutation('⑧ 사전 밖 사유 코드', 'MADE_UP', depositReasonCodeViolations, dp, (
          Map<String, Object?> j,
        ) {
          _objs(_objs(j, 'order_drafts')[0], 'reasons')[0]['code'] = 'MADE_UP';
        }),
      ];
      // ⑥ 은 «≤» 다 — 매수 초안 합과 충당이 같으면 통과한다.
      expect(
        depositBuyWithinAllocationViolations(
          'eq',
          dp.mutated((Map<String, Object?> j) {
            _objs(j, 'allocations')[1]['amount'] = '41700';
          }),
        ),
        isEmpty,
      );
      final Set<String> covered = <String>{'①'};
      for (final _Mutation m in mutations) {
        expect(
          m.rule(m.row.where, m.row.plan),
          isEmpty,
          reason: '${m.name} — 고치기 전 원본이 이미 걸린다(변이 확인이 뜻을 잃는다).',
        );
        expect(
          m.rule(m.row.where, m.row.mutated(m.edit)),
          contains(contains(m.hit)),
          reason: '${m.name} — 망가뜨렸는데 검사가 통과한다(검사가 늘 참이다).',
        );
        covered.add(m.name.split(' ').first);
      }

      // ③ — 계획 여럿에 걸친 규칙.
      final List<(String, DepositPlan)> notices = <(String, DepositPlan)>[
        for (final _PlanRow r in _planRows()) (r.where, r.plan),
      ];
      expect(depositPreviewNoticeViolations(notices), isEmpty);
      expect(
        depositPreviewNoticeViolations(<(String, DepositPlan)>[
          ...notices,
          (
            'mut',
            dp.mutated((Map<String, Object?> j) {
              j['preview_notice'] = '미리보기입니다. 잔여 현금 6천원은 대기합니다.';
            }),
          ),
        ]),
        contains(contains('같은 문자열')),
      );
      expect(
        depositPreviewNoticeViolations(<(String, DepositPlan)>[
          (
            'mut',
            dp.mutated((Map<String, Object?> j) {
              j['preview_notice'] = '계획이 만료되었습니다.';
            }),
          ),
        ]),
        contains(contains(kPreviewNoticeHead)),
      );
      covered.add('③');

      // ⑨ — 접수증.
      final List<CommandReceipt> receipts = _receipts(
        FixturePaths.m7M7DepositRegisterReceipts5,
      );
      expect(
        depositReceiptViolations('mut', <CommandReceipt>[
          ...receipts,
          receipts.first.copyWith(kind: CommandKind.alertAck),
        ]),
        contains(contains('DEPOSIT_REGISTER')),
      );
      expect(
        depositReceiptViolations('mut', const <CommandReceipt>[]),
        contains(contains('행이 없다')),
      );
      expect(
        depositReceiptViolations('mut', <CommandReceipt>[
          receipts.last.copyWith(
            rejectReasonCode: BlindReviewRejectCodes.alreadyScored,
          ),
        ]),
        contains(contains('deposit_register_reject')),
        reason: '다른 명령의 사전 코드',
      );
      expect(
        depositReceiptViolations('mut', <CommandReceipt>[
          receipts.last.copyWith(rejectReasonCode: null),
        ]),
        contains(contains('deposit_register_reject')),
        reason: '거부인데 사유 코드 없음',
      );
      expect(
        depositReceiptViolations('mut', <CommandReceipt>[
          receipts.first.copyWith(
            rejectReasonCode: DepositRegisterRejectCodes.planExpired,
          ),
        ]),
        contains(contains('거부 사유')),
        reason: '거부가 아닌데 사유 코드',
      );
      covered.add('⑨');

      // ⑫ — 리터럴 스캔 함수.
      expect(
        _literalHits(
          'labels.dart',
          "static const String x = '월 10만원';\n",
          <RegExp>[_rateLiteral, ..._amountLiterals],
        ),
        isNotEmpty,
      );

      expect(covered, <String>{'①', '②', '③', '④', '⑤', '⑥', '⑦', '⑧', '⑨'});
    });
  });
}

// ─── 대상 고르기 ───────────────────────────────────────────────────────────────

/// 래퍼 1행.
class _WrapperRow {
  const _WrapperRow(this.path, this.index, this.json);

  final String path;
  final int index;
  final Map<String, Object?> json;

  String get where => '$path rows[$index]';

  DepositPreviewResult get result => DepositPreviewResult.fromJson(json);

  DepositPreviewResult mutated(void Function(Map<String, Object?> json) edit) {
    final Map<String, Object?> copy = _deepCopy(json);
    edit(copy);
    return DepositPreviewResult.fromJson(copy);
  }
}

/// 계획 1건(래퍼의 `plan` 또는 코어 `DepositPlan` 행).
class _PlanRow {
  const _PlanRow(this.path, this.index, this.json, {required this.wrapped});

  final String path;
  final int index;

  /// 계획 원문(래퍼면 `plan` 객체). 🔴 고치지 않는다.
  final Map<String, Object?> json;
  final bool wrapped;

  String get where =>
      wrapped ? '$path rows[$index].plan' : '$path rows[$index]';

  DepositPlan get plan => DepositPlan.fromJson(json);

  DepositPlan mutated(void Function(Map<String, Object?> json) edit) {
    final Map<String, Object?> copy = _deepCopy(json);
    edit(copy);
    return DepositPlan.fromJson(copy);
  }
}

List<String> _pathsOfType(String typeName) => <String>[
  for (final MapEntry<String, FixtureBinding> e in fixtureBindings.entries)
    if (e.value.rows.typeName == typeName) e.key,
]..sort();

List<_WrapperRow> _wrapperRows() => <_WrapperRow>[
  for (final String path in _pathsOfType('DepositPreviewResult'))
    for (final (int i, Map<String, Object?> row) in decodeEnvelope(
      readFixture(path),
    ).rows.indexed)
      _WrapperRow(path, i, row),
];

List<_PlanRow> _planRows() => <_PlanRow>[
  for (final _WrapperRow w in _wrapperRows())
    if (w.json['plan'] case final Map<String, Object?> plan)
      _PlanRow(w.path, w.index, plan, wrapped: true),
  for (final String path in _pathsOfType('DepositPlan'))
    for (final (int i, Map<String, Object?> row) in decodeEnvelope(
      readFixture(path),
    ).rows.indexed)
      _PlanRow(path, i, row, wrapped: false),
];

_WrapperRow _wrapperRow(String path) =>
    _wrapperRows().firstWhere((_WrapperRow r) => r.path == path);

_PlanRow _planRow(String path) =>
    _planRows().firstWhere((_PlanRow r) => r.path == path);

List<CommandReceipt> _receipts(String path) =>
    decodeEnvelope(readFixture(path)).rows
        .map(CommandReceipt.fromJson)
        .toList(growable: false);

Map<String, Object?> _deepCopy(Map<String, Object?> json) =>
    jsonDecode(jsonEncode(json)) as Map<String, Object?>;

List<Map<String, Object?>> _objs(Map<String, Object?> json, String key) =>
    (json[key]! as List<Object?>).cast<Map<String, Object?>>();

// ─── 규칙 ─────────────────────────────────────────────────────────────────────

typedef _PlanRule = List<String> Function(String where, DepositPlan p);

class _Mutation {
  const _Mutation(this.name, this.hit, this.rule, this.row, this.edit);

  final String name;

  /// 걸려야 하는 조항의 글자(엉뚱한 조항에 걸려 통과하는 것을 막는다).
  final String hit;
  final _PlanRule rule;
  final _PlanRow row;
  final void Function(Map<String, Object?> json) edit;
}

void _expectCleanPlans(_PlanRule rule) {
  final List<_PlanRow> rows = _planRows();
  expect(rows, hasLength(greaterThanOrEqualTo(6)));
  final List<String> bad = <String>[
    for (final _PlanRow r in rows) ...rule(r.where, r.plan),
  ];
  expect(bad, isEmpty, reason: bad.join('\n'));
}

/// ⑦ — 판정은 `depositAccountViolations`(testing.dart) · 별칭 집합 = 픽스처 별칭 표(`fixtures/README.md`).
List<String> _accountViolations(String where, DepositPlan p) =>
    depositAccountViolations(
      where,
      p,
      pensionAliases: kFixturePensionAccountAliases,
      allAliases: kFixtureAccountAliases,
    );

// ─── ui 스캔 ──────────────────────────────────────────────────────────────────

bool _isPlannerTarget(String rel) =>
    rel == _plannerLib || rel.startsWith(_plannerDir);

/// `ui_analytics/lib` 전 파일(`packages/ui_analytics` 기준 상대 경로 → 원문).
Map<String, String> _uiAnalyticsLibSources() {
  final Directory root = Directory('${repoRoot.path}/packages/ui_analytics');
  final String base = root.path.replaceAll(r'\', '/');
  return <String, String>{
    for (final File f in dartSourcesIn(Directory('${root.path}/lib')))
      f.path.replaceAll(r'\', '/').substring(base.length + 1): f
          .readAsStringSync(),
  };
}

/// ⑩ 가드 — 주석을 지운 소스가 플래너 DTO·창구를 말하는데 플래너 대상이 아닌 파일.
List<String> _plannerMentionsOutside(Map<String, String> sources) => <String>[
  for (final MapEntry<String, String> e in sources.entries)
    if (!_isPlannerTarget(e.key) &&
        _plannerMention.hasMatch(stripComments(e.value)))
      e.key,
];

/// 플래너 파일(`packages/ui_analytics` 기준) — 없으면 빈 지도.
Map<String, String> _plannerSources() {
  final Directory root = Directory('${repoRoot.path}/packages/ui_analytics');
  final String base = root.path.replaceAll(r'\', '/');
  return <String, String>{
    for (final File f in dartSourcesIn(Directory('${root.path}/lib')))
      if (_isPlannerTarget(
        f.path.replaceAll(r'\', '/').substring(base.length + 1),
      ))
        shortPath(f): f.readAsStringSync(),
  };
}

/// 주석을 지운 소스에서 [re] 가 걸린 파일 이름.
///
/// 🔴 문자열은 남긴다 — `'${o.quantity}'` 같은 보간 안의 참조가 가장 흔한 위반 꼴이다.
List<String> _scan(Map<String, String> sources, RegExp re) =>
    _scanAny(sources, <RegExp>[re]);

/// [_scan] 의 여러 정규식판 — 하나라도 걸리면 그 파일.
List<String> _scanAny(Map<String, String> sources, List<RegExp> res) =>
    <String>[
      for (final MapEntry<String, String> e in sources.entries)
        if (res.any((RegExp re) => re.hasMatch(stripComments(e.value)))) e.key,
    ];

/// ⑫ 원문(주석 포함) 한 줄씩 — `파일:줄: 글자`.
List<String> _literalHits(String name, String source, List<RegExp> res) {
  final List<String> out = <String>[];
  final List<String> lines = source.split('\n');
  for (int i = 0; i < lines.length; i++) {
    if (res.any((RegExp r) => r.hasMatch(lines[i]))) {
      out.add('$name:${i + 1}: ${lines[i].trim()}');
    }
  }
  return out;
}
