// 정적 UI 라벨 — 이 파일이 ui_settings에서 한글 문자열 리터럴이 허용되는
// **유일한 자리**다(01 §1-5 · C-5).
//
// 여기 두는 것: 데이터가 바뀌어도 글자가 그대로인 것.
//   예: '설정' · '저장' · '취소' · '연결' · '기기' · '백업'
//
// 🔴 여기 두면 안 되는 것: 상태를 설명하는 문장. 동작 결과 문구는 엔진이 만든
//    ActionResult.headline을 **요약·의역 없이 그대로** 쓴다. 원문 코드
//    (예 브로커 오류 코드)가 함께 오면 그것도 그대로 보인다.
//
// 🔴 «적용됨/실패»를 화면이 분기로 고르지 않는다 — 그것이 사유 문구 생성이다.
//
// 아직 비어 있다. 화면을 만들면서 실제로 필요한 상수만 추가한다.

import 'package:flutter/material.dart' show ThemeMode;

/// ui_settings의 정적 UI 라벨 모음. 인스턴스를 만들지 않는다.
abstract final class SettingsLabels {
  // 예: static const String save = '저장';
  static const String retry = '다시 시도';
  static const String staleBannerTitle = '오래된 데이터';
  static const String notAccepted = '접수되지 않았습니다';
  static const String confirm = '확인';
  static const String cancel = '취소';
  static const String contributionInputLabel = '새 월 납입액';

  // 화면 모드(기기 로컬 설정)
  static const String displayMode = '화면 모드';
  static const String displayModeUnsaved = '저장되지 않았습니다';

  /// 화면 모드 이름.
  static String displayModeName(ThemeMode mode) => switch (mode) {
    ThemeMode.system => '기기 설정',
    ThemeMode.light => '라이트',
    ThemeMode.dark => '다크',
  };
}
