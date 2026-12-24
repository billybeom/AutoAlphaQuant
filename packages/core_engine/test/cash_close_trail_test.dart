// «이 입출금을 처음 담은 마감 평가는 어느 날인가»(R414 · 설계 01 §8 미결 234) — 순수 셈.
//
// 🔵 잡는 것: ① 등록 전 돈이 든 평가를 찾는다(지난 평가까지) ② 체결 대금은 설명된 현금이다 ③ «0 과 그 금액 가운데 가까운 쪽»(딱 절반 = 안 담음)
//    ④ 계좌 둘 — 한 날에 다 · 다른 날에 따로 · 하나만 ⑤ 이미 등록한 돈을 다음 입금의 것으로 잡지 않는다(상계) ⑥ 모르는 평가와 그 앞은 보지
//    않는다 ⑦ 출금 — 적은 날 · 뒤 평가 · 다음 거래일 · 모르면 적은 날 ⑧ 🆕 R416 지금 계좌 현금 = 마지막 평가 + 그 뒤 원장 변화 · 모르면 null
//    ⑨ 🆕 R416 이미 평가에 담긴 입금 몫.

import 'package:core_engine/core_engine.dart';
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';

const int _man = 10000;
const String _mon = '2027-01-25';
const String _tue = '2027-01-26';
const String _wed = '2027-01-27';
const String _thu = '2027-01-28';
const String _fri = '2027-01-29';
const String _next = '2027-02-01';

final ExchangeCalendar _kr = frozenExchangeCalendar(Market.kr);

Decimal _won(num man) => Decimal.fromInt((man * _man).round());

/// 평가 하나 — 현금 [man]만 원 · 그 구간 원장 현금 줄 [flow]만 원.
CashClose _c(
  String day,
  num man, {
  num flow = 0,
  List<SimExecution> fills = const <SimExecution>[],
  bool unknown = false,
}) => CashClose(
  tradeDate: TradeDate(day),
  cashKrw: (man * _man).toDouble(),
  ledger: SelfReportCashFacts(
    cashFlowSum: (flow * _man).toDouble(),
    executions: fills,
    unattributed: unknown,
  ),
);

/// 개시 2,000만 원(월)으로 시작하는 자취.
CashCloseTrail _trail(List<CashClose> rest) =>
    CashCloseTrail(<CashClose>[_c(_mon, 2000, flow: 2000), ...rest]);

List<String?> _held(CashCloseTrail t, List<num> man) => <String?>[
  for (final TradeDate? d in t.depositsHeldAt(<Decimal>[
    for (final num m in man) _won(m),
  ]))
    d?.yyyyMmDd,
];

String _out(CashCloseTrail t, String stated, num man) =>
    t.withdrawalDate(TradeDate(stated), _won(man), _kr).yyyyMmDd;

