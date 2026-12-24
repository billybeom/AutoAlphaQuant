// 🆕 미결 495 — `L-4` 입출금 · 분배금 기록(`LEDGER_EVENT_RECORD` 명령 · 순수 · 계약 v1.10 01 §19 · v1.59 01 §67 · 설계 13 §8 R21 · R393).
//
// 🔴 매매가 아닌데 원장의 현금을 바꾸는 사실 = 출금 · 분배금(세전 + 원천징수) · 따로 떼인 세금 · 그 무효. 원장에 안 적히면 추정 현금이 한 방향으로만
//    어긋난다(정기 실사 현금 칸이 늘 «다름»이 된다 — 현금 허용 오차 값을 정하기 전에 이 자리가 있어야 한다).
// 🔴 사실은 거부하지 않는다(R21 L6) — 추정 현금보다 큰 출금 · 원장에 없는 종목의 분배금도 적고, 접수증이 실사(`L-3`)를 가리킨다. 거부 = 꼴 · 날짜 ·
//    금액 · 겹침 의심 · 무효 대상 없음뿐이다. 🔴 예외 = 앱 안 모의(가상 현금) — 가상 계좌의 «사실»은 앱이 아는 현금 하나라 그보다 큰 출금은 없다.
// 🔴 현금 줄 = 출금(WITHDRAWAL −) · 분배금(DISTRIBUTION + 세전 · TAX_WITHHELD − 세금) · 원천징수(TAX_WITHHELD −) · 무효 = 원 줄의 부호를 뒤집은 상쇄 줄
//    (원 줄은 그대로 둔다 — append-only).
// 🔴 현금 날짜 = 효력일. 앱 안 모의만 = 그날 마감 평가를 이미 썼으면 다음 거래일(R260 F-1 과 같은 까닭 — 가상 현금은 적는 순간 바뀐다).
//    🆕 R414(미결 234) — 실전 · 브로커 모의의 **출금**만 = 그 돈이 처음 빠진 마감 평가 날([CashCloseTrail.withdrawalDate] · 밤에 나간 돈은 다음
//    평가에 든다). 사건의 효력일은 사람이 적은 그대로다. 분배금 · 세금은 손익이라 어느 구간에 들어도 같아 효력일 그대로.
//    무효의 상쇄 줄 = 원 줄의 날짜(같은 규칙).
// 🔴 분할 · 병합 = 아직 받지 않는다(보유 수량 투영이 없다 — 01 §8 미결 498) → `CORPORATE_ACTION_UNSUPPORTED`.
// 🔴 금액 상한(발주자 수치) = 두지 않는다. 원장 열(REAL)이 원 단위까지 정확히 담지 못하는 크기만 거부한다(기술 한계).
// 🔴 시각 = 기기 시계(원장 다른 기록과 같은 축) · id = 명령 id 에서 뽑는다(같은 명령 = 같은 사건 id · 난수 0).

import 'dart:convert' show jsonEncode, utf8;

import 'package:crypto/crypto.dart' show sha256;
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart'
    show
        AccountOption,
        AdviceRejectCodes,
        AdviceRetryCodes,
        AsOf,
        AsOfSource,
        CashFlowKind,
        CommandContext,
        CommandKind,
        CommandReceipt,
        CommandState,
        DecisionReasonCodes,
        LedgerEventFormVm,
        LedgerEventKind,
        LedgerEventKindOption,
        LedgerEventRecord,
        LedgerEventRejectCodes,
        LedgerEventRow,
        LedgerEventSubmission,
        OriginCodes,
        SymbolOption,
        TradeDate,
        TradeDateOption;

import '../calendar/exchange_calendar.dart' show ExchangeCalendar;
import '../repair/repair_plan.dart' show LedgerRepairPlanRow, RepairDirection;
import '../repair/repair_rows.dart' show RepairTargetKind;
import '../whatif/what_if_text.dart' show commaWonText;
import 'cash_close_trail.dart' show CashCloseTrail;
import 'ledger_views.dart' show evidenceHashOf, kReconStaleAfter, kstDateText;
import 'self_report.dart'
    show SelfReportCashFacts, SelfReportTexts, selfReportLedgerCashOf;
import 'sim_opening_command.dart' show cashKrwOfText;

/// 원장 사건 명령 TTL(J-3 · 알림 확인 · 실입금 등록과 같은 값).
const Duration kLedgerEventTtl = Duration(minutes: 30);

/// 겹침 의심 창(계약 `LEDGER_EVENT_DUPLICATE_SUSPECTED` — 24시간 안 같은 종류 · 효력일 · 금액).
const Duration kLedgerEventDuplicateWindow = Duration(hours: 24);

/// 폼 날짜 선택지 수(거래일 — 약 석 달 · 엔진 첫 값).
const int kLedgerEventDateChoices = 60;

/// 최근 기록 줄 수(엔진 첫 값).
const int kLedgerEventRecentLimit = 20;

/// 원장 금액 열(REAL)이 원 단위까지 정확히 담는 가장 큰 정수(2^53 − 1 · 기술 한계 — 투자 수치가 아니다).
final Decimal kLedgerEventAmountExactMax = Decimal.fromInt(9007199254740991);

/// `L-4` 글자 · 접수증 문장(엔진).
abstract final class LedgerEventTexts {
  /// 화면 제목.
  static const String title = '입출금 · 분배금 기록';

  /// 머리 안내.
  static const String notice =
      '매매가 아닌데 계좌 현금이 바뀐 일을 적는 자리입니다. 증권사 앱의 거래내역을 보고 적으세요. 입금은 입금 계획 화면에서 등록합니다.';

  /// 종류 · 출금.
  static const String withdrawal = '출금';

  /// 종류 · 분배금.
  static const String distribution = '분배금';

  /// 종류 · 원천징수.
  static const String taxWithheld = '원천징수';

  /// 종류 · 분할 · 병합(폼에는 없다 — 접수증 · 목록 글자).
  static const String corporateAction = '분할 · 병합';

