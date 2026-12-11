// 🆕 미결 325 ⓑ(설계 13 §8 R346 · D9f2b1) — X1 로 넘겨받은 새 폰의 첫 실행 판정 — 실 SQLite(엔진 원장 폴더) · 실 갱신 훅.
//
// 🔵 잡는 것: ① 모의 커밋 = 끝(그대로 · 기기 id · 실전 원장과 무관) ② 새 폰(모의 커밋 0) = 실전 모드 행 ∧ 이 기기 마지막 복구의 승인 2
//    DONE 일 때만 끝 — 받기만 · 재구성 · 골든 · 체크리스트까지 = 아니다 ③ 🔴 닫힌 쪽 = 다른 기기 복구 · 기기 id 없음 · 실전 모드 행 없음 ·
//    실전 원장 없음 · 열지 못함 = 아니다(오류 0 · 모의는 그대로 듣는다) ④ 승인이 적히면 다시 낸다(실전 원장 훅 · 같은 값 = 한 번)
//    ⑤ 받기 신호 = 그 전엔 없던 실전 원장을 다시 찾는다 · 듣기 = 신호 하나 · 듣기 끝 = 뗌.
import 'dart:async';
import 'dart:io';

import 'package:app_operator_android/app/operator_onboarding.dart';
import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_x1_receive.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:core_engine/core_engine.dart'
    show BackupManifest, MigrationKind, RecoveryStep, TrustedClock;
import 'package:data_sync/data_sync.dart'
    show SqliteRecoveryJournal, openLocalLedger;
import 'package:domain_contracts/domain_contracts.dart'
    show LedgerFile, OperatingMode, RunMode;
import 'package:flutter/foundation.dart' show ValueNotifier, VoidCallback;
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' show Database;

import '../engine/support.dart';

const String _dev = 'dev-new';

class _Trusted implements TrustedClock {
  _Trusted(this.at);
  DateTime? at;
  @override
  DateTime? trustedNowUtc() => at;
}

/// 듣는 수를 세는 신호.
class _CountingSignal extends ValueNotifier<int> {
  _CountingSignal() : super(0);
  int listeners = 0;

  @override
  void addListener(VoidCallback listener) {
    listeners++;
    super.addListener(listener);
  }

  @override
  void removeListener(VoidCallback listener) {
    listeners--;
    super.removeListener(listener);
  }
}

/// 받기 흐름(신호만 쓴다 · 포트 0).
class _Receive extends OperatorX1PlanReceive {
  _Receive({
    required super.ledgerDir,
    required super.trusted,
    required super.clock,
  }) : super(deviceId: _dev, ports: () async => null);

  final _CountingSignal signal = _CountingSignal();

  @override
  ValueNotifier<int> get received => signal;
}

