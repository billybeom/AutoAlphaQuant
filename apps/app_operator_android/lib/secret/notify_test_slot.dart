// 🆕 R307 — o_09 진행 중 조립 칸(슬롯 `SECRET_NOTIFY_TEST` · 설계 13 §8 R307 · 계약 v1.48 01 §56 K452) — 보낸 시각 · 다시 보내기.
//
// 🔴 값 칸 0(키 · 핑 주소를 보이지도 받지도 않는다 — 시험 알림은 o_10 에 저장한 키로 보낸다).
// 🔴 «다시 보내기» = 보내기와 같은 동작(`connectionTest{target: NOTIFY_CHANNEL}` — 엔진이 완성한 id · 인자 그대로) · 결과 글자 = 동작 결과 ·
//    끝나면 단계를 다시 읽는다([onSettled]). 받음 확인 = 상세의 검증 단추(`notifyTestConfirm{}`) — 이 칸은 확인하지 않는다.
// 🔴 보낸 시각 = 진척 기록 시각(진행 중으로 적은 때 · 망 0) · 모름 = 시각 줄 없음.

import 'package:core_engine/core_engine.dart' show kstMinuteText;
import 'package:domain_contracts/domain_contracts.dart'
    show
        ActionResult,
        ConnectionTargetCodes,
        OnboardingAction,
        SettingsActionId;
import 'package:flutter/material.dart';

/// 🔴 이 칸의 글자(조립 앱 몫 — 계약 VM 밖의 플랫폼 칸).
abstract final class NotifyTestSlotLabels {
  /// 보낸 시각 줄.
  static String sentAt(DateTime utc) => '시험 알림을 보낸 시각: ${kstMinuteText(utc)}';

  /// 다시 보내기.
  static const String resend = '다시 보내기';
}

/// «다시 보내기» 동작(보내기와 같은 동작 · K452).
const OnboardingAction kNotifyTestResend = OnboardingAction(
  id: SettingsActionId.connectionTest,
  args: <String, String>{'target': ConnectionTargetCodes.notifyChannel},
  label: NotifyTestSlotLabels.resend,
);

/// o_09 진행 중 조립 칸.
class NotifyTestSlot extends StatefulWidget {
  /// 만든다.
  const NotifyTestSlot({
    super.key,
    required this.sentAt,
    required this.run,
    required this.onSettled,
  });

  /// 보낸 시각(진척 기록 · 모름 = null · 망 0).
  final DateTime? Function() sentAt;

  /// 동작 실행(null = 동작 없음 → 버튼 부재).
  final Future<ActionResult> Function(OnboardingAction action)? run;

  /// 동작이 끝났다(단계 다시 읽기).
  final VoidCallback onSettled;

  @override
  State<NotifyTestSlot> createState() => _NotifyTestSlotState();
}

class _NotifyTestSlotState extends State<NotifyTestSlot> {
  ActionResult? _result;
  bool _busy = false;

  Future<void> _resend() async {
    final Future<ActionResult> Function(OnboardingAction)? run = widget.run;
    if (run == null || _busy) return;
    setState(() => _busy = true);
    ActionResult? r;
    try {
      r = await run(kNotifyTestResend);
    } on Object {
      r = null;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _result = r;
    });
    widget.onSettled();
  }

  @override
  Widget build(BuildContext context) {
    DateTime? at;
    try {
      at = widget.sentAt();
    } on Object {
      at = null;
    }
    final ActionResult? r = _result;
    return Column(
      key: const Key('m4-notify-test'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (at != null)
          Text(
            NotifyTestSlotLabels.sentAt(at),
            key: const Key('m4-notify-test-sent'),
          ),
        if (widget.run != null)
          TextButton(
            key: const Key('m4-notify-test-resend'),
            onPressed: _busy ? null : _resend,
            child: const Text(NotifyTestSlotLabels.resend),
          ),
        if (r != null)
          Text(r.headline, key: const Key('m4-notify-test-result')),
      ],
    );
  }
}