  /// 종류 설명 — 출금.
  static const String withdrawalHint =
      '계좌에서 밖으로 나간 돈입니다. 내 다른 계좌로 옮긴 돈도 보낸 계좌에서는 출금입니다. '
      '낙폭 계산은 아직 출금을 따로 빼지 않으므로, 큰 금액을 빼면 방어 단계가 올라갈 수 있습니다.';

  /// 종류 설명 — 분배금.
  static const String distributionHint =
      'ETF 분배금입니다. 세금을 떼기 전 금액을 적고, 떼인 세금이 있으면 따로 적으세요.';

  /// 종류 설명 — 원천징수.
  static const String taxHint = '분배금과 따로 떼인 세금입니다. 예탁금 이용료에서 뗀 세금이 여기에 들어갑니다.';

  /// 날짜 칸 — 출금.
  static const String withdrawalDate = '출금한 날';

  /// 날짜 칸 — 분배금.
  static const String distributionDate = '분배금이 들어온 날';

  /// 날짜 칸 — 원천징수.
  static const String taxDate = '세금이 빠진 날';

  /// 금액 칸 — 출금.
  static const String withdrawalAmount = '출금액(원)';

  /// 금액 칸 — 분배금.
  static const String distributionAmount = '세금 떼기 전 금액(원)';

  /// 금액 칸 — 원천징수.
  static const String taxAmount = '떼인 세금(원)';

  /// 분배금의 원천징수 칸.
  static const String distributionTax = '떼인 세금(원) · 모르면 비워 두세요';

  /// 종목 칸.
  static const String symbol = '종목';

  /// 날짜 도움말.
  static const String dateHint = '휴장일에 움직인 돈은 그다음 거래일로 적으세요.';

  /// 제출.
  static const String submit = '장부에 적기';

  /// 최근 기록 제목.
  static const String recentTitle = '최근 기록';

  /// 최근 기록 없음.
  static const String recentEmpty = '아직 적은 기록이 없습니다';

  /// 무효된 줄.
  static const String voided = '무효로 했습니다';

  /// 무효 버튼.
  static const String voidAction = '무효로 하기';

  /// 막힘 — 계좌 대응 없음.
  static const String blockedNoAccounts = '전략과 계좌의 짝이 아직 정해지지 않아 적을 수 없습니다';

  /// 막힘 — 원장 개시 전.
  static const String blockedNotOpened =
      '장부가 아직 시작되지 않아 적을 수 없습니다. 처음 설정을 먼저 마치세요';

  /// 막힘 — 고를 날짜 없음(달력 밖).
  static const String blockedNoDates =
      '고를 수 있는 거래일이 없습니다. 앱을 새 버전으로 업데이트한 뒤 다시 여세요';

  /// 접수증 머리 — 거부.
  static const String refusedHead = '적지 않았습니다. ';

  /// 접수증 — 적음.
  static const String recorded = '장부에 적었습니다';

  /// 접수증 — 무효로 함.
  static const String voidRecorded = '무효로 했습니다. 되돌리는 줄을 장부에 더했습니다';

  /// 접수증 꼬리 — 추정과 어긋난다(사실은 적는다).
  static const String driftTail = '. 앱이 알던 값과 맞지 않습니다. 잔고 점검에서 다시 확인하세요';

  /// 접수증 — 무결성 점검 중.
  static const String held = '적지 않았습니다. 장부를 점검하는 중입니다. 점검이 끝난 뒤 다시 적으세요';

  /// 접수증 — 리스 봉인.
  static const String leaseSealed =
      '적지 않았습니다. 이 폰의 운영 권한이 확인되지 않았습니다. 연결을 확인한 뒤 다시 적으세요';

  /// 까닭 — 날짜 미선택.
  static const String dateBlank = '날짜를 고르세요';

  /// 까닭 — 계좌 미선택.
  static const String accountBlank = '계좌를 고르세요';

  /// 까닭 — 모르는 계좌.
  static const String accountUnknown = '설정된 계좌가 아닙니다';

  /// 까닭 — 종목 미선택.
  static const String symbolBlank = '종목을 고르세요';

  /// 까닭 — 금액 빈칸.
  static const String amountBlank = '금액을 적으세요';

  /// 까닭 — 금액 꼴.
  static const String amountMalformed = '금액은 숫자와 쉼표로 적으세요';

  /// 까닭 — 세금 꼴.
  static const String taxMalformed = '떼인 세금은 숫자와 쉼표로 적으세요. 모르면 비워 두세요';

  /// 까닭 — 칸 조합.
  static const String fieldsMismatch = '이 종류에 맞지 않는 칸이 채워져 있습니다';

  /// 까닭 — 미래일.
  static const String dateFuture = '아직 오지 않은 날입니다';

  /// 까닭 — 휴장일.
  static const String dateHoliday = '휴장일입니다. 그다음 거래일로 적으세요';

  /// 까닭 — 달력 밖.
  static const String dateOutOfCalendar =
      '거래일 달력에 없는 날입니다. 앱을 새 버전으로 업데이트한 뒤 다시 적으세요';

  /// 까닭 — 개시일 앞.
  static String dateBeforeOpening(TradeDate openedOn) =>
      '장부가 시작된 ${openedOn.yyyyMmDd} 이전 날짜는 적지 않습니다. 그때까지의 돈은 시작 잔고에 들어 있습니다';

  /// 까닭 — 개시 전.
  static const String dateNotOpened = '장부가 아직 시작되지 않았습니다';

  /// 까닭 — 0 이하 · 원 미만.
  static const String amountNotPositive = '금액은 1원 이상, 원 단위로 적으세요';

  /// 까닭 — 너무 큼(기술 한계).
  static const String amountTooLarge = '금액이 너무 큽니다. 자릿수를 다시 확인하세요';

  /// 까닭 — 세금 음수 · 원 미만.
  static const String taxNegative = '떼인 세금은 0원 이상, 원 단위로 적으세요';

  /// 까닭 — 세금 > 세전.
  static const String taxOverAmount = '떼인 세금이 분배금보다 큽니다';

  /// 까닭 — 가상 현금보다 큰 출금(앱 안 모의).
  static String overSimCash(Decimal cash) =>
      '가상 계좌의 주문 가능 현금 ${commaWonText(cash)}보다 큽니다';

