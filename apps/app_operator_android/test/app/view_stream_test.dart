// 🆕 R315(설계 13 §8 · 01 §8 미결 295) — 화면 상태를 따라가는 흐름: 원천을 만들다 던져도(원장 거부 등) 바로 오류로 낸다 — 다음 주기까지
// «불러오는 중»으로 굳지 않는다 · 화면 상태가 바뀌면 다시 선다.

import 'dart:async';

import 'package:app_operator_android/app/operator_view.dart';
import 'package:app_operator_android/app/view_stream.dart';
import 'package:domain_contracts/domain_contracts.dart'
    show FeatureFlags, OperatingMode, RunMode;
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  late Database db;
  setUp(() => db = sqlite3.openInMemory());
  tearDown(() => db.close());

  OperatorView view(String hash) => OperatorView(
    db: db,
    flags: FeatureFlags(
      satelliteEnabled: false,
      webViewerEnabled: false,
      calendarEnabled: false,
      runMode: RunMode.simInternal,
      operatingMode: OperatingMode.autoTrade,
      configHash: hash,
    ),
  );

  test(
    '🔴 원천을 만들다 던지면 바로 오류 하나 · 존(zone) 미처리 오류 0 → 화면 상태가 바뀌면 다시 선다',
    () async {
      final ValueNotifier<OperatorView?> v = ValueNotifier<OperatorView?>(
        view('a'),
      );
      addTearDown(v.dispose);
      final List<Object> errors = <Object>[];
      final List<int> values = <int>[];
      final List<Object> uncaught = <Object>[];
      StreamSubscription<int>? sub;
      runZonedGuarded(() {
        sub = followView<int>(
          view: v,
          changes: (OperatorView o) => o.flags.configHash == 'a'
              ? throw StateError('거부')
              : Stream<int>.value(7),
          now: (OperatorView _) => 0,
          tick: const Duration(hours: 1),
          noView: () => StateError('없음'),
        ).listen(values.add, onError: errors.add);
      }, (Object e, StackTrace _) => uncaught.add(e));
      await pumpEventQueue();
      expect(errors.single, isA<StateError>());
      expect(values, isEmpty);
      v.value = view('b');
      await pumpEventQueue();
      expect(values, <int>[7]);
      expect(errors, hasLength(1));
      expect(uncaught, isEmpty);
      await sub?.cancel();
    },
  );
}
