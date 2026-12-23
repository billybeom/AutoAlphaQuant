// 🆕 R280 — `M5-13` 원장 실사 «해소» 게이트 엔진 몫(01 §8 미결 226 · 계약 v1.37 §46 K318~K322 · 06 M5-13 · X7-3 · B18 · B22 ·
// 설계 13 §8 R237 · R240 · R278 · R280).
//
// 🔴 해제 경로 = 실사 0오차 통과 하나(06 M5-13) — 수동 해제 0 · 버림 0(«명령은 사실을 잃지 않는다» 01 §10-8).
// 🔴 `CANON_SELF_REPORT` 차이 = 관측 · 정정 마법사 대상 아님(K320) — 같은 달 다시 실사 없음(미결 260) · 그 계좌의 다음 실사에서 맞으면
//    닫힌다(경로 글자 «다음 실사로 해소» · 행 조치 «실사 결과 보기» = 그 달 · 그 계좌 `L-3` — `ledgerDiffRowOf` · v1.43 K389).
// 🔴 두 카운터(K321 ② ③ · X7-3):
//    · 미처리 갭 = 미이행 · 미기록으로 닫힌(만료) 안내 가운데 아직 0오차 실사로 덮이지 않은 가장 이른 것의 마감 뒤 경과 거래일 ·
//      그날 열린 안내가 0건인 거래일은 세지 않는다(경보 피로 규칙) · 덮임 = 그 안내 계좌(계좌 없음 · 🔴 R392 대응에서 빠짐 = 대응 계좌 전부)의 0오차 실사
//      기준일 ≥ 마감(그 실사가 마감 뒤 원장 상태를 대조했다) · 리셋 = 0오차 실사 통과만.
//    · 실사 갭 = 계좌별 마지막 실사 기준일 뒤 달력일(R240 그대로 · 리셋 = 실사 1회 — 차이 있어도) · 표시 = 가장 큰 계좌 한 줄.
//    · 오늘 = 신뢰 시각(모르면 세지 않는다 — 기기 시계로 대신하지 않는다) · 투자 안내 모드에서만 두 줄 · 그 밖 0줄.
// 🔴 플래그 `ADVICE_LEDGER_UNVERIFIED`(K321 ① ④):
//    · 발동 = 신뢰 등급이 `UNVERIFIABLE` 로 내려갈 때(미처리 갭 ≥ 강등 문턱) — 🔴 문턱 = 01 §8 미결 118 ⓐ 발주자 수치 대기 →
//      값이 없으면 발동 0(엔진 기본값 · 상수 0 — 새 수치를 짓지 않는다).
//    · 해제 = 발동한 날(한국 날) 이후 기준일의 실사가 대응 계좌 전부에서 0오차 — 실사를 적는 그 트랜잭션에서 내린다(ds `record`) ·
//      🔴 R291 — 그 계좌의 마지막 실사가 0오차이고 열린 자가 보고 차이가 없을 때만 센다(0오차 뒤의 차이를 무시하지 않는다) ·
//      🔴 R302 — 그 0오차 실사를 **발동 뒤에** 냈을 때만 센다(같은 날 기준일을 발동 앞에 낸 실사 = 세지 않는다 · 미결 268) ·
//      🔴 R392 — 대응에서 빠진 계좌라도 열린 자가 보고 차이가 남아 있으면 풀지 않는다(미결 282) · 그 계좌의 `L-3` 는 차이가 남은 동안 연다.
// 🔴 보관 명령(B18 · K319) 검토 = 일괄 확정 하나 — `review_id` = 지금 보관 묶음 스냅숏(접수 차례 명령 id 의 지문) ·
//    확정 = 그 묶음의 `HELD_FOR_INTEGRITY` 전부 → `RECEIVED`(상태 기계 무변경) · 그 뒤 = 보통 소비 규칙.
//    🔴 지금은 막아 둔다 — 묶음 전부를 다시 처리할 수 있을 때만(계약 v1.43 K382 · 원문 = 기기 로컬 내구 큐 ⓐ) · 운영 앱이 큐를 잇고
//    판정을 세우기 전(01 §8 미결 267) = 늘 «확인되지 않음»(쓰기 0).

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:domain_contracts/domain_contracts.dart';

import '../calendar/exchange_calendar.dart';
import 'ledger_views.dart'
    show StoredLedgerDiff, kstDateText, kstMinuteText, ledgerDiffRowOf;
import 'self_report.dart'
    show
        SelfReportTexts,
        kSelfReportStaleAfter,
        selfReportAccountOfDelta,
        selfReportAsOfOf,
        selfReportLaterMonthOf,
        selfReportLeftoverAccountsOf,
        selfReportLinkOf;

