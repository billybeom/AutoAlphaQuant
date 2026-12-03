// C-79 수기 체결이 스스로 말하는 칸 — 01 §55
// (🆕 계약 v1.47 · 발주자 위임 2026-11-14 — 권고대로 · K430~ · 01 §8 미결 255 · 13 §8 R278 D3 · R316).
//
// 정의: 「수기 체결(`MANUAL`)만 주문 의도 없이 원장에 선다 → 계좌 · 거래일 · 시장 · 종목 · 방향 · 전략 · 결정을 **제 행이** 말한다(배치 F
//        `executions` += 10 · 앞 일곱 = `MANUAL ⇔ 값 있음` ∧ 빈 글자 금지 · 뒤 셋 = 수기 행만) · 브로커 · 모의 · 복구 행 = 전부 NULL(그 사실 =
//        `order_intents`) · 원장 해시 모집단 **안** · `hash_format_version` · 로컬 스키마 번호 무변경 · DTO · 화면 · 수치 0」.
//   ① 판 · 표본 ② 칸 · 차례 · 자리 ③ 짝 CHECK ④ 방향 = OrderSide ⑤ 기본값 · NOT NULL 0 · 두 판 같음 ⑥ 명령 ↔ 칸 ⑦ 해시 글자 · 번호.
//   🔵 실제 SQLite 로 넣고 고치는 시험 = data_sync `ledger_schema_test` · 해시 = `ledger_hash_stamper_test`.

import 'dart:convert';
import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';

import 'c00_support.dart';

const List<String> _required = <String>[
  'account_alias',
  'trade_date',
  'market',
  'symbol',
  'side',
  'strategy_id',
  'decision_id',
];
const List<String> _optional = <String>['prefilled_fields', 'note'];
const List<String> _added = <String>[
  ..._required,
  'prefilled_fields',
  'estimated_costs',
  'note',
];

String _batchF([LedgerFile? file]) {
  final String raw = File('${ddlDir.path}/batch_f_x7_advisory.sql')
      .readAsStringSync();
  return file == null ? raw : ledgerDdlFor(file, raw);
}

/// 주석을 뺀 `ALTER TABLE executions ADD COLUMN …;` 들(차례 그대로 · 공백 하나로).
List<String> _alters([LedgerFile? file]) => <String>[
  for (final RegExpMatch m in RegExp(
    'ALTER TABLE executions ADD COLUMN ([^;]*);',
  ).allMatches(_batchF(file).replaceAll(RegExp(r'--[^\n]*'), '')))
    m.group(1)!.replaceAll(RegExp(r'\s+'), ' ').trim(),
];

String _nameOf(String def) => def.split(' ').first;

String _def(String column) =>
    _alters().singleWhere((String s) => _nameOf(s) == column);

Map<String, Object?> _wire(Map<String, dynamic> json) =>
    jsonDecode(jsonEncode(json)) as Map<String, Object?>;

