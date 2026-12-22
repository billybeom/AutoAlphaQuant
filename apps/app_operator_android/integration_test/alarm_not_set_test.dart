// 🆕 미결 449(설계 13 §8 R380) 에뮬레이터 확인 — 실제 호스트(Kotlin FGS)에서 다음 알람을 걸지 못했을 때의 상시 알림 · 감시 보드:
//   ① 모의 운영 원장 + 호스트 시작 → «정상» ② 다시 거는 일이 던짐 → «다음 알람을 걸지 못했습니다» · 보드 맨 앞 행 ③ 명령 당김(앱을 앞으로
//   가져올 때와 같은 길) → 다시 걸림 → «정상».
//
// 🔴 로컬 실측용(CI 밖 — 기기가 있어야 돈다) · 키 · 계좌 0 · 바깥 망 0 · 실패는 Dart 쪽 채널 한 칸(`arm`)만 흉내 낸다(알림 · 알람은 실물).
// 실행: `flutter test integration_test/alarm_not_set_test.dart -d emulator-5554` · 표지 `IT_R380_*` 마다 6초 멈춘다(바깥에서
//   `adb shell dumpsys notification --noredact` 로 FGS 글자를 읽는 자리).

import 'dart:io';

import 'package:app_operator_android/app/operator_ops_status.dart';
import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/engine/system_clock.dart';
import 'package:app_operator_android/platform/platform.dart';
import 'package:data_sync/data_sync.dart' show ModeAxis, SqliteModeStore;
import 'package:domain_contracts/domain_contracts.dart'
    show
        EngineWakeText,
        ExecPolicy,
        LedgerFile,
        OperatingMode,
        RunMode,
        WatchdogBoardVm;
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

/// 알람을 거는 일만 던질 수 있는 실물 채널.
class _Ops extends AndroidOps {
  bool failArm = false;

  @override
  Future<bool> arm(List<AlarmItem> items) => failArm
      ? Future<bool>.error(PlatformException(code: 'it_r380'))
      : super.arm(items);
}

Future<void> _pause(String marker) async {
  // ignore: avoid_print
  print(marker);
  await Future<void>.delayed(const Duration(seconds: 6));
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  test('🔴 다음 알람을 걸지 못함 → 상시 알림 · 감시 보드가 말한다 → 다시 걸리면 풀린다', () async {
    final _Ops ops = _Ops();
    final String dir = '${(await ops.paths()).noBackup}/r380_it';
    if (Directory(dir).existsSync()) Directory(dir).deleteSync(recursive: true);
    const SystemClock clock = SystemClock();
    final LedgerFiles files = LedgerFiles.open(dir, clock: clock);
    try {
      expect(
        SqliteModeStore(files.sim, LedgerFile.sim, clock: clock).record(
          axis: ModeAxis.runMode,
          runMode: RunMode.simInternal,
          execPolicy: ExecPolicy.execute,
          operatingMode: OperatingMode.autoTrade,
          handoverSessionValid: false,
          decisionId: 'D-IT-R380',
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
      final OperatorEngineHost host = (await startOperatorPlatform(
        runtime: rt,
        platform: ops,
      ))!;
      final OperatorOpsStatusRepository status = OperatorOpsStatusRepository(
        rt,
      );
      await rt.wakeNow();
      expect(host.alarms.any, isFalse);
      await _pause('IT_R380_OK');

      ops.failArm = true;
      await expectLater(host.rearm(), throwsA(isA<PlatformException>()));
      final WatchdogBoardVm bad = await status.board();
      expect(bad.rows.first.stateLabel, EngineWakeText.alarmNotSet);
      expect(bad.rows.first.graceText, EngineWakeText.alarmNotSetTodo);
      await _pause('IT_R380_NOT_SET');

      ops.failArm = false;
      await host.pullNow();
      expect(host.alarms.any, isFalse);
      expect(
        (await status.board()).rows.map((r) => r.stateLabel),
        isNot(contains(EngineWakeText.alarmNotSet)),
      );
      await _pause('IT_R380_BACK');
    } finally {
      files.close();
      Directory(dir).deleteSync(recursive: true);
    }
  });
}
