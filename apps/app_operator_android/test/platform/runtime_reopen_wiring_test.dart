// 🆕 미결 294 ⓒ(설계 13 §8 R375) — 첫 열기가 실패한 프로세스가 깨어남 · 당김에 실행 묶음을 다시 연다(채널은 흉내 · 원장은 실 SQLite).
//
// 🔴 잡는 것: 풀리면 같은 프로세스에서 화면 상태 · 리스 원천 · 명령 당김이 산다 · 못 열면 지금과 같은 글자 · 두 번 열지 않는다 · 붙이기는
//    한 번 · 은퇴한 폰은 FGS 를 다시 세우지 않는다.

import 'dart:io';

import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_runtime_slot.dart';
import 'package:app_operator_android/engine/command_pull.dart'
    show CommandPullCadence;
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/platform/platform.dart';
import 'package:core_engine/core_engine.dart'
    show LeaseGate, LeaseVerdict, OrderStop;
import 'package:data_sync/data_sync.dart'
    show CommandOpenReader, CommandOpenResult, OpsPushResult, OpsPusher;
import 'package:domain_contracts/domain_contracts.dart'
    show
        CommandReadLimits,
        DecisionReasonCodes,
        EngineWakeText,
        LedgerFile,
        LedgerOpenRefusalText,
        OperatingMode,
        RunMode;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import '../engine/support.dart';

const MethodChannel _ch = MethodChannel(OperatorChannelNames.ops);
const String _device = '0f8fad5b-d9cb-469f-a165-70867728950e';

/// Kotlin 흉내 — 띄운 알림 · 서비스 · 던질 메서드.
class _Native {
  _Native(this.root);

  final Directory root;
  final List<Map<Object?, Object?>> posted = <Map<Object?, Object?>>[];
  final Set<String> fails = <String>{};
  bool service = false;
  String? device;

  String get text => posted.last['text']! as String;

  Future<Object?> handle(MethodCall c) async {
    if (fails.contains(c.method)) throw PlatformException(code: c.method);
    switch (c.method) {
      case 'paths':
        return <String, Object?>{
          'files': '${root.path}/files',
          'noBackup': '${root.path}/no_backup',
        };
      case 'postFgs':
        posted.add(c.arguments as Map<Object?, Object?>);
        service = true;
      case 'startService':
        service = true;
      case 'stopService':
        service = false;
      case 'deviceId':
        return device;
      case 'arm':
        return true;
    }
    return null;
  }
}

class _Reader implements CommandOpenReader {
  int calls = 0;
  @override
  Future<CommandOpenResult> open({
    int limit = CommandReadLimits.openMax,
  }) async {
    calls++;
    return CommandOpenResult.rows(const <Map<String, Object?>>[]);
  }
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

class _Held implements LeaseGate {
  LeaseVerdict verdict = LeaseVerdict.valid;

  @override
  Future<LeaseVerdict> check() async => verdict;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDownAll(deleteTempDirs);

  late Directory engineDir;
  late FakeClock clock;
  late _Native native;
  late LedgerRefusal refusal;
  late int opens;
  late List<OperatorRuntime> attached;

  void install(Future<Object?> Function(MethodCall)? h) =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_ch, h);

  setUp(() {
    final Directory root = tempLedgerDir();
    engineDir = Directory('${root.path}/no_backup/engine')
      ..createSync(recursive: true);
    clock = FakeClock(DateTime.now().toUtc());
    native = _Native(root);
    install(native.handle);
    refusal = LedgerRefusal(null);
    addTearDown(refusal.dispose);
    opens = 0;
    attached = <OperatorRuntime>[];
  });
  tearDown(() => install(null));

  void sql(LedgerFile f, String text) {
    final Database db = sqlite3.open('${engineDir.path}/${f.fileName}');
    try {
      db.execute(text);
    } finally {
      db.close();
    }
  }

