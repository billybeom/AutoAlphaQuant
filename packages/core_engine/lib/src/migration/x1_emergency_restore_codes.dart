// 🆕 D9g3(설계 13 §8 R364 DG2 · DG3 · R360 G5 · G6 · 01 §8 미결 427 · 429 · 430) — X1 비상 복원 문 · 엔진 로컬 거부 코드(D9g1 은 data_sync 에
// 두었다 → 화면 VM · 거부 글자가 보도록 core 로 옮김 · data_sync `x1_emergency_codes.dart` 가 다시 내보낸다).
//
// 🆕 계약 v1.54(01 §62 K506 · 01 §8 미결 427) — 코드 다섯 = 계약 [X1EmergencyRestoreResultCodes](엔진 지역 글자 0 · 이름은 그대로 —
//    글자 사전 `X1ScreenTexts.rejected` 의 갈래 이름 · 표본 `x1/x1_emergency_restore_results`).
// 🔴 문 [kX1EmergencyRestoreOpen] = 닫힘 그대로(R360 G12 — 여는 조건 = D9g2 ✅ · D9g3 ✅ · 계약 등록 ✅(1.54) · 439 같은 폰 길 ✅(R367) ·
//    375 ⓐ · 발주자 두 폰 실기기 훈련) · 이 파일은 열지 않는다.

import 'package:domain_contracts/domain_contracts.dart'
    show X1EmergencyRestoreResultCodes;

/// 🔴 비상 복원 문(닫힘 — 시험만 복원기 `open: true` · 화면 사실 `emergencyRestoreOpen: true` 로 길을 본다).
const bool kX1EmergencyRestoreOpen = false;

/// 비상 복원 거부 코드(🆕 계약 v1.54 — 값 = 계약 [X1EmergencyRestoreResultCodes]).
abstract final class X1EmergencyRestoreCodes {
  /// 비상 복원 문이 닫혀 있다(읽기 · 쓰기 · 망 0).
  static const String closed = X1EmergencyRestoreResultCodes.closed;

  /// 재발급 체크리스트가 끝나지 않았다(남은 항목 = 화면 재발급 행).
  static const String reissueIncomplete =
      X1EmergencyRestoreResultCodes.reissueIncomplete;

  /// 이 폰의 live 원장이 열리지 않았는데 손상은 아니다(앱보다 새 판 · 이주 · 남의 파일 · 그 밖) — 🔴 건드리지 않는다.
  static const String liveRefused = X1EmergencyRestoreResultCodes.liveRefused;

  /// 복원할 날(신뢰 시각의 한국 날)이 받은 지점에 이미 스탬프돼 있다 — 선언 행을 넣으면 찍힌 체인이 깨진다(시계 · 다음 날 다시).
  static const String dayStamped = X1EmergencyRestoreResultCodes.dayStamped;

  /// 🆕 D9g3(R364 DG8 · 미결 430) — 재발급으로 기록한 새 값(지문)이 이 폰 금고에 없다(금고에 회수 앞 옛 값이 남았거나 다른 값을
  /// 넣었다) — 복원 · 이후 아카이브가 옛 토큰 · 키로 가지 않게 복원 앞에서 막는다(망 0).
  static const String reissueNotInVault =
      X1EmergencyRestoreResultCodes.reissueNotInVault;

  /// 전량.
  static const Set<String> values = <String>{
    closed,
    reissueIncomplete,
    liveRefused,
    dayStamped,
    reissueNotInVault,
  };
}
