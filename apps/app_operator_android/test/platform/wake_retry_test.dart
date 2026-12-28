// 미결 576(설계 13 §8 R430) — 09:10 주문 회차가 실패한 날에만 그날 다시 깨어날 알람을 건다.
//
// 🔵 잡는 것: ① 무엇을 «끝나지 않았다»로 보나(실패한 회차 · 던진 깨어남 · 기동 거부) ② 끝났거나 때가 아니면 0(깨어남이 헛돌지 않게)
//    ③ 실제 조립(`startOperatorPlatform`)의 알람 목록에 얹히고, 다음 깨어남이 끝나면 걷힌다.
//    끝까지(주문이 그날 나가고 한 벌인 것) = `test/engine/live_first_month_test.dart` 의 «미결 576» 묶음.

import 'dart:io';

import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/engine/engine_boot.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/engine/operator_engine.dart';
import 'package:app_operator_android/engine/wake_plan.dart' show WakePlan;
import 'package:app_operator_android/platform/platform.dart';
import 'package:core_engine/testing.dart' show MemorySecretVault;
import 'package:domain_contracts/domain_contracts.dart'
    show ExecPolicy, LedgerFile, OperatingMode, RunMode, TradeDate;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart' show MockClient;
import 'package:sqlite3/sqlite3.dart';
import 'package:trading_runtime/trading_runtime.dart';

import '../engine/support.dart';

const MethodChannel _ch = MethodChannel(OperatorChannelNames.ops);
const TradeDate _firstDay = TradeDate('2027-02-01');

