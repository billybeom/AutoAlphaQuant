// 🆕 미결 294(설계 13 §8 R369) — 끝까지 가지 못한 깨어남의 배선 — 호스트 줄 → 처리기 → FGS(채널은 «기억하는» Kotlin 흉내 · 원장은 실 SQLite) ·
// 프로세스를 넘나든다(호스트를 새로 세운다 = 새 프로세스 · 흉내의 기억은 남는다).

import 'dart:io';

import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/engine/fgs_status_source.dart'
    show WakeFailure;
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/platform/platform.dart';
import 'package:core_engine/core_engine.dart'
    show AnchoredTrustedClock, Market, frozenExchangeCalendar, kSimMarker;
import 'package:core_engine/testing.dart' show MemorySecretVault;
import 'package:domain_contracts/domain_contracts.dart'
    show
        AppRoutes,
        EngineWakeText,
        LedgerFile,
        LedgerOpenRefusalText,
        OperatingMode,
        UiLevel;
import 'package:flutter/foundation.dart' show FlutterError;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:trading_runtime/trading_runtime.dart';

import '../engine/support.dart';

const MethodChannel _ch = MethodChannel(OperatorChannelNames.ops);

/// Kotlin 흉내 — 마지막 알림을 기억한다(`OpsNotifications.remember` · 기억이 띄우기보다 먼저) · 내린 서비스는 알림을 띄우면 다시 선다.
class _Native {
  _Native(this.root);

  final Directory root;
  final List<String> log = <String>[];

  /// 기억한 마지막 알림(앱 데이터 — 프로세스가 죽어도 남는다).
  Map<Object?, Object?>? last;
  int posts = 0;
  bool service = false;

  /// 던질 메서드.
  final Set<String> fails = <String>{};

  Future<Object?> handle(MethodCall c) async {
    log.add(c.method);
    if (c.method == 'postFgs') last = c.arguments as Map<Object?, Object?>;
    if (fails.contains(c.method)) throw PlatformException(code: c.method);
    switch (c.method) {
      case 'paths':
        return <String, Object?>{
          'files': '${root.path}/files',
          'noBackup': '${root.path}/no_backup',
        };
      case 'postFgs':
        posts++;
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
        return true;
    }
    return null;
  }
}

