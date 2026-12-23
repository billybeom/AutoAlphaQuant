// 🆕 미결 495 — `L-4` 입출금 · 분배금 기록 판정(순수 · 계약 v1.10 01 §19 · v1.59 01 §67 · 설계 13 §8 R21 · R393).
//
// 🔵 잡는 것: ① 제출 → 와이어(빈칸 · 꼴 · 칸 조합 · 모르는 계좌 · 무효 = 원 사건의 날 · 계좌) ② 현금 줄(부호 · 종류 · 세금 0 = 줄 없음)
//    ③ 날짜(미래 · 휴장 · 개시 앞 · 개시 전) ④ 금액(0 · 원 미만 · 세금 > 세전 · 기술 한계) ⑤ 겹침 의심(24시간 · 무효된 것 제외 · 확인하면 적음)
//    ⑥ 무효 = 상쇄 줄 · 두 번째 무효 거부 ⑦ 가상 계좌(마감 평가 뒤로 · 가상 현금보다 큰 출금 거부) ⑧ 사실은 적는다(추정보다 큰 출금 ·
//    원장에 없는 종목 = 적고 실사를 가리킴) ⑨ 무결성 = 아무것도 안 씀 ⑩ 지난 날 = 다시 셀 첫 날 ⑪ 화면 한 벌.

import 'package:core_engine/core_engine.dart';
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';

final ExchangeCalendar _kr = frozenExchangeCalendar(Market.kr);

/// 2026-12-23(수) 12:00 KST.
final DateTime _now = DateTime.utc(2026, 12, 23, 3);

const CommandContext _ctx = CommandContext(
  runMode: RunMode.live,
  operatingMode: OperatingMode.advisory,
  leaseEpoch: 7,
  deviceId: 'dev_phone_1',
);

Decimal _d(String s) => Decimal.parse(s);

LedgerEventSubmission _sub({
  LedgerEventKind kind = LedgerEventKind.withdrawal,
  String? date = '2026-12-21',
  String? account = '일반',
  String? symbol,
  String amount = '500,000',
  String tax = '',
  String note = '',
  String? voids,
  List<String> retry = const <String>[],
}) => LedgerEventSubmission(
  kind: kind,
  effectiveDate: date == null ? null : TradeDate(date),
  accountAlias: account,
  symbol: symbol,
  amountText: amount,
  taxText: tax,
  noteText: note,
  voidsEventId: voids,
  retryCodes: retry,
);

LedgerEventWireResult _wire(
  LedgerEventSubmission s, {
  StoredLedgerEvent? target,
}) => ledgerEventWireOf(
  s,
  accounts: const <String>['일반', '연금저축'],
  context: _ctx,
  voidTarget: target,
);

LedgerEventRecord _record({
  LedgerEventKind kind = LedgerEventKind.withdrawal,
  String date = '2026-12-21',
  String account = '일반',
  String? symbol,
  String? amount = '500000',
  String? tax,
  String? voids,
  bool ack = false,
}) => LedgerEventRecord(
  kind: kind,
  effectiveDate: TradeDate(date),
  accountAlias: account,
  symbol: symbol,
  amountKrw: amount == null ? null : _d(amount),
  taxWithheldKrw: tax == null ? null : _d(tax),
  voidsEventId: voids,
  duplicateAck: ack,
  context: _ctx,
);

StoredLedgerEvent _stored({
  String id = 'LE-1111111111111111',
  LedgerEventKind kind = LedgerEventKind.withdrawal,
  String date = '2026-12-21',
  String account = '일반',
  String? symbol,
  String amount = '500000',
  String? tax,
  bool reversed = false,
  DateTime? at,
}) => StoredLedgerEvent(
  eventId: id,
  kind: kind,
  effectiveDate: TradeDate(date),
  accountAlias: account,
  authoredAtUtc: at ?? _now.subtract(const Duration(hours: 1)),
  reversed: reversed,
  symbol: symbol,
  amountKrw: _d(amount),
  taxWithheldKrw: tax == null ? null : _d(tax),
);

LedgerEventFacts _facts({
  String? opened = '2026-12-01',
  List<StoredLedgerEvent> recent = const <StoredLedgerEvent>[],
  bool broken = false,
  String? snapshotThrough,
  String? simCash,
  String? estimated,
  Set<String>? held,
  StoredLedgerEvent? target,
  List<LedgerEventCashRow> targetCash = const <LedgerEventCashRow>[],
}) => LedgerEventFacts(
  openedOn: opened == null ? null : TradeDate(opened),
  recent: recent,
  integrityBroken: broken,
  snapshotThrough: snapshotThrough == null ? null : TradeDate(snapshotThrough),
  simCash: simCash == null ? null : _d(simCash),
  estimatedCash: estimated == null ? null : _d(estimated),
  knownSymbols: held,
  voidTarget: target,
  voidTargetCash: targetCash,
);

