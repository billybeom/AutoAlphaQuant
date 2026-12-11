// 🆕 미결 326(설계 13 §8 R346 · R315 ML2) — 원장 밖 표식 — 실 SQLite · 실 파일(원장 폴더 · 표식 폴더 따로).
//
// 🔵 잡는 것: ① 모드 행을 읽은 깨어남 뒤에만 쓴다(빈 폰 = 0 · 모의 = 모의만 · 실전 = 둘 · X1 새 폰(모의 빈 채 실전) = 실전만)
//    ② 🔴 표식이 있는데 그 원장 파일이 없다 = 거부(첫 실행으로 읽지 않는다 · 만들지 않는다) — 실전(X1 새 폰) · 모의(체험 중) · 둘 함께
//    ③ 표식 자리에 무엇이든 있으면 있다 ④ 🔴 표식을 쓰지 못함 = 거부 ⑤ 표식 폴더 없음(null) = 보지도 쓰지도 않는다(전과 같다).
import 'dart:io';

import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/platform/platform.dart'
    show OperatorPaths, operatorLedgerFiles;
import 'package:domain_contracts/domain_contracts.dart'
    show LedgerFile, OperatingMode;
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  tearDownAll(deleteTempDirs);

  late FakeClock clock;
  late Directory dir;
  late Directory marks;

  setUp(() {
    clock = FakeClock(kst(2026, 12, 11, 8, 30));
    dir = tempLedgerDir();
    marks = tempLedgerDir();
  });

  LedgerFiles open() =>
      LedgerFiles.open(dir.path, clock: clock, markerDirectory: marks.path);

  File marker(String name) => File('${marks.path}/$name');
  bool marked(String name) => marker(name).existsSync();
  File ledger(LedgerFile f) => File('${dir.path}/${f.fileName}');

  LedgerOpenRefused refusedBy(Object? Function() open) {
    try {
      open();
    } on LedgerOpenRefused catch (e) {
      return e;
    }
    throw TestFailure('열렸다');
  }

  test('이름 = 정해진 둘(앱 데이터 지우기만 지운다 — 이름이 바뀌면 옛 표식을 못 본다)', () {
    expect(kLedgerStartedSimMarker, 'aaq_started_sim');
    expect(kLedgerStartedLiveMarker, 'aaq_started_live');
  });

  test('빈 폰(모드 행 0) = 표식 0 · 처음 그대로(null)', () {
    final LedgerFiles f = open();
    addTearDown(f.close);
    expect(f.liveForBoot(), isNull);
    expect(marks.listSync(), isEmpty);
  });

  test('모의 모드 행을 읽은 깨어남 뒤 = 모의 표식만', () {
    final LedgerFiles f = open();
    addTearDown(f.close);
    writeSimMode(f.sim, clock, committed: OperatingMode.autoTrade);
    expect(marks.listSync(), isEmpty, reason: '쓰는 때 = 깨어남 뒤');
    expect(f.liveForBoot(), isNull);
    expect(marked(kLedgerStartedSimMarker), isTrue);
    expect(marked(kLedgerStartedLiveMarker), isFalse);
  });

  test('실전 = 둘 다 · 다시 깨어나도 그대로(지우지 않는다)', () {
    final LedgerFiles f = open();
    addTearDown(f.close);
    writeSimMode(f.sim, clock, committed: OperatingMode.autoTrade);
    writeLiveMode(dir, clock).close();
    expect(f.liveForBoot(), isNotNull);
    expect(marked(kLedgerStartedSimMarker), isTrue);
    expect(marked(kLedgerStartedLiveMarker), isTrue);
    expect(f.liveForBoot(), isNotNull);
    expect(marks.listSync(), hasLength(2));
  });

  test('X1 새 폰(모의가 빈 채 실전) = 실전 표식만', () {
    final LedgerFiles f = open();
    addTearDown(f.close);
    writeLiveMode(dir, clock).close();
    expect(f.liveForBoot(), isNotNull);
    expect(marked(kLedgerStartedLiveMarker), isTrue);
    expect(marked(kLedgerStartedSimMarker), isFalse);
  });

  test('실전 파일은 있는데 실전 모드 행 0(세션 시작 · 커밋 전) = 실전 표식 0', () {
    final LedgerFiles f = open();
    addTearDown(f.close);
    writeSimMode(f.sim, clock, committed: OperatingMode.autoTrade);
    expect(f.openLive(), isNotNull);
    expect(f.liveForBoot(), isNotNull);
    expect(marked(kLedgerStartedLiveMarker), isFalse);
    expect(marked(kLedgerStartedSimMarker), isTrue);
  });

  test('🔴 실전 표식이 있는데 실전 파일이 없다 = 거부(live) — 첫 실행으로 읽지 않는다 · 만들지 않는다 · 표식이 없으면 그대로 null', () {
    final LedgerFiles f = open();
    addTearDown(f.close);
    expect(f.liveForBoot(), isNull);
    marker(kLedgerStartedLiveMarker).createSync();
    expect(refusedBy(f.liveForBoot).file, LedgerFile.live);
    expect(refusedBy(f.openLive).file, LedgerFile.live);
    expect(ledger(LedgerFile.live).existsSync(), isFalse);
    expect(marked(kLedgerStartedLiveMarker), isTrue, reason: '지우지 않는다');
  });

  test('🔴 모의 표식이 있는데 모의 파일이 없다 = 거부(sim) · 만들지 않는다(체험 중 모의만 · 두 파일 함께)', () {
    marker(kLedgerStartedSimMarker).createSync();
    expect(refusedBy(open).file, LedgerFile.sim);
    expect(ledger(LedgerFile.sim).existsSync(), isFalse);
    marker(kLedgerStartedLiveMarker).createSync();
    expect(refusedBy(open).file, LedgerFile.sim);
    expect(ledger(LedgerFile.sim).existsSync(), isFalse);
  });

  test('표식 자리에 무엇이든 있으면 있다(폴더도)', () {
    Directory('${marks.path}/$kLedgerStartedLiveMarker').createSync();
    final LedgerFiles f = open();
    addTearDown(f.close);
    expect(refusedBy(f.liveForBoot).file, LedgerFile.live);
  });

  test('🔴 표식을 쓰지 못함 = 거부(그 원장 축)', () {
    final File blocker = File('${marks.path}/blocked')..writeAsStringSync('x');
    final LedgerFiles f = LedgerFiles.open(
      dir.path,
      clock: clock,
      markerDirectory: blocker.path,
    );
    addTearDown(f.close);
    expect(f.liveForBoot(), isNull, reason: '모드 행 0 = 쓸 것 0');
    writeSimMode(f.sim, clock, committed: OperatingMode.autoTrade);
    expect(refusedBy(f.liveForBoot).file, LedgerFile.sim);
    writeLiveMode(dir, clock).close();
    expect(refusedBy(f.liveForBoot).file, LedgerFile.live);
  });

  test('🔴 운영 여는 법(화면 · 엔진 한 자리) = 원장 noBackup/engine · 표식 noBackup', () {
    final LedgerFiles f = operatorLedgerFiles(
      OperatorPaths(files: '${dir.path}/files', noBackup: marks.path),
      clock: clock,
    );
    addTearDown(f.close);
    expect(f.directory, '${marks.path}/engine');
    expect(f.markerDirectory, marks.path);
    writeSimMode(f.sim, clock, committed: OperatingMode.autoTrade);
    expect(f.liveForBoot(), isNull);
    expect(marked(kLedgerStartedSimMarker), isTrue);
  });

  test('표식 폴더 없음(null) = 보지도 쓰지도 않는다(전과 같다)', () {
    final LedgerFiles f = openFiles(dir, clock);
    addTearDown(f.close);
    expect(f.markerDirectory, isNull);
    writeSimMode(f.sim, clock, committed: OperatingMode.autoTrade);
    writeLiveMode(dir, clock).close();
    expect(f.liveForBoot(), isNotNull);
    expect(marks.listSync(), isEmpty);
  });
}
