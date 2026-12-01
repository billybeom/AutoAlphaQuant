// 시험 도우미 — 주기 예약을 손으로 울리는 시계(🆕 R294 · 🆕 R310 짝 시험도 쓴다 — 이 파일로 옮김).

import 'dart:async';

import 'package:test/test.dart';

/// [ViewerReadSource.watch] 의 주기 예약만 손으로 울린다(실시간 · 기계 속도와 무관) — 그 밖 타이머 = 진짜.
final class PollClock {
  final Duration interval = const Duration(seconds: 15);
  final List<PollTimer> _all = <PollTimer>[];

  /// 살아 있는 예약.
  List<PollTimer> get active => <PollTimer>[
    for (final PollTimer t in _all)
      if (t.isActive) t,
  ];

  Future<void> run(Future<void> Function() body) => runZoned(
    body,
    zoneSpecification: ZoneSpecification(
      createTimer:
          (
            Zone self,
            ZoneDelegate parent,
            Zone zone,
            Duration d,
            void Function() f,
          ) {
            if (d != interval) return parent.createTimer(zone, d, f);
            final PollTimer t = PollTimer(f);
            _all.add(t);
            return t;
          },
    ),
  );
}

/// 손으로 울리는 예약.
final class PollTimer implements Timer {
  PollTimer(this._f);

  final void Function() _f;

  @override
  bool isActive = true;

  @override
  int get tick => 0;

  @override
  void cancel() => isActive = false;

  void fire() {
    expect(isActive, isTrue);
    isActive = false;
    _f();
  }
}
