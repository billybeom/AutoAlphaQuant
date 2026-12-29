// test/kill_switch_home_lead_test.dart — 운영 홈 큰 상태 카드에 싣는 킬스위치 글자(설계 13 §8 R465 · 리뷰 6차 M1-03).
//
// 🔴 지키는 것: 켜져 있으면 엔진 글자 그대로 · 꺼져 있으면 아무것도 내지 않는다(카드 = 낙폭 단계) · 글자를 자르지 않는다.

import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_safety/ui_safety.dart';

import 'golden/golden_support.dart';

SafetyState _state({required bool active, required String label}) =>
    listFixture(
      FixturePaths.safetyStates,
      SafetyState.fromJson,
    ).rows.first.copyWith(
      killSwitch: KillSwitchView(active: active, stateLabel: label),
    );

void main() {
  testWidgets('🔴 켜짐 = 엔진 글자 그대로 · 자르지 않는다', (WidgetTester tester) async {
    const String label = '킬스위치 작동 중: 신규 주문을 막고 있습니다';
    final Widget? lead = killSwitchHomeLead(_state(active: true, label: label));
    await tester.pumpWidget(MaterialApp(home: lead));
    final Text t = tester.widget<Text>(find.text(label));
    expect((t.maxLines, t.overflow), (null, null));
  });

  test('🔴 꺼짐 = 없음(글자가 무엇이든 — 켜짐은 글자로 짐작하지 않는다)', () {
    expect(
      killSwitchHomeLead(_state(active: false, label: '킬스위치 작동 중')),
      isNull,
    );
  });
}
