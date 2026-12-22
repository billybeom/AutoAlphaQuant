// 🆕 R370 — 시험용 신뢰 시각: 기준점이 이미 선 시계(서버 = 이 기계의 벽시계 · 연습). 망 0.

import 'dart:io';

import 'package:app_viewer_ios/viewer_shell.dart' show ViewerDeviceClock;
import 'package:read_model_client/read_model_client.dart'
    show ViewerServerClock;

/// 기준점이 선 신뢰 시각 — 신선도가 «모름»으로 덮이지 않게(화면 · 게이트를 보는 시험).
ViewerServerClock anchoredClock() {
  const ViewerDeviceClock wall = ViewerDeviceClock();
  final ViewerServerClock clock = ViewerServerClock(wall: wall);
  final Duration at = clock.monotonicNow();
  final bool anchored = clock.observe(
    statusCode: 200,
    dateHeader: HttpDate.format(wall.nowUtc()),
    sentAt: at,
    receivedAt: at,
  );
  if (!anchored) throw StateError('test clock was not anchored');
  return clock;
}
