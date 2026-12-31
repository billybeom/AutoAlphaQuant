// 킬스위치 저장 · 집행(SPEC v2.40 04 §3-6 · 02 `kill_switch_state` · `kill_switch_event` · 설계 13 §8 R57 B1~B7).
//
// 🔴 발동 = 꺼져 있으면 새 발동 · 켜져 있으면 행 그대로(첫 시각 유지) · 누를 때마다 이력 1행 · 시각 = 신뢰 시각(모르면 기기 시계 — 발동은 막지 않는다).
// 🔴 확인 · 재개 = core 판정 통과 뒤 한 트랜잭션(저널 + 상태 + 이력 + 명령 기록) · 확인 시각 = 신뢰 시각만.
// 🔴 같은 command_id 재전달 = 처음 결과 그대로(command_inbox 멱등).
// 🆕 R309(01 §8 미결 239) — 같은 원장의 취소 시도는 한 줄로(화면 발동 ↔ 깨어남 이어서 · 차단 기록은 기다리지 않는다) · 이번 발동에서 이미 부른
//    취소는 다시 부르지 않는다(마지막 보고로 본다) · 보고 시각은 늘 앞 보고보다 뒤(시계가 뒤로 가도 마지막 보고가 가려지지 않게).
// 🆕 R325(01 §8 미결 310 · 계약 v1.49) — 취소 보고를 만드는 두 입구(발동 [SqliteKillSwitchStore.activateLocal] · 이어서
//    [SqliteKillSwitchStore.continueCancels])가 실행 모드를 **필수**로 받아 그 자리에서 경보를 낸다(core `killCancelAlertCodes`) —
//    폰 버튼 · 뷰어 명령 · 깨어남 어느 길도 빠뜨리지 못한다 · 경보를 못 적어도 던지지 않는다(차단 · 보고는 이미 적혔다).

import 'dart:async';
import 'dart:convert';

import 'package:core_engine/core_engine.dart';
import 'package:domain_contracts/domain_contracts.dart'
    show AlertCodes, Clock, DecisionJournalKinds, RunMode;
import 'package:sqlite3/sqlite3.dart';

import '../market/market_store.dart' show inLedgerTransaction;
import 'advice_sql.dart' show hasAdviceSql;
import 'alert_store.dart' show SqliteAlertSink;

final RegExp _offset = RegExp(r'(Z|[+-]\d\d:?\d\d)$');

/// 🔴 시차 없는 · 깨진 시각 = 던진다(기기 지역 시각으로 읽혀 48h 가 밀리지 않게) — 주문 경로는 던짐을 막음으로 받는다
/// (1단계 = 원장 불가 · 7단계 직전 = SKIPPED).
DateTime? _ts(Object? v) {
  if (v == null) return null;
  if (v is! String || !_offset.hasMatch(v)) {
    throw FormatException('kill_switch_state 시각에 시차가 없다', v);
  }
  return DateTime.parse(v).toUtc();
}

String _kstDay(DateTime utc) {
  final DateTime k = utc.toUtc().add(const Duration(hours: 9));
  String two(int n) => n.toString().padLeft(2, '0');
  return '${k.year.toString().padLeft(4, '0')}-${two(k.month)}-${two(k.day)}';
}

/// `kill_switch_state` 행(id = 1 · 없으면 꺼짐).
KillSwitchRecord readKillSwitchRecord(Database db) {
  final ResultSet rs = db.select(
    'SELECT activated_at, activated_by, checklist_confirmed_at, cleared_at, decision_id '
    'FROM kill_switch_state WHERE id = 1',
  );
  if (rs.isEmpty) return const KillSwitchRecord();
  final Row r = rs.first;
  return KillSwitchRecord(
    activatedAtUtc: _ts(r['activated_at']),
    checklistConfirmedAtUtc: _ts(r['checklist_confirmed_at']),
    clearedAtUtc: _ts(r['cleared_at']),
    decisionId: r['decision_id'] as String?,
    activatedByDeviceLabel: r['activated_by'] as String?,
  );
}