void main() {
  test('평가가 없으면 아는 것이 없다', () {
    final CashCloseTrail t = CashCloseTrail(const <CashClose>[]);
    expect(t.last, isNull);
    expect(_held(t, <num>[500]), <String?>[null]);
    expect(_out(t, _wed, 500), _wed);
  });

  group('🆕 R416(미결 540) 지금 계좌 현금', () {
    SelfReportCashFacts after({
      num flow = 0,
      List<SimExecution> fills = const <SimExecution>[],
      bool unknown = false,
    }) => SelfReportCashFacts(
      cashFlowSum: (flow * _man).toDouble(),
      executions: fills,
      unattributed: unknown,
    );
    const SimExecution buy = SimExecution(
      side: OrderSide.buy,
      quantity: 500,
      price: 10000,
      commission: 700,
      tax: 0,
    );
    (String, String)? now(CashCloseTrail t) => switch (t.cashNow) {
      (:final TradeDate asOf, :final Decimal krw) => (
        asOf.yyyyMmDd,
        krw.toString(),
      ),
      null => null,
    };

    test('마지막 평가의 현금 + 그 뒤 원장이 아는 변화 · 기준일 = 그 평가 날', () {
      final List<CashClose> closes = <CashClose>[
        _c(_mon, 2000, flow: 2000),
        _c(_tue, 2100),
      ];
      expect(now(CashCloseTrail(closes, after: after())), (_tue, '21000000'));
      expect(
        now(
          CashCloseTrail(
            closes,
            after: after(flow: 300, fills: const <SimExecution>[buy]),
          ),
        ),
        (_tue, '18999300'),
      );
    });

    test('평가 전 = 개시부터의 원장 합 · 기준일 = 개시 날', () {
      expect(
        now(
          CashCloseTrail(
            const <CashClose>[],
            opening: const TradeDate(_mon),
            after: after(flow: 2000),
          ),
        ),
        (_mon, '20000000'),
      );
    });

    test('🔴 모르면 null — 평가도 개시도 없음 · 셀 수 없는 줄 · 그 뒤를 안 읽음', () {
      expect(
        now(CashCloseTrail(const <CashClose>[], after: after(flow: 2000))),
        isNull,
      );
      final List<CashClose> closes = <CashClose>[_c(_mon, 2000, flow: 2000)];
      expect(now(CashCloseTrail(closes, after: after(unknown: true))), isNull);
      expect(now(CashCloseTrail(closes)), isNull);
      // 모르는 평가라도 그 평가의 현금은 증권사가 말한 값이다.
      expect(
        now(
          CashCloseTrail(<CashClose>[
            ...closes,
            _c(_tue, 1900, unknown: true),
          ], after: after()),
        ),
        (_tue, '19000000'),
      );
    });
  });

  group('🆕 R416(미결 540) 이미 평가에 담긴 입금 몫', () {
    String held(CashCloseTrail t, num man) => t.heldOf(_won(man)).toString();

    test('안 담음 = 0 · 다 담음 = 그 금액 · 잔 차이는 넘기지 않는다', () {
      expect(held(_trail(<CashClose>[_c(_tue, 2000)]), 500), '0');
      expect(held(_trail(<CashClose>[_c(_tue, 2500)]), 500), '5000000');
      expect(held(_trail(<CashClose>[_c(_tue, 2500.1)]), 500), '5000000');
      expect(held(_trail(<CashClose>[_c(_tue, 2499.9)]), 500), '4999000');
      // 안 적은 분배금은 입금이 아니다 · 등록해 둔 입금도 아니다.
      expect(held(_trail(<CashClose>[_c(_tue, 2003)]), 500), '0');
      expect(held(_trail(<CashClose>[_c(_tue, 2500, flow: 500)]), 500), '0');
    });

    test('나누어 들어온 돈 — 담긴 만큼만', () {
      // 290 은 화 · 210 은 아직.
      expect(held(_trail(<CashClose>[_c(_tue, 2290)]), 500), '2900000');
      // 290 은 화 · 210 은 수.
      expect(
        held(_trail(<CashClose>[_c(_tue, 2290), _c(_wed, 2500)]), 500),
        '5000000',
      );
    });

    test('빠진 돈 · 모르는 평가는 세지 않는다', () {
      expect(held(_trail(<CashClose>[_c(_tue, 1500)]), 500), '0');
      expect(
        held(
          _trail(<CashClose>[_c(_tue, 2500), _c(_wed, 2500, unknown: true)]),
          500,
        ),
        '0',
      );
    });
  });

  group('입금', () {
    test('등록 전 돈이 든 평가 날 — 마지막 평가 · 지난 평가 · 아직 안 담음', () {
      expect(_held(_trail(<CashClose>[_c(_tue, 2500)]), <num>[500]), <String?>[
        _tue,
      ]);
      expect(
        _held(
          _trail(<CashClose>[_c(_tue, 2500), _c(_wed, 2500), _c(_thu, 2500)]),
          <num>[500],
        ),
        <String?>[_tue],
      );
      expect(
        _held(_trail(<CashClose>[_c(_tue, 2000), _c(_wed, 2000)]), <num>[500]),
        <String?>[null],
      );
    });

    test('체결 대금 · 비용은 설명된 현금이다', () {
      const SimExecution buy = SimExecution(
        side: OrderSide.buy,
        quantity: 500,
        price: 10000,
        commission: 700,
        tax: 0,
      );
      // 500주 × 1만 원 + 700원이 나가고 500만 원이 들어와 현금은 거의 그대로다.
      final CashCloseTrail t = CashCloseTrail(<CashClose>[
        _c(_mon, 2000, flow: 2000),
        _c(_tue, 1999.93, fills: const <SimExecution>[buy]),
      ]);
      expect(_held(t, <num>[500]), <String?>[_tue]);
      expect(
        _held(
          CashCloseTrail(<CashClose>[
            _c(_mon, 2000, flow: 2000),
            _c(_tue, 1499.93, fills: const <SimExecution>[buy]),
          ]),
          <num>[500],
        ),
        <String?>[null],
      );
    });

    test('0 과 그 금액 가운데 가까운 쪽 — 딱 절반은 «안 담음»', () {
      expect(_held(_trail(<CashClose>[_c(_tue, 2250)]), <num>[500]), <String?>[
        null,
      ]);
      expect(
        _held(_trail(<CashClose>[_c(_tue, 2250.0001)]), <num>[500]),
        <String?>[_tue],
      );
      // 안 적은 분배금 3만 원은 500만 원 입금이 아니다.
      expect(_held(_trail(<CashClose>[_c(_tue, 2003)]), <num>[500]), <String?>[
        null,
      ]);
    });

    test('계좌 둘 — 한 날에 다 · 다른 날에 따로 · 하나만', () {
      expect(
        _held(_trail(<CashClose>[_c(_tue, 2500)]), <num>[210, 290]),
        <String?>[_tue, _tue],
      );
      expect(
        _held(_trail(<CashClose>[_c(_tue, 2210), _c(_wed, 2500)]), <num>[
          210,
          290,
        ]),
        <String?>[_tue, _wed],
      );
      expect(
        _held(_trail(<CashClose>[_c(_tue, 2290)]), <num>[210, 290]),
        <String?>[null, _tue],
      );
    });

    test('전부를 담은 평가가 있으면 더 가까운 날의 잔 차이에 작은 몫을 떼어 주지 않는다', () {
      // 화 = 100만 원 전부 · 수 = 안 적은 분배금 3만 원(작은 몫 5만 원에 가깝다).
      expect(
        _held(_trail(<CashClose>[_c(_tue, 2100), _c(_wed, 2103)]), <num>[
          95,
          5,
        ]),
        <String?>[_tue, _tue],
      );
    });

    test('🔴 이미 등록한 돈은 다음 입금의 것이 아니다 — 먼저 등록 · 늦게 등록 모두 상계', () {
      // 화에 등록(원장 +500) · 돈은 수에 왔다.
      expect(
        _held(
          _trail(<CashClose>[_c(_tue, 2000, flow: 500), _c(_wed, 2500)]),
          <num>[500],
        ),
        <String?>[null],
      );
      // 돈은 화에 왔고 원장에는 수로 적혔다(R414 앞의 실전 기록 꼴).
      expect(
        _held(
          _trail(<CashClose>[_c(_tue, 2500), _c(_wed, 2500, flow: 500)]),
          <num>[500],
        ),
        <String?>[null],
      );
      // 700 이 들어와 500 만 등록했다 — 남은 200 만 다음 등록의 것이다.
      final CashCloseTrail rest = _trail(<CashClose>[
        _c(_tue, 2700),
        _c(_wed, 2700, flow: 500),
      ]);
      expect(_held(rest, <num>[500]), <String?>[null]);
      expect(_held(rest, <num>[200]), <String?>[_tue]);
      // 화 · 수에 따로 온 돈에서 늦게 적힌 500 은 가까운 것(수)부터 지운다.
      expect(
        _held(
          _trail(<CashClose>[
            _c(_tue, 2500),
            _c(_wed, 3000),
            _c(_thu, 3000, flow: 500),
          ]),
          <num>[500],
        ),
        <String?>[_tue],
      );
    });

    test('밀린 같은 금액 둘을 차례로 등록하면 가까운 평가부터 하나씩 — 둘 다 제 날을 찾는다', () {
      // 화 · 목에 500 씩 왔고 둘 다 안 적었다.
      List<CashClose> closes({num thu = 0}) => <CashClose>[
        _c(_tue, 2500),
        _c(_wed, 2500),
        _c(_thu, 3000, flow: thu),
      ];
      expect(_held(_trail(closes()), <num>[500]), <String?>[_thu]);
      expect(_held(_trail(closes()), <num>[210, 290]), <String?>[_thu, _thu]);
      expect(_held(_trail(closes(thu: 500)), <num>[500]), <String?>[_tue]);
    });

    test('계좌마다 따로 찾을 때도 가까운 평가부터 · 한 번 찾은 몫은 더 앞에서 다시 찾지 않는다', () {
      // 연금 몫 100 만 화 · 목에 한 번씩 왔다(일반 몫 400 은 아직).
      expect(
        _held(
          _trail(<CashClose>[_c(_tue, 2100), _c(_wed, 2100), _c(_thu, 2200)]),
          <num>[100, 400],
        ),
        <String?>[_thu, null],
      );
    });

    test('🔴 모르는 평가와 그 앞은 보지 않는다', () {
      expect(
        _held(_trail(<CashClose>[_c(_tue, 2500, unknown: true)]), <num>[500]),
        <String?>[null],
      );
      expect(
        _held(
          _trail(<CashClose>[_c(_tue, 2500), _c(_wed, 2500, unknown: true)]),
          <num>[500],
        ),
        <String?>[null],
      );
      expect(
        _held(
          _trail(<CashClose>[_c(_tue, 1000, unknown: true), _c(_wed, 1500)]),
          <num>[500],
        ),
        <String?>[_wed],
      );
    });
  });

  group('출금', () {
    test('적은 날이 든 구간의 평가가 담았으면 적은 날 그대로(그날 평가가 없어도)', () {
      expect(_out(_trail(<CashClose>[_c(_tue, 1500)]), _tue, 500), _tue);
      expect(_out(_trail(<CashClose>[_c(_thu, 1500)]), _wed, 500), _wed);
    });

    test('더 뒤 평가가 처음 담았으면 그 평가 날', () {
      expect(
        _out(
          _trail(<CashClose>[_c(_tue, 2000), _c(_wed, 1500), _c(_thu, 1500)]),
          _tue,
          500,
        ),
        _wed,
      );
    });

    test('🔴 적은 날의 평가가 마지막인데 안 담았으면 다음 거래일(금 → 월)', () {
      expect(_out(_trail(<CashClose>[_c(_fri, 2000)]), _fri, 500), _next);
      // 딱 절반 = 안 담음.
      expect(_out(_trail(<CashClose>[_c(_fri, 1750)]), _fri, 500), _next);
      expect(_out(_trail(<CashClose>[_c(_fri, 1749)]), _fri, 500), _fri);
    });

    test('평가가 더 있는데 어디에도 안 보이면 적은 날 그대로 · 아직 평가 전이면 적은 날', () {
      expect(
        _out(_trail(<CashClose>[_c(_tue, 2000), _c(_wed, 2000)]), _tue, 500),
        _tue,
      );
      expect(_out(_trail(<CashClose>[_c(_tue, 2000)]), _wed, 500), _wed);
    });

    test('🔴 모르면 적은 날 그대로 — 뒤로 미루면 한도가 느슨해진다', () {
      expect(
        _out(_trail(<CashClose>[_c(_fri, 2000, unknown: true)]), _fri, 500),
        _fri,
      );
      expect(
        _out(
          _trail(<CashClose>[_c(_tue, 2000, unknown: true), _c(_wed, 1500)]),
          _tue,
          500,
        ),
        _tue,
      );
    });

    test('등록 안 한 입금에 가려지지 않는다(상계하지 않은 값)', () {
      expect(
        _out(
          _trail(<CashClose>[_c(_tue, 2500), _c(_wed, 2200), _c(_thu, 2200)]),
          _tue,
          300,
        ),
        _wed,
      );
    });
  });
}