/// 해소 게이트 글자표(표본 `m5/self_audit_resolve_*` · `m5/held_review_results` 문장 꼴 — «(합성)» 없이).
abstract final class SelfAuditResolveTexts {
  /// 머리 — 플래그 섬.
  static const String headlineFlag = '새로 사라는 안내가 멈춰 있습니다. 잔고 점검이 필요합니다.';

  /// 머리 — 보관 명령 · 무결성 점검 중.
  static String headlineHeldBlocked(int n) => '보관된 요청 $n건: 장부 점검 중';

  /// 머리 — 보관 명령 · 확정 기다림.
  static String headlineHeld(int n) => '보관된 요청 $n건: 확정을 기다립니다';

  /// 머리 — 열린 자가 보고 차이.
  static String headlineDiffs(int n) => '직접 보고한 잔고 차이 $n건 · 다음 점검에서 맞으면 해결됩니다';

  /// 머리 — 해소할 것 없음.
  static const String headlineClear = '잔고 점검으로 해결할 문제가 없습니다';

  /// 플래그 줄 — «09-01부터».
  static String flagLine(String mmDd) =>
      '$mmDd부터 장부가 확인되지 않은 상태입니다. 매도와 방어 자산 안내는 그대로 보냅니다.';

  /// 플래그 줄 — 없음.
  static const String flagNone = '장부가 확인되지 않았다는 표시가 없습니다';

  /// 해제 규칙(수동 해제 0).
  static const String releaseRule =
      '연결된 계좌를 모두 점검해 차이가 0이면 자동으로 풀립니다. 직접 풀 수는 없습니다.';

  /// 🆕 R392 해제 규칙 — 대응에서 빠진 계좌에 열린 차이가 남음(그 계좌를 이름으로 — «대응 계좌»만 적으면 다 마쳤는데 왜 안 풀리는지 모른다).
  static String releaseRuleLeftover(List<String> aliases) =>
      '연결된 계좌를 모두 점검해 차이가 0이고, 연결에서 빠진 '
      '${aliases.map(SelfReportTexts.account).join(' · ')}의 남은 차이도 '
      '점검으로 해결되어야 자동으로 풀립니다. 직접 풀 수는 없습니다.';

  /// 미처리 갭.
  static String unprocessedGap(int n) => n == 0
      ? '기록하지 않은 안내: 0거래일'
      : '기록하지 않은 안내: 기록 없이 끝난 안내부터 $n거래일(안내가 없던 날은 빼고 셉니다)';

  /// 미처리 갭 — 신뢰 시각 · 달력 모름.
  static const String unprocessedUnknown =
      '기록하지 않은 안내: 정확한 시각이나 거래일 달력을 확인하지 못해 세지 않았습니다';

  /// 실사 갭 — 가장 큰 계좌.
  static String auditGap(String alias, int days) =>
      '잔고 점검 간격: ${SelfReportTexts.account(alias)} 마지막 잔고 점검 뒤 $days일';

  /// 실사 갭 — 기록 0.
  static const String auditGapNone = '잔고 점검 간격: 아직 잔고 점검 기록이 없습니다';

  /// 실사 갭 — 신뢰 시각 모름.
  static const String auditGapUnknown = '잔고 점검 간격: 정확한 시각을 확인하지 못해 세지 않았습니다';

  /// 열린 차이 없음.
  static const String diffsEmpty = '해결되지 않은 잔고 차이가 없습니다';

  /// 실사 링크 «연금저축 계좌 실사 하기».
  static String auditLink(String alias) =>
      '${SelfReportTexts.account(alias)} 잔고 점검 하기';

  /// 보관 명령 없음.
  static const String heldEmpty = '보관된 요청이 없습니다';

  /// 확정 막힘(무결성 점검 중).
  static const String heldBlocked = '장부 점검이 끝나야 확정할 수 있습니다';

  /// 확정 버튼.
  static String confirm(int n) => '보관된 요청 $n건 확정';

  /// 보관 행 상태 글자(`CommandState` 짝).
  static const String heldState = '보관: 장부 점검 뒤 확정';

  /// 보관 행 접수 시각 «2026-09-02 10:14 접수».
  static String receivedAt(String kstMinute) => '$kstMinute 접수';

  /// 보관 행 요약 — 수신함은 원문을 남기지 않는다(지문만 · 🔴 «초안에 있다» · «처리된다» 를 지어내지 않는다).
  static const String heldSummary = '요청의 원래 내용은 장부에 없고, 접수했다는 기록만 남아 있습니다';