/// 🆕 R452(01 §8 미결 618) — 킬스위치가 취소를 보낸 의도 id 들(접수 · 결과 불명 · 지난 발동까지 모두). 🔴 거절됐거나 부르지 않은 것은 우리
/// 취소가 아니다 · 읽을 수 없는 보고는 없는 것으로 본다(던지지 않는다 — 주문 잡 앞 가드가 부른다).
Set<String> killCancelledIntents(Database db) => <String>{
  for (final Row r in db.select(
    r"SELECT json_extract(j.value, '$.intent_id') AS id FROM kill_switch_event e, "
    r"json_each(CASE WHEN json_valid(e.summary) THEN e.summary ELSE '{}' END, '$.items') j "
    r"WHERE e.kind = 'CANCEL_REPORT' AND CASE WHEN j.type = 'object' THEN json_extract(j.value, '$.outcome') END IN (?, ?)",
    <Object?>[KillCancelOutcome.cancelled.wire, KillCancelOutcome.unknown.wire],
  ))
    if (r['id'] case final String id) id,
};

/// 지금 발동 뒤의 마지막 취소 보고(꺼짐 · 보고 없음 = null) — 🔴 시각 비교는 글자가 아니라 시각으로(ISO 소수 자리가 다를 수 있다).
KillCancelReport? lastKillCancelReport(Database db, KillSwitchRecord r) =>
    _lastCancelReport(db, r)?.report;

({KillCancelReport report, DateTime atUtc})? _lastCancelReport(
  Database db,
  KillSwitchRecord r,
) {
  final DateTime? at = r.activatedAtUtc;
  if (at == null || !killSwitchActive(r)) return null;
  DateTime? best;
  String? summary;
  for (final Row row in db.select(
    "SELECT occurred_at, summary FROM kill_switch_event WHERE kind = 'CANCEL_REPORT'",
  )) {
    final DateTime t = DateTime.parse(row['occurred_at'] as String).toUtc();
    if (t.isBefore(at)) continue;
    if (best == null || !t.isBefore(best)) {
      best = t;
      summary = row['summary'] as String;
    }
  }
  if (best == null || summary == null) return null;
  final Map<String, Object?> j = jsonDecode(summary) as Map<String, Object?>;
  return (
    report: KillCancelReport(<KillCancelItem>[
      for (final Object? o
          in (j['items'] as List<Object?>? ?? const <Object?>[]))
        if (o case {
          'intent_id': final String intent,
          'symbol': final String symbol,
          'outcome': final String outcome,
        })
          KillCancelItem(
            intent,
            symbol,
            KillCancelOutcome.values.firstWhere(
              (KillCancelOutcome x) => x.wire == outcome,
              orElse: () => throw StateError('모르는 취소 결과: $outcome'),
            ),
            code: (o as Map<String, Object?>)['code'] as String?,
          ),
    ], candidatesError: j['candidates_error'] as String?),
    atUtc: best,
  );
}

/// 🆕 R309 — 원장 연결마다 취소 차례의 끝(없음 = 비었음) — 화면과 엔진이 같은 연결을 쓴다(프로세스에 하나).
final Expando<Future<void>> _cancelTail = Expando<Future<void>>();

/// 🆕 미결 243 ⓒ(설계 13 §8 R276 · 계약 v1.39 K348) — 킬스위치 경보의 낸 곳(`alert_event.source` · 묶음 = 한국 날 · 낸 곳 · 코드).
const String kKillSwitchAlertSource = 'kill_switch';

/// 명령 결과.
class KillCommandResult {
  /// 결과를 만든다.
  const KillCommandResult({
    required this.executed,
    this.replayed = false,
    this.reasonCode,
    this.decisionId,
    this.p0 = false,
    this.activation,
    this.cancelAlerts = const <String>{},
  });

  /// 실행됐나(재전달이면 처음 결과).
  final bool executed;

  /// 같은 command_id 재전달이었나.
  final bool replayed;

  /// 거부 코드.
  final String? reasonCode;

  /// 만든 저널(확인 · 재개).
  final String? decisionId;

