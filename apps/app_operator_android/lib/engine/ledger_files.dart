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
//    없음(data_sync `ledgerFileExists`) · 두 파일이 서로의 표식([LedgerFiles.open] · [LedgerFiles.liveForBoot]) · 열린 원장의 파일이
//    사라짐. 🔴 지우지도 다시 만들지도 않는다.
// 🆕 미결 326(설계 13 §8 R346 · R315 ML2) — 원장 밖 표식: 표식 폴더(운영 = `noBackupFilesDir` · 원장 폴더 밖)의 빈 파일 둘
//    [kLedgerStartedSimMarker] · [kLedgerStartedLiveMarker] — 그 원장의 모드 행을 읽은 깨어남([LedgerFiles.liveForBoot]) 뒤에 쓴다 ·
//    🔴 앱은 지우지 않는다(«앱 데이터 지우기» 만 원장과 함께 지운다). 표식이 있는데 그 원장 파일이 없으면 «첫 실행»이 아니라 잃은 것이다
//    (두 파일이 서로의 표식으로 못 가리는 셋 — 체험 중 모의만 · X1 새 폰(모의가 빈 채 실전)의 실전 · 두 파일 함께). 표식 폴더 없음 = 표식 0(시험).

import 'dart:io' show Directory, File, FileSystemEntity, FileSystemEntityType;

import 'package:core_engine/core_engine.dart' show LedgerOpenKind;
import 'package:data_sync/data_sync.dart'
    show LedgerOpenRefusal, SqliteModeStore, ledgerFileExists, openLocalLedger;
import 'package:domain_contracts/domain_contracts.dart'
    show Clock, LedgerFile, LedgerOpenGuide, LedgerOpenRefusalText, RunMode;
import 'package:sqlite3/sqlite3.dart' show Database;

/// 원장 파일을 연다(시험이 가짜 폴더를 넣는다).
typedef LedgerOpener = Database Function(String directory, RunMode mode);

/// 🆕 미결 275(R299) — 원장 파일을 열지 못했다(거부 · 실패 — 다른 계열 · 판 · 표 본문 · 이주 · PRAGMA · 입출력 · 🆕 295 있어야 할 원장이 없음).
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

// 원장 하나를 여는(보는) 일 [open] — 던지면 [LedgerOpenRefused] 로 감싸 다시 던진다(쌓인 자리 그대로).
T _opened<T>(RunMode mode, T Function() open) {
  try {
    return open();
  } on Object catch (e, at) {
    Error.throwWithStackTrace(LedgerOpenRefused(LedgerFile.of(mode), e), at);
  }
}

/// 🆕 미결 326(R346) — 모의 원장 표식(표식 폴더의 빈 파일 이름 · 모의 모드 행을 읽은 깨어남 뒤).
const String kLedgerStartedSimMarker = 'aaq_started_sim';

/// 🆕 미결 326(R346) — 실전 원장 표식(표식 폴더의 빈 파일 이름 · 실전 모드 행을 읽은 깨어남 뒤).
const String kLedgerStartedLiveMarker = 'aaq_started_live';

String _markerOf(RunMode mode) =>
    mode == RunMode.live ? kLedgerStartedLiveMarker : kLedgerStartedSimMarker;

/// 한 폴더 안의 sim · live 원장.
class LedgerFiles {
  LedgerFiles._(
    this.directory,
    this.sim,
    this._opener,
    this._clock,
    this.markerDirectory,
  );