  /// 확정 막힘 — 다시 처리할 수 있는지 확인되지 않은 명령이 있다(계약 v1.43 K382 · K386 · 표본 `self_audit_resolve_held_not_replayable`).
  static const String heldNotReady =
      '다시 처리할 수 있는지 확인되지 않은 명령이 있어 확정할 수 없습니다. 보관된 요청은 그대로 남습니다.';

  /// 결과 — 같은 까닭(표본 `held_review_results` 다섯째 행).
  static const String notReplayable =
      '다시 처리할 수 있는지 확인되지 않은 명령이 있어 확정하지 않았습니다. 보관된 요청은 그대로 남습니다.';

  /// 결과 — 생체 확인을 하지 못함.
  static const String biometricUnavailable =
      '생체 인증을 하지 못해 확정하지 않았습니다. 보관된 요청은 그대로 남습니다.';

  /// 머리 — 보관 명령 · 확정 막힘.
  static String headlineHeldNotReady(int n) => '보관된 요청 $n건: 아직 확정할 수 없습니다';

  /// 확정 뒤 수신함 상태 글자(`RECEIVED`).
  static String confirmedState(String kstMinute) =>
      '접수됨: $kstMinute 보관 확정 · 같은 요청이 다시 들어오면 처리합니다';

  /// 결과 — 확정.
  static String confirmed(int n) =>
      '보관된 요청 $n건을 접수로 되돌렸습니다. 같은 요청이 다시 들어와야 처리됩니다.';

  /// 결과 — 그 사이 묶음이 바뀜.
  static const String stale = '그사이 보관된 요청이 바뀌었습니다. 화면을 다시 열고 확정하세요.';

  /// 결과 — 인자 꼴.
  static const String argsInvalid =
      '확정 요청의 형식이 맞지 않습니다. 화면의 확정 버튼으로만 할 수 있습니다.';

  /// 플래그 `trading_block.reason`(발동 까닭 — 원장 글자).
  static String raiseReason(int gap, int threshold) =>
      '안내를 기록하지 않은 지 $gap거래일 · $threshold거래일부터 신뢰 등급이 내려갑니다';

  /// 명령 종류 글자(모르는 종류 = 일반 글자).
  static String kindLabel(String kindWire) {
    for (final CommandKind k in CommandKind.values) {
      if (k.wire == kindWire) {
        return switch (k) {
          CommandKind.killSwitchActivate => '킬스위치 발동',
          CommandKind.journalDraft => '사전 일지 기록',
          CommandKind.blindReviewScore => '사후 리뷰 점수',
          CommandKind.disclosureView => '공시 열람 기록',
          CommandKind.depositRegister => '실입금 등록',
          CommandKind.manualFillRecord => '체결 직접 기록',
          CommandKind.manualFillAmend => '직접 기록한 체결 정정',
          CommandKind.manualFillVoid => '직접 기록한 체결 무효',
          CommandKind.adviceSkip => '안내 미이행 기록',
          CommandKind.selfReportBalance => '정기 잔고 점검 제출',
          CommandKind.alertAck => '알림 확인',
          CommandKind.killChecklistConfirm => '킬스위치 점검 확인',
          CommandKind.ledgerEventRecord => '장부 사건 기록',
          CommandKind.adviceDeferConfirm => '만료 확인 미루기',
        };
      }
    }
    return '기록 요청';
  }
}

/// 만료(미이행 · 미기록)로 닫힌 안내 한 건 — 미처리 갭 원천(원장 `advice`).
class LapsedAdvice {
  /// 만든다.
  const LapsedAdvice({required this.deadline, this.accountAlias});

  /// 마감(`valid_until_date` · 거래일).
  final TradeDate deadline;

  /// 계좌(없음 = 대응 계좌 전부가 덮어야 한다).
  final String? accountAlias;
}

/// 안내가 열린 창(발행일 ~ 마감) — «그날 열린 안내» 판정 원천.
class AdviceWindow {
  /// 만든다.
  const AdviceWindow({required this.from, required this.until});

  /// 발행 거래일.
  final TradeDate from;

  /// 마감.
  final TradeDate until;
}

bool _covers(TradeDate? zero, TradeDate need) =>
    zero != null && zero.yyyyMmDd.compareTo(need.yyyyMmDd) >= 0;

String _nextDay(String yyyyMmDd) =>
    DateTime.parse('${yyyyMmDd}T00:00:00Z')
        .add(const Duration(days: 1))
        .toIso8601String()
        .substring(0, 10);

