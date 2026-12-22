// 앱에 든 거래일 달력이 끝날 때의 엔진 깨어남(미결 485 ⓑ · 설계 13 §8 R386) — 월말 계획의 다음 회차를 못 정해도 그날 회차는 돈다 ·
// 달력 밖의 날에는 아무 회차도 돌지 않는다(모르는 날을 지어내지 않는다) · 실 SQLite.

import 'package:app_operator_android/engine/engine_boot.dart';
import 'package:app_operator_android/engine/fgs_status_source.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/engine/operator_engine.dart';
import 'package:domain_contracts/domain_contracts.dart'
    show OperatingMode, UiLevel;
import 'package:flutter_test/flutter_test.dart';
import 'package:trading_runtime/trading_runtime.dart' show FgsStatus, JobRun;

import 'support.dart';

void main() {
  tearDownAll(deleteTempDirs);

  late FakeClock clock;
  late OperatorEngine e;
  late List<FgsStatus> shown;
  late List<WakeFailure> failed;

  /// 11-20 에 개시한 모의 원장 · 달력 끝 = 2026-12-31.
  setUp(() async {
    clock = FakeClock(kst(2026, 11, 20, 9, 0));
    shown = <FgsStatus>[];
    failed = <WakeFailure>[];
    final LedgerFiles files = openFiles(tempLedgerDir(), clock);
    addTearDown(files.close);
    e = OperatorEngine(
      openFiles: () => files,
      calendars: calendarsUntil('2026-12-31'),
      heartbeat: RecordingHeartbeat(),
      clock: clock,
      fgs: (FgsStatus s) async => shown.add(s),
      wakeFailed: (WakeFailure f) async => failed.add(f),
    );
    await e.wake();
    writeSimMode(files.sim, clock, committed: OperatingMode.autoTrade);
  });

  Future<List<String>> ranAt(DateTime at) async {
    clock.now = at;
    final EngineWakeReport r = await e.wake();
    expect(r.boot, isA<EngineReady>());
    return <String>[
      for (final JobRun<Object?> x in r.runs)
        '${x.check.replaceFirst('sim-auto-', '')} ${x.sessionDay.yyyyMmDd}',
    ];
  }

  test('🔴 12-01 08:00 — 월말 계획의 이번 회차와 다른 회차가 다 돌고 상태도 새로 쓴다', () async {
    final List<String> ran = await ranAt(kst(2026, 12, 1, 8, 0));
    expect(
      ran,
      containsAll(<String>[
        'daily_reconcile 2026-12-01',
        'us_data 2026-11-30',
        'monthly_rebalance 2026-11-30',
        'seasonal_a 2026-12-01',
      ]),
    );
    expect(shown, hasLength(1));
    expect(failed, isEmpty);
  });

  test('🔴 그 뒤 달력이 끝날 때까지 매일 회차가 돈다', () async {
    expect(
      await ranAt(kst(2026, 12, 2, 9, 11)),
      contains('kr_order 2026-12-02'),
    );
    expect(
      await ranAt(kst(2026, 12, 30, 20, 31)),
      containsAll(<String>[
        'daily_data 2026-12-30',
        'equity_snapshot 2026-12-30',
      ]),
    );
    expect(failed, isEmpty);
  });

  test('🔴 달력 밖의 날 = 새 회차 0 · 그날 세션을 지어내지 않는다 · 깨어남은 실패하지 않는다', () async {
    final List<String> ran = await ranAt(kst(2027, 1, 5, 9, 11));
    expect(ran.where((String r) => r.contains(' 2027-')), isEmpty);
    expect(failed, isEmpty);
    expect(shown.single.level, isNot(UiLevel.blocked));
  });
}