  /// 까닭 — 분할 · 병합.
  static const String corporateActionUnsupported =
      '분할과 병합은 아직 이 화면에서 받지 않습니다. 잔고 점검에서 수량을 맞추세요';

  /// 까닭 — 무효 대상 없음.
  static const String voidTargetNotActive = '무효로 할 기록이 없거나 이미 무효입니다';

  /// 까닭 — 겹침 의심.
  static const String duplicateSuspected = '하루 안에 종류와 날짜, 금액이 같은 기록이 있습니다';

  /// 겹침 의심 뒤 재제출 버튼.
  static const String duplicateRetry = '다른 건이 맞습니다. 적기';

  /// 기준 줄.
  static String asOf(String day) => '$day 기준';

  /// 무효 확인 문장.
  static String voidConfirm(String summary) =>
      '$summary 기록을 무효로 할까요? 원래 줄은 남고, 되돌리는 줄이 하나 더 생깁니다.';
}

/// 🔴 지난 날의 현금이 바뀌었다는 정정 기록 한 줄(`DERIVED_RESYNC` · `EXTERNAL_CASHFLOW` · 다시 센 첫 날 = 바뀐 현금의 첫 날 ·
/// ddl 배치 F 투영 주석) — 바뀐 지난 날이 없거나 아직 스탬프가 없으면([chainHash] null) null · 대상에 금액을 싣지 않는다.
LedgerRepairPlanRow? ledgerEventRepairRowOf(
  LedgerEventEntry entry, {
  required String? chainHash,
  required DateTime atUtc,
}) {
  final TradeDate? from = entry.recomputeFrom;
  if (from == null || chainHash == null) return null;
  final String evidence = jsonEncode(<String, Object?>{
    'event_id': entry.eventId,
    'recomputed_from': from.yyyyMmDd,
  });
  return LedgerRepairPlanRow(
    repairId: 'rs-${entry.eventId}',
    diffId: entry.eventId,
    direction: RepairDirection.derivedResync,
    originCode: OriginCodes.externalCashflow,
    evidenceHash: evidenceHashOf(evidence),
    appliedAtUtc: atUtc.toUtc(),
    decisionId: entry.decisionId,
    recomputedFrom: from.yyyyMmDd,
    chainHash: chainHash,
    targetJson: jsonEncode(<String, Object?>{
      'kind': RepairTargetKind.timeseries.wire,
    }),
    evidenceJson: evidence,
  );
}

/// 종류 글자.
String ledgerEventKindLabel(LedgerEventKind k) => switch (k) {
  LedgerEventKind.withdrawal => LedgerEventTexts.withdrawal,
  LedgerEventKind.distribution => LedgerEventTexts.distribution,
  LedgerEventKind.taxWithheld => LedgerEventTexts.taxWithheld,
  LedgerEventKind.corporateAction => LedgerEventTexts.corporateAction,
};

/// 폼 종류 선택지(차례 = 나간 돈 · 들어온 돈 · 세금).
const List<LedgerEventKindOption> kLedgerEventKindOptions =
    <LedgerEventKindOption>[
      LedgerEventKindOption(
        kind: LedgerEventKind.withdrawal,
        label: LedgerEventTexts.withdrawal,
        hintText: LedgerEventTexts.withdrawalHint,
        dateLabel: LedgerEventTexts.withdrawalDate,
        amountLabel: LedgerEventTexts.withdrawalAmount,
      ),
      LedgerEventKindOption(
        kind: LedgerEventKind.distribution,
        label: LedgerEventTexts.distribution,
        hintText: LedgerEventTexts.distributionHint,
        dateLabel: LedgerEventTexts.distributionDate,
        amountLabel: LedgerEventTexts.distributionAmount,
        taxLabel: LedgerEventTexts.distributionTax,
        symbolLabel: LedgerEventTexts.symbol,
      ),
      LedgerEventKindOption(
        kind: LedgerEventKind.taxWithheld,
        label: LedgerEventTexts.taxWithheld,
        hintText: LedgerEventTexts.taxHint,
        dateLabel: LedgerEventTexts.taxDate,
        amountLabel: LedgerEventTexts.taxAmount,
      ),
    ];

/// 원장에 있는 사건 한 줄(`ledger_event` · 원 사건 + 무효 여부).
class StoredLedgerEvent {
  /// 만든다.
  const StoredLedgerEvent({
    required this.eventId,
    required this.kind,
    required this.effectiveDate,
    required this.accountAlias,
    required this.authoredAtUtc,
    required this.reversed,
    this.symbol,
    this.amountKrw,
    this.taxWithheldKrw,
  });

  /// 원장 열 꼴(REAL · ISO 글자)에서 — data_sync 는 금액 타입을 직접 다루지 않는다(01 §1-1).
  factory StoredLedgerEvent.fromColumns({
    required String eventId,
    required String kind,
    required String effectiveDate,
    required String accountAlias,
    required String authoredAt,
    required bool reversed,
    String? symbol,
    num? amountKrw,
    num? taxWithheldKrw,
  }) => StoredLedgerEvent(
    eventId: eventId,
    kind: LedgerEventKind.values.firstWhere(
      (LedgerEventKind k) => k.wire == kind,
    ),
    effectiveDate: TradeDate(effectiveDate),
    accountAlias: accountAlias,
    authoredAtUtc: DateTime.parse(authoredAt).toUtc(),
    reversed: reversed,
    symbol: symbol,
    amountKrw: amountKrw == null ? null : _won(amountKrw),
    taxWithheldKrw: taxWithheldKrw == null ? null : _won(taxWithheldKrw),
  );

  /// `event_id`.
  final String eventId;

  /// 종류.
  final LedgerEventKind kind;

  /// 효력일.
  final TradeDate effectiveDate;

  /// 계좌 별칭.
  final String accountAlias;

  /// 적은 시각(UTC).
  final DateTime authoredAtUtc;

  /// 무효 행이 있나.
  final bool reversed;

  /// 종목.
  final String? symbol;

  /// 금액.
  final Decimal? amountKrw;

  /// 원천징수(null = 모름).
  final Decimal? taxWithheldKrw;
}