/// 🔴 미처리 갭(거래일 · K321 ②) — [latestZeroError] = 계좌 → 가장 늦은 0오차 실사 기준일 · [accounts] = 대응 계좌 차례 ·
/// [today] = 신뢰 시각의 한국 날. 덮이지 않은 만료 안내 없음 = 0 · 달력 밖 = null(세지 않는다). 덮임 = 그 계좌의 0오차 실사 · 계좌를
/// 모르거나 🔴 R392 대응에서 빠진 계좌(실사가 더 열리지 않는다 — 미결 282)면 대응 계좌 전부의 0오차 실사.
int? selfAuditUnprocessedGapOf({
  required List<LapsedAdvice> lapsed,
  required List<AdviceWindow> windows,
  required Map<String, TradeDate> latestZeroError,
  required List<String> accounts,
  required TradeDate today,
  required ExchangeCalendar kr,
}) {
  String? start;
  for (final LapsedAdvice a in lapsed) {
    final String? alias = a.accountAlias;
    final bool covered =
        _covers(latestZeroError[alias], a.deadline) ||
        (accounts.isNotEmpty &&
            accounts.every(
              (String x) => _covers(latestZeroError[x], a.deadline),
            ));
    if (covered) continue;
    if (start == null || a.deadline.yyyyMmDd.compareTo(start) < 0) {
      start = a.deadline.yyyyMmDd;
    }
  }
  if (start == null) return 0;
  int n = 0;
  try {
    for (
      String d = _nextDay(start);
      d.compareTo(today.yyyyMmDd) <= 0;
      d = _nextDay(d)
    ) {
      if (!kr.isSession(TradeDate(d))) continue;
      final bool open = windows.any(
        (AdviceWindow w) =>
            w.from.yyyyMmDd.compareTo(d) <= 0 &&
            d.compareTo(w.until.yyyyMmDd) <= 0,
      );
      if (open) n++;
    }
  } on StateError {
    return null;
  }
  return n;
}

/// 실사 갭 한 줄의 원천(가장 큰 계좌).
class SelfAuditGap {
  /// 만든다.
  const SelfAuditGap(this.accountAlias, this.days);

  /// 계좌.
  final String accountAlias;

  /// 마지막 실사 기준일 뒤 달력일.
  final int days;
}

/// 🔴 실사 갭(K321 ③ · R240 그대로) — 기록 있는 계좌 가운데 가장 큰 · 같으면 계좌 차례 앞 · 기록 0 = null.
SelfAuditGap? selfAuditGapOf({
  required List<String> accounts,
  required Map<String, TradeDate> lastVerified,
  required TradeDate today,
}) {
  SelfAuditGap? best;
  for (final String a in accounts) {
    final TradeDate? last = lastVerified[a];
    if (last == null) continue;
    final int days = DateTime.parse('${today.yyyyMmDd}T00:00:00Z')
        .difference(DateTime.parse('${last.yyyyMmDd}T00:00:00Z'))
        .inDays;
    if (best == null || days > best.days) best = SelfAuditGap(a, days);
  }
  return best;
}

/// 🔴 카운터 두 줄(K318 · K321) — 투자 안내 아님 = 0줄 · 신뢰 시각 모름 = 세지 않았다는 두 줄 · 차례 = 미처리 갭 → 실사 갭.
/// [unprocessed] null = 달력 밖(세지 않음).
List<String> selfAuditCounterLinesOf({
  required OperatingMode? operatingMode,
  required bool trustedKnown,
  required int? unprocessed,
  required SelfAuditGap? auditGap,
}) {
  if (operatingMode != OperatingMode.advisory) return const <String>[];
  if (!trustedKnown) {
    return const <String>[
      SelfAuditResolveTexts.unprocessedUnknown,
      SelfAuditResolveTexts.auditGapUnknown,
    ];
  }
  return <String>[
    unprocessed == null
        ? SelfAuditResolveTexts.unprocessedUnknown
        : SelfAuditResolveTexts.unprocessedGap(unprocessed),
    auditGap == null
        ? SelfAuditResolveTexts.auditGapNone
        : SelfAuditResolveTexts.auditGap(auditGap.accountAlias, auditGap.days),
  ];
}

/// 🔴 플래그 발동(K321 ①) — 투자 안내 ∧ 문턱 값 있음 ∧ 미처리 갭 ≥ 문턱. 🔴 [thresholdTradingDays] = 01 §8 미결 118 ⓐ 발주자 수치
/// 대기 → 지금 부르는 쪽 = null(발동 0 · 엔진 기본값 없음) · 0 이하 = [ArgumentError](설정 꼴 틀림을 조용히 넘기지 않는다).
bool adviceLedgerUnverifiedRaiseOf({
  required OperatingMode? operatingMode,
  required int? unprocessedGap,
  required int? thresholdTradingDays,
}) {
  final int? t = thresholdTradingDays;
  if (t != null && t <= 0) {
    throw ArgumentError.value(t, 'thresholdTradingDays', '1 이상이어야');
  }
  return operatingMode == OperatingMode.advisory &&
      t != null &&
      unprocessedGap != null &&
      unprocessedGap >= t;
}

