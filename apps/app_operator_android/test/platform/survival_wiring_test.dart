// R306 — o_11 5분 실측이 플랫폼 조립(`startOperatorPlatform`)에 실제로 붙는가(설계 13 §8 R306 · 01 §8 미결 270 ⓓ) — 채널은 흉내 · 원장은 실 SQLite.
//
// 🔵 잡는 것: ① 남은 «재는 중» 행 = 알람을 처음 걸기 **전에** 실패로 ② 화면이 시작하면 알람 목록에 얹힌다(잡 알람도 그대로)
//    ③ 그 알람이 울리면 통과 · 처리기도 돈다 · 다음 재무장에는 없다 ④ 부정확하게 걸리면 실패 ⑤ 자가진단 두 칸을 읽는다
//    ⑥ 플랫폼보다 먼저 연 화면도 시작한다 ⑦ 🔴 원장을 열지 못한 기동(R299)에서도 붙는다 ⑧ 실행 묶음 없음 = 실측 0 ·
//    🆕 ⑨ 묶음을 뒤에 다시 연 프로세스(R375 · 미결 294 ⓒ)도 같다.

import 'dart:io';

import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_runtime_slot.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/platform/platform.dart';
import 'package:core_engine/core_engine.dart' show SurvivalProbeCodes;
import 'package:data_sync/data_sync.dart'
    show
        OnboardingProgressRecord,
        SqliteOnboardingProgressStore,
        SqliteOnboardingStore;
import 'package:domain_contracts/domain_contracts.dart'
    show LedgerFile, OperatingMode, StepState;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import '../engine/support.dart';

const MethodChannel _ch = MethodChannel(OperatorChannelNames.ops);

/// Kotlin 흉내 — 부른 순서 · 건 알람 · 그 순간의 o_11 상태를 적는다.
class _Native {
  final List<String> log = <String>[];
  final List<List<({String tag, int atMs})>> armed =
      <List<({String tag, int atMs})>>[];
  final List<StepState?> stateAtArm = <StepState?>[];
  StepState? Function() state = () => null;
  bool exact = true;
  bool exactAlarm = true;
  bool fgsRunning = true;

  Future<Object?> handle(MethodCall c) async {
    log.add(c.method);
    switch (c.method) {
      case 'arm':
        stateAtArm.add(state());
        final List<Object?> items =
            (c.arguments as Map<Object?, Object?>)['items']! as List<Object?>;
        armed.add(<({String tag, int atMs})>[
          for (final Object? i in items)
            (
              tag: (i! as Map<Object?, Object?>)['tag']! as String,
              atMs: (i as Map<Object?, Object?>)['atMs']! as int,
            ),
        ]);
        return exact;
      case 'diagnose':
        return <String, Object?>{
          'exactAlarm': exactAlarm,
          'fgsRunning': fgsRunning,
        };
    }
    return null;
  }

  Iterable<({String tag, int atMs})> get probe => armed.last.where(
    (({String tag, int atMs}) i) => i.tag.startsWith('o_11@'),
  );
}