/// 원장 열(REAL) → 원 — 정수로 담긴 값은 정수 글자(`2.35e6` 같은 꼴 방지).
Decimal _won(num v) => v == v.truncateToDouble() && v.abs() <= 9007199254740991
    ? Decimal.fromInt(v.toInt())
    : Decimal.parse(v.toString());

/// 현금 줄 하나(`cash_flow` · 무효의 원 줄 읽기에도 쓴다).
class LedgerEventCashRow {
  /// 만든다.
  const LedgerEventCashRow({
    required this.flowId,
    required this.kind,
    required this.amount,
    required this.tradeDate,
    required this.accountAlias,
  });

  /// `flow_id`(= `<사건 id>-<종류>`).
  final String flowId;

  /// 현금 종류.
  final CashFlowKind kind;

  /// 부호 있는 금액(원 · REAL 그대로).
  final double amount;

  /// 현금 날짜.
  final TradeDate tradeDate;

  /// 계좌 별칭.
  final String accountAlias;
}

/// 제출 → 와이어.
sealed class LedgerEventWireResult {
  const LedgerEventWireResult();
}

/// 와이어가 섰다.
final class LedgerEventWireReady extends LedgerEventWireResult {
  /// 만든다.
  const LedgerEventWireReady(this.wire);

  /// 와이어.
  final LedgerEventRecord wire;
}

/// 원문이 틀렸다 — 큐 적재 없이 거부 접수증.
final class LedgerEventWireRefused extends LedgerEventWireResult {
  /// 만든다.
  const LedgerEventWireRefused(this.code, this.reason);

  /// 거부 코드(`INPUT_INVALID` · 칸 조합 · 무효 대상).
  final String code;

  /// 까닭(머리 없이).
  final String reason;

  /// 접수증 문장.
  String get stateLabel => '${LedgerEventTexts.refusedHead}$reason';
}

/// 🔴 화면 제출 → 와이어(파싱만 — 날짜 · 금액 판정은 [judgeLedgerEvent]).
///
/// [accounts] = 설정된 계좌 별칭 · [voidTarget] = 무효 대상 사건(없는 id = null).
LedgerEventWireResult ledgerEventWireOf(
  LedgerEventSubmission s, {
  required List<String> accounts,
  required CommandContext context,
  StoredLedgerEvent? voidTarget,
}) {
  final String note = s.noteText.trim();
  final String? voids = s.voidsEventId;
  if (voids != null) {
    if (s.effectiveDate != null ||
        s.accountAlias != null ||
        s.symbol != null ||
        s.amountText.trim().isNotEmpty ||
        s.taxText.trim().isNotEmpty) {
      return const LedgerEventWireRefused(
        LedgerEventRejectCodes.fieldsMismatch,
        LedgerEventTexts.fieldsMismatch,
      );
    }
    if (voidTarget == null ||
        voidTarget.eventId != voids ||
        voidTarget.kind != s.kind) {
      return const LedgerEventWireRefused(
        LedgerEventRejectCodes.voidTargetNotActive,
        LedgerEventTexts.voidTargetNotActive,
      );
    }
    return LedgerEventWireReady(
      LedgerEventRecord(
        kind: voidTarget.kind,
        effectiveDate: voidTarget.effectiveDate,
        accountAlias: voidTarget.accountAlias,
        voidsEventId: voids,
        duplicateAck: false,
        note: note.isEmpty ? null : note,
        context: context,
      ),
    );
  }
  if (s.kind == LedgerEventKind.corporateAction) {
    return const LedgerEventWireRefused(
      LedgerEventRejectCodes.corporateActionUnsupported,
      LedgerEventTexts.corporateActionUnsupported,
    );
  }
  LedgerEventWireRefused invalid(String reason) =>
      LedgerEventWireRefused(AdviceRejectCodes.inputInvalid, reason);
  final LedgerEventKindOption option = kLedgerEventKindOptions.firstWhere(
    (LedgerEventKindOption o) => o.kind == s.kind,
  );
  final String taxRaw = s.taxText.trim();
  if ((option.symbolLabel == null && s.symbol != null) ||
      (option.taxLabel == null && taxRaw.isNotEmpty)) {
    return const LedgerEventWireRefused(
      LedgerEventRejectCodes.fieldsMismatch,
      LedgerEventTexts.fieldsMismatch,
    );
  }
  final TradeDate? date = s.effectiveDate;
  if (date == null) return invalid(LedgerEventTexts.dateBlank);
  final String? account = s.accountAlias;
  if (account == null) return invalid(LedgerEventTexts.accountBlank);
  if (!accounts.contains(account)) {
    return invalid(LedgerEventTexts.accountUnknown);
  }
  final String? symbol = s.symbol;
  if (option.symbolLabel != null && (symbol == null || symbol.trim().isEmpty)) {
    return invalid(LedgerEventTexts.symbolBlank);
  }
  if (s.amountText.trim().isEmpty) return invalid(LedgerEventTexts.amountBlank);
  final Decimal? amount = cashKrwOfText(s.amountText);
  if (amount == null) return invalid(LedgerEventTexts.amountMalformed);
  final Decimal? tax = taxRaw.isEmpty ? null : cashKrwOfText(taxRaw);
  if (taxRaw.isNotEmpty && tax == null) {
    return invalid(LedgerEventTexts.taxMalformed);
  }
  return LedgerEventWireReady(
    LedgerEventRecord(
      kind: s.kind,
      effectiveDate: date,
      accountAlias: account,
      symbol: symbol,
      amountKrw: amount,
      taxWithheldKrw: tax,
      duplicateAck: s.retryCodes.contains(AdviceRetryCodes.duplicateAck),
      note: note.isEmpty ? null : note,
      context: context,
    ),
  );
}

/// 판정이 읽는 원장 사실(같은 트랜잭션에서 읽는다).
class LedgerEventFacts {
  /// 만든다.
  const LedgerEventFacts({
    required this.openedOn,
    required this.recent,
    this.integrityBroken = false,
    this.snapshotThrough,
    this.closes,
    this.simCash,
    this.estimatedCash,
    this.knownSymbols,
    this.voidTarget,
    this.voidTargetCash = const <LedgerEventCashRow>[],
  });