void main() {
  tearDownAll(deleteTempDirs);

  late FakeClock clock;
  late Directory dir;
  late LedgerFiles files;
  late _Trusted trusted;

  setUp(() {
    clock = FakeClock(kst(2027, 2, 10, 10, 0));
    dir = tempLedgerDir();
    files = openFiles(dir, clock);
    trusted = _Trusted(clock.nowUtc());
  });
  tearDown(() => files.close());

  OperatorRuntime rt({String? deviceId = _dev, OperatorX1PlanReceive? rx}) =>
      OperatorRuntime(
        files: files,
        clock: clock,
        trusted: trusted,
        deviceId: deviceId,
        x1PlanReceive: rx,
      );

  /// 받은 실전 원장(옛 폰의 실전 모드 행 · [mode] = false 면 모드 행 0) + [device] 의 복구 시작(RESTORED) + [steps] DONE ·
  /// 다른 연결로 쓰고 닫는다(엔진 원장 묶음은 아직 실전을 열지 않았다) → 복구 run id.
  String placed({
    String device = _dev,
    bool mode = true,
    List<RecoveryStep> steps = const <RecoveryStep>[],
  }) {
    final Database live = mode
        ? writeLiveMode(dir, clock)
        : openLocalLedger(dir.path, RunMode.live, clock: clock.nowUtc);
    try {
      final ({String? runId, String? rejectCode}) s =
          SqliteRecoveryJournal(live, deviceId: device, trusted: trusted).start(
            kind: MigrationKind.plan,
            operatingMode: OperatingMode.autoTrade,
            decisionId: 'D03-x',
            operatorEpoch: 3,
            manifest: BackupManifest(
              sha256: 'a' * 64,
              chainHash: '3f9a1c07${'0' * 56}',
              authoredDate: '2027-02-09',
              schemaVersion: 1,
              hashFormatVersion: 1,
              operatorEpoch: 2,
              writerDeviceId: 'dev-old',
            ),
          );
      expect(s.rejectCode, isNull);
      for (final RecoveryStep st in steps) {
        done(live, s.runId!, st);
      }
      return s.runId!;
    } finally {
      live.close();
    }
  }

  const List<RecoveryStep> all = <RecoveryStep>[
    RecoveryStep.gapRebuilt,
    RecoveryStep.goldenSelfTest,
    RecoveryStep.checklistConfirmed,
    RecoveryStep.biometricConfirmed,
  ];

  Future<void> until(bool Function() ok) async {
    for (int i = 0; i < 200 && !ok(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(ok(), isTrue);
  }

  test('모의 커밋 = 끝(그대로 — 기기 id · 실전 원장과 무관)', () async {
    writeSimMode(files.sim, clock, committed: OperatingMode.autoTrade);
    expect(await watchOnboardingDone(rt(deviceId: null)).first, isTrue);
    expect(operatorX1HandedOver(rt()), isFalse, reason: '실전 원장 없음');
  });

  test(
    '🔴 X1 새 폰 = 승인 2(생체) DONE 때만 끝 — 그 전 단계 = 아니다 · 적히면 다시 낸다 · 같은 값 = 한 번',
    () async {
      final String run = placed();
      final List<bool> got = <bool>[];
      final StreamSubscription<bool> sub = watchOnboardingDone(rt())
          .listen(got.add);
      addTearDown(sub.cancel);
      await until(() => got.isNotEmpty);
      await pumpEventQueue();
      expect(got, <bool>[false], reason: '모의 · 실전 두 원천의 첫 값 = 한 번');
      final Database live = files.liveIfExists()!;
      for (final RecoveryStep st in all.take(3)) {
        done(live, run, st);
        await pumpEventQueue();
        expect(got, <bool>[false], reason: '${st.wire} 까지 = 아니다');
        expect(operatorX1HandedOver(rt()), isFalse);
      }
      done(live, run, RecoveryStep.biometricConfirmed);
      await until(() => got.length >= 2);
      expect(got, <bool>[false, true]);
      expect(operatorX1HandedOver(rt()), isTrue);
    },
  );

  group('🔴 닫힌 쪽 = 아니다', () {
    test('다른 기기의 복구', () {
      placed(device: 'dev-other', steps: all);
      expect(operatorX1HandedOver(rt()), isFalse);
    });

    test('기기 id 없음', () {
      placed(steps: all);
      expect(operatorX1HandedOver(rt(deviceId: null)), isFalse);
      expect(operatorX1HandedOver(rt()), isTrue);
    });

    test('실전 모드 행 없음', () {
      placed(mode: false, steps: all);
      expect(operatorX1HandedOver(rt()), isFalse);
    });

    test('실전 원장 없음', () {
      expect(operatorX1HandedOver(rt()), isFalse);
      expect(files.liveIfExists(), isNull);
    });

    test('실전 원장을 열지 못함 = 아니다 · 오류 0 · 모의 커밋은 그대로 듣는다', () async {
      File('${dir.path}/${LedgerFile.live.fileName}').writeAsStringSync('x');
      expect(operatorX1HandedOver(rt()), isFalse);
      final List<bool> got = <bool>[];
      final List<Object> errors = <Object>[];
      final StreamSubscription<bool> sub = watchOnboardingDone(rt())
          .listen(got.add, onError: errors.add);
      addTearDown(sub.cancel);
      await until(() => got.isNotEmpty);
      writeSimMode(files.sim, clock, committed: OperatingMode.autoTrade);
      await until(() => got.length >= 2);
      expect(got, <bool>[false, true]);
      expect(errors, isEmpty);
    });
  });

  test('🔴 받기 신호 = 그 전엔 없던 실전 원장을 다시 찾는다 · 듣기 = 신호 하나 · 듣기 끝 = 뗌', () async {
    final _Receive rx = _Receive(
      ledgerDir: files.directory,
      trusted: trusted,
      clock: clock,
    );
    final List<bool> got = <bool>[];
    final StreamSubscription<bool> sub = watchOnboardingDone(rt(rx: rx))
        .listen(got.add);
    await until(() => got.isNotEmpty);
    // 🆕 D9f2b2a(R348) — 실행 묶음이 받기 신호를 늘 하나 듣는다(받은 뒤 엔진 깨어남) → 듣기 = + 하나.
    expect(rx.signal.listeners, 2);
    placed(steps: all);
    await pumpEventQueue();
    expect(got, <bool>[false], reason: '실전 원장을 아직 듣지 않는다');
    rx.signal.value++;
    await until(() => got.length >= 2);
    expect(got, <bool>[false, true]);
    await sub.cancel();
    expect(rx.signal.listeners, 1, reason: '듣기 끝 = 뗌(실행 묶음 깨어남만 남는다)');
  });
}

/// [run] 의 [step] DONE 1행.
void done(Database db, String run, RecoveryStep step) => db.execute(
  'INSERT INTO migration_step (run_id, step, state, detail_json, at) '
  "VALUES (?, ?, 'DONE', '{}', '2027-02-10T01:05:00.000Z')",
  <Object?>[run, step.wire],
);