  /// [directory] 를 만들고(없으면) sim 파일을 연다 — 🔴 못 하면 [LedgerOpenRefused](폴더를 못 만든 것도 · 원장이 열리지 않았다).
  ///
  /// 🔴 🆕 R315 — 실전 파일이 있는데 모의 파일이 없으면 만들지 않는다(실전 파일은 모의를 운영하던 폰에만 생긴다 → 모의를 잃은 것이다 ·
  /// 새로 만들면 CLOSE 표식도 온보딩 기록도 사라진다 · 🔵 모의를 지우는 길(DISCARD)은 아직 조립되지 않았다 — 그때 여기도 같이 정한다).
  /// 🔴 🆕 미결 326(R346) — 모의 표식이 있는데 모의 파일이 없어도 만들지 않는다(체험 중 모의만 · 두 파일 함께 사라짐) ·
  /// [markerDirectory] = 표식 폴더(운영 = `noBackupFilesDir` · null = 표식 0).
  factory LedgerFiles.open(
    String directory, {
    required Clock clock,
    LedgerOpener? opener,
    String? markerDirectory,
  }) {
    final LedgerOpener o =
        opener ??
        (String d, RunMode m) =>
            openLocalLedger(d, m, clock: () => clock.nowUtc());
    if (!_exists(directory, RunMode.simInternal) &&
        (_exists(directory, RunMode.live) ||
            _started(markerDirectory, RunMode.simInternal))) {
      _lost(RunMode.simInternal);
    }
    final Database sim = _opened<Database>(RunMode.simInternal, () {
      Directory(directory).createSync(recursive: true);
      return o(directory, RunMode.simInternal);
    });
    return LedgerFiles._(directory, sim, o, clock, markerDirectory);
  }

  /// 원장 폴더.
  final String directory;

  /// 🆕 미결 326(R346) — 원장 밖 표식 폴더(운영 = `noBackupFilesDir` · null = 표식을 보지도 쓰지도 않는다).
  final String? markerDirectory;

  /// sim 원장(늘 열림).
  final Database sim;

  final LedgerOpener _opener;
  final Clock _clock;
  Database? _live;

  // 🔴 열어 쓰던 중에 파일이 사라진 원장 — 이 프로세스에서는 다시 쓰지 않는다(같은 이름의 새 파일이 생겨도 우리 연결은 지워진 파일이다 ·
  //    닫지도 않는다: 닫으면 SQLite 가 «이름으로» `-wal` 을 지워 새 파일의 것을 건드린다).
  final Set<LedgerFile> _gone = <LedgerFile>{};

  static bool _exists(String directory, RunMode mode) =>
      _opened(mode, () => ledgerFileExists(directory, LedgerFile.of(mode)));

  Database _openLive() => _live ??= _opened<Database>(
    RunMode.live,
    () => _opener(directory, RunMode.live),
  );

  /// live 원장 — 파일이 아직 없으면 null(만들지 않는다) · 🔴 있는데 열지 못하면 · 있던 자리가 비었으면(0바이트 · 곁 파일만) ·
  /// 볼 수 없으면 · 🆕 R315 열어 쓰던 파일이 사라졌으면([liveForBoot] 가 본 뒤) [LedgerOpenRefused].
  Database? liveIfExists() {
    if (_gone.contains(LedgerFile.live)) _lost(RunMode.live);
    final Database? open = _live;
    if (open != null) return open;
    return _exists(directory, RunMode.live) ? _openLive() : null;
  }

  /// 🆕 미결 295(설계 13 §8 R315) — 기동 · 실전 전환이 쓸 live 원장(아직 만든 적 없으면 null) · 🔴 있어야 할 원장이 없으면
  /// [LedgerOpenRefused].
  ///
  /// 🔴 모의 CLOSE 행이 표식이다 — CLOSE 는 실전 커밋이 본 파일에 내려간 **뒤**에만 쓰인다(`settleLedger` → `finishSimToAuto` ·
  ///    기동 복구) → 닫힌 모의 옆에 실전 원장이 없거나 실전 모드 행이 없으면 «온보딩 전»이 아니라 잃은 것이다.
  /// 🔴 거꾸로 실전 파일이 있는데 두 원장 다 모드 행이 없으면 모의를 잃은 것이다(실전 파일은 모의 운영 중에만 생긴다).
  /// 🔴 열린 원장의 파일이 사라졌으면 그 연결에 쓰는 것은 프로세스와 함께 사라진다 — 그 원장으로 돌지 않는다(모의 · 실전 모두).
  /// 🔴 🆕 미결 326(R346) — 실전 표식이 있는데 실전 파일이 없으면 잃은 것이다(X1 새 폰 = 모의가 빈 채 실전 — 위 표식으로는 못 가린다) ·
  /// 거부 없이 끝나면 모드 행을 읽은 원장마다 표식을 쓴다(이미 있으면 그대로 · 쓰지 못함 = 거부).
  Database? liveForBoot() {
    _stillThere(RunMode.simInternal);
    if (_live != null) _stillThere(RunMode.live);
    final Database? live = liveIfExists();
    if (live == null && _started(markerDirectory, RunMode.live)) {
      _lost(RunMode.live);
    }
    final bool liveMode = live != null && _hasMode(live, RunMode.live);
    if (!liveMode) {
      if (_simClosed) _lost(RunMode.live);
      if (live != null && !_hasMode(sim, RunMode.simInternal)) {
        _lost(RunMode.simInternal);
      }
    }
    _markStarted(liveMode: liveMode);
    return live;
  }

