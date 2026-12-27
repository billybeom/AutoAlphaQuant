// 재개 회차 저장 · `RESUME_INCOMPLETE` 세우기 · 풀기(02 배치 C `resume_run` · 04 §3-1 v2.42 ② · 설계 13 §8 R75 N1~N3 · N8).
//
// 🔴 회차 1행 = 한 회차 · 끝 = `finished_at`(R70 D10) · `phase` = 마지막으로 끝난 단계(단계 커밋 → 크래시 뒤 다음 단계부터).
// 🔴 회차를 여는 트랜잭션에 `RESUME_INCOMPLETE` 를 세운다(전 주문 차단) · 풀기 = 자동(`auto:RESUME`).

import 'dart:convert';

import 'package:core_engine/core_engine.dart'
    show ResumeReasonCodes, ResumeWorkKinds;
import 'package:domain_contracts/domain_contracts.dart'
    show
        Clock,
        FlagIds,
        ResumeCounts,
        ResumeItem,
        ResumeMode,
        ResumePhase,
        TradeDate;
import 'package:sqlite3/sqlite3.dart';

import '../market/market_store.dart' show inLedgerTransaction;

/// 자동 해제 표시(R75 N8 — 기존 자동 해제 `auto:SAF-40x` 와 같은 꼴).
const String kResumeClearedBy = 'auto:RESUME';

/// 회차의 차례(늦은 것 먼저) = 원장에 적힌 차례 — «가장 최근 회차»를 고르는 곳은 모두 이것을 쓴다(01 §8 미결 625 ⓓ).
///
/// 🔴 `started_at` · `finished_at` 으로 고르지 않는다 — 폰 시계로 적은 값이라, 시계가 한때 앞서 있었으면 그때의 회차가 그 뒤에 선
/// 안전 정지를 가려 사람 확인 없이 풀린다. 회차 행은 지우지 않고, 백업(`VACUUM INTO`)도 차례를 지킨다.
const String kResumeRunLatestFirst = 'ORDER BY rowid DESC';

/// `resume_run` 1행.
class ResumeRunRow {
  /// 행을 만든다.
  const ResumeRunRow({
    required this.resumeRunId,
    required this.startedAtUtc,
    required this.finishedAtUtc,
    required this.gapTradingDays,
    required this.mode,
    required this.phase,
  });

  /// 회차 id.
  final String resumeRunId;

  /// 시작.
  final String startedAtUtc;

  /// 끝(null = 열린 회차).
  final String? finishedAtUtc;

  /// 갭(거래일).
  final int gapTradingDays;

  /// 재개 모드.
  final ResumeMode mode;

  /// 마지막으로 끝난 단계.
  final ResumePhase phase;

  /// 🆕 R446 — 회차를 연 거래일(`RR-{거래일}-{n}`).
  TradeDate get day => TradeDate(resumeRunId.substring(3, 13));
}

ResumeRunRow _row(Row r) => ResumeRunRow(
  resumeRunId: r['resume_run_id'] as String,
  startedAtUtc: r['started_at'] as String,
  finishedAtUtc: r['finished_at'] as String?,
  gapTradingDays: r['gap_trading_days'] as int,
  mode: ResumeMode.values.firstWhere((ResumeMode m) => m.wire == r['mode']),
  phase: ResumePhase.values.firstWhere((ResumePhase p) => p.wire == r['phase']),
);

/// 재개 회차 저장소(R75 N1).
class SqliteResumeStore {
  /// 저장소를 만든다.
  SqliteResumeStore(this._db, {required this._clock});

  final Database _db;
  final Clock _clock;

  String _now() => _clock.nowUtc().toUtc().toIso8601String();

  /// 열린 회차(가장 늦게 연 것) — 없으면 null.
  ResumeRunRow? openRun() {
    final ResultSet rs = _db.select(
      'SELECT * FROM resume_run WHERE finished_at IS NULL '
      '$kResumeRunLatestFirst LIMIT 1',
    );
    return rs.isEmpty ? null : _row(rs.first);
  }

  /// 🆕 R446 — 가장 최근 회차(열린 회차 포함) — 없으면 null.
  ResumeRunRow? lastRun() {
    final ResultSet rs = _db.select(
      'SELECT * FROM resume_run $kResumeRunLatestFirst LIMIT 1',
    );
    return rs.isEmpty ? null : _row(rs.first);
  }