Future<void> _wake(String tag, int firedAtMs) async {
  await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .handlePlatformMessage(
        OperatorChannelNames.ops,
        const StandardMethodCodec().encodeMethodCall(
          MethodCall('onWake', <String, Object?>{
            'reason': 'alarm',
            'tag': tag,
            'firedAtMs': firedAtMs,
          }),
        ),
        (_) {},
      );
  await pumpEventQueue();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDownAll(deleteTempDirs);

  late FakeClock clock;
  late Directory dir;
  late LedgerFiles files;
  late _Native native;
  late List<String?> handled;

  void install(Future<Object?> Function(MethodCall)? h) =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_ch, h);

  SqliteOnboardingProgressStore progress() =>
      SqliteOnboardingProgressStore(files.sim, clock: clock);
  OnboardingProgressRecord? last() => progress().lastRecord('o_11');

  setUp(() {
    clock = FakeClock(kst(2026, 12, 8, 9, 0));
    dir = tempLedgerDir();
    files = openFiles(dir, clock);
    SqliteOnboardingStore(
      files.sim,
      clock: clock,
    ).selectOperatingMode(OperatingMode.autoTrade);
    native = _Native()..state = () => last()?.state;
    handled = <String?>[];
    install(native.handle);
  });
  tearDown(() {
    install(null);
    files.close();
  });

  OperatorRuntime rt() => OperatorRuntime(files: files, clock: clock);

  Future<OperatorEngineHost?> start(
    OperatorRuntime? r, {
    LedgerRefusal? refusal,
  }) => startOperatorPlatform(
    runtime: r,
    refusal: refusal,
    platform: AndroidOps(),
    onWake: (WakeEvent e) async => handled.add(e.tag),
  );

  test('🔴 남은 «재는 중» 행 = 알람을 처음 걸기 전에 실패로 · 실측 알람 0', () async {
    progress().record('o_11', StepState.inProgress);
    await start(rt());
    expect(native.stateAtArm.first, StepState.failed);
    expect(last()!.failureReasonCode, SurvivalProbeCodes.processRestarted);
    expect(native.probe, isEmpty);
  });

  test(
    '🔴 화면이 시작 → 알람 목록에 얹힌다(잡 알람 그대로) → 울리면 통과 · 처리기도 돈다 · 다음 재무장에는 없다',
    () async {
      final OperatorRuntime r = rt();
      await start(r);
      final int jobs = native.armed.single.length;
      expect(jobs, greaterThan(0));
      await r.startSurvival();
      expect(last()!.state, StepState.inProgress);
      expect(native.armed.last, hasLength(jobs + 1));
      final ({String tag, int atMs}) a = native.probe.single;
      expect(
        a.atMs,
        clock.nowUtc().add(const Duration(minutes: 5)).millisecondsSinceEpoch,
      );
      // 다른 깨어남의 재무장에도 남는다.
      await _wake('kr_order@20261208', clock.nowUtc().millisecondsSinceEpoch);
      expect(native.probe.single, a);
      expect(last()!.state, StepState.inProgress);
      await _wake(a.tag, a.atMs);
      expect(last()!.state, StepState.verified);
      expect(native.armed.last, hasLength(jobs));
      expect(native.probe, isEmpty);
      expect(handled, <String?>['kr_order@20261208', a.tag]);
    },
  );

  test('🔴 부정확하게 걸렸다(Kotlin 이 말한 값) = 실패', () async {
    final OperatorRuntime r = rt();
    await start(r);
    native.exact = false;
    await r.startSurvival();
    expect(last()!.state, StepState.failed);
    expect(last()!.failureReasonCode, SurvivalProbeCodes.exactAlarmDenied);
  });

  test('🔴 자가진단 두 칸을 읽는다 — 정확 알람 · 상시 알림', () async {
    final OperatorRuntime r = rt();
    await start(r);
    native.exactAlarm = false;
    await r.startSurvival();
    expect(last()!.failureReasonCode, SurvivalProbeCodes.exactAlarmDenied);
    native
      ..exactAlarm = true
      ..fgsRunning = false;
    await r.startSurvival();
    expect(last()!.failureReasonCode, SurvivalProbeCodes.fgsStopped);
    expect(native.probe, isEmpty);
  });

  test('플랫폼보다 먼저 연 화면도 시작한다', () async {
    final OperatorRuntime r = rt();
    await r.startSurvival();
    expect(last(), isNull);
    await start(r);
    await pumpEventQueue();
    expect(last()!.state, StepState.inProgress);
    expect(native.probe, hasLength(1));
  });

  test('🔴 원장을 열지 못한 기동(R299 — live 거부)에서도 실측이 붙는다', () async {
    writeLiveMode(dir, clock).close();
    final Database db = sqlite3.open('${dir.path}/${LedgerFile.live.fileName}');
    db
      ..execute('PRAGMA application_id = 1')
      ..close();
    final LedgerRefusal refusal = LedgerRefusal(null);
    addTearDown(refusal.dispose);
    final OperatorRuntime r = rt();
    await start(r, refusal: refusal);
    expect(refusal.value?.file, LedgerFile.live, reason: '시험의 전제');
    await r.startSurvival();
    expect(last()!.state, StepState.inProgress);
    expect(native.probe, hasLength(1));
  });

  test('실행 묶음 없음 = 실측 0(잡 알람만)', () async {
    progress().record('o_11', StepState.inProgress);
    await start(null);
    expect(native.probe, isEmpty);
    expect(last()!.state, StepState.inProgress);
  });

  test(
    '🔴 🆕 R375 — 뒤에 열린 묶음: 남은 «재는 중» 행 = 실패로 · 실측이 붙어 알람이 울리면 통과',
    () async {
      progress().record('o_11', StepState.inProgress);
      final OperatorRuntime r = rt();
      bool blocked = true;
      final OperatorRuntimeSlot slot = OperatorRuntimeSlot(
        ({void Function(LedgerOpenRefused refused)? onRefused}) async =>
            blocked ? null : r,
      );
      await startOperatorPlatform(
        slot: slot,
        platform: AndroidOps(),
        onWake: (WakeEvent e) async => handled.add(e.tag),
      );
      final int jobs = native.armed.single.length;
      await _wake('kr_order@20261208', clock.nowUtc().millisecondsSinceEpoch);
      expect(last()!.state, StepState.inProgress, reason: '묶음이 없으면 손대지 않는다');
      expect(native.probe, isEmpty);

      blocked = false;
      await slot.ensure();
      expect(last()!.failureReasonCode, SurvivalProbeCodes.processRestarted);
      await r.startSurvival();
      expect(last()!.state, StepState.inProgress);
      expect(native.armed.last, hasLength(jobs + 1));
      final ({String tag, int atMs}) a = native.probe.single;
      await _wake(a.tag, a.atMs);
      expect(last()!.state, StepState.verified);
      expect(handled, <String?>['kr_order@20261208', a.tag]);
    },
  );
}
