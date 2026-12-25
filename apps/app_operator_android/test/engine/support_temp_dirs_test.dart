// R422 — 시험 받침의 임시 원장 폴더 정리: 닫지 않은 원장도 닫고 지운다 · 못 지워도 실패시키지 않고 다음 부름이 다시 해 본다.

import 'dart:io';

import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' show Database, sqlite3;

import 'support.dart';

void main() {
  final FakeClock clock = FakeClock(kst(2026, 12, 25, 9, 0));

  test('시험이 닫지 않은 원장(모의 · 실전)도 닫고 폴더를 지운다', () {
    final Directory dir = tempLedgerDir();
    final LedgerFiles files = openFiles(dir, clock);
    final Database live = writeLiveMode(dir, clock);
    deleteTempDirs();
    expect(dir.existsSync(), isFalse);
    expect(() => files.sim.select('SELECT 1'), throwsStateError);
    expect(() => live.select('SELECT 1'), throwsStateError);
  });

  test('시험이 이미 닫은 원장 · 먼저 지운 폴더 = 그대로 지나간다', () {
    final Directory closed = tempLedgerDir();
    openFiles(closed, clock).close();
    final Directory gone = tempLedgerDir()..deleteSync();
    deleteTempDirs();
    expect(closed.existsSync(), isFalse);
    expect(gone.existsSync(), isFalse);
  });

  test('받침 밖에서 연 원장이 잡고 있으면 남겨 두고(실패 0) 닫힌 뒤의 부름이 지운다', () {
    final Directory dir = tempLedgerDir();
    final Database held = sqlite3.open('${dir.path}/held.sqlite')
      ..execute('CREATE TABLE t (a INTEGER)');
    deleteTempDirs();
    expect(dir.existsSync(), isTrue);
    held.close();
    deleteTempDirs();
    expect(dir.existsSync(), isFalse);
  }, skip: Platform.isWindows ? false : '열린 파일을 못 지우는 것은 Windows 뿐이다');
}
