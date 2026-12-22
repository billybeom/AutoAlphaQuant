// 🆕 미결 449 ⓐⓑ(설계 13 §8 R380) — 다음 알람이 걸리지 않은 것을 말한다: 상시 알림(표면) · 호스트(실패 · 다시 걸림 · 은퇴 · 달력 끝) ·
// 실제 조립(감시 보드까지 · 채널은 «기억하는» Kotlin 흉내 · 원장은 실 SQLite).

import 'dart:io';

import 'package:app_operator_android/app/operator_ops_status.dart';
import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_runtime_slot.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/platform/platform.dart';
import 'package:core_engine/core_engine.dart'
    show AnchoredTrustedClock, Market, frozenExchangeCalendar;
import 'package:core_engine/testing.dart' show MemorySecretVault;
import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:trading_runtime/trading_runtime.dart';

import '../engine/support.dart';

const MethodChannel _ch = MethodChannel(OperatorChannelNames.ops);

/// Kotlin 흉내 — 띄운 알림 · 던질 메서드 · 알림을 띄우면 서비스가 선다.
class _Native {
  _Native([this.root]);

  final Directory? root;
  final List<String> log = <String>[];
  final List<String> texts = <String>[];
  final Set<String> fails = <String>{};
  Map<Object?, Object?>? last;
  int armed = -1;
  bool service = false;

  Future<Object?> handle(MethodCall c) async {
    log.add(c.method);
    if (fails.contains(c.method)) throw PlatformException(code: c.method);
    switch (c.method) {
      case 'paths':
        return <String, Object?>{
          'files': '${root!.path}/files',
          'noBackup': '${root!.path}/no_backup',
        };
      case 'postFgs':
        last = c.arguments as Map<Object?, Object?>;
        texts.add(last!['text']! as String);
        service = true;
      case 'lastFgs':
        return last;
      case 'clearFgs':
        last = null;
      case 'startService':
        service = true;
      case 'stopService':
        service = false;
      case 'arm':
        armed =
            ((c.arguments as Map<Object?, Object?>)['items']! as List).length;
        return true;
    }
    return null;
  }

  int count(String method) => log.where((String m) => m == method).length;
}

final JobCalendars _cals = JobCalendars(
  kr: frozenExchangeCalendar(Market.kr),
  us: frozenExchangeCalendar(Market.us),
);

const FgsStatus _ok = FgsStatus(
  runMode: RunMode.live,
  operatingMode: OperatingMode.autoTrade,
  level: UiLevel.ok,
);
const FgsStatus _stopped = FgsStatus(
  runMode: RunMode.live,
  operatingMode: OperatingMode.autoTrade,
  level: UiLevel.blocked,
  headline: '킬스위치',
);
const FgsStatus _p0 = FgsStatus(
  runMode: RunMode.live,
  operatingMode: OperatingMode.autoTrade,
  level: UiLevel.act,
  headline: '확인할 일',
  p0AlertId: 'a1',
);
const ({RunMode run, OperatingMode op}) _live = (
  run: RunMode.live,
  op: OperatingMode.autoTrade,
);
const AlarmTrouble _notSet = AlarmTrouble(notSet: true);

