// 🆕 미결 495 — `L-4` 표본 넷(`m6/ledger_event_*`) = 엔진이 실제로 내는 값(계약 v1.59 · 01 §67 · 설계 13 §8 R393).
//
// 🔵 잡는 것: 화면 시험이 읽는 표본과 엔진 글자 · 차례가 어긋나는 것(엔진 글자를 고치면 여기서 표본을 같이 고치라고 말한다).

import 'dart:convert';
import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';

/// 2026-12-23(수) 12:00 KST.
final DateTime _now = DateTime.utc(2026, 12, 23, 3);

const Map<String, String> _accounts = <String, String>{
  P0sStrategyIds.sleeveA: '일반',
  P0sStrategyIds.sleeveB: '연금저축',
  P0sStrategyIds.sleeveC: '일반',
  P0sStrategyIds.pot: '일반',
};

final List<StoredLedgerEvent> _events = <StoredLedgerEvent>[
  StoredLedgerEvent.fromColumns(
    eventId: 'LE-0000000000000003',
    kind: 'DISTRIBUTION',
    effectiveDate: '2026-12-22',
    accountAlias: '일반',
    authoredAt: '2026-12-22T08:00:00.000Z',
    reversed: false,
    symbol: '0085P0',
    amountKrw: 12345,
    taxWithheldKrw: 1901,
  ),
  StoredLedgerEvent.fromColumns(
    eventId: 'LE-0000000000000002',
    kind: 'WITHDRAWAL',
    effectiveDate: '2026-12-21',
    accountAlias: '일반',
    authoredAt: '2026-12-21T09:00:00.000Z',
    reversed: false,
    amountKrw: 500000,
  ),
  StoredLedgerEvent.fromColumns(
    eventId: 'LE-0000000000000001',
    kind: 'TAX_WITHHELD',
    effectiveDate: '2026-12-21',
    accountAlias: '연금저축',
    authoredAt: '2026-12-21T08:00:00.000Z',
    reversed: true,
    amountKrw: 308,
  ),
];

Map<String, dynamic> _form(
  List<StoredLedgerEvent> events, {
  String? opened = '2026-12-01',
}) => ledgerEventFormVmOf(
  accounts: selfReportAccountsOf(_accounts),
  symbols: selfReportSymbolsOf(
    P0sOpsConfig.of(
      P0sHumanInputs(aSymbol: '379810', accountByStrategy: _accounts),
    ),
  ),
  openedOn: opened == null ? null : TradeDate(opened),
  kr: frozenExchangeCalendar(Market.kr),
  nowUtc: _now,
  events: events,
).toJson();

const CommandContext _ctx = CommandContext(
  runMode: RunMode.live,
  operatingMode: OperatingMode.advisory,
  leaseEpoch: 7,
  deviceId: 'dev_operator_01',
);

LedgerEventSubmission _withdrawal({
  String amount = '500,000',
  String date = '2026-12-22',
}) => LedgerEventSubmission(
  kind: LedgerEventKind.withdrawal,
  effectiveDate: TradeDate(date),
  accountAlias: '일반',
  amountText: amount,
);

/// 접수증 한 줄(없는 칸은 표본에 싣지 않는다 — C-46 ⑧) — 운영 앱과 같은 차례(원문 → 판정 → 접수증).
CommandReceipt _receipt(
  int n,
  LedgerEventSubmission s, {
  List<StoredLedgerEvent> recent = const <StoredLedgerEvent>[],
  StoredLedgerEvent? target,
  bool broken = false,
  Decimal? estimated,
}) {
  final LedgerEventWireResult w = ledgerEventWireOf(
    s,
    accounts: selfReportAccountsOf(_accounts),
    context: _ctx,
    voidTarget: target,
  );
  final LedgerEventCommand c = LedgerEventCommand(
    commandId: 'cmd_20261223_000$n',
    nonce: 'n_4c1d7e90a2b$n',
    issuedByDeviceId: 'dev_operator_01',
    requestedAt: _now,
    record: w is LedgerEventWireReady ? w.wire : null,
  );
  if (w is LedgerEventWireRefused) {
    return c.receipt(
      state: CommandState.rejected,
      stateLabel: w.stateLabel,
      rejectCode: w.code,
    );
  }
  final LedgerEventOutcome o = judgeLedgerEvent(
    commandId: c.commandId,
    record: c.record!,
    facts: LedgerEventFacts(
      openedOn: TradeDate('2026-12-01'),
      recent: recent,
      integrityBroken: broken,
      estimatedCash: estimated,
      voidTarget: target,
      voidTargetCash: <LedgerEventCashRow>[
        if (target != null)
          LedgerEventCashRow(
            flowId: 'f1',
            kind: CashFlowKind.withdrawal,
            amount: -500000,
            tradeDate: target.effectiveDate,
            accountAlias: target.accountAlias,
          ),
      ],
    ),
    kr: frozenExchangeCalendar(Market.kr),
    nowUtc: _now,
  );
  final LedgerEventRejected? r = o is LedgerEventRejected ? o : null;
  return c.receipt(
    state: o.state,
    stateLabel: o.stateLabel,
    rejectCode: r?.code,
    retryCode: r?.retryCode,
    retryLabel: r?.retryLabel,
  );
}

List<Map<String, dynamic>> _receipts() {
  final StoredLedgerEvent original = _events[1];
  final StoredLedgerEvent twin = StoredLedgerEvent.fromColumns(
    eventId: 'LE-0000000000000004',
    kind: 'WITHDRAWAL',
    effectiveDate: '2026-12-22',
    accountAlias: '일반',
    authoredAt: '2026-12-23T01:00:00.000Z',
    reversed: false,
    amountKrw: 500000,
  );
  final LedgerEventSubmission voids = LedgerEventSubmission(
    kind: LedgerEventKind.withdrawal,
    voidsEventId: original.eventId,
  );
  return <Map<String, dynamic>>[
    for (final CommandReceipt r in <CommandReceipt>[
      _receipt(1, _withdrawal()),
      _receipt(2, _withdrawal(), estimated: Decimal.fromInt(1000)),
      _receipt(3, voids, target: original),
      _receipt(4, _withdrawal(amount: '')),
      _receipt(5, _withdrawal(date: '2026-12-20')),
      _receipt(6, _withdrawal(), recent: <StoredLedgerEvent>[twin]),
      _receipt(7, voids),
      _receipt(8, _withdrawal(), broken: true),
    ])
      <String, dynamic>{
        for (final MapEntry<String, dynamic> e in r.toJson().entries)
          if (e.value != null) e.key: e.value,
      },
  ];
}

Map<String, List<Map<String, dynamic>>> _built() =>
    <String, List<Map<String, dynamic>>>{
      'ledger_event_form': <Map<String, dynamic>>[_form(_events)],
      'ledger_event_form_empty': <Map<String, dynamic>>[
        _form(const <StoredLedgerEvent>[]),
      ],
      'ledger_event_form_blocked': <Map<String, dynamic>>[
        _form(_events, opened: null),
      ],
      'ledger_event_receipts_8': _receipts(),
    };

void main() {
  _built().forEach((String name, List<Map<String, dynamic>> rows) {
    test('표본 = 엔진 — m6/$name', () {
      final Map<String, Object?> env = jsonDecode(
        File('../domain_contracts/fixtures/m6/$name.json').readAsStringSync(),
      ) as Map<String, Object?>;
      expect(env['rows'], jsonDecode(jsonEncode(rows)));
    });
  });
}