void main() {
  group('C-79 수기 체결이 스스로 말하는 칸 (01 §55)', () {
    // 🔵 v1.48(01 §56) — 판 글자 · 수 고정 = 최신 창 시험(C-80 ①)만.
    test('C-79 ① 판 · 표본 — 1.47.0 이상 · 403 이상(버전 줄만) · 봉투 판 = 계약 판', () {
      expect(contractVersion.compareTo('1.47.0'), greaterThanOrEqualTo(0));
      expect(FixturePaths.all.length, greaterThanOrEqualTo(403));
      expect(allFixtureFilesOnDisk(), hasLength(FixturePaths.all.length));
      for (final String path in FixturePaths.all) {
        final Map<String, Object?> meta =
            (jsonDecode(readFixture(path)) as Map<String, Object?>)['meta']!
                as Map<String, Object?>;
        expect(meta['contract_version'], contractVersion, reason: path);
      }
    });

    test('C-79 ② 칸 · 차례 · 자리 — 앞 11칸 그대로 · 그 뒤 열 · 다른 표보다 앞', () {
      expect(_alters().map(_nameOf), <String>[
        'fill_origin',
        'fill_kind',
        'advice_id',
        'reverses_fill_id',
        'restates_fill_id',
        'authored_by_device_id',
        'backdate_trading_days',
        'cost_source',
        'off_hour_trade',
        'during_halt',
        'price_range_source_date',
        ..._added,
      ]);
      final String f = _batchF();
      expect(
        f.indexOf('ALTER TABLE executions ADD COLUMN note'),
        lessThan(f.indexOf('ALTER TABLE trades')),
      );
    });

    test('C-79 ③ 짝 CHECK — 일곱 칸 = «MANUAL ⇔ 값 있음» ∧ 빈 글자 금지 · 두 칸 = 수기 행만 · 추정 비용 짝', () {
      for (final String c in _required) {
        final String guard = switch (c) {
          'side' => "side IN ('BUY','SELL')",
          'trade_date' =>
            "trade_date GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'",
          _ => "TRIM($c) <> ''",
        };
        expect(
          _def(c),
          "$c TEXT CHECK ($guard AND ((fill_origin = 'MANUAL') = ($c IS NOT NULL)))",
        );
      }
      for (final String c in _optional) {
        expect(_def(c), "$c TEXT CHECK ($c IS NULL OR fill_origin = 'MANUAL')");
      }
      // «없음(0)»과 «모름» — 수기 추정 행은 어느 비용을 엔진이 채웠는지 반드시 말한다.
      expect(
        _def('estimated_costs'),
        "estimated_costs TEXT CHECK (TRIM(estimated_costs) <> '' AND "
        "((fill_origin = 'MANUAL' AND cost_source = 'ESTIMATED') = (estimated_costs IS NOT NULL)))",
      );
    });

    test('C-79 ④ 방향 = OrderSide 두 값', () {
      final List<CheckConstraint> sides = <CheckConstraint>[
        for (final CheckConstraint c in parseCheckConstraintsText(
          _batchF(),
          'batch_f_x7_advisory.sql',
        ))
          if (c.table == 'executions' && c.column == 'side') c,
      ];
      expect(sides.single.values.toSet(), <String>{
        for (final OrderSide s in OrderSide.values) s.wire,
      });
    });

    test('C-79 ⑤ 기본값 · NOT NULL 0 — 브로커 행은 NULL · 두 파일(LIVE · SIM)이 같은 글자', () {
      for (final String c in _added) {
        expect(_def(c), startsWith('$c TEXT CHECK ('), reason: c);
        expect(_def(c), isNot(contains('DEFAULT')), reason: c);
      }
      List<String> tail(LedgerFile f) =>
          _alters(f)
              .skipWhile((String s) => _nameOf(s) != _required.first)
              .toList();
      expect(tail(LedgerFile.live), hasLength(10));
      expect(tail(LedgerFile.sim), tail(LedgerFile.live));
    });

    test('C-79 ⑥ 명령 ↔ 칸 — 사람이 보낸 값마다 제 칸이 있다(없는 것 = 까닭이 적힌 둘뿐)', () {
      // 와이어 열쇠 → `executions` 칸(null = 원장 칸 없음).
      const Map<String, String?> columnOf = <String, String?>{
        'advice_id': 'advice_id',
        'trade_date': 'trade_date',
        'symbol': 'symbol',
        'side': 'side',
        'quantity': 'quantity',
        'price': 'price',
        'commission': 'commission',
        'tax': 'tax',
        'account_alias': 'account_alias',
        'off_hour_trade': 'off_hour_trade',
        'prefilled_fields': 'prefilled_fields',
        'deviation_note': 'note',
        // A9 — 확인은 «다시 냈다»는 행위다(사양이 남기라고 하지 않는다).
        'duplicate_ack': null,
        // 봉투 맥락 — 기기 = `authored_by_device_id` · 나머지 = `command_inbox`.
        'context': null,
      };
      final Map<String, Object?> record = _wire(
        ManualFillRecord(
          adviceId: 'ad_0001',
          tradeDate: TradeDate('2026-11-02'),
          symbol: '133690',
          side: OrderSide.buy,
          quantity: 3,
          price: Decimal.parse('15050'),
          commission: Decimal.zero,
          tax: Decimal.zero,
          accountAlias: '연금저축',
          offHourTrade: false,
          duplicateAck: false,
          prefilledFields: const <String>[ManualFillPrefillFields.quantity],
          deviationNote: '1줄',
          context: const CommandContext(
            runMode: RunMode.live,
            operatingMode: OperatingMode.advisory,
            leaseEpoch: 1,
            deviceId: 'dev-1',
          ),
        ).toJson(),
      );
      expect(record.keys.toSet(), columnOf.keys.toSet());

      final Set<String> columns = <String>{
        'quantity', 'price', 'commission', 'tax', // 02 §2-4 기본 표
        ..._alters().map(_nameOf),
      };
      expect(columns, containsAll(columnOf.values.whereType<String>()));
      // 🔴 비용 둘은 «안 적음(null)»이 있는데 칸은 NOT NULL 이다 → 어느 것을 안 적었는지는 `estimated_costs` 가 말한다.
      final Map<String, Object?> unknownCosts = <String, Object?>{
        ...record,
        'commission': null,
        'tax': null,
      };
      final ManualFillRecord r = ManualFillRecord.fromJson(
        Map<String, dynamic>.of(unknownCosts),
      );
      expect((r.commission, r.tax), (null, null));
      expect(columns, contains('estimated_costs'));

      // 🔴 정정이 바꿀 수 있는 것 = 계좌 · 거래일 · 수치 · 1줄 — 종목 · 방향은 없다(A13) → 다시 적는 행이 원 행에서 베낀다.
      final Map<String, Object?> patch = _wire(
        ManualFillPatchable(
          tradeDate: TradeDate('2026-11-02'),
          quantity: 1,
          price: Decimal.one,
          accountAlias: '일반',
          offHourTrade: false,
        ).toJson(),
      );
      expect(columnOf.keys, containsAll(patch.keys));
      expect(patch.keys, containsAll(<String>['account_alias', 'trade_date']));
      expect(patch.keys, isNot(contains('symbol')));
      expect(patch.keys, isNot(contains('side')));
    });

    test('C-79 ⑦ 해시 안 · 번호 무변경 — 글자(투영 = core `kLedgerHashPopulationV1`)', () {
      final String f = _batchF();
      expect(f, contains('열 칸 = 원장 해시 모집단 **안**'));
      expect(f, contains('`hash_format_version` = 1 그대로'));
      expect(hashFormatVersion, 1);
      expect(schemaVersion, 1);
      // 의도 연결은 `advice_id` 하나 — 두 벌의 연결 칸을 두지 않는다.
      expect(_alters().map(_nameOf), isNot(contains('intent_id')));
    });
  });
}