/// 🆕 R291 — 열린(`OPEN`) 자가 보고 차이가 남은 계좌(`CANON_SELF_REPORT` · 축 무관 · 다른 쌍 · 닫힌 행 = 빠짐).
Set<String> selfAuditOpenDiffAccountsOf(Iterable<StoredLedgerDiff> diffs) =>
    <String>{
      for (final StoredLedgerDiff d in diffs)
        if (d.pair == LedgerPair.canonSelfReport && d.status == DiffStatus.open)
          if (selfReportAccountOfDelta(d.delta) case final String a) a,
    };

/// 플래그가 발동한 한국 날(기준일과 견주는 날).
TradeDate _flagDay(DateTime flagSetAtUtc) =>
    TradeDate(kstDateText(flagSetAtUtc));

/// 🔴 그 계좌가 해제에 세이나(R291 · R302 · K321 ④) — 넷 다: 발동한 날(한국 날) 이후 기준일의 0오차 실사가 있다 · 🔴 R302 그 실사를 낸
/// 시각([zeroErrorFiledAtUtc])이 발동 시각**보다 뒤**다(같은 날 기준일을 발동 앞에 · 같은 시각에 냈으면 세지 않는다 · 낸 시각 모름 =
/// 세지 않는다) · 그것이 그 계좌의 **마지막** 실사다(그 뒤 실사가 차이를 남겼으면 세지 않는다 — 차이 행이 다른 길로 닫혔어도) · 열린 자가
/// 보고 차이가 없다(대조하지 않은 현금 차이 · 늦게 낸 옛 달의 차이 포함).
bool _releaseReady(
  String account, {
  required DateTime flagSetAtUtc,
  required Map<String, TradeDate> latestZeroError,
  required Map<String, DateTime> zeroErrorFiledAtUtc,
  required Map<String, TradeDate> lastVerified,
  required Set<String> openDiffAccounts,
}) {
  final TradeDate? zero = latestZeroError[account];
  final DateTime? filed = zeroErrorFiledAtUtc[account];
  return _covers(zero, _flagDay(flagSetAtUtc)) &&
      filed != null &&
      filed.isAfter(flagSetAtUtc) &&
      zero == lastVerified[account] &&
      !openDiffAccounts.contains(account);
}

/// 🔴 플래그 해제(K321 ④) — 대응 계좌 전부가 발동한 날([flagSetAtUtc] 의 한국 날) 이후 기준일의 0오차 실사를 가졌다 · 대응 계좌 0 =
/// 풀지 않는다(실사로 풀 길이 없으면 사람 해제도 없다 — 계좌 대응이 먼저) · 🔴 R291 — 마지막 실사([lastVerified])가 0오차가 아니거나
/// 열린 자가 보고 차이([openDiffAccounts])가 남은 계좌는 세지 않는다 · 🔴 R302 — 그 0오차 실사를 낸 시각([zeroErrorFiledAtUtc] ·
/// [latestZeroError] 와 같은 실사)이 발동 시각 뒤가 아니면 세지 않는다 · 🔴 R392 — 대응에서 빠진 계좌의 열린 차이가 남아 있으면 풀지
/// 않는다(대응을 바꾸는 것이 해제가 되지 않는다 · 미결 282).
bool adviceLedgerUnverifiedReleaseOf({
  required DateTime flagSetAtUtc,
  required List<String> accounts,
  required Map<String, TradeDate> latestZeroError,
  required Map<String, DateTime> zeroErrorFiledAtUtc,
  required Map<String, TradeDate> lastVerified,
  required Set<String> openDiffAccounts,
}) =>
    accounts.isNotEmpty &&
    accounts.every(
      (String a) => _releaseReady(
        a,
        flagSetAtUtc: flagSetAtUtc,
        latestZeroError: latestZeroError,
        zeroErrorFiledAtUtc: zeroErrorFiledAtUtc,
        lastVerified: lastVerified,
        openDiffAccounts: openDiffAccounts,
      ),
    ) &&
    selfReportLeftoverAccountsOf(
      accounts: accounts,
      openDiffAccounts: openDiffAccounts,
    ).isEmpty;

