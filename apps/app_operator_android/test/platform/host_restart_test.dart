// 🆕 미결 486(설계 13 §8 R382) — 호스트 시작(채널 → 알람 → 서비스 → 받기)이 던진 프로세스를 앱이 앞으로 올 때 다시 세운다
// (채널은 «모아 두는» Kotlin 흉내 · 원장은 실 SQLite · 조립은 실제 `startOperatorPlatform`).
//
// 🔴 잡는 것: 단계마다 실패 → 앞으로 옴 → 다시 섬 · 모아 둔 깨어남과 명령 당김이 온다 · 화면 창구 · 5분 실측 = 한 번만 붙는다 · 겹쳐 와도
//    한 번만 세운다 · 은퇴를 안 기기는 세우지 않는다 · 실전 원장 거부 알림을 덮지 않는다 · 선 뒤에는 신호를 듣지 않는다.

import 'dart:async';
import 'dart:io';

import 'package:app_operator_android/app/operator_ops_status.dart';
import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_runtime_slot.dart';
import 'package:app_operator_android/engine/command_pull.dart'
    show CommandPullCadence;
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/platform/platform.dart';
import 'package:core_engine/core_engine.dart' show AnchoredTrustedClock;
import 'package:core_engine/testing.dart' show MemorySecretVault;
import 'package:data_sync/data_sync.dart' show SqliteOnboardingStore;
import 'package:domain_contracts/domain_contracts.dart'
    show
        EngineWakeText,
        LedgerFile,
        LedgerOpenRefusalText,
        OperatingMode,
        RunMode,
        WatchdogCheck;
import 'package:flutter/foundation.dart' show FlutterError;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqlite3/sqlite3.dart';

import '../engine/support.dart';

const MethodChannel _ch = MethodChannel(OperatorChannelNames.ops);
const String _device = '0f8fad5b-d9cb-469f-a165-70867728950e';
const List<String> _steps = <String>[
  'ensureChannels',
  'arm',
  'startService',
  'ready',
];

/// Kotlin 흉내 — `ready` 앞의 깨어남은 모아 두었다가 `ready` 때 보낸다(`OpsChannel`) · 알림을 띄우면 서비스가 선다.
class _Native {
  _Native(this.root);

  final Directory root;
  final List<String> log = <String>[];
  final List<Map<Object?, Object?>> posted = <Map<Object?, Object?>>[];

  /// 던질 메서드.
  final Set<String> fails = <String>{};

  /// 프로세스를 띄운 깨어남(화면 · 알람이 서비스를 띄우며 넣는다).
  int pending = 1;
  bool service = true;
  List<String> armed = const <String>[];

  /// `ensureChannels` 를 붙잡는 문(없음 = 바로 답한다).
  Completer<void>? gate;

  /// `ready` 가 모아 둔 것을 보낸 **뒤** 던지기 앞에 기다릴 것(없음 = 보내지 않고 던진다).
  Future<void> Function()? leak;

  String get text => posted.last['text']! as String;
  int count(String method) => log.where((String m) => m == method).length;

  Future<void> _deliver() async {
    for (; pending > 0; pending--) {
      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
            OperatorChannelNames.ops,
            const StandardMethodCodec().encodeMethodCall(
              const MethodCall('onWake', <String, Object?>{
                'reason': 'start',
                'firedAtMs': 1,
              }),
            ),
            (_) {},
          );
    }
  }

  Future<Object?> handle(MethodCall c) async {
    log.add(c.method);
    if (c.method == 'ensureChannels') await gate?.future;
    if (fails.contains(c.method)) {
      if (c.method == 'ready' && leak != null) {
        await _deliver();
        await leak!();
      }
      throw PlatformException(code: c.method);
    }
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
      case 'ready':
        await _deliver();
      case 'diagnose':
        return <String, Object?>{'exactAlarm': true, 'fgsRunning': true};
      case 'arm':
        armed = <String>[
          for (final Object? i
              in (c.arguments as Map<Object?, Object?>)['items']! as List)
            (i! as Map<Object?, Object?>)['tag']! as String,
        ];
        return true;
    }
    return null;
  }
}

/// 앞으로 옴 신호의 흉내 — 몇 번 들었나 · 지금 듣고 있나.
class _Front {
  void Function()? _on;
  int listens = 0;

  bool get listening => _on != null;

  void Function() listen(void Function() onFront) {
    listens++;
    _on = onFront;
    return () => _on = null;
  }

