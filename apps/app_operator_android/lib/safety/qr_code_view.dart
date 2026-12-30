// 🆕 D9f2c — QR 그림 칸(설계 13 §8 R355 · 01 §8 미결 374 ⓕ · 342 ⓓ 권고 — S06 페어링 QR 도 이 칸을 그대로 쓴다).
//
// 🔴 인코더 = 순수 Dart `qr` 4.0.1(BSD-3-Clause · 의존 `meta` 하나 · 플랫폼 채널 0 — 실린 글자가 채널을 건너지 않는다) ·
//    그림 = 이 앱 `CustomPainter`(바깥 그림 묶음 0).
// 🔴 실린 글자(비밀일 수 있다 — X1 넘김 티켓 · 페어링 코드)는 키 · 의미(semantics) 글자 · 진단 문자열 어디에도 싣지 않는다 — 그림만.
// 🔴 오류 정정 = M(약 15% · 화면 반사 · 긁힘 견딤과 칸 크기의 중간) · 조용한 띠 = 4칸(규격 최소) ·
//    흰 바탕 위 검정 고정(어두운 테마여도 뒤집지 않는다 — 뒤집힌 QR 을 못 읽는 스캐너가 있다).
// 🔴 못 담는 길이 = 그림 0 + 키 `qr-code-too-long`(던지지 않는다 · 칸 주인이 사실 문장을 낸다).

import 'package:flutter/material.dart';
import 'package:qr/qr.dart';

/// 조용한 띠 칸 수(QR 규격 최소).
const int kQrQuietModules = 4;

/// 글자 → QR 칸 그림판(오류 정정 M). 못 담는 길이면 null(던지지 않는다).
QrImage? qrImageOf(String data) {
  try {
    return QrImage(
      QrCode(
        payload: QrPayload.fromString(data),
        errorCorrectLevel: QrErrorCorrectLevel.medium,
      ),
    );
  } on InputTooLongException {
    return null;
  }
}

/// QR 그림 칸.
class QrCodeView extends StatelessWidget {
  /// 만든다 — [data] 는 그림으로만 쓴다(키 · 의미 글자 0).
  const QrCodeView({
    super.key,
    required this.data,
    required this.semanticLabel,
    this.size = 240,
  });

  /// 실을 글자(비밀일 수 있다).
  final String data;

  /// 읽어 주기 글자(실린 글자가 아닌 칸 이름 — 예 «넘김 QR»).
  final String semanticLabel;

  /// 한 변 길이(논리 픽셀 · 조용한 띠 포함).
  final double size;

  @override
  Widget build(BuildContext context) {
    final QrImage? image = qrImageOf(data);
    if (image == null) {
      return const SizedBox.shrink(key: Key('qr-code-too-long'));
    }
    return Semantics(
      label: semanticLabel,
      image: true,
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(
          key: const Key('qr-code'),
          painter: QrModulesPainter(image),
        ),
      ),
    );
  }
}

/// QR 칸을 흰 바탕 위 검정 네모로 그린다(조용한 띠 [kQrQuietModules] 포함).
class QrModulesPainter extends CustomPainter {
  /// 만든다.
  QrModulesPainter(this.image);

  /// 그릴 칸.
  final QrImage image;

  @override
  void paint(Canvas canvas, Size size) {
    final int n = image.moduleCount;
    final int total = n + 2 * kQrQuietModules;
    final double side = size.shortestSide;
    final double cell = side / total;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, side, side),
      // style-ok: QR 은 카메라가 읽는 흑백 — 어두운 모드에서도 뒤집지 않는다
      Paint()..color = const Color(0xFFFFFFFF),
    );
    final Paint dark = Paint()
      // style-ok: QR 은 카메라가 읽는 흑백 — 어두운 모드에서도 뒤집지 않는다
      ..color = const Color(0xFF000000)
      ..isAntiAlias = false;
    for (int r = 0; r < n; r++) {
      for (int c = 0; c < n; c++) {
        if (!image.isDark(r, c)) continue;
        canvas.drawRect(
          Rect.fromLTWH(
            (c + kQrQuietModules) * cell,
            (r + kQrQuietModules) * cell,
            cell,
            cell,
          ),
          dark,
        );
      }
    }
  }

  @override
  bool shouldRepaint(QrModulesPainter oldDelegate) =>
      !identical(oldDelegate.image, image);
}
