// 첫 회차 하한 — 이 원장 파일의 모드가 시작된 시각(E11p3b-3 · 설계 13 §8 R93 · R88 Q5).
//
// 🔴 깨어남 회차 판정은 «이 파일의 모드가 생기기 전» 회차를 돌리지 않는다 — 온보딩을 10시에 마친 날
//    09:10 주문 회차가 runNow 로 잡히지 않게. 시작 = 이 파일 RUN_MODE 행의 가장 이른 커밋 시각
//    (sim 파일 = 모의 개시 · live 파일 = 실전 커밋 · 집행 정책 전이 · CLOSE 는 보지 않는다).
// 🔵 `mode_store.dart` 는 E15e2 · E15f 가 고치는 파일이라 따로 둔다.

import 'package:core_engine/core_engine.dart' show ExchangeCalendar;
import 'package:domain_contracts/domain_contracts.dart' show TradeDate;
import 'package:sqlite3/sqlite3.dart';

import 'job_run_store.dart' show SqliteJobRunLog;

/// 🆕 R507 — 저녁 평가(`equity_snapshot`) 시각(KST) = trading_runtime `kJobTable` 의 그 줄(운영 앱 시험이 둘을 견준다).
const Duration kEveningSnapshotKst = Duration(hours: 20, minutes: 30);

/// 🆕 R507 — 월말 계획(`monthly_rebalance`) 시각(KST) = trading_runtime `kJobTable` 의 그 줄(운영 앱 시험이 둘을 견준다).
const Duration kMonthlyPlanKst = Duration(hours: 8);

/// 이 원장 파일의 모드 시작 시각(RUN_MODE 행 없음 = null).
DateTime? modeStartedAtUtc(Database db) {
  final Object? v = db
      .select(
        "SELECT MIN(committed_at) AS t FROM mode_transition WHERE axis = 'RUN_MODE'",
      )
      .first['t'];
  return v == null ? null : DateTime.parse(v as String).toUtc();
}

/// 🆕 R507(01 §8 미결 782) — [day] 의 [kst] 회차가 이 원장에는 오지 않았나: 그 시각이거나 그 뒤에 시작했다(깨어남 판정이 하한과 같은 시각의 회차를
/// 빼는 것과 같다). RUN_MODE 행 없음 = false(하한이 없다).
bool startedTooLateFor(Database db, TradeDate day, Duration kst) {
  final DateTime? started = modeStartedAtUtc(db);
  if (started == null) return false;
  final DateTime at = DateTime.parse('${day.yyyyMmDd}T00:00:00Z')
      .add(kst)
      .subtract(const Duration(hours: 9));
  return !at.isAfter(started);
}

/// 🆕 R507 — 쉰 날을 세는 기준 = 저녁 평가가 마지막으로 성공한 세션.
///
/// 🔴 평가가 아직 한 번도 없는데 월말 저녁 평가 뒤 ~ 다음 달 첫 거래일 08:00 앞(월말 밤 · 주말)에 시작한 원장이면 그 월말이다 — 그 평가 바로
///    앞에 시작한 원장과 같이 센다. 첫 거래일에 그달 계획이 서는 원장이라, 기준이 없으면 쉰 날을 0 으로 읽어 며칠 묵은 계획을 말없이 그대로
///    낸다. 그 밖의 새 원장 = null(실행 기록 없음) 그대로.
TradeDate? lastEvaluatedSessionOf(Database db, ExchangeCalendar kr) =>
    SqliteJobRunLog(db).lastSuccessSession('equity_snapshot') ??
    _monthEndBeforeStart(db, kr);

TradeDate? _monthEndBeforeStart(Database db, ExchangeCalendar kr) {
  final DateTime? started = modeStartedAtUtc(db);
  if (started == null) return null;
  final TradeDate day = TradeDate(
    started.add(const Duration(hours: 9)).toIso8601String().substring(0, 10),
  );
  final TradeDate last =
      kr.isSession(day) && startedTooLateFor(db, day, kEveningSnapshotKst)
      ? day
      : kr.nthSessionBefore(day, 1);
  return kr.isLastSessionOfMonth(last) &&
          !startedTooLateFor(db, kr.nextSession(last), kMonthlyPlanKst)
      ? last
      : null;
}