  /// 🔴 P0 를 다시 올린다(확인 3 이 엔진 미체결과 어긋남).
  final bool p0;

  /// 발동이면 그 결과(재전달이면 null).
  final KillActivationResult? activation;

  /// 🆕 R325(미결 310) — 발동의 취소 보고로 **이미 적은** 경보(core `killCancelAlertCodes` · 낸 곳 [kKillSwitchAlertSource] · 못 적음 ·
  /// 재전달 · 모의 = 빈 집합). 🔴 [alertCodes](조립이 낼 것)와 다른 축 — 조립이 다시 내지 않는다(시험 · 진단용 · 경보는 실행된 발동에만).
  final Set<String> cancelAlerts;

  /// 🆕 미결 243 ⓒ(R276 · K348 · 리뷰 3차 B-03) — 낼 경보 코드(조립이 [kKillSwitchAlertSource] 로 낸다): [p0] = 확인 3 ≠ 엔진 미체결 →
  /// `KILL_SWITCH_ACK_MISMATCH`(P0) 한 건 · 그 밖 = 0. 🔴 알림 코드 ≠ 확인 결과 코드([reasonCode] `KILL_ACK_MISMATCH`) — 같은 사건 두 축.
  Set<String> get alertCodes =>
      p0 ? const <String>{AlertCodes.killSwitchAckMismatch} : const <String>{};
}

/// 킬스위치 저장 · 집행(R57).
class SqliteKillSwitchStore implements KillSwitchStore {
  /// 저장을 만든다.
  SqliteKillSwitchStore(
    this._db, {
    required this._clock,
    required this._trusted,
    this._cfg = kP0sKillSwitchConfig,
  });

  final Database _db;
  final Clock _clock;
  final TrustedClock _trusted;
  final KillSwitchConfig _cfg;
  int _seq = 0;

  DateTime _now() => (_trusted.trustedNowUtc() ?? _clock.nowUtc()).toUtc();

  String _eventId(String kind, DateTime at) =>
      'KS-${at.microsecondsSinceEpoch}-$kind-${_seq++}';

  void _event(
    String kind,
    DateTime at, {
    String? channel,
    String? decisionId,
    required String summary,
  }) => _db.execute(
    'INSERT INTO kill_switch_event(event_id, occurred_at, kind, channel, decision_id, summary) '
    'VALUES (?, ?, ?, ?, ?, ?)',
    <Object?>[
      _eventId(kind, at),
      at.toIso8601String(),
      kind,
      channel,
      decisionId,
      summary,
    ],
  );

  @override
  Future<KillSwitchRecord> read() async => readKillSwitchRecord(_db);

  @override
  Future<KillSwitchRecord> activate({
    required DateTime atUtc,
    required String channel,
    String? deviceLabel,
  }) async {
    inLedgerTransaction(_db, () {
      final bool active = killSwitchActive(
        readKillSwitchRecord(_db),
        cfg: _cfg,
      );
      if (!active) {
        _db.execute(
          'INSERT OR REPLACE INTO kill_switch_state(id, activated_at, activated_by, checklist_confirmed_at, '
          'cleared_at, decision_id) VALUES (1, ?, ?, NULL, NULL, NULL)',
          <Object?>[atUtc.toUtc().toIso8601String(), deviceLabel ?? channel],
        );
      }
      _event(
        'ACTIVATED',
        atUtc.toUtc(),
        channel: channel,
        summary: jsonEncode(<String, Object?>{'repeat': active}),
      );
    });
    return readKillSwitchRecord(_db);
  }

  @override
  Future<void> recordCancelReport(
    KillCancelReport report,
    DateTime atUtc,
  ) async {
    _event(
      'CANCEL_REPORT',
      _reportTime(atUtc.toUtc()),
      summary: report.summaryJson(),
    );
  }

