// 🆕 계약 v1.46(01 §54 · 01 §8 미결 275 ⓐ · 13 §8 R299 LR1 · LR13 · R314) — 원장 파일을 열지 못한 까닭.

/// 원장 파일을 열지 않은 까닭 다섯(도메인 `ledger_open_refusal` · 엔진 core `ops/ledger_open.dart` `LedgerOpenKind` 여섯 가운데).
///
/// 🔴 여섯째 «열리지 않음(입출력 · 손상)» = [LedgerBoundaryReasonCodes] 의 `DB_OPEN_FAILED` 한 벌 — 두 번 등재하지 않는다.
/// 🔴 이 다섯은 X1(비상 복원)이 **아니다** — 앱 판 · 이주 · 표 본문 · 계열이 이 앱과 맞지 않거나 올리지 못했을 뿐이다. 사람이 읽는 글자 ·
///    할 일 = `LedgerOpenRefusalText`(사전 아님) · 화면은 코드로 문장을 고르지 않는다.
abstract final class LedgerOpenRefusalCodes {
  /// 원장이 이 앱보다 새 판이다(앱이 되돌려졌다).
  static const String newerThanApp = 'LEDGER_NEWER_THAN_APP';

  /// 낮은 판인데 이 앱에 올릴 걸음이 없다(배포 실수).
  static const String migrationMissing = 'LEDGER_MIGRATION_MISSING';

  /// 올리다 실패했다(백업 · 검증 · 걸음 — 원장은 옛 판 그대로다).
  static const String migrationFailed = 'LEDGER_MIGRATION_FAILED';

  /// 판 번호는 같은데 표 본문이 이 앱과 다르다.
  static const String bodyMismatch = 'LEDGER_BODY_MISMATCH';

  /// 이 앱의 원장이 아니다(다른 계열 · 식별 없음 · 판 행 없음).
  static const String notOurs = 'LEDGER_NOT_OURS';

  static const Set<String> values = <String>{
    newerThanApp,
    migrationMissing,
    migrationFailed,
    bodyMismatch,
    notOurs,
  };
}