String _monthAfter(String yyyyMm) {
  final int y = int.parse(yyyyMm.substring(0, 4));
  final int m = int.parse(yyyyMm.substring(5, 7));
  final DateTime n = DateTime.utc(y, m + 1);
  return '${n.year.toString().padLeft(4, '0')}-${n.month.toString().padLeft(2, '0')}';
}

/// 해제에 필요한 실사의 달 = 기준일(그 달 마지막 KR 세션)이 발동한 날 이후인 첫 달(달력 밖 = null).
String? selfAuditReleaseMonthOf(TradeDate flagSetDay, ExchangeCalendar kr) {
  String m = flagSetDay.yyyyMmDd.substring(0, 7);
  for (int i = 0; i < 3; i++) {
    final TradeDate? asOf = selfReportAsOfOf(m, kr);
    if (asOf != null && _covers(asOf, flagSetDay)) return m;
    m = _monthAfter(m);
  }
  return null;
}

/// 🔴 0오차 실사가 아직 필요한 계좌 링크(K318 `auditLinks`) — 플래그가 서 있을 때만 · 대응 계좌 차례 · 해제에 세이지 않는 계좌
/// (발동 뒤 기준일 0오차가 없다 · 🔴 R291 마지막 실사가 차이 · 열린 차이가 남음 · 🔴 R302 발동 앞에 낸 실사 — 해제 판정과 같은 한 셈) ·
/// 목적지 = 해제에 필요한 달의 그 계좌 `L-3` — 🔴 그 달을 이미 실사했으면([lastVerified]) 그 뒤 첫 달(같은 달 다시 실사 = 없다 —
/// 결과만 열리는 막다른 길로 보내지 않는다) · 🔴 R317 — 그 달이 지나 더 늦은 달을 낼 수 있으면([trustedNowUtc]) 지금 낼 수 있는 달(지난
/// 달 `L-3` 는 열리지 않는다 · 미결 280 · 더 늦은 기준일도 해제에 센다) · 신뢰 시각 모름 = 해제에 필요한 첫 달 그대로 · 🔴 R392 — 대응에서
/// 빠졌지만 열린 차이가 남은 계좌 = 대응 계좌 뒤에 · 플래그가 없어도(실사 표식 · 알림은 대응 계좌만 보므로 이 링크가 닫는 길이다).
List<LinkAction> selfAuditLinksOf({
  required DateTime? flagSetAtUtc,
  required List<String> accounts,
  required Map<String, TradeDate> latestZeroError,
  required Map<String, DateTime> zeroErrorFiledAtUtc,
  required Map<String, TradeDate> lastVerified,
  required Set<String> openDiffAccounts,
  required DateTime? trustedNowUtc,
  required ExchangeCalendar kr,
}) {
  final DateTime? at = flagSetAtUtc;
  final TradeDate? f = at == null ? null : _flagDay(at);
  final List<LinkAction> out = <LinkAction>[];
  for (final String a in <String>[
    if (at != null)
      for (final String x in accounts)
        if (!_releaseReady(
          x,
          flagSetAtUtc: at,
          latestZeroError: latestZeroError,
          zeroErrorFiledAtUtc: zeroErrorFiledAtUtc,
          lastVerified: lastVerified,
          openDiffAccounts: openDiffAccounts,
        ))
          x,
    ...selfReportLeftoverAccountsOf(
      accounts: accounts,
      openDiffAccounts: openDiffAccounts,
    ),
  ]) {
    final TradeDate? last = lastVerified[a];
    final TradeDate? need = last != null && (f == null || _covers(last, f))
        ? TradeDate(_nextDay(last.yyyyMmDd))
        : f;
    // 차이 행만 있고 실사 줄이 없는 계좌(한 트랜잭션이라 생기지 않는다) — 달을 지어내지 않는다.
    if (need == null) continue;
    final String? first = selfAuditReleaseMonthOf(need, kr);
    if (first == null) continue;
    final String month =
        selfReportLaterMonthOf(first, trustedNowUtc: trustedNowUtc, kr: kr) ??
        first;
    final String? link = selfReportLinkOf(month, a);
    if (link == null) continue;
    out.add(
      LinkAction(label: SelfAuditResolveTexts.auditLink(a), deepLink: link),
    );
  }
  return out;
}

/// 수신함의 보관 명령 한 행(`command_inbox` · `HELD_FOR_INTEGRITY`).
class StoredHeldCommand {
  /// 만든다.
  const StoredHeldCommand({
    required this.commandId,
    required this.kind,
    required this.ingestedAtUtc,
  });

  /// 명령 id.
  final String commandId;

  /// 종류(와이어).
  final String kind;

  /// 접수 시각(UTC).
  final DateTime ingestedAtUtc;
}

