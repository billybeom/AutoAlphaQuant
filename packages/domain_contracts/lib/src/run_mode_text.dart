// 🆕 계약 v1.51(01 §59 · K486 · 01 §8 미결 252 ⓒ · 13 §8 R345 VA4) — 실행 모드 이름 글자.
// 🔴 표지 글자 상수라 C-5 사전 대상(`lib/src/labels/`) 밖에 둔다(`ModeMarkerText` · `ViewerGateText` 선례 · byDomain 0).
// 🔴 누가 쓰나 = 엔진 화면(설정 홈 실행 모드 칩 · 운영 관리 모드 카드의 모의 두 줄 — core 가 이 글자를 읽는다 · 두 벌 → 한 벌)과
//    뷰어(«운영 폰 지금 실행 모드» 한 줄 — 원천 = 배치 D `operator_run_mode` · 명령을 막은 까닭 = `ViewerCommandGateText`).
// 🔴 실전 쪽 갈래(관찰 중 · 자동 주문 · 실계좌)는 운영 방식 · 관찰 판정에 달려 엔진 카드 글자 그대로 둔다 — 여기는 실행 모드 셋의 이름뿐.

import 'enums/mode.dart';

/// 실행 모드 이름(사람 글자 · `RunMode` 3값 하나씩).
abstract final class RunModeText {
  /// 모의 — 앱 안 가상 체결.
  static const String simInternal = '모의 · 앱 안에서 가상 체결';

  /// 모의 — 증권사 모의투자 서버.
  static const String simBroker = '모의 · KIS 모의투자 서버';

  /// 실전.
  static const String live = '실전';

  /// 뷰어 한 줄의 앞 글자(«운영 폰 실행 모드 · 실전» 꼴로 그린다 — 가운데 점은 셸 몫).
  static const String operatorFieldLabel = '운영 폰 실행 모드';

  /// 그 모드의 이름.
  static String nameOf(RunMode m) => switch (m) {
    RunMode.simInternal => simInternal,
    RunMode.simBroker => simBroker,
    RunMode.live => live,
  };
}
