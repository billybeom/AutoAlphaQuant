// 🆕 계약 v1.51(01 §59 · 01 §8 미결 321 · v1.7 K23 · 04 §1-2) — 월간 리포트 발행 알림(P2)을 낸다.
//
// 🔵 한 번 = 지금 닫힌 가장 최근 달(엔진 [latestClosedReportMonthOf] — `S7-1` 과 같은 판정 · 개시 = 이 원장 개시 현금 날) →
//    그 달 낸 곳의 알림이 이미 있으면 0 → 그 순간 J-4 대기 수(K24 — 실전 원장만 · 모의 = 0) → 코드 하나(엔진
//    [monthlyReportPublishCodeOf]) → `alert_event` 1행(낸 곳 = 그 달 · 날이 바뀌어도 그 달은 다시 내지 않는다).
// 🔵 시점 = 조립이 `daily_data` 앞머리에서 부른다(KR 세션 날 18:30 — 휴장 회차는 본체를 부르지 않는다 → 2026-12 = 2027-01-04 18:30).
// 🔴 시각 = 기기 시계(월간 리포트 읽기와 같은 시계 — 화면이 «아직»인 달을 알리지 않는다).
// 🔴 링크 = 행이 붙인다(알림 읽기 `storedAlerts` — PUBLISHED = 그 달 S7-1 · REVIEW_PENDING = 문구 사전의 J-4).

import 'package:core_engine/core_engine.dart'
    show
        ExchangeCalendar,
        latestClosedReportMonthOf,
        monthlyReportAlertSourceOf,
        monthlyReportPublishCodeOf;
import 'package:domain_contracts/domain_contracts.dart' show Clock, RunMode;
import 'package:sqlite3/sqlite3.dart';

import '../local/alert_store.dart' show SqliteAlertSink;
import '../local/deposit_ledger.dart' show openingCashTradeDate;
import '../local/journal_source.dart' show SqliteJournalSource;
import '../local/monthly_report_source.dart' show krMonthEndOf;

/// 🆕 닫힌 달의 월간 리포트 발행 알림 — 낸 코드(낼 것 없음 · 이미 냄 = null).
///
/// [mode] = 이 원장의 실행 모드(J-4 대기 = 실전 원장만).
Future<String?> raiseMonthlyReportPublishAlert(
  Database db, {
  required ExchangeCalendar kr,
  required Clock clock,
  required RunMode mode,
}) async {
  final String? month = latestClosedReportMonthOf(
    openingDate: openingCashTradeDate(db),
    nowUtc: clock.nowUtc().toUtc(),
    monthEndOf: (String m) => krMonthEndOf(kr, m),
  );
  if (month == null) return null;
  final String source = monthlyReportAlertSourceOf(month);
  if (db.select('SELECT 1 FROM alert_event WHERE source = ? LIMIT 1', <Object?>[
    source,
  ]).isNotEmpty) {
    return null;
  }
  final int pending = SqliteJournalSource(
    db,
    clock: clock,
    kr: kr,
    runMode: mode,
    accountLabels: const <String, String>{},
    hasBody: _noBody,
  ).blindReviewQueue(mode: mode).rows.length;
  final String code = monthlyReportPublishCodeOf(pendingBlindReviews: pending);
  await SqliteAlertSink(db, clock: clock).emit(source, <String>{code});
  return code;
}

bool _noBody(String route) => false;