  /// 🆕 미결 326(R346) — 표식이 있나(표식 폴더 없음 = 없다 · 🔴 그 자리에 무엇이든 있으면 있다 · 볼 수 없음 = 거부).
  static bool _started(String? markers, RunMode mode) =>
      markers != null &&
      _opened(
        mode,
        () =>
            FileSystemEntity.typeSync(
              '$markers/${_markerOf(mode)}',
              followLinks: false,
            ) !=
            FileSystemEntityType.notFound,
      );

  /// 🆕 미결 326(R346) — 모드 행을 읽은 깨어남 뒤 표식(실전 = [liveMode] · 모의 = 모의 모드 행이 있을 때) · 🔴 지우는 길 0.
  void _markStarted({required bool liveMode}) {
    final String? markers = markerDirectory;
    if (markers == null) return;
    void mark(RunMode mode) => _opened(
      mode,
      () => File('$markers/${_markerOf(mode)}').createSync(recursive: true),
    );
    if (liveMode) mark(RunMode.live);
    if (_hasMode(sim, RunMode.simInternal)) mark(RunMode.simInternal);
  }

  /// 🆕 R315 — [db] 가 이 묶음의 원장인데 그 파일이 사라졌나([liveForBoot] 가 본 뒤 — 화면 상태를 비우는 자리).
  bool lost(Database? db) =>
      (identical(db, sim) && _gone.contains(LedgerFile.sim)) ||
      (db != null && identical(db, _live) && _gone.contains(LedgerFile.live));

  // 🔴 읽지 못한 것도 거부다 — «닫히지 않았다» · «모드 행이 없다»로 읽지 않는다.
  bool get _simClosed => _opened(
    RunMode.simInternal,
    () => SqliteModeStore(sim, LedgerFile.sim, clock: _clock).closed(),
  );

  bool _hasMode(Database db, RunMode mode) => _opened(
    mode,
    () =>
        SqliteModeStore(db, LedgerFile.of(mode), clock: _clock).current() !=
        null,
  );

  void _stillThere(RunMode mode) {
    final LedgerFile file = LedgerFile.of(mode);
    if (_gone.contains(file)) _lost(mode);
    bool there;
    try {
      there = ledgerFileExists(directory, file);
    } on StateError {
      there = false; // 0바이트로 잘림 · 본체 없이 곁 파일만.
    } on Object catch (e, at) {
      // 볼 수 없음 — 이번만 거부(사라졌다고 기억하지 않는다).
      Error.throwWithStackTrace(LedgerOpenRefused(file, e), at);
    }
    if (there) return;
    _gone.add(file);
    _lost(mode);
  }

  static Never _lost(RunMode mode) =>
      _opened(mode, () => throw StateError('있어야 할 원장이 없다'));

  /// 🆕 E11q-c1(R191 · 미결 207 ⓒ) — live 원장을 연다(없으면 만든다) — 🔴 simToAuto 세션 시작(엔진 사전 판정 통과 뒤)만 부른다 ·
  /// 🔴 🆕 R315 있어야 할 원장이 없는 폰(닫힌 모의 · 사라진 파일)에서는 만들지 않는다([liveForBoot]).
  Database openLive() => liveForBoot() ?? _openLive();

  /// 닫는다(시험).
  void close() {
    sim.close();
    _live?.close();
    _live = null;
  }
}
