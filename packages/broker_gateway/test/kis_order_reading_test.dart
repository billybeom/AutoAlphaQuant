// R442 — 증권사 답의 꼴이 달라도 제 주문을 알아보고, 취소한 주문을 다시 내지 않는다(설계 13 §8 R442 · 리뷰 4차 A7 · E3).
//
// 🔵 관측점은 화면이 아니라 끝이다 — 체결 동기화(`runFillSync`)가 적은 상태와, 다음 거래일 이월(`carryOverOn`)이 다시 낼 수량.
// 🔵 행은 실험 7 의 실응답 행(`open_ccld_after_e7.json`)에서 물어볼 칸만 바꿔 만든다 — 파일은 그대로 둔다.

import 'dart:convert';
import 'dart:io';

import 'package:broker_gateway/broker_gateway.dart';
import 'package:core_engine/core_engine.dart';
import 'package:core_engine/testing.dart';
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

const TradeDate _day = TradeDate('2026-11-02');
const TradeDate _nextDay = TradeDate('2026-11-03');

/// 10:00 KST(장중) · 15:41 KST(일 마감 확인 가능).
final DateTime _intraday = DateTime.utc(2026, 11, 2, 1);
final DateTime _afterClose = DateTime.utc(2026, 11, 2, 6, 41);

/// 픽스처 본문 — 가림 자리표시를 숫자로(`kis_orders_test.dart` 와 같은 치환).
Map<String, Object?> _fixture(String name) => jsonDecode(
  File('test/fixtures/kis/orders/$name')
      .readAsStringSync()
      .replaceAllMapped(
        RegExp(r'<주문번호#(\d+)>'),
        (Match m) => m.group(1)!.padLeft(10, '0'),
      )
      .replaceAllMapped(
        RegExp(r'<지점#(\d+)>'),
        (Match m) => m.group(1)!.padLeft(5, '0'),
      ),
) as Map<String, Object?>;

List<Map<String, Object?>> _rowsOf(String name) =>
    (_fixture(name)['output1']! as List<Object?>).cast<Map<String, Object?>>();

/// 실응답의 원주문 행에서 물어볼 칸만 바꾼 행. [cell] = 취소 확인 수량 칸(null = 칸이 아예 없다).
Map<String, Object?> _order(
  String odno, {
  int qty = 10,
  int filled = 0,
  int left = 0,
  String? cell = '0',
  String rejected = '0',
  String original = '0000000000',
}) {
  final Map<String, Object?> row = <String, Object?>{
    ..._rowsOf('open_ccld_after_e7.json')[1],
    'ord_dt': '20261102',
    'odno': odno,
    'orgn_odno': original,
    'ord_qty': '$qty',
    'tot_ccld_qty': '$filled',
    'tot_ccld_amt': '${filled * 170000}',
    'rmn_qty': '$left',
    'rjct_qty': rejected,
    'cncl_cfrm_qty': cell,
  };
  if (cell == null) row.remove('cncl_cfrm_qty');
  return row;
}

/// 실응답의 «매수취소» 행에서 물어볼 칸만 바꾼 행 — [original] 을 가리킨다.
Map<String, Object?> _cancelOf(
  String original, {
  int qty = 10,
  String rejected = '0',
  String odno = '0000099999',
}) => <String, Object?>{
  ..._rowsOf('open_ccld_after_e7.json').first,
  'ord_dt': '20261102',
  'odno': odno,
  'orgn_odno': original,
  'ord_qty': '$qty',
  'rjct_qty': rejected,
};

http.Response _json(
  Object body, [
  Map<String, String> headers = const <String, String>{},
]) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  200,
  headers: <String, String>{
    'content-type': 'application/json; charset=utf-8',
    ...headers,
  },
);

