// E13b — 킬스위치 저장 · 집행(SPEC v2.40 04 §3-6 · 설계 13 §8 R57 B1~B8).
//
// 🔵 잡는 것: ① 발동 저장 멱등(첫 시각 유지 · 누를 때마다 이력) · 꺼진 뒤 새 발동 ② 확인 = 신뢰 시각만 · 한 트랜잭션 ·
//    다시 확인해도 48h 불변 · 엔진 미체결 대조(P0) ③ 재개 · 48h 전 거부 ④ 명령 재전달 멱등 ⑤ 판정식 교체(손으로 고친 행) ·
//    🔴 별도 커넥션 ⑥ 취소 후보(오늘 · 잔량 · UNKNOWN 제외) ⑦ operator 로컬 단락.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:core_engine/testing.dart';
import 'package:data_sync/data_sync.dart';
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart' hide BreakerLevel;
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

class _Clock implements Clock {
  _Clock(this.at);
  DateTime at;
  @override
  DateTime nowUtc() => at;
}

class _Trusted implements TrustedClock {
  _Trusted(this.at);
  DateTime? at;
  @override
  DateTime? trustedNowUtc() => at;
}

final DateTime _t0 = DateTime.utc(2026, 11, 4, 1); // 한국 11-04 10:00
const TradeDate _exec = TradeDate('2026-11-04');

const KillActivationAnswers _answers = KillActivationAnswers(
  ruleAction: '월말 정기 리밸런싱만',
  reasonKind: KillReasonKind.emotion,
  emotion: '불안',
  intensity: 7,
  sleepHours: 4,
  scenarioId: 'W-03',
  resumeCondition: 'DD 가 −10% 위로 회복',
  scope: KillScope.newEntriesOnly,
  journalDecisionId: 'J-KILL-1',
);
const KillAckAnswers _ack = KillAckAnswers(
  openOrdersQueried: true,
  openOrdersCancelled: true,
  remainingCountZero: true,
  note: '증권사 앱 0건',
);

ResumeChecklist _resume({String journal = 'J-RESUME-1'}) {
  ResumeChecklist c = ResumeChecklist.empty;
  for (final ResumeItemAnswer a in <ResumeItemAnswer>[
    const ResumeItemAnswer(1, text: '월말 정기 리밸런싱'),
    const ResumeItemAnswer(2, emotion: '평온', intensity: 2, sleepHours: 7),
    const ResumeItemAnswer(3, scenario: ScenarioStatus.resolved),
    const ResumeItemAnswer(4, condition: ResumeConditionStatus.met),
    const ResumeItemAnswer(5, acknowledged: true),
    const ResumeItemAnswer(6, acknowledged: true),
    ResumeItemAnswer(
      7,
      decisionId: journal,
      rationaleBefore: '조건 충족',
      expectedOutcome: '규칙대로',
      ruleCited: '04 §3-6',
    ),
  ]) {
    c = c.accept(a).$1!;
  }
  return c;
}

OrderIntentDraft _draft(String logical, {String symbol = '133690'}) =>
    OrderIntentDraft(
      executionDate: _exec,
      account: 'pension',
      strategyId: P0sStrategyIds.sleeveB,
      symbol: symbol,
      side: OrderSide.buy,
      quantity: 5,
      orderType: OrderTypes.limit,
      limitPrice: Decimal.parse('174180'),
      sizingPrice: Decimal.parse('174180'),
      logicalDecisionId: logical,
      decisionId: DecisionIds.forExecution(logical, _exec),
      instrument: InstrumentKind.etf,
    );

/// 취소가 [gate] 를 기다리는 브로커.
class _GateBroker extends FakeOrderBroker {
  final Completer<void> gate = Completer<void>();

  @override
  Future<BrokerSubmitResult> cancel(String brokerOrderNo) async {
    await gate.future;
    return super.cancel(brokerOrderNo);
  }
}

/// 🆕 R325 — 취소를 늘 거절하는 브로커.
class _RejectBroker extends FakeOrderBroker {
  @override
  Future<BrokerSubmitResult> cancel(String brokerOrderNo) async {
    cancelled.add(brokerOrderNo);
    return const BrokerRejected(code: '40580000', message: '취소 불가');
  }
}

/// 🆕 R325 — 취소 결과를 모르는 브로커.
class _UnknownBroker extends FakeOrderBroker {
  @override
  Future<BrokerSubmitResult> cancel(String brokerOrderNo) async {
    cancelled.add(brokerOrderNo);
    throw const OrderOutcomeUnknown('timeout');
  }
}

int _count(Database db, String table, [String where = '1 = 1']) =>
    db.select('SELECT COUNT(*) AS n FROM $table WHERE $where').first['n']
        as int;

