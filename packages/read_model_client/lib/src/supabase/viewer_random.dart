// 🆕 R311 — 무작위 글자(명령 창구 · 페어링 클라이언트가 함께 쓴다 · 원천 = 부르는 쪽의 [Random] — 실물은 `Random.secure()`).

import 'dart:math';

/// 16진 글자([bytes] 바이트).
String viewerHex(Random r, int bytes) => <String>[
  for (int i = 0; i < bytes; i++)
    r.nextInt(256).toRadixString(16).padLeft(2, '0'),
].join();

/// uuid v4(무작위 · 판 4 · 변형 RFC).
String viewerUuidV4(Random r) {
  final List<int> b = <int>[for (int i = 0; i < 16; i++) r.nextInt(256)];
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final String x = b.map((int v) => v.toRadixString(16).padLeft(2, '0')).join();
  return '${x.substring(0, 8)}-${x.substring(8, 12)}-${x.substring(12, 16)}-'
      '${x.substring(16, 20)}-${x.substring(20)}';
}
