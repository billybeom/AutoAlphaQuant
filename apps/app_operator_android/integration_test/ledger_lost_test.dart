// 🆕 미결 295(설계 13 §8 R315) 에뮬레이터 확인 — 실제 파일 시스템 · 실제 호스트(Kotlin FGS)에서 있어야 할 원장이 없는 기동:
//   ① 첫 실행 = 원장을 만든다(옆 이름이 남지 않는다 · 없는 파일의 «크기»가 «없음»으로 읽힌다) ② 실전으로 넘어간 폰의 실전 파일이 사라짐 →
//   FGS = «열리지 않음» 글자(`DB_OPEN_FAILED` · 🆕 R314) · 빈 화면 · 새로 만들지 않는다 ③ 잘린 실전 파일(0바이트) = 거부 · 그대로 ④ 열린 채 파일이 지워짐
//   (POSIX 는 지워진다) = 거부 ⑤ 모의를 잃음 = 거부.
//
// 🔴 로컬 실측용(CI 밖 — 기기가 있어야 돈다) · 키 · 계좌 0 · 바깥 망 0 · 앱의 실제 원장 폴더를 만지지 않는다(시험 폴더).
// 실행: `flutter test integration_test/ledger_lost_test.dart -d emulator-5554` · 표지 `IT_R315_*` 마다 6초 멈춘다(바깥에서
//   `adb shell dumpsys notification --noredact` 로 FGS 글자를 읽는 자리).

import 'dart:io';