  /// 원장 열 꼴에서(data_sync 는 금액 타입을 직접 다루지 않는다 — 01 §1-1) — [simCashText] = 가상 주문 가능 현금 글자 ·
  /// [cashFacts] = 그 계좌 원장 현금 원천(정기 실사와 같은 셈 [selfReportLedgerCashOf] · 모르는 줄이 섞이면 견주지 않는다).
  factory LedgerEventFacts.ofLedger({
    required String? openedOn,
    required List<StoredLedgerEvent> recent,
    required bool integrityBroken,
    String? snapshotThrough,
    CashCloseTrail? closes,
    String? simCashText,
    SelfReportCashFacts? cashFacts,
    Set<String>? knownSymbols,
    StoredLedgerEvent? voidTarget,
    List<LedgerEventCashRow> voidTargetCash = const <LedgerEventCashRow>[],
  }) => LedgerEventFacts(
    openedOn: openedOn == null ? null : TradeDate(openedOn),
    recent: recent,
    integrityBroken: integrityBroken,
    snapshotThrough: snapshotThrough == null
        ? null
        : TradeDate(snapshotThrough),
    closes: closes,
    simCash: simCashText == null ? null : Decimal.parse(simCashText),
    estimatedCash: cashFacts == null ? null : selfReportLedgerCashOf(cashFacts),
    knownSymbols: knownSymbols,
    voidTarget: voidTarget,
    voidTargetCash: voidTargetCash,
  );

  /// 원장 개시 날(없으면 null).
  final TradeDate? openedOn;

  /// 겹침 의심 창 안의 원 사건(무효된 것도 받아 [judgeLedgerEvent] 가 거른다).
  final List<StoredLedgerEvent> recent;

  /// `LEDGER_INTEGRITY` 가 서 있나.
  final bool integrityBroken;

  /// 앱 안 모의만 — 이미 쓴 마감 평가의 마지막 날.
  final TradeDate? snapshotThrough;

  /// 🆕 R414 — 실전 · 브로커 모의의 출금만: 마감 평가가 말해 주는 «언제 나갔나»(없으면 효력일 그대로).
  final CashCloseTrail? closes;

  /// 앱 안 모의만 — 그 계좌의 가상 주문 가능 현금.
  final Decimal? simCash;

  /// 실전 · 브로커 모의 — 그 계좌의 원장 추정 현금(모르면 null = 견주지 않는다).
  final Decimal? estimatedCash;

  /// 원장이 아는 종목 = 지금 보유 + 사고판 적이 있는 종목(판 뒤에 들어오는 분배금도 아는 종목이다) · 모르면 null = 견주지 않는다.
  final Set<String>? knownSymbols;

  /// 무효 대상(원 사건).
  final StoredLedgerEvent? voidTarget;

  /// 무효 대상의 현금 줄.
  final List<LedgerEventCashRow> voidTargetCash;
}

/// 판정 결과.
sealed class LedgerEventOutcome {
  const LedgerEventOutcome();

  /// 접수 상태.
  CommandState get state;

  /// 접수증 문장.
  String get stateLabel;
}

/// 원장에 적는다.
final class LedgerEventAccepted extends LedgerEventOutcome {
  /// 만든다.
  const LedgerEventAccepted(this.entry, {this.drifting = false});

  /// 적을 값.
  final LedgerEventEntry entry;

  /// 앱의 추정과 어긋나나(적되 실사를 가리킨다).
  final bool drifting;

  @override
  CommandState get state => CommandState.executed;

  @override
  String get stateLabel => entry.reversesEventId != null
      ? LedgerEventTexts.voidRecorded
      : drifting
      ? '${LedgerEventTexts.recorded}${LedgerEventTexts.driftTail}'
      : LedgerEventTexts.recorded;
}

/// 거부한다.
final class LedgerEventRejected extends LedgerEventOutcome {
  /// 만든다.
  const LedgerEventRejected(
    this.code,
    this.reason, {
    this.retryCode,
    this.retryLabel,
  });

  /// `LedgerEventRejectCodes`.
  final String code;

  /// 까닭(머리 없이).
  final String reason;

  /// 재제출 선택지(겹침 의심만).
  final String? retryCode;

  /// 재제출 버튼 글자.
  final String? retryLabel;

  @override
  CommandState get state => CommandState.rejected;

  @override
  String get stateLabel => '${LedgerEventTexts.refusedHead}$reason';
}

/// 원장 무결성 점검 중 — 아무것도 쓰지 않는다(폼의 원문은 그대로 남아 다시 낼 수 있다).
final class LedgerEventHeld extends LedgerEventOutcome {
  /// 만든다.
  const LedgerEventHeld();

  @override
  CommandState get state => CommandState.heldForIntegrity;

  @override
  String get stateLabel => LedgerEventTexts.held;
}

/// 원장에 적을 값 한 벌(결정 1 · 사건 1 · 현금 0~2 · 정정 기록의 첫 날).
class LedgerEventEntry {
  /// 만든다.
  const LedgerEventEntry({
    required this.eventId,
    required this.decisionId,
    required this.record,
    required this.decisionKind,
    required this.reasonCode,
    required this.reason,
    required this.cash,
    this.reversesEventId,
    this.recomputeFrom,
  });

  /// `event_id`.
  final String eventId;

  /// `decision_id`.
  final String decisionId;

  /// 와이어.
  final LedgerEventRecord record;

  /// `decision_log.kind`(출금 기록 = `WITHDRAWAL` · 그 밖 = `MANUAL` — 재량 예산 모집단이 아니다).
  final String decisionKind;

  /// `decision_log.reason_code`.
  final String reasonCode;

  /// `decision_log.reason`.
  final String reason;

  /// 현금 줄.
  final List<LedgerEventCashRow> cash;

  /// 무효면 대상 사건 id.
  final String? reversesEventId;

  /// 지난 날의 현금이 바뀌었으면 그 첫 날(파생 시계열을 이 날부터 다시 센다 — 정정 이력에 남긴다) · 오늘 · 앞날 = null.
  final TradeDate? recomputeFrom;
}

