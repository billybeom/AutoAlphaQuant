// 🆕 R309(01 §8 미결 239) — 킬스위치 실계좌 취소의 조립(설계 13 §8 R309) — 실 SQLite(실전 원장) · 가짜 브로커 · 망 · 키 0.
//
// 지키는 것: ① 브로커 = 실계좌뿐(별칭마다 · 처음 쓸 때 · 부를 때마다 새로) ② 이어서 = 실계좌 ∧ 켜짐일 때만(그 밖 브로커 0) ·
// 아직 안 부른 취소만 · 열린 미체결이 있으면 장중 체결 동기(취소 확인 → CANCELLED · 실효 0) · 던지지 않는다 ③ 소비가 던져도 이어서는 돈다
// ④ 뷰어 발동 = 같은 브로커 ⑤ KIS 부품 = 프로세스에 하나(유량 문 하나).

import 'dart:io';

import 'package:app_operator_android/engine/command_wiring.dart';
import 'package:app_operator_android/engine/data_job_runners.dart';
import 'package:app_operator_android/engine/engine_boot.dart';
import 'package:app_operator_android/engine/kill_cancel.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:core_engine/core_engine.dart';
import 'package:core_engine/testing.dart' show FakeOrderBroker;
import 'package:data_sync/data_sync.dart';
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart' hide BreakerLevel;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart' show MockClient;
import 'package:sqlite3/sqlite3.dart' show Database, Row;

import '../app/kill_cancel_support.dart';
import 'support.dart';

/// 🆕 R325 — 취소를 늘 거절하는 브로커.
class _RejectBroker extends FakeOrderBroker {
  @override
  Future<BrokerSubmitResult> cancel(String brokerOrderNo) async {
    cancelled.add(brokerOrderNo);
    return const BrokerRejected(code: '40580000', message: '취소 불가');
  }
}

/// 🆕 미결 622 — 조회해 보니 이미 다 체결된 주문(KIS 브로커의 «이미 끝남» 답).
class _DoneBroker extends FakeOrderBroker {
  _DoneBroker({super.fills});

  @override
  Future<BrokerSubmitResult> cancel(String brokerOrderNo) async {
    cancelled.add(brokerOrderNo);
    return const BrokerRejected(
      code: 'ORDER_ALREADY_DONE',
      message: '남은 수량 0',
      notSent: true,
    );
  }
}

class _Reader implements CommandOpenReader {
  List<Map<String, Object?>> rows = <Map<String, Object?>>[];

  @override
  Future<CommandOpenResult> open({
    int limit = CommandReadLimits.openMax,
  }) async => CommandOpenResult.rows(rows);
}

class _Pusher implements OpsPusher {
  @override
  Future<OpsPushResult> push({
    required String deviceId,
    required int epoch,
    required String table,
    required List<Map<String, Object?>> rows,
  }) async => OpsPushResult.answered(
    code: null,
    epoch: epoch,
    accepted: rows.length,
    skipped: 0,
  );
}

class _Valid implements LeaseGate {
  @override
  Future<LeaseVerdict> check() async => LeaseVerdict.valid;
}

DailyFillRow _row(
  String no, {
  required int remaining,
  int filled = 0,
  int cancelled = 0,
}) => DailyFillRow(
  orderDate: killExec,
  odno: no,
  symbol: '133690',
  side: OrderSide.buy,
  orderQty: 5,
  cumFilledQty: filled,
  cumFilledAmount: Decimal.fromInt(174180 * filled),
  remainingQty: remaining,
  cancelConfirmedQty: cancelled,
  isCancelRow: false,
);

