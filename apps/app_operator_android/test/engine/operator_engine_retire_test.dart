// 🆕 R362(설계 13 §8 R362 · 01 §8 미결 414) — 은퇴한 옛 폰을 다시 열면 FGS · 알람이 다시 뜨는 문제.
//
// 🔵 잡는 것: 기동 거부 `X1_DEMOTED` ∧ 실전 원장 ∧ 이 기기 이전 저널의 8단계(SERVICE_STOPPED) 끝 = 은퇴 → `retire` 한 번(깨어날 때마다) ·
//    DEMOTED 만 · 7단계(RETIRED)까지 = 아직(6~9단계를 화면이 이어 가는 동안 FGS 그대로) · 기기 id 없음 = X1 밖 ·
//    `retire` 가 던져도 깨어남은 끝난다 · 갈고리 없음 = 알림 0.
import 'dart:io';

import 'package:app_operator_android/engine/engine_boot.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/engine/operator_engine.dart';
import 'package:domain_contracts/domain_contracts.dart'
    show OperatingMode, RunMode;
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' show Database;

import 'support.dart';

void main() {
  tearDownAll(deleteTempDirs);

  final FakeClock clock = FakeClock(kst(2026, 11, 16, 9, 30));

  /// 옛 폰 'dev-1' 계획 이전을 [through] 앞 단계까지 끝내고 [through] 는 [last] 상태들만(기본 = 들어감 → 끝남).
  void walk(
    Database db,
    String through, {
    List<String> last = const <String>['ENTERED', 'DONE'],
  }) {
    db.execute(
      'INSERT INTO migration_run (run_id, kind, role, device_id, operator_epoch, decision_id, started_at) '
      "VALUES ('mig-1', 'PLAN', 'OLD_DEVICE', 'dev-1', 1, 'd', '2026-11-15T01:00:00.000Z')",
    );
    int m = 0;
    void step(String s, String state) => db.execute(
      'INSERT INTO migration_step (run_id, step, state, detail_json, at) VALUES (?, ?, ?, NULL, ?)',
      <Object?>[
        'mig-1',
        s,
        state,
        '2026-11-15T01:${(m++).toString().padLeft(2, '0')}:00.000Z',
      ],
    );
    const List<String> all = <String>[
      'FREEZE',
      'ORDERS_CLEARED',
      'RECON_ZERO',
      'BACKUP_CHECKSUM',
      'DEMOTED',
      'KEYS_DELETED',
      'RETIRED',
      'SERVICE_STOPPED',
    ];
    final int at = all.indexOf(through);
    expect(at, isNonNegative, reason: through);
    for (final String s in all.sublist(0, at)) {
      step(s, 'ENTERED');
      step(s, 'DONE');
    }
    for (final String state in last) {
      step(through, state);
    }
  }

  ({OperatorEngine engine, LedgerFiles files, List<String> calls}) rig({
    String? deviceId = 'dev-1',
    bool hook = true,
    bool boom = false,
  }) {
    final Directory dir = tempLedgerDir();
    final LedgerFiles f = openFiles(dir, clock);
    addTearDown(f.close);
    writeSimMode(f.sim, clock, committed: OperatingMode.autoTrade);
    final Database live = writeLiveMode(dir, clock);
    addTearDown(live.close);
    final List<String> calls = <String>[];
    return (
      engine: OperatorEngine(
        openFiles: () => f,
        calendars: calendars(),
        heartbeat: RecordingHeartbeat(),
        clock: clock,
        bootInputs: BootInputs(
          approvedOf: (Database _, RunMode m) => 1,
          deviceId: deviceId,
        ),
        retire: hook
            ? () async {
                calls.add('retire');
                if (boom) throw StateError('retire');
              }
            : null,
      ),
      files: f,
      calls: calls,
    );
  }

  test(
    '🔴 8단계(서비스 종료) 끝 = 은퇴 → retire · 거부는 그대로 X1_DEMOTED · 깨어날 때마다 다시',
    () async {
      final r = rig();
      await r.engine.wake(); // 원장을 연다.
      walk(r.files.liveIfExists()!, 'SERVICE_STOPPED');
      r.calls.clear();
      final EngineWakeReport w = await r.engine.wake();
      expect((w.boot as EngineRejected).triggered, <String>['X1_DEMOTED']);
      expect((w.retired, r.calls.join()), (true, 'retire'));
      await r.engine.wake();
      expect(r.calls, <String>['retire', 'retire']);
    },
  );

  test('🔴 DEMOTED 끝 · 7단계(RETIRED) 끝 · 8단계 들어감만 = 아직(FGS 그대로)', () async {
    for (final (String through, List<String> last) in <(String, List<String>)>[
      ('DEMOTED', <String>['ENTERED', 'DONE']),
      ('RETIRED', <String>['ENTERED', 'DONE']),
      ('SERVICE_STOPPED', <String>['ENTERED']),
    ]) {
      final r = rig();
      await r.engine.wake();
      walk(r.files.liveIfExists()!, through, last: last);
      final EngineWakeReport w = await r.engine.wake();
      expect((w.boot as EngineRejected).triggered, <String>[
        'X1_DEMOTED',
      ], reason: through);
      expect((w.retired, r.calls.length), (false, 0), reason: through);
    }
  });

  test('retire 가 던져도 깨어남은 끝난다(다음 깨어남이 다시) · 갈고리 없음 = 알림 0', () async {
    final r = rig(boom: true);
    await r.engine.wake();
    walk(r.files.liveIfExists()!, 'SERVICE_STOPPED');
    final EngineWakeReport w = await r.engine.wake();
    expect((w.retired, r.calls.join()), (true, 'retire'));
    final q = rig(hook: false);
    await q.engine.wake();
    walk(q.files.liveIfExists()!, 'SERVICE_STOPPED');
    expect((await q.engine.wake()).retired, isFalse);
  });

  test('기기 id 없음 = X1 밖(준비 · retire 0)', () async {
    final r = rig(deviceId: null);
    await r.engine.wake();
    walk(r.files.liveIfExists()!, 'SERVICE_STOPPED');
    final EngineWakeReport w = await r.engine.wake();
    expect(w.boot, isA<EngineReady>());
    expect((w.retired, r.calls.length), (false, 0));
  });
}