/// 사건 id — `LE-<명령 id SHA-256 앞 16자리>`(같은 명령 = 같은 id).
String ledgerEventIdOf(String commandId) => 'LE-${_hex16(commandId)}';

/// 결정 id — `LEV-<같은 16자리>`.
String ledgerEventDecisionIdOf(String commandId) => 'LEV-${_hex16(commandId)}';

String _hex16(String commandId) {
  if (commandId.trim().isEmpty) {
    throw ArgumentError.value(commandId, 'commandId', '비울 수 없다');
  }
  return sha256.convert(utf8.encode(commandId)).toString().substring(0, 16);
}

/// 🔴 판정 — 차례 = 무결성 → 무효 대상 → 칸 조합 → 날짜 → 금액 → 겹침 의심 → 가상 현금.
LedgerEventOutcome judgeLedgerEvent({
  required String commandId,
  required LedgerEventRecord record,
  required LedgerEventFacts facts,
  required ExchangeCalendar kr,
  required DateTime nowUtc,
}) {
  if (facts.integrityBroken) return const LedgerEventHeld();
  final TradeDate today = TradeDate(kstDateText(nowUtc));
  return record.voidsEventId != null
      ? _judgeVoid(commandId, record, facts, kr, today)
      : _judgeNew(commandId, record, facts, kr, today, nowUtc);
}

LedgerEventOutcome _judgeVoid(
  String commandId,
  LedgerEventRecord r,
  LedgerEventFacts f,
  ExchangeCalendar kr,
  TradeDate today,
) {
  if (r.symbol != null ||
      r.amountKrw != null ||
      r.taxWithheldKrw != null ||
      r.actionType != null ||
      r.ratioFrom != null ||
      r.ratioTo != null ||
      r.cashInLieuKrw != null) {
    return const LedgerEventRejected(
      LedgerEventRejectCodes.fieldsMismatch,
      LedgerEventTexts.fieldsMismatch,
    );
  }
  final StoredLedgerEvent? target = f.voidTarget;
  if (target == null || target.eventId != r.voidsEventId || target.reversed) {
    return const LedgerEventRejected(
      LedgerEventRejectCodes.voidTargetNotActive,
      LedgerEventTexts.voidTargetNotActive,
    );
  }
  final String eventId = ledgerEventIdOf(commandId);
  final List<LedgerEventCashRow> cash = <LedgerEventCashRow>[
    for (final LedgerEventCashRow o in f.voidTargetCash)
      LedgerEventCashRow(
        flowId: '$eventId-${o.kind.wire}',
        kind: o.kind,
        amount: -o.amount,
        tradeDate: _cashDate(o.tradeDate, kr, f.snapshotThrough),
        accountAlias: o.accountAlias,
      ),
  ];
  return LedgerEventAccepted(
    LedgerEventEntry(
      eventId: eventId,
      decisionId: ledgerEventDecisionIdOf(commandId),
      record: r,
      decisionKind: 'MANUAL',
      reasonCode: DecisionReasonCodes.ledgerEventVoid,
      reason: '${ledgerEventSummaryText(target)} 기록 무효(${target.eventId})',
      cash: cash,
      reversesEventId: target.eventId,
      recomputeFrom: _recomputeFrom(cash, today),
    ),
  );
}

LedgerEventOutcome _judgeNew(
  String commandId,
  LedgerEventRecord r,
  LedgerEventFacts f,
  ExchangeCalendar kr,
  TradeDate today,
  DateTime nowUtc,
) {
  LedgerEventRejected reject(String code, String reason) =>
      LedgerEventRejected(code, reason);
  if (r.kind == LedgerEventKind.corporateAction) {
    return reject(
      LedgerEventRejectCodes.corporateActionUnsupported,
      LedgerEventTexts.corporateActionUnsupported,
    );
  }
  final Decimal? amount = r.amountKrw;
  final Decimal? tax = r.taxWithheldKrw;
  final bool isDistribution = r.kind == LedgerEventKind.distribution;
  if (amount == null ||
      r.actionType != null ||
      r.ratioFrom != null ||
      r.ratioTo != null ||
      r.cashInLieuKrw != null ||
      (isDistribution && (r.symbol ?? '').trim().isEmpty) ||
      (r.kind == LedgerEventKind.withdrawal && r.symbol != null) ||
      (!isDistribution && tax != null) ||
      r.accountAlias.trim().isEmpty) {
    return reject(
      LedgerEventRejectCodes.fieldsMismatch,
      LedgerEventTexts.fieldsMismatch,
    );
  }
  final String? dateReason = _dateReasonOf(r.effectiveDate, f, kr, today);
  if (dateReason != null) {
    return reject(LedgerEventRejectCodes.dateInvalid, dateReason);
  }
  final String? amountReason = _amountReasonOf(amount, tax);
  if (amountReason != null) {
    return reject(LedgerEventRejectCodes.amountInvalid, amountReason);
  }
  if (!r.duplicateAck && _duplicated(r, f.recent, nowUtc)) {
    return const LedgerEventRejected(
      LedgerEventRejectCodes.duplicateSuspected,
      LedgerEventTexts.duplicateSuspected,
      retryCode: AdviceRetryCodes.duplicateAck,
      retryLabel: LedgerEventTexts.duplicateRetry,
    );
  }
  // 원장에서 빠지는 순액(분배금 = 세전 − 세금은 늘 0 이상이라 빠지지 않는다).
  final Decimal out = isDistribution ? Decimal.zero : amount;
  final Decimal? simCash = f.simCash;
  if (simCash != null && out > simCash) {
    return reject(
      LedgerEventRejectCodes.amountInvalid,
      LedgerEventTexts.overSimCash(_floorWon(simCash)),
    );
  }
  final String eventId = ledgerEventIdOf(commandId);
  final CashCloseTrail? closes = f.closes;
  final TradeDate cashDate =
      closes != null && r.kind == LedgerEventKind.withdrawal
      ? closes.withdrawalDate(r.effectiveDate, amount, kr)
      : _cashDate(r.effectiveDate, kr, f.snapshotThrough);
  LedgerEventCashRow row(CashFlowKind kind, Decimal signed) =>
      LedgerEventCashRow(
        flowId: '$eventId-${kind.wire}',
        kind: kind,
        amount: signed.toDouble(),
        tradeDate: cashDate,
        accountAlias: r.accountAlias,
      );
  final List<LedgerEventCashRow> cash = switch (r.kind) {
    LedgerEventKind.withdrawal => <LedgerEventCashRow>[
      row(CashFlowKind.withdrawal, -amount),
    ],
    LedgerEventKind.distribution => <LedgerEventCashRow>[
      row(CashFlowKind.distribution, amount),
      if (tax != null && tax > Decimal.zero)
        row(CashFlowKind.taxWithheld, -tax),
    ],
    LedgerEventKind.taxWithheld => <LedgerEventCashRow>[
      row(CashFlowKind.taxWithheld, -amount),
    ],
    LedgerEventKind.corporateAction => throw StateError('위에서 거부했다'),
  };
  final Decimal? estimated = f.estimatedCash;
  final Set<String>? known = f.knownSymbols;
  return LedgerEventAccepted(
    LedgerEventEntry(
      eventId: eventId,
      decisionId: ledgerEventDecisionIdOf(commandId),
      record: r,
      decisionKind: r.kind == LedgerEventKind.withdrawal
          ? 'WITHDRAWAL'
          : 'MANUAL',
      reasonCode: switch (r.kind) {
        LedgerEventKind.withdrawal => DecisionReasonCodes.ledgerEventWithdrawal,
        LedgerEventKind.distribution =>
          DecisionReasonCodes.ledgerEventDistribution,
        LedgerEventKind.taxWithheld =>
          DecisionReasonCodes.ledgerEventTaxWithheld,
        LedgerEventKind.corporateAction =>
          DecisionReasonCodes.ledgerEventCorporateAction,
      },
      reason: <String>[
        _summary(r.kind, amount, r.symbol),
        r.effectiveDate.yyyyMmDd,
        SelfReportTexts.account(r.accountAlias),
        if (tax != null) '원천징수 ${commaWonText(tax)}',
      ].join(' · '),
      cash: cash,
      recomputeFrom: _recomputeFrom(cash, today),
    ),
    drifting:
        // 나가는 돈이 있을 때만 견준다(추정이 이미 음수여도 들어온 돈을 틀렸다고 하지 않는다).
        (estimated != null && out > Decimal.zero && out > estimated) ||
        (isDistribution && known != null && !known.contains(r.symbol)),
  );
}