  /// 🆕 R309 — 보고 시각 = 발동 · 앞 보고보다 앞서지 않게(신뢰 시각 ↔ 기기 시계가 바뀌어도 이 보고가 «마지막»이 된다 · 이력 id 도 겹치지 않는다).
  DateTime _reportTime(DateTime at) {
    final KillSwitchRecord r = readKillSwitchRecord(_db);
    final DateTime? on = r.activatedAtUtc;
    if (on == null || !killSwitchActive(r, cfg: _cfg)) return at;
    DateTime? last;
    try {
      last = _lastCancelReport(_db, r)?.atUtc;
    } on Object {
      // 앞 보고를 못 읽는다 — 새 보고는 그래도 남긴다.
    }
    final DateTime floored = at.isBefore(on) ? on : at;
    return last == null || floored.isAfter(last)
        ? floored
        : last.add(const Duration(microseconds: 1));
  }

  /// 🆕 R309 — 취소 시도를 한 줄로(같은 원장 연결) — 앞 차례가 던져도 다음은 간다.
  Future<T> _inTurn<T>(Future<T> Function() body) async {
    final Future<void>? before = _cancelTail[_db];
    final Completer<void> done = Completer<void>();
    final Future<void> mine = done.future;
    _cancelTail[_db] = mine;
    try {
      if (before != null) await before;
      return await body();
    } finally {
      if (identical(_cancelTail[_db], mine)) _cancelTail[_db] = null;
      done.complete();
    }
  }

  /// 오늘(한국 날짜)의 취소 후보(R57 B5) — 의도별 가장 최근 브로커 주문의 잔량.
  List<KillCancelCandidate> cancelCandidates() {
    final String day = _kstDay(_now());
    return <KillCancelCandidate>[
      for (final Row r in _db.select(
        'SELECT i.intent_id, i.account, i.symbol, i.status, b.broker_order_no, b.remaining_qty '
        'FROM order_intents i LEFT JOIN broker_orders b ON b.broker_order_no = ('
        'SELECT broker_order_no FROM broker_orders WHERE intent_id = i.intent_id '
        'ORDER BY submitted_at DESC, broker_order_no DESC LIMIT 1) '
        // 🆕 R493 — 안내로 낸 의도는 증권사에 주문이 없다(취소할 것도 «접수 도중»도 아니다).
        'WHERE i.trade_date = ? AND NOT ${hasAdviceSql('i')} ORDER BY i.intent_id',
        <Object?>[day],
      ))
        KillCancelCandidate(
          intentId: r['intent_id'] as String,
          account: r['account'] as String,
          symbol: r['symbol'] as String,
          status: IntentStatus.values.firstWhere(
            (IntentStatus s) => s.code == r['status'],
          ),
          brokerOrderNo: r['broker_order_no'] as String?,
          remainingQty: (r['remaining_qty'] as int?) ?? 0,
        ),
    ];
  }

  /// 엔진이 본 남은 미체결 수(확인 3 의 교차 대조).
  int openOrderCount() => planKillCancels(cancelCandidates()).$1.length;

  KillCommandResult? _replay(String commandId) {
    final ResultSet rs = _db.select(
      'SELECT state, reject_reason_code, decision_id FROM command_inbox WHERE command_id = ?',
      <Object?>[commandId],
    );
    if (rs.isEmpty) return null;
    return KillCommandResult(
      executed: rs.first['state'] == 'EXECUTED',
      replayed: true,
      reasonCode: rs.first['reject_reason_code'] as String?,
      decisionId: rs.first['decision_id'] as String?,
    );
  }

  void _command(
    String commandId,
    String kind,
    String payloadDigest, {
    String? rejectCode,
    String? decisionId,
  }) => _db.execute(
    'INSERT INTO command_inbox(command_id, kind, ingested_at, state, state_label, reject_reason_code, '
    'decision_id, run_mode, operating_mode, lease_epoch, payload_digest) '
    'VALUES (?, ?, ?, ?, ?, ?, ?, NULL, NULL, NULL, ?)',
    <Object?>[
      commandId,
      kind,
      _clock.nowUtc().toUtc().toIso8601String(),
      rejectCode == null ? 'EXECUTED' : 'REJECTED',
      rejectCode == null ? '실행됨' : '거부됨: $rejectCode',
      rejectCode,
      decisionId,
      payloadDigest,
    ],
  );