import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/engine/system_clock.dart';
import 'package:app_operator_android/main.dart';
import 'package:app_operator_android/platform/platform.dart';
import 'package:data_sync/data_sync.dart' show ModeAxis, SqliteModeStore;
import 'package:domain_contracts/domain_contracts.dart'
    show ExecPolicy, LedgerFile, LedgerOpenRefusalText, OperatingMode, RunMode;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sqlite3/sqlite3.dart' show Database;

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

  void mode(Database db, LedgerFile file) => expect(
    SqliteModeStore(db, file, clock: clock).record(
      axis: ModeAxis.runMode,
      runMode: file == LedgerFile.live ? RunMode.live : RunMode.simInternal,
      execPolicy: file == LedgerFile.live
          ? ExecPolicy.dryRun
          : ExecPolicy.execute,
      operatingMode: OperatingMode.autoTrade,
      handoverSessionValid: file == LedgerFile.live,
      decisionId: 'D-IT-R315',
    ),
    isNull,
  );

  void drop(String dir, LedgerFile file) {
    for (final String s in const <String>['', '-wal', '-shm']) {
      final File f = File('$dir/${file.fileName}$s');
      if (f.existsSync()) f.deleteSync();
    }
  }

  bool refused(Object? Function() open, LedgerFile file) {
    try {
      open();
    } on LedgerOpenRefused catch (e) {
      return e.file == file;
    }
    return false;
  }

  testWidgets('🔴 첫 실행 = 만든다 · 사라진 실전 원장 → FGS = DB_OPEN_FAILED · 빈 화면 한 줄', (
    WidgetTester tester,
  ) async {
    final String dir = await freshDir('r315_it_a');
    LedgerFiles files = LedgerFiles.open(dir, clock: clock);
    expect(files.liveForBoot(), isNull);
    final List<String> made = <String>[
      for (final FileSystemEntity e in Directory(dir).listSync())
        e.uri.pathSegments.last,
    ];
    expect(made, contains(LedgerFile.sim.fileName));
    expect(made.where((String n) => n.contains('.new')), isEmpty);
    // 실전으로 넘어간 폰: 모의 모드 행 · 운영 방식 → 실전 모드 행 → 모의 CLOSE.
    mode(files.sim, LedgerFile.sim);
    final String now = clock.nowUtc().toIso8601String();
    files.sim.execute(
      'INSERT INTO onboarding_choice (id, operating_mode, chosen_at, committed_at) VALUES (1, ?, ?, ?)',
      <Object?>[OperatingMode.autoTrade.wire, now, now],
    );
    mode(files.openLive(), LedgerFile.live);
    SqliteModeStore(
      files.sim,
      LedgerFile.sim,
      clock: clock,
    ).close(decisionId: 'D-IT-R315');
    expect(files.liveForBoot(), isNotNull);
    files.close();

    drop(dir, LedgerFile.live);
    files = LedgerFiles.open(dir, clock: clock);
    addTearDown(files.close);
    final OperatorRuntime rt = OperatorRuntime(files: files, clock: clock);
    final LedgerRefusal refusal = LedgerRefusal(null);
    expect(
      await startOperatorPlatform(runtime: rt, refusal: refusal),
      isNotNull,
    );
    await rt.wakeNow();
    expect(refusal.value?.file, LedgerFile.live);
    expect(File('$dir/${LedgerFile.live.fileName}').existsSync(), isFalse);
    await tester.pumpWidget(
      ProviderScope(child: AutoAlphaQuantOperatorApp(refusal: refusal)),
    );
    await tester.pump();
    // 🆕 R314 — 종류별 글자(사라짐 = «열리지 않음»).
    for (final String line in <String>[
      LedgerOpenRefusalText.title,
      LedgerOpenRefusalText.keepData,
      LedgerOpenRefusalText.checkStorage.todo,
      'DB_OPEN_FAILED',
    ]) {
      expect(find.text(line), findsOneWidget, reason: line);
    }
    await _pause('IT_R315_LOST');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('🔴 잘린 실전 원장(0바이트) = 거부 · 그대로', (WidgetTester tester) async {
    final String dir = await freshDir('r315_it_b');
    LedgerFiles files = LedgerFiles.open(dir, clock: clock);
    mode(files.openLive(), LedgerFile.live);
    files.close();
    final File live = File('$dir/${LedgerFile.live.fileName}')
      ..writeAsBytesSync(const <int>[], flush: true);
    files = LedgerFiles.open(dir, clock: clock);
    addTearDown(files.close);
    expect(refused(files.liveForBoot, LedgerFile.live), isTrue);
    expect(refused(files.openLive, LedgerFile.live), isTrue);
    expect(live.lengthSync(), 0);
  });

  testWidgets('🔴 열린 채 파일이 지워짐 = 거부(실전 · 모의)', (WidgetTester tester) async {
    final String dir = await freshDir('r315_it_c');
    final LedgerFiles files = LedgerFiles.open(dir, clock: clock);
    addTearDown(files.close);
    mode(files.openLive(), LedgerFile.live);
    expect(files.liveForBoot(), isNotNull);
    final File live = File('$dir/${LedgerFile.live.fileName}');
    live.renameSync('${live.path}.moved');
    expect(refused(files.liveForBoot, LedgerFile.live), isTrue);
    // 같은 이름이 돌아와도 이 프로세스의 연결로는 돌지 않는다 · 새로 열면 열린다.
    File('${live.path}.moved').renameSync(live.path);
    expect(refused(files.liveForBoot, LedgerFile.live), isTrue);
    final LedgerFiles again = LedgerFiles.open(dir, clock: clock);
    addTearDown(again.close);
    expect(again.liveForBoot(), isNotNull);
    live.deleteSync();
    expect(refused(again.liveForBoot, LedgerFile.live), isTrue);
    File('$dir/${LedgerFile.sim.fileName}').deleteSync();
    expect(refused(again.liveForBoot, LedgerFile.sim), isTrue);
  });

  testWidgets('🔴 모의를 잃음(실전 파일은 있다) = 거부 · 새로 만들지 않는다', (
    WidgetTester tester,
  ) async {
    final String dir = await freshDir('r315_it_d');
    final LedgerFiles files = LedgerFiles.open(dir, clock: clock);
    mode(files.openLive(), LedgerFile.live);
    files.close();
    drop(dir, LedgerFile.sim);
    expect(
      refused(() => LedgerFiles.open(dir, clock: clock), LedgerFile.sim),
      isTrue,
    );
    expect(File('$dir/${LedgerFile.sim.fileName}').existsSync(), isFalse);
  });
}