WakeEvent _wake(WakeReason r) => WakeEvent(
  reason: r,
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

  void sql(LedgerFile f, String text) {
    final Database db = sqlite3.open('${engineDir.path}/${f.fileName}');
    try {
      db.execute(text);
    } finally {
      db.close();
    }
  }

  void seed({bool committed = true}) {
    final LedgerFiles f = openFiles(engineDir, clock);
    if (committed) {
      writeSimMode(f.sim, clock, committed: OperatingMode.autoTrade);
    }
    f.close();
  }

  void spoil() => sql(LedgerFile.sim, 'PRAGMA application_id = 1');
  void heal() => sql(
    LedgerFile.sim,
    'PRAGMA application_id = ${LedgerFile.sim.applicationId}',
  );

  /// 원장은 열리고 기동 판정도 되지만 상태 만들기(FGS 재료 · 시각이 깨진 알림 행)에서 던진다.
  void breakStatus() => sql(
    LedgerFile.sim,
    "INSERT INTO alert_event VALUES ('bad', '시각 아님', 'X', 'P2', 'x', 'bad')",
  );
  void mendStatus() =>
      sql(LedgerFile.sim, "DELETE FROM alert_event WHERE alert_id = 'bad'");

  AnchoredTrustedClock offline() => operatorTrustedClock(
    http: MockClient((_) async => http.Response('', 500)),
    vault: MemorySecretVault(),
  );

  final JobCalendars cals = JobCalendars(
    kr: frozenExchangeCalendar(Market.kr),
    us: frozenExchangeCalendar(Market.us),
  );

  /// 새 프로세스 — 호스트 · 표면 · 엔진을 새로 세운다(기억은 [native] 에 남아 있다).
  OperatorEngineHost process({OperatorRuntime? runtime}) {
    late final OperatorEngineHost host;
    return host = OperatorEngineHost(
      ops: AndroidOps(),
      calendars: cals,
      channelNames: kOpsChannelNames,
      onWake: hostWakeHandler(
        ops: AndroidOps(),
        calendars: cals,
        fgs: () => host.fgs,
        runtime: runtime,
        refusal: refusal,
        trusted: offline(),
        retire: () => host.retire(),
        retired: () => host.retired,
      ),
    );
  }

  String text() => native.last!['text']! as String;

  Map<Object?, Object?> staleNotice(String head) => <Object?, Object?>{
    'channel': 'ops_status',
    'text': '$head${EngineWakeText.stale}',
    'level': UiLevel.act.wire,
    'link': AppRoutes.opsWatchdog,
    'rings': const <String>[],
  };
  final Map<Object?, Object?> unknownStale = staleNotice('모드 모름 · ');

  /// 🆕 미결 449(R380) — 알람을 거는 단계가 던졌으면 «상태를 새로 쓰지 못했다» 대신 이 글(할 일이 있는 쪽).
  final Map<Object?, Object?> unknownAlarm = <Object?, Object?>{
    ...unknownStale,
    'text': '모드 모름 · ${EngineWakeText.alarmNotSet}',
  };

  Map<Object?, Object?> remembered({
    required UiLevel level,
    String channel = 'ops_status',
    String text = '앞 프로세스가 띄운 글',
  }) => <Object?, Object?>{
    'channel': channel,
    'text': text,
    'level': level.wire,
    'link': AppRoutes.alertsInbox,
  };

  group('🔴 «정상»이 남지 않는다', () {
    test('엔진 조립 실패(폴더 경로) — 모드 모름 · ACT · 되풀이 = 한 번 → 다음 성공이 푼다', () async {
      seed();
      final OperatorEngineHost h = process();
      await h.handleWake(_wake(WakeReason.alarm));
      final Map<Object?, Object?> good = native.last!;
      expect(good['text'], isNot(contains(EngineWakeText.stale)));

      final OperatorEngineHost next = process();
      native.fails.add('paths');
      final int before = native.posts;
      await next.handleWake(_wake(WakeReason.alarm));
      expect(native.last, unknownStale);
      await next.handleWake(_wake(WakeReason.alarm));
      expect(native.posts, before + 1, reason: '같은 알림은 다시 띄우지 않는다');
      expect(refusal.value, isNull, reason: '«열지 못했다»가 아니다');

      native.fails.clear();
      await next.handleWake(_wake(WakeReason.alarm));
      expect(native.last, good);
    });

    test('엔진 안(상태 만들기) — 이번 판정이 말한 모드 → 다음 성공이 푼다(같은 프로세스)', () async {
      seed();
      final OperatorEngineHost h = process();
      await h.handleWake(_wake(WakeReason.alarm));
      final Map<Object?, Object?> good = native.last!;
      breakStatus();
      await h.handleWake(_wake(WakeReason.alarm));
      expect(native.last, staleNotice('$kSimMarker 실행 중 · '));
      mendStatus();
      await h.handleWake(_wake(WakeReason.alarm));
      expect(native.last, good);
    });

    test(
      '🆕 R380 — 엔진 안에서 실패 + 알람도 못 걺 = 할 일이 있는 글 · 모드 = 이번 판정이 말한 것',
      () async {
        seed();
        final OperatorEngineHost h = process();
        breakStatus();
        native.fails.add('arm');
        await expectLater(
          h.handleWake(_wake(WakeReason.alarm)),
          throwsA(isA<PlatformException>()),
        );
        expect(text(), '$kSimMarker 실행 중 · ${EngineWakeText.alarmNotSet}');
        // 다시 걸리면 그 깨어남의 글이 남는다(상태는 아직 새로 쓰지 못했다).
        native.fails.clear();
        await h.handleWake(_wake(WakeReason.alarm));
        expect(native.last, staleNotice('$kSimMarker 실행 중 · '));
      },
    );

    test('화면 뒤 깨어남(wakeNow) · 서비스 되살림도 같은 길', () async {
      seed();
      native.fails.add('paths');
      final OperatorEngineHost h = process();
      await h.wakeNow();
      expect(native.last, unknownStale);
      native.last = remembered(level: UiLevel.ok);
      await process().handleWake(_wake(WakeReason.revived));
      expect(native.last, unknownStale);
    });

    test('🔴 되살림 = 죽은 사이 낡은 알림을 새로 쓴다(까닭 글자 revived → 처리기 한 번)', () async {
      seed();
      native.last = remembered(level: UiLevel.ok);
      final OperatorEngineHost h = process();
      await h.start();
      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
            OperatorChannelNames.ops,
            const StandardMethodCodec().encodeMethodCall(
              const MethodCall('onWake', <String, Object?>{
                'reason': 'revived',
                'tag': null,
                'scheduledAtMs': null,
                'firedAtMs': 1,
              }),
            ),
            (_) {},
          );
      await h.wakeNow();
      expect(text(), isNot(remembered(level: UiLevel.ok)['text']));
      expect(text(), isNot(contains(EngineWakeText.stale)));
    });

    test('온보딩 미완 = 다음 성공이 걷는다(앱 이름만)', () async {
      seed(committed: false);
      native.fails.add('paths');
      final OperatorEngineHost h = process();
      await h.handleWake(_wake(WakeReason.start));
      expect(native.last, unknownStale);
      native.fails.clear();
      await h.handleWake(_wake(WakeReason.start));
      expect(native.last, isNull);
    });
  });

  group('🔴 더 무거운 알림은 덮지 않는다', () {
    test('풀리지 않은 원장 거부 — 같은 프로세스 · 다음 프로세스', () async {
      seed();
      spoil();
      final OperatorEngineHost h = process();
      await h.handleWake(_wake(WakeReason.alarm));
      final Map<Object?, Object?> refused = native.last!;
      expect(refused['text'], contains(LedgerOpenRefusalText.keepData));
      native.fails.add('paths');
      // 같은 프로세스 — 엔진은 이미 섰다(폴더를 다시 묻지 않는다) → 거부 그대로.
      await h.handleWake(_wake(WakeReason.alarm));
      expect(native.last, refused);
      // 다음 프로세스 — 원장까지 가지도 못했다 → 풀렸는지 모른다.
      final int before = native.posts;
      await process().handleWake(_wake(WakeReason.alarm));
      expect(native.last, refused);
      expect(native.posts, before);
    });

    test('원장이 열린 뒤 던짐 = 거부는 풀렸다 → «열지 못했다»를 남기지 않는다(다음 프로세스도)', () async {
      seed();
      spoil();
      final OperatorEngineHost h = process();
      await h.handleWake(_wake(WakeReason.alarm));
      final Map<Object?, Object?> refused = native.last!;
      heal();
      breakStatus();
      await h.handleWake(_wake(WakeReason.alarm));
      expect(text(), contains(EngineWakeText.stale));
      expect(refusal.value, isNull);
      native.last = refused;
      await process().handleWake(_wake(WakeReason.alarm));
      expect(text(), contains(EngineWakeText.stale));
    });

    test('앞 프로세스의 P0 · 멈춤 = 그대로 · 주의 · 할 일 = 덮는다', () async {
      seed();
      breakStatus();
      Future<bool> replaced(Map<Object?, Object?> standing) async {
        native.last = standing;
        await process().handleWake(_wake(WakeReason.alarm));
        return native.last != standing;
      }

      expect(
        await replaced(remembered(level: UiLevel.act, channel: 'ops_p0')),
        isFalse,
      );
      expect(await replaced(remembered(level: UiLevel.blocked)), isFalse);
      expect(await replaced(remembered(level: UiLevel.act)), isTrue);
      expect(await replaced(remembered(level: UiLevel.watch)), isTrue);
    });

    test('기억을 읽지 못함 · 꼴이 틀림 = 모름 → 띄운다', () async {
      seed();
      native.fails.addAll(<String>['paths', 'lastFgs']);
      native.last = remembered(level: UiLevel.blocked);
      await process().handleWake(_wake(WakeReason.alarm));
      expect(native.last, unknownStale);
      native.fails.remove('lastFgs');
      native.last = remembered(level: UiLevel.blocked, channel: '모르는 채널');
      await process().handleWake(_wake(WakeReason.alarm));
      expect(native.last, unknownStale);
    });
  });

  group('🔴 띄우지 않는 자리', () {
    test('은퇴한 기기 — FGS 를 내린 뒤 깨어남이 던져도 다시 세우지 않는다', () async {
      seed();
      final OperatorEngineHost h = process();
      await h.handleWake(_wake(WakeReason.alarm));
      await h.retire();
      expect(native.service, isFalse);
      final int before = native.posts;
      breakStatus();
      await h.handleWake(_wake(WakeReason.start));
      expect(native.posts, before);
      expect(native.service, isFalse);
    });

    test('은퇴한 기기 — 실제 조립(startOperatorPlatform)에서도 같다', () async {
      seed();
      final LedgerFiles files = openFiles(engineDir, clock);
      addTearDown(files.close);
      final OperatorEngineHost? h = await startOperatorPlatform(
        runtime: OperatorRuntime(
          files: files,
          clock: clock,
          trusted: offline(),
        ),
        refusal: refusal,
        platform: AndroidOps(),
      );
      await h!.wakeNow();
      expect(native.posts, 1);
      breakStatus();
      await h.wakeNow();
      expect(text(), contains(EngineWakeText.stale), reason: '은퇴 전 = 말한다');
      await h.retire();
      native.last = remembered(level: UiLevel.ok);
      final int before = native.posts;
      mendStatus();
      await h.wakeNow();
      expect(native.posts, before + 1, reason: '표면이 살아 있다(대조)');
      await h.retire();
      breakStatus();
      await h.wakeNow();
      expect(native.posts, before + 1);
      expect(native.service, isFalse);
    });

    test('화면 상태만 바꾸지 못함 = FGS 는 이미 새것 → 말하지 않는다', () async {
      seed();
      final LedgerFiles files = openFiles(engineDir, clock);
      addTearDown(files.close);
      final OperatorRuntime rt = OperatorRuntime(
        files: files,
        clock: clock,
        trusted: offline(),
      );
      rt.view.dispose();
      final WakeHandler h = hostWakeHandler(
        ops: AndroidOps(),
        calendars: cals,
        fgs: () => FgsPresenter(AndroidOps().postFgs),
        runtime: rt,
        refusal: refusal,
      );
      await expectLater(
        h(_wake(WakeReason.alarm)),
        throwsA(isA<FlutterError>()),
      );
      expect(native.posts, 1);
      expect(text(), isNot(contains(EngineWakeText.stale)));
    });

    test('알림을 못 띄워도 처음 까닭이 그대로 나간다', () async {
      seed();
      native.fails.addAll(<String>['paths', 'postFgs']);
      final WakeHandler h = hostWakeHandler(
        ops: AndroidOps(),
        calendars: cals,
        fgs: () => FgsPresenter(AndroidOps().postFgs),
        refusal: refusal,
        trusted: offline(),
      );
      await expectLater(
        h(_wake(WakeReason.alarm)),
        throwsA(
          isA<PlatformException>().having(
            (PlatformException e) => e.code,
            'code',
            'paths',
          ),
        ),
      );
      await tellWakeFailed(
        FgsPresenter(AndroidOps().postFgs),
        const WakeFailure(),
      );
    });
  });

  group('🔴 호스트가 서지 못함(이 프로세스에는 깨어남이 오지 않는다)', () {
    for (final String step in <String>[
      'ensureChannels',
      'arm',
      'startService',
      'ready',
    ]) {
      test('$step 실패 = 말하고 그대로 던진다', () async {
        seed();
        native
          ..last = remembered(level: UiLevel.ok)
          ..fails.add(step);
        final LedgerFiles files = openFiles(engineDir, clock);
        addTearDown(files.close);
        await expectLater(
          startOperatorPlatform(
            runtime: OperatorRuntime(files: files, clock: clock),
            refusal: refusal,
            platform: AndroidOps(),
          ),
          throwsA(isA<PlatformException>()),
        );
        expect(native.last, step == 'arm' ? unknownAlarm : unknownStale);
      });
    }

    test('원장도 열리지 않았으면 거부를 말한다(덮지 않는다)', () async {
      native
        ..last = remembered(level: UiLevel.ok)
        ..fails.add('arm');
      refusal.value = LedgerOpenRefused(LedgerFile.sim, StateError('x'));
      await expectLater(
        startOperatorPlatform(refusal: refusal, platform: AndroidOps()),
        throwsA(isA<PlatformException>()),
      );
      expect(text(), contains(LedgerOpenRefusalText.keepData));
    });

    test('실행 묶음은 섰지만 실전 원장이 거부됨 = 방금 말한 거부를 덮지 않는다', () async {
      seed();
      writeLiveMode(engineDir, clock).close();
      sql(LedgerFile.live, 'PRAGMA application_id = 1');
      native
        ..last = remembered(level: UiLevel.ok)
        ..fails.add('arm');
      final LedgerFiles files = openFiles(engineDir, clock);
      addTearDown(files.close);
      await expectLater(
        startOperatorPlatform(
          runtime: OperatorRuntime(files: files, clock: clock),
          refusal: refusal,
          platform: AndroidOps(),
        ),
        throwsA(isA<PlatformException>()),
      );
      expect(refusal.value?.file, LedgerFile.live);
      expect(text(), contains(LedgerOpenRefusalText.keepData));
      expect(native.posts, 1);
    });

    test('앞 프로세스의 거부 — 이번에 열렸으면 덮는다 · 열어 보지 못했으면 그대로', () async {
      seed();
      final Map<Object?, Object?> old = remembered(
        level: UiLevel.blocked,
        text: '장부 · ${LedgerOpenRefusalText.keepData}',
      );
      native
        ..last = old
        ..fails.add('arm');
      await expectLater(
        startOperatorPlatform(refusal: refusal, platform: AndroidOps()),
        throwsA(isA<PlatformException>()),
      );
      expect(native.last, old);
      final LedgerFiles files = openFiles(engineDir, clock);
      addTearDown(files.close);
      await expectLater(
        startOperatorPlatform(
          runtime: OperatorRuntime(files: files, clock: clock),
          refusal: refusal,
          platform: AndroidOps(),
        ),
        throwsA(isA<PlatformException>()),
      );
      expect(native.last, unknownAlarm);
    });
  });

  group('기억한 알림 읽기(lastFgs)', () {
    test('띄운 그대로 돌아온다 · 없음 = null', () async {
      expect(await AndroidOps().lastFgs(), isNull);
      final FgsNotice n = buildFgsWakeStaleNotice();
      await AndroidOps().postFgs(n);
      expect(await AndroidOps().lastFgs(), n);
    });

    test('칸 모자람 · 모르는 채널 · 등급 · 꼴 틀림 = null(지어내지 않는다)', () {
      final Map<Object?, Object?> good = remembered(level: UiLevel.ok);
      expect(fgsNoticeFromWire(good), isNotNull);
      for (final String k in <String>['channel', 'text', 'level', 'link']) {
        expect(
          fgsNoticeFromWire(<Object?, Object?>{...good, k: null}),
          isNull,
          reason: k,
        );
        expect(
          fgsNoticeFromWire(<Object?, Object?>{...good, k: 7}),
          isNull,
          reason: k,
        );
      }
      expect(
        fgsNoticeFromWire(<Object?, Object?>{...good, 'channel': 'x'}),
        isNull,
      );
      expect(
        fgsNoticeFromWire(<Object?, Object?>{...good, 'level': 'x'}),
        isNull,
      );
      expect(fgsNoticeFromWire('x'), isNull);
    });
  });
}
