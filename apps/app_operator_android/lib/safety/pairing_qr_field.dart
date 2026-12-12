// 🆕 미결 342 ⓒⓓ — S06 조회 기기 연결 QR 칸 — 슬롯 `PAIRING_QR_DISPLAY` 에 조립 앱이 끼운다(설계 13 §8 R358 · 05 S06 ·
// 01 §29 K15 · K16 · 그림 = R355 `QrCodeView` 재사용 · 새 의존 0 · X1 넘김 QR 칸 `X1TicketQrField` 선례).
//
// 🔴 이 폰 메모리의 티켓(`OperatorPairing.ticket`)이 있고 지금 < 서버 만료 = QR 그림(실린 글자 = `PairingQrPayload.encode()` — 그림으로만 ·
//    키 · 의미 글자 · 로그 · 클립보드 0) · 없음 · 만료 = 사실 한 줄(엔진 `PairingTicketCardTexts.qrGone`) — 발급 버튼 = 카드(엔진 VM).
// 🔴 지금 = 신뢰 시각(모르면 이 폰 시각) — 가리기만(유효 판정 = 서버가 클레임 때) · 만료 시각에 그림을 내린다(한 번 타이머 —
//    처리기 타이머가 티켓을 버려도 · 늦어도 이 칸은 제때 내린다).
// 🔴 캡처 막기 = `SecureScope`(S06 라우트도 이미 막힘 — 겹쳐도 깊이를 센다) · 만료 글자 = 카드(엔진 `pairingExpiresText`)가 낸다.

import 'dart:async';

import 'package:core_engine/core_engine.dart' show PairingTicketCardTexts;
import 'package:data_sync/data_sync.dart' show PairingTicket;
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../app/secure_screen.dart' show SecureScope, SecureScreen;
import 'qr_code_view.dart' show QrCodeView;

/// S06 조회 기기 연결 QR 칸.
class PairingQrField extends StatefulWidget {
  /// 만든다 — [ticket] = 처리기의 메모리 티켓 · [now] = 가리기용 지금(신뢰 시각 · 모르면 이 폰 시각).
  const PairingQrField({
    super.key,
    required this.ticket,
    required this.secure,
    required this.now,
  });

  /// 이 폰 메모리의 티켓.
  final ValueListenable<PairingTicket?> ticket;

  /// 캡처 막기.
  final SecureScreen secure;

  /// 지금(UTC).
  final DateTime Function() now;

  @override
  State<PairingQrField> createState() => _PairingQrFieldState();
}

class _PairingQrFieldState extends State<PairingQrField> {
  Timer? _expiry;

  @override
  void initState() {
    super.initState();
    widget.ticket.addListener(_changed);
    _arm();
  }

  @override
  void didUpdateWidget(PairingQrField old) {
    super.didUpdateWidget(old);
    if (!identical(old.ticket, widget.ticket)) {
      old.ticket.removeListener(_changed);
      widget.ticket.addListener(_changed);
      _arm();
    }
  }

  @override
  void dispose() {
    widget.ticket.removeListener(_changed);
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
    final PairingTicket? t = widget.ticket.value;
    if (t == null) return;
    final Duration left = t.expiresAtUtc.difference(widget.now().toUtc());
    if (left <= Duration.zero) return;
    _expiry = Timer(left, () {
      if (mounted) setState(_arm);
    });
  }

  @override
  Widget build(BuildContext context) {
    final PairingTicket? t = widget.ticket.value;
    final bool show = t != null && t.liveAt(widget.now());
    return SecureScope(
      screen: widget.secure,
      child: Center(
        key: const Key('pairing-qr'),
        child: show
            ? QrCodeView(
                key: const Key('pairing-qr-code'),
                data: t.payload.encode(),
                semanticLabel: PairingTicketCardTexts.qrLabel,
                size: 260,
              )
            : const Text(
                PairingTicketCardTexts.qrGone,
                key: Key('pairing-qr-fact'),
              ),
      ),
    );
  }
}