  void seed({bool live = false}) {
    final LedgerFiles f = openFiles(engineDir, clock);
    writeSimMode(f.sim, clock, committed: OperatingMode.autoTrade);
    f.close();
    if (live) writeLiveMode(engineDir, clock).close();
  }

  void spoil([LedgerFile f = LedgerFile.sim]) =>
      sql(f, 'PRAGMA application_id = 1');
  void heal([LedgerFile f = LedgerFile.sim]) =>
      sql(f, 'PRAGMA application_id = ${f.applicationId}');

  /// 자리 하나 — [open] 없음 = 운영 앱의 여는 함수 그대로.
  OperatorRuntimeSlot slotOf([OperatorRuntimeOpener? open]) {
    final OperatorRuntimeSlot s = OperatorRuntimeSlot(({
      void Function(LedgerOpenRefused refused)? onRefused,
    }) {
      opens++;
      return open == null
          ? openOperatorRuntime(platform: AndroidOps(), onRefused: onRefused)
          : open(onRefused: onRefused);
    })..whenOpen(attached.add);
    addTearDown(() => s.runtime?.files.close());
    return s;
  }

  /// main() 의 첫 열기 — 거부면 화면에 알린다.
  Future<void> first(OperatorRuntimeSlot s) async {
    try {
      await s.ensure();
    } on LedgerOpenRefused catch (r) {
      refusal.value = r;
    } on Object {
      // 빈 화면.
    }
  }

  Future<OperatorEngineHost> start(
    OperatorRuntimeSlot s, {
    CommandPullCadenceOf? cadence,
  }) async => (await startOperatorPlatform(
    slot: s,
    refusal: refusal,
    platform: AndroidOps(),
    pullCadence: cadence,
  ))!;

