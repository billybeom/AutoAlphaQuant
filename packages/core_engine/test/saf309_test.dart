// R305 — SAF-309 POT 절세계좌 게이트 판정(설계 13 §8 R305 · 01 §8 미결 270 ⓒ).
//
// 🔵 잡는 것: ① 진리표(`test/vectors/saf309_vector.json` = 설계 `09_백테스트/백테스트6/runs/H2_saf/saf309_vector.json` 사본) 전부 — 허용/거부 · 코드
//    ② 계약 사유 코드 6종과 짝 ③ 🔴 모르는 유형 = 확인 안 됨(절세로 지어내지 않는다) ④ 시작 시 검사 = 실전 잣대.

import 'dart:convert';
import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:domain_contracts/domain_contracts.dart' show Saf309Codes;
import 'package:test/test.dart';

const Map<String, TaxAccountType> _account = <String, TaxAccountType>{
  '연금저축': TaxAccountType.pensionSavings,
  'ISA': TaxAccountType.isa,
  '일반': TaxAccountType.taxable,
  '미확인': TaxAccountType.unverified,
};
const Map<String, PotRequest> _request = <String, PotRequest>{
  'POT_BUY': PotRequest.buy,
  'POT_SELL': PotRequest.sell,
  'POT_QUERY': PotRequest.query,
};
const Map<String, bool> _live = <String, bool>{'LIVE': true, 'DRY_RUN': false};
const Map<Saf309Decision, String> _wire = <Saf309Decision, String>{
  Saf309Decision.allow: 'ALLOW',
  Saf309Decision.deny: 'DENY',
  Saf309Decision.warnAllow: 'WARN_ALLOW',
};

void main() {
  final Map<String, Object?> vector = jsonDecode(
    File('test/vectors/saf309_vector.json').readAsStringSync(),
  ) as Map<String, Object?>;
  List<Map<String, Object?>> rows(String key) => <Map<String, Object?>>[
    for (final Object? r in vector[key]! as List<Object?>)
      r! as Map<String, Object?>,
  ];

  test('진리표 = 정본 V1~V9 + 확장 7행(정본이 바뀌면 여기부터 깨진다)', () {
    expect(
      rows('truth_table_core').map((Map<String, Object?> r) => r['case']),
      <String>[for (int i = 1; i <= 9; i++) 'V$i'],
    );
    expect(rows('truth_table_ext'), hasLength(7));
    expect(
      (vector['reason_codes']! as Map<String, Object?>).keys.toSet(),
      Saf309Codes.values,
    );
  });

  for (final String key in <String>['truth_table_core', 'truth_table_ext']) {
    for (final Map<String, Object?> r in rows(key)) {
      test(
        '🔴 ${r['case']} — ${r['account_type']} · ${r['order']} · ${r['mode']}',
        () {
          final Saf309Verdict v = saf309Decide(
            account: _account[r['account_type']]!,
            request: _request[r['order']]!,
            live: _live[r['mode']]!,
          );
          expect(_wire[v.decision], r['expected']);
          expect(v.code, r['reason_code']);
        },
      );
    }
  }

  test('모의(DRY_RUN) 절세계좌 = 허용(경고 아님)', () {
    for (final TaxAccountType t in <TaxAccountType>[
      TaxAccountType.pensionSavings,
      TaxAccountType.isa,
    ]) {
      expect(saf309Decide(account: t, request: PotRequest.buy, live: false), (
        decision: Saf309Decision.allow,
        code: Saf309Codes.okTaxAdvantaged,
      ));
    }
  });

  test('🔴 글자 → 유형 — 모르는 글자 · 없음 · 대소문자 다름 = 확인 안 됨(fail-closed)', () {
    expect(TaxAccountType.of('ISA'), TaxAccountType.isa);
    expect(TaxAccountType.of('PENSION_SAVINGS'), TaxAccountType.pensionSavings);
    expect(TaxAccountType.of('TAXABLE'), TaxAccountType.taxable);
    for (final String? s in <String?>[null, '', 'isa', 'IRP', '연금저축']) {
      expect(TaxAccountType.of(s), TaxAccountType.unverified, reason: '$s');
    }
  });

  group('🔴 시작 시 검사', () {
    test('POT 켜짐 = 실전 매수 잣대 — 절세만 통과 · 일반 · 확인 안 됨 = 거부(모의의 «경고만» 아님)', () {
      Saf309Verdict at(TaxAccountType t) =>
          saf309StartupCheck(potEnabled: true, potAccount: t);
      expect(at(TaxAccountType.isa), (
        decision: Saf309Decision.allow,
        code: Saf309Codes.okTaxAdvantaged,
      ));
      expect(at(TaxAccountType.pensionSavings).decision, Saf309Decision.allow);
      expect(at(TaxAccountType.taxable), (
        decision: Saf309Decision.deny,
        code: Saf309Codes.denyTaxableAccount,
      ));
      expect(at(TaxAccountType.unverified), (
        decision: Saf309Decision.deny,
        code: Saf309Codes.denyUnverifiedFailClosed,
      ));
    });

    test('POT 꺼짐 = 대상 아님(허용)', () {
      expect(
        saf309StartupCheck(
          potEnabled: false,
          potAccount: TaxAccountType.taxable,
        ),
        (decision: Saf309Decision.allow, code: Saf309Codes.naQueryNotAnOrder),
      );
    });
  });
}
