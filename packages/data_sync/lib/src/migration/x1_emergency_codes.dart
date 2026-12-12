// 🆕 D9g1(설계 13 §8 R360 · 01 §8 미결 322 · 427) — X1 비상 복원의 엔진 글자 · 문 · 선언 결정 문구.
//
// 🔴 새 코드 넷 = 엔진 로컬 상수 먼저(376 · R340 F9 선례) — 계약 등록 = 다음 계약 창(1.53 · 01 §8 미결 427) · 이 조각의 계약 줄 0.
// 🔴 문 [kX1EmergencyRestoreOpen] = 닫힘 그대로(R360 — 여는 조건 = D9g2 · D9g3 · 375 ⓐ · 계약 1.53 등록 · 발주자 두 폰 실기기 훈련) ·
//    core 로 옮기는 것 = D9g3(화면 VM 이 볼 때 · core 배럴 = 열린 #434 의 파일이라 이 조각은 0줄).

/// 🔴 비상 복원 문(닫힘 — 이 조각은 열지 않는다 · 시험만 복원기 `open: true` 로 길을 본다).
const bool kX1EmergencyRestoreOpen = false;

/// 🆕 비상 선언 결정 행의 `decision_log.reason`(엔진 문구 · kind `SAFETY` · 사유 코드 계약 `X1_EMERGENCY_DECLARED` · 결정 id = sim 회수 행의
/// `decision_id`(`X1EMG-<명령 id>` · R244 W6)) — 복원한 원장에 같은 id 로 1행(계약 v1.37 K326).
const String kX1EmergencyDeclaredReason =
    '기기 비상 복원 — 종이 복구 코드로 리스 회수 · 바깥 백업에서 복원';

/// 🆕 비상 복원 거부 코드(엔진 로컬 — 계약 등록 = 미결 427).
abstract final class X1EmergencyRestoreCodes {
  /// 비상 복원 문이 닫혀 있다(읽기 · 쓰기 · 망 0).
  static const String closed = 'X1_EMERGENCY_RESTORE_CLOSED';

  /// 재발급 체크리스트가 끝나지 않았다(남은 항목 = 화면 재발급 행).
  static const String reissueIncomplete = 'X1_REISSUE_INCOMPLETE';

  /// 이 폰의 live 원장이 열리지 않았는데 손상은 아니다(앱보다 새 판 · 이주 · 남의 파일 · 그 밖) — 🔴 건드리지 않는다.
  static const String liveRefused = 'X1_LIVE_REFUSED';

  /// 복원할 날(신뢰 시각의 한국 날)이 받은 지점에 이미 스탬프돼 있다 — 선언 행을 넣으면 찍힌 체인이 깨진다(시계 · 다음 날 다시).
  static const String dayStamped = 'X1_RESTORE_DAY_STAMPED';

  /// 전량.
  static const Set<String> values = <String>{
    closed,
    reissueIncomplete,
    liveRefused,
    dayStamped,
  };
}
