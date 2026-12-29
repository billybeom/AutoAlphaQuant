// 운영 홈(H-01) 큰 상태 카드에 싣는 킬스위치 글자(설계 13 §8 R465 · 리뷰 6차 M1-03).
//
// 🔴 카드의 틀 · 색 · 누름은 셸 몫이고, `killSwitch` 를 읽고 그리는 것은 여기뿐이다(C-7 안전 화면 소유권 · 01 §2-10 표).
//    조립 앱이 셸의 `shellStatusLeadBuilderProvider` 에 잇는다.

import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/widgets.dart';

/// 켜져 있으면 엔진 글자(`stateLabel`) 그대로 · 꺼져 있으면 null(카드 = 낙폭 단계).
///
/// 🔵 글자 크기 · 색은 카드가 정한다(`DefaultTextStyle`).
Widget? killSwitchHomeLead(SafetyState safety) =>
    safety.killSwitch.active ? Text(safety.killSwitch.stateLabel) : null;
