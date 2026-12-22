// 🆕 계약 v1.46(01 §54 · 01 §8 미결 275 ⓐ · 294 ⓐ · 13 §8 R299 LR1 · LR13 · R314) — 원장(장부)을 열지 못했을 때의 고정 글자 카탈로그.
// 🔴 표지 글자 상수라 C-5 사전 대상(`lib/src/labels/`) 밖에 둔다(`CommandStatusText` · `BiometricPromptText` 선례 · byDomain 0).
// 🔴 누가 쓰나 = 운영 앱 조립(FGS 알림 · 셸이 서지 못할 때의 화면) — 종류를 아는 것은 data_sync 이고 글자를 고르는 것은 여기다
//    (화면 · 앱이 코드로 문장을 짓지 않는다 · 던진 글을 들여다보지 않는다).
// 🔴 «복원»을 말하는 글자 = **실계좌 장부 ∧ 파일이 손상됐다고 SQLite 가 말할 때** 하나뿐이고 그때도 **시키지 않는다**(«혼자 시작하지
//    마세요») — 복원(D9)이 아직 열리지 않아 비상 경로를 시작하면 옛 폰만 끊기고 막다른 길에 선다. 복원이 열리면 이 글자를 다시 정한다.
// 🔴 모르는 코드 = 지원 요청(복원도 «다시 켜기»도 아니다).
// 🔴 모든 종류에 [LedgerOpenRefusalText.keepData] 가 함께 간다 — 장부가 정본이라 앱을 지우거나 앱 데이터를 지우면 기록이 사라진다.
// 🔴 «새 주문은» — 이미 브로커에 나가 있는 주문은 체결될 수 있다(«주문이 없다»고 말하지 않는다).
// 🔴 경로 · SQL · 파일 이름 · 금액 · 계좌 · 종목 · 수치 0(알림은 잠금 화면에도 뜬다).

import 'labels/ledger_open_codes.dart';
import 'labels/repair_codes.dart';
import 'schema/ledger_file.dart';

/// 장부를 열지 못했을 때 사람에게 말할 한 벌.
final class LedgerOpenGuide {
  const LedgerOpenGuide._(this.headline, this.todo);

  /// FGS 머리(한 문장).
  final String headline;

  /// 화면 할 일(한두 문장).
  final String todo;
}

/// 장부를 열지 못한 까닭 → 글자.
abstract final class LedgerOpenRefusalText {
  /// 화면 제목.
  static const String title = '장부를 열지 못했습니다 — 새 주문은 나가지 않습니다';

  /// 🔴 모든 종류에 함께 — FGS 꼬리 · 화면.
  static const String keepData = '앱을 지우거나 앱 데이터를 지우지 마세요 — 기록이 사라집니다';

  /// ① 앱을 새 판으로 — 🔴 지우고 다시 깔면 장부가 사라진다.
  static const LedgerOpenGuide appTooOld = LedgerOpenGuide._(
    '장부를 열지 못해 멈춤 — 앱을 올려 주세요',
    '장부가 이 앱보다 새 판입니다. 앱을 지우지 말고 최신 판을 덮어 설치해 주세요.',
  );

  /// ② 저장 공간 확인 · 다시 켜기(되풀이되면 지원).
  static const LedgerOpenGuide checkStorage = LedgerOpenGuide._(
    '장부를 열지 못해 멈춤 — 저장 공간을 확인하고 다시 켜 주세요',
    '저장 공간을 확인하고 앱을 다시 켜 주세요. 다시 켜도 열리지 않으면 지원을 요청해 주세요.',
  );

  /// ③ 지원 요청.
  static const LedgerOpenGuide askSupport = LedgerOpenGuide._(
    '장부를 열지 못해 멈춤 — 지원을 요청해 주세요',
    '지원을 요청해 주세요. 이 화면의 영문 글자를 함께 알려 주세요.',
  );

  /// ④ 손상 — 🔴 실계좌 장부 ∧ 손상만 · 복원을 시키지 않는다(지원과 함께).
  static const LedgerOpenGuide damagedLedger = LedgerOpenGuide._(
    '장부를 열지 못해 멈춤 — 백업 복원이 필요할 수 있습니다',
    '앱을 다시 켜도 열리지 않으면 지원을 요청해 주세요. 백업 복원이 필요할 수 있으니 혼자 시작하지 마세요.',
  );