/// 보관 명령 차례(접수 시각 → 명령 id).
List<StoredHeldCommand> heldCommandsInOrder(List<StoredHeldCommand> held) =>
    <StoredHeldCommand>[...held]
      ..sort((StoredHeldCommand a, StoredHeldCommand b) {
        final int t = a.ingestedAtUtc.compareTo(b.ingestedAtUtc);
        return t != 0 ? t : a.commandId.compareTo(b.commandId);
      });

/// 🔴 보관 묶음 스냅숏 id(K319 `review_id`) = 접수 차례 명령 id 목록의 SHA-256 앞 12자 · 빈 묶음 = null(확정할 것 없음).
String? heldReviewIdOf(List<StoredHeldCommand> held) {
  if (held.isEmpty) return null;
  final List<String> ids = <String>[
    for (final StoredHeldCommand c in heldCommandsInOrder(held)) c.commandId,
  ];
  return 'hr_${sha256.convert(utf8.encode(jsonEncode(ids))).toString().substring(0, 12)}';
}

/// `review_id` 꼴(엔진이 지은 것만 — 열거형 밖 자유 서술 거부 · 06 M5-13 검증 게이트).
final RegExp _reviewId = RegExp(r'^hr_[0-9a-f]{12}$');

/// 보관 명령 → 화면 행(엔진 글자 · `commandId` 화면 미참조).
HeldCommandRow heldCommandRowOf(StoredHeldCommand c) => HeldCommandRow(
  commandId: c.commandId,
  kindLabel: SelfAuditResolveTexts.kindLabel(c.kind),
  summaryText: SelfAuditResolveTexts.heldSummary,
  receivedAtText: SelfAuditResolveTexts.receivedAt(
    kstMinuteText(c.ingestedAtUtc),
  ),
  stateLabel: SelfAuditResolveTexts.heldState,
);

/// 🔴 일괄 확정 거부 판정(K319) — 차례 = 인자 꼴(키 = {`review_id`} · 엔진 꼴) → 무결성 점검 중 → 묶음이 그 사이 바뀜(빈 묶음
/// 포함) · null = 확정한다. 신뢰 시각 비의존(RECON 해제 선례).
String? heldReviewRejectOf({
  required Map<String, String> args,
  required bool integrityActive,
  required String? currentReviewId,
}) {
  final String? id = args['review_id'];
  if (args.length != 1 || id == null || !_reviewId.hasMatch(id)) {
    return HeldReviewResultCodes.argsInvalid;
  }
  if (integrityActive) return HeldReviewResultCodes.integrityActive;
  if (currentReviewId == null || currentReviewId != id) {
    return HeldReviewResultCodes.stale;
  }
  return null;
}

/// 🔴 일괄 확정 결과(표본 `m5/held_review_results` 꼴) — [code] null = 확정([confirmed] = 옮긴 건수) · `STALE` = 다시 가능.
SafetyActionResult heldReviewResultOf({
  required String actionRunId,
  required String? code,
  int confirmed = 0,
}) {
  SafetyActionResult r(UiLevel level, String headline, {bool retry = false}) =>
      SafetyActionResult(
        actionRunId: actionRunId,
        id: SafetyActionId.heldCommandsConfirm,
        level: level,
        headline: headline,
        reasonCode: code,
        retryable: retry,
      );
  return switch (code) {
    null => r(UiLevel.ok, SelfAuditResolveTexts.confirmed(confirmed)),
    HeldReviewResultCodes.stale => r(
      UiLevel.watch,
      SelfAuditResolveTexts.stale,
      retry: true,
    ),
    HeldReviewResultCodes.integrityActive => r(
      UiLevel.blocked,
      SelfAuditResolveTexts.heldBlocked,
    ),
    HeldReviewResultCodes.argsInvalid => r(
      UiLevel.blocked,
      SelfAuditResolveTexts.argsInvalid,
    ),
    HeldReviewResultCodes.notReplayable => r(
      UiLevel.blocked,
      SelfAuditResolveTexts.notReplayable,
    ),
    SettingsResultCodes.biometricUnavailable => r(
      UiLevel.blocked,
      SelfAuditResolveTexts.biometricUnavailable,
    ),
    _ => throw ArgumentError.value(code, 'code', '보관 확정 사유가 아니다'),
  };
}

int _axisRank(LedgerAxis a) => LedgerAxis.values.indexOf(a);