JobRun<Object?> _run(String job, JobStatus s) => JobRun<Object?>(
  check: job,
  status: s,
  sessionDay: _firstDay,
  rid: 'r',
  report: null,
  alerts: const <String>{},
  note: null,
  error: null,
  pingFailures: 0,
  runLogFailed: false,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDownAll(deleteTempDirs);

  final JobCalendars cals = calendars();
  DateTime at(int h, int m) => kst(2027, 2, 1, h, m);

  group('무엇을 끝나지 않았다고 보나', () {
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
            occurrenceOn(jobSpecOf(j), _firstDay, cals),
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
      ('kr_order@2027-02-01#0930', at(9, 30)),
      ('kr_order@2027-02-01#1030', at(10, 30)),
    ];

    test('🔴 주문 회차 실패 = 남은 두 시각 · 한 번 지나면 하나 · 다 지나면 0', () {
      retry.onWake(
        ran(<String, JobStatus>{
          'monthly_rebalance': JobStatus.success,
          'kr_order': JobStatus.failed,
        }),
      );
      expect(alarms(9, 11), both);
      expect(alarms(9, 31), both.sublist(1));
      expect(alarms(10, 31), isEmpty);
    });

    test('🔴 성공 · 휴장 · 이미 끝남(다음 깨어남) = 0', () {
      for (final JobStatus s in <JobStatus>[
        JobStatus.success,
        JobStatus.holiday,
      ]) {
        retry.onWake(ran(<String, JobStatus>{'kr_order': JobStatus.failed}));
        retry.onWake(ran(<String, JobStatus>{'kr_order': s}));
        expect(alarms(9, 11), isEmpty);
      }
      retry.onWake(ran(<String, JobStatus>{'kr_order': JobStatus.failed}));
      retry.onWake(ran(const <String, JobStatus>{}));
      expect(alarms(9, 11), isEmpty);
    });

    test('🔴 그날 계획이 서지 않았으면 주문 회차가 «성공»이어도 다시 할 시각을 건다(미결 620)', () {
      retry.onWake(
        ran(<String, JobStatus>{
          'monthly_rebalance': JobStatus.failed,
          'kr_order': JobStatus.success,
        }),
      );
      expect(alarms(9, 11), both);
      expect(alarms(9, 31), both.sublist(1));
      expect(alarms(10, 31), isEmpty);
      // 09:30 에 계획도 주문도 됐다 → 걷힌다.
      retry.onWake(
        ran(<String, JobStatus>{
          'monthly_rebalance': JobStatus.success,
          'kr_order': JobStatus.success,
        }),
      );
      expect(alarms(9, 31), isEmpty);
    });

    test('🔴 계획과 주문 회차가 둘 다 실패해도 같은 시각에 두 번 깨우지 않는다', () {
      retry.onWake(
        ran(<String, JobStatus>{
          'monthly_rebalance': JobStatus.failed,
          'kr_order': JobStatus.failed,
        }),
      );
      expect(alarms(9, 11), both);
    });

    test('다시 할 시각이 없는 잡의 실패 = 0', () {
      retry.onWake(
        ran(<String, JobStatus>{
          'daily_reconcile': JobStatus.failed,
          'seasonal_a': JobStatus.failed,
          'monthly_rebalance': JobStatus.success,
          'kr_order': JobStatus.success,
        }),
      );
      expect(alarms(9, 11), isEmpty);
    });

    test('🔴 던진 깨어남 · 기동 거부 = 주문이 돌았는지 모른다 → 주문 시간 안이면 건다', () {
      final List<void Function()> unknown = <void Function()>[
        () => retry.onWake(null),
        () => retry.onWake(
          const EngineWakeReport(
            boot: EngineRejected(
              runMode: RunMode.live,
              operatingMode: OperatingMode.autoTrade,
              triggered: <String>['SAF-405'],
              repaired: false,
            ),
          ),
        ),
      ];
      for (final void Function() wake in unknown) {
        wake();
        // 아직 09:10 전 = 09:10 알람이 온다.
        expect(alarms(9, 9), isEmpty);
        expect(alarms(9, 10), both);
        expect(alarms(9, 31), both.sublist(1));
        expect(alarms(15, 1), isEmpty);
        // 주말 = 발화 날이 아니다.
        expect(retry.alarms(kst(2027, 1, 31, 9, 11)), isEmpty);
      }
    });

    test('아직 깨어난 적 없음 · 온보딩 전 = 0', () {
      expect(alarms(9, 11), isEmpty);
      retry.onWake(
        const EngineWakeReport(
          boot: EngineOnboardingIncomplete(repaired: false),
        ),
      );
      expect(alarms(9, 11), isEmpty);
    });
  });

  group('🔴 실제 조립(startOperatorPlatform)', () {
    // 엔진은 기기 시계로 회차를 정하고, 알람은 이 시각으로 건다 — 진짜 오늘의 회차가 이 날의 다시 하기로 읽히지 않게 앱 달력의 끝 가까이로
    // 둔다.
    DateTime far(int h, int m) => kst(2027, 11, 1, h, m);
    late Directory engineDir;
    late FakeClock clock;
    late List<List<String>> armed;

    void install(Future<Object?> Function(MethodCall)? h) =>
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(_ch, h);

    setUp(() {
      final Directory root = tempLedgerDir();
      engineDir = Directory('${root.path}/no_backup/engine')
        ..createSync(recursive: true);
      clock = FakeClock(DateTime.now().toUtc());
      armed = <List<String>>[];
      install((MethodCall c) async {
        if (c.method != 'arm') return null;
        armed.add(<String>[
          for (final Object? i
              in (c.arguments as Map<Object?, Object?>)['items']!
                  as List<Object?>)
            (i! as Map<Object?, Object?>)['tag']! as String,
        ]);
        return true;
      });
    });
    tearDown(() => install(null));

    test('끝까지 가지 못한 09:10 깨어남 = 두 알람이 얹힌다 → 다음 깨어남이 끝나면 걷힌다', () async {
      final LedgerFiles files = openFiles(engineDir, clock);
      addTearDown(files.close);
      writeSimMode(files.sim, clock, committed: OperatingMode.autoTrade);
      final OperatorEngineHost h = (await startOperatorPlatform(
        runtime: OperatorRuntime(
          files: files,
          clock: clock,
          trusted: operatorTrustedClock(
            http: MockClient((_) async => http.Response('', 500)),
            vault: MemorySecretVault(),
          ),
        ),
        platform: AndroidOps(),
        nowUtc: () => far(9, 11),
      ))!;
      List<String> retries() =>
          armed.last.where((String t) => t.contains('#')).toList();
      expect(armed.last, hasLength(kJobTable.length));

      // 상태 만들기에서 던진다(시각이 깨진 알림 행).
      files.sim.execute(
        "INSERT INTO alert_event VALUES ('bad', '시각 아님', 'X', 'P2', 'x', 'bad')",
      );
      final WakeEvent alarm = WakeEvent(
        reason: WakeReason.alarm,
        tag: 'kr_order@2027-11-01',
        firedAtUtc: far(9, 10),
      );
      await h.handleWake(alarm);
      expect(retries(), <String>[
        'kr_order@2027-11-01#0930',
        'kr_order@2027-11-01#1030',
      ]);
      expect(armed.last, hasLength(kJobTable.length + 2));

      files.sim.execute("DELETE FROM alert_event WHERE alert_id = 'bad'");
      await h.handleWake(alarm);
      expect(retries(), isEmpty);
      expect(armed.last, hasLength(kJobTable.length));
    });
  });
}