  KillCommandResult _reject(
    String commandId,
    String kind,
    String digest,
    String code, {
    bool p0 = false,
  }) {
    _command(commandId, kind, digest, rejectCode: code);
    return KillCommandResult(executed: false, reasonCode: code, p0: p0);
  }

  bool _journalTaken(String id) => _db.select(
    'SELECT 1 FROM decision_journal WHERE journal_id = ?',
    <Object?>[id],
  ).isNotEmpty;

  /// operator 로컬 단락(R57 B7) — 저장 + 취소 즉시. [brokers] = 계좌 별칭 → 브로커.
  /// 🆕 R309 — [onBlocked] = 차단을 적은 직후(취소 앞) 한 번 — 취소가 느려도 화면 · 알림이 기다리지 않게.
  /// 🆕 R325(미결 310) — [mode] = 지금 실행 모드(경보 판정 — 실계좌만) · 취소 보고를 끝내지 못했으면 경보 1건(결과 [KillCommandResult.cancelAlerts]).
  Future<KillCommandResult> activateLocal({
    required String commandId,
    required String payloadDigest,
    required Map<String, OrderBroker> brokers,
    required String channel,
    required RunMode mode,
    String? deviceLabel,
    void Function()? onBlocked,
  }) async {
    final KillCommandResult? again = _replay(commandId);
    if (again != null) return again;
    final KillActivationResult r = await activateKillSwitch(
      store: this,
      brokers: brokers,
      candidates: () async => cancelCandidates(),
      nowUtc: _now(),
      channel: channel,
      deviceLabel: deviceLabel,
      previous: () => lastKillCancelReport(_db, readKillSwitchRecord(_db)),
      inTurn: _inTurn,
      onBlocked: onBlocked,
    );
    _command(commandId, 'KILL_SWITCH_ACTIVATE', payloadDigest);
    return KillCommandResult(
      executed: true,
      activation: r,
      cancelAlerts: await _cancelAlerts(r.report, mode),
    );
  }

  /// 🆕 R309 — 발동 뒤 이어서(깨어남마다) — 켜져 있을 때만 · 아직 부르지 않은 취소만 처음 부른다(core `continueKillCancels`) ·
  /// 🔴 다른 취소 시도가 도는 중이면 손대지 않는다(그쪽이 끝나면 깨어남이 다시 온다) · 돌려줌 = 새 보고(꺼짐 · 도는 중 · 그대로 = null).
  /// 🆕 R325(미결 310) — 새 보고가 취소를 끝내지 못했으면 경보 1건([mode] = 실계좌만 · 그대로 = 새 보고 0 = 경보 0).
  Future<KillCancelReport?> continueCancels({
    required Map<String, OrderBroker> brokers,
    required RunMode mode,
  }) async {
    if (_cancelTail[_db] != null) return null;
    if (!killSwitchActive(readKillSwitchRecord(_db), cfg: _cfg)) return null;
    final KillCancelReport? r = await _inTurn(
      () => continueKillCancels(
        store: this,
        brokers: brokers,
        candidates: cancelCandidates(),
        previous: lastKillCancelReport(_db, readKillSwitchRecord(_db)),
        nowUtc: _now(),
      ),
    );
    await _cancelAlerts(r, mode);
    return r;
  }

  /// 🆕 R325(미결 310) — 취소 보고의 경보(core `killCancelAlertCodes`)를 [kKillSwitchAlertSource] 로 적는다 — 같은 한국 날 다시 = 새 행 0 ·
  /// 🔴 던지지 않는다(차단 · 보고는 이미 적혔다 · 건별 결과 = `M5-1`) · 돌려줌 = 적은 코드(못 적음 = 빈 집합).
  Future<Set<String>> _cancelAlerts(
    KillCancelReport? report,
    RunMode mode,
  ) async {
    final Set<String> codes = killCancelAlertCodes(report, mode: mode);
    if (codes.isEmpty) return codes;
    try {
      await SqliteAlertSink(
        _db,
        clock: _clock,
      ).emit(kKillSwitchAlertSource, codes);
      return codes;
    } on Object {
      return const <String>{};
    }
  }