  /// 앱이 앞으로 왔다.
  void come() => _on?.call();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDownAll(deleteTempDirs);

  late Directory engineDir;
  late FakeClock clock;
  late _Native native;
  late LedgerRefusal refusal;
  late _Front front;
  late List<Future<void> Function()> pulls;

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
    front = _Front();
    pulls = <Future<void> Function()>[];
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

  void spoil(LedgerFile f) => sql(f, 'PRAGMA application_id = 1');
  void heal(LedgerFile f) =>
      sql(f, 'PRAGMA application_id = ${f.applicationId}');

  void seed({bool live = false}) {
    final LedgerFiles f = openFiles(engineDir, clock);
    writeSimMode(f.sim, clock, committed: OperatingMode.autoTrade);
    f.close();
    if (live) writeLiveMode(engineDir, clock).close();
  }

  /// 이전 8단계(서비스 종료)까지 끝낸 옛 폰.
  void retireLedger() {
    sql(
      LedgerFile.live,
      'INSERT INTO migration_run (run_id, kind, role, device_id, operator_epoch, decision_id, started_at) '
      "VALUES ('mig-1', 'PLAN', 'OLD_DEVICE', '$_device', 1, 'd', '2026-11-15T01:00:00.000Z')",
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
        sql(
          LedgerFile.live,
          "INSERT INTO migration_step (run_id, step, state, detail_json, at) VALUES ('mig-1', '$step', '$state', NULL, "
          "'2026-11-15T01:${(m++).toString().padLeft(2, '0')}:00.000Z')",
        );
      }
    }
  }

  OperatorRuntime runtime() {
    final LedgerFiles files = openFiles(engineDir, clock);
    addTearDown(files.close);
    final AnchoredTrustedClock offline = operatorTrustedClock(
      http: MockClient((_) async => http.Response('', 500)),
      vault: MemorySecretVault(),
    );
    return OperatorRuntime(
      files: files,
      clock: clock,
      trusted: offline,
      deviceId: _device,
    );
  }

  Future<OperatorEngineHost?> start({
    OperatorRuntime? runtime,
    OperatorRuntimeSlot? slot,
  }) => startOperatorPlatform(
    runtime: runtime,
    slot: slot,
    refusal: refusal,
    platform: AndroidOps(),
    pullCadence: (Future<void> Function() pull) {
      pulls.add(pull);
      return CommandPullCadence(pull);
    },
    foreground: front.listen,
  );

  Future<void> startFails({
    OperatorRuntime? runtime,
    OperatorRuntimeSlot? slot,
  }) => expectLater(
    start(runtime: runtime, slot: slot),
    throwsA(isA<PlatformException>()),
  );

  /// 기다릴 손잡이가 없는 일(신호가 부른 것 · 모아 둔 깨어남)이 끝날 때까지.
  Future<void> until(bool Function() done, [String? what]) async {
    for (int i = 0; i < 300 && !done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(done(), isTrue, reason: what);
    await pumpEventQueue();
  }

  Future<List<String?>> board(OperatorRuntime rt) async => <String?>[
    for (final WatchdogCheck r in (await OperatorOpsStatusRepository(
      rt,
    ).board()).rows)
      r.stateCode,
  ];

  for (final String step in _steps) {
    test('🔴 $step 실패 → 앞으로 옴 → 다시 선다 · 깨어남 · 당김 · 화면 창구가 한 번만 붙는다', () async {
      seed();
      final OperatorRuntime rt = runtime();
      native.fails.add(step);
      await startFails(runtime: rt);
      final String head = step == 'arm'
          ? EngineWakeText.alarmNotSet
          : EngineWakeText.stale;
      expect(native.text, endsWith(head));
      expect(rt.view.value, isNull);
      expect(pulls, isEmpty);
      expect(front.listening, isTrue);
      expect(
        await board(rt),
        step == 'arm'
            ? contains('ALARM_NOT_SET')
            : isNot(contains('ALARM_NOT_SET')),
      );

      // 아직 막혀 있다 — 한 번 더 해 보고 · 같은 글자(다시 띄우지 않는다) · 계속 듣는다.
      final int posts = native.posted.length;
      front.come();
      await until(() => native.count(step) == 2, '한 번 더 불렀다');
      expect(native.posted, hasLength(posts));
      expect(pulls, isEmpty);
      expect(front.listening, isTrue);

      native.fails.clear();
      front.come();
      await until(() => native.count('idle') == 1, '모아 둔 깨어남이 돌았다');
      expect(native.count('ensureChannels'), 3);
      expect(rt.view.value?.flags.runMode, RunMode.simInternal);
      expect(native.text, isNot(contains(EngineWakeText.stale)));
      expect(native.text, isNot(contains(EngineWakeText.alarmNotSet)));
      expect(await board(rt), isNot(contains('ALARM_NOT_SET')));
      expect(native.armed, isNotEmpty);
      expect(native.service, isTrue);
      expect(pulls, hasLength(1));
      expect(front.listening, isFalse, reason: '섰으면 더 듣지 않는다');
      expect(front.listens, 1);

      // 화면 동작 뒤 깨어남 창구도 붙었다.
      rt.view.value = null;
      await rt.wakeNow();
      expect(rt.view.value, isNotNull);
    });
  }

  test('한 번에 선 호스트는 신호를 듣지 않는다', () async {
    seed();
    final OperatorEngineHost? h = await start(runtime: runtime());
    expect(h, isNotNull);
    expect(front.listens, 0);
    expect(pulls, hasLength(1));
    await until(() => native.count('idle') == 1);
  });

  test('🔴 실 기기 신호 = 앱 생명주기 — 앞으로 올 때만 세운다 · 선 뒤에는 듣지 않는다', () async {
    void go(List<AppLifecycleState> path) => path.forEach(
      TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged,
    );
    const List<AppLifecycleState> away = <AppLifecycleState>[
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ];
    const List<AppLifecycleState> almost = <AppLifecycleState>[
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
    ];
    seed();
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
    native.fails.clear();
    go(away);
    await pumpEventQueue();
    go(almost);
    await pumpEventQueue();
    expect(native.count('arm'), 1, reason: '아직 앞이 아니다');
    go(<AppLifecycleState>[AppLifecycleState.resumed]);
    await until(() => native.count('idle') == 1);
    expect(rt.view.value, isNotNull);
    final int channels = native.count('ensureChannels');
    go(<AppLifecycleState>[...away, ...almost, AppLifecycleState.resumed]);
    await pumpEventQueue();
    expect(native.count('ensureChannels'), channels);
  });

  test('🔴 겹쳐 앞으로 와도 한 번만 세우고 한 번만 붙인다', () async {
    seed();
    final OperatorRuntime rt = runtime();
    native.fails.add('ensureChannels');
    await startFails(runtime: rt);
    native.fails.clear();
    native.gate = Completer<void>();
    front
      ..come()
      ..come();
    await pumpEventQueue();
    expect(native.count('ensureChannels'), 2);
    native.gate!.complete();
    await until(() => native.count('idle') == 1);
    expect(native.count('ensureChannels'), 2);
    expect(native.count('ready'), 1);
    expect(pulls, hasLength(1));
  });

  test('🔴 먼저 물은 5분 실측 = 선 뒤에 한 번 시작한다', () async {
    final OperatorRuntime rt = runtime();
    SqliteOnboardingStore(
      rt.files.sim,
      clock: clock,
    ).selectOperatingMode(OperatingMode.autoTrade);
    native.fails.add('startService');
    await startFails(runtime: rt);
    await rt.startSurvival();
    front.come();
    await until(() => native.count('startService') == 2);
    expect(native.count('diagnose'), 0, reason: '아직 서지 못했다');
    native.fails.clear();
    front.come();
    await until(() => native.count('idle') == 1);
    expect(native.count('diagnose'), 1);
    final int probes = native.armed
        .where((String t) => t.startsWith('o_11@'))
        .length;
    expect(probes, 1);
  });

  test('🔴 원장도 아직 못 연 프로세스 — 서면 모아 둔 깨어남이 다시 연다 · 당김도 같은 호스트의 줄', () async {
    seed();
    spoil(LedgerFile.sim);
    final List<OperatorRuntime> attached = <OperatorRuntime>[];
    final OperatorRuntimeSlot slot = OperatorRuntimeSlot(
      ({void Function(LedgerOpenRefused refused)? onRefused}) =>
          openOperatorRuntime(platform: AndroidOps(), onRefused: onRefused),
    )..whenOpen(attached.add);
    addTearDown(() => slot.runtime?.files.close());
    try {
      await slot.ensure();
    } on LedgerOpenRefused catch (r) {
      refusal.value = r;
    }
    native.fails.add('arm');
    await startFails(slot: slot);
    expect(native.text, contains(LedgerOpenRefusalText.keepData));
    native.fails.clear();
    front.come();
    await until(() => native.count('idle') == 1);
    expect(attached, isEmpty);
    expect(native.text, contains(LedgerOpenRefusalText.keepData));
    expect(native.posted, hasLength(1), reason: '같은 글자 = 다시 띄우지 않는다');
    heal(LedgerFile.sim);
    await pulls.single();
    await until(() => attached.length == 1);
    await until(() => attached.single.view.value != null);
    expect(refusal.value, isNull);
    // 뒤에 열린 묶음에도 화면 창구가 붙는다.
    attached.single.view.value = null;
    await attached.single.wakeNow();
    expect(attached.single.view.value, isNotNull);
  });

  test('🔴 실전 원장 거부 알림 — 또 실패해도 · 다시 서도 덮지 않는다 · 풀려야 바뀐다', () async {
    seed(live: true);
    spoil(LedgerFile.live);
    final OperatorRuntime rt = runtime();
    native.fails.add('arm');
    await startFails(runtime: rt);
    expect(refusal.value?.file, LedgerFile.live);
    expect(native.text, contains(LedgerOpenRefusalText.keepData));
    front.come();
    await until(() => native.count('arm') == 2);
    native.fails
      ..clear()
      ..add('ready');
    front.come();
    await until(() => native.count('ready') == 1);
    native.fails.clear();
    front.come();
    await until(() => native.count('idle') == 1);
    expect(native.posted, hasLength(1), reason: '거부 글자 그대로');
    expect(refusal.value?.file, LedgerFile.live);
    expect(await board(rt), isNot(contains('ALARM_NOT_SET')));
    heal(LedgerFile.live);
    await rt.wakeNow();
    expect(refusal.value, isNull);
    expect(native.text, isNot(contains(LedgerOpenRefusalText.keepData)));
  });

  group('🔴 은퇴한 기기', () {
    test('은퇴를 안 뒤에는 앞으로 와도 세우지 않는다 · 알림도 다시 띄우지 않는다', () async {
      seed(live: true);
      retireLedger();
      final OperatorRuntime rt = runtime();
      // 모아 둔 깨어남은 갔는데(엔진이 은퇴를 안다) 답이 실패했다.
      native
        ..fails.add('ready')
        ..leak = () => until(() => native.count('idle') == 1);
      await startFails(runtime: rt);
      expect(native.count('stopService'), 1);
      expect(native.service, isFalse, reason: '알림을 띄우면 서비스가 다시 선다');
      native.fails.clear();
      native.log.clear();
      front.come();
      await pumpEventQueue();
      expect(native.log, isEmpty);
      expect(native.service, isFalse);
      expect(front.listening, isFalse);
      expect(pulls, isEmpty);
    });

    test('은퇴를 아직 모르는 새 프로세스 = 서서 첫 깨어남이 다시 내린다', () async {
      seed(live: true);
      retireLedger();
      native.fails.add('arm');
      await startFails(runtime: runtime());
      native.fails.clear();
      front.come();
      await until(() => native.count('idle') == 1);
      expect(native.service, isFalse);
      expect(native.armed, isEmpty);
    });
  });

  test('🔴 알리는 일이 던져도 신호는 듣는다', () async {
    seed(live: true);
    spoil(LedgerFile.live);
    // 거부를 받을 화면 자리가 이미 버려졌다 → 거부를 적는 일이 던진다.
    refusal = LedgerRefusal(null)..dispose();
    native.fails.add('arm');
    await expectLater(start(runtime: runtime()), throwsA(isA<FlutterError>()));
    expect(front.listening, isTrue);
    // 다시 해 볼 때도 같다(말하기의 실패가 새지 않고 · 계속 듣는다).
    front.come();
    await until(() => native.count('arm') == 2);
    expect(front.listening, isTrue);
  });

  test('🔴 첫 실패를 띄우지 못했으면 또 실패할 때 말한다', () async {
    seed();
    // 채널 단계 = 알람까지 가지 못한다(알람을 다시 거는 길이 대신 띄워 주지 않는다).
    native.fails.addAll(<String>['ensureChannels', 'postFgs']);
    await startFails(runtime: runtime());
    expect(native.posted, isEmpty);
    native.fails.remove('postFgs');
    front.come();
    await until(() => native.posted.isNotEmpty);
    expect(native.text, endsWith(EngineWakeText.stale));
  });
}
