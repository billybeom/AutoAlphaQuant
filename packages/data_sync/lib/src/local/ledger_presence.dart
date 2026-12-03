// 원장 파일 자리의 사실 — 열기 **앞**에 파일만 보고 «처음 만드는 자리»와 «있던 원장이 사라진 자리»를 가른다
// (설계 13 §8 R315 · 01 §8 미결 295).
//
// 🔴 열고 나서 보면 늦다 — SQLite 는 0바이트 파일을 빈 DB 로 열면서 옆에 남은 `-wal` 을 **지운다**(쓰다 만 기록이 그 안에만 있을 수 있다).
// 🔴 우리가 만드는 원장은 다 만든 뒤에야 제 이름을 얻는다(`openLocalLedger`) → 제 이름의 빈 파일 · 본체 없이 남은 곁 파일은 «만들다 만
//    것»이 아니라 있던 원장이 사라진 것이다 — 새로 만들지 않는다.
// 🆕 R314(미결 275 ⓐ) — 머리 깨짐 = [LedgerOpenKind.openFailed] + 손상 · 식별 없음 = [LedgerOpenKind.notOurs]. 🔴 [ledgerFileExists] 는 종류를
//    붙이지 않는다 — 부르는 쪽이 «사라짐»([StateError])과 «볼 수 없음»(입출력)을 가른다(종류는 여는 길 `openLocalLedger` 가 «열리지 않음»으로).
// 🔴 파일을 지우거나 옮기거나 쓰지 않는다(읽기만 — [settleLedger] 하나만 이미 커밋된 것을 본 파일로 내린다).

import 'dart:convert' show ascii;
import 'dart:io' show File, PathNotFoundException, RandomAccessFile;

import 'package:core_engine/core_engine.dart' show LedgerOpenKind;
import 'package:domain_contracts/domain_contracts.dart' show LedgerFile;
import 'package:sqlite3/sqlite3.dart' show Database, Row;

import 'ledger_open_refusal.dart';

/// SQLite 가 원장 옆에 두는 파일(WAL · 공유 메모리 · 되돌림 저널).
const List<String> kLedgerSidecars = <String>['-wal', '-shm', '-journal'];

/// [directory] 에 [file] 원장이 있나 — false = 한 번도 만든 적 없는 자리(만들어도 된다).
///
/// 🔴 던지는 것(열지도 만들지도 않는다): 빈 파일(0바이트) · 본체 없이 곁 파일만 남음 = [StateError] · 볼 수 없음(권한 · 입출력) =
/// 그 실패 그대로 — «못 본 것»을 «없다»로 읽지 않는다(`File.existsSync` 는 못 봐도 false 다).
bool ledgerFileExists(String directory, LedgerFile file) {
  final String path = '$directory/${file.fileName}';
  final int? length = _lengthOf(path);
  if (length != null) {
    if (length > 0) return true;
    throw StateError('원장 파일이 비었다(0바이트) — 열지도 새로 만들지도 않는다: ${file.fileName}');
  }
  for (final String s in kLedgerSidecars) {
    if (_lengthOf('$path$s') != null) {
      throw StateError('원장 파일은 없는데 $s 가 남았다 — 새로 만들지 않는다: ${file.fileName}');
    }
  }
  return false;
}

/// 🔴 [directory] 의 [file] 본체 머리가 SQLite 꼴이 아니면 [LedgerOpenRefusal](손상) — **열기 앞**에 본다.
///
/// 🔴 머리가 깨진(0으로 채워진) 본체를 SQLite 로 열면 거부되면서도 닫을 때 남은 `-wal` 을 깨진 본체에 옮겨 쓰고 지운다(거부가 원장을 바꾼다).
/// 🔴 그 파일에 열린 연결이 있으면 부르지 않는다 — 파일을 열었다 닫으면 이 프로세스의 POSIX 잠금이 풀린다(여는 길에서만 부른다).
void requireLedgerHeader(String directory, LedgerFile file) {
  final RandomAccessFile raf = File('$directory/${file.fileName}').openSync();
  final String head;
  try {
    head = String.fromCharCodes(raf.readSync(_magic.length));
  } finally {
    raf.closeSync();
  }
  if (head != _magic) {
    throw LedgerOpenRefusal(
      LedgerOpenKind.openFailed,
      '원장 파일의 머리가 SQLite 꼴이 아니다 — 열지 않는다: ${file.fileName}',
      headerBroken: true,
    );
  }
}

final String _magic = 'SQLite format 3${ascii.decode(const <int>[0])}';

/// 🔴 [db] 의 커밋을 본 파일까지 내려 둔다(WAL 체크포인트 FULL · 디스크 동기) — 다 내려갔으면 true · 막힘(다른 연결) · 남음 = false.
///
/// 🔵 모의 CLOSE 는 «실전 커밋이 파일에 내려갔다»는 표식이다(`LedgerFiles.liveForBoot`) — CLOSE 를 쓰기 **앞**에 실전 원장에 부른다.
bool settleLedger(Database db) {
  final Row r = db.select('PRAGMA wal_checkpoint(FULL)').single;
  return r['busy'] == 0 && r['log'] == r['checkpointed'];
}

/// 🔴 있던 파일 [db] 에 식별(`application_id`)이 없으면 [LedgerOpenRefusal](이 앱의 원장이 아님) — 표도 식별도 없는 빈 DB 를 «새 파일»로 보고 채우지 않는다
/// (만드는 길은 옆 이름에서만 — 제 이름의 파일은 늘 식별이 있다 · 다른 계열 · 판 · 본문 = `ensureLedgerSchema`).
void requireLedgerIdentity(Database db, LedgerFile file) {
  if (db.select('PRAGMA application_id').first.values.first == 0) {
    throw LedgerOpenRefusal(
      LedgerOpenKind.notOurs,
      '원장 파일에 식별(application_id)이 없다 — 열지도 새로 만들지도 않는다: ${file.fileName}',
    );
  }
}

int? _lengthOf(String path) {
  try {
    return File(path).lengthSync();
  } on PathNotFoundException {
    return null;
  }
}
