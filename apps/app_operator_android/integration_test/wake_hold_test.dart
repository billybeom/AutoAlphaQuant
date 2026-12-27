// R438(리뷰 4차 F3) 에뮬레이터 확인 — 깨어남 둘이 겹칠 때 뒤 깨어남이 도는 동안에도 CPU 를 붙잡고 있나(실제 정확 알람 · 실제 FGS · 실제 줄).
//   ① 같은 시각 알람 둘 ② 앞 깨어남이 도는 사이 온 알람 ③ 셈이 어긋나지 않나(남는 idle 뒤의 깨어남 하나).
//
// 🔴 로컬 실측용(CI 밖 — 기기가 있어야 돈다) · 키 · 계좌 · 원장 · 바깥 망 0(처리기 = 시험이 넣은 기다림뿐 · 잡 알람 0).
// 실행: `flutter test integration_test/wake_hold_test.dart -d emulator-5554`(약 1분) — 기기가 본 것은 끝난 뒤 바깥에서
//   `adb -s emulator-5554 shell dumpsys power`(Wake Lock Log 의 `aaq:wake`).

import 'package:app_operator_android/platform/platform.dart';
import 'package:core_engine/core_engine.dart'
    show Market, frozenExchangeCalendar;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:trading_runtime/trading_runtime.dart'
    show JobCalendars, JobSpec;

const MethodChannel _ops = MethodChannel(OperatorChannelNames.ops);

/// 지금 CPU 를 붙잡고 있나(Kotlin 이 말한 사실).
Future<bool> _held() async =>
    (await _ops.invokeMapMethod<String, Object?>('diagnose'))!['wakeHeld']! ==
    true;

Future<void> _until(bool Function() done, String what) async {
  for (int i = 0; i < 400 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  expect(done(), isTrue, reason: what);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  final List<AlarmItem> plan = <AlarmItem>[];
  final Map<String, bool> heldIn = <String, bool>{};
  final List<String> ended = <String>[];
  Duration work = const Duration(seconds: 1);
  late final OperatorEngineHost host;

  Future<void> alarms(Map<String, Duration> after) async {
    final DateTime now = DateTime.now().toUtc();
    plan
      ..clear()
      ..addAll(<AlarmItem>[
        for (final MapEntry<String, Duration> e in after.entries)
          AlarmItem(tag: e.key, atUtc: now.add(e.value)),
      ]);
    await host.rearm();
  }

  setUpAll(() async {
    host = OperatorEngineHost(
      ops: AndroidOps(),
      calendars: JobCalendars(
        kr: frozenExchangeCalendar(Market.kr),
        us: frozenExchangeCalendar(Market.us),
      ),
      channelNames: kOpsChannelNames,
      specs: const <JobSpec>[],
      extraAlarms: () => <AlarmItem>[
        for (final AlarmItem i in plan)
          if (i.atUtc.isAfter(DateTime.now().toUtc())) i,
      ],
      onWake: (WakeEvent e) async {
        await Future<void>.delayed(work);
        // 일이 끝나 갈 때 잰다 — 앞 깨어남의 idle 은 이 일이 시작하기 앞에 갔다.
        final String at = e.tag ?? e.reason.wire;
        heldIn[at] = await _held();
        ended.add(at);
        // ignore: avoid_print
        print('IT_R438_HELD $at ${heldIn[at]}');
      },
    );
    await host.start();
    await _until(() => ended.contains('start'), '서비스 시작 깨어남');
    await Future<void>.delayed(const Duration(seconds: 1));
  });

  tearDownAll(() async {
    plan.clear();
    await host.rearm();
  });

  test('🔴 ① 같은 시각 알람 둘 — 뒤 깨어남이 도는 동안에도 붙잡고 있다 · 둘 다 끝나면 놓는다', () async {
    expect(await _held(), isFalse, reason: '시작 깨어남이 끝났다');
    await alarms(<String, Duration>{
      'same-1': const Duration(seconds: 6),
      'same-2': const Duration(seconds: 6),
    });
    await _until(
      () => ended.contains('same-1') && ended.contains('same-2'),
      '알람 둘',
    );
    expect(heldIn['same-1'], isTrue);
    expect(heldIn['same-2'], isTrue);
    await Future<void>.delayed(const Duration(seconds: 1));
    expect(await _held(), isFalse, reason: '남은 깨어남이 없다');
  });

  test('🔴 ② 앞 깨어남이 도는 사이 온 알람 — 그 알람의 일이 도는 동안 붙잡고 있다', () async {
    work = const Duration(seconds: 4);
    await alarms(<String, Duration>{
      'early': const Duration(seconds: 5),
      'during': const Duration(seconds: 7),
    });
    await _until(() => ended.contains('during'), '도는 사이 온 알람');
    expect(ended.sublist(ended.length - 2), <String>['early', 'during']);
    expect(heldIn['early'], isTrue);
    expect(heldIn['during'], isTrue);
    await Future<void>.delayed(const Duration(seconds: 1));
    expect(await _held(), isFalse);
  });

  test('③ 깨어남 없는 idle 이 와도 셈이 어긋나지 않는다 — 다음 하나를 붙잡고 · 끝나면 놓는다', () async {
    work = const Duration(seconds: 1);
    await AndroidOps().idle();
    await AndroidOps().idle();
    expect(await _held(), isFalse);
    await alarms(<String, Duration>{'alone': const Duration(seconds: 5)});
    await _until(() => ended.contains('alone'), '알람 하나');
    expect(heldIn['alone'], isTrue);
    await Future<void>.delayed(const Duration(seconds: 1));
    expect(await _held(), isFalse);
  });
}