  /// 기다릴 손잡이가 없는 깨어남(당김이 잇는 것)이 끝날 때까지.
  Future<void> until(bool Function() done) async {
    for (int i = 0; i < 500 && !done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(done(), isTrue);
  }

  test('🔴 거부 → 풀림 → 같은 프로세스에서 화면 상태가 산다 · 한 번만 열고 한 번만 붙인다', () async {
    seed();
    spoil();
    final OperatorRuntimeSlot s = slotOf();
    await first(s);
    final OperatorEngineHost h = await start(s);
    expect(native.posted, hasLength(1));
    expect(native.text, contains(LedgerOpenRefusalText.keepData));

    // 아직 막혀 있다 — 같은 글자 · 다시 띄우지 않는다.
    await h.wakeNow();
    expect(opens, 2);
    expect(native.posted, hasLength(1));
    expect(refusal.value?.code, 'LEDGER_NOT_OURS');
    expect(attached, isEmpty);

    heal();
    await h.wakeNow();
    final OperatorRuntime rt = attached.single;
    expect(s.runtime, same(rt));
    expect(refusal.value, isNull);
    expect(rt.view.value?.flags.runMode, RunMode.simInternal);
    expect(rt.view.value?.db, same(rt.files.sim), reason: '원장 연결은 하나');
    expect(native.text, isNot(contains(LedgerOpenRefusalText.keepData)));
    expect(native.text, isNot(contains(EngineWakeText.stale)));

    // 화면 동작 뒤 깨어남 창구도 붙었다 · 더 열지 않는다.
    rt.view.value = null;
    await rt.wakeNow();
    expect(rt.view.value, isNotNull);
    expect(opens, 3);
    expect(attached, hasLength(1));
  });

  test('🔴 리스 원천 · 명령 당김 · 신뢰 시각 = 다시 연 묶음의 것', () async {
    seed(live: true);
    // 실전 기동 준비 = 승인 판 + 그 판의 실전 개시 결정(커밋이 남기는 꼴) · 원격 소비의 앞 조건 = 그 원장의 서버 세대.
    sql(
      LedgerFile.live,
      "INSERT INTO config_versions (config_hash, created_at, content, approved) VALUES ('cfg-ok', 't', '{}', 1)",
    );
    sql(
      LedgerFile.live,
      'INSERT INTO decision_log (decision_id, created_at, trade_date, mode, kind, strategy_id, reason, reason_code, '
      "config_hash) VALUES ('LIVEOPEN-1', 't', '2026-12-22', 'LIVE', 'MANUAL', 'P0S', 'x', "
      "'${DecisionReasonCodes.openingBalance}', 'cfg-ok')",
    );
    sql(
      LedgerFile.live,
      "INSERT INTO sync_state(target, last_ok_at, status, operator_epoch, updated_at) VALUES ('SUPABASE', NULL, 'OK', 3, 'u0')",
    );
    spoil();
    final _Reader reader = _Reader();
    final _Held lease = _Held();
    int leases = 0;
    int measured = 0;
    final OperatorRuntimeSlot s = slotOf(({
      void Function(LedgerOpenRefused refused)? onRefused,
    }) async {
      final LedgerFiles files;
      try {
        files = openFiles(engineDir, clock);
      } on LedgerOpenRefused catch (r) {
        onRefused?.call(r);
        return null;
      }
      return OperatorRuntime(
        files: files,
        clock: clock,
        deviceId: _device,
        leaseRemote: (_) {
          leases++;
          return lease;
        },
        commandOpen: reader,
        opsPusher: _Pusher(),
        refreshTrusted: () async {
          measured++;
          return false;
        },
      );
    });
    await first(s);
    final List<Future<void> Function()> pulls = <Future<void> Function()>[];
    final OperatorEngineHost h = await start(
      s,
      cadence: (Future<void> Function() pull) {
        pulls.add(pull);
        return CommandPullCadence(pull);
      },
    );
    await h.wakeNow();
    expect(<int>[leases, reader.calls, measured], <int>[0, 0, 0]);
    heal();
    await h.wakeNow();
    expect(attached.single.view.value?.flags.runMode, RunMode.live);
    expect(leases, greaterThan(0));
    expect(reader.calls, 1);
    expect(measured, 1);
    await pulls.single();
    expect(reader.calls, 2, reason: '당김도 같은 묶음으로');
    expect(measured, 2, reason: '신뢰 시각을 아직 모르면 당김이 먼저 잰다');
    // 🆕 R484(미결 693 ⓑ) — 깨어남 · 당김의 명령 확인이 홈 큰 카드가 말할 까닭을 남기고, 다시 쥐면 걷는다.
    final OperatorRuntime rt = attached.single;
    expect(rt.commandStop.value, isNull);
    lease.verdict = LeaseVerdict.invalid;
    await pulls.single();
    expect(rt.commandStop.value, OrderStop.leaseRefused);
    lease.verdict = LeaseVerdict.valid;
    await h.wakeNow();
    expect(rt.commandStop.value, isNull);
  });

  test('🔴 앱을 다시 앞으로(당김) — FGS 가 살아 있으면 깨어남이 오지 않는다 → 당김이 다시 연다', () async {
    seed();
    spoil();
    final OperatorRuntimeSlot s = slotOf();
    await first(s);
    final List<Future<void> Function()> pulls = <Future<void> Function()>[];
    await start(
      s,
      cadence: (Future<void> Function() pull) {
        pulls.add(pull);
        return CommandPullCadence(pull);
      },
    );
    await pulls.single();
    await until(() => opens == 2);
    await pumpEventQueue();
    expect(native.posted, hasLength(1), reason: '못 열면 조용히 그대로');
    heal();
    await pulls.single();
    await until(() => attached.isNotEmpty && refusal.value == null);
    await until(() => attached.single.view.value != null);
    expect(opens, 3);
  });

  test('원장이 아닌 실패(폴더) = «새로 쓰지 못함» · 거부라고 하지 않는다 → 풀리면 산다', () async {
    seed();
    native.fails.add('paths');
    final OperatorRuntimeSlot s = slotOf();
    await first(s);
    final OperatorEngineHost h = await start(s);
    expect(native.posted, isEmpty);
    await h.wakeNow();
    expect(refusal.value, isNull);
    expect(native.text, contains(EngineWakeText.stale));
    native.fails.clear();
    await h.wakeNow();
    expect(attached.single.view.value, isNotNull);
    expect(native.text, isNot(contains(EngineWakeText.stale)));
  });

  test('🔴 다시 열기의 거부 = 화면 먼저 · 알림을 못 띄워도 그 까닭이 그대로 나간다', () async {
    seed();
    spoil();
    native.fails.add('postFgs');
    final WakeHandler h = hostWakeHandler(
      ops: AndroidOps(),
      calendars: calendars(),
      fgs: () => FgsPresenter(AndroidOps().postFgs),
      slot: slotOf(),
      refusal: refusal,
    );
    final WakeEvent e = WakeEvent(
      reason: WakeReason.alarm,
      firedAtUtc: DateTime.fromMillisecondsSinceEpoch(1, isUtc: true),
    );
    await expectLater(h(e), throwsA(isA<LedgerOpenRefused>()));
    expect(refusal.value?.file, LedgerFile.sim);
    native.fails.clear();
    await expectLater(h(e), throwsA(isA<LedgerOpenRefused>()));
    expect(native.text, contains(LedgerOpenRefusalText.keepData));
    expect(native.text, isNot(contains(EngineWakeText.stale)));
  });

  test('🔴 다시 열었는데 실전 원장이 거부됨 = 묶음은 서고 거부는 실전 것 → 풀리면 실전 화면', () async {
    seed(live: true);
    spoil();
    spoil(LedgerFile.live);
    final OperatorRuntimeSlot s = slotOf();
    await first(s);
    final OperatorEngineHost h = await start(s);
    expect(refusal.value?.file, LedgerFile.sim);
    heal();
    await h.wakeNow();
    expect(attached, hasLength(1));
    expect(refusal.value?.file, LedgerFile.live);
    expect(attached.single.view.value, isNull);
    heal(LedgerFile.live);
    await h.wakeNow();
    expect(refusal.value, isNull);
    expect(attached.single.view.value?.flags.runMode, RunMode.live);
    expect(attached, hasLength(1));
  });

  test('🔴 은퇴한 폰 — 늦게 열려도 알람 · FGS 를 내린다(다시 세우지 않는다)', () async {
    seed(live: true);
    final Database live = sqlite3.open(
      '${engineDir.path}/${LedgerFile.live.fileName}',
    );
    live.execute(
      'INSERT INTO migration_run (run_id, kind, role, device_id, operator_epoch, decision_id, started_at) '
      "VALUES ('mig-1', 'PLAN', 'OLD_DEVICE', ?, 1, 'd', '2026-11-15T01:00:00.000Z')",
      <Object?>[_device],
    );
    int m = 0;
    for (final String step in <String>[
      'FREEZE',
      'ORDERS_CLEARED',
      'RECON_ZERO',
      'BACKUP_CHECKSUM',
      'DEMOTED',
      'KEYS_DELETED',
      'RETIRED',
      'SERVICE_STOPPED',
    ]) {
      for (final String state in <String>['ENTERED', 'DONE']) {
        live.execute(
          "INSERT INTO migration_step (run_id, step, state, detail_json, at) VALUES ('mig-1', ?, ?, NULL, ?)",
          <Object?>[
            step,
            state,
            '2026-11-15T01:${(m++).toString().padLeft(2, '0')}:00.000Z',
          ],
        );
      }
    }
    live.close();
    spoil();
    native.device = _device;
    final OperatorRuntimeSlot s = slotOf();
    await first(s);
    final OperatorEngineHost h = await start(s);
    expect(h.retired, isFalse);
    heal();
    await h.wakeNow();
    expect(attached, hasLength(1));
    expect(h.retired, isTrue);
    expect(native.service, isFalse);
    await h.wakeNow();
    expect(native.service, isFalse);
  });
}