void main() {
  late Directory dir;
  late Database db;
  late _Clock clock;
  late _Trusted trusted;
  late SqliteKillSwitchStore store;
  late SqliteOrderLedger ledger;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('aaq_ks_');
    clock = _Clock(_t0);
    trusted = _Trusted(_t0);
    db = openLocalLedger(dir.path, RunMode.live, clock: () => _t0);
    store = SqliteKillSwitchStore(db, clock: clock, trusted: trusted);
    ledger = SqliteOrderLedger(
      db,
      mode: RunMode.live,
      clock: clock,
      kr: frozenExchangeCalendar(Market.kr),
    );
  });
  tearDown(() {
    db.close();
    dir.deleteSync(recursive: true);
  });

  Future<String> submitted(String logical, {String no = '1'}) async {
    final IntentRow r = IntentRow.fromDraft(
      _draft(logical),
      status: IntentStatus.reserved,
      configHash: 'cfg',
      execPolicy: ExecPolicy.execute,
      operatingMode: OperatingMode.autoTrade,
    );
    await ledger.insertIntent(r);
    await ledger.markSubmitting(r.intentId);
    await ledger.markSubmitted(r.intentId, '2026-11-04:$no');
    return r.intentId;
  }

  Future<String> unknown(String logical) async {
    final IntentRow r = IntentRow.fromDraft(
      _draft(logical),
      status: IntentStatus.reserved,
      configHash: 'cfg',
      execPolicy: ExecPolicy.execute,
      operatingMode: OperatingMode.autoTrade,
    );
    await ledger.insertIntent(r);
    await ledger.markSubmitting(r.intentId);
    await ledger.markUnknown(r.intentId, 'timeout');
    return r.intentId;
  }

  Future<void> activate({String channel = 'app'}) => store.activate(
    atUtc: trusted.at ?? clock.at,
    channel: channel,
    deviceLabel: '내 폰',
  );

  group('발동 저장(B1)', () {
    test('새 발동 · 다시 누름 = 첫 시각 유지 · 누를 때마다 이력', () async {
      await activate();
      KillSwitchRecord r = readKillSwitchRecord(db);
      expect(
        (r.activatedAtUtc, r.activatedByDeviceLabel, r.checklistConfirmedAtUtc),
        (_t0, '내 폰', null),
      );
      expect(killSwitchActive(r), isTrue);
      trusted.at = _t0.add(const Duration(hours: 1));
      await activate(channel: 'viewer');
      r = readKillSwitchRecord(db);
      expect(r.activatedAtUtc, _t0);
      final List<Row> ev = db
          .select(
            'SELECT kind, channel, summary FROM kill_switch_event ORDER BY occurred_at',
          )
          .toList();
      expect(
        ev.map((Row e) => (e['kind'], e['channel'], e['summary'])),
        <(Object?, Object?, Object?)>[
          ('ACTIVATED', 'app', '{"repeat":false}'),
          ('ACTIVATED', 'viewer', '{"repeat":true}'),
        ],
      );
    });

    test('꺼진 뒤 = 새 발동(확인 · 해제 · 결정 비움)', () async {
      db.execute(
        'INSERT INTO kill_switch_state(id, activated_at, activated_by, checklist_confirmed_at, cleared_at, decision_id) '
        "VALUES (1, '2026-10-01T00:00:00.000Z', 'app', '2026-10-01T01:00:00.000Z', '2026-10-05T00:00:00.000Z', 'J-OLD')",
      );
      expect(killSwitchActive(readKillSwitchRecord(db)), isFalse);
      await activate();
      final KillSwitchRecord r = readKillSwitchRecord(db);
      expect(
        (
          r.activatedAtUtc,
          r.checklistConfirmedAtUtc,
          r.clearedAtUtc,
          r.decisionId,
        ),
        (_t0, null, null, null),
      );
    });

    test('🔴 신뢰 시각 모름이어도 발동은 된다(기기 시계)', () async {
      trusted.at = null;
      clock.at = _t0.add(const Duration(minutes: 3));
      await activate();
      expect(
        readKillSwitchRecord(db).activatedAtUtc,
        _t0.add(const Duration(minutes: 3)),
      );
    });

    test('🔴 시차 없는 · 깨진 시각 = 던진다(지역 시각으로 읽혀 48h 가 밀리지 않게)', () {
      db.execute(
        "INSERT INTO kill_switch_state(id, activated_at, activated_by) VALUES (1, '2026-11-04T10:00:00', 'app')",
      );
      expect(() => readKillSwitchRecord(db), throwsFormatException);
      db.execute("UPDATE kill_switch_state SET activated_at = 't0'");
      expect(() => readKillSwitchRecord(db), throwsFormatException);
      db.execute(
        "UPDATE kill_switch_state SET activated_at = '2026-11-04T10:00:00+09:00'",
      );
      expect(readKillSwitchRecord(db).activatedAtUtc, _t0);
    });
  });

  group('확인(B2)', () {
    test('통과 = 한 트랜잭션: 저널 · 확인 시각 · 이력 · 명령', () async {
      await activate();
      trusted.at = _t0.add(const Duration(minutes: 30));
      final KillCommandResult r = store.confirmChecklist(
        commandId: 'cmd-1',
        payloadDigest: 'd1',
        answers: _answers,
        ack: _ack,
      );
      expect(
        (r.executed, r.replayed, r.reasonCode, r.decisionId, r.p0),
        (true, false, null, 'J-KILL-1', false),
      );
      final Row j = db
          .select(
            "SELECT * FROM decision_journal WHERE journal_id = 'J-KILL-1'",
          )
          .single;
      expect(
        (
          j['kind'],
          j['trade_date'],
          j['strategy_id'],
          j['is_deviation'],
          j['rationale_before'],
          j['expected_outcome'],
          j['rule_cited'],
          j['note'],
        ),
        (
          'KILL_SWITCH_CHECKLIST',
          '2026-11-04',
          P0sStrategyIds.deposit,
          1,
          '감정: 불안 (강도 7 · 수면 4.0시간)',
          'DD 가 −10% 위로 회복',
          'W-03',
          '증권사 앱 0건',
        ),
      );
      final Map<String, dynamic> sig =
          jsonDecode(j['signal_value'] as String) as Map<String, dynamic>;
      expect(sig['scope'], 'newEntriesOnly');
      expect(
        (sig['ack'] as Map<String, dynamic>)['remaining_count_zero'],
        isTrue,
      );
      expect(
        readKillSwitchRecord(db).checklistConfirmedAtUtc,
        _t0.add(const Duration(minutes: 30)),
      );
      expect(
        _count(
          db,
          'kill_switch_event',
          "kind = 'CHECKLIST_CONFIRMED' AND decision_id = 'J-KILL-1'",
        ),
        1,
      );
      final Row c = db
          .select("SELECT * FROM command_inbox WHERE command_id = 'cmd-1'")
          .single;
      expect(
        (
          c['kind'],
          c['state'],
          c['decision_id'],
          c['payload_digest'],
          c['run_mode'],
        ),
        ('KILL_CHECKLIST_CONFIRM', 'EXECUTED', 'J-KILL-1', 'd1', null),
      );
    });

    test('🔴 다시 확인해도 48h 기준은 첫 확인 그대로', () async {
      await activate();
      store.confirmChecklist(
        commandId: 'cmd-1',
        payloadDigest: 'd',
        answers: _answers,
        ack: _ack,
      );
      trusted.at = _t0.add(const Duration(hours: 5));
      final KillCommandResult again = store.confirmChecklist(
        commandId: 'cmd-2',
        payloadDigest: 'd',
        answers: const KillActivationAnswers(
          ruleAction: 'x',
          reasonKind: KillReasonKind.rule,
          scenarioNone: true,
          resumeCondition: 'y',
          scope: KillScope.newEntriesOnly,
          journalDecisionId: 'J-KILL-2',
        ),
        ack: _ack,
      );
      expect(again.executed, isTrue);
      expect(readKillSwitchRecord(db).checklistConfirmedAtUtc, _t0);
      final Row j2 = db
          .select(
            "SELECT is_deviation, rationale_before, rule_cited FROM decision_journal WHERE journal_id = 'J-KILL-2'",
          )
          .single;
      expect(
        (j2['is_deviation'], j2['rationale_before'], j2['rule_cited']),
        (0, '규칙: x', '해당 없음'),
      );
    });

    group('🔴 R457(미결 638 ⓐ) — 기기 시계로 찍힌 발동과 확인 시각', () {
      const Duration wait = Duration(hours: 48);

      KillCommandResult confirm(String n) => store.confirmChecklist(
        commandId: 'cmd-$n',
        payloadDigest: 'd',
        answers: KillActivationAnswers(
          ruleAction: 'x',
          reasonKind: KillReasonKind.rule,
          scenarioNone: true,
          resumeCondition: 'y',
          scope: KillScope.newEntriesOnly,
          journalDecisionId: 'J-KILL-$n',
        ),
        ack: _ack,
      );

      KillCommandResult resume(String n) => store.resume(
        commandId: 'res-$n',
        payloadDigest: 'd',
        checklist: _resume(journal: 'J-RESUME-$n'),
      );

      test(
        '앞선 기기 시계로 발동 → 확인이 «없음»으로 굳지 않는다 · 48h 는 발동 시각부터(더 늦은 쪽)',
        () async {
          trusted.at = null;
          final DateTime on = _t0.add(const Duration(minutes: 5));
          clock.at = on;
          await activate();
          expect(readKillSwitchRecord(db).activatedAtUtc, on);
          final DateTime confirmed = _t0.add(const Duration(minutes: 2));
          trusted.at = confirmed;
          expect(confirm('1').executed, isTrue);
          final KillSwitchRecord r = readKillSwitchRecord(db);
          expect(r.checklistConfirmedAtUtc, on);
          final ResumeReadiness ready = resumeReadinessOf(r, trusted.at);
          expect(
            (ready.kind, ready.etaUtc),
            (ResumeReadinessKind.waiting, on.add(wait)),
          );
          // 신뢰 시각으로 잰 «확인 + 48h»에는 아직 못 푼다(더 오래 기다린다).
          trusted.at = confirmed.add(wait);
          expect(resume('0').reasonCode, 'RESUME_TOO_SOON');
          expect(await ledger.killSwitchActive(), isTrue);
          trusted.at = on.add(wait);
          expect(resume('1').executed, isTrue);
          expect(await ledger.killSwitchActive(), isFalse);
        },
      );

      test(
        '이미 «없음»으로 굳은 행(확인 < 발동) = 다시 확인하면 그때부터 48h · 서버 시각 모름 = 지금처럼 거부',
        () async {
          trusted.at = null;
          clock.at = _t0.add(const Duration(minutes: 5));
          await activate();
          // 고치기 전 판이 남긴 꼴 — 확인 시각이 발동보다 앞.
          final String stale = _t0
              .add(const Duration(minutes: 2))
              .toIso8601String();
          db.execute(
            'UPDATE kill_switch_state SET checklist_confirmed_at = ? WHERE id = 1',
            <Object?>[stale],
          );
          expect(
            resumeReadinessOf(readKillSwitchRecord(db), _t0).kind,
            ResumeReadinessKind.checklistNotConfirmed,
          );
          expect(confirm('0').reasonCode, 'TRUSTED_TIME_UNKNOWN');
          expect(
            db
                .select(
                  'SELECT checklist_confirmed_at AS c FROM kill_switch_state',
                )
                .single['c'],
            stale,
          );
          final DateTime later = _t0.add(const Duration(hours: 72));
          trusted.at = later;
          expect(confirm('2').executed, isTrue);
          expect(readKillSwitchRecord(db).checklistConfirmedAtUtc, later);
          trusted.at = later.add(const Duration(hours: 47, minutes: 59));
          expect(resume('0').reasonCode, 'RESUME_TOO_SOON');
          expect(await ledger.killSwitchActive(), isTrue);
          trusted.at = later.add(wait);
          expect(resume('1').executed, isTrue);
          expect(await ledger.killSwitchActive(), isFalse);
        },
      );

      // (이름 · 발동 때 신뢰 시각(null = 모름) · 발동 때 기기 시계 · 확인 때 신뢰 시각) — 모두 `_t0` 에서 잰 차이.
      for (final (
            String name,
            Duration? trustedOn,
            Duration deviceOn,
            Duration confirmAt,
          )
          in <(String, Duration?, Duration, Duration)>[
            (
              '서버 시각 있음',
              Duration.zero,
              const Duration(hours: 3),
              const Duration(minutes: 30),
            ),
            (
              '서버 시각 없음 · 기기 시계가 뒤섬',
              null,
              const Duration(minutes: -10),
              const Duration(minutes: 30),
            ),
            (
              '서버 시각 없음 · 기기 시계가 맞음',
              null,
              Duration.zero,
              const Duration(minutes: 30),
            ),
            (
              '서버 시각 없음 · 기기 시계가 앞섬',
              null,
              const Duration(minutes: 5),
              const Duration(minutes: 2),
            ),
            (
              '서버 시각 있음 · 확인 때 신뢰 시각이 조금 뒤로 감',
              const Duration(minutes: 1),
              Duration.zero,
              const Duration(seconds: 30),
            ),
          ]) {
        test('해제 가능 시각이 고치기 전보다 이르지 않다 — $name', () async {
          trusted.at = trustedOn == null ? null : _t0.add(trustedOn);
          clock.at = _t0.add(deviceOn);
          await activate();
          final DateTime on = readKillSwitchRecord(db).activatedAtUtc!;
          final DateTime confirmed = _t0.add(confirmAt);
          trusted.at = confirmed;
          expect(confirm('1').executed, isTrue);
          // 고치기 전 = 확인 시각을 신뢰 시각 그대로 적었다 · 발동보다 앞이면 «확인 없음»(영영 못 푼다 = null).
          final DateTime? before = confirmed.isBefore(on)
              ? null
              : confirmed.add(wait);
          final DateTime eta = resumeReadinessOf(
            readKillSwitchRecord(db),
            confirmed,
          ).etaUtc!;
          expect(eta, before ?? on.add(wait));
          expect(
            eta.isBefore(confirmed.add(wait)),
            isFalse,
            reason: '신뢰 시각으로 잰 «확인 + 48h»보다 이르지 않다',
          );
          // 그 직전까지는 못 푼다 · 주문 판정 = 켜짐.
          trusted.at = eta.subtract(const Duration(seconds: 1));
          expect(resume('0').reasonCode, 'RESUME_TOO_SOON');
          expect(await ledger.killSwitchActive(), isTrue);
          // 다시 확인해도 당겨지지도 늦춰지지도 않는다.
          expect(confirm('2').executed, isTrue);
          expect(
            resumeReadinessOf(readKillSwitchRecord(db), trusted.at).etaUtc,
            eta,
          );
          trusted.at = eta;
          expect(resume('1').executed, isTrue);
          expect(await ledger.killSwitchActive(), isFalse);
        });
      }
    });

    test('거부 — 신뢰 시각 모름 · 꺼짐 · 빈칸 · 저널 id 중복 · 명령 기록 REJECTED', () async {
      expect(
        store
            .confirmChecklist(
              commandId: 'c0',
              payloadDigest: 'd',
              answers: _answers,
              ack: _ack,
            )
            .reasonCode,
        'KILL_SWITCH_NOT_ACTIVE',
      );
      await activate();
      trusted.at = null;
      expect(
        store
            .confirmChecklist(
              commandId: 'c1',
              payloadDigest: 'd',
              answers: _answers,
              ack: _ack,
            )
            .reasonCode,
        'TRUSTED_TIME_UNKNOWN',
      );
      trusted.at = _t0;
      expect(
        store
            .confirmChecklist(
              commandId: 'c2',
              payloadDigest: 'd',
              answers: const KillActivationAnswers(
                ruleAction: '',
                reasonKind: KillReasonKind.rule,
                scenarioNone: true,
                resumeCondition: 'y',
                scope: KillScope.newEntriesOnly,
                journalDecisionId: 'J-X',
              ),
              ack: _ack,
            )
            .reasonCode,
        'KILL_CHECKLIST_ITEM_MISSING',
      );
      db.execute(
        'INSERT INTO decision_journal(journal_id, trade_date, strategy_id, signal_value, action_taken, created_at) '
        "VALUES ('J-KILL-1', '2026-11-04', 'P0S', '{}', '{}', 't')",
      );
      expect(
        store
            .confirmChecklist(
              commandId: 'c3',
              payloadDigest: 'd',
              answers: _answers,
              ack: _ack,
            )
            .reasonCode,
        'JOURNAL_ID_TAKEN',
      );
      expect(readKillSwitchRecord(db).checklistConfirmedAtUtc, isNull);
      expect(_count(db, 'command_inbox', "state = 'REJECTED'"), 4);
      expect(
        db
            .select(
              "SELECT reject_reason_code, state_label FROM command_inbox WHERE command_id = 'c1'",
            )
            .single
            .values,
        <Object?>['TRUSTED_TIME_UNKNOWN', '거부됨: TRUSTED_TIME_UNKNOWN'],
      );
      // 거부된 명령의 재전달 = 처음 거부 그대로(지금 다시 판정하지 않는다).
      final KillCommandResult again = store.confirmChecklist(
        commandId: 'c1',
        payloadDigest: 'd',
        answers: _answers,
        ack: _ack,
      );
      expect(
        (again.executed, again.replayed, again.reasonCode),
        (false, true, 'TRUSTED_TIME_UNKNOWN'),
      );
    });

    test('저널 날짜 = 한국 날짜(UTC 11-03 15:30 = 한국 11-04 00:30)', () async {
      trusted.at = DateTime.utc(2026, 11, 3, 15, 30);
      await activate();
      store.confirmChecklist(
        commandId: 'c',
        payloadDigest: 'd',
        answers: _answers,
        ack: _ack,
      );
      expect(
        db
            .select('SELECT trade_date FROM decision_journal')
            .single['trade_date'],
        '2026-11-04',
      );
    });

    test('🔴 «잔여 0» 인데 엔진에 미체결이 있으면 무효 + P0', () async {
      await submitted('B-1');
      await activate();
      final KillCommandResult r = store.confirmChecklist(
        commandId: 'c',
        payloadDigest: 'd',
        answers: _answers,
        ack: _ack,
      );
      expect(
        (r.reasonCode, r.p0, r.executed),
        ('KILL_ACK_MISMATCH', true, false),
      );
      expect(readKillSwitchRecord(db).checklistConfirmedAtUtc, isNull);
      // 🆕 미결 243 ⓒ(R276 · K348) — 낼 경보 = P0 코드 한 건(확인 결과 코드와 다른 축) · 낸 곳 = 킬스위치.
      expect(r.alertCodes, <String>{'KILL_SWITCH_ACK_MISMATCH'});
      expect(r.alertCodes, isNot(contains(r.reasonCode)));
      expect(kKillSwitchAlertSource, 'kill_switch');
      // 그 밖 거부 · 실행 = 경보 0.
      expect(
        const KillCommandResult(
          executed: false,
          reasonCode: 'KILL_ACK_INCOMPLETE',
        ).alertCodes,
        isEmpty,
      );
      expect(const KillCommandResult(executed: true).alertCodes, isEmpty);
    });

    test('같은 command_id 재전달 = 처음 결과 그대로 · 새 행 0', () async {
      await activate();
      store.confirmChecklist(
        commandId: 'cmd-1',
        payloadDigest: 'd',
        answers: _answers,
        ack: _ack,
      );
      final KillCommandResult again = store.confirmChecklist(
        commandId: 'cmd-1',
        payloadDigest: 'd',
        answers: _answers,
        ack: _ack,
      );
      expect(
        (again.executed, again.replayed, again.decisionId),
        (true, true, 'J-KILL-1'),
      );
      expect(_count(db, 'decision_journal'), 1);
      expect(_count(db, 'command_inbox'), 1);
    });
  });

  group('재개(B3) · 판정식(B6)', () {
    Future<void> armed() async {
      await activate();
      store.confirmChecklist(
        commandId: 'cmd-1',
        payloadDigest: 'd',
        answers: _answers,
        ack: _ack,
      );
    }

    test('48h 전 = 거부 · 지나면 한 트랜잭션: 저널 · 해제 · 이력 · 명령 · 원장 판정 = 꺼짐', () async {
      await armed();
      trusted.at = _t0.add(const Duration(hours: 47, minutes: 59));
      expect(
        store
            .resume(commandId: 'r0', payloadDigest: 'd', checklist: _resume())
            .reasonCode,
        'RESUME_TOO_SOON',
      );
      expect(await ledger.killSwitchActive(), isTrue);
      trusted.at = _t0.add(const Duration(hours: 48));
      final KillCommandResult ok = store.resume(
        commandId: 'r1',
        payloadDigest: 'd',
        checklist: _resume(),
      );
      expect((ok.executed, ok.decisionId), (true, 'J-RESUME-1'));
      final KillSwitchRecord r = readKillSwitchRecord(db);
      expect(
        (r.clearedAtUtc, r.decisionId),
        (_t0.add(const Duration(hours: 48)), 'J-RESUME-1'),
      );
      final Row j = db
          .select(
            "SELECT * FROM decision_journal WHERE journal_id = 'J-RESUME-1'",
          )
          .single;
      expect(
        (
          j['kind'],
          j['trade_date'],
          j['is_deviation'],
          j['rationale_before'],
          j['expected_outcome'],
          j['rule_cited'],
        ),
        ('KILL_SWITCH_RESUME', '2026-11-06', 0, '조건 충족', '규칙대로', '04 §3-6'),
      );
      expect(
        (jsonDecode(j['signal_value'] as String) as List<dynamic>).length,
        7,
      );
      expect(_count(db, 'kill_switch_event', "kind = 'RESUMED'"), 1);
      expect(await ledger.killSwitchActive(), isFalse);
      // 같은 명령 재전달.
      expect(
        store
            .resume(commandId: 'r1', payloadDigest: 'd', checklist: _resume())
            .replayed,
        isTrue,
      );
      // 저널 id 중복.
      await activate();
      store.confirmChecklist(
        commandId: 'cmd-9',
        payloadDigest: 'd',
        answers: const KillActivationAnswers(
          ruleAction: 'x',
          reasonKind: KillReasonKind.rule,
          scenarioNone: true,
          resumeCondition: 'y',
          scope: KillScope.newEntriesOnly,
          journalDecisionId: 'J-KILL-9',
        ),
        ack: _ack,
      );
      trusted.at = trusted.at!.add(const Duration(hours: 49));
      expect(
        store
            .resume(commandId: 'r2', payloadDigest: 'd', checklist: _resume())
            .reasonCode,
        'JOURNAL_ID_TAKEN',
      );
    });

    test('확인 없이 = 거부 · 신뢰 시각 모름 = 거부', () async {
      await activate();
      trusted.at = _t0.add(const Duration(hours: 100));
      expect(
        store
            .resume(commandId: 'a', payloadDigest: 'd', checklist: _resume())
            .reasonCode,
        'RESUME_CHECKLIST_NOT_CONFIRMED',
      );
      store.confirmChecklist(
        commandId: 'cmd-1',
        payloadDigest: 'd',
        answers: _answers,
        ack: _ack,
      );
      trusted.at = null;
      expect(
        store
            .resume(commandId: 'b', payloadDigest: 'd', checklist: _resume())
            .reasonCode,
        'RESUME_TRUSTED_TIME_UNKNOWN',
      );
    });

    test('🔴 손으로 고친 행은 못 푼다 — 원장 판정 = v2.40 식', () async {
      await armed();
      db.execute(
        "UPDATE kill_switch_state SET cleared_at = '2026-11-04T02:00:00.000Z' WHERE id = 1",
      );
      expect(await ledger.killSwitchActive(), isTrue);
      db.execute(
        "UPDATE kill_switch_state SET decision_id = 'J-FAKE' WHERE id = 1",
      );
      expect(await ledger.killSwitchActive(), isTrue); // 확인 + 48h 전 해제
    });

    test('🔴 별도 커넥션 — 한 연결의 발동이 다른 연결의 주문 판정을 막는다', () async {
      final Database other = openLocalLedger(
        dir.path,
        RunMode.live,
        clock: () => _t0,
      );
      try {
        final SqliteOrderLedger otherLedger = SqliteOrderLedger(
          other,
          mode: RunMode.live,
          clock: clock,
          kr: frozenExchangeCalendar(Market.kr),
        );
        expect(await otherLedger.killSwitchActive(), isFalse);
        await activate();
        expect(await otherLedger.killSwitchActive(), isTrue);
      } finally {
        other.close();
      }
    });
  });

  group('취소 후보(B5) · 로컬 단락(B7)', () {
    test('오늘 · 의도별 가장 최근 주문 잔량 · UNKNOWN = 보고만', () async {
      final String a = await submitted('B-1', no: '11');
      final String u = await unknown('B-2');
      final List<KillCancelCandidate> c = store.cancelCandidates();
      expect(
        c.map(
          (KillCancelCandidate x) => (
            x.intentId,
            x.status,
            x.brokerOrderNo,
            x.remainingQty,
            x.account,
          ),
        ),
        <(String, IntentStatus, String?, int, String)>[
          if (a.compareTo(u) <
              0) ...<(String, IntentStatus, String?, int, String)>[
            (a, IntentStatus.submitted, '2026-11-04:11', 5, 'pension'),
            (u, IntentStatus.unknown, null, 0, 'pension'),
          ] else ...<(String, IntentStatus, String?, int, String)>[
            (u, IntentStatus.unknown, null, 0, 'pension'),
            (a, IntentStatus.submitted, '2026-11-04:11', 5, 'pension'),
          ],
        ],
      );
      expect(store.openOrderCount(), 1);
      // 다른 날의 의도는 보지 않는다.
      trusted.at = _t0.add(const Duration(days: 1));
      expect(store.cancelCandidates(), isEmpty);
    });

    test('🔴 날짜 = 한국 날짜 · 다시 낸 주문이 있으면 가장 최근 것의 잔량', () async {
      final String a = await submitted('B-1', no: '11');
      // 한국 11-04 00:30 = UTC 11-03 15:30 — UTC 날짜로 고르면 빠진다.
      trusted.at = DateTime.utc(2026, 11, 3, 15, 30);
      expect(
        store.cancelCandidates().map((KillCancelCandidate x) => x.intentId),
        <String>[a],
      );
      db.execute(
        'INSERT INTO broker_orders (broker_order_no, intent_id, submitted_at, status, filled_qty, remaining_qty) '
        "VALUES ('2026-11-04:12', ?, '2099-01-01T00:00:00.000Z', 'FILLED', 5, 0)",
        <Object?>[a],
      );
      final KillCancelCandidate c = store.cancelCandidates().single;
      expect((c.brokerOrderNo, c.remainingQty), ('2026-11-04:12', 0));
      expect(store.openOrderCount(), 0);
    });

    test('operator 로컬 단락 — 저장 + 취소 즉시 · 명령 기록 · 재전달 = 다시 취소하지 않음', () async {
      await submitted('B-1', no: '11');
      final FakeOrderBroker broker = FakeOrderBroker();
      final KillCommandResult r = await store.activateLocal(
        commandId: 'k-1',
        payloadDigest: 'dk',
        brokers: <String, OrderBroker>{'pension': broker},
        channel: 'app',
        mode: RunMode.live,
        deviceLabel: '내 폰',
      );
      expect(r.executed, isTrue);
      expect(broker.cancelled, <String>['2026-11-04:11']);
      expect(r.activation!.report.count(KillCancelOutcome.cancelled), 1);
      expect(killSwitchActive(readKillSwitchRecord(db)), isTrue);
      expect(_count(db, 'kill_switch_event', "kind = 'CANCEL_REPORT'"), 1);
      expect(
        db
            .select(
              "SELECT kind, state FROM command_inbox WHERE command_id = 'k-1'",
            )
            .single
            .values,
        <Object?>['KILL_SWITCH_ACTIVATE', 'EXECUTED'],
      );
      final KillCommandResult again = await store.activateLocal(
        commandId: 'k-1',
        payloadDigest: 'dk',
        brokers: <String, OrderBroker>{'pension': broker},
        channel: 'app',
        mode: RunMode.live,
      );
      expect((again.replayed, again.activation), (true, null));
      expect(broker.cancelled, hasLength(1));
      expect(_count(db, 'kill_switch_event', "kind = 'ACTIVATED'"), 1);
    });
  });

  group('🆕 R309 취소 한 줄 · 이어서(01 §8 미결 239)', () {
    Future<KillCommandResult> press(
      String id,
      OrderBroker broker, {
      void Function()? onBlocked,
    }) => store.activateLocal(
      commandId: id,
      payloadDigest: 'd',
      brokers: <String, OrderBroker>{'pension': broker},
      channel: 'app',
      mode: RunMode.live,
      onBlocked: onBlocked,
    );
    KillCancelReport? last() =>
        lastKillCancelReport(db, readKillSwitchRecord(db));
    List<(String, KillCancelOutcome)> flat() => <(String, KillCancelOutcome)>[
      for (final KillCancelItem i in last()!.items) (i.intentId, i.outcome),
    ];
    int reports() => _count(db, 'kill_switch_event', "kind = 'CANCEL_REPORT'");
    void badReport(String id, DateTime at, String summary) => db.execute(
      'INSERT INTO kill_switch_event(event_id, occurred_at, kind, channel, decision_id, summary) '
      "VALUES (?, ?, 'CANCEL_REPORT', NULL, NULL, ?)",
      <Object?>[id, at.toIso8601String(), summary],
    );
    Future<String> submitting(String logical) async {
      final IntentRow r = IntentRow.fromDraft(
        _draft(logical),
        status: IntentStatus.reserved,
        configHash: 'cfg',
        execPolicy: ExecPolicy.execute,
        operatingMode: OperatingMode.autoTrade,
      );
      await ledger.insertIntent(r);
      await ledger.markSubmitting(r.intentId);
      return r.intentId;
    }

    test('🔴 다시 누름(새 명령) = 이미 접수된 취소를 다시 부르지 않는다 · 보고는 남는다', () async {
      final String a = await submitted('B-1', no: '11');
      final FakeOrderBroker broker = FakeOrderBroker();
      await press('k-1', broker);
      await press('k-2', broker);
      expect(broker.cancelled, hasLength(1));
      expect(flat(), <(String, KillCancelOutcome)>[
        (a, KillCancelOutcome.cancelled),
      ]);
      expect(reports(), 2);
    });

    test('🔴 새 발동(앞 발동이 정상 해제된 뒤) = 앞 발동의 보고를 물려받지 않는다', () async {
      final String a = await submitted('B-1', no: '11');
      final FakeOrderBroker broker = FakeOrderBroker();
      await press('k-1', broker);
      db.execute(
        "UPDATE kill_switch_state SET activated_at = '2026-10-01T00:00:00.000Z', "
        "checklist_confirmed_at = '2026-10-01T00:00:00.000Z', cleared_at = '2026-10-04T00:00:00.000Z', "
        "decision_id = 'J' WHERE id = 1",
      );
      expect(killSwitchActive(readKillSwitchRecord(db)), isFalse);
      trusted.at = _t0.add(const Duration(minutes: 5));
      await press('k-2', broker);
      expect(broker.cancelled, hasLength(2));
      expect(flat(), <(String, KillCancelOutcome)>[
        (a, KillCancelOutcome.cancelled),
      ]);
    });

    test('이어서 — 꺼짐 = 0 · 발동 때 제출 중이던 주문이 접수되면 그것만 처음 · 그다음 = 기록 0', () async {
      final FakeOrderBroker broker = FakeOrderBroker();
      final Map<String, OrderBroker> brokers = <String, OrderBroker>{
        'pension': broker,
      };
      final String a = await submitted('B-1', no: '11');
      expect(
        await store.continueCancels(brokers: brokers, mode: RunMode.live),
        isNull,
      );
      expect((broker.cancelled.length, reports()), (0, 0));
      final String late = await submitting('B-2');
      await press('k-1', broker);
      expect(flat(), <(String, KillCancelOutcome)>[
        (a, KillCancelOutcome.cancelled),
        (late, KillCancelOutcome.inFlight),
      ]);
      await ledger.markSubmitted(late, '2026-11-04:12');
      expect(
        await store.continueCancels(brokers: brokers, mode: RunMode.live),
        isNotNull,
      );
      expect(broker.cancelled, <String>['2026-11-04:11', '2026-11-04:12']);
      expect(flat(), <(String, KillCancelOutcome)>[
        (a, KillCancelOutcome.cancelled),
        (late, KillCancelOutcome.cancelled),
      ]);
      expect(reports(), 2);
      expect(
        await store.continueCancels(brokers: brokers, mode: RunMode.live),
        isNull,
      );
      expect((broker.cancelled.length, reports()), (2, 2));
    });

    test('🔴 발동 중에 앱이 죽음(차단만 남음 · 보고 0) = 다음 깨어남의 이어서가 취소한다', () async {
      await submitted('B-1', no: '11');
      await store.activate(atUtc: _t0, channel: 'app');
      final FakeOrderBroker broker = FakeOrderBroker();
      expect(
        await store.continueCancels(
          brokers: <String, OrderBroker>{'pension': broker},
          mode: RunMode.live,
        ),
        isNotNull,
      );
      expect(broker.cancelled, <String>['2026-11-04:11']);
      expect(reports(), 1);
    });

    test('🔴 취소가 도는 동안 — 차단은 이미 · 이어서는 손대지 않음(두 번 취소 0) · 다른 발동은 줄을 선다 · 끝나면 다시 된다', () async {
      final String a = await submitted('B-1', no: '11');
      final _GateBroker broker = _GateBroker();
      bool blocked = false;
      final Future<KillCommandResult> one = press(
        'k-1',
        broker,
        onBlocked: () => blocked = killSwitchActive(readKillSwitchRecord(db)),
      );
      await pumpEventQueue();
      expect((blocked, broker.cancelled.length), (true, 0));
      final SqliteKillSwitchStore other = SqliteKillSwitchStore(
        db,
        clock: clock,
        trusted: trusted,
      );
      expect(
        await other.continueCancels(
          brokers: <String, OrderBroker>{'pension': broker},
          mode: RunMode.live,
        ),
        isNull,
      );
      trusted.at = _t0.add(const Duration(seconds: 1));
      final Future<KillCommandResult> two = other.activateLocal(
        commandId: 'k-2',
        payloadDigest: 'd',
        brokers: <String, OrderBroker>{'pension': broker},
        channel: 'viewer',
        mode: RunMode.live,
      );
      await pumpEventQueue();
      expect(reports(), 0);
      broker.gate.complete();
      await one;
      await two;
      expect(broker.cancelled, <String>['2026-11-04:11']);
      expect(flat(), <(String, KillCancelOutcome)>[
        (a, KillCancelOutcome.cancelled),
      ]);
      expect(reports(), 2);
      // 줄이 비었다 — 이어서가 다시 선다.
      final String b = await submitted('B-2', no: '12');
      await other.continueCancels(
        brokers: <String, OrderBroker>{'pension': broker},
        mode: RunMode.live,
      );
      expect(flat().toSet(), <(String, KillCancelOutcome)>{
        (a, KillCancelOutcome.cancelled),
        (b, KillCancelOutcome.cancelled),
      });
    });

    test('🔴 시계가 뒤로 가도(신뢰 시각 → 기기 시계) 새 보고가 마지막 보고다 — 다시 부르는 고리 0', () async {
      await submitted('B-1', no: '11');
      final FakeOrderBroker broker = FakeOrderBroker();
      await press('k-1', broker);
      await submitted('B-2', no: '12');
      trusted.at = null;
      clock.at = _t0.subtract(const Duration(minutes: 3));
      final Map<String, OrderBroker> brokers = <String, OrderBroker>{
        'pension': broker,
      };
      expect(
        await store.continueCancels(brokers: brokers, mode: RunMode.live),
        isNotNull,
      );
      expect(last()!.items, hasLength(2));
      expect(
        await store.continueCancels(brokers: brokers, mode: RunMode.live),
        isNull,
      );
      expect(broker.cancelled, hasLength(2));
    });

    test('같은 시각의 보고 셋(새 저장소마다) = 이력 id 가 겹치지 않고 마지막이 이긴다', () async {
      await store.activate(atUtc: _t0, channel: 'app');
      for (int i = 1; i <= 3; i++) {
        await SqliteKillSwitchStore(
          db,
          clock: clock,
          trusted: trusted,
        ).recordCancelReport(
          KillCancelReport(<KillCancelItem>[
            KillCancelItem('i$i', 's', KillCancelOutcome.cancelled),
          ]),
          _t0,
        );
      }
      expect(reports(), 3);
      expect(last()!.items.single.intentId, 'i3');
    });

    test(
      '보고 시각 — 꺼져 있으면 준 시각 · 발동보다 앞서면 발동 시각 · 앞 보고가 깨져 있어도 새 보고는 남는다',
      () async {
        const KillCancelReport empty = KillCancelReport(<KillCancelItem>[]);
        Set<String> at() => <String>{
          for (final Row r in db.select(
            "SELECT occurred_at FROM kill_switch_event WHERE kind = 'CANCEL_REPORT'",
          ))
            r['occurred_at'] as String,
        };
        final DateTime early = _t0.subtract(const Duration(hours: 1));
        await store.recordCancelReport(empty, early);
        expect(at(), <String>{early.toIso8601String()});
        await store.activate(atUtc: _t0, channel: 'app');
        await store.recordCancelReport(empty, early);
        expect(at(), <String>{early.toIso8601String(), _t0.toIso8601String()});
        badReport('KS-bad', _t0.add(const Duration(minutes: 1)), 'not json');
        await store.recordCancelReport(
          empty,
          _t0.add(const Duration(minutes: 2)),
        );
        expect(last()!.items, isEmpty);
      },
    );

    test('보고 시각 — 정상 해제 뒤(꺼짐)에는 앞 발동 시각에 묶이지 않는다', () async {
      db.execute(
        'INSERT INTO kill_switch_state(id, activated_at, activated_by, checklist_confirmed_at, cleared_at, decision_id) '
        "VALUES (1, '2026-11-01T00:00:00.000Z', 'app', '2026-11-01T01:00:00.000Z', '2026-11-03T02:00:00.000Z', 'J')",
      );
      expect(killSwitchActive(readKillSwitchRecord(db)), isFalse);
      final DateTime early = DateTime.utc(2026, 10, 31);
      await store.recordCancelReport(
        const KillCancelReport(<KillCancelItem>[]),
        early,
      );
      expect(
        db
            .select(
              "SELECT occurred_at FROM kill_switch_event WHERE kind = 'CANCEL_REPORT'",
            )
            .single['occurred_at'],
        early.toIso8601String(),
      );
    });

    test('앞 차례가 던져도 다음은 간다', () async {
      await store.activate(atUtc: _t0, channel: 'app');
      badReport('KS-bad', _t0, 'not json');
      const Map<String, OrderBroker> none = <String, OrderBroker>{};
      await expectLater(
        store.continueCancels(brokers: none, mode: RunMode.live),
        throwsA(isA<FormatException>()),
      );
      db.execute("DELETE FROM kill_switch_event WHERE event_id = 'KS-bad'");
      expect(
        await store.continueCancels(brokers: none, mode: RunMode.live),
        isNotNull,
      );
    });
  });

  group('🆕 R325 취소 경보(01 §8 미결 310 · 계약 v1.49)', () {
    const String code = AlertCodes.killSwitchCancelIncomplete;
    List<List<Object?>> alerts() => <List<Object?>>[
      for (final Row r in db.select(
        'SELECT code, level, source FROM alert_event ORDER BY raised_at',
      ))
        r.values,
    ];
    Future<KillCommandResult> press(
      String id,
      OrderBroker? broker, {
      RunMode mode = RunMode.live,
    }) => store.activateLocal(
      commandId: id,
      payloadDigest: 'd',
      brokers: <String, OrderBroker>{if (broker != null) 'pension': broker},
      channel: 'app',
      mode: mode,
    );

    test(
      '🔴 실계좌 거절 = P0 한 건(낸 곳 = 킬스위치) · 결과에 실림 · 같은 날 다시 누름 = 새 행 0',
      () async {
        await submitted('B-1', no: '11');
        final _RejectBroker broker = _RejectBroker();
        final KillCommandResult r = await press('k-1', broker);
        expect(r.executed, isTrue);
        expect(r.activation!.report.count(KillCancelOutcome.failed), 1);
        expect(r.cancelAlerts, <String>{code});
        expect(alerts(), <List<Object?>>[
          <Object?>[code, 'P0', kKillSwitchAlertSource],
        ]);
        final KillCommandResult again = await press('k-2', broker);
        expect(
          broker.cancelled,
          hasLength(2),
          reason: '다시 누름 = 실패한 취소를 다시 부른다(R309)',
        );
        expect(again.cancelAlerts, <String>{code});
        expect(alerts(), hasLength(1));
      },
    );

    test('🔴 실계좌 — 취소 경로 없음(브로커를 못 만듦) · 결과 불명 · 의도 불명 = 한 건씩', () async {
      await submitted('B-1', no: '11');
      final KillCommandResult none = await press('k-1', null);
      expect(none.activation!.report.items.single.code, 'NO_BROKER');
      expect(none.cancelAlerts, <String>{code});
      expect(alerts(), hasLength(1));
      db.execute('DELETE FROM alert_event');
      // 다시 누름 = 실패한 취소를 다시 부른다 → 결과 불명.
      final KillCommandResult unk = await press('k-2', _UnknownBroker());
      expect(unk.activation!.report.count(KillCancelOutcome.unknown), 1);
      expect(alerts(), hasLength(1));
      db.execute('DELETE FROM alert_event');
      await unknown('B-2');
      final KillCommandResult u = await press('k-3', FakeOrderBroker());
      expect(
        u.activation!.report.count(KillCancelOutcome.notCancelledUnknownIntent),
        1,
      );
      expect(alerts(), hasLength(1));
    });

    test('0 — 다 접수 · 미체결 없음 · 제출 중뿐 · 같은 command_id 재전달', () async {
      expect((await press('k-0', FakeOrderBroker())).cancelAlerts, isEmpty);
      await submitted('B-1', no: '11');
      final KillCommandResult ok = await press('k-1', FakeOrderBroker());
      expect(ok.activation!.report.clean, isTrue);
      expect(ok.cancelAlerts, isEmpty);
      final IntentRow late = IntentRow.fromDraft(
        _draft('B-2'),
        status: IntentStatus.reserved,
        configHash: 'cfg',
        execPolicy: ExecPolicy.execute,
        operatingMode: OperatingMode.autoTrade,
      );
      await ledger.insertIntent(late);
      await ledger.markSubmitting(late.intentId);
      final KillCommandResult flight = await press('k-2', FakeOrderBroker());
      expect(flight.activation!.report.count(KillCancelOutcome.inFlight), 1);
      expect(flight.cancelAlerts, isEmpty);
      final KillCommandResult replay = await press('k-2', _RejectBroker());
      expect(replay.replayed, isTrue);
      expect(replay.cancelAlerts, isEmpty);
      expect(alerts(), isEmpty);
    });

    test('🔴 모의 = 0 — 같은 실패 · 경로 없음이라도(할 일이 다르다 · R178 Y3)', () async {
      await submitted('B-1', no: '11');
      for (final RunMode m in RunMode.values) {
        if (m == RunMode.live) continue;
        final KillCommandResult r = await press('k-${m.name}', null, mode: m);
        expect(r.activation!.report.count(KillCancelOutcome.failed), 1);
        expect(r.cancelAlerts, isEmpty, reason: m.name);
      }
      expect(
        await store.continueCancels(
          brokers: const <String, OrderBroker>{},
          mode: RunMode.simInternal,
        ),
        isNull,
      );
      // 이어서의 **새** 보고가 끝내지 못했어도(새 미체결 · 경로 없음) 모의 = 0.
      await submitted('B-2', no: '12');
      final KillCancelReport? next = await store.continueCancels(
        brokers: const <String, OrderBroker>{},
        mode: RunMode.simInternal,
      );
      expect(next!.count(KillCancelOutcome.failed), 2);
      expect(alerts(), isEmpty);
    });

    test(
      '🔴 이어서 — 발동 때 제출 중이던 주문의 취소가 거절되면 그 깨어남에 한 건 · 그대로(새 보고 0) = 기록 0',
      () async {
        final IntentRow late = IntentRow.fromDraft(
          _draft('B-2'),
          status: IntentStatus.reserved,
          configHash: 'cfg',
          execPolicy: ExecPolicy.execute,
          operatingMode: OperatingMode.autoTrade,
        );
        await ledger.insertIntent(late);
        await ledger.markSubmitting(late.intentId);
        final _RejectBroker broker = _RejectBroker();
        expect((await press('k-1', broker)).cancelAlerts, isEmpty);
        await ledger.markSubmitted(late.intentId, '2026-11-04:12');
        final Map<String, OrderBroker> brokers = <String, OrderBroker>{
          'pension': broker,
        };
        final KillCancelReport? r = await store.continueCancels(
          brokers: brokers,
          mode: RunMode.live,
        );
        expect(r!.count(KillCancelOutcome.failed), 1);
        expect(alerts(), <List<Object?>>[
          <Object?>[code, 'P0', kKillSwitchAlertSource],
        ]);
        db.execute('DELETE FROM alert_event');
        expect(
          await store.continueCancels(brokers: brokers, mode: RunMode.live),
          isNull,
        );
        expect(alerts(), isEmpty, reason: '달라진 것 없음 = 새 보고 0 = 경보 0');
      },
    );

    test('🔴 경보를 못 적어도 던지지 않는다 — 차단 · 보고는 그대로 · 결과의 경보 = 빈 집합', () async {
      db.execute(
        'CREATE TRIGGER no_alert BEFORE INSERT ON alert_event '
        "BEGIN SELECT RAISE(ABORT, 'no'); END",
      );
      await submitted('B-1', no: '11');
      final KillCommandResult r = await press('k-1', _RejectBroker());
      expect(r.executed, isTrue);
      expect(r.cancelAlerts, isEmpty);
      expect(killSwitchActive(readKillSwitchRecord(db)), isTrue);
      expect(_count(db, 'kill_switch_event', "kind = 'CANCEL_REPORT'"), 1);
      await submitted('B-2', no: '12');
      final KillCancelReport? next = await store.continueCancels(
        brokers: <String, OrderBroker>{'pension': _RejectBroker()},
        mode: RunMode.live,
      );
      expect(next, isNotNull);
      expect(_count(db, 'alert_event'), 0);
    });
  });
}
