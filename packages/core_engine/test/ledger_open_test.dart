// 원장을 열지 못한 까닭의 종류 — 계약 사전과 한 벌(01 §8 미결 275 ⓐ · 13 §8 R314).

import 'package:core_engine/core_engine.dart';
import 'package:domain_contracts/domain_contracts.dart'
    show LedgerBoundaryReasonCodes, LedgerOpenRefusalCodes;
import 'package:test/test.dart';

void main() {
  test('여섯 종류 = 계약 다섯 ∪ DB_OPEN_FAILED(겹침 0 · 차례 고정)', () {
    expect(LedgerOpenKind.values.map((LedgerOpenKind k) => k.wire), <String>[
      'LEDGER_NEWER_THAN_APP',
      'LEDGER_MIGRATION_MISSING',
      'LEDGER_MIGRATION_FAILED',
      'LEDGER_BODY_MISMATCH',
      'LEDGER_NOT_OURS',
      'DB_OPEN_FAILED',
    ]);
    expect(
      <String>{for (final LedgerOpenKind k in LedgerOpenKind.values) k.wire},
      <String>{
        ...LedgerOpenRefusalCodes.values,
        LedgerBoundaryReasonCodes.dbOpenFailed,
      },
    );
  });

  test('🔴 여섯 가운데 경계 사유(X1 · X5) 사전에 있는 것은 «열리지 않음» 하나', () {
    expect(
      <LedgerOpenKind>[
        for (final LedgerOpenKind k in LedgerOpenKind.values)
          if (LedgerBoundaryReasonCodes.values.contains(k.wire)) k,
      ],
      <LedgerOpenKind>[LedgerOpenKind.openFailed],
    );
  });
}
