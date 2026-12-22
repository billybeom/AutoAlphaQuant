// 🆕 R342 — SAF-309 POT 절세계좌 게이트 두 자리(설계 13 §8 R342 · 01 §8 미결 304 · SPEC 04 §1 Level 3).
//
// 🔵 잡는 것: ① 진리표 16행을 두 자리에서 — 기동(`modeStartupGate`) · 주문 직전(`runOrderBatch` → 순서기 3.5)
//    ② 거부 = 기동 거부가 아니라 주문 배치 hold(🆕 R378 화면 hold 칸 = 계약 코드 하나) ③ L1 앞 · 거부 글자 = 코드 그대로 ④ POT 아닌 주문 영향 0
//    ⑤ 계좌 = 그 주문이 나갈 계좌 ⑥ 🔴 우회 길 0(소스 훑기 — 브로커 제출 · 순서기를 부르는 곳).

import 'dart:convert';
import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:core_engine/testing.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';

const Map<String, TaxAccountType> _account = <String, TaxAccountType>{
  '연금저축': TaxAccountType.pensionSavings,
  'ISA': TaxAccountType.isa,
  '일반': TaxAccountType.taxable,
  '미확인': TaxAccountType.unverified,
};

/// 진리표 모드 → 앱 실행 모드(R342 G2 — `DRY_RUN` = 모의 둘).
const Map<String, List<RunMode>> _modes = <String, List<RunMode>>{
  'LIVE': <RunMode>[RunMode.live],
  'DRY_RUN': <RunMode>[RunMode.simInternal, RunMode.simBroker],
};

const Map<Saf309Decision, String> _wire = <Saf309Decision, String>{
  Saf309Decision.allow: 'ALLOW',
  Saf309Decision.deny: 'DENY',
  Saf309Decision.warnAllow: 'WARN_ALLOW',
};

/// 받침 계좌 `isa` 의 유형을 [t] 로 등록한 목록.
Map<String, TaxAccountType> _isaAs(TaxAccountType t) =>
    <String, TaxAccountType>{'isa': t};

ModeStartupGate _boot(
  RunMode mode, {
  String? alias = 'isa',
  Map<String, TaxAccountType>? types,
  int? approved = 1,
}) => modeStartupGate(
  runMode: mode,
  operatingMode: OperatingMode.autoTrade,
  execPolicy: ExecPolicy.execute,
  handoverSessionValid: false,
  approved: approved,
  credentialEnvironmentOk: true,
  liveKeysVerified: true,
  potAlias: alias,
  accountTypes: types ?? _isaAs(TaxAccountType.isa),
);

OrderIntentDraft _pot({
  OrderSide side = OrderSide.buy,
  String account = 'isa',
}) => draftOf(
  strategyId: P0sStrategyIds.pot,
  account: account,
  side: side,
  logical: 'POT-SMA-2026-10-30',
);

Future<BatchOutcome> _batch(
  List<OrderIntentDraft> drafts, {
  required FakeOrderBroker broker,
  required PotAccountGate gate,
  FakeOrderLedger? ledger,
  bool equityKnown = true,
}) => runOrderBatch(
  drafts,
  brokers: <String, OrderBroker>{
    for (final OrderIntentDraft d in drafts) d.account: broker,
  },
  ledger: ledger ?? ledgerOf(),
  limitStateFor: (OrderIntentDraft d) async =>
      portfolioOk(equityKnown: equityKnown),
  limitConfig: kLimitConfig,
  buyCostRate: 0,
  execPolicy: ExecPolicy.execute,
  operatingMode: OperatingMode.autoTrade,
  configHash: 'cfg-test',
  lease: FakeLeaseGate(),
  potGate: gate,
);

