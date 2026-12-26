// 🆕 R425(01 §8 미결 553 · 13 §8 R425) — 개시한 뒤 첫 저녁까지 «아직 값이 없다»고 말할 문장.
//
// 🔴 문장을 내는 때 = 개시 뒤 그 값을 처음 만드는 작업의 예정 시각이 아직 오지 않았을 때뿐이다. 시각이 됐는데도 값이 없으면 작업이
//    늦거나 실패한 것이라 null 을 준다(부르는 쪽은 전처럼 실패로 둔다 — 진짜 실패를 «아직 없음»으로 숨기지 않는다 · 유예를 더하지 않는다).
// 🔴 개시 시각 = 개시 입금 행이 적힌 시각(`recorded_at`) — 거래일 칸은 사용자가 적은 잔고의 날이라 쓰지 않는다.
// 🔴 작업 · 시각 = 잡 표(`kJobTable`) 하나(수치를 따로 두지 않는다) · 휴장 회차는 값을 만들지 않아 건너뛴다 · 달력 밖 · 개시 전 = null.

import 'package:data_sync/data_sync.dart' show kNotOpeningCashSql;
import 'package:sqlite3/sqlite3.dart' show Database;
import 'package:trading_runtime/trading_runtime.dart'
    show
        JobCalendars,
        JobOccurrence,
        jobSpecOf,
        nextOccurrence,
        operationsWhenText;

/// 첫 마감 평가 전(낙폭 · 기여) — 받을 때가 됐으면 null.
String? firstEquityWaitText(Database db, JobCalendars cals, DateTime nowUtc) =>
    switch (_firstRunAfterOpening(db, cals, 'equity_snapshot', nowUtc)) {
      final String at =>
        '아직 값이 없습니다. $at에 계좌 가치를 처음 계산합니다. 그 뒤에 이 화면을 다시 열면 볼 수 있습니다.',
      null => null,
    };

/// 첫 국내 시세 전(입금 미리보기 · 리밸런싱 초안) — 받을 때가 됐으면 null.
String? firstPriceWaitText(Database db, JobCalendars cals, DateTime nowUtc) =>
    switch (_firstRunAfterOpening(db, cals, 'daily_data', nowUtc)) {
      final String at => '아직 시세가 없어 계산할 수 없습니다. $at에 첫 시세를 받으면 다시 계산해 주세요.',
      null => null,
    };

/// 개시 뒤 첫 [job] 의 예정 시각 글자 — [nowUtc] 가 그 시각 앞일 때만.
String? _firstRunAfterOpening(
  Database db,
  JobCalendars cals,
  String job,
  DateTime nowUtc,
) {
  final Object? raw = db
      .select(
        'SELECT MAX(recorded_at) AS t FROM cash_flow WHERE NOT ($kNotOpeningCashSql)',
      )
      .first['t'];
  final DateTime? opened = raw is String ? DateTime.tryParse(raw) : null;
  if (opened == null) return null;
  try {
    JobOccurrence o = nextOccurrence(jobSpecOf(job), cals, opened.toUtc());
    while (o.holiday) {
      o = nextOccurrence(o.spec, cals, o.scheduledUtc);
    }
    return nowUtc.isBefore(o.scheduledUtc)
        ? operationsWhenText(o.scheduledUtc, nowUtc)
        : null;
  } on StateError {
    return null; // 달력 끝 — 시각을 지어내지 않는다.
  }
}
