// E11p3a 시험 받침 — 실 SQLite 원장(임시 폴더) · 가짜 시계 · 핑 기록기.

import 'dart:io';

import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:core_engine/core_engine.dart'
    show
        ExchangeCalendar,
        JobHeartbeat,
        Market,
        P0sOpsConfig,
        PingStatus,
        frozenExchangeCalendar,
        kstDateText;
import 'package:data_sync/data_sync.dart'
    show ModeAxis, SqliteConfigVersionStore, SqliteModeStore, openLocalLedger;
import 'package:domain_contracts/domain_contracts.dart'
    show
        Clock,
        DecisionReasonCodes,
        ExecPolicy,
        LedgerFile,
        OperatingMode,
        RunMode,
        TradeDate;
import 'package:sqlite3/sqlite3.dart' show Database;
import 'package:trading_runtime/trading_runtime.dart' show JobCalendars;

/// 고칠 수 있는 시계.
class FakeClock implements Clock {
  FakeClock(this.now);

  DateTime now;

  @override
  DateTime nowUtc() => now;
}

/// 보낸 핑.
class Ping {
  const Ping(this.check, this.status, this.note, this.rid);

  final String check;
  final PingStatus status;
  final String? note;
  final String? rid;
}

/// 핑을 적어 둔다.
class RecordingHeartbeat implements JobHeartbeat {
  final List<Ping> pings = <Ping>[];

  @override
  Future<void> ping(
    String check,
    PingStatus status, {
    String? note,
    String? rid,
  }) async => pings.add(Ping(check, status, note, rid));
}

/// 동결 달력.
JobCalendars calendars() => JobCalendars(
  kr: frozenExchangeCalendar(Market.kr),
  us: frozenExchangeCalendar(Market.us),
);

/// 🆕 미결 485(R386) — 동결 표를 [end](그날 포함)에서 자른 달력 — 해마다 표를 다시 만들어도 시험의 «끝»이 움직이지 않는다.
JobCalendars calendarsUntil(String end) {
  ExchangeCalendar cut(Market m) {
    final ExchangeCalendar full = frozenExchangeCalendar(m);
    final DateTime last = DateTime.parse('${end}T00:00:00Z');
    final DateTime from = DateTime.utc(last.year);
    return ExchangeCalendar(
      market: m,
      coverageStart: TradeDate('${last.year}-01-01'),
      coverageEnd: TradeDate(end),
      sessions: Iterable<DateTime>.generate(
        last.difference(from).inDays + 1,
        (int i) => from.add(Duration(days: i)),
      ).map((DateTime d) => TradeDate(kstDateText(d))).where(full.isSession),
    );
  }

  return JobCalendars(kr: cut(Market.kr), us: cut(Market.us));
}

/// KST 시각 → UTC.
DateTime kst(int y, int m, int d, int h, int min) =>
    DateTime.utc(y, m, d, h, min).subtract(const Duration(hours: 9));

/// 임시 원장 폴더 — 시험 파일이 끝나면 지운다(🆕 R422 — 시험이 [deleteTempDirs] 를 부르지 않아도 `test/flutter_test_config.dart` 가
/// 끝에서 부른다).
Directory tempLedgerDir() {
  final Directory d = Directory.systemTemp.createTempSync('aaq_e11p3a_');
  addTearDownDelete(d);
  return d;
}

final List<Directory> _toDelete = <Directory>[];

// 🆕 R422 — 이 받침으로 연 원장을 닫는 일([openFiles] · [writeLiveMode]) — Windows 는 열린 파일을 못 지운다. 이미 닫힌 것을 다시
// 닫는 것은 아무 일도 아니다(sqlite3 `close`).
final List<void Function()> _toClose = <void Function()>[];

/// 지울 폴더로 적는다.
void addTearDownDelete(Directory d) => _toDelete.add(d);

/// 적어 둔 폴더를 지운다(`tearDownAll`) — 🆕 R422 먼저 이 받침으로 연 원장을 닫고, 그래도 잡혀 있으면 잠깐씩 기다려 다시 해 본다 ·
/// 🔴 못 지워도 시험을 실패시키지 않는다(목록에 남겨 다음 부름이 다시 해 본다).
void deleteTempDirs() {
  for (final void Function() close in _toClose) {
    close();
  }
  _toClose.clear();
  for (final int waitMs in const <int>[0, 50, 100, 200, 400]) {
    if (_toDelete.isEmpty) return;
    sleep(Duration(milliseconds: waitMs));
    _toDelete.removeWhere(_deleted);
  }
}

