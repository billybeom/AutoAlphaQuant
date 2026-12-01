// 원장 파일 묶음(E11p3a · 설계 e11p-map Q1 · Q3 · Q4).
//
// 🔴 sim 파일은 늘 연다(온보딩 · 모의 개시가 여기서 시작한다).
// 🔴 live 파일은 **이미 있을 때만** 연다 — `openLocalLedger` 는 없으면 만들기 때문에 먼저 존재를 본다
//    (live 파일이 생기는 것은 simToAuto 뿐이다 · E15f — 🆕 E11q-c1(R191 · 미결 207 ⓒ) 세션 시작(6단계 · 엔진 사전 판정 통과 뒤 ·
//    [LedgerFiles.openLive]) · 커밋. 빈 live 파일 = 모드 행 0 → 기동 판정은 그대로 sim(`resolveBootMode`)).
// 🔵 연결은 프로세스 수명 동안 열어 둔다 — 깨어날 때마다 모드는 다시 판정하지만(Q4) 파일은 다시 열지 않는다.
// 🆕 미결 275(설계 13 §8 R299) — 열지 못하면 늘 [LedgerOpenRefused](어느 파일인가) — 화면 · FGS 가 «원장을 열지 못했다»를 다른 실패와
//    가른다. 🔴 거부는 거부 그대로다(다시 던진다 · 여는 길 · 쓰기를 더하지 않는다) — 못 연 파일은 기억하지 않는다(다음 깨어남에 다시).
// 🆕 미결 295(설계 13 §8 R315) — 있어야 할 원장이 없는 것도 같은 거부다(«온보딩 미완»이 아니다): 빈 파일 · 본체 없이 곁 파일만 · 볼 수
//    없음(data_sync `ledgerFileExists`) · 실전 커밋을 끝냈는데(모의 = CLOSE) 실전 원장이 없거나 모드 행이 없음 · 열린 원장의 파일이 사라짐
//    ([LedgerFiles.liveForBoot]). 🔴 지우지도 다시 만들지도 않는다.

import 'dart:io' show Directory;

import 'package:data_sync/data_sync.dart'
    show SqliteModeStore, ledgerFileExists, openLocalLedger;
import 'package:domain_contracts/domain_contracts.dart'
    show Clock, LedgerFile, RunMode;
import 'package:sqlite3/sqlite3.dart' show Database;

/// 원장 파일을 연다(시험이 가짜 폴더를 넣는다).
typedef LedgerOpener = Database Function(String directory, RunMode mode);

/// 🆕 미결 275(R299) — 원장 파일을 열지 못했다(거부 · 실패 — 다른 계열 · 판 · 표 본문 · 이주 · PRAGMA · 입출력 · 🆕 295 있어야 할 원장이 없음).
///
/// 🔴 [cause] 는 시험 · 진단용이다 — 경로 · SQL 이 들어 있을 수 있어 화면 · 알림 · 글자에 싣지 않는다([toString] = 파일 축만).
class LedgerOpenRefused implements Exception {
  /// 만든다.
  const LedgerOpenRefused(this.file, this.cause);

  /// 열지 못한 파일.
  final LedgerFile file;

  /// 던진 것.
  final Object cause;

  @override
  String toString() =>
      'LedgerOpenRefused(${file == LedgerFile.live ? 'live' : 'sim'})';
}

// 원장 하나를 여는(보는) 일 [open] — 던지면 [LedgerOpenRefused] 로 감싸 다시 던진다(쌓인 자리 그대로).
T _opened<T>(RunMode mode, T Function() open) {
  try {
    return open();
  } on Object catch (e, at) {
    Error.throwWithStackTrace(LedgerOpenRefused(LedgerFile.of(mode), e), at);
  }
}

/// 한 폴더 안의 sim · live 원장.
class LedgerFiles {
  LedgerFiles._(this.directory, this.sim, this._opener, this._clock);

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
    return LedgerFiles._(directory, sim, o, clock);
  }

  /// 원장 폴더.
  final String directory;

  /// sim 원장(늘 열림).
  final Database sim;

  final LedgerOpener _opener;
  final Clock _clock;
  Database? _live;

  Database _openLive() => _live ??= _opened<Database>(
    RunMode.live,
    () => _opener(directory, RunMode.live),
  );

  bool _exists(RunMode mode) =>
      _opened(mode, () => ledgerFileExists(directory, LedgerFile.of(mode)));

  /// live 원장 — 파일이 아직 없으면 null(만들지 않는다) · 🔴 있는데 열지 못하면 · 있던 자리가 비었으면(0바이트 · 곁 파일만) ·
  /// 볼 수 없으면 [LedgerOpenRefused].
  Database? liveIfExists() {
    final Database? open = _live;
    if (open != null) return open;
    return _exists(RunMode.live) ? _openLive() : null;
  }

  /// 🆕 미결 295(설계 13 §8 R315) — 기동이 쓸 live 원장(아직 만든 적 없으면 null) · 🔴 있어야 할 원장이 없으면 [LedgerOpenRefused].
  ///
  /// 🔴 모의 CLOSE 행이 표식이다 — CLOSE 는 실전 커밋이 파일에 내려간 **뒤**에만 쓰인다(`finishSimToAuto` · `repairHalfCommit`) →
  ///    닫힌 모의 옆에 실전 원장이 없거나 실전 모드 행이 없으면 «온보딩 전»이 아니라 잃은 것이다.
  /// 🔴 열린 원장의 파일이 사라졌으면 그 연결에 쓰는 것은 프로세스와 함께 사라진다 — 그 원장으로 돌지 않는다(모의 · 실전 모두).
  Database? liveForBoot() {
    _stillThere(RunMode.simInternal);
    if (_live != null) _stillThere(RunMode.live);
    final Database? live = liveIfExists();
    if (_simClosed && (live == null || !_hasMode(live))) _lost(RunMode.live);
    return live;
  }

  // 🔴 읽지 못한 것도 거부다 — «닫히지 않았다» · «모드 행이 없다»로 읽지 않는다.
  bool get _simClosed => _opened(
    RunMode.simInternal,
    () => SqliteModeStore(sim, LedgerFile.sim, clock: _clock).closed(),
  );

  bool _hasMode(Database live) => _opened(
    RunMode.live,
    () =>
        SqliteModeStore(live, LedgerFile.live, clock: _clock).current() != null,
  );

  void _stillThere(RunMode mode) {
    if (!_exists(mode)) _lost(mode);
  }

  Never _lost(RunMode mode) =>
      _opened(mode, () => throw StateError('있어야 할 원장이 없다'));

  /// 🆕 E11q-c1(R191 · 미결 207 ⓒ) — live 원장을 연다(없으면 만든다) — 🔴 simToAuto 세션 시작(엔진 사전 판정 통과 뒤)만 부른다 ·
  /// 🔴 🆕 R315 닫힌 모의(실전 커밋을 끝낸 폰) 옆에서는 만들지 않는다.
  Database openLive() {
    if (_live == null && !_exists(RunMode.live) && _simClosed) {
      _lost(RunMode.live);
    }
    return _openLive();
  }

  /// 닫는다(시험).
  void close() {
    sim.close();
    _live?.close();
    _live = null;
  }
}