String? _dateReasonOf(
  TradeDate d,
  LedgerEventFacts f,
  ExchangeCalendar kr,
  TradeDate today,
) {
  if (d.yyyyMmDd.compareTo(today.yyyyMmDd) > 0) {
    return LedgerEventTexts.dateFuture;
  }
  final TradeDate? opened = f.openedOn;
  if (opened == null) return LedgerEventTexts.dateNotOpened;
  if (d.yyyyMmDd.compareTo(opened.yyyyMmDd) < 0) {
    return LedgerEventTexts.dateBeforeOpening(opened);
  }
  try {
    return kr.isSession(d) ? null : LedgerEventTexts.dateHoliday;
  } on StateError {
    return LedgerEventTexts.dateOutOfCalendar;
  }
}

String? _amountReasonOf(Decimal amount, Decimal? tax) {
  if (amount <= Decimal.zero || !amount.isInteger) {
    return LedgerEventTexts.amountNotPositive;
  }
  if (amount > kLedgerEventAmountExactMax) {
    return LedgerEventTexts.amountTooLarge;
  }
  if (tax == null) return null;
  if (tax < Decimal.zero || !tax.isInteger) return LedgerEventTexts.taxNegative;
  return tax > amount ? LedgerEventTexts.taxOverAmount : null;
}

bool _duplicated(
  LedgerEventRecord r,
  List<StoredLedgerEvent> recent,
  DateTime nowUtc,
) => recent.any(
  (StoredLedgerEvent e) =>
      !e.reversed &&
      e.kind == r.kind &&
      e.effectiveDate == r.effectiveDate &&
      e.amountKrw == r.amountKrw &&
      nowUtc.toUtc().difference(e.authoredAtUtc) < kLedgerEventDuplicateWindow,
);

TradeDate _cashDate(TradeDate d, ExchangeCalendar kr, TradeDate? through) =>
    through != null && d.yyyyMmDd.compareTo(through.yyyyMmDd) <= 0
    ? kr.nextSession(through)
    : d;

/// 지난 날(오늘 앞)의 현금이 바뀌었으면 그 첫 날.
TradeDate? _recomputeFrom(List<LedgerEventCashRow> cash, TradeDate today) {
  TradeDate? first;
  for (final LedgerEventCashRow c in cash) {
    if (first == null || c.tradeDate.yyyyMmDd.compareTo(first.yyyyMmDd) < 0) {
      first = c.tradeDate;
    }
  }
  return first != null && first.yyyyMmDd.compareTo(today.yyyyMmDd) < 0
      ? first
      : null;
}

Decimal _floorWon(Decimal v) => v <= Decimal.zero ? Decimal.zero : v.floor();

String _summary(LedgerEventKind kind, Decimal amount, String? symbolLabel) =>
    <String>[
      ledgerEventKindLabel(kind),
      ?symbolLabel,
      commaWonText(amount),
    ].join(' ');

/// 사건 한 줄 요약(«출금 500,000원» · 종목은 [ledgerEventRowOf] 의 둘째 줄).
String ledgerEventSummaryText(StoredLedgerEvent e) {
  final Decimal? a = e.amountKrw;
  return a == null ? ledgerEventKindLabel(e.kind) : _summary(e.kind, a, null);
}

/// 명령 봉투(접수증 재료).
class LedgerEventCommand {
  /// 만든다 — [requestedAt] = 기기 시계 UTC.
  const LedgerEventCommand({
    required this.commandId,
    required this.nonce,
    required this.issuedByDeviceId,
    required this.requestedAt,
    this.record,
  });

  /// 명령 id.
  final String commandId;