LedgerEventOutcome _judge(
  LedgerEventRecord r, {
  LedgerEventFacts? facts,
  String commandId = 'cmd-1',
}) => judgeLedgerEvent(
  commandId: commandId,
  record: r,
  facts: facts ?? _facts(),
  kr: _kr,
  nowUtc: _now,
);

LedgerEventEntry _entry(LedgerEventOutcome o) =>
    (o as LedgerEventAccepted).entry;

List<(String, double, String, String)> _cash(LedgerEventEntry e) =>
    <(String, double, String, String)>[
      for (final LedgerEventCashRow c in e.cash)
        (c.kind.wire, c.amount, c.tradeDate.yyyyMmDd, c.accountAlias),
    ];

void _rejects(LedgerEventOutcome o, String code, String reason) {
  expect(o, isA<LedgerEventRejected>());
  final LedgerEventRejected r = o as LedgerEventRejected;
  expect(r.code, code);
  expect(LedgerEventRejectCodes.values, contains(r.code));
  expect(r.reason, reason);
  expect(r.state, CommandState.rejected);
  expect(r.stateLabel, '적지 않았습니다. $reason');
}

void main() {
  group('① 제출 → 와이어', () {
    test('출금 — 쉼표 금액 · 빈 메모 = null · 확인 코드 없음 = false', () {
      final LedgerEventRecord w =
          (_wire(_sub(note: '  ')) as LedgerEventWireReady).wire;
      expect(w, _record());
      expect(w.note, isNull);
      expect(
        (_wire(
          _sub(note: ' 생활비 ', retry: <String>['DUPLICATE_ACK']),
        ) as LedgerEventWireReady).wire,
        _record(ack: true).copyWith(note: '생활비'),
      );
    });

    test('분배금 — 세금 빈칸 = 모름(null) · 0 = 0 · 둘은 다르다', () {
      LedgerEventRecord w(String tax) => (_wire(
        _sub(
          kind: LedgerEventKind.distribution,
          symbol: '148070',
          amount: '12345',
          tax: tax,
        ),
      ) as LedgerEventWireReady).wire;
      expect(w('').taxWithheldKrw, isNull);
      expect(w('0').taxWithheldKrw, Decimal.zero);
      expect(w('1,901').taxWithheldKrw, _d('1901'));
      expect(w('').symbol, '148070');
    });

    test('빈칸 · 꼴 · 모르는 계좌 = INPUT_INVALID(어느 칸인지 말한다)', () {
      final Map<LedgerEventSubmission, String>
      cases = <LedgerEventSubmission, String>{
        _sub(date: null): LedgerEventTexts.dateBlank,
        _sub(account: null): LedgerEventTexts.accountBlank,
        _sub(account: 'ISA'): LedgerEventTexts.accountUnknown,
        _sub(amount: ' '): LedgerEventTexts.amountBlank,
        _sub(amount: '5만'): LedgerEventTexts.amountMalformed,
        _sub(amount: '1,00'): LedgerEventTexts.amountMalformed,
        _sub(kind: LedgerEventKind.distribution): LedgerEventTexts.symbolBlank,
        _sub(kind: LedgerEventKind.distribution, symbol: ' '):
            LedgerEventTexts.symbolBlank,
        _sub(kind: LedgerEventKind.distribution, symbol: '148070', tax: '모름'):
            LedgerEventTexts.taxMalformed,
      };
      cases.forEach((LedgerEventSubmission s, String reason) {
        final LedgerEventWireResult r = _wire(s);
        expect(r, isA<LedgerEventWireRefused>(), reason: reason);
        r as LedgerEventWireRefused;
        expect(r.code, AdviceRejectCodes.inputInvalid);
        expect(r.stateLabel, '적지 않았습니다. $reason');
      });
    });

    test('그 종류에 없는 칸이 차 있다 = 칸 조합 거부 · 분할 · 병합 = 아직 받지 않음', () {
      for (final LedgerEventSubmission s in <LedgerEventSubmission>[
        _sub(symbol: '148070'),
        _sub(tax: '10'),
        _sub(kind: LedgerEventKind.taxWithheld, tax: '10'),
        _sub(voids: 'LE-1111111111111111'),
      ]) {
        expect(
          (_wire(s, target: _stored()) as LedgerEventWireRefused).code,
          LedgerEventRejectCodes.fieldsMismatch,
        );
      }
      expect(
        (_wire(
          _sub(kind: LedgerEventKind.corporateAction),
        ) as LedgerEventWireRefused).code,
        LedgerEventRejectCodes.corporateActionUnsupported,
      );
    });

    test('무효 — 원 사건의 날 · 계좌를 붙인다 · 없는 사건 · 종류가 다르면 거부', () {
      final LedgerEventSubmission s = _sub(
        date: null,
        account: null,
        amount: '',
        voids: 'LE-1111111111111111',
      );
      final LedgerEventRecord w = (_wire(
        s,
        target: _stored(account: '연금저축'),
      ) as LedgerEventWireReady).wire;
      expect(w.voidsEventId, 'LE-1111111111111111');
      expect(w.effectiveDate, TradeDate('2026-12-21'));
      expect(w.accountAlias, '연금저축');
      expect(w.amountKrw, isNull);
      for (final StoredLedgerEvent? t in <StoredLedgerEvent?>[
        null,
        _stored(id: 'LE-2222222222222222'),
        _stored(kind: LedgerEventKind.taxWithheld),
      ]) {
        expect(
          (_wire(s, target: t) as LedgerEventWireRefused).code,
          LedgerEventRejectCodes.voidTargetNotActive,
        );
      }
    });

    test('무효 — 값 칸이 하나라도 차 있으면 칸 조합 거부(어느 칸이든)', () {
      LedgerEventSubmission v({
        String? date,
        String? account,
        String? symbol,
        String amount = '',
        String tax = '',
      }) => _sub(
        date: date,
        account: account,
        symbol: symbol,
        amount: amount,
        tax: tax,
        voids: 'LE-1111111111111111',
      );
      expect(_wire(v(), target: _stored()), isA<LedgerEventWireReady>());
      for (final LedgerEventSubmission s in <LedgerEventSubmission>[
        v(date: '2026-12-21'),
        v(account: '일반'),
        v(symbol: '148070'),
        v(amount: '1'),
        v(tax: '1'),
      ]) {
        final LedgerEventWireResult w = _wire(s, target: _stored());
        expect(
          (w as LedgerEventWireRefused).code,
          LedgerEventRejectCodes.fieldsMismatch,
          reason: '$s',
        );
      }
    });
  });

  group('② 현금 줄', () {
    test('출금 = WITHDRAWAL − · 결정 WITHDRAWAL · 사유 코드', () {
      final LedgerEventEntry e = _entry(_judge(_record()));
      expect(_cash(e), <(String, double, String, String)>[
        ('WITHDRAWAL', -500000, '2026-12-21', '일반'),
      ]);
      expect(e.decisionKind, 'WITHDRAWAL');
      expect(e.reasonCode, DecisionReasonCodes.ledgerEventWithdrawal);
      expect(e.reason, '출금 500,000원 · 2026-12-21 · 일반 계좌');
      expect(e.reversesEventId, isNull);
    });

    test('분배금 = +세전 · −세금(모름 · 0 = 줄 없음) · 결정 MANUAL', () {
      LedgerEventEntry e(String? tax) => _entry(
        _judge(
          _record(
            kind: LedgerEventKind.distribution,
            symbol: '148070',
            amount: '12345',
            tax: tax,
          ),
        ),
      );
      expect(_cash(e('1901')), <(String, double, String, String)>[
        ('DISTRIBUTION', 12345, '2026-12-21', '일반'),
        ('TAX_WITHHELD', -1901, '2026-12-21', '일반'),
      ]);
      expect(_cash(e('0')), hasLength(1));
      expect(_cash(e(null)), hasLength(1));
      expect(e('1901').decisionKind, 'MANUAL');
      expect(e('1901').reasonCode, DecisionReasonCodes.ledgerEventDistribution);
      expect(e('1901').reason, contains('원천징수 1,901원'));
      expect(e(null).reason, isNot(contains('원천징수')));
    });

    test('따로 떼인 세금 = TAX_WITHHELD − · 종목은 있어도 된다', () {
      final LedgerEventEntry e = _entry(
        _judge(
          _record(
            kind: LedgerEventKind.taxWithheld,
            amount: '120',
            symbol: '148070',
          ),
        ),
      );
      expect(_cash(e), <(String, double, String, String)>[
        ('TAX_WITHHELD', -120, '2026-12-21', '일반'),
      ]);
      expect(e.reasonCode, DecisionReasonCodes.ledgerEventTaxWithheld);
      expect(e.decisionKind, 'MANUAL');
    });

    test('id = 명령 id 에서 뽑는다(같은 명령 = 같은 id · 다른 명령 = 다른 id)', () {
      final LedgerEventEntry a = _entry(_judge(_record()));
      final LedgerEventEntry b = _entry(_judge(_record()));
      final LedgerEventEntry c = _entry(_judge(_record(), commandId: 'cmd-2'));
      expect(a.eventId, matches(RegExp(r'^LE-[0-9a-f]{16}$')));
      expect(a.decisionId, matches(RegExp(r'^LEV-[0-9a-f]{16}$')));
      expect(b.eventId, a.eventId);
      expect(c.eventId, isNot(a.eventId));
      expect(a.cash.single.flowId, '${a.eventId}-WITHDRAWAL');
      expect(() => ledgerEventIdOf(' '), throwsArgumentError);
    });

    test('와이어 칸 조합이 틀리면 엔진이 다시 거부한다', () {
      for (final LedgerEventRecord r in <LedgerEventRecord>[
        _record(amount: null),
        _record(symbol: '148070'),
        _record(tax: '10'),
        _record(kind: LedgerEventKind.distribution),
        _record(account: ' '),
        _record().copyWith(ratioFrom: 1),
        _record().copyWith(cashInLieuKrw: _d('5')),
      ]) {
        _rejects(
          _judge(r),
          LedgerEventRejectCodes.fieldsMismatch,
          LedgerEventTexts.fieldsMismatch,
        );
      }
      _rejects(
        _judge(
          _record(kind: LedgerEventKind.corporateAction, symbol: '148070'),
        ),
        LedgerEventRejectCodes.corporateActionUnsupported,
        LedgerEventTexts.corporateActionUnsupported,
      );
    });
  });

  group('③ 날짜 · ④ 금액', () {
    test('미래 · 휴장(주말 · 공휴일) · 개시 앞 · 개시 전 = 거부 · 오늘 · 개시 날 = 적음', () {
      const String code = LedgerEventRejectCodes.dateInvalid;
      _rejects(
        _judge(_record(date: '2026-12-24')),
        code,
        LedgerEventTexts.dateFuture,
      );
      _rejects(
        _judge(_record(date: '2026-12-20')),
        code,
        LedgerEventTexts.dateHoliday,
      );
      _rejects(
        _judge(_record(date: '2026-11-30')),
        code,
        LedgerEventTexts.dateBeforeOpening(TradeDate('2026-12-01')),
      );
      _rejects(
        _judge(_record(), facts: _facts(opened: null)),
        code,
        LedgerEventTexts.dateNotOpened,
      );
      expect(_judge(_record(date: '2026-12-23')), isA<LedgerEventAccepted>());
      expect(_judge(_record(date: '2026-12-01')), isA<LedgerEventAccepted>());
    });

    test('오늘 = KST 날(자정 직후 UTC 는 아직 어제)', () {
      final LedgerEventOutcome o = judgeLedgerEvent(
        commandId: 'c',
        record: _record(date: '2026-12-23'),
        facts: _facts(),
        kr: _kr,
        nowUtc: DateTime.utc(2026, 12, 22, 15, 1),
      );
      expect(o, isA<LedgerEventAccepted>());
    });

    test(
      '0 · 음수 · 원 미만 · 세금 > 세전 · 세금 음수 · 기술 한계 = 거부 · 1원 · 세금 = 세전 · 한계값 = 적음',
      () {
        const String code = LedgerEventRejectCodes.amountInvalid;
        for (final String a in <String>['0', '-1', '10.5']) {
          _rejects(
            _judge(_record(amount: a)),
            code,
            LedgerEventTexts.amountNotPositive,
          );
        }
        _rejects(
          _judge(_record(amount: '9007199254740992')),
          code,
          LedgerEventTexts.amountTooLarge,
        );
        LedgerEventRecord dist(String tax) => _record(
          kind: LedgerEventKind.distribution,
          symbol: '148070',
          amount: '1000',
          tax: tax,
        );
        _rejects(_judge(dist('1001')), code, LedgerEventTexts.taxOverAmount);
        _rejects(_judge(dist('-1')), code, LedgerEventTexts.taxNegative);
        _rejects(_judge(dist('0.5')), code, LedgerEventTexts.taxNegative);
        expect(_judge(dist('1000')), isA<LedgerEventAccepted>());
        expect(_judge(_record(amount: '1')), isA<LedgerEventAccepted>());
        expect(
          _entry(_judge(_record(amount: '9007199254740991')))
              .cash
              .single
              .amount,
          -9007199254740991,
        );
      },
    );
  });

  group('⑤ 겹침 의심', () {
    test('24시간 안 같은 종류 · 날 · 금액 = 거부 + 재제출 선택지 · 확인하면 적는다', () {
      final LedgerEventFacts f = _facts(recent: <StoredLedgerEvent>[_stored()]);
      final LedgerEventOutcome o = _judge(_record(), facts: f);
      _rejects(
        o,
        LedgerEventRejectCodes.duplicateSuspected,
        LedgerEventTexts.duplicateSuspected,
      );
      expect(
        (o as LedgerEventRejected).retryCode,
        AdviceRetryCodes.duplicateAck,
      );
      expect(o.retryLabel, LedgerEventTexts.duplicateRetry);
      expect(_judge(_record(ack: true), facts: f), isA<LedgerEventAccepted>());
    });

    test('무효된 기록 · 24시간 지난 기록 · 다른 종류 · 날 · 금액 = 겹침 아님', () {
      for (final StoredLedgerEvent e in <StoredLedgerEvent>[
        _stored(reversed: true),
        _stored(at: _now.subtract(const Duration(hours: 24))),
        _stored(kind: LedgerEventKind.taxWithheld),
        _stored(date: '2026-12-22'),
        _stored(amount: '500001'),
      ]) {
        expect(
          _judge(_record(), facts: _facts(recent: <StoredLedgerEvent>[e])),
          isA<LedgerEventAccepted>(),
        );
      }
      expect(
        _judge(
          _record(),
          facts: _facts(
            recent: <StoredLedgerEvent>[
              _stored(
                at: _now.subtract(const Duration(hours: 23, minutes: 59)),
              ),
            ],
          ),
        ),
        isA<LedgerEventRejected>(),
      );
    });
  });

  group('⑥ 무효', () {
    final StoredLedgerEvent target = _stored(
      kind: LedgerEventKind.distribution,
      symbol: '148070',
      amount: '12345',
      tax: '1901',
    );
    final List<LedgerEventCashRow> cash = <LedgerEventCashRow>[
      LedgerEventCashRow(
        flowId: 'LE-1111111111111111-DISTRIBUTION',
        kind: CashFlowKind.distribution,
        amount: 12345,
        tradeDate: TradeDate('2026-12-21'),
        accountAlias: '일반',
      ),
      LedgerEventCashRow(
        flowId: 'LE-1111111111111111-TAX_WITHHELD',
        kind: CashFlowKind.taxWithheld,
        amount: -1901,
        tradeDate: TradeDate('2026-12-21'),
        accountAlias: '일반',
      ),
    ];
    final LedgerEventRecord voidRecord = _record(
      kind: LedgerEventKind.distribution,
      amount: null,
      voids: 'LE-1111111111111111',
    );

    test('원 줄마다 부호를 뒤집은 줄(같은 종류 · 날 · 계좌) · 합 0 · 결정 MANUAL', () {
      final LedgerEventOutcome o = _judge(
        voidRecord,
        facts: _facts(target: target, targetCash: cash),
      );
      final LedgerEventEntry e = _entry(o);
      expect(_cash(e), <(String, double, String, String)>[
        ('DISTRIBUTION', -12345, '2026-12-21', '일반'),
        ('TAX_WITHHELD', 1901, '2026-12-21', '일반'),
      ]);
      expect(e.reversesEventId, 'LE-1111111111111111');
      expect(e.eventId, isNot('LE-1111111111111111'));
      expect(e.decisionKind, 'MANUAL');
      expect(e.reasonCode, DecisionReasonCodes.ledgerEventVoid);
      expect(e.reason, '분배금 12,345원 기록 무효(LE-1111111111111111)');
      expect(o.stateLabel, LedgerEventTexts.voidRecorded);
    });

    test('이미 무효 · 없는 대상 = 거부 · 값 칸이 차 있으면 칸 조합 거부', () {
      for (final StoredLedgerEvent? t in <StoredLedgerEvent?>[
        null,
        _stored(kind: LedgerEventKind.distribution, reversed: true),
        _stored(id: 'LE-3333333333333333', kind: LedgerEventKind.distribution),
      ]) {
        _rejects(
          _judge(
            voidRecord,
            facts: _facts(target: t, targetCash: cash),
          ),
          LedgerEventRejectCodes.voidTargetNotActive,
          LedgerEventTexts.voidTargetNotActive,
        );
      }
      _rejects(
        _judge(
          voidRecord.copyWith(amountKrw: _d('1')),
          facts: _facts(target: target, targetCash: cash),
        ),
        LedgerEventRejectCodes.fieldsMismatch,
        LedgerEventTexts.fieldsMismatch,
      );
    });
  });

  group('⑦ 가상 계좌(앱 안 모의)', () {
    test('마감 평가가 끝난 날의 기록 = 현금은 그다음 거래일 · 효력일은 그대로 · 무효도 같은 규칙', () {
      final LedgerEventEntry e = _entry(
        _judge(
          _record(),
          facts: _facts(snapshotThrough: '2026-12-22', simCash: '1000000'),
        ),
      );
      expect(e.cash.single.tradeDate, TradeDate('2026-12-23'));
      expect(e.record.effectiveDate, TradeDate('2026-12-21'));
      // 12-24 마감 뒤 = 12-25 는 휴장 → 12-28.
      final LedgerEventEntry h = _entry(
        judgeLedgerEvent(
          commandId: 'c',
          record: _record(),
          facts: _facts(snapshotThrough: '2026-12-24'),
          kr: _kr,
          nowUtc: DateTime.utc(2026, 12, 24, 9),
        ),
      );
      expect(h.cash.single.tradeDate, TradeDate('2026-12-28'));
      expect(h.recomputeFrom, isNull);
      final LedgerEventEntry v = _entry(
        _judge(
          _record(amount: null, voids: 'LE-1111111111111111'),
          facts: _facts(
            snapshotThrough: '2026-12-22',
            target: _stored(),
            targetCash: <LedgerEventCashRow>[
              LedgerEventCashRow(
                flowId: 'LE-1111111111111111-WITHDRAWAL',
                kind: CashFlowKind.withdrawal,
                amount: -500000,
                tradeDate: TradeDate('2026-12-21'),
                accountAlias: '일반',
              ),
            ],
          ),
        ),
      );
      expect(v.cash.single.tradeDate, TradeDate('2026-12-23'));
      expect(v.cash.single.amount, 500000);
    });

    test('마감 평가를 쓴 바로 그날 = 다음 거래일(그날 평가는 이미 굳었다)', () {
      expect(
        _entry(
          _judge(
            _record(date: '2026-12-22'),
            facts: _facts(snapshotThrough: '2026-12-22'),
          ),
        ).cash.single.tradeDate,
        TradeDate('2026-12-23'),
      );
    });

    test('마감 평가 뒤의 날 = 그대로', () {
      expect(
        _entry(
          _judge(
            _record(date: '2026-12-23'),
            facts: _facts(snapshotThrough: '2026-12-22'),
          ),
        ).cash.single.tradeDate,
        TradeDate('2026-12-23'),
      );
    });

    test('가상 현금보다 큰 출금 · 세금 = 거부 · 딱 맞으면 적는다 · 분배금은 현금과 견주지 않는다', () {
      _rejects(
        _judge(_record(), facts: _facts(simCash: '499999.4')),
        LedgerEventRejectCodes.amountInvalid,
        '가상 계좌의 주문 가능 현금 499,999원보다 큽니다',
      );
      _rejects(
        _judge(_record(), facts: _facts(simCash: '-3')),
        LedgerEventRejectCodes.amountInvalid,
        '가상 계좌의 주문 가능 현금 0원보다 큽니다',
      );
      expect(
        _judge(
          _record(kind: LedgerEventKind.taxWithheld),
          facts: _facts(simCash: '10'),
        ),
        isA<LedgerEventRejected>(),
      );
      expect(
        _judge(_record(), facts: _facts(simCash: '500000')),
        isA<LedgerEventAccepted>(),
      );
      expect(
        _judge(
          _record(kind: LedgerEventKind.distribution, symbol: '148070'),
          facts: _facts(simCash: '0'),
        ),
        isA<LedgerEventAccepted>(),
      );
    });
  });

  group('⑧ 사실은 적는다 · ⑨ 무결성', () {
    test('추정 현금보다 큰 출금 · 원장에 없는 종목의 분배금 = 적고 실사를 가리킨다', () {
      final LedgerEventOutcome o = _judge(
        _record(),
        facts: _facts(estimated: '499999'),
      );
      expect(o, isA<LedgerEventAccepted>());
      expect((o as LedgerEventAccepted).drifting, isTrue);
      expect(o.stateLabel, '원장에 적었습니다. 앱이 알던 값과 맞지 않습니다. 원장 실사에서 잔고를 확인하십시오');
      final LedgerEventRecord dist = _record(
        kind: LedgerEventKind.distribution,
        symbol: '148070',
      );
      expect(
        (_judge(
          dist,
          facts: _facts(held: <String>{'069500'}),
        ) as LedgerEventAccepted).drifting,
        isTrue,
      );
    });

    test('맞으면 · 모르면 = 덧붙이지 않는다', () {
      for (final LedgerEventFacts f in <LedgerEventFacts>[
        _facts(),
        _facts(estimated: '500000'),
        _facts(held: <String>{}),
      ]) {
        final LedgerEventAccepted o =
            _judge(_record(), facts: f) as LedgerEventAccepted;
        expect(o.drifting, isFalse);
        expect(o.stateLabel, '원장에 적었습니다');
      }
      expect(
        (_judge(
          _record(kind: LedgerEventKind.distribution, symbol: '148070'),
          facts: _facts(held: <String>{'148070'}, estimated: '0'),
        ) as LedgerEventAccepted).drifting,
        isFalse,
      );
    });

    test('추정 현금이 이미 음수여도 들어온 돈은 어긋났다고 하지 않는다', () {
      final LedgerEventOutcome o = _judge(
        _record(
          kind: LedgerEventKind.distribution,
          symbol: '379800',
          amount: '12340',
        ),
        facts: _facts(estimated: '-100', held: <String>{'379800'}),
      );
      expect((o as LedgerEventAccepted).drifting, isFalse);
      expect(o.stateLabel, LedgerEventTexts.recorded);
    });

    test('무결성 점검 중 = 보류(적을 값 없음) — 무효도 · 틀린 값도', () {
      for (final LedgerEventRecord r in <LedgerEventRecord>[
        _record(),
        _record(amount: '0'),
        _record(amount: null, voids: 'LE-1111111111111111'),
      ]) {
        final LedgerEventOutcome o = _judge(r, facts: _facts(broken: true));
        expect(o, isA<LedgerEventHeld>());
        expect(o.state, CommandState.heldForIntegrity);
        expect(o.stateLabel, startsWith('적지 않았습니다'));
      }
    });
  });

  test('⑩ 지난 날의 현금 = 그 날부터 다시 센다 · 오늘 · 앞날 = 없음', () {
    expect(_entry(_judge(_record())).recomputeFrom, TradeDate('2026-12-21'));
    expect(_entry(_judge(_record(date: '2026-12-23'))).recomputeFrom, isNull);
  });

  test('⑩ 정정 기록 — 지난 날 + 스탬프가 있을 때만 한 줄 · 금액 0 · 목록 글자로 선다', () {
    final LedgerEventEntry past = _entry(_judge(_record()));
    final String chain = 'a' * 64;
    final LedgerRepairPlanRow r = ledgerEventRepairRowOf(
      past,
      chainHash: chain,
      atUtc: _now,
    )!;
    expect(r.repairId, 'rs-${past.eventId}');
    expect(r.diffId, past.eventId);
    expect(r.direction, RepairDirection.derivedResync);
    expect(r.originCode, OriginCodes.externalCashflow);
    expect(
      repairOriginCodesFor(r.direction, LedgerPair.canonSelfReport),
      contains(r.originCode),
    );
    expect(r.recomputedFrom, '2026-12-21');
    expect(r.decisionId, past.decisionId);
    expect(r.targetJson, '{"kind":"TIMESERIES"}');
    expect('${r.targetJson}${r.evidenceJson}', isNot(contains('500000')));
    expect(ledgerEventRepairRowOf(past, chainHash: null, atUtc: _now), isNull);
    expect(
      ledgerEventRepairRowOf(
        _entry(_judge(_record(date: '2026-12-23'))),
        chainHash: chain,
        atUtc: _now,
      ),
      isNull,
    );
  });

  test('⑩ 원장 사실 — 가상 현금 글자 · 계좌 현금 셈(모르는 줄이 섞이면 견주지 않는다)', () {
    LedgerEventFacts f({bool unattributed = false}) =>
        LedgerEventFacts.ofLedger(
          openedOn: '2026-12-01',
          recent: const <StoredLedgerEvent>[],
          integrityBroken: false,
          snapshotThrough: '2026-12-22',
          simCashText: '1000.5',
          cashFacts: SelfReportCashFacts(
            cashFlowSum: 70000,
            executions: const <SimExecution>[
              SimExecution(
                side: OrderSide.buy,
                quantity: 2,
                price: 10000,
                commission: 3,
                tax: 0,
              ),
            ],
            unattributed: unattributed,
          ),
        );
    expect(f().openedOn, TradeDate('2026-12-01'));
    expect(f().snapshotThrough, TradeDate('2026-12-22'));
    expect(f().simCash, _d('1000.5'));
    expect(f().estimatedCash, _d('49997'));
    expect(f(unattributed: true).estimatedCash, isNull);
  });

  test('⑩ 달력 밖의 날 = 거부(던지지 않는다)', () {
    _rejects(
      judgeLedgerEvent(
        commandId: 'c',
        record: _record(date: '2028-03-02'),
        facts: _facts(),
        kr: _kr,
        nowUtc: DateTime.utc(2028, 3, 3),
      ),
      LedgerEventRejectCodes.dateInvalid,
      LedgerEventTexts.dateOutOfCalendar,
    );
  });

  test('⑩ 명령 봉투 — TTL 30분 · 종류 · digest 는 와이어를 따른다', () {
    LedgerEventCommand c(LedgerEventRecord r) => LedgerEventCommand(
      commandId: 'cmd-1',
      nonce: 'n',
      issuedByDeviceId: 'dev_phone_1',
      requestedAt: _now,
      record: r,
    );
    expect(c(_record()).payloadDigest, matches(RegExp(r'^[0-9a-f]{64}$')));
    expect(
      c(_record()).payloadDigest,
      isNot(c(_record(amount: '1')).payloadDigest),
    );
    final CommandReceipt r = c(_record())
        .receipt(state: CommandState.executed, stateLabel: 'x');
    expect(r.kind, CommandKind.ledgerEventRecord);
    expect(r.expiresAt.difference(r.requestedAt), kLedgerEventTtl);
    expect(r.rejectReasonCode, isNull);
  });

  group('⑪ 화면 한 벌', () {
    const List<SymbolOption> symbols = <SymbolOption>[
      SymbolOption(symbol: '148070', label: '국고채10년', sleeve: SleeveId.b),
    ];
    LedgerEventFormVm vm({
      List<String> accounts = const <String>['일반', '연금저축'],
      String? opened = '2026-12-01',
      List<StoredLedgerEvent> events = const <StoredLedgerEvent>[],
      DateTime? now,
    }) => ledgerEventFormVmOf(
      accounts: accounts,
      symbols: symbols,
      openedOn: opened == null ? null : TradeDate(opened),
      kr: _kr,
      nowUtc: now ?? _now,
      events: events,
    );

    test('종류 셋(분할 · 병합 없음) · 칸의 유무 · 계좌 글자 · 날짜 = 거래일만 최근부터 개시 날까지', () {
      final LedgerEventFormVm v = vm();
      expect(
        <LedgerEventKind>[
          for (final LedgerEventKindOption k in v.kinds) k.kind,
        ],
        <LedgerEventKind>[
          LedgerEventKind.withdrawal,
          LedgerEventKind.distribution,
          LedgerEventKind.taxWithheld,
        ],
      );
      expect(
        <(bool, bool)>[
          for (final LedgerEventKindOption k in v.kinds)
            (k.symbolLabel != null, k.taxLabel != null),
        ],
        <(bool, bool)>[(false, false), (true, true), (false, false)],
      );
      expect(v.accounts.map((AccountOption a) => a.label), <String>[
        '일반 계좌',
        '연금저축 계좌',
      ]);
      expect(v.dates.first.date, TradeDate('2026-12-23'));
      expect(v.dates.first.label, '12월 23일(수)');
      expect(v.dates.last.date, TradeDate('2026-12-01'));
      expect(v.dates, hasLength(17));
      for (final TradeDateOption o in v.dates) {
        expect(_kr.isSession(o.date), isTrue);
      }
      expect(v.blockedText, isNull);
      expect(v.recentEmptyLabel, LedgerEventTexts.recentEmpty);
      expect(v.asOf.label, '2026-12-23 기준');
    });

    test('개시가 오래됐으면 날짜는 60개까지', () {
      expect(
        vm(opened: '2026-01-02').dates,
        hasLength(kLedgerEventDateChoices),
      );
    });

    test('막힘 — 계좌 없음 · 개시 전 · 달력 밖 · 막히면 무효 버튼도 없다', () {
      expect(
        vm(accounts: const <String>[]).blockedText,
        LedgerEventTexts.blockedNoAccounts,
      );
      final LedgerEventFormVm closed = vm(
        opened: null,
        events: <StoredLedgerEvent>[_stored()],
      );
      expect(closed.blockedText, LedgerEventTexts.blockedNotOpened);
      expect(closed.dates, isEmpty);
      expect(closed.recent.single.voidLabel, isNull);
      expect(closed.recent.single.voidConfirmText, isNull);
      expect(
        vm(now: DateTime.utc(2035, 1, 2, 3)).blockedText,
        LedgerEventTexts.blockedNoDates,
      );
    });

    test('최근 기록 — 적은 차례 거꾸로 · 20줄까지 · 무효된 줄 = 상태 글자 · 버튼 없음', () {
      final LedgerEventFormVm v = vm(
        events: <StoredLedgerEvent>[
          _stored(id: 'LE-a', at: _now.subtract(const Duration(days: 2))),
          _stored(
            id: 'LE-b',
            kind: LedgerEventKind.distribution,
            symbol: '148070',
            amount: '12345',
            tax: '1901',
            reversed: true,
          ),
        ],
      );
      expect(v.recent.map((LedgerEventRow r) => r.eventId), <String>[
        'LE-b',
        'LE-a',
      ]);
      expect(v.recentEmptyLabel, isNull);
      final LedgerEventRow b = v.recent.first;
      expect(b.summaryText, '분배금 12,345원');
      expect(b.detailText, '2026-12-21 · 일반 계좌 · 국고채10년 · 떼인 세금 1,901원');
      expect(b.statusLabel, LedgerEventTexts.voided);
      expect(b.voidLabel, isNull);
      final LedgerEventRow a = v.recent.last;
      expect(a.summaryText, '출금 500,000원');
      expect(a.statusLabel, isNull);
      expect(a.voidLabel, LedgerEventTexts.voidAction);
      expect(a.voidConfirmText, startsWith('출금 500,000원 기록을 무효로'));
      expect(
        vm(
          events: <StoredLedgerEvent>[
            for (int i = 0; i < 25; i++) _stored(id: 'LE-$i'),
          ],
        ).recent,
        hasLength(kLedgerEventRecentLimit),
      );
    });
  });

  test('⑫ 원장 열(REAL) → 원 — 큰 정수도 정확히 · 종류 글자', () {
    final StoredLedgerEvent e = StoredLedgerEvent.fromColumns(
      eventId: 'LE-1',
      kind: 'WITHDRAWAL',
      effectiveDate: '2026-12-21',
      accountAlias: '일반',
      authoredAt: '2026-12-21T03:00:00.000Z',
      reversed: false,
      amountKrw: 2.35e21,
      taxWithheldKrw: 1901.0,
    );
    expect(e.amountKrw, _d('2350000000000000000000'));
    expect(e.taxWithheldKrw, _d('1901'));
    expect(e.authoredAtUtc.isUtc, isTrue);
    expect(
      <String>[
        for (final LedgerEventKind k in LedgerEventKind.values)
          ledgerEventKindLabel(k),
      ],
      <String>['출금', '분배금', '분할 · 병합', '원천징수'],
    );
  });
}
