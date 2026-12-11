// X1-4 새 폰 복원 적용 — 검증된 스냅숏을 live 원장 자리에 놓는다(설계 13 §8 R145 Y2~Y7 · SPEC v2.45 04 §3-1 ③⑧).
//
// 🔴 live 원장(본 파일 · `-wal` · `-shm` · `-journal` 하나라도)이 이미 있으면 거부 `X1_LIVE_EXISTS` — 덮어쓰지 않는다
//    (새 폰 = 빈 설치 · 옛 원장을 지우는 길 0).
// 🔴 차례 = 거부 검사 → 스냅숏 바이트 한 번 읽기 → 복원 검증 4중(E16g2 · 같은 바이트) → 같은 바이트를 `.partial` 에 써서
//    다시 읽은 sha = 매니페스트 → rename(원자) · 실패 = `.partial` 지움 · 원장 0.
// 🟡 열기 · 복구 저널 시작(`SqliteRecoveryJournal.start`) · 갭 재구성 = 부르는 쪽(마법사 · E16j) — 여기는 파일만 놓는다.
// 🆕 R352(설계 13 §8 R352 · 01 §8 미결 395 ⓐ) — 놓기 + 저널 시작 = 한 걸음: [restoreLiveLedger] `beforePlace` = 검증한 `.partial` 경로를
//    받아 그 안에 쓴다(받기 = 복구 저널 시작 한 트랜잭션 → 닫기) → 곁 파일 0 확인 → live 자리가 여전히 비었나 → rename 하나. 🔴 live 는
//    이름 바꾸기로만 생긴다 = 생기는 순간 저널이 이미 안에 있다(놓았는데 저널 0 인 꺼짐 자리 0). 앞서 꺼진 시도의 `.partial` · 곁 파일은
//    쓰기 전에 지운다(🔴 남은 `-wal` 을 새 바이트에 다시 싣지 않게). 거부 · 던짐 = `.partial` · 곁 파일 지움 · live 0.

import 'dart:io';
import 'dart:typed_data';

import 'package:core_engine/core_engine.dart'
    show ArchiveCheckpoint, RestoreReason, RestoreVerdict;
import 'package:crypto/crypto.dart' as crypto;
import 'package:domain_contracts/domain_contracts.dart'
    show LedgerFile, X1RestoreResultCodes;
import 'package:sqlite3/sqlite3.dart' show Database;

import '../local/ledger_presence.dart' show kLedgerSidecars;
import 'ledger_snapshot.dart' show LedgerSnapshot, verifySnapshotBytes;

/// 복원 적용 거부 코드(글자 = 계약 `X1RestoreResultCodes` 참조 · 미결 212).
abstract final class LedgerRestoreCodes {
  /// live 원장이 이미 있다(덮어쓰지 않는다).
  static const String liveExists = X1RestoreResultCodes.liveExists;
}

/// 복원 적용 결과 — 통과 = [livePath] · 거부 = [rejectCode](검증 거부면 [verdict] 도).
typedef LedgerRestoreResult = ({
  String? rejectCode,
  RestoreVerdict? verdict,
  String? livePath,
});

const List<String> _sidecars = <String>['', '-wal', '-shm', '-journal'];

bool _liveExists(String live) =>
    _sidecars.any((String s) => File('$live$s').existsSync());

void _deletePartial(String partial) {
  for (final String s in _sidecars) {
    final File f = File('$partial$s');
    if (f.existsSync()) f.deleteSync();
  }
}

/// 🔴 복원 적용 — [ledgerDir] = 원장 폴더(live 파일 이름 = 계약 `LedgerFile.live`) · [archive] = 아카이브 체크포인트 ·
/// [scratch] = 검증 사본 자리 · [sqliteIntegrity] = 시험 주입 · 🆕 R352(01 §8 미결 395 ⓐ) [beforePlace] = 놓기 앞 한 걸음(검증한
/// `.partial` 경로 → 그 안에 쓰고 닫는다 · 🔴 연결을 열어 둔 채 돌아오지 않는다) · 거부 = 그 코드(검증 판정 = 통과 그대로 · 놓기 0) ·
/// 던짐 = 그대로(놓기 0) · 돌아온 뒤 `.partial` 곁 파일이 남았으면 [StateError](본체까지 내려 쓰지 않은 것을 놓지 않는다).
LedgerRestoreResult restoreLiveLedger(
  LedgerSnapshot snapshot, {
  required String ledgerDir,
  required ArchiveCheckpoint? archive,
  required Directory scratch,
  List<String> Function(Database db)? sqliteIntegrity,
  String? Function(String partialPath)? beforePlace,
}) {
  final String live = '$ledgerDir/${LedgerFile.live.fileName}';
  if (_liveExists(live)) {
    return (
      rejectCode: LedgerRestoreCodes.liveExists,
      verdict: null,
      livePath: null,
    );
  }
  final Uint8List bytes;
  try {
    bytes = snapshot.file.readAsBytesSync();
  } on FileSystemException {
    const RestoreVerdict v = RestoreVerdict.failed(RestoreReason.unreadable);
    return (rejectCode: v.code, verdict: v, livePath: null);
  }
  final RestoreVerdict v = verifySnapshotBytes(
    bytes,
    snapshot.manifest,
    archive: archive,
    scratch: scratch,
    sqliteIntegrity: sqliteIntegrity,
  );
  if (!v.ok) return (rejectCode: v.code, verdict: v, livePath: null);
  final String partialPath = '$live.partial';
  final File partial = File(partialPath);
  bool placed = false;
  try {
    // 🆕 R352 — 앞서 꺼진 시도의 찌꺼기(본체 · `-wal` · `-shm` · `-journal`)를 먼저 지운다 — 남은 `-wal` 이 새 바이트에 실리지 않게.
    _deletePartial(partialPath);
    partial.writeAsBytesSync(bytes, flush: true);
    final String written = crypto.sha256
        .convert(partial.readAsBytesSync())
        .toString();
    if (written != snapshot.manifest.sha256) {
      const RestoreVerdict bad = RestoreVerdict.failed(
        RestoreReason.shaMismatch,
      );
      return (rejectCode: bad.code, verdict: bad, livePath: null);
    }
    final String? Function(String partialPath)? before = beforePlace;
    if (before != null) {
      final String? reject = before(partialPath);
      if (reject != null) {
        return (rejectCode: reject, verdict: v, livePath: null);
      }
      for (final String s in kLedgerSidecars) {
        if (File('$partialPath$s').existsSync()) {
          throw StateError('놓을 원장이 본체까지 내려 써지지 않았다($s) — 놓지 않는다');
        }
      }
    }
    // 🔴 이름 바꾸기는 있는 파일을 덮는다 — 그 사이 live 가 생겼으면 놓지 않는다.
    if (_liveExists(live)) {
      return (
        rejectCode: LedgerRestoreCodes.liveExists,
        verdict: null,
        livePath: null,
      );
    }
    partial.renameSync(live);
    placed = true;
    // 🔵 이름까지 디스크에 남긴다(새 원장 만들기와 같은 수 — 이 파일에 열린 연결은 아직 없다).
    File(live).openSync(mode: FileMode.append)
      ..flushSync()
      ..closeSync();
    return (rejectCode: null, verdict: v, livePath: live);
  } finally {
    if (!placed) _deletePartial(partialPath);
  }
}
