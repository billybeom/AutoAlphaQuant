// 🆕 R493 — «안내만 받기» 모의 한 해(시험 받침 = `sim_advisory_phone.dart`) · `AAQ_SIM_FULL_YEAR=1` 일 때만 돈다.

import 'dart:io';

import 'package:app_operator_android/engine/operations_loader.dart';
import 'package:app_operator_android/platform/human_inputs_loader.dart';
import 'package:core_engine/core_engine.dart' show OperationsConfig;

import 'package:data_sync/data_sync.dart' show P0sHumanDecision;

import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';

import 'sim_advisory_phone.dart';
import 'support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late OperationsConfig ops;
  late P0sHumanDecision human;
  setUpAll(() async {
    ops = await loadOperationsConfig(rootBundle);
    human = await loadP0sHumanDecision(rootBundle);
  });
  tearDownAll(deleteTempDirs);

  Future<AdvisoryPhone> opened(
    DateTime at, {
    String cash = '10,000,000',
    OperatingMode mode = OperatingMode.advisory,
    Future<void> Function(AdvisoryPhone p)? person,
  }) async {
    final AdvisoryPhone p = AdvisoryPhone(ops, human, at)..person = person;
    await p.open(cash, mode);
    return p;
  }

  group('한 해 전체', () {
    for (final (String name, DateTime at, DateTime end)
        in <(String, DateTime, DateTime)>[
          ('12월에 시작', kst(2026, 12, 29, 8, 40), kst(2027, 11, 30, 21, 0)),
          ('9월에 시작(계절 A)', kst(2026, 9, 28, 8, 40), kst(2027, 9, 1, 21, 0)),
        ]) {
      test('🔴 다 따르는 사람의 보유가 자동 매매와 거의 같다 — $name', () async {
        final AdvisoryPhone p = await opened(
          at,
          cash: '20,000,000',
          person: followsAll,
        );
        final AdvisoryPhone auto = await opened(
          at,
          cash: '20,000,000',
          mode: OperatingMode.autoTrade,
        );
        await p.alarmsUntil(end);
        await auto.alarmsUntil(end);
        stdout.writeln(
          <Object?>[
            ...p.advices(),
            '자동',
            ...auto.orders(),
            p.held(),
            auto.held(),
            alertsOf(p),
            alertsOf(auto),
            p.weights(),
            auto.weights(),
            p.seasonal(),
          ].join('\n'),
        );
        expect(auditAdvisory(p, openedOn: isoDay(kstOf(at))), isEmpty);
        expect(p.seasonal(), auto.seasonal());
        expect(p.weights(), isNotEmpty);
        expect(p.weights(), auto.weights());
        // 파는 달이 정말 들어 있고, 따른 사람에게는 못 다 적은 안내가 없다.
        expect(p.advices("a.side = 'SELL'"), isNotEmpty);
        expect(p.advices("a.status <> 'FILLED'"), isEmpty);
        expect(p.held().keys, auto.held().keys);
      }, timeout: Timeout.none);
    }
  }, skip: kSkipFullYear);
}
