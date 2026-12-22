// 🆕 미결 294 ⓒ(설계 13 §8 R375) — 실행 묶음의 자리 — 처음 못 열어도 다시 열 수 있고 · 열리면 하나 · 붙이기는 한 번(원장은 실 SQLite).

import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_runtime_slot.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:domain_contracts/domain_contracts.dart' show LedgerFile;
import 'package:flutter_test/flutter_test.dart';

import '../engine/support.dart';

void main() {
  tearDownAll(deleteTempDirs);

  late FakeClock clock;
  late OperatorRuntime rt;
  late int opens;
  late List<OperatorRuntime> attached;

  /// 다음 열기의 결과(거부 = 까닭 · 그 밖 실패 = null 까닭의 null).
  LedgerOpenRefused? refuse;
  late bool fail;

  setUp(() {
    clock = FakeClock(kst(2026, 12, 22, 9, 0));
    final LedgerFiles files = openFiles(tempLedgerDir(), clock);
    addTearDown(files.close);
    rt = OperatorRuntime(files: files, clock: clock);
    opens = 0;
    attached = <OperatorRuntime>[];
    refuse = null;
    fail = false;
  });

  Future<OperatorRuntime?> open({
    void Function(LedgerOpenRefused refused)? onRefused,
  }) async {
    opens++;
    await Future<void>.delayed(Duration.zero);
    final LedgerOpenRefused? r = refuse;
    if (r != null) onRefused?.call(r);
    return r != null || fail ? null : rt;
  }

  OperatorRuntimeSlot slot() =>
      OperatorRuntimeSlot(open)..whenOpen(attached.add);

  test('🔴 열리면 하나 — 다시 불러도 열지 않는다 · 붙이기는 한 번', () async {
    final OperatorRuntimeSlot s = slot();
    expect(s.runtime, isNull);
    expect(await s.ensure(), same(rt));
    expect(s.runtime, same(rt));
    expect(await s.ensure(), same(rt));
    expect(opens, 1);
    expect(attached, <OperatorRuntime>[rt]);
  });

  test('🔴 거부 = 그 까닭을 던진다 · 붙이기 0 → 다음 부름이 다시 연다', () async {
    final OperatorRuntimeSlot s = slot();
    final LedgerOpenRefused r = refuse = LedgerOpenRefused(
      LedgerFile.sim,
      StateError('x'),
    );
    await expectLater(s.ensure(), throwsA(same(r)));
    await expectLater(s.ensure(), throwsA(same(r)));
    expect(opens, 2);
    expect(s.runtime, isNull);
    expect(attached, isEmpty);
    refuse = null;
    expect(await s.ensure(), same(rt));
    expect(opens, 3);
    expect(attached, <OperatorRuntime>[rt]);
  });

  test('원장이 아닌 실패 = 던진다(원장 거부라고 하지 않는다)', () async {
    final OperatorRuntimeSlot s = slot();
    fail = true;
    await expectLater(s.ensure(), throwsA(isA<StateError>()));
    expect(attached, isEmpty);
    fail = false;
    expect(await s.ensure(), same(rt));
  });

  test('🔴 겹친 부름 = 한 번만 연다 · 실패도 같은 까닭 · 그 뒤에는 다시 열 수 있다', () async {
    final OperatorRuntimeSlot s = slot();
    final LedgerOpenRefused r = refuse = LedgerOpenRefused(
      LedgerFile.sim,
      StateError('x'),
    );
    await Future.wait(<Future<void>>[
      expectLater(s.ensure(), throwsA(same(r))),
      expectLater(s.ensure(), throwsA(same(r))),
    ]);
    expect(opens, 1);
    refuse = null;
    expect(
      await Future.wait(<Future<OperatorRuntime>>[s.ensure(), s.ensure()]),
      <OperatorRuntime>[rt, rt],
    );
    expect(opens, 2);
    expect(attached, <OperatorRuntime>[rt]);
  });

  test('열린 뒤에 단 것 = 바로 한 번 · 단 차례대로', () async {
    final List<String> order = <String>[];
    final OperatorRuntimeSlot s = OperatorRuntimeSlot(open)
      ..whenOpen((_) => order.add('a'))
      ..whenOpen((_) => order.add('b'));
    await s.ensure();
    s.whenOpen((OperatorRuntime r) {
      expect(r, same(rt));
      order.add('c');
    });
    expect(order, <String>['a', 'b', 'c']);
    await s.ensure();
    expect(order, <String>['a', 'b', 'c']);
  });

  test('이미 열린 묶음(opened) = 열기 0 · 단 것은 바로', () async {
    final OperatorRuntimeSlot s = OperatorRuntimeSlot.opened(rt)
      ..whenOpen(attached.add);
    expect(attached, <OperatorRuntime>[rt]);
    expect(s.runtime, same(rt));
    expect(await s.ensure(), same(rt));
    expect(opens, 0);
  });

  test('🔴 붙이기가 던져도 원장을 다시 열지 않는다(이미 열렸다)', () async {
    final OperatorRuntimeSlot s = OperatorRuntimeSlot(open)
      ..whenOpen((_) => throw StateError('붙이기'));
    await expectLater(s.ensure(), throwsA(isA<StateError>()));
    expect(await s.ensure(), same(rt));
    expect(opens, 1);
  });
}
