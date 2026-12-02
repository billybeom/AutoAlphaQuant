// 원장 파일을 열지 못한 까닭의 종류(순수 · 01 §8 미결 275 ⓐ · 설계 13 §8 R299 LR1 · LR14 · R314).
//
// 🔴 종류를 아는 자리는 data_sync(연 사람)뿐이다 — 던진 글자를 가르지 않는다. 글자 = 계약 사전(여기서 짓지 않는다).
// 🔴 X1(비상 복원) 후보는 [LedgerOpenKind.openFailed] 하나 — 나머지 다섯은 이 앱과 맞지 않거나 올리지 못했을 뿐이다
//    (복원 · 리스 회수로 보내지 않는다). 사람에게 말할 글자 = 계약 `LedgerOpenRefusalText`(«복원» = 실계좌 ∧ 손상 하나).

import 'package:domain_contracts/domain_contracts.dart'
    show LedgerBoundaryReasonCodes, LedgerOpenRefusalCodes;

/// 원장 파일을 열지 못한 까닭.
enum LedgerOpenKind {
  /// 원장이 이 앱보다 새 판이다.
  newerThanApp(LedgerOpenRefusalCodes.newerThanApp),

  /// 낮은 판인데 올릴 걸음이 없다.
  migrationMissing(LedgerOpenRefusalCodes.migrationMissing),

  /// 올리다 실패했다(원장은 옛 판 그대로).
  migrationFailed(LedgerOpenRefusalCodes.migrationFailed),

  /// 판 번호는 같은데 표 본문이 다르다.
  bodyMismatch(LedgerOpenRefusalCodes.bodyMismatch),

  /// 이 앱의 원장이 아니다(다른 계열 · 식별 없음 · 판 행 없음).
  notOurs(LedgerOpenRefusalCodes.notOurs),

  /// 열리지 않았다(SQLite · PRAGMA · 입출력 · 손상).
  openFailed(LedgerBoundaryReasonCodes.dbOpenFailed);

  const LedgerOpenKind(this.wire);

  /// 글자(계약).
  final String wire;
}