  /// 난수표.
  final String nonce;

  /// 기기.
  final String issuedByDeviceId;

  /// 요청 시각(UTC).
  final DateTime requestedAt;

  /// 와이어(원문이 틀려 못 만들었으면 null).
  final LedgerEventRecord? record;

  /// 만료.
  DateTime get expiresAt => requestedAt.add(kLedgerEventTtl);

  /// `command_inbox.payload_digest`.
  String get payloadDigest =>
      sha256.convert(utf8.encode(jsonEncode(record!.toJson()))).toString();

  /// 접수증.
  CommandReceipt receipt({
    required CommandState state,
    required String stateLabel,
    String? rejectCode,
    String? retryCode,
    String? retryLabel,
  }) => CommandReceipt(
    commandId: commandId,
    kind: CommandKind.ledgerEventRecord,
    state: state,
    stateLabel: stateLabel,
    requestedAt: requestedAt,
    expiresAt: expiresAt,
    nonce: nonce,
    issuedByDeviceId: issuedByDeviceId,
    rejectReasonCode: rejectCode,
    retryCode: retryCode,
    retryLabel: retryLabel,
  );
}

/// 최근 기록 한 줄([symbolLabels] = 종목 → 글자) — [locked] = 무효 버튼을 내지 않는다(막힘).
LedgerEventRow ledgerEventRowOf(
  StoredLedgerEvent e, {
  Map<String, String> symbolLabels = const <String, String>{},
  bool locked = false,
}) {
  final String summary = ledgerEventSummaryText(e);
  final Decimal? tax = e.taxWithheldKrw;
  final String? symbol = e.symbol;
  final bool canVoid = !e.reversed && !locked;
  return LedgerEventRow(
    eventId: e.eventId,
    kind: e.kind,
    summaryText: summary,
    detailText: <String>[
      e.effectiveDate.yyyyMmDd,
      SelfReportTexts.account(e.accountAlias),
      if (symbol != null) symbolLabels[symbol] ?? symbol,
      if (tax != null) '떼인 세금 ${commaWonText(tax)}',
    ].join(' · '),
    statusLabel: e.reversed ? LedgerEventTexts.voided : null,
    voidLabel: canVoid ? LedgerEventTexts.voidAction : null,
    voidConfirmText: canVoid ? LedgerEventTexts.voidConfirm(summary) : null,
  );
}

/// 폼 날짜 선택지 — 오늘부터 뒤로 KR 거래일 [kLedgerEventDateChoices] 개 · [openedOn] 앞은 없다 · 달력 밖 = 거기서 멈춘다.
List<TradeDateOption> ledgerEventDateOptions({
  required ExchangeCalendar kr,
  required TradeDate openedOn,
  required DateTime nowUtc,
}) {
  final List<TradeDateOption> out = <TradeDateOption>[];
  DateTime day = DateTime.parse('${kstDateText(nowUtc)}T00:00:00Z');
  while (out.length < kLedgerEventDateChoices) {
    final TradeDate d = TradeDate(day.toIso8601String().substring(0, 10));
    if (d.yyyyMmDd.compareTo(openedOn.yyyyMmDd) < 0) break;
    final bool session;
    try {
      session = kr.isSession(d);
    } on StateError {
      break;
    }
    if (session) out.add(TradeDateOption(date: d, label: _dateLabel(day)));
    day = day.subtract(const Duration(days: 1));
  }
  return out;
}

const List<String> _weekdays = <String>['월', '화', '수', '목', '금', '토', '일'];

String _dateLabel(DateTime d) =>
    '${d.month}월 ${d.day}일(${_weekdays[d.weekday - 1]})';

/// `L-4` 화면 한 벌.
LedgerEventFormVm ledgerEventFormVmOf({
  required List<String> accounts,
  required List<SymbolOption> symbols,
  required TradeDate? openedOn,
  required ExchangeCalendar kr,
  required DateTime nowUtc,
  required List<StoredLedgerEvent> events,
}) {
  final List<TradeDateOption> dates = openedOn == null
      ? const <TradeDateOption>[]
      : ledgerEventDateOptions(kr: kr, openedOn: openedOn, nowUtc: nowUtc);
  final String? blocked = accounts.isEmpty
      ? LedgerEventTexts.blockedNoAccounts
      : openedOn == null
      ? LedgerEventTexts.blockedNotOpened
      : dates.isEmpty
      ? LedgerEventTexts.blockedNoDates
      : null;
  final Map<String, String> labels = <String, String>{
    for (final SymbolOption s in symbols) s.symbol: s.label,
  };
  final List<StoredLedgerEvent> sorted = events.toList()
    ..sort((StoredLedgerEvent a, StoredLedgerEvent b) {
      final int t = b.authoredAtUtc.compareTo(a.authoredAtUtc);
      return t != 0 ? t : b.eventId.compareTo(a.eventId);
    });
  final List<LedgerEventRow> recent = <LedgerEventRow>[
    for (final StoredLedgerEvent e in sorted.take(kLedgerEventRecentLimit))
      ledgerEventRowOf(e, symbolLabels: labels, locked: blocked != null),
  ];
  final String today = kstDateText(nowUtc);
  return LedgerEventFormVm(
    titleText: LedgerEventTexts.title,
    noticeText: LedgerEventTexts.notice,
    kinds: kLedgerEventKindOptions,
    accounts: <AccountOption>[
      for (final String a in accounts)
        AccountOption(alias: a, label: SelfReportTexts.account(a)),
    ],
    symbols: symbols,
    dates: dates,
    dateHintText: LedgerEventTexts.dateHint,
    submitLabel: LedgerEventTexts.submit,
    recentTitle: LedgerEventTexts.recentTitle,
    recent: recent,
    recentEmptyLabel: recent.isEmpty ? LedgerEventTexts.recentEmpty : null,
    blockedText: blocked,
    asOf: AsOf(
      observedAt: nowUtc.toUtc(),
      tradeDate: TradeDate(today),
      source: AsOfSource.localSqlite,
      staleAfter: kReconStaleAfter,
      label: LedgerEventTexts.asOf(today),
    ),
  );
}