  /// 🆕 v1.50(01 §58 · K477 · 01 §8 미결 325 ⓐ · 354 ⓓ) 거부 화면의 X1 비상 링크 글자(목적지 = `AppRoutes.x1MigrationEmergency`).
  /// 🔴 그리는 때 = **실계좌 장부 ∧ 열리지 않음 ∧ 비상 복원(D9g)이 열린 판**뿐 — 그 전 조립은 그리지 않는다(비상 경로를 시작하면 옛
  ///    폰만 끊기고 막다른 길에 선다) · 그때까지 [damagedLedger] «혼자 시작하지 마세요» 그대로 · 열리는 카드가 이 조건과 [damagedLedger]
  ///    글자를 함께 다시 정한다. [of] 의 할 일 넷은 이 글자를 고르지 않는다(링크 = 할 일 아래 한 줄).
  static const String x1EmergencyLink = '검증된 백업으로 되살리기 — 기기 이전(비상) 안내 보기';

  /// 까닭 [code](`LedgerOpenRefusalCodes` 다섯 ∪ `DB_OPEN_FAILED`) → 글자.
  ///
  /// [file] = 열지 못한 장부 · [damaged] = SQLite 가 파일이 손상됐다(또는 데이터베이스가 아니다)고 말했나.
  static LedgerOpenGuide of(
    String code, {
    required LedgerFile file,
    required bool damaged,
  }) {
    if (code != LedgerBoundaryReasonCodes.dbOpenFailed) {
      return _guides[code] ?? askSupport;
    }
    return damaged && identical(file, LedgerFile.live)
        ? damagedLedger
        : checkStorage;
  }

  /// 코드 → 글자. 🔴 여기 없는 코드 = [askSupport](C-12 — 나머지 전부 받기 대신 표 + 하나뿐인 기본).
  static const Map<String, LedgerOpenGuide> _guides = <String, LedgerOpenGuide>{
    LedgerOpenRefusalCodes.newerThanApp: appTooOld,
    LedgerOpenRefusalCodes.migrationMissing: askSupport,
    LedgerOpenRefusalCodes.migrationFailed: checkStorage,
    LedgerOpenRefusalCodes.bodyMismatch: askSupport,
    LedgerOpenRefusalCodes.notOurs: askSupport,
  };
}

/// 엔진 깨어남의 고정 글자(미결 294 ⓐ — 조립은 그 카드).
abstract final class EngineWakeText {
  /// 장부는 열렸는데 이번 깨어남이 끝까지 가지 못해 앞 문구가 남았을 때의 FGS 머리.
  static const String stale = '마지막 상태를 새로 쓰지 못했습니다';

  /// 🆕 v1.57(01 §65 · 01 §8 미결 449) 다음 알람이 걸리지 않았다 — 상시 알림 머리 · 감시 보드 상태 글자(둘이 같은 말).
  /// 🔴 까닭은 둘이다: ⓐ 거는 일이 실패([alarmNotSetTodo]) · ⓑ 다음 시각을 정하지 못한 작업이 있음([alarmUnplannedTodo]) —
  ///    할 일이 달라 보드가 행으로 가른다. 은퇴한 폰의 빈 알람 목록은 실패가 아니라서 이 글자를 쓰지 않는다.
  static const String alarmNotSet = '다음 알람을 걸지 못했습니다';

  /// ⓐ 뜻(보드 둘째 줄).
  static const String alarmNotSetMeaning = '이대로면 정해진 시각에 작업이 시작되지 않습니다.';

  /// ⓐ 할 일(보드 셋째 줄) — 앱을 앞으로 가져오면 엔진이 스스로 다시 건다.
  static const String alarmNotSetTodo =
      '운영 폰에서 앱을 열면 다시 겁니다. 그래도 남으면 폰을 다시 켜 주세요.';

  /// ⓑ 작업 이름 앞에 오는 말(보드 둘째 줄 = 이 말 + 작업 이름들).
  static const String alarmUnplanned = '다음 시각을 정하지 못한 작업';

  /// ⓑ 할 일(보드 셋째 줄) — 앱에 든 거래일 달력이 끝난 것이라 다시 켜도 풀리지 않는다.
  static const String alarmUnplannedTodo = '앱을 새 판으로 올려 주세요.';
}
