// 🆕 미결 275(설계 13 §8 R299) — 원장을 열지 못한 기동의 배선 — 처리기 → FGS 표면 · 화면 알림 · 실행 묶음(채널은 흉내 · 원장은 실 SQLite).

import 'dart:io';

import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_view.dart';
import 'package:app_operator_android/engine/command_pull.dart'
    show CommandPullCadence;
import 'package:app_operator_android/engine/engine_boot.dart' show bootEngine;
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/platform/platform.dart';
import 'package:core_engine/core_engine.dart'
    show AnchoredTrustedClock, Market, frozenExchangeCalendar;
import 'package:core_engine/testing.dart' show MemorySecretVault;
import 'package:data_sync/data_sync.dart' show openLocalLedger;
import 'package:domain_contracts/domain_contracts.dart'
    show
        AppRoutes,
        EngineWakeText,
        FeatureFlags,
        LedgerFile,
        LedgerOpenRefusalText,
        OperatingMode,
        RunMode,
        UiLevel;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:trading_runtime/trading_runtime.dart';

import '../engine/support.dart';

const MethodChannel _ch = MethodChannel(OperatorChannelNames.ops);

void _sql(File f, String sql) {
  final Database db = sqlite3.open(f.path);
  try {
    db.execute(sql);
  } finally {
    db.close();
  }
}

/// Kotlin 흉내 — FGS 로 간 것만 적는다.
class _Native {
  _Native(this.root);

  final Directory root;
  final List<String> log = <String>[];

  /// 🆕 R501 — 물은 권한 종류.
  final List<Object?> permissions = <Object?>[];
  final List<Map<Object?, Object?>> posted = <Map<Object?, Object?>>[];
  bool pathsFail = false;
  bool fgsFail = false;

  /// 🆕 D9f2b2a(R348) — 기기 id 응답(null = 채널 답 없음 → 기기 id 없음).
  String? device;

  Future<Object?> handle(MethodCall c) async {
    log.add(c.method);
    switch (c.method) {
      case 'paths':
        if (pathsFail) throw PlatformException(code: 'io');
        return <String, Object?>{
          'files': '${root.path}/files',
          'noBackup': '${root.path}/no_backup',
        };
      case 'postFgs':
        if (fgsFail) throw PlatformException(code: 'fgs');
        posted.add(c.arguments as Map<Object?, Object?>);
      case 'arm':
        return true;
      case 'deviceId':
        return device;
      case 'requestPermission':
        permissions.add((c.arguments as Map<Object?, Object?>)['kind']);
        return 'REQUESTED';
    }
    return null;
  }
}

FgsNotice _anyNotice() => buildFgsLedgerRefusedNotice(
  guide: LedgerOpenRefusalText.askSupport,
  code: 'X',
);