/// 계좌 하나 — 주문을 내면 [acceptedOdno] 를 답하고, 조회하면 [pages] 를 차례로 답한다.
class _Account {
  _Account({
    this.acceptedOdno = '0000012345',
    List<Map<String, Object?>> rows = const <Map<String, Object?>>[],
  }) : pages = <List<Map<String, Object?>>>[rows] {
    broker = KisOrderBroker(
      KisRestClient(
        MockClient(_answer),
        KisCredentials(
          environment: KisEnvironment.mock,
          appKey: 'PSfakeAppKey0123456789abcdef',
          appSecret: 'fakeSecretValue${'Z' * 60}',
          accountNo: '50123456',
        ),
        environment: KisEnvironment.mock,
        gate: KisRateGate(Duration.zero, sleep: (Duration d) async {}),
      ),
      now: () => now,
    );
  }

  final String acceptedOdno;

  /// 브로커의 시계 — [sync] 가 장중 · 마감 뒤로 옮긴다.
  DateTime now = _intraday;
  List<List<Map<String, Object?>>> pages;
  late final KisOrderBroker broker;
  final FakeOrderLedger ledger = FakeOrderLedger();

  /// 보낸 주문 · 취소 본문.
  final List<Map<String, Object?>> posts = <Map<String, Object?>>[];

  Future<http.Response> _answer(http.Request r) async {
    if (r.url.path == '/oauth2/tokenP') {
      return _json(<String, Object>{
        'access_token': 'eyFAKE',
        'token_type': 'Bearer',
        'expires_in': 86400,
      });
    }
    if (r.method == 'POST') {
      posts.add(jsonDecode(r.body) as Map<String, Object?>);
      return _json(<String, Object>{
        'rt_cd': '0',
        'msg_cd': '40600000',
        'output': <String, String>{
          'KRX_FWDG_ORD_ORGNO': '00001',
          'ODNO': acceptedOdno,
          'ORD_TMD': '100000',
        },
      });
    }
    final String nk = r.url.queryParameters['CTX_AREA_NK100']!;
    final int page = nk.isEmpty ? 0 : int.parse(nk);
    final bool more = page + 1 < pages.length;
    return _json(
      <String, Object?>{
        'rt_cd': '0',
        'msg_cd': '20310000',
        'output1': pages[page],
        'ctx_area_fk100': '',
        'ctx_area_nk100': more ? '${page + 1}' : '',
      },
      <String, String>{'tr_cont': more ? 'M' : 'D'},
    );
  }

  /// 10주 매수를 내고 접수된 번호를 장부에 적는다. [ledgerNo] = 앞 판이 적어 둔 번호(주면 주문을 보내지 않는다).
  Future<String> buy({String? ledgerNo}) async {
    final IntentRow row = IntentRow.fromDraft(
      OrderIntentDraft(
        executionDate: _day,
        account: 'pension',
        strategyId: P0sStrategyIds.sleeveB,
        symbol: '133690',
        side: OrderSide.buy,
        quantity: 10,
        orderType: OrderTypes.limit,
        limitPrice: Decimal.fromInt(170000),
        sizingPrice: Decimal.fromInt(170000),
        logicalDecisionId: 'B-SMA-2026-10-30',
        decisionId: 'B-SMA-2026-10-30@2026-11-02',
        instrument: InstrumentKind.etf,
      ),
      status: IntentStatus.reserved,
      configHash: 'cfg-test',
      execPolicy: ExecPolicy.execute,
      operatingMode: OperatingMode.autoTrade,
    );
    await ledger.insertIntent(row);
    await ledger.markSubmitting(row.intentId);
    String? no = ledgerNo;
    if (no == null) {
      final BrokerSubmitResult res = await broker.submit(
        BrokerOrderRequest(
          symbol: row.symbol,
          side: row.side,
          quantity: row.quantity,
          orderType: row.orderType,
          limitPrice: row.limitPrice,
        ),
      );
      final BrokerAccepted a = res as BrokerAccepted;
      no = brokerOrderNoOf(a.orderDate, a.odno);
    }
    await ledger.markSubmitted(row.intentId, no);
    return no;
  }

