// 🆕 D9f2c — X1 옛 폰 넘김 QR 칸 — 슬롯 `X1_TICKET_QR_DISPLAY` 에 조립 앱이 끼운다(설계 13 §8 R355 · 01 §8 미결 374 ⓑ ⓕ ·
// 플랫폼 몫 = D9f2b2b 받기 스캔 칸 `X1ReceiveScanField` 선례 · 계약 0줄).
//
// 🔴 이 폰 메모리에 티켓이 있고 지금 < 만료 = QR 그림(`QrCodeView` · 페이로드 = 그림으로만 — 키 · 의미 글자 · 로그 0) ·
//    없음(앱을 다시 열었다) · 만료 = 사실 한 줄 · 둘 다 «QR 다시 받기»(같은 `device_retire` · 새 논스 · 만료를 덮는다) + 결과 한 줄.
// 🔴 지금 = 신뢰 시각(없으면 이 폰 시각) — 가리기만(유효 판정 = 서버 · 새 폰이 읽을 때) · 만료 시각에 그림을 내린다(한 번 타이머).
// 🔴 캡처 막기 = `SecureScope`(경로 `x1Migration` 도 이미 막힘 — 겹쳐도 깊이를 센다) · 글자 = 엔진 `X1ScreenTexts`.
// 🔴 누르는 동안 버튼 잠금(겹쳐 누름 0) · 동작은 던지지 않는다(`OperatorX1Plan.reissue` · 그래도 던지면 «끝나지 않음»).

import 'dart:async';

import 'package:core_engine/core_engine.dart' show X1ScreenTexts;
import 'package:domain_contracts/domain_contracts.dart' show UiLevel;
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../app/operator_x1_plan.dart' show X1HeldTicket, X1TicketOutcome;
import '../app/secure_screen.dart' show SecureScope, SecureScreen;
import 'qr_code_view.dart' show QrCodeView;

/// 넘김 QR 칸.
class X1TicketQrField extends StatefulWidget {
  /// 만든다 — [now] = 가리기용 지금(신뢰 시각 · 없으면 이 폰 시각).
  const X1TicketQrField({
    super.key,
    required this.held,
    required this.reissue,
    required this.secure,
    required this.now,
  });

  /// 이 폰 메모리의 티켓.
  final ValueListenable<X1HeldTicket?> held;

  /// QR 다시 받기.
  final Future<X1TicketOutcome> Function() reissue;

  /// 캡처 막기.
  final SecureScreen secure;

  /// 지금(UTC).
  final DateTime Function() now;

  @override
  State<X1TicketQrField> createState() => _X1TicketQrFieldState();
}

class _X1TicketQrFieldState extends State<X1TicketQrField> {
  bool _busy = false;
  X1TicketOutcome? _result;
  Timer? _expiry;

  @override
  void initState() {
    super.initState();
    widget.held.addListener(_changed);
    _arm();
  }

  @override
  void didUpdateWidget(X1TicketQrField old) {
    super.didUpdateWidget(old);
    if (!identical(old.held, widget.held)) {
      old.held.removeListener(_changed);
      widget.held.addListener(_changed);
      _arm();
    }
  }

  @override
  void dispose() {
    widget.held.removeListener(_changed);
    _expiry?.cancel();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    setState(_arm);
  }

  // 만료 시각에 한 번 다시 그린다(그림을 내린다).
  void _arm() {
    _expiry?.cancel();
    _expiry = null;
    final X1HeldTicket? h = widget.held.value;
    if (h == null) return;
    final Duration left = h.ticket.expiresAtUtc.difference(widget.now());
    if (left <= Duration.zero) return;
    _expiry = Timer(left, () {
      if (mounted) setState(_arm);
    });
  }

  Future<void> _reissue() async {
    setState(() => _busy = true);
    X1TicketOutcome r;
    try {
      r = await widget.reissue();
    } on Object {
      r = (level: UiLevel.blocked, text: X1ScreenTexts.ticketReissueUnfinished);
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _result = r;
    });
  }

  @override
  Widget build(BuildContext context) {
    final X1HeldTicket? h = widget.held.value;
    final bool show = h != null && widget.now().isBefore(h.ticket.expiresAtUtc);
    final X1TicketOutcome? r = _result;
    return SecureScope(
      screen: widget.secure,
      child: Column(
        key: const Key('x1-ticket-qr'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (show)
            Center(
              child: QrCodeView(
                key: const Key('x1-ticket-qr-code'),
                data: h.ticket.toPayload(),
                semanticLabel: X1ScreenTexts.ticketQrLabel,
                size: 260,
              ),
            )
          else
            Text(
              h == null
                  ? X1ScreenTexts.ticketNotHeld
                  : X1ScreenTexts.ticketExpired,
              key: const Key('x1-ticket-qr-fact'),
            ),
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: OutlinedButton(
              key: const Key('x1-ticket-qr-reissue'),
              onPressed: _busy ? null : _reissue,
              child: const Text(X1ScreenTexts.ticketReissueButton),
            ),
          ),
          if (r != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(r.text, key: const Key('x1-ticket-qr-result')),
            ),
        ],
      ),
    );
  }
}