WakeEvent _start() => WakeEvent(
  reason: WakeReason.start,
  firedAtUtc: DateTime.fromMillisecondsSinceEpoch(1, isUtc: true),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDownAll(deleteTempDirs);

  late Directory root;
  late Directory engineDir;
  late FakeClock clock;
  late _Native native;
  late LedgerRefusal refusal;

  void install(Future<Object?> Function(MethodCall)? h) =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_ch, h);

  setUp(() {
    root = tempLedgerDir();
    engineDir = Directory('${root.path}/no_backup/engine')
      ..createSync(recursive: true);
    clock = FakeClock(DateTime.now().toUtc());
    native = _Native(root);
    install(native.handle);
    refusal = LedgerRefusal(null);
    addTearDown(refusal.dispose);
  });
  tearDown(() => install(null));

  File file(LedgerFile f) => File('${engineDir.path}/${f.fileName}');

  void seed({bool committed = true, bool live = false}) {
    final LedgerFiles f = openFiles(engineDir, clock);
    if (committed) {
      writeSimMode(f.sim, clock, committed: OperatingMode.autoTrade);
    }
    f.close();
    if (live) writeLiveMode(engineDir, clock).close();
  }

  void spoil(LedgerFile f) => _sql(file(f), 'PRAGMA application_id = 1');
  void heal(LedgerFile f) =>
      _sql(file(f), 'PRAGMA application_id = ${f.applicationId}');

  Map<Object?, Object?> noticeOf(String text) => <Object?, Object?>{
    'channel': 'ops_status',
    'text': text,
    'level': UiLevel.blocked.wire,
    'link': AppRoutes.alertsInbox,
    'rings': const <String>[],
  };

  // [spoil] = 다른 계열 → 종류 «이 앱의 원장이 아님».
  final Map<Object?, Object?> refusedNotice = noticeOf(
    '모드 모름 · 장부를 열지 못해 멈춤: 지원을 요청해 주세요. 앱이나 앱 데이터를 지우지 마세요. 기록이 '
    '사라집니다. (LEDGER_NOT_OURS)',
  );

  // data_sync 의 거부가 아닌 것(형이 없는 던짐) = «열리지 않았다».
  final Map<Object?, Object?> unknownNotice = noticeOf(
    '모드 모름 · 장부를 열지 못해 멈춤: 저장 공간을 확인하고 다시 켜 주세요. 앱이나 앱 데이터를 지우지 '
    '마세요. 기록이 사라집니다. (DB_OPEN_FAILED)',
  );

  // 망에 가지 않는 신뢰 시각(연결 칸 없음).
  AnchoredTrustedClock offline() => operatorTrustedClock(
    http: MockClient((_) async => http.Response('', 500)),
    vault: MemorySecretVault(),
  );

  final JobCalendars cals = JobCalendars(
    kr: frozenExchangeCalendar(Market.kr),
    us: frozenExchangeCalendar(Market.us),
  );

  WakeHandler handler({OperatorRuntime? runtime, FgsPresenter? fgs}) {
    final FgsPresenter f =
        fgs ?? FgsPresenter(AndroidOps().postFgs, clear: AndroidOps().clearFgs);
    return hostWakeHandler(
      ops: AndroidOps(),
      calendars: cals,
      fgs: () => f,
      runtime: runtime,
      refusal: refusal,
      trusted: offline(),
    );
  }

  Future<void> refusedBy(WakeHandler h) =>
      expectLater(h(_start()), throwsA(isA<LedgerOpenRefused>()));

  group('깨어남 → FGS · 화면 알림', () {
    test(
      '🔴 실행 묶음 없음(sim 거부) — FGS = BLOCKED · 화면 = 거부 · 전이 때만 → 열리면 둘 다 걷는다',
      () async {
        seed();
        spoil(LedgerFile.sim);
        final WakeHandler h = handler();
        await refusedBy(h);
        await refusedBy(h);
        expect(native.posted, <Map<Object?, Object?>>[refusedNotice]);
        expect(refusal.value?.file, LedgerFile.sim);
        heal(LedgerFile.sim);
        await h(_start());
        expect(refusal.value, isNull);
        expect(native.posted, hasLength(2));
        expect(
          native.posted.last['text'],
          isNot(contains(LedgerOpenRefusalText.keepData)),
        );
        expect(native.log, isNot(contains('clearFgs')));
      },
    );

    test('🔴 까닭이 바뀌면 알림도 바뀐다 — 종류는 깨어날 때마다 다시 본다', () async {
      seed();
      spoil(LedgerFile.sim);
      final WakeHandler h = handler();
      await refusedBy(h);
      heal(LedgerFile.sim);
      _sql(
        file(LedgerFile.sim),
        "INSERT INTO schema_version VALUES (99, 't', 'x')",
      );
      await refusedBy(h);
      await refusedBy(h);
      _sql(
        file(LedgerFile.sim),
        'DELETE FROM schema_version WHERE version = 99',
      );
      _sql(file(LedgerFile.sim), 'CREATE TABLE stray (x INTEGER)');
      await refusedBy(h);
      expect(native.posted, <Map<Object?, Object?>>[
        refusedNotice,
        noticeOf(
          '모드 모름 · 장부를 열지 못해 멈춤: 앱을 업데이트해 주세요. 앱이나 앱 데이터를 지우지 마세요. 기록이 '
          '사라집니다. (LEDGER_NEWER_THAN_APP)',
        ),
        noticeOf(
          '모드 모름 · 장부를 열지 못해 멈춤: 지원을 요청해 주세요. 앱이나 앱 데이터를 지우지 마세요. 기록이 '
          '사라집니다. (LEDGER_BODY_MISMATCH)',
        ),
      ]);
    });

    test('🔴 «백업 복원»은 손상된 live 하나 — 손상된 모의는 저장 공간 확인', () async {
      Future<String> textOf(LedgerFile f) async {
        native.posted.clear();
        file(f).writeAsBytesSync(List<int>.filled(8192, 0x5a), flush: true);
        await refusedBy(handler());
        return native.posted.single['text']! as String;
      }

      seed(live: true);
      expect(
        await textOf(LedgerFile.live),
        '모드 모름 · 장부를 열지 못해 멈춤: 백업 복원이 필요할 수 있습니다. 앱이나 앱 데이터를 지우지 마세요. '
        '기록이 사라집니다. (DB_OPEN_FAILED)',
      );
      expect(await textOf(LedgerFile.sim), unknownNotice['text']);
    });

    test('🔴 실행 묶음 있음(live 거부) — 화면 상태를 모의로 세우지 않는다', () async {
      seed(live: true);
      spoil(LedgerFile.live);
      final LedgerFiles files = openFiles(engineDir, clock);
      addTearDown(files.close);
      final OperatorRuntime rt = OperatorRuntime(files: files, clock: clock);
      final WakeHandler h = handler(runtime: rt);
      await refusedBy(h);
      expect(refusal.value?.file, LedgerFile.live);
      expect(rt.view.value, isNull);
      expect(native.posted, <Map<Object?, Object?>>[refusedNotice]);
      heal(LedgerFile.live);
      final List<bool> order = <bool>[];
      rt.view.addListener(() => order.add(refusal.value == null));
      await h(_start());
      expect(rt.view.value?.flags.runMode, RunMode.live);
      expect(refusal.value, isNull);
      // 🆕 R465 — 화면 상태는 두 번 선다(기동 판정 직후 · 깨어남 끝) · 둘 다 거부를 걷은 뒤다.
      expect(order, <bool>[true, true], reason: '거부를 먼저 걷고 화면 상태를 바꾼다');
    });

    test('🔴 온보딩 미완으로 열리면 기억한 거부를 걷는다(Kotlin) — 걷는 것은 전이 때만', () async {
      seed(committed: false);
      spoil(LedgerFile.sim);
      final WakeHandler h = handler();
      await refusedBy(h);
      heal(LedgerFile.sim);
      await h(_start());
      await h(_start());
      expect(native.log.where((String m) => m == 'clearFgs'), hasLength(1));
      expect(refusal.value, isNull);
    });

    test('🔴 FGS 를 못 띄워도 거부는 거부 · 화면에는 알린다 · 다음 깨어남에 다시 띄운다', () async {
      seed();
      spoil(LedgerFile.sim);
      native.fgsFail = true;
      final WakeHandler h = handler();
      await refusedBy(h);
      expect(refusal.value, isNotNull);
      expect(native.posted, isEmpty);
      native.fgsFail = false;
      await refusedBy(h);
      expect(native.posted, <Map<Object?, Object?>>[refusedNotice]);
    });

    test('🔴 원장이 아닌 실패(폴더 경로)는 화면 · FGS 에 «열지 못했다»로 나오지 않는다', () async {
      seed();
      native.pathsFail = true;
      await expectLater(handler()(_start()), throwsA(isA<PlatformException>()));
      expect(refusal.value, isNull);
      // 🆕 R369(294 ⓐ) — FGS 는 «새로 쓰지 못했다»를 말한다(거부 글자 0).
      expect(native.posted.single['text'], '모드 모름 · ${EngineWakeText.stale}');
    });

    test('호스트의 줄 — 거부해도 알람을 다시 걸고 CPU 를 놓는다(다음 회차를 잃지 않는다)', () async {
      seed();
      spoil(LedgerFile.sim);
      late final OperatorEngineHost host;
      host = OperatorEngineHost(
        ops: AndroidOps(),
        calendars: cals,
        channelNames: kOpsChannelNames,
        onWake: hostWakeHandler(
          ops: AndroidOps(),
          calendars: cals,
          fgs: () => host.fgs,
          refusal: refusal,
          trusted: offline(),
        ),
      );
      await host.handleWake(_start());
      expect(native.posted, <Map<Object?, Object?>>[refusedNotice]);
      expect(native.log.sublist(native.log.length - 2), <String>[
        'arm',
        'idle',
      ]);
      // 🔴 호스트의 표면은 걷기까지 단다.
      expect(await host.fgs.clear(), isTrue);
      expect(native.log.last, 'clearFgs');
    });
  });

  group('FgsPresenter', () {
    late List<FgsNotice> sent;
    late int cleared;
    bool fail = false;

    FgsPresenter presenter() => FgsPresenter(
      (FgsNotice n) async => sent.add(n),
      clear: () async {
        if (fail) throw StateError('채널');
        cleared++;
      },
    );

    setUp(() {
      sent = <FgsNotice>[];
      cleared = 0;
      fail = false;
    });

    const FgsStatus ok = FgsStatus(
      level: UiLevel.ok,
      runMode: RunMode.live,
      operatingMode: OperatingMode.autoTrade,
    );

    test('완성된 알림도 전이 때만 — 상태 알림과 한 줄로 센다', () async {
      final FgsPresenter f = presenter();
      final FgsNotice n = _anyNotice();
      expect(await f.showNotice(n), isTrue);
      expect(await f.showNotice(n), isFalse);
      expect(await f.show(ok), isTrue);
      expect(await f.showNotice(n), isTrue);
      expect(sent, <FgsNotice>[n, buildFgsNotice(ok), n]);
    });

    test(
      '🔴 걷기 — 프로세스에서 처음 한 번은 늘(앞 프로세스의 알림) · 그 뒤로는 다시 띄운 것이 있을 때만',
      () async {
        final FgsPresenter f = presenter();
        expect(await f.clear(), isTrue);
        expect(await f.clear(), isFalse);
        expect(cleared, 1);
        expect(await f.show(ok), isTrue);
        expect(await f.clear(), isTrue);
        expect(cleared, 2);
      },
    );

    test('🔴 걷은 뒤 같은 알림 = 다시 띄운다(«이미 떴다»로 보지 않는다)', () async {
      final FgsPresenter f = presenter();
      await f.show(ok);
      await f.clear();
      expect(await f.show(ok), isTrue);
      expect(sent, hasLength(2));
    });

    test('🔴 걷기가 실패하면 «걷었다»로 적지 않는다(다음에 다시)', () async {
      final FgsPresenter f = presenter();
      await f.show(ok);
      fail = true;
      await expectLater(f.clear(), throwsStateError);
      // 🔴 Kotlin 은 기억부터 지운다 → 무엇이 남았는지 모른다 → 같은 알림도 다시 띄운다.
      expect(await f.show(ok), isTrue);
      fail = false;
      expect(await f.clear(), isTrue);
    });

    test('🔴 실패한 걷기는 사이에 띄운 것이 없어도 다시 걷는다', () async {
      final FgsPresenter f = presenter();
      fail = true;
      await expectLater(f.clear(), throwsStateError);
      fail = false;
      expect(await f.clear(), isTrue);
      expect(cleared, 1);
    });

    test('🔴 띄우기가 반쯤 실패해도(Kotlin 은 기억했다) 앞 알림을 «이미 떴다»로 보지 않는다', () async {
      bool postFails = false;
      final FgsPresenter f = FgsPresenter((FgsNotice n) async {
        sent.add(n);
        if (postFails) throw StateError('채널');
      }, clear: () async => cleared++);
      final FgsNotice refused = _anyNotice();
      await f.show(ok);
      postFails = true;
      await expectLater(f.showNotice(refused), throwsStateError);
      postFails = false;
      expect(await f.show(ok), isTrue, reason: '다음 «정상»이 거부를 덮는다');
      // 걷은 뒤 반쯤 실패한 띄우기 — «이미 걷었다»로 보지 않는다.
      await f.clear();
      postFails = true;
      await expectLater(f.showNotice(refused), throwsStateError);
      expect(await f.clear(), isTrue);
      expect(cleared, 2);
    });

    test('걷을 자리가 없으면 아무 일 없음', () async {
      final FgsPresenter f = FgsPresenter((FgsNotice n) async => sent.add(n));
      expect(await f.clear(), isFalse);
      await f.show(ok);
      expect(await f.clear(), isFalse);
      expect(await f.show(ok), isFalse);
    });
  });

  group('실행 묶음(openOperatorRuntime)', () {
    late List<LedgerOpenRefused> refused;
    setUp(() => refused = <LedgerOpenRefused>[]);

    Future<OperatorRuntime?> open() =>
        openOperatorRuntime(onRefused: refused.add, platform: AndroidOps());

    test('🔴 원장 거부 = null + 까닭', () async {
      seed();
      spoil(LedgerFile.sim);
      expect(await open(), isNull);
      expect(refused.single.file, LedgerFile.sim);
    });

    test('🔴 원장이 아닌 실패 = null · 까닭 0(다른 실패를 «원장»이라 하지 않는다)', () async {
      native.pathsFail = true;
      expect(await open(), isNull);
      expect(refused, isEmpty);
    });

    test('열리면 실행 묶음 · 까닭 0 · 받는 쪽이 없어도 선다', () async {
      seed();
      final OperatorRuntime? rt = await open();
      expect(rt, isNotNull);
      rt!.files.close();
      expect(refused, isEmpty);
      // 🆕 미결 326(R346) — 원장 밖 표식 폴더 = noBackup(원장 폴더 noBackup/engine 밖).
      expect(rt.files.directory, '${root.path}/no_backup/engine');
      expect(rt.files.markerDirectory, '${root.path}/no_backup');
      // 🆕 D9f2b2a(R348) — 기기 id 없음 = 받기 조립 0(아래 시험이 있음 쪽).
      expect(rt.x1PlanReceive, isNull);
      // 🆕 R308 — o_08 흐름 · 이름 자리 = 금고 밖 · 원장 폴더 밖(noBackup/settings · 01 §8 362 ⓐ).
      expect(rt.githubArchiveOnboarding, isNotNull);
      expect(
        rt.githubArchiveRepo?.path,
        '${root.path}/no_backup/settings/github_archive.json',
      );
      // 🆕 R457(미결 663 ㉮) — 실전 확정 직후 첫 핑 창구 = 체크 목록과 같은 바깥 감시 어댑터(없으면 첫 핑이 말없이 0 이 된다).
      expect(rt.watchdogHeartbeat, isNotNull);
      expect(identical(rt.watchdogHeartbeat, rt.watchdogRemote), isTrue);
      spoil(LedgerFile.sim);
      expect(await openOperatorRuntime(platform: AndroidOps()), isNull);
    });

    test(
      '🔴 R501(미결 769) 알림 권한을 묻는 창구 · 앞으로 옴 신호가 이어져 있다(없으면 아무도 묻지 않는다)',
      () async {
        seed();
        final OperatorRuntime? rt = await open();
        addTearDown(rt!.files.close);
        expect(
          await rt.askNotifications?.call(),
          PermissionRequestOutcome.requested,
        );
        expect(native.permissions, <String>['notifications']);
        expect(rt.foreground, isNotNull);
      },
    );

    test('🆕 D9f2b2a(R348) 기기 id 있음 = 받기 조립 · 원장 폴더 · 받다 꺼짐 표식 폴더 = 326 표식과 같은 원장 밖 폴더', () async {
      seed();
      native.device = '${'0' * 8}-1111-4222-8333-${'4' * 12}';
      final OperatorRuntime? rt = await open();
      expect(rt, isNotNull);
      addTearDown(rt!.files.close);
      expect(rt.deviceId, native.device);
      expect(rt.x1PlanReceive, isNotNull);
      expect(rt.x1PlanReceive!.ledgerDir, '${root.path}/no_backup/engine');
      expect(rt.x1PlanReceive!.markerDirectory, '${root.path}/no_backup');
      expect(refused, isEmpty);
    });

    test('받은 채널을 쓴다(플랫폼 기본 채널이 아니다)', () async {
      const MethodChannel other = MethodChannel('aaq/ops_other');
      final List<String> asked = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(other, (MethodCall c) async {
            asked.add(c.method);
            throw PlatformException(code: 'io');
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(other, null),
      );
      expect(
        await openOperatorRuntime(platform: AndroidOps(channel: other)),
        isNull,
      );
      expect(asked, <String>['paths']);
      expect(native.log, isEmpty);
    });

    test('Android 가 아니면 null(채널을 부르지 않는다)', () async {
      expect(await openOperatorRuntime(onRefused: refused.add), isNull);
      expect(native.log, isEmpty);
      expect(refused, isEmpty);
    });
  });

  group('🔴 깨어남이 오지 않은 프로세스(서비스 되살림)', () {
    FgsPresenter fgs() =>
        FgsPresenter(AndroidOps().postFgs, clear: AndroidOps().clearFgs);

    test('실행 묶음이 못 열렸으면 FGS BLOCKED', () async {
      refusal.value = LedgerOpenRefused(LedgerFile.sim, StateError('x'));
      await tellLedgerRefused(fgs: fgs(), refusal: refusal);
      expect(native.posted, <Map<Object?, Object?>>[unknownNotice]);
    });

    test('🔴 실행 묶음의 까닭보다 지금의 live 거부가 앞선다(글자도 그 까닭)', () async {
      seed(live: true);
      spoil(LedgerFile.live);
      final LedgerFiles files = openFiles(engineDir, clock);
      addTearDown(files.close);
      refusal.value = LedgerOpenRefused(LedgerFile.sim, StateError('x'));
      await tellLedgerRefused(
        fgs: fgs(),
        runtime: OperatorRuntime(files: files, clock: clock),
        refusal: refusal,
      );
      expect(native.posted, <Map<Object?, Object?>>[refusedNotice]);
    });

    test('live 가 열리지 않으면 FGS BLOCKED · 화면에도 · 잡 0', () async {
      seed(live: true);
      spoil(LedgerFile.live);
      final LedgerFiles files = openFiles(engineDir, clock);
      addTearDown(files.close);
      final OperatorRuntime rt = OperatorRuntime(files: files, clock: clock);
      await tellLedgerRefused(fgs: fgs(), runtime: rt, refusal: refusal);
      expect(native.posted, <Map<Object?, Object?>>[refusedNotice]);
      expect(refusal.value?.file, LedgerFile.live);
      expect(
        files.sim.select('SELECT COUNT(*) AS n FROM job_run').single['n'],
        0,
      );
    });

    test('받는 화면이 없어도 FGS 는 말한다', () async {
      seed(live: true);
      spoil(LedgerFile.live);
      final LedgerFiles files = openFiles(engineDir, clock);
      addTearDown(files.close);
      await tellLedgerRefused(
        fgs: fgs(),
        runtime: OperatorRuntime(files: files, clock: clock),
      );
      expect(native.posted, hasLength(1));
    });

    test(
      '🔴 🆕 295 — 실전으로 넘어간 폰의 실전 파일이 사라졌으면 FGS BLOCKED · 화면에도 · 쓰기 0',
      () async {
        seed(live: true);
        final LedgerFiles moved = openFiles(engineDir, clock);
        await bootEngine(moved, clock: clock);
        moved.close();
        file(LedgerFile.live).deleteSync();
        final LedgerFiles files = openFiles(engineDir, clock);
        addTearDown(files.close);
        final OperatorRuntime rt = OperatorRuntime(files: files, clock: clock);
        await tellLedgerRefused(fgs: fgs(), runtime: rt, refusal: refusal);
        expect(native.posted, <Map<Object?, Object?>>[unknownNotice]);
        expect(refusal.value?.file, LedgerFile.live);
        expect(files.sim.select('SELECT total_changes() AS n').single['n'], 0);
        expect(file(LedgerFile.live).existsSync(), isFalse);
      },
    );

    test(
      '🔴 🆕 295 — 화면이 쓰던 원장의 파일이 사라지면 화면 상태를 비운다 · 다른 거부(못 여는 live)는 그대로 둔다',
      () async {
        seed();
        final File place = file(LedgerFile.live)..writeAsStringSync('x');
        final Directory other = tempLedgerDir();
        final LedgerFiles files = LedgerFiles.open(
          engineDir.path,
          clock: clock,
          opener: (String d, RunMode m) => openLocalLedger(
            m == RunMode.live ? other.path : d,
            m,
            clock: clock.nowUtc,
          ),
        );
        addTearDown(files.close);
        final OperatorRuntime rt = OperatorRuntime(
          files: files,
          clock: clock,
          trusted: offline(),
        );
        final WakeHandler wake = handler(runtime: rt);
        OperatorView viewOf(Database db) => OperatorView(
          db: db,
          flags: const FeatureFlags(
            satelliteEnabled: false,
            webViewerEnabled: false,
            calendarEnabled: false,
            runMode: RunMode.simInternal,
            operatingMode: OperatingMode.autoTrade,
            configHash: '',
          ),
        );
        final Database live = files.liveForBoot()!;
        place.deleteSync();
        rt.view.value = viewOf(files.sim);
        await expectLater(wake(_start()), throwsA(isA<LedgerOpenRefused>()));
        expect(refusal.value?.file, LedgerFile.live);
        expect(rt.view.value, isNotNull, reason: '모의 화면의 원장은 멀쩡하다');
        rt.view.value = viewOf(live);
        await expectLater(wake(_start()), throwsA(isA<LedgerOpenRefused>()));
        expect(rt.view.value, isNull, reason: '사라진 파일에 쓰지 않게');
        expect(native.posted.last, unknownNotice);
      },
    );

    test('🔴 🆕 295 — 원장을 읽지 못해도 던지지 않는다(거부로 말한다)', () async {
      seed();
      final LedgerFiles files = openFiles(engineDir, clock);
      addTearDown(files.close);
      files.sim
        ..execute('PRAGMA foreign_keys = OFF')
        ..execute('DROP TABLE mode_transition');
      final OperatorRuntime rt = OperatorRuntime(files: files, clock: clock);
      await tellLedgerRefused(fgs: fgs(), runtime: rt, refusal: refusal);
      expect(native.posted, <Map<Object?, Object?>>[unknownNotice]);
      expect(refusal.value?.file, LedgerFile.sim);
    });

    test('열렸으면 아무 일 없음(live 없음 · 있음) — 떠 있는 알림을 바꾸지 않는다', () async {
      seed();
      final LedgerFiles files = openFiles(engineDir, clock);
      addTearDown(files.close);
      final OperatorRuntime rt = OperatorRuntime(files: files, clock: clock);
      await tellLedgerRefused(fgs: fgs(), runtime: rt, refusal: refusal);
      expect(files.liveIfExists(), isNull);
      writeLiveMode(engineDir, clock).close();
      await tellLedgerRefused(fgs: fgs(), runtime: rt, refusal: refusal);
      expect(refusal.value, isNull);
      expect(native.log, isEmpty);
    });

    test('알림을 못 띄워도 던지지 않는다', () async {
      native.fgsFail = true;
      refusal.value = LedgerOpenRefused(LedgerFile.sim, StateError('x'));
      await tellLedgerRefused(fgs: fgs(), refusal: refusal);
      expect(native.posted, isEmpty);
    });
  });

  group('startOperatorPlatform', () {
    test('🔴 깨어남 0 이어도 거부를 띄운다 · 🔴 깨어남의 거부는 화면에 온다', () async {
      seed(live: true);
      spoil(LedgerFile.live);
      final LedgerFiles files = openFiles(engineDir, clock);
      addTearDown(files.close);
      final OperatorRuntime rt = OperatorRuntime(files: files, clock: clock);
      final OperatorEngineHost? host = await startOperatorPlatform(
        runtime: rt,
        refusal: refusal,
        platform: AndroidOps(),
      );
      expect(native.posted, <Map<Object?, Object?>>[refusedNotice]);
      expect(refusal.value?.file, LedgerFile.live);
      heal(LedgerFile.live);
      await rt.wakeNow();
      expect(refusal.value, isNull, reason: '처리기가 같은 자리를 쓴다');
      expect(rt.view.value?.flags.runMode, RunMode.live);
      expect(host, isNotNull);
      expect(native.posted.last, isNot(refusedNotice));
    });

    test(
      '🆕 R362(248 ⓐ) — 조립 처리기 = 당김 주기를 호스트 줄(pullNow)에 단다 · 처리기를 넣으면 주기 0',
      () async {
        seed(live: true);
        final LedgerFiles files = openFiles(engineDir, clock);
        addTearDown(files.close);
        final OperatorRuntime rt = OperatorRuntime(files: files, clock: clock);
        final List<Future<void> Function()> given = <Future<void> Function()>[];
        CommandPullCadence cadence(Future<void> Function() pull) {
          given.add(pull);
          return CommandPullCadence(pull);
        }

        final OperatorEngineHost? host = await startOperatorPlatform(
          runtime: rt,
          refusal: refusal,
          platform: AndroidOps(),
          pullCadence: cadence,
        );
        expect(host, isNotNull);
        expect(given, hasLength(1));
        await rt.wakeNow();
        await expectLater(given.single(), completes);
        given.clear();
        await startOperatorPlatform(
          runtime: rt,
          refusal: refusal,
          platform: AndroidOps(),
          onWake: (WakeEvent _) async {},
          pullCadence: cadence,
        );
        expect(given, isEmpty, reason: '엔진 없음 = 당김 0');
      },
    );

    test('Android 가 아니면 null(채널을 부르지 않는다)', () async {
      expect(await startOperatorPlatform(refusal: refusal), isNull);
      expect(native.log, isEmpty);
    });
  });

  test('🔴 열린 뒤 다른 단계가 던져도 화면은 «열지 못했다»로 남지 않는다', () async {
    seed(live: true);
    spoil(LedgerFile.live);
    final LedgerFiles files = openFiles(engineDir, clock);
    addTearDown(files.close);
    final OperatorRuntime rt = OperatorRuntime(files: files, clock: clock);
    final WakeHandler h = handler(runtime: rt);
    await refusedBy(h);
    heal(LedgerFile.live);
    // 열린 뒤 «띄우기»에서 던진다(기동 거부 알림).
    native.fgsFail = true;
    await expectLater(h(_start()), throwsA(isA<PlatformException>()));
    expect(refusal.value, isNull);
  });

  test(
    '🔴 main() — 실행 묶음의 까닭 · 화면 · 플랫폼이 같은 자리를 쓴다(글자 대조 — main 은 시험에서 돌지 않는다)',
    () {
      final String m = File('lib/main.dart').readAsStringSync();
      expect(m, contains('final LedgerRefusal refusal = LedgerRefusal(null);'));
      // 🆕 R375(미결 294 ⓒ) — 첫 열기도 다시 열기도 같은 자리(묶음 하나) · 화면은 붙은 묶음을 따른다.
      expect(m, contains('OperatorRuntimeSlot(openOperatorRuntime)'));
      expect(m, contains('..whenOpen(mount.attach)'));
      expect('await slot.ensure();'.allMatches(m), hasLength(1));
      expect(m, contains('refusal.value = refused;'));
      expect(m, contains('OperatorMountView(mount: mount, refusal: refusal)'));
      expect(
        m,
        contains(
          'startOperatorPlatform(slot: slot, refusal: refusal, onLink: mount.onLink)',
        ),
      );
      expect('refusal: refusal'.allMatches(m), hasLength(5));
      expect(m, contains('? OperatorRoot(refusal: refusal)'));
      expect(m, contains(': OperatorStubOf(refusal: refusal),'));
    },
  );

  test('채널 — clearFgs = 인자 없는 부름', () async {
    await AndroidOps().clearFgs();
    expect(native.log, <String>['clearFgs']);
  });
}