  /// 회차 하나.
  ResumeRunRow? run(String resumeRunId) {
    final ResultSet rs = _db.select(
      'SELECT * FROM resume_run WHERE resume_run_id = ?',
      <Object?>[resumeRunId],
    );
    return rs.isEmpty ? null : _row(rs.first);
  }

  /// `RESUME_INCOMPLETE` 가 서 있나.
  bool flagActive() => _db.select(
    'SELECT 1 FROM trading_block WHERE flag_id = ? AND cleared_at IS NULL',
    <Object?>[FlagIds.resumeIncomplete],
  ).isNotEmpty;

  /// 회차 열기(R75 N2) — `RR-{오늘}-{n}` · phase R0 · `RESUME_INCOMPLETE` 세움 · 한 트랜잭션.
  ResumeRunRow startRun({
    required TradeDate today,
    required int gapTradingDays,
    required ResumeMode mode,
  }) => inLedgerTransaction(_db, () {
    final String id = _nextId(today);
    final String now = _now();
    _db.execute(
      'INSERT INTO resume_run (resume_run_id, started_at, finished_at, gap_trading_days, mode, phase, counts, headline) '
      'VALUES (?, ?, NULL, ?, ?, ?, ?, NULL)',
      <Object?>[
        id,
        now,
        gapTradingDays,
        mode.wire,
        ResumePhase.r0.wire,
        jsonEncode(
          const ResumeCounts(
            executed: 0,
            expired: 0,
            superseded: 0,
            blocked: 0,
            unrecoverable: 0,
          ).toJson(),
        ),
      ],
    );
    _db.execute(
      'INSERT INTO trading_block (flag_id, set_at, reason, origin_code, cleared_at, cleared_by, decision_id) '
      'VALUES (?, ?, ?, NULL, NULL, NULL, NULL) '
      'ON CONFLICT (flag_id) DO UPDATE SET set_at = excluded.set_at, reason = excluded.reason, '
      'origin_code = NULL, cleared_at = NULL, cleared_by = NULL, decision_id = NULL',
      <Object?>[FlagIds.resumeIncomplete, now, '재개 회차 $id'],
    );
    return run(id)!;
  });

  // 회차 id(R75 N2) — `RR-{오늘}-{n}`.
  String _nextId(TradeDate today) {
    final String prefix = 'RR-${today.yyyyMmDd}-';
    final int n =
        (_db.select(
              'SELECT COUNT(*) AS n FROM resume_run WHERE substr(resume_run_id, 1, ?) = ?',
              <Object?>[prefix.length, prefix],
            ).first['n']!
            as int) +
        1;
    return '$prefix$n';
  }

  /// 🆕 R424(01 §8 미결 513) — 쉬지 않은 날에 사람에게 묻기만 하는 회차를 열고 닫는다(갭 0 · NORMAL · R8 · 한 트랜잭션) — 회차 id.
  ///
  /// [body] = 같은 트랜잭션에서 할 쓰기(항목 · 전이). 🔴 `RESUME_INCOMPLETE` 를 세우지 않는다 — 묻는 일로 다른 주문을 멈추지 않는다 ·
  /// 중간에 죽으면 아무것도 남지 않아 다음 회차가 처음부터 다시 한다(열린 채 남으면 월말 계획까지 다시 셈한다).
  String recordRun({
    required TradeDate today,
    required ResumeCounts counts,
    required String headline,
    required void Function(String resumeRunId) body,
  }) => inLedgerTransaction(_db, () {
    final String id = _nextId(today);
    final String now = _now();
    _db.execute(
      'INSERT INTO resume_run (resume_run_id, started_at, finished_at, gap_trading_days, mode, phase, counts, headline) '
      'VALUES (?, ?, ?, 0, ?, ?, ?, ?)',
      <Object?>[
        id,
        now,
        now,
        ResumeMode.normal.wire,
        ResumePhase.r8.wire,
        jsonEncode(counts.toJson()),
        headline,
      ],
    );
    body(id);
    return id;
  });

  /// 단계 커밋(R75 N3) — 그 단계가 끝났다.
  void commitPhase(String resumeRunId, ResumePhase phase) => _db.execute(
    'UPDATE resume_run SET phase = ? WHERE resume_run_id = ? AND finished_at IS NULL',
    <Object?>[phase.wire, resumeRunId],
  );

  /// `RESUME_INCOMPLETE` 풀기(R75 N8) — 서 있을 때만 · 풀었으면 true.
  bool clearFlag() {
    _db.execute(
      'UPDATE trading_block SET cleared_at = ?, cleared_by = ? WHERE flag_id = ? AND cleared_at IS NULL',
      <Object?>[_now(), kResumeClearedBy, FlagIds.resumeIncomplete],
    );
    return _db.updatedRows > 0;
  }