void main() {
  final Map<String, Object?> vector = jsonDecode(
    File('test/vectors/saf309_vector.json').readAsStringSync(),
  ) as Map<String, Object?>;
  final List<Map<String, Object?>> rows = <Map<String, Object?>>[
    for (final String key in <String>['truth_table_core', 'truth_table_ext'])
      for (final Object? r in vector[key]! as List<Object?>)
        r! as Map<String, Object?>,
  ];

  test('진리표 = 16행(두 자리 시험이 빠짐없이 돈다)', () => expect(rows, hasLength(16)));

  // 진리표의 조회 행은 실전뿐이다 — 모의도 «꺼짐 = 대상 아님»(경고 0).
  for (final RunMode mode in RunMode.values) {
    for (final TaxAccountType type in TaxAccountType.values) {
      test('① 기동 · POT 꺼짐 = 대상 아님 · ${type.name} · ${mode.wire}', () {
        final Saf309Verdict v = PotAccountGate(
          runMode: mode,
          accountTypes: _isaAs(type),
        ).startup(potAlias: 'isa', potEnabled: false);
        expect(v.decision, Saf309Decision.allow);
        expect(v.code, Saf309Codes.naQueryNotAnOrder);
        expect(orderHoldOf(v), isNull);
      });
    }
  }

  for (final Map<String, Object?> r in rows) {
    final String name =
        '${r['case']} — ${r['account_type']} · ${r['order']} · ${r['mode']}';
    final Map<String, TaxAccountType> types = _isaAs(
      _account[r['account_type']]!,
    );
    final String expected = r['expected']! as String;
    final String code = r['reason_code']! as String;
    final bool query = r['order'] == 'POT_QUERY';

    for (final RunMode mode in _modes[r['mode']]!) {
      test('🔴 ① 기동 · $name · ${mode.wire}', () {
        // 조회 행 = 주문을 내지 않는 기동(POT 꺼짐) — 게이트 대상 아님.
        final Saf309Verdict v = query
            ? PotAccountGate(
                runMode: mode,
                accountTypes: types,
              ).startup(potAlias: 'isa', potEnabled: false)
            : _boot(mode, types: types).pot;
        expect((_wire[v.decision], v.code), (expected, code));
        expect(orderHoldOf(v), expected == 'DENY' ? code : isNull);
      });

      if (query) continue; // ② 조회 = 대사 잡(trading_runtime `kr_order_jobs_test`)
      test('🔴 ② 주문 직전 · $name · ${mode.wire}', () async {
        final FakeOrderBroker broker = FakeOrderBroker();
        final FakeOrderLedger ledger = ledgerOf();
        final BatchOutcome o = await _batch(
          <OrderIntentDraft>[
            _pot(
              side: r['order'] == 'POT_SELL' ? OrderSide.sell : OrderSide.buy,
            ),
          ],
          broker: broker,
          ledger: ledger,
          gate: PotAccountGate(runMode: mode, accountTypes: types),
        );
        final ExecutionOutcome one = o.outcomes.single;
        if (expected == 'DENY') {
          expect(one.status, ExecutionStatus.rejected);
          expect(one.message, code);
          expect(o.alertCodes, <String>{AlertCodes.orderRejected});
          expect(broker.submitCount, 0);
          expect(
            ledger.records.values.single.row.status,
            IntentStatus.rejected,
          );
          expect(o.warnings, isEmpty);
        } else {
          expect(one.status, ExecutionStatus.submitted);
          expect(broker.submitCount, 1);
          expect(o.alertCodes, isEmpty);
          expect(
            o.warnings,
            expected == 'WARN_ALLOW' ? <String>{code} : isEmpty,
          );
        }
      });
    }
  }

  group('① 실전 기동 관문', () {
    test('정상 설정(POT = isa · ISA) = 기동 · hold 0', () {
      final ModeStartupGate g = _boot(RunMode.live);
      expect(g.start, isTrue);
      expect(g.triggered, isEmpty);
      expect(g.holds, isEmpty);
      expect(g.orderHold, isNull);
      expect(g.pot.code, Saf309Codes.okTaxAdvantaged);
    });

    test('🔴 거부 = 주문 배치 hold — 기동은 한다(대사 · 판정 잡) · 🆕 R378 화면 hold 칸 = 계약 코드(SAF309 글자 0)', () {
      final ModeStartupGate g = _boot(
        RunMode.live,
        types: _isaAs(TaxAccountType.taxable),
      );
      expect(g.start, isTrue);
      expect(g.triggered, isEmpty);
      expect(g.holds, <String>{SafetyHoldCodes.potAccountUnconfirmed});
      expect(g.orderHold, Saf309Codes.denyTaxableAccount);
    });

    test('🔴 모름 = 막는다 — 별칭 못 읽음 · 목록에 없는 별칭 · 빈 목록', () {
      for (final ModeStartupGate g in <ModeStartupGate>[
        _boot(RunMode.live, alias: null),
        _boot(RunMode.live, alias: 'isa-2'),
        _boot(RunMode.live, types: const <String, TaxAccountType>{}),
      ]) {
        expect(g.start, isTrue);
        expect(g.orderHold, Saf309Codes.denyUnverifiedFailClosed);
        expect(g.holds, <String>{SafetyHoldCodes.potAccountUnconfirmed});
      }
    });

    test('🔴 별칭이 과세 계좌로 바뀐 판 = 막힘(목록은 그대로)', () {
      expect(
        _boot(
          RunMode.live,
          alias: 'general',
          types: kPotGateOk.accountTypes,
        ).orderHold,
        Saf309Codes.denyTaxableAccount,
      );
    });

    test('다른 거부(SAF-405)와 섞이지 않는다', () {
      final ModeStartupGate g = _boot(
        RunMode.live,
        approved: 0,
        types: const <String, TaxAccountType>{},
      );
      expect(g.triggered, <String>[kSaf405]);
      expect(g.orderHold, Saf309Codes.denyUnverifiedFailClosed);
    });
  });

  group('② POT 주문 직전', () {
    test('🔴 자리 = 전략 등록 뒤 · L1 앞 — 한도를 못 재도 거부 사유 = SAF-309 코드', () async {
      final FakeOrderBroker broker = FakeOrderBroker();
      final List<String> steps = <String>[];
      final ExecutionOutcome o = await executeIntent(
        _pot(),
        portfolioOk(equityKnown: false),
        ctxOf(
          ledgerOf(),
          broker,
          potGate: const PotAccountGate(
            runMode: RunMode.live,
            accountTypes: <String, TaxAccountType>{},
          ),
        ),
        steps: steps,
      );
      expect(o.message, Saf309Codes.denyUnverifiedFailClosed);
      expect(o.alertCode, AlertCodes.orderRejected);
      expect(steps.last, '3.5');
      expect(steps, containsAllInOrder(<String>['3', '3.5']));
      expect(broker.submitCount, 0);
    });

    test('🔴 POT 아닌 주문 = 영향 0 — 목록이 비어도(실전) 그대로 나간다 · 3.5 를 밟지 않는다', () async {
      const PotAccountGate none = PotAccountGate(
        runMode: RunMode.live,
        accountTypes: <String, TaxAccountType>{},
      );
      for (final OrderSide side in OrderSide.values) {
        for (final String s in <String>[
          P0sStrategyIds.sleeveA,
          P0sStrategyIds.sleeveB,
          P0sStrategyIds.sleeveC,
          'satellite_kr',
        ]) {
          final FakeOrderBroker broker = FakeOrderBroker();
          final List<String> steps = <String>[];
          final ExecutionOutcome o = await executeIntent(
            draftOf(strategyId: s, side: side, account: 'general'),
            portfolioOk(),
            ctxOf(ledgerOf(strategies: <String>{s}), broker, potGate: none),
            steps: steps,
          );
          expect(o.status, ExecutionStatus.submitted, reason: '$s $side');
          expect(steps, isNot(contains('3.5')), reason: '$s $side');
          expect(broker.submitCount, 1, reason: '$s $side');
        }
      }
    });

    test('🔴 같은 배치 — POT 만 막히고 다른 전략은 나간다', () async {
      final FakeOrderBroker broker = FakeOrderBroker();
      final BatchOutcome o = await _batch(
        <OrderIntentDraft>[_pot(), draftOf()],
        broker: broker,
        gate: PotAccountGate(
          runMode: RunMode.live,
          accountTypes: _isaAs(TaxAccountType.taxable),
        ),
      );
      expect(broker.submitted.single.symbol, draftOf().symbol);
      expect(
        o.outcomes.map((ExecutionOutcome x) => x.status).toSet(),
        <ExecutionStatus>{ExecutionStatus.rejected, ExecutionStatus.submitted},
      );
      expect(o.warnings, isEmpty);
    });

    test('🔴 계좌 = 그 주문이 나갈 계좌 — 등록 목록이 옳아도 초안 계좌가 과세면 거부', () async {
      final FakeOrderBroker broker = FakeOrderBroker();
      final BatchOutcome o = await _batch(
        <OrderIntentDraft>[_pot(account: 'general')],
        broker: broker,
        gate: kPotGateOk,
      );
      expect(o.outcomes.single.message, Saf309Codes.denyTaxableAccount);
      expect(broker.submitCount, 0);
    });

    test('모의 경고 = 코드마다 한 번(주문은 다 나간다)', () async {
      final FakeOrderBroker broker = FakeOrderBroker();
      final BatchOutcome o = await _batch(
        <OrderIntentDraft>[_pot(side: OrderSide.sell), _pot()],
        broker: broker,
        gate: PotAccountGate(
          runMode: RunMode.simInternal,
          accountTypes: _isaAs(TaxAccountType.taxable),
        ),
      );
      expect(broker.submitCount, 2);
      expect(o.warnings, <String>{Saf309Codes.warnTaxableAccount});
    });
  });

  test('🔴 우회 길 0 — 브로커 제출 · 순서기 · 배치를 부르는 lib 코드가 정해진 자리뿐(골든 받침 제외)', () {
    final Map<String, Set<String>> callers = <String, Set<String>>{};
    final Map<String, RegExp> words = <String, RegExp>{
      'broker': RegExp(r'[bB]roker\)?\.submit\('),
      'executeIntent': RegExp(r'await executeIntent\('),
      'runOrderBatch': RegExp(r'await runOrderBatch\('),
    };
    for (final String root in <String>['..', '../../apps']) {
      for (final Directory pkg in Directory(
        root,
      ).listSync().whereType<Directory>()) {
        final Directory lib = Directory('${pkg.path}/lib');
        if (!lib.existsSync()) continue;
        for (final File f in lib.listSync(recursive: true).whereType<File>()) {
          final String path = f.path.replaceAll(r'\', '/');
          if (!path.endsWith('.dart') || path.contains('/src/golden/')) {
            continue;
          }
          final String text = f.readAsStringSync();
          for (final MapEntry<String, RegExp> w in words.entries) {
            if (w.value.hasMatch(text)) {
              (callers[w.key] ??= <String>{}).add(path.split('/').last);
            }
          }
        }
      }
    }
    expect(callers, <String, Set<String>>{
      // `order_path_ports.dart` = 늦게 여는 브로커의 넘김(순서기가 부른 제출 그대로).
      'broker': <String>{'execute_intent.dart', 'order_path_ports.dart'},
      'executeIntent': <String>{'order_batch.dart'},
      'runOrderBatch': <String>{'kr_order_jobs.dart'},
    });
  });
}
