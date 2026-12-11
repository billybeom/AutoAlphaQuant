// 🆕 계약 v1.51(01 §59 · 01 §8 미결 321 · v1.7 K23 · 04 §1-2 · 03 §3) — 월간 리포트 발행 알림 판정(순수).
//
// 🔵 닫힌 달 = `S7-1` 이 지금 지을 수 있는 달과 같은 판정([monthlyReportReadinessOf] — 한국 오늘 > 그 달 마지막 KR 세션 · 개시 달부터).
// 🔵 알릴 달 = 지금 닫힌 **가장 최근** 달 하나(이번 달이 닫혔으면 이번 달 · 아니면 지난달) — 그 앞 달을 뒤늦게 몰아 알리지 않는다
//    (폰이 오래 꺼져 있었어도 한 건 · 경보 피로).
// 🔵 한 달에 한 건(K23) — 낸 곳 = 그 달([monthlyReportAlertSourceOf]) · 그 낸 곳의 알림이 이미 있으면 0(코드가 무엇이든).
// 🔵 코드 = 그 순간 J-4 대기 ≥ 1 이면 `MONTHLY_REPORT_REVIEW_PENDING`(목적지 J-4) · 0 이면 `MONTHLY_REPORT_PUBLISHED`(목적지 그 달
//    S7-1 — 알림 행에 붙는다 · [monthlyReportAlertLinkOf]). 셸은 받은 링크를 열 뿐 건수를 세지 않는다.

import 'package:domain_contracts/domain_contracts.dart'
    show AlertCodes, AppRoutes, TradeDate;

import 'ledger_views.dart' show kstDateText;
import 'monthly_report.dart'
    show MonthlyReportReadiness, monthlyReportReadinessOf;

/// 월간 리포트 발행 알림의 낸 곳 머리(`alert_event.source` = 머리 + `YYYY-MM`).
const String kMonthlyReportAlertSourcePrefix = 'monthly_report_';

final RegExp _source = RegExp(r'^monthly_report_(\d{4}-(0[1-9]|1[0-2]))$');

/// [yyyyMm] 달의 낸 곳.
String monthlyReportAlertSourceOf(String yyyyMm) {
  final String s = '$kMonthlyReportAlertSourcePrefix$yyyyMm';
  if (!_source.hasMatch(s)) {
    throw ArgumentError.value(yyyyMm, 'yyyyMm', 'YYYY-MM 이 아니다');
  }
  return s;
}

/// 낸 곳 → 그 달(월간 리포트 낸 곳이 아니면 null).
String? monthlyReportMonthOfSource(String source) =>
    _source.firstMatch(source)?.group(1);

/// 지금 닫힌 가장 최근 달(없음 = null — 개시 0 · 개시 전 · 달력 밖).
///
/// [monthEndOf] = 그 달 마지막 KR 세션(달력이 덮지 않으면 던진다 → 그 달은 «모름» = null).
String? latestClosedReportMonthOf({
  required String? openingDate,
  required DateTime nowUtc,
  required TradeDate Function(String yyyyMm) monthEndOf,
}) {
  final String today = kstDateText(nowUtc);
  final int y = int.parse(today.substring(0, 4));
  final int m = int.parse(today.substring(5, 7));
  final String thisMonth = _ym(y, m);
  final String lastMonth = m == 1 ? _ym(y - 1, 12) : _ym(y, m - 1);
  for (final String month in <String>[thisMonth, lastMonth]) {
    final TradeDate end;
    try {
      end = monthEndOf(month);
    } on StateError {
      return null;
    }
    switch (monthlyReportReadinessOf(
      yyyyMm: month,
      monthEnd: end,
      openingDate: openingDate,
      nowUtc: nowUtc,
    )) {
      case MonthlyReportReadiness.closed:
        return month;
      case MonthlyReportReadiness.beforeOpening:
        return null;
      case MonthlyReportReadiness.pending:
        continue;
    }
  }
  return null;
}

String _ym(int y, int m) => '$y-${m.toString().padLeft(2, '0')}';

/// 낼 코드(K23) — [pendingBlindReviews] = 그 순간 J-4 대기 수(K24 — 실전 원장만 · 모의 = 0).
String monthlyReportPublishCodeOf({required int pendingBlindReviews}) {
  if (pendingBlindReviews < 0) {
    throw ArgumentError.value(pendingBlindReviews, 'pendingBlindReviews');
  }
  return pendingBlindReviews > 0
      ? AlertCodes.monthlyReportReviewPending
      : AlertCodes.monthlyReportPublished;
}

/// 알림 행의 목적지 — `MONTHLY_REPORT_PUBLISHED` ∧ 낸 곳이 그 달 = 그 달 `S7-1` · 그 밖 = null(문구 사전의 링크).
String? monthlyReportAlertLinkOf({
  required String code,
  required String source,
}) {
  if (code != AlertCodes.monthlyReportPublished) return null;
  final String? month = monthlyReportMonthOfSource(source);
  return month == null
      ? null
      : AppRoutes.reportMonthly.replaceFirst(':yyyyMm', month);
}