  /// (가) 발동 뒤 기록 확인(R57 B2).
  KillCommandResult confirmChecklist({
    required String commandId,
    required String payloadDigest,
    required KillActivationAnswers answers,
    required KillAckAnswers ack,
  }) {
    const String kind = 'KILL_CHECKLIST_CONFIRM';
    final KillCommandResult? again = _replay(commandId);
    if (again != null) return again;
    final DateTime? trusted = _trusted.trustedNowUtc();
    if (trusted == null) {
      return _reject(commandId, kind, payloadDigest, 'TRUSTED_TIME_UNKNOWN');
    }
    final KillSwitchRecord cur = readKillSwitchRecord(_db);
    if (!killSwitchActive(cur, cfg: _cfg)) {
      return _reject(commandId, kind, payloadDigest, 'KILL_SWITCH_NOT_ACTIVE');
    }
    final KillChecklistVerdict v = activationChecklistVerdict(
      answers,
      ack,
      engineOpenOrders: openOrderCount(),
    );
    if (!v.passed) {
      return _reject(commandId, kind, payloadDigest, v.code!, p0: v.p0);
    }
    final String jid = answers.journalDecisionId.trim();
    if (_journalTaken(jid)) {
      return _reject(commandId, kind, payloadDigest, 'JOURNAL_ID_TAKEN');
    }
    final DateTime at = trusted.toUtc();
    final bool emotion = answers.reasonKind == KillReasonKind.emotion;
    inLedgerTransaction(_db, () {
      _db.execute(
        'INSERT INTO decision_journal(journal_id, trade_date, strategy_id, signal_value, action_taken, '
        'is_deviation, rationale_before, expected_outcome, rule_cited, kind, note, created_at) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        <Object?>[
          jid,
          _kstDay(at),
          P0sStrategyIds.deposit,
          jsonEncode(<String, Object?>{
            'rule_action': answers.ruleAction.trim(),
            'reason': answers.reasonKind.name,
            if (emotion) 'emotion': answers.emotion!.trim(),
            if (emotion) 'intensity': answers.intensity,
            if (emotion) 'sleep_hours': answers.sleepHours,
            'scenario': answers.scenarioNone
                ? null
                : answers.scenarioId!.trim(),
            'resume_condition': answers.resumeCondition.trim(),
            'scope': answers.scope.name,
            'ack': <String, Object?>{
              'open_orders_queried': ack.openOrdersQueried,
              'open_orders_cancelled': ack.openOrdersCancelled,
              'remaining_count_zero': ack.remainingCountZero,
            },
          }),
          jsonEncode(<String, Object?>{'kill_switch': 'CHECKLIST_CONFIRMED'}),
          emotion ? 1 : 0,
          emotion
              ? '감정: ${answers.emotion!.trim()} (강도 ${answers.intensity} · 수면 ${answers.sleepHours}시간)'
              : '규칙: ${answers.ruleAction.trim()}',
          answers.resumeCondition.trim(),
          answers.scenarioNone ? '해당 없음' : answers.scenarioId!.trim(),
          // 🆕 미결 220 ⓒ — 저널 kind = 계약 사전(명령 와이어 `KILL_CHECKLIST_CONFIRM` 과 다르다 · K294 예외).
          DecisionJournalKinds.killSwitchChecklist,
          ack.note.trim(),
          at.toIso8601String(),
        ],
      );
      // 🔴 유효한 확인이 이미 있으면 그대로 — 다시 확인해도 48h 를 늦추거나 당기지 않는다.
      // 🆕 R457(미결 638 ⓐ) — 발동 시각은 서버 시각을 못 잴 때 기기 시계로 찍힌다([_now]). 그 시계가 앞서 있으면 신뢰 시각으로 적은
      //    확인이 발동보다 앞이 되어 «확인 없음»으로 굳었다(다시 확인해도 그대로 · 앱 안에서 못 푼다) → 무효(없음 · 발동보다 앞)인
      //    확인 시각은 덮어쓴다. 🔴 적는 시각 = 신뢰 시각과 발동 시각 가운데 늦은 쪽 — 48h 는 그대로이고 더 오래 기다리는 쪽이다.
      final KillSwitchRecord state = readKillSwitchRecord(_db);
      if (effectiveChecklistConfirmedAt(state) == null) {
        final DateTime? on = state.activatedAtUtc;
        final DateTime confirmedAt = on != null && at.isBefore(on) ? on : at;
        _db.execute(
          'UPDATE kill_switch_state SET checklist_confirmed_at = ? WHERE id = 1',
          <Object?>[confirmedAt.toIso8601String()],
        );
      }
      _event(
        'CHECKLIST_CONFIRMED',
        at,
        decisionId: jid,
        summary: jsonEncode(<String, Object?>{'scope': answers.scope.name}),
      );
      _command(commandId, kind, payloadDigest, decisionId: jid);
    });
    return KillCommandResult(executed: true, decisionId: jid);
  }

  /// (나) 재개(R57 B3).
  KillCommandResult resume({
    required String commandId,
    required String payloadDigest,
    required ResumeChecklist checklist,
  }) {
    const String kind = 'KILL_SWITCH_RESUME';
    final KillCommandResult? again = _replay(commandId);
    if (again != null) return again;
    final ResumeDecision d = tryResume(
      readKillSwitchRecord(_db),
      _trusted.trustedNowUtc(),
      checklist,
      cfg: _cfg,
    );
    if (!d.allowed) return _reject(commandId, kind, payloadDigest, d.code!);
    final String jid = d.decisionId!;
    if (_journalTaken(jid)) {
      return _reject(commandId, kind, payloadDigest, 'JOURNAL_ID_TAKEN');
    }
    final DateTime at = d.clearedAtUtc!;
    final ResumeItemAnswer j = checklist.journal!;
    inLedgerTransaction(_db, () {
      _db.execute(
        'INSERT INTO decision_journal(journal_id, trade_date, strategy_id, signal_value, action_taken, '
        'is_deviation, rationale_before, expected_outcome, rule_cited, kind, note, created_at) '
        'VALUES (?, ?, ?, ?, ?, 0, ?, ?, ?, ?, NULL, ?)',
        <Object?>[
          jid,
          _kstDay(at),
          P0sStrategyIds.deposit,
          jsonEncode(<Object?>[
            for (final ResumeItemAnswer a in checklist.accepted)
              <String, Object?>{
                'item': a.itemNo,
                if (a.text != null) 'text': a.text!.trim(),
                if (a.emotion != null) 'emotion': a.emotion!.trim(),
                if (a.intensity != null) 'intensity': a.intensity,
                if (a.sleepHours != null) 'sleep_hours': a.sleepHours,
                if (a.scenario != null) 'scenario': a.scenario!.name,
                if (a.condition != null) 'condition': a.condition!.name,
                if (a.itemNo == 5 || a.itemNo == 6)
                  'acknowledged': a.acknowledged,
              },
          ]),
          jsonEncode(<String, Object?>{'kill_switch': 'RESUMED'}),
          j.rationaleBefore!.trim(),
          j.expectedOutcome!.trim(),
          j.ruleCited!.trim(),
          // 🆕 미결 220 ⓒ — 저널 kind = 계약 사전(명령 kind 는 위 지역 글자 — 축이 다르다).
          DecisionJournalKinds.killSwitchResume,
          at.toIso8601String(),
        ],
      );
      _db.execute(
        'UPDATE kill_switch_state SET cleared_at = ?, decision_id = ? WHERE id = 1',
        <Object?>[at.toIso8601String(), jid],
      );
      _event('RESUMED', at, decisionId: jid, summary: '{}');
      _command(commandId, kind, payloadDigest, decisionId: jid);
    });
    return KillCommandResult(executed: true, decisionId: jid);
  }
}