WakeEvent _wake([WakeReason r = WakeReason.alarm]) => WakeEvent(
  reason: r,
  firedAtUtc: DateTime.fromMillisecondsSinceEpoch(1, isUtc: true),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDownAll(deleteTempDirs);

  late _Native native;

  void install(Future<Object?> Function(MethodCall)? h) =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_ch, h);

  setUp(() {
    native = _Native();
    install(native.handle);
  });
  tearDown(() => install(null));

  final FgsNotice alarm = buildFgsAlarmNotice(mode: _live);
  final FgsNotice normal = buildFgsNotice(_ok);

  group('상시 알림 표면', () {
    late List<FgsNotice> sent;
    late FgsPresenter f;
    setUp(() {
      sent = <FgsNotice>[];
      f = FgsPresenter((FgsNotice n) async => sent.add(n), clear: () async {});
    });

    test('🔴 «정상»이 서 있으면 알람 글자로 바뀌고 · 다시 걸리면 «정상»으로 돌아온다', () async {
      await f.show(_ok);
      await f.showAlarms(_notSet);
      await f.showAlarms(_notSet);
      await f.showAlarms(AlarmTrouble.none);
      expect(sent, <FgsNotice>[normal, alarm, normal]);
    });

    test('🔴 걸리지 않은 동안 상태를 다시 띄워도 «정상»이 스치지 않는다 · 모드 표지는 그 상태 것', () async {
      await f.show(_ok);
      await f.showAlarms(_notSet);
      sent.clear();
      expect(await f.show(_ok), isFalse);
      await f.show(
        const FgsStatus(
          runMode: RunMode.simInternal,
          operatingMode: OperatingMode.autoTrade,
          level: UiLevel.ok,
        ),
      );
      expect(sent, <FgsNotice>[
        buildFgsAlarmNotice(
          mode: (run: RunMode.simInternal, op: OperatingMode.autoTrade),
        ),
      ]);
    });

    test('🔴 다음 시각을 못 정한 작업이 있어도 말한다', () async {
      await f.show(_ok);
      await f.showAlarms(const AlarmTrouble(unplanned: <String>['kr_order']));
      expect(sent.last, alarm);
    });

    test('🔴 더 무거운 알림(P0 · 멈춤 · 원장 거부)은 덮지 않는다 · 풀리면 그때 말한다', () async {
      final FgsNotice refused = buildFgsLedgerRefusedNotice(
        guide: LedgerOpenRefusalText.askSupport,
        code: LedgerOpenRefusalCodes.notOurs,
      );
      final List<(Future<void> Function(), FgsNotice)> heavy =
          <(Future<void> Function(), FgsNotice)>[
            (() => f.show(_stopped), buildFgsNotice(_stopped)),
            (() => f.show(_p0), buildFgsNotice(_p0)),
            (() => f.showNotice(refused), refused),
          ];
      for (final (Future<void> Function() show, FgsNotice n) in heavy) {
        // 먼저 서 있던 무거운 것.
        await f.showAlarms(AlarmTrouble.none);
        await show();
        sent.clear();
        await f.showAlarms(_notSet);
        expect(sent, isEmpty, reason: '$n');
        // 뒤에 온 무거운 것.
        await f.show(_ok);
        expect(sent, <FgsNotice>[alarm], reason: '$n');
        await show();
        expect(sent.last, n);
      }
    });

    test(
      '«상태를 새로 쓰지 못했다»보다 앞선다 · 모드 = 그 깨어남이 말한 것 · 다시 걸리면 그 글이 남는다',
      () async {
        final FgsNotice stale = buildFgsWakeStaleNotice();
        await f.show(_ok);
        await f.showAlarms(_notSet);
        await f.showStale(stale, ledgerOpened: false);
        expect(sent.last, buildFgsAlarmNotice(), reason: '모드 모름');
        await f.showStale(
          buildFgsWakeStaleNotice(mode: _live),
          ledgerOpened: true,
          mode: _live,
        );
        expect(sent.last, alarm);
        await f.showAlarms(AlarmTrouble.none);
        expect(sent.last, buildFgsWakeStaleNotice(mode: _live));
      },
    );

    test(
      '🔴 이 프로세스가 아직 아무것도 말하지 않았으면(온보딩 전 · 첫 깨어남 전) 먼저 띄우지 않는다 · 첫 상태가 함께 말한다',
      () async {
        expect(await f.showAlarms(_notSet), isFalse);
        expect(sent, isEmpty);
        await f.clear();
        await f.showAlarms(const AlarmTrouble(unplanned: <String>['kr_order']));
        expect(sent, isEmpty, reason: '걷은 뒤(온보딩 미완)도 그대로');
        await f.show(_ok);
        expect(sent, <FgsNotice>[alarm]);
      },
    );

    test('띄우기가 실패하면 다음 부름이 다시 띄운다', () async {
      bool fail = false;
      final FgsPresenter p = FgsPresenter((FgsNotice n) async {
        if (fail) throw StateError('채널');
        sent.add(n);
      });
      await p.show(_ok);
      fail = true;
      await expectLater(p.showAlarms(_notSet), throwsStateError);
      fail = false;
      await p.showAlarms(_notSet);
      expect(sent, <FgsNotice>[normal, alarm]);
    });
  });

  group('엔진 호스트', () {
    late List<AlarmTrouble> told;

    OperatorEngineHost host({
      DateTime? now,
      CommandPullHandler? pull,
      void Function(AlarmTrouble t)? onAlarms,
    }) {
      told = <AlarmTrouble>[];
      late final OperatorEngineHost h;
      return h = OperatorEngineHost(
        ops: AndroidOps(),
        calendars: _cals,
        channelNames: kOpsChannelNames,
        nowUtc: () => now ?? DateTime.utc(2026, 12, 22, 0, 30),
        onWake: (_) => h.fgs.show(_ok),
        onPull: pull,
        onAlarms: onAlarms ?? told.add,
      );
    }

    test('🔴 재무장이 던지면 말하고 · 다음 깨어남에서 다시 걸리면 풀린다', () async {
      final OperatorEngineHost h = host();
      await h.handleWake(_wake());
      expect(native.texts, <String>[normal.text]);
      expect(h.alarms, AlarmTrouble.none);
      native.fails.add('arm');
      await expectLater(
        h.handleWake(_wake()),
        throwsA(isA<PlatformException>()),
      );
      expect(native.texts, <String>[normal.text, alarm.text]);
      expect(h.alarms, _notSet);
      expect(native.log.last, 'idle', reason: 'CPU 는 놓는다');
      native.fails.clear();
      await h.handleWake(_wake());
      expect(native.texts, <String>[normal.text, alarm.text, normal.text]);
      expect(told, <AlarmTrouble>[
        AlarmTrouble.none,
        _notSet,
        AlarmTrouble.none,
      ]);
    });

    test(
      '🔴 알람이 없으면 알람 깨어남도 없다 → 앱을 앞으로 가져올 때(명령 당김) · 화면 동작 뒤에 다시 건다',
      () async {
        for (final bool pull in <bool>[true, false]) {
          native = _Native();
          install(native.handle);
          final OperatorEngineHost h = host(pull: () async => false);
          native.fails.add('arm');
          await expectLater(h.handleWake(_wake()), throwsA(anything));
          Future<void> again() => pull ? h.pullNow() : h.wakeNow();
          await again();
          expect(h.alarms, _notSet, reason: '또 실패 = 던지지 않고 그대로');
          expect(native.last!['text'], alarm.text);
          native.fails.clear();
          await again();
          expect(h.alarms, AlarmTrouble.none);
          expect(native.last!['text'], normal.text);
          // 걸린 뒤에는 다시 걸지 않는다(지금과 같다).
          final int before = native.count('arm');
          await again();
          expect(native.count('arm'), before);
        }
      },
    );

    test('🔴 은퇴한 기기의 빈 알람 목록 = 실패가 아니다 · 비우기가 던져도 FGS 를 다시 세우지 않는다', () async {
      final OperatorEngineHost h = host();
      native.fails.add('arm');
      await expectLater(h.handleWake(_wake()), throwsA(anything));
      expect(h.alarms, _notSet);
      native.fails.clear();
      await h.retire();
      expect(h.alarms, AlarmTrouble.none);
      expect(native.service, isFalse);
      expect(native.armed, 0);
      final int posts = native.texts.length;
      expect((await h.rearm()).items, isEmpty);
      expect(h.alarms, AlarmTrouble.none);
      native.fails.add('arm');
      await expectLater(h.rearm(), throwsA(anything));
      expect(h.alarms, AlarmTrouble.none);
      expect(native.texts, hasLength(posts));
      expect(native.service, isFalse);
      expect(told.last, AlarmTrouble.none);
    });

    test('🔴 거는 사이 은퇴했으면 그 실패를 말하지 않는다(내린 FGS 를 다시 세우지 않는다)', () async {
      final OperatorEngineHost h = host();
      await h.handleWake(_wake());
      final int posts = native.texts.length;
      native.fails.add('arm');
      final Future<void> late = expectLater(h.rearm(), throwsA(anything));
      native.fails.clear();
      await h.retire();
      await late;
      expect(h.alarms, AlarmTrouble.none);
      expect(told.last, AlarmTrouble.none);
      expect(native.texts, hasLength(posts));
      expect(native.service, isFalse);
    });

    test('🔴 달력 범위 밖 = 걸 수 있는 것은 걸고 · 못 정한 작업을 넘긴다 · 상시 알림도 말한다', () async {
      // 2027-12-02 — 월말 계획(2028-01 첫 세션)만 정하지 못한다.
      final OperatorEngineHost h = host(now: DateTime.utc(2027, 12, 2, 1));
      await h.handleWake(_wake());
      expect(h.alarms, const AlarmTrouble(unplanned: ['monthly_rebalance']));
      expect(h.alarms.notSet, isFalse);
      expect(native.armed, kJobTable.length - 1);
      expect(native.texts, <String>[normal.text, alarm.text]);
      // 달력이 다 끝난 뒤 = 전부.
      final OperatorEngineHost late = host(now: DateTime.utc(2028, 2));
      await late.handleWake(_wake());
      expect(late.alarms.unplanned, kJobTable.map((JobSpec s) => s.job));
      expect(native.armed, 0);
      // 못 정한 작업은 앱을 다시 열어도 풀리지 않는다 → 당김마다 다시 걸지 않는다.
      final int before = native.count('arm');
      await late.wakeNow();
      expect(native.count('arm'), before);
    });

    test('못 정한 작업이 있는데 거는 일도 실패 = 둘 다 넘긴다', () async {
      final OperatorEngineHost h = host(now: DateTime.utc(2027, 12, 2, 1));
      native.fails.add('arm');
      await expectLater(h.rearm(), throwsA(isA<PlatformException>()));
      expect(
        h.alarms,
        const AlarmTrouble(notSet: true, unplanned: ['monthly_rebalance']),
      );
    });

    test('🔴 말하기가 실패해도 알람은 걸린 것 — 재무장이 던지지 않는다 · 원래 실패가 그대로 나간다', () async {
      final OperatorEngineHost h = host(
        onAlarms: (_) => throw StateError('받는 곳'),
      );
      await h.handleWake(_wake());
      native.fails.addAll(<String>['arm', 'postFgs']);
      await expectLater(
        h.rearm(),
        throwsA(
          isA<PlatformException>().having(
            (PlatformException e) => e.code,
            'code',
            'arm',
          ),
        ),
      );
      native.fails.remove('arm');
      expect((await h.rearm()).items, hasLength(kJobTable.length));
      expect(h.alarms, AlarmTrouble.none);
    });
  });

  group('🔴 실제 조립(startOperatorPlatform) — 상시 알림 · 감시 보드가 같은 말', () {
    late Directory engineDir;
    late FakeClock clock;
    late LedgerRefusal refusal;

    setUp(() {
      final Directory root = tempLedgerDir();
      engineDir = Directory('${root.path}/no_backup/engine')
        ..createSync(recursive: true);
      clock = FakeClock(DateTime.now().toUtc());
      native = _Native(root);
      install(native.handle);
      refusal = LedgerRefusal(null);
      addTearDown(refusal.dispose);
      final LedgerFiles f = openFiles(engineDir, clock);
      writeSimMode(f.sim, clock, committed: OperatingMode.autoTrade);
      f.close();
    });

    AnchoredTrustedClock offline() => operatorTrustedClock(
      http: MockClient((_) async => http.Response('', 500)),
      vault: MemorySecretVault(),
    );

    OperatorRuntime runtime() {
      final LedgerFiles files = openFiles(engineDir, clock);
      addTearDown(files.close);
      return OperatorRuntime(files: files, clock: clock, trusted: offline());
    }

    test('실패 → 보드 맨 앞 행 + 상시 알림 → 다시 걸림 = 둘 다 사라진다', () async {
      final OperatorRuntime rt = runtime();
      final OperatorEngineHost h = (await startOperatorPlatform(
        runtime: rt,
        refusal: refusal,
        platform: AndroidOps(),
      ))!;
      await h.wakeNow();
      final OperatorOpsStatusRepository repo = OperatorOpsStatusRepository(rt);
      Iterable<String> codes(WatchdogBoardVm b) =>
          b.rows.map((WatchdogCheck r) => r.stateCode);
      expect(codes(await repo.board()), isNot(contains('ALARM_NOT_SET')));

      native.fails.add('arm');
      await expectLater(h.handleWake(_wake()), throwsA(anything));
      expect(native.last!['text'], endsWith(EngineWakeText.alarmNotSet));
      expect(native.last!['link'], AppRoutes.opsWatchdog);
      expect(codes(await repo.board()).first, 'ALARM_NOT_SET');

      native.fails.clear();
      await h.pullNow();
      expect(native.last!['text'], isNot(contains(EngineWakeText.alarmNotSet)));
      expect(codes(await repo.board()), isNot(contains('ALARM_NOT_SET')));
    });

    test(
      '🔴 호스트가 서지 못해도(첫 깨어남 0 = 화면 상태 없음) 상시 알림을 눌러 온 보드가 비어 있지 않다',
      () async {
        final OperatorRuntime rt = runtime();
        native.fails.add('arm');
        await expectLater(
          startOperatorPlatform(
            runtime: rt,
            refusal: refusal,
            platform: AndroidOps(),
          ),
          throwsA(isA<PlatformException>()),
        );
        expect(native.last!['text'], endsWith(EngineWakeText.alarmNotSet));
        expect(rt.view.value, isNull);
        final WatchdogBoardVm b = await OperatorOpsStatusRepository(rt).board();
        expect(b.rows.single.stateCode, 'ALARM_NOT_SET');
        expect(b.emptyLabel, isNull);
      },
    );

    test('뒤에 열린 실행 묶음도 이미 난 탈을 안다(늦게 붙어도 보드가 말한다)', () async {
      OperatorRuntime? opened;
      final OperatorRuntimeSlot slot = OperatorRuntimeSlot(
        ({void Function(LedgerOpenRefused refused)? onRefused}) async => opened,
      );
      final OperatorEngineHost h = (await startOperatorPlatform(
        slot: slot,
        refusal: refusal,
        platform: AndroidOps(),
      ))!;
      native.fails.add('arm');
      await expectLater(h.rearm(), throwsA(anything));
      opened = runtime();
      await slot.ensure();
      expect(slot.runtime!.alarms.value, _notSet);
    });
  });
}
