// 🆕 D9g1(설계 13 §8 R360 · 01 §8 미결 322 · 427) — X1 비상 복원의 엔진 글자 · 문 · 선언 결정 문구.
//
// 🔴 새 코드 = 엔진 로컬 상수 먼저(376 · R340 F9 선례) — 계약 등록 = 다음 계약 창(1.53 · 01 §8 미결 427) · 이 조각의 계약 줄 0.
// 🆕 D9g3(R364 DG2) — 문 [kX1EmergencyRestoreOpen] · [X1EmergencyRestoreCodes] = core 로 옮김(화면 VM · 거부 글자가 본다) · 여기는 다시
//    내보내기만(복원기 · 저널 · 시험의 import 그대로) · 🔴 문 = 닫힘 그대로.

export 'package:core_engine/core_engine.dart'
    show X1EmergencyRestoreCodes, kX1EmergencyRestoreOpen;

/// 🆕 비상 선언 결정 행의 `decision_log.reason`(엔진 문구 · kind `SAFETY` · 사유 코드 계약 `X1_EMERGENCY_DECLARED` · 결정 id = sim 회수 행의
/// `decision_id`(`X1EMG-<명령 id>` · R244 W6)) — 복원한 원장에 같은 id 로 1행(계약 v1.37 K326).
const String kX1EmergencyDeclaredReason =
    '기기 비상 복원: 종이 복구 코드로 운영 권한 회수 · 외부 백업에서 복원';
