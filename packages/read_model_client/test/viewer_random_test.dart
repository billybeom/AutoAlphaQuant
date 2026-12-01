// 🆕 R311 — 무작위 글자(명령 창구 · 페어링 클라이언트가 함께 쓴다).

import 'dart:math';

import 'package:read_model_client/src/supabase/viewer_random.dart';
import 'package:test/test.dart';

void main() {
  test('16진 — 바이트마다 두 자리(작은 값도)', () {
    expect(viewerHex(_Fixed(0), 16), '00' * 16);
    expect(viewerHex(_Fixed(10), 3), '0a0a0a');
    expect(viewerHex(_Fixed(255), 2), 'ffff');
    expect(viewerHex(Random(1), 16), matches(RegExp(r'^[0-9a-f]{32}$')));
  });

  test('uuid v4 — 판 4 · 변형 RFC · 자리 8-4-4-4-12', () {
    expect(viewerUuidV4(_Fixed(0)), '00000000-0000-4000-8000-000000000000');
    expect(viewerUuidV4(_Fixed(255)), 'ffffffff-ffff-4fff-bfff-ffffffffffff');
    expect(viewerUuidV4(Random(1)), isNot(viewerUuidV4(Random(2))));
  });
}

/// 늘 같은 바이트를 준다.
final class _Fixed implements Random {
  _Fixed(this._byte);

  final int _byte;

  @override
  int nextInt(int max) {
    expect(max, 256);
    return _byte;
  }

  @override
  bool nextBool() => throw UnimplementedError();

  @override
  double nextDouble() => throw UnimplementedError();
}
