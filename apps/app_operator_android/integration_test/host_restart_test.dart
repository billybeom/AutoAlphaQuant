// 🆕 미결 486(설계 13 §8 R382) 에뮬레이터 확인 — 실제 호스트(Kotlin FGS) · 실제 앱 생명주기에서 서지 못한 호스트가 앱을 앞으로 가져올 때
// 다시 서는가: ① 알람을 거는 일이 던짐 → 호스트가 서지 못함(글자) ② 나갔다 돌아옴 · 아직 막힘 → 한 번 더 해 보고 같은 글자 ③ 풀린 뒤
//   나갔다 돌아옴 → 다시 섬 · 모아 둔 깨어남이 돌아 «정상» · 당김 주기 · 화면 창구 ④ 또 나갔다 돌아옴 → 다시 세우지 않음.
//
// 🔴 로컬 실측용(CI 밖 — 기기가 있어야 돈다) · 키 · 계좌 0 · 바깥 망 0 · 실패는 Dart 쪽 채널 한 칸(`arm`)만 흉내 낸다(나머지는 실물).
// 실행: `flutter test integration_test/host_restart_test.dart -d emulator-5554` · 표지 `IT_R382_GO_*` 를 보면 바깥에서
//   `adb shell input keyevent HOME` → `adb shell am start -n <패키지>/<MainActivity>` 로 나갔다 돌아온다(그 밖의 표지마다 6초 멈춘다 —
//   `adb shell dumpsys notification --noredact` · `dumpsys alarm` 을 읽는 자리).

import 'dart:io';

import 'package:app_operator_android/app/operator_ops_status.dart';
import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/engine/command_pull.dart'
    show CommandPullCadence, CommandPullPhase;
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/engine/system_clock.dart';
import 'package:app_operator_android/platform/platform.dart';
import 'package:data_sync/data_sync.dart' show ModeAxis, SqliteModeStore;
import 'package:domain_contracts/domain_contracts.dart'
    show EngineWakeText, ExecPolicy, LedgerFile, OperatingMode, RunMode;
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

/// 알람을 거는 일만 던질 수 있는 실물 채널 — 시작 횟수를 센다.
class _Ops extends AndroidOps {
  bool failArm = true;
  int starts = 0;
  int arms = 0;

  @override
  Future<void> ensureChannels(Map<String, String> names) {
    starts++;
    return super.ensureChannels(names);
  }

  @override
  Future<bool> arm(List<AlarmItem> items) {
    arms++;
    return failArm
        ? Future<bool>.error(PlatformException(code: 'it_r382'))
        : super.arm(items);
  }
}

void _mark(String marker) {
  // ignore: avoid_print
  print(marker);
}

Future<void> _pause(String marker) async {
  _mark(marker);
  await Future<void>.delayed(const Duration(seconds: 6));
}

Future<void> _until(bool Function() done, String what) async {
  for (int i = 0; i < 600 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  expect(done(), isTrue, reason: what);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  test('🔴 서지 못한 호스트 → 앱을 앞으로 → 다시 선다(실제 FGS · 생명주기)', () async {
    final _Ops ops = _Ops();
    final String dir = '${(await ops.paths()).noBackup}/r382_it';
    if (Directory(dir).existsSync()) {
      Directory(dir).deleteSync(recursive: true);
    }
    const SystemClock clock = SystemClock();
    final LedgerFiles files = LedgerFiles.open(dir, clock: clock);
    CommandPullCadence? cadence;
    try {
      expect(
        SqliteModeStore(files.sim, LedgerFile.sim, clock: clock).record(
          axis: ModeAxis.runMode,
          runMode: RunMode.simInternal,
          execPolicy: ExecPolicy.execute,
          operatingMode: OperatingMode.autoTrade,
          handoverSessionValid: false,
          decisionId: 'D-IT-R382',
        ),
        isNull,
      );
      final String now = clock.nowUtc().toIso8601String();
      files.sim.execute(
        'INSERT INTO onboarding_choice (id, operating_mode, chosen_at, committed_at) VALUES (1, ?, ?, ?)',
        <Object?>[OperatingMode.autoTrade.wire, now, now],
      );
      final OperatorRuntime rt = OperatorRuntime(
        files: files,
        clock: clock,
        deviceId: await deviceIdOrNull(ops),
      );
      Future<List<String?>> board() async => <String?>[
        for (final r in (await OperatorOpsStatusRepository(rt).board()).rows)
          r.stateLabel,
      ];
      await expectLater(
        startOperatorPlatform(
          runtime: rt,
          platform: ops,
          pullCadence: (Future<void> Function() pull) =>
              cadence = operatorPullCadence(pull),
        ),
        throwsA(isA<PlatformException>()),
      );
      expect(ops.starts, 1);
      expect(rt.view.value, isNull);
      expect(await board(), contains(EngineWakeText.alarmNotSet));
      await _pause('IT_R382_DOWN');

      _mark('IT_R382_GO_1');
      await _until(() => ops.starts == 2, '돌아오면 한 번 더 시작한다');
      expect(cadence, isNull);
      await _pause('IT_R382_STILL_DOWN');

      ops.failArm = false;
      _mark('IT_R382_GO_2');
      await _until(() => rt.view.value != null, '모아 둔 깨어남이 돌았다');
      expect(ops.starts, 3);
      expect(cadence?.phase, CommandPullPhase.foreground);
      expect(await board(), isNot(contains(EngineWakeText.alarmNotSet)));
      rt.view.value = null;
      await rt.wakeNow();
      expect(rt.view.value, isNotNull);
      await _pause('IT_R382_UP');

      _mark('IT_R382_GO_3');
      await Future<void>.delayed(const Duration(seconds: 15));
      expect(ops.starts, 3);
      _mark('IT_R382_DONE');
    } finally {
      cadence?.stop();
      files.close();
      Directory(dir).deleteSync(recursive: true);
    }
  }, timeout: const Timeout(Duration(minutes: 5)));
}
