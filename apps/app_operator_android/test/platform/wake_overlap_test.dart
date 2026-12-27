// R438(리뷰 4차 F3) — 겹친 깨어남: 어떤 알람이 겹치나 · 겹쳤을 때 무엇이 뒤 깨어남에 남나 · Kotlin 이 세는 깨어남 수의 짝(`idle` 한 번씩).
//
// 🔵 잡는 것: ① 같은 시각에 걸리는 알람 = 매월 첫 거래일 08:00 의 둘뿐(2027년 전체) ② 그날은 **앞 깨어남이 둘 다 돌린다**(뒤 깨어남에는 돌릴
//    회차가 없다) ③ 정해진 시각 앞에 시작한 깨어남이 도는 사이 알람이 오면 회차는 **뒤 깨어남 몫**이다 = CPU 를 놓으면 안 되는 자리
//    ④ Kotlin 이 건넨 깨어남마다 `idle` 이 꼭 한 번(처리가 던져도 · 재무장이 던져도) — Kotlin 은 그 수로 CPU 를 놓을 때를 안다.
// 🔴 CPU 를 실제로 붙잡고 있나는 기기에서만 보인다 = `integration_test/wake_hold_test.dart`.

import 'dart:async';

import 'package:app_operator_android/engine/wake_plan.dart';
import 'package:app_operator_android/platform/platform.dart';
import 'package:core_engine/core_engine.dart'
    show Market, frozenExchangeCalendar;
import 'package:domain_contracts/domain_contracts.dart' show TradeDate;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trading_runtime/trading_runtime.dart';

const MethodChannel _ch = MethodChannel(OperatorChannelNames.ops);

final JobCalendars _cals = JobCalendars(
  kr: frozenExchangeCalendar(Market.kr),
  us: frozenExchangeCalendar(Market.us),
);

/// KST 벽시계 → UTC.
DateTime _kst(int y, int m, int d, int h, [int min = 0, int s = 0]) =>
    DateTime.utc(y, m, d, h, min, s).subtract(const Duration(hours: 9));

/// [nowUtc] 에 시작한 깨어남이 돌릴 잡(그 시각 앞의 회차는 모두 돌았다고 본다).
List<String> _runAt(DateTime nowUtc, DateTime doneBeforeUtc) => planWake(
  nowUtc: nowUtc,
  cals: _cals,
  doneSessions: (String job, TradeDate from) => const <TradeDate>[],
  notBeforeUtc: doneBeforeUtc,
).runNow.map((JobOccurrence o) => o.spec.job).toList();

