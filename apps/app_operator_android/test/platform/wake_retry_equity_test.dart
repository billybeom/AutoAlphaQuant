// 미결 634(설계 13 §8 R457 · 리뷰 6차 F1-01) — 20:30 저녁 평가 회차가 실패한 날에만 21:30 · 22:30 알람을 건다.
//
// 🔵 잡는 것: 잡 표의 한 줄(`equity_snapshot` 의 `retryKst`)이 깨우기 길(`WakeRetry`)에서 실제 알람이 된다 — 실패 = 둘 · 다시 깨어나
//    끝났으면 0(평가를 두 번 돌리려고 깨우지 않는다) · 던진 깨어남(모름) = 20:30 뒤에만.
//    깨우기 길 자체의 시험 = `wake_retry_test.dart`(미결 576).

import 'package:app_operator_android/engine/engine_boot.dart';
import 'package:app_operator_android/engine/operator_engine.dart';
import 'package:app_operator_android/engine/wake_plan.dart' show WakePlan;
import 'package:app_operator_android/platform/platform.dart';
import 'package:domain_contracts/domain_contracts.dart'
    show ExecPolicy, LedgerFile, OperatingMode, RunMode, TradeDate;
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:trading_runtime/trading_runtime.dart';

import '../engine/support.dart';

const TradeDate _day = TradeDate('2027-02-01');

JobRun<Object?> _run(String job, JobStatus s) => JobRun<Object?>(
  check: job,
  status: s,
  sessionDay: _day,
  rid: 'r',
  report: null,
  alerts: const <String>{},
  note: null,
  error: null,
  pingFailures: 0,
  runLogFailed: false,
);

void main() {
  final JobCalendars cals = calendars();
  DateTime at(int h, int m) => kst(2027, 2, 1, h, m);

  late Database db;
  late WakeRetry retry;
  setUp(() {
    db = sqlite3.openInMemory();
    retry = WakeRetry(cals);
  });
  tearDown(() => db.close());

  /// 회차를 [jobs] 결과로 돌린 깨어남.
  EngineWakeReport ran(Map<String, JobStatus> jobs) => EngineWakeReport(
    boot: EngineReady(
      db: db,
      file: LedgerFile.live,
      runMode: RunMode.live,
      operatingMode: OperatingMode.autoTrade,
      execPolicy: ExecPolicy.execute,
      holds: const <String>{},
      repaired: false,
    ),
    plan: WakePlan(
      runNow: <JobOccurrence>[
        for (final String j in jobs.keys)
          occurrenceOn(jobSpecOf(j), _day, cals),
      ],
      missed: const <JobOccurrence>[],
      done: 0,
    ),
    runs: <JobRun<Object?>>[
      for (final MapEntry<String, JobStatus> e in jobs.entries)
        _run(e.key, e.value),
    ],
  );
  List<(String, DateTime)> alarms(int h, int m) => <(String, DateTime)>[
    for (final AlarmItem i in retry.alarms(at(h, m))) (i.tag, i.atUtc),
  ];
  final List<(String, DateTime)> both = <(String, DateTime)>[
    ('equity_snapshot@2027-02-01#2130', at(21, 30)),
    ('equity_snapshot@2027-02-01#2230', at(22, 30)),
  ];

  test('🔴 평가 회차 실패 = 남은 두 시각 · 한 번 지나면 하나 · 다 지나면 0', () {
    retry.onWake(ran(<String, JobStatus>{'equity_snapshot': JobStatus.failed}));
    expect(alarms(20, 31), both);
    expect(alarms(21, 31), both.sublist(1));
    expect(alarms(22, 31), isEmpty);
  });

  test('🔴 마감 확인이 같이 실패한 저녁에도 알람은 평가의 둘뿐 — 그 깨어남이 마감 확인도 다시 돌린다', () {
    retry.onWake(
      ran(<String, JobStatus>{
        'kr_order_close': JobStatus.failed,
        'equity_snapshot': JobStatus.failed,
      }),
    );
    expect(alarms(20, 31), both);
  });

  test('🔴 다시 깨어나 끝났으면(성공 · 휴장 · 이미 끝나 돌릴 것 없음) 걷힌다', () {
    for (final JobStatus s in JobStatus.values.where(
      (JobStatus s) => s != JobStatus.failed,
    )) {
      retry.onWake(
        ran(<String, JobStatus>{'equity_snapshot': JobStatus.failed}),
      );
      retry.onWake(ran(<String, JobStatus>{'equity_snapshot': s}));
      expect(alarms(21, 31), isEmpty, reason: '$s');
    }
    retry.onWake(ran(<String, JobStatus>{'equity_snapshot': JobStatus.failed}));
    retry.onWake(ran(const <String, JobStatus>{}));
    expect(alarms(21, 31), isEmpty);
  });

  test('🔴 평가가 성공한 저녁 = 0 — 성공한 평가를 다시 돌리려고 깨우지 않는다', () {
    retry.onWake(
      ran(<String, JobStatus>{
        'daily_signal': JobStatus.success,
        'equity_snapshot': JobStatus.success,
      }),
    );
    expect(alarms(20, 31), isEmpty);
  });

  test('🔴 던진 깨어남 = 평가가 돌았는지 모른다 → 20:30 뒤에만 건다 · 아침 주문의 시각은 지나서 없다', () {
    retry.onWake(null);
    expect(alarms(20, 29), isEmpty);
    expect(alarms(20, 30), both);
    expect(alarms(21, 31), both.sublist(1));
    expect(alarms(22, 31), isEmpty);
    // 주말 = 발화 날이 아니다.
    expect(retry.alarms(kst(2027, 1, 31, 20, 31)), isEmpty);
  });
}