  /// 🆕 E14e1(R78) — 이 회차의 리포트 항목 1행(같은 회차 · 항목 두 번 = 무시 · 크래시 멱등).
  void writeItem(
    String resumeRunId, {
    required int seq,
    required ResumeItem item,
    required String reasonCode,
  }) => _db.execute(
    'INSERT OR IGNORE INTO resume_item (resume_run_id, work_id, seq, one_line, planned_line, reevaluated_line, '
    'verdict_code, verdict_label, reason_code) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
    <Object?>[
      resumeRunId,
      item.workId,
      seq,
      item.oneLine,
      item.plannedLine,
      item.reevaluatedLine,
      item.verdictCode,
      item.verdictLabel,
      reasonCode,
    ],
  );

  /// 이 회차 항목의 verdict(`resume_item` 차례 · R8 집계 원천 — 크래시 뒤에도 같은 값 · 🆕 E14e1 = 전이 셈을 대체).
  List<String> roundVerdicts(String resumeRunId) => <String>[
    for (final Row r in _db.select(
      'SELECT verdict_code FROM resume_item WHERE resume_run_id = ? ORDER BY seq',
      <Object?>[resumeRunId],
    ))
      r['verdict_code'] as String,
  ];

  /// 🆕 R417(01 §8 미결 515 ⓐ) — 이 회차가 월말 계획을 다음 정기 회차로 넘겼나(신중 재개 · 크래시 뒤에도 같은 값).
  bool deferredMonthlyPlan(String resumeRunId) => _db.select(
    'SELECT 1 FROM resume_item i JOIN planned_work w ON w.work_id = i.work_id '
    'WHERE i.resume_run_id = ? AND i.reason_code = ? AND w.kind = ? LIMIT 1',
    <Object?>[
      resumeRunId,
      ResumeReasonCodes.conservativeDefer,
      ResumeWorkKinds.monthlyPlan,
    ],
  ).isNotEmpty;

  /// 🆕 R446(01 §8 미결 579 · B5) — 끝나지 못하고 날이 바뀐 회차를 닫는다 — 🔴 단계는 멈춘 곳 그대로(R8 로 꾸미지 않는다 · 다음 회차가
  /// «끝났나» · «알렸나»를 단계로 안다) · 차단 표시는 그대로(새 회차가 이어 맡는다) · [counts] = 할 일은 다 한 회차의 집계.
  void interruptRun(
    String resumeRunId, {
    required String headline,
    ResumeCounts? counts,
  }) => _db.execute(
    'UPDATE resume_run SET finished_at = ?, headline = ?, counts = coalesce(?, counts) '
    'WHERE resume_run_id = ? AND finished_at IS NULL',
    <Object?>[
      _now(),
      headline,
      counts == null ? null : jsonEncode(counts.toJson()),
      resumeRunId,
    ],
  );

  /// 🆕 R446 — [resumeRunId] 바로 앞에 잇달아 끊긴 회차들(알림을 못 내고 닫혔다 — [resumeRunId] 가 대신 낸다).
  ///
  /// 🔴 메모리에 들고 있지 않고 원장에서 찾는다 — 대신 낼 회차까지 끊기면 잃는다.
  List<String> interruptedBefore(String resumeRunId) => <String>[
    for (final Row r
        in _db
            .select(
              'SELECT p.resume_run_id, p.phase FROM resume_run p JOIN resume_run c ON c.resume_run_id = ? '
              'WHERE p.rowid < c.rowid ORDER BY p.rowid DESC',
              <Object?>[resumeRunId],
            )
            .takeWhile((Row r) => r['phase'] != ResumePhase.r8.wire))
      r['resume_run_id'] as String,
  ];

  /// 회차 끝(R75 N9) — 집계 · 머리말 · phase R8 · `finished_at`.
  void finishRun(
    String resumeRunId, {
    required ResumeCounts counts,
    required String headline,
  }) => _db.execute(
    'UPDATE resume_run SET finished_at = ?, phase = ?, counts = ?, headline = ? '
    'WHERE resume_run_id = ? AND finished_at IS NULL',
    <Object?>[
      _now(),
      ResumePhase.r8.wire,
      jsonEncode(counts.toJson()),
      headline,
      resumeRunId,
    ],
  );
}
