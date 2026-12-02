// 🆕 미결 275(설계 13 §8 R299) 에뮬레이터 확인 — 실제 호스트(Kotlin FGS · 기억한 알림)에서 원장을 열지 못한 기동:
//   ① 모의 운영 원장 → FGS «정상» ② live 파일이 다른 계열 → FGS = 종류별 글자(🆕 R314 · BLOCKED · 앞 «정상»이 남지 않는다) · 빈 화면
//   ③ 온보딩 전 원장 + 다른 계열 live → 거부 → live 를 치움 → FGS = 앱 이름만(기억한 거부를 걷는다).
//
// 🔴 로컬 실측용(CI 밖 — 기기가 있어야 돈다) · 키 · 계좌 0 · 바깥 망 0 · 앱의 실제 원장 폴더를 만지지 않는다(시험 폴더 둘).
// 실행: `flutter test integration_test/ledger_refused_test.dart -d emulator-5554` · 표지 `IT_R299_*` 마다 6초 멈춘다(바깥에서
//   `adb shell dumpsys notification --noredact` 로 FGS 글자를 읽는 자리).

import 'dart:io';

import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/engine/system_clock.dart';
import 'package:app_operator_android/main.dart';
import 'package:app_operator_android/platform/platform.dart';
import 'package:data_sync/data_sync.dart'
    show ModeAxis, SqliteModeStore, openLocalLedger;
import 'package:domain_contracts/domain_contracts.dart'
    show ExecPolicy, LedgerFile, LedgerOpenRefusalText, OperatingMode, RunMode;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sqlite3/sqlite3.dart' show Database, sqlite3;

Future<void> _pause(String marker) async {
  // ignore: avoid_print
  print(marker);
  await Future<void>.delayed(const Duration(seconds: 6));
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const SystemClock clock = SystemClock();

  Future<String> freshDir(String name) async {
    final String dir = '${(await AndroidOps().paths()).noBackup}/$name';
    if (Directory(dir).existsSync()) Directory(dir).deleteSync(recursive: true);
    return dir;
  }

  void brokenLive(String dir) {
    openLocalLedger(dir, RunMode.live, clock: clock.nowUtc).close();
    final Database db = sqlite3.open('$dir/${LedgerFile.live.fileName}');
    db.execute('PRAGMA application_id = 1');
    db.close();
  }

  testWidgets('🔴 live 거부 → FGS = 종류별 글자 · 빈 화면', (WidgetTester tester) async {
    final String dir = await freshDir('r299_it_a');
    final LedgerFiles files = LedgerFiles.open(dir, clock: clock);
    addTearDown(files.close);
    expect(
      SqliteModeStore(files.sim, LedgerFile.sim, clock: clock).record(
        axis: ModeAxis.runMode,
        runMode: RunMode.simInternal,
        execPolicy: ExecPolicy.execute,
        operatingMode: OperatingMode.autoTrade,
        handoverSessionValid: false,
        decisionId: 'D-IT-R299',
      ),
      isNull,
    );
    final String now = clock.nowUtc().toIso8601String();
    files.sim.execute(
      'INSERT INTO onboarding_choice (id, operating_mode, chosen_at, committed_at) VALUES (1, ?, ?, ?)',
      <Object?>[OperatingMode.autoTrade.wire, now, now],
    );
    final OperatorRuntime rt = OperatorRuntime(files: files, clock: clock);
    final LedgerRefusal refusal = LedgerRefusal(null);
    final OperatorEngineHost? host = await startOperatorPlatform(
      runtime: rt,
      refusal: refusal,
    );
    expect(host, isNotNull);
    await rt.wakeNow();
    expect(refusal.value, isNull);
    await _pause('IT_R299_OK');

    brokenLive(dir);
    await rt.wakeNow();
    expect(refusal.value?.file, LedgerFile.live);
    await tester.pumpWidget(
      ProviderScope(child: AutoAlphaQuantOperatorApp(refusal: refusal)),
    );
    await tester.pump();
    for (final String line in <String>[
      LedgerOpenRefusalText.title,
      LedgerOpenRefusalText.keepData,
      LedgerOpenRefusalText.askSupport.todo,
      'LEDGER_NOT_OURS',
    ]) {
      expect(find.text(line), findsOneWidget, reason: line);
    }
    await _pause('IT_R299_REFUSED');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('🔴 온보딩 미완으로 열리면 기억한 거부를 걷는다', (WidgetTester tester) async {
    final String dir = await freshDir('r299_it_b');
    final LedgerFiles files = LedgerFiles.open(dir, clock: clock);
    addTearDown(files.close);
    brokenLive(dir);
    final OperatorRuntime rt = OperatorRuntime(files: files, clock: clock);
    final LedgerRefusal refusal = LedgerRefusal(null);
    await startOperatorPlatform(runtime: rt, refusal: refusal);
    await rt.wakeNow();
    expect(refusal.value?.file, LedgerFile.live);
    await _pause('IT_R299_REFUSED_B');
    for (final FileSystemEntity e in Directory(dir).listSync()) {
      if (e.path.contains('/${LedgerFile.live.fileName}')) e.deleteSync();
    }
    await rt.wakeNow();
    expect(refusal.value, isNull);
    await _pause('IT_R299_CLEARED');
  });
}