void main() {
  tearDownAll(deleteTempDirs);

  late FakeClock clock;
  late Directory dir;
  late LedgerFiles files;
  late Database live;

  setUp(() {
    clock = FakeClock(kst(2026, 12, 23, 10, 2));
    dir = tempLedgerDir();
    files = openFiles(dir, clock);
    live = writeLiveMode(dir, clock);
  });
  tearDown(() {
    live.close();
    files.close();
  });

  EngineReady ready({RunMode mode = RunMode.live}) => EngineReady(
    db: mode == RunMode.live ? live : files.sim,
    file: mode == RunMode.live ? LedgerFile.live : LedgerFile.sim,
    runMode: mode,
    operatingMode: OperatingMode.autoTrade,
    execPolicy: ExecPolicy.execute,
    holds: const <String>{},
    repaired: false,
  );

  SqliteKillSwitchStore store(Database db) =>
      SqliteKillSwitchStore(db, clock: clock, trusted: FixedTrusted(clock));
  Future<void> on(Database db) =>
      store(db).activate(atUtc: clock.nowUtc(), channel: 'app');
  String status(String intent) =>
      live.select(
            'SELECT status FROM order_intents WHERE intent_id = ?',
            <Object?>[intent],
          ).single['status']
          as String;

  KillFollowUp followUp(KillBrokersOf brokersOf) => killFollowUpOf(
    brokersOf: brokersOf,
    clock: clock,
    trusted: FixedTrusted(clock),
    calendars: calendars(),
  );

  group('취소 브로커', () {
    JobParts parts({Future<AccountBroker> Function(String alias)? broker}) {
      final http.Client none = MockClient(
        (http.Request _) async => throw StateError('망 0'),
      );
      return JobParts(
        quoteFeed: (RunMode _) async => throw StateError('시세 0'),
        priceFetch: (RunMode _) async => throw StateError('현재가 0'),
        fred: FredClient(none),
        ofr: OfrClient(none),
        regimeConfigHash: 'r',
        liveAccountBroker: broker,
      );
    }

    test('🔴 실계좌뿐 — 별칭마다 하나 · 처음 쓸 때 만든다 · 모의 · 자리 없음 = 빈 묶음', () async {
      final List<String> made = <String>[];
      final JobParts p = parts(
        broker: (String alias) async {
          made.add(alias);
          return FakeOrderBroker();
        },
      );
      expect(killBrokersFor(RunMode.simInternal, p), isEmpty);
      expect(killBrokersFor(RunMode.simBroker, p), isEmpty);
      expect(killBrokersFor(RunMode.live, parts()), isEmpty);
      final Map<String, OrderBroker> b = killBrokersFor(RunMode.live, p);
      expect(b.keys.toSet(), <String>{'general', 'pension', 'isa'});
      expect(made, isEmpty);
      await b['pension']!.cancel('2026-12-23:1');
      await b['pension']!.cancel('2026-12-23:2');
      expect(made, <String>['pension']);
    });

    test('🔴 못 만들면 그 계좌의 취소만 실패 · 다음 부름 = 새로 만들어 본다', () async {
      bool fail = true;
      final JobParts p = parts(
        broker: (String alias) async {
          if (fail && alias == 'pension') throw StateError('키 없음');
          return FakeOrderBroker();
        },
      );
      final Map<String, OrderBroker> first = killBrokersFor(RunMode.live, p);
      await expectLater(
        first['pension']!.cancel('2026-12-23:1'),
        throwsStateError,
      );
      await first['general']!.cancel('2026-12-23:1');
      fail = false;
      await killBrokersFor(RunMode.live, p)['pension']!.cancel('2026-12-23:1');
    });
  });

  test('🔴 묶음을 만들다 던짐 · 없음 = 빈 묶음(발동을 막지 않는다)', () {
    expect(
      killBrokersOrNone((RunMode _) => throw StateError('x'), RunMode.live),
      isEmpty,
    );
    expect(killBrokersOrNone(null, RunMode.live), isEmpty);
    expect(
      killBrokersOrNone(
        (RunMode m) => <String, OrderBroker>{m.name: FakeOrderBroker()},
        RunMode.live,
      ).keys,
      <String>['live'],
    );
  });

  group('이어서', () {
    test('🔴 모의 · 꺼짐 = 자리 아님(브로커를 만들지도 않는다)', () async {
      int made = 0;
      final KillFollowUp f = followUp((RunMode _) {
        made++;
        return const <String, OrderBroker>{};
      });
      await submittedIntent(live, clock, no: '11');
      expect(await f(ready()), isNull);
      await submittedIntent(
        files.sim,
        clock,
        no: '11',
        mode: RunMode.simInternal,
      );
      await on(files.sim);
      expect(await f(ready(mode: RunMode.simInternal)), isNull);
      expect(made, 0);
    });

    test(
      '🔴 켜짐 — 아직 안 부른 취소를 부르고 · 장중 체결 동기로 원장이 CANCELLED · 실효 0 · 그다음 = 망 0',
      () async {
        writeLiveOpening(live, clock, killOpsConfig);
        final String a = await submittedIntent(live, clock, no: '11');
        final String b = await submittedIntent(
          live,
          clock,
          no: '12',
          logical: 'B-2',
        );
        await on(live);
        final FakeOrderBroker broker = FakeOrderBroker(
          fills: <String, List<DailyFillRow>>{
            killExec.yyyyMmDd: <DailyFillRow>[
              _row('11', remaining: 0, filled: 2, cancelled: 3),
              _row('12', remaining: 5),
            ],
          },
        );
        final KillFollowUp f = followUp(
          (RunMode _) => <String, OrderBroker>{'pension': broker},
        );
        final KillFollowUpReport r = (await f(ready()))!;
        expect((r.cancelError, r.fillError), (null, null));
        expect(broker.cancelled.toSet(), <String>{
          '2026-12-23:11',
          '2026-12-23:12',
        });
        expect((status(a), status(b)), ('CANCELLED', 'SUBMITTED'));
        expect(
          live.select('SELECT quantity FROM executions').single['quantity'],
          2,
          reason: '취소 앞 부분 체결은 그대로 적는다',
        );
        expect(store(live).openOrderCount(), 1);

        // 두 번째 깨어남 — 다시 취소 0 · 남은 것만 다시 맞춘다.
        broker.fills[killExec.yyyyMmDd] = <DailyFillRow>[
          _row('12', remaining: 0, cancelled: 5),
        ];
        final KillFollowUpReport r2 = (await f(ready()))!;
        expect((r2.cancels, r2.fillError), (null, null));
        expect(broker.cancelled, hasLength(2));
        expect(status(b), 'CANCELLED');

        // 남은 미체결 0 — 체결조회도 부르지 않는다.
        final int reads = broker.fillReads;
        final KillFollowUpReport r3 = (await f(ready()))!;
        expect((r3.cancels, r3.fills, broker.fillReads), (null, null, reads));
      },
    );

    test('🔴 던지지 않는다 — 체결조회 실패 = 의도는 그대로(장중은 UNKNOWN 으로 보내지 않는다)', () async {
      writeLiveOpening(live, clock, killOpsConfig);
      final String a = await submittedIntent(live, clock, no: '11');
      await on(live);
      final FakeOrderBroker broker = FakeOrderBroker(
        fillsError: StateError('net'),
      );
      final KillFollowUpReport r = (await followUp(
        (RunMode _) => <String, OrderBroker>{'pension': broker},
      )(ready()))!;
      expect(broker.cancelled, hasLength(1));
      expect(r.fillError, isNull);
      expect(r.fills!.unavailableAccounts, <String>['pension']);
      expect(status(a), 'SUBMITTED');
    });

    test('설정을 못 읽어도 취소는 부른다(체결 동기만 건너뜀)', () async {
      await submittedIntent(live, clock, no: '11');
      await on(live);
      final FakeOrderBroker broker = FakeOrderBroker();
      final KillFollowUpReport r = (await followUp(
        (RunMode _) => <String, OrderBroker>{'pension': broker},
      )(ready()))!;
      expect(broker.cancelled, hasLength(1));
      expect((r.fills, broker.fillReads), (null, 0));
    });

    test('브로커 묶음 · 취소 이어서 · 체결 동기가 던져도 던지지 않는다', () async {
      writeLiveOpening(live, clock, killOpsConfig);
      final String a = await submittedIntent(live, clock, no: '11');
      await on(live);
      final KillFollowUpReport none = (await followUp(
        (RunMode _) => throw StateError('brokers'),
      )(ready()))!;
      expect(none.cancelError, isStateError);
      live.execute(
        'INSERT INTO kill_switch_event(event_id, occurred_at, kind, channel, decision_id, summary) '
        "VALUES ('KS-bad', ?, 'CANCEL_REPORT', NULL, NULL, 'not json')",
        <Object?>[clock.nowUtc().toIso8601String()],
      );
      final FakeOrderBroker broker = FakeOrderBroker(
        fills: <String, List<DailyFillRow>>{
          killExec.yyyyMmDd: <DailyFillRow>[
            _row('11', remaining: 0, cancelled: 5),
          ],
        },
      );
      final KillFollowUpReport bad = (await followUp(
        (RunMode _) => <String, OrderBroker>{'pension': broker},
      )(ready()))!;
      expect(bad.cancelError, isFormatException);
      expect(status(a), 'CANCELLED', reason: '취소 이어서가 던져도 원장 맞춤은 간다');
      final String b = await submittedIntent(
        live,
        clock,
        no: '12',
        logical: 'B-2',
      );
      broker.fills[killExec.yyyyMmDd] = <DailyFillRow>[
        _row('12', remaining: 5),
        _row('12', remaining: 5),
      ];
      final KillFollowUpReport twice = (await followUp(
        (RunMode _) => <String, OrderBroker>{'pension': broker},
      )(ready()))!;
      // 🆕 R479 — 겹친 줄은 던지지 않는다: 그 주문만 열린 채로 두고 보고한다.
      expect(twice.fillError, isNull);
      expect(twice.fills!.unreadable.single.intentId, b);
      expect(status(b), 'SUBMITTED');
      // 진짜로 던지는 것(적어 둔 누적의 꼴이 깨졌다)도 여기서 멈춘다.
      live.execute(
        "UPDATE broker_orders SET raw_response = '{}' WHERE intent_id = ?",
        <Object?>[b],
      );
      final KillFollowUpReport broken = (await followUp(
        (RunMode _) => <String, OrderBroker>{'pension': broker},
      )(ready()))!;
      expect(broken.fillError, isStateError);
      expect(status(b), 'SUBMITTED');
    });

    test(
      '🆕 R325 실계좌 이어서 · 취소 거절 = 킬스위치 P0 한 건(깨어남의 실행 모드) · 그대로 = 새 행 0',
      () async {
        await submittedIntent(live, clock, no: '11');
        await on(live);
        final KillFollowUp f = followUp(
          (RunMode _) => <String, OrderBroker>{'pension': _RejectBroker()},
        );
        final KillFollowUpReport r = (await f(ready()))!;
        expect(r.cancels!.count(KillCancelOutcome.failed), 1);
        expect(
          live
              .select('SELECT code, source FROM alert_event')
              .map((Row x) => x.values),
          <List<Object?>>[
            <Object?>[
              AlertCodes.killSwitchCancelIncomplete,
              kKillSwitchAlertSource,
            ],
          ],
        );
        live.execute('DELETE FROM alert_event');
        expect((await f(ready()))!.cancels, isNull);
        expect(live.select('SELECT 1 FROM alert_event'), isEmpty);
      },
    );
  });

  test(
    '🔴 낮에 다 체결된 주문 · 장부는 아직 모름 — 킬스위치를 눌러도 거짓 P0 이 나지 않고 체결을 적는다(미결 622)',
    () async {
      writeLiveOpening(live, clock, killOpsConfig);
      final String a = await submittedIntent(live, clock, no: '11');
      final _DoneBroker broker = _DoneBroker(
        fills: <String, List<DailyFillRow>>{
          killExec.yyyyMmDd: <DailyFillRow>[
            _row('11', remaining: 0, filled: 5),
          ],
        },
      );
      final Map<String, OrderBroker> brokers = <String, OrderBroker>{
        'pension': broker,
      };
      final KillCommandResult r = await store(live).activateLocal(
        commandId: 'kill-622',
        payloadDigest: 'd',
        brokers: brokers,
        channel: 'app',
        mode: RunMode.live,
      );
      expect(r.activation!.report.items, isEmpty);
      expect(r.cancelAlerts, isEmpty);
      expect(live.select('SELECT 1 FROM alert_event'), isEmpty);
      expect(status(a), 'SUBMITTED');

      final KillFollowUpReport f = (await followUp((RunMode _) => brokers)(
        ready(),
      ))!;
      expect((f.cancelError, f.fillError), (null, null));
      expect(status(a), 'FILLED');
      expect(live.select('SELECT 1 FROM alert_event'), isEmpty);
      expect(store(live).openOrderCount(), 0);
    },
  );

  group('회차 앞 갈고리', () {
    const CommandConsumeReport report = CommandConsumeReport(pulled: 7);

    test('소비 → 이어서 차례 · 소비 보고 그대로 · 소비 없음 = 이어서만', () async {
      final List<String> order = <String>[];
      Future<KillFollowUpReport?> f(EngineReady _) async {
        order.add('follow');
        return null;
      }

      final CommandConsumeReport? r = await withKillFollowUp((
        EngineReady _,
      ) async {
        order.add('commands');
        return report;
      }, f)(ready());
      expect(r!.pulled, 7);
      expect(order, <String>['commands', 'follow']);
      order.clear();
      expect(await withKillFollowUp(null, f)(ready()), isNull);
      expect(order, <String>['follow']);
    });

    test('🔴 소비가 던져도 이어서는 돌고 · 던진 것은 그대로(주문 잡 막기 = 엔진)', () async {
      int followed = 0;
      await expectLater(
        withKillFollowUp((EngineReady _) async => throw StateError('pull'), (
          EngineReady _,
        ) async {
          followed++;
          return null;
        })(ready()),
        throwsStateError,
      );
      expect(followed, 1);
    });

    Future<CommandConsumeReport?> viewerKill(
      OrderBroker broker, {
      List<RunMode>? asked,
    }) {
      live.execute(
        'INSERT INTO sync_state(target, last_ok_at, status, operator_epoch, updated_at) '
        "VALUES ('SUPABASE', NULL, 'OK', 3, 'u0')",
      );
      final _Reader reader = _Reader()
        ..rows = <Map<String, Object?>>[
          <String, Object?>{
            'command_id': '00000000-0000-4000-8000-000000000001',
            'kind': 'KILL_SWITCH_ACTIVATE',
            'payload': const <String, Object?>{},
            'issued_by_device': 'viewer-ios-1',
            'nonce': 'n' * 32,
            'requested_at': '2026-12-23T01:01:00+00:00',
            'expires_at': '2026-12-24T00:00:00+00:00',
            'owner_uid': 'uid-owner',
            'run_mode': 'LIVE',
            'operating_mode': 'AUTO_TRADE',
            'lease_epoch': 3,
          },
        ];
      return commandConsumeHookOf(
        reader: reader,
        pusher: _Pusher(),
        leaseRemote: (Database _) => _Valid(),
        deviceId: 'op-1',
        trusted: FixedTrusted(clock),
        clock: clock,
        calendars: calendars(),
        killBrokersOf: (RunMode m) {
          asked?.add(m);
          return <String, OrderBroker>{'pension': broker};
        },
      )!(ready());
    }

    test('🔴 뷰어 발동 = 폰 버튼과 같은 실계좌 브로커로 취소', () async {
      await submittedIntent(live, clock, no: '11');
      final FakeOrderBroker broker = FakeOrderBroker();
      final List<RunMode> asked = <RunMode>[];
      final CommandConsumeReport? r = await viewerKill(broker, asked: asked);
      expect(r!.killSwitchExecuted, 1);
      expect(asked, <RunMode>[RunMode.live]);
      expect(broker.cancelled, <String>['2026-12-23:11']);
      // 🆕 R325 — 다 접수 = 경보 0.
      expect(live.select('SELECT 1 FROM alert_event'), isEmpty);
    });

    test('🆕 R325 뷰어 발동 · 취소 거절 = 킬스위치 P0 한 건(명령의 실행 모드)', () async {
      await submittedIntent(live, clock, no: '11');
      final CommandConsumeReport? r = await viewerKill(_RejectBroker());
      expect(r!.killSwitchExecuted, 1);
      expect(
        live
            .select('SELECT code, level FROM alert_event')
            .map((Row x) => x.values),
        <List<Object?>>[
          <Object?>[AlertCodes.killSwitchCancelIncomplete, 'P0'],
        ],
      );
    });
  });

  test(
    '🔴 KIS 부품 = 프로세스에 하나 — 앱 lib 에서 세션을 만드는 자리는 한 곳(유량 문 · 토큰이 앱키 하나에 하나)',
    () {
      // 만드는 줄 = `KisSessions(` — 생성자 선언(`KisSessions({`) · 주석은 아니다.
      final RegExp makes = RegExp(r'(?<![\w.])KisSessions\((?!\{)');
      final List<File> sources = Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((File f) => f.path.endsWith('.dart'))
          .toList();
      expect(sources.length, greaterThan(50));
      final List<String> made = sources
          .expand(
            (File f) => f
                .readAsLinesSync()
                .where((String l) => !l.trimLeft().startsWith('//'))
                .where(makes.hasMatch)
                .map((String _) => f.path.replaceAll(r'\', '/')),
          )
          .toList();
      expect(made, <String>['lib/platform/bootstrap.dart']);
    },
  );
}