/// 🔴 `M5-13` VM(K318 · 불변식 C-70 ②) — [flagSetAtUtc] = `ADVICE_LEDGER_UNVERIFIED` 가 서 있으면 선 시각(아니면 null) ·
/// [openDiffs] = 열린 `CANON_SELF_REPORT` 차이(다른 쌍 · 닫힌 행은 빠진다) · [held] = 보관 명령 · [integrityActive] =
/// `LEDGER_INTEGRITY` 서 있음 · 🆕 R392 [leftoverAccounts] = 대응에서 빠졌지만 열린 차이가 남은 계좌(`selfReportLeftoverAccountsOf` —
/// 해제 규칙 문장이 이름으로 말한다) · [confirmReady] = 묶음 전부를 다시 처리할 수 있나(K382 · 🔴 지금 조립 = 거짓 — 확정 0 · 막힘 문장 ·
/// 01 §8 미결 267) · [nowUtc] = 관측. 머리 차례 = 플래그 → 보관 → 차이 → 없음.
SelfAuditResolveVm selfAuditResolveVmOf({
  required DateTime? flagSetAtUtc,
  required List<String> counterLines,
  required List<StoredLedgerDiff> openDiffs,
  required List<String> leftoverAccounts,
  required List<LinkAction> auditLinks,
  required List<StoredHeldCommand> held,
  required bool integrityActive,
  required bool confirmReady,
  required DateTime nowUtc,
}) {
  final List<StoredLedgerDiff> diffs =
      <StoredLedgerDiff>[
        for (final StoredLedgerDiff d in openDiffs)
          if (d.pair == LedgerPair.canonSelfReport &&
              d.status == DiffStatus.open)
            d,
      ]..sort((StoredLedgerDiff a, StoredLedgerDiff b) {
        final int t = a.authoredDate.yyyyMmDd.compareTo(
          b.authoredDate.yyyyMmDd,
        );
        if (t != 0) return t;
        final int x = _axisRank(a.axis).compareTo(_axisRank(b.axis));
        return x != 0 ? x : a.diffId.compareTo(b.diffId);
      });
  final List<StoredHeldCommand> h = heldCommandsInOrder(held);
  final String? reviewId = heldReviewIdOf(h);
  final DateTime? flagAt = flagSetAtUtc;
  final bool flag = flagAt != null;
  final (String headline, UiLevel level) = flag
      ? (SelfAuditResolveTexts.headlineFlag, UiLevel.act)
      : h.isNotEmpty
      ? (
          integrityActive
              ? SelfAuditResolveTexts.headlineHeldBlocked(h.length)
              : confirmReady
              ? SelfAuditResolveTexts.headlineHeld(h.length)
              : SelfAuditResolveTexts.headlineHeldNotReady(h.length),
          UiLevel.watch,
        )
      : diffs.isNotEmpty
      ? (SelfAuditResolveTexts.headlineDiffs(diffs.length), UiLevel.watch)
      : (SelfAuditResolveTexts.headlineClear, UiLevel.ok);
  final String today = kstDateText(nowUtc);
  return SelfAuditResolveVm(
    headline: headline,
    level: level,
    flagLine: flagAt != null
        ? SelfAuditResolveTexts.flagLine(kstDateText(flagAt).substring(5))
        : SelfAuditResolveTexts.flagNone,
    releaseRuleText: leftoverAccounts.isEmpty
        ? SelfAuditResolveTexts.releaseRule
        : SelfAuditResolveTexts.releaseRuleLeftover(leftoverAccounts),
    counterLines: counterLines,
    diffs: <LedgerDiffRow>[
      for (final StoredLedgerDiff d in diffs) ledgerDiffRowOf(d),
    ],
    diffsEmptyLabel: diffs.isEmpty ? SelfAuditResolveTexts.diffsEmpty : null,
    auditLinks: auditLinks,
    heldCommands: <HeldCommandRow>[
      for (final StoredHeldCommand c in h) heldCommandRowOf(c),
    ],
    heldEmptyLabel: h.isEmpty ? SelfAuditResolveTexts.heldEmpty : null,
    confirmHeld: reviewId != null && !integrityActive && confirmReady
        ? SafetyActionCall(
            id: SafetyActionId.heldCommandsConfirm,
            args: <String, String>{'review_id': reviewId},
            label: SelfAuditResolveTexts.confirm(h.length),
          )
        : null,
    heldBlockedText: h.isEmpty
        ? null
        : integrityActive
        ? SelfAuditResolveTexts.heldBlocked
        : confirmReady
        ? null
        : SelfAuditResolveTexts.heldNotReady,
    asOf: AsOf(
      observedAt: nowUtc.toUtc(),
      tradeDate: TradeDate(today),
      source: AsOfSource.localSqlite,
      staleAfter: kSelfReportStaleAfter,
      label: '잔고 점검 기준 ${kstMinuteText(nowUtc)}',
    ),
  );
}