Future<void> _wakeFromNative(String tag, int firedAtMs) async {
  await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .handlePlatformMessage(
        OperatorChannelNames.ops,
        const StandardMethodCodec().encodeMethodCall(
          MethodCall('onWake', <String, Object?>{
            'reason': 'alarm',
            'tag': tag,
            'firedAtMs': firedAtMs,
          }),
        ),
        (_) {},
      );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('① 같은 시각에 걸리는 알람 = 매월 첫 거래일 08:00 의 계절 판정 · 월 리밸런싱뿐(2027년 전체)', () {
    final Map<DateTime, List<String>> at = <DateTime, List<String>>{};
    for (final JobSpec s in kJobTable) {
      for (final JobOccurrence o in occurrencesBetween(
        s,
        _cals,
        _kst(2026, 12, 31, 23, 59),
        _kst(2027, 12, 31, 23, 59),
        onUnplannable: () {}, // 앱에 든 달력의 끝(2027-12-31) — 그때까지의 회차는 다 온다.
      )) {
        (at[o.scheduledUtc] ??= <String>[]).add(s.job);
      }
    }
    final Map<DateTime, List<String>> shared = Map<DateTime, List<String>>.of(
      at,
    )..removeWhere((DateTime _, List<String> jobs) => jobs.length == 1);
    expect(shared, hasLength(12), reason: '한 달에 한 번');
    for (final MapEntry<DateTime, List<String>> e in shared.entries) {
      expect(kstTimeOfDay(e.key), const Duration(hours: 8));
      expect(
        e.value,
        unorderedEquals(<String>['seasonal_a', 'monthly_rebalance']),
      );
    }
    expect(shared.keys, contains(_kst(2027, 1, 4, 8)));
    expect(shared.keys, contains(_kst(2027, 2, 1, 8)));
  });

  test('② 08:00 의 둘은 앞 깨어남이 모두 돌린다 — 뒤 깨어남에는 돌릴 회차가 남지 않는다', () {
    final DateTime at = _kst(2027, 2, 1, 8);
    expect(
      _runAt(at.add(const Duration(milliseconds: 40)), _kst(2027, 2, 1, 7, 45)),
      <String>['monthly_rebalance', 'seasonal_a'],
    );
  });

  test('🔴 ③ 정해진 시각 앞에 시작한 깨어남은 그 회차를 돌리지 않는다 — 도는 사이 온 알람의 깨어남 몫이다', () {
    final DateTime before = _kst(2027, 2, 1, 8, 45);
    expect(_runAt(_kst(2027, 2, 1, 9, 9, 58), before), isEmpty);
    expect(_runAt(_kst(2027, 2, 1, 9, 10), before), <String>['kr_order']);
  });

  group('🔴 ④ Kotlin 이 건넨 깨어남마다 idle 한 번', () {
    late List<String> log;
    late bool armThrows;

    setUp(() {
      log = <String>[];
      armThrows = false;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_ch, (MethodCall c) async {
            switch (c.method) {
              case 'arm' when armThrows:
                throw PlatformException(code: 'x');
              case 'arm':
                return true;
              case 'idle':
                log.add('idle');
                return null;
              default:
                return null;
            }
          });
    });
    tearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_ch, null),
    );

    Future<OperatorEngineHost> started(WakeHandler onWake) async {
      final OperatorEngineHost h = OperatorEngineHost(
        ops: AndroidOps(),
        calendars: _cals,
        channelNames: kOpsChannelNames,
        nowUtc: () => _kst(2027, 2, 1, 9, 10),
        onWake: onWake,
      );
      await h.start();
      return h;
    }

    test(
      '겹친 둘 — 앞 것의 idle 은 뒤 것이 시작하기 앞에 온다(그래서 하나만 세면 뒤 것이 맨몸이 된다)',
      () async {
        final Completer<void> gate = Completer<void>();
        await started((WakeEvent e) async {
          log.add('start ${e.tag}');
          if (e.tag == 'a') await gate.future;
          log.add('end ${e.tag}');
        });
        await _wakeFromNative('a', 1);
        await _wakeFromNative('b', 2);
        await pumpEventQueue();
        expect(log, <String>['start a']);
        gate.complete();
        await pumpEventQueue();
        expect(log, <String>[
          'start a',
          'end a',
          'idle',
          'start b',
          'end b',
          'idle',
        ]);
      },
    );

    test('처리가 던져도 · 재무장이 던져도 한 번씩', () async {
      await started((WakeEvent e) async => throw StateError('x'));
      await _wakeFromNative('a', 1);
      await pumpEventQueue();
      expect(log, <String>['idle']);
      armThrows = true;
      // 재무장의 오류는 지금처럼 줄 밖으로 나간다(R261) — 여기서는 셈만 본다.
      final List<Object> thrown = <Object>[];
      await runZonedGuarded(() async {
        await _wakeFromNative('b', 2);
        await _wakeFromNative('c', 3);
        await pumpEventQueue();
      }, (Object e, StackTrace _) => thrown.add(e));
      expect(log, <String>['idle', 'idle', 'idle']);
      expect(thrown, everyElement(isA<PlatformException>()));
      expect(thrown, isNotEmpty);
    });

    test('화면 깨어남 · 명령 당김은 세지 않는다(Kotlin 이 건넨 것이 아니다)', () async {
      final OperatorEngineHost h = await started((_) async {});
      await h.wakeNow();
      await h.pullNow();
      expect(log, isEmpty);
    });
  });
}