bool _deleted(Directory d) {
  try {
    if (d.existsSync()) d.deleteSync(recursive: true);
    return true;
  } on FileSystemException {
    return false; // Windows 가 파일을 아직 잡고 있다.
  }
}

/// 🆕 R422 — 시험 파일의 맨 끝(`test/flutter_test_config.dart`): 한 번 더 지우고, 그래도 남은 것이 있으면 한 줄로 말한다.
void deleteTempDirsAtEnd() {
  deleteTempDirs();
  if (_toDelete.isEmpty) return;
  // ignore: avoid_print
  print(
    '임시 원장 폴더 ${_toDelete.length}개를 못 지웠다(열린 원장이 남았다): ${_toDelete.first.path}',
  );
}

/// 원장 열기(실물) — 시계를 넣는다 · 🆕 R422 시험이 닫지 않으면 [deleteTempDirs] 가 닫는다.
LedgerFiles openFiles(Directory dir, Clock clock) {
  final LedgerFiles files = LedgerFiles.open(dir.path, clock: clock);
  _toClose.add(files.close);
  return files;
}

/// sim 파일에 모드 행을 쓴다(온보딩 커밋의 모드 몫만).
void writeSimMode(Database sim, Clock clock, {OperatingMode? committed}) {
  final String? denied = SqliteModeStore(sim, LedgerFile.sim, clock: clock)
      .record(
        axis: ModeAxis.runMode,
        runMode: RunMode.simInternal,
        execPolicy: ExecPolicy.execute,
        operatingMode: committed ?? OperatingMode.autoTrade,
        handoverSessionValid: false,
        decisionId: 'D-SIM-OPEN',
      );
  if (denied != null) throw StateError(denied);
  if (committed != null) {
    sim.execute(
      'INSERT INTO onboarding_choice (id, operating_mode, chosen_at, committed_at) VALUES (1, ?, ?, ?)',
      <Object?>[
        committed.wire,
        clock.nowUtc().toIso8601String(),
        clock.nowUtc().toIso8601String(),
      ],
    );
  }
}

/// live 파일을 만들고 모드 행 · 운영 방식 전이를 쓴다(simToAuto 커밋의 live 몫만 흉내).
Database writeLiveMode(Directory dir, Clock clock) {
  final Database live = openLocalLedger(
    dir.path,
    RunMode.live,
    clock: () => clock.nowUtc(),
  );
  _toClose.add(live.close);
  final String? denied = SqliteModeStore(live, LedgerFile.live, clock: clock)
      .record(
        axis: ModeAxis.runMode,
        runMode: RunMode.live,
        execPolicy: ExecPolicy.dryRun,
        operatingMode: OperatingMode.autoTrade,
        handoverSessionValid: true,
        decisionId: 'D-LIVE',
      );
  if (denied != null) throw StateError(denied);
  live.execute(
    'INSERT INTO operating_mode_transition (transition_id, handover_session_id, from_mode, to_mode, decision_id, committed_at) '
    "VALUES ('OT-1', 'HS-1', ?, ?, 'D-LIVE', ?)",
    <Object?>[
      OperatingMode.autoTrade.wire,
      OperatingMode.autoTrade.wire,
      clock.nowUtc().toIso8601String(),
    ],
  );
  return live;
}

/// 🆕 리뷰 3차 A-1(R265) — live 파일에 실전 개시 결정(`OPENING_BALANCE`) + 그 판(승인 1)을 쓴다(simToAuto 커밋이 쓰는 꼴 ·
/// [writeLiveMode] 와 함께 = 커밋의 live 몫 흉내) → 판 지문. 🔴 커밋 → 잡 끝까지 = `operator_handover_test` A-1(실물 커밋).
String writeLiveOpening(Database live, Clock clock, P0sOpsConfig config) {
  final String hash = SqliteConfigVersionStore(
    live,
    clock: clock,
  ).register(config.content());
  live.execute(
    'UPDATE config_versions SET approved = 1 WHERE config_hash = ?',
    <Object?>[hash],
  );
  final DateTime now = clock.nowUtc().toUtc();
  live.execute(
    'INSERT INTO decision_log (decision_id, created_at, trade_date, mode, kind, strategy_id, reason, '
    "reason_code, config_hash) VALUES ('LIVEOPEN-TEST', ?, ?, 'LIVE', 'MANUAL', 'P0S', '실전 개시(시험)', ?, ?)",
    <Object?>[
      now.toIso8601String(),
      kstDateText(now),
      DecisionReasonCodes.openingBalance,
      hash,
    ],
  );
  return hash;
}
