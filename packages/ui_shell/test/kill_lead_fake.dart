// test/kill_lead_fake.dart — 조립 앱이 잇는 `ui_safety` `killSwitchHomeLead` 의 대역(R465 · 이 패키지는 `ui_safety` 를 볼 수 없다).
//
// 실물 = `ui_safety` `kill_switch_home_lead_test` · 이은 모습 = 운영 앱 `operator_home_kill_card_test`.

import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/widgets.dart';

/// 켜짐 = 받은 글자 그대로 · 꺼짐 = null.
Widget? fakeKillLead(SafetyState s) =>
    s.killSwitch.active ? Text(s.killSwitch.stateLabel) : null;