  Future<FillSyncReport> sync({bool dayEnd = true}) {
    now = dayEnd ? _afterClose : _intraday;
    return runFillSync(
      ledger: ledger,
      brokers: <String, OrderBroker>{'pension': broker},
      tradeDate: _day,
      nowUtc: now,
      dayEnd: dayEnd,
      costs: const FillCostRates(commissionRate: 0, sellTaxRate: 0),
    );
  }

  /// 장부의 주문 상태.
  IntentStatus get status => ledger.records.values.single.status;

  /// 장부의 보유 수량.
  int get held => ledger.positions.values.fold(0, (int a, int b) => a + b);

  /// 다음 거래일에 다시 낼 수량.
  Future<int> reordered() async {
    final CarryPlan plan = await carryOverOn(
      ledger,
      today: _nextDay,
      kr: frozenExchangeCalendar(Market.kr),
    );
    int sum = 0;
    for (final OrderTarget t in plan.targets) {
      sum += (t.sizing as ShareSizing).shares;
    }
    return sum;
  }
}

void main() {
  group('주문번호 — 앞자리 0 이 접수와 조회에서 달라도 제 주문을 찾는다(A7)', () {
    for (final (String accepted, String looked) in <(String, String)>[
      ('0000012345', '12345'),
      ('12345', '0000012345'),
      ('000000012345', '0000012345'),
      ('12345', '12345'),
    ]) {
      test('접수 $accepted · 조회 $looked — 산 것을 장부에 잇는다', () async {
        final _Account a = _Account(
          acceptedOdno: accepted,
          rows: <Map<String, Object?>>[_order(looked, filled: 10)],
        );
        await a.buy();
        await a.sync();
        expect(a.status, IntentStatus.filled);
        expect(a.held, 10);
        expect(await a.reordered(), 0);
      });

      test('접수 $accepted · 조회 $looked — 취소를 보낸다', () async {
        final _Account a = _Account(
          acceptedOdno: accepted,
          rows: <Map<String, Object?>>[
            _order('77', left: 10),
            _order(looked, left: 10),
          ],
        );
        final String no = await a.buy();
        expect(await a.broker.cancel(no), isA<BrokerAccepted>());
        // 보내는 번호 = 조회 행에 적혀 온 글자 그대로(KIS 예제 «일별주문체결조회 output 의 odno 값 입력»).
        expect(a.posts.last['ORGN_ODNO'], looked);
      });
    }

    test('앞 판이 장부에 적은 번호 — 조회 꼴이 달라도 이어지고, 어느 꼴이든 취소를 보낸다', () async {
      for (final String looked in <String>['0000012345', '12345']) {
        final _Account a = _Account(
          rows: <Map<String, Object?>>[_order(looked, filled: 10)],
        );
        await a.buy(ledgerNo: '2026-11-02:0000012345');
        await a.sync();
        expect(a.status, IntentStatus.filled, reason: '조회 $looked');
        // 취소는 남은 수량이 있는 주문에만 보낸다(미결 622) — 같은 번호의 아직 안 끝난 주문으로 본다.
        final _Account open = _Account(
          rows: <Map<String, Object?>>[_order(looked, left: 10)],
        );
        for (final String old in <String>['0000012345', '12345']) {
          expect(
            await open.broker.cancel('2026-11-02:$old'),
            isA<BrokerAccepted>(),
            reason: '장부 $old · 조회 $looked',
          );
          expect(open.posts.last['ORGN_ODNO'], looked);
        }
      }
    });

    test('10자리 번호는 한 글자도 바꾸지 않는다 · 숫자가 아닌 번호와 0 뿐인 번호는 건드리지 않는다', () {
      for (final String no in <String>[
        '0000012345',
        '0000000001',
        '9999999999',
        '123456789012',
        'SIM0000001',
        '00A0012345',
        'A12345',
        '00A12',
        '12A45',
        '-000012345',
        '0000000000',
        '0',
        '',
      ]) {
        expect(kisOdno(no), no);
      }
    });

    test('서로 다른 두 주문이 같은 번호가 되지 않는다', () {
      final Set<String> raw = <String>{
        for (final int n in <int>[
          for (int i = 1; i <= 2000; i++) i,
          for (int p = 1; p <= 1000000000000; p *= 10) ...<int>[
            p,
            p * 9,
            p + 1,
          ],
        ])
          '$n',
      };
      expect(raw.map(kisOdno).toSet(), hasLength(raw.length));
      // 0 을 더 붙인 것은 같은 번호다.
      for (final String no in raw) {
        expect(kisOdno('000$no'), kisOdno(no));
      }
    });
  });

  group('취소 확인 수량 — 칸이 비거나 0 이어도 취소한 주문을 다시 내지 않는다(E3)', () {
    const String no = '0000012345';

    for (final String? cell in <String?>[null, '', ' ', 'abc', '-1', '0']) {
      final String name = cell == null ? '칸 없음' : '«$cell»';

      test('$name + 취소 행 — 취소로 적고 다음 날 다시 내지 않는다', () async {
        final _Account a = _Account(
          rows: <Map<String, Object?>>[
            _cancelOf(no),
            _order(no, cell: cell),
          ],
        );
        await a.buy();
        await a.sync();
        expect(a.status, IntentStatus.cancelled);
        expect(await a.reordered(), 0);
      });

      test('$name + 취소 행 · 4주 체결 뒤 나머지 취소 — 체결 4 · 취소 6', () async {
        // 취소 행의 수량이 남은 몫 · 처음 주문 수량 · 0(전량 취소를 «0»으로 보낸 그대로) 어느 것이어도 같다.
        for (final int qty in <int>[6, 10, 0]) {
          final _Account a = _Account(
            rows: <Map<String, Object?>>[
              _cancelOf(no, qty: qty),
              _order(no, filled: 4, cell: cell),
            ],
          );
          final String ledgerNo = await a.buy();
          await a.sync();
          expect(a.status, IntentStatus.cancelled, reason: '취소 행 $qty');
          expect(a.held, 4);
          expect(a.ledger.cancelConfirmed[ledgerNo], 6);
          expect(await a.reordered(), 0);
        }
      });

      test(
        '$name + 취소 행인데 원주문의 잔여가 아직 10 — 장중에는 열어 두고, 마감 뒤 다시 내지 않는다',
        () async {
          final _Account a = _Account(
            rows: <Map<String, Object?>>[
              _cancelOf(no),
              _order(no, left: 10, cell: cell),
            ],
          );
          await a.buy();
          await a.sync(dayEnd: false);
          expect(a.status, IntentStatus.submitted);
          await a.sync();
          expect(await a.reordered(), 0);
        },
      );

      test('$name + 취소 행이 거절됨 — 취소되지 않은 것이니 못 산 몫을 다시 낸다', () async {
        final _Account a = _Account(
          rows: <Map<String, Object?>>[
            _cancelOf(no, rejected: '10'),
            _order(no, left: 10, cell: cell),
          ],
        );
        await a.buy();
        await a.sync();
        expect(a.status, IntentStatus.expired);
        expect(await a.reordered(), 10);
      });

      test('$name + 취소 행 없음 · 잔여 10 — 그날 못 산 몫이라 다시 낸다', () async {
        final _Account a = _Account(
          rows: <Map<String, Object?>>[_order(no, left: 10, cell: cell)],
        );
        await a.buy();
        await a.sync();
        expect(a.status, IntentStatus.expired);
        expect(await a.reordered(), 10);
      });

      test('$name + 거래소가 주문을 거절함 — 취소가 아니라 못 산 몫이다', () async {
        final _Account a = _Account(
          rows: <Map<String, Object?>>[_order(no, rejected: '10', cell: cell)],
        );
        await a.buy();
        await a.sync();
        expect(a.status, IntentStatus.expired);
        expect(await a.reordered(), 10);
      });
    }

    test('취소 행도 없고 잔여 0 인데 덜 체결 — 칸을 못 읽으면 «모름»이라 다시 내지 않고, «0»이라 적혀 왔으면 지금처럼 다시 낸다', () async {
      for (final (String? cell, IntentStatus status, int again)
          in <(String?, IntentStatus, int)>[
            (null, IntentStatus.cancelled, 0),
            ('', IntentStatus.cancelled, 0),
            ('abc', IntentStatus.cancelled, 0),
            ('-1', IntentStatus.cancelled, 0),
            ('0', IntentStatus.expired, 6),
          ]) {
        final _Account a = _Account(
          rows: <Map<String, Object?>>[_order(no, filled: 4, cell: cell)],
        );
        await a.buy();
        await a.sync();
        expect(a.status, status, reason: '칸 $cell');
        expect(a.held, 4);
        expect(await a.reordered(), again, reason: '칸 $cell');
      }
    });

    test('주문 행과 취소 행의 번호가 짧은 꼴이어도 잇는다', () async {
      for (final (String order, String original) in <(String, String)>[
        ('12345', '12345'),
        ('12345', no),
        (no, '12345'),
      ]) {
        final _Account a = _Account(
          rows: <Map<String, Object?>>[_cancelOf(original), _order(order)],
        );
        await a.buy();
        await a.sync();
        expect(a.status, IntentStatus.cancelled, reason: '$order · $original');
        expect(await a.reordered(), 0, reason: '$order · $original');
      }
      final DailyFillRow row = parseKisFillRow(_cancelOf('12345')).row;
      expect(row.originalOdno, no);
      expect(row.isCancelRow, isTrue);
    });

    test('거절된 취소만 있으면 취소 행이 없는 것과 같다', () async {
      // 수량 0(전량) 취소가 거절됨 — 못 산 10주는 다시 낸다.
      final _Account refused = _Account(
        rows: <Map<String, Object?>>[
          _cancelOf(no, qty: 0, rejected: '10'),
          _order(no, left: 10, cell: ''),
        ],
      );
      await refused.buy();
      await refused.sync();
      expect(await refused.reordered(), 10);
      // 잔여 0 인데 칸을 못 읽음 — «모름»이라 다시 내지 않는다.
      final _Account unknown = _Account(
        rows: <Map<String, Object?>>[
          _cancelOf(no, rejected: '10'),
          _order(no, filled: 4, cell: ''),
        ],
      );
      await unknown.buy();
      await unknown.sync();
      expect(await unknown.reordered(), 0);
    });

    test('취소 행이 가리키는 번호의 앞자리 0 이 다르거나 다음 쪽에 있어도 잇는다', () async {
      final _Account a = _Account()
        ..pages = <List<Map<String, Object?>>>[
          <Map<String, Object?>>[_order(no)],
          <Map<String, Object?>>[_cancelOf('12345')],
        ];
      await a.buy();
      await a.sync();
      expect(a.status, IntentStatus.cancelled);
      expect(await a.reordered(), 0);
    });

    test('거절된 취소 뒤 다시 취소한 주문 — 받아들여진 쪽을 센다', () async {
      final _Account a = _Account(
        rows: <Map<String, Object?>>[
          _cancelOf(no, odno: '0000099998'),
          _cancelOf(no, rejected: '10', odno: '0000099997'),
          _order(no),
        ],
      );
      await a.buy();
      await a.sync();
      expect(a.status, IntentStatus.cancelled);
      expect(await a.reordered(), 0);
    });

    test('장중에는 추측으로 닫지 않는다 — 취소가 접수만 된 때일 수 있고, 그 뒤 체결되면 산 것으로 적는다', () async {
      for (final String? cell in <String?>[null, '', 'abc', '-1', '0']) {
        for (final (int filled, List<Map<String, Object?>> cancels)
            in <(int, List<Map<String, Object?>>)>[
              (0, <Map<String, Object?>>[_cancelOf(no)]),
              (4, <Map<String, Object?>>[_cancelOf(no, qty: 6)]),
              (0, const <Map<String, Object?>>[]),
              (4, const <Map<String, Object?>>[]),
            ]) {
          final String why = '칸 $cell · 체결 $filled · 취소 행 ${cancels.length}';
          final _Account a = _Account(
            rows: <Map<String, Object?>>[
              ...cancels,
              _order(no, filled: filled, cell: cell),
            ],
          );
          await a.buy();
          await a.sync(dayEnd: false);
          expect(
            a.status,
            filled == 0 ? IntentStatus.submitted : IntentStatus.partial,
            reason: why,
          );
          a.pages = <List<Map<String, Object?>>>[
            <Map<String, Object?>>[
              ...cancels,
              _order(no, filled: 10, cell: cell),
            ],
          ];
          await a.sync();
          expect(a.status, IntentStatus.filled, reason: why);
          expect(a.held, 10, reason: why);
        }
      }
    });

    test('장중이라도 취소 확인 수량이 적혀 왔으면 바로 취소로 적는다', () async {
      final _Account a = _Account(
        rows: <Map<String, Object?>>[
          _cancelOf(no),
          _order(no, cell: '10'),
        ],
      );
      await a.buy();
      await a.sync(dayEnd: false);
      expect(a.status, IntentStatus.cancelled);
    });

    test('추측은 일 마감 확인 시각(15:40)부터다 — 지난 날의 주문을 늦게 마감해도 같다', () async {
      final _Account a = _Account(
        rows: <Map<String, Object?>>[
          _cancelOf(no),
          _order(no, cell: ''),
        ],
      );
      for (final (DateTime at, int cancelled) in <(DateTime, int)>[
        (DateTime.utc(2026, 11, 1, 23), 0), // 08:00 KST
        (DateTime.utc(2026, 11, 2, 6, 39, 59), 0),
        (DateTime.utc(2026, 11, 2, 6, 40), 10),
        (DateTime.utc(2026, 11, 2, 22), 10), // 다음 날 07:00 KST
        (DateTime.utc(2026, 11, 9, 1), 10),
      ]) {
        a.now = at;
        final DailyFillRow row = (await a.broker.dailyFills(_day)).last;
        expect(row.cancelConfirmedQty, cancelled, reason: '$at');
      }
    });

    test('나눠서 취소한 주문 — 취소된 몫만 빼고 다시 낸다', () async {
      for (final (String name, List<Map<String, Object?>> cancels, int again)
          in <(String, List<Map<String, Object?>>, int)>[
            (
              '3주 · 4주 취소',
              <Map<String, Object?>>[
                _cancelOf(no, qty: 3, odno: '0000099998'),
                _cancelOf(no, qty: 4),
              ],
              3,
            ),
            (
              '10주 취소 가운데 4주는 거절',
              <Map<String, Object?>>[_cancelOf(no, rejected: '4')],
              4,
            ),
            (
              '3주 취소 뒤 전량(0) 취소',
              <Map<String, Object?>>[
                _cancelOf(no, qty: 0, odno: '0000099998'),
                _cancelOf(no, qty: 3),
              ],
              0,
            ),
          ]) {
        final _Account a = _Account(
          rows: <Map<String, Object?>>[
            ...cancels,
            _order(no, left: 10, cell: ''),
          ],
        );
        await a.buy();
        await a.sync();
        expect(await a.reordered(), again, reason: name);
      }
    });

    test('취소 행 자신의 취소 확인 수량은 셈하지 않는다', () {
      final KisFillRow row = parseKisFillRows(<Map<String, Object?>>[
        <String, Object?>{..._cancelOf(no), 'cncl_cfrm_qty': ''},
      ], dayOver: true).single;
      expect(row.row.isCancelRow, isTrue);
      expect(row.row.cancelConfirmedQty, 0);
    });

    test('다른 주문의 취소 행 · 취소가 아닌 행의 orgn_odno 는 이 주문과 상관없다', () async {
      final _Account a = _Account(
        rows: <Map<String, Object?>>[
          _cancelOf('0000055555'),
          _order('0000066666', original: no, left: 10),
          _order(no, left: 10),
        ],
      );
      await a.buy();
      await a.sync();
      expect(a.status, IntentStatus.expired);
      expect(await a.reordered(), 10);
    });

    test('취소 확인 수량이 적혀 왔으면 그 값이다 — 취소 행의 수량으로 바꾸지 않는다', () async {
      final _Account a = _Account(
        rows: <Map<String, Object?>>[
          _cancelOf(no),
          _order(no, left: 7, cell: '3'),
        ],
      );
      await a.buy();
      await a.sync();
      expect(await a.reordered(), 7);
    });

    test('전량 체결된 주문에 늦게 온 취소 행 — 체결이다', () async {
      final _Account a = _Account(
        rows: <Map<String, Object?>>[
          _cancelOf(no),
          _order(no, filled: 10, cell: ''),
        ],
      );
      final String ledgerNo = await a.buy();
      await a.sync();
      expect(a.status, IntentStatus.filled);
      expect(a.ledger.cancelConfirmed[ledgerNo], 0);
    });
  });

  group('정상 답 — 모의에서 잰 꼴은 한 글자도 다르게 읽지 않는다', () {
    /// 고치기 전(판 691)의 읽기 — 칸을 그대로 옮긴다.
    List<Object?> before(Map<String, Object?> r) => <Object?>[
      r['ord_dt'],
      r['odno'],
      r['cncl_yn'] == 'Y',
      r['orgn_odno'],
      r['pdno'],
      r['sll_buy_dvsn_cd'],
      int.parse(r['ord_qty']! as String),
      Decimal.parse(r['ord_unpr']! as String),
      r['ord_tmd'],
      int.parse(r['tot_ccld_qty']! as String),
      Decimal.parse(r['tot_ccld_amt']! as String),
      int.parse(r['rmn_qty']! as String),
      int.parse(r['cncl_cfrm_qty']! as String),
      r['ord_gno_brno'],
    ];
    List<Object?> now(KisFillRow k) => <Object?>[
      kisYmd(k.row.orderDate),
      k.row.odno,
      k.row.isCancelRow,
      k.row.originalOdno,
      k.row.symbol,
      k.row.side == OrderSide.sell ? '01' : '02',
      k.row.orderQty,
      k.row.orderPrice,
      k.row.orderTime,
      k.row.cumFilledQty,
      k.row.cumFilledAmount,
      k.row.remainingQty,
      k.row.cancelConfirmedQty,
      k.branch,
    ];

    for (final String name in <String>[
      'open_ccld_after_e7.json',
      'open_ccld_E8q.json',
      'open_ccld_e2_filled_only.json',
      'post_ccld_E8q2.json',
      'post_ccld_post_keep.json',
      'next_ccld_next_prevday.json',
      'next_ccld_next_today.json',
    ]) {
      test(name, () async {
        final List<Map<String, Object?>> raw = _rowsOf(name);
        expect(raw, isNotEmpty);
        final _Account a = _Account(rows: raw);
        for (final DateTime at in <DateTime>[_intraday, _afterClose]) {
          a.now = at;
          final List<KisFillRow> rows = await a.broker.fillRows(_day);
          expect(rows.map(now), raw.map(before), reason: '$at');
        }
      });
    }
  });
}
