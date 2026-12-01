// 원장 파일 묶음(E11p3a · 설계 e11p-map Q1 · Q3 · Q4).
//
// 🔴 sim 파일은 늘 연다(온보딩 · 모의 개시가 여기서 시작한다).
// 🔴 live 파일은 **이미 있을 때만** 연다 — `openLocalLedger` 는 없으면 만들기 때문에 먼저 존재를 본다
//    (live 파일이 생기는 것은 simToAuto 뿐이다 · E15f — 🆕 E11q-c1(R191 · 미결 207 ⓒ) 세션 시작(6단계 · 엔진 사전 판정 통과 뒤 ·
//    [LedgerFiles.openLive]) · 커밋. 빈 live 파일 = 모드 행 0 → 기동 판정은 그대로 sim(`resolveBootMode`)).
// 🔵 연결은 프로세스 수명 동안 열어 둔다 — 깨어날 때마다 모드는 다시 판정하지만(Q4) 파일은 다시 열지 않는다.
// 🆕 미결 275(설계 13 §8 R299) — 열지 못하면 늘 [LedgerOpenRefused](어느 파일인가) — 화면 · FGS 가 «원장을 열지 못했다»를 다른 실패와
//    가른다. 🔴 거부는 거부 그대로다(다시 던진다 · 여는 길 · 쓰기를 더하지 않는다) — 못 연 파일은 기억하지 않는다(다음 깨어남에 다시).

import 'dart:io' show Directory, File;

import 'package:core_engine/core_engine.dart' show LedgerOpenKind;
import 'package:data_sync/data_sync.dart'
    show LedgerOpenRefusal, openLocalLedger;
import 'package:domain_contracts/domain_contracts.dart'
    show Clock, LedgerFile, LedgerOpenGuide, LedgerOpenRefusalText, RunMode;
import 'package:sqlite3/sqlite3.dart' show Database;

/// 원장 파일을 연다(시험이 가짜 폴더를 넣는다).
typedef LedgerOpener = Database Function(String directory, RunMode mode);

/// 🆕 미결 275(R299) — 원장 파일을 열지 못했다(거부 · 실패 — 다른 계열 · 판 · 표 본문 · 이주 · PRAGMA · 입출력).
///
/// 🔴 [cause] 는 시험 · 진단용이다 — 경로 · SQL 이 들어 있을 수 있어 화면 · 알림 · 글자에 싣지 않는다([toString] = 파일 축만).
/// 🆕 R314 — 사람에게 말할 것 = [code] · [guide](계약 글자). 종류는 data_sync 가 거부한 자리에서 붙인 것이고 던진 글을 들여다보지 않는다.
class LedgerOpenRefused implements Exception {
  /// 만든다.
  const LedgerOpenRefused(this.file, this.cause);

  /// 열지 못한 파일.
  final LedgerFile file;

  /// 던진 것.
  final Object cause;

  /// 🆕 R314 — 까닭의 종류. 🔴 data_sync 의 거부가 아닌 것(폴더를 못 만듦 등) = «열리지 않았다».
  LedgerOpenKind get kind {
    final Object c = cause;
    return c is LedgerOpenRefusal ? c.kind : LedgerOpenKind.openFailed;
  }

  /// 🆕 R314 — 까닭 코드(계약).
  String get code => kind.wire;

  /// 🆕 R314 — 사람에게 말할 한 벌(계약 글자 — 여기서 짓지 않는다).
  LedgerOpenGuide get guide {
    final Object c = cause;
    return LedgerOpenRefusalText.of(
      code,
      file: file,
      damaged: c is LedgerOpenRefusal && c.damaged,
    );
  }

  @override
  String toString() =>
      'LedgerOpenRefused(${file == LedgerFile.live ? 'live' : 'sim'})';
}

// 원장 하나를 여는 일 [open] — 던지면 [LedgerOpenRefused] 로 감싸 다시 던진다(쌓인 자리 그대로).
Database _opened(RunMode mode, Database Function() open) {
  try {
    return open();
  } on Object catch (e, at) {
    Error.throwWithStackTrace(LedgerOpenRefused(LedgerFile.of(mode), e), at);
  }
}

/// 한 폴더 안의 sim · live 원장.
class LedgerFiles {
  LedgerFiles._(this.directory, this.sim, this._opener);

  /// [directory] 를 만들고(없으면) sim 파일을 연다 — 🔴 못 하면 [LedgerOpenRefused](폴더를 못 만든 것도 · 원장이 열리지 않았다).
  factory LedgerFiles.open(
    String directory, {
    required Clock clock,
    LedgerOpener? opener,
  }) {
    final LedgerOpener o =
        opener ??
        (String d, RunMode m) =>
            openLocalLedger(d, m, clock: () => clock.nowUtc());
    final Database sim = _opened(RunMode.simInternal, () {
      Directory(directory).createSync(recursive: true);
      return o(directory, RunMode.simInternal);
    });
    return LedgerFiles._(directory, sim, o);
  }

  /// 원장 폴더.
  final String directory;

  /// sim 원장(늘 열림).
  final Database sim;

  final LedgerOpener _opener;
  Database? _live;

  Database _openLive() =>
      _live ??= _opened(RunMode.live, () => _opener(directory, RunMode.live));

  /// live 원장 — 파일이 아직 없으면 null(만들지 않는다) · 🔴 있는데 열지 못하면 [LedgerOpenRefused].
  Database? liveIfExists() {
    final Database? open = _live;
    if (open != null) return open;
    if (!File('$directory/${LedgerFile.live.fileName}').existsSync()) {
      return null;
    }
    return _openLive();
  }

  /// 🆕 E11q-c1(R191 · 미결 207 ⓒ) — live 원장을 연다(없으면 만든다) — 🔴 simToAuto 세션 시작(엔진 사전 판정 통과 뒤)만 부른다.
  Database openLive() => _openLive();

  /// 닫는다(시험).
  void close() {
    sim.close();
    _live?.close();
    _live = null;
  }
}
