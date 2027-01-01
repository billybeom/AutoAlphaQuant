// 🆕 R506(01 §8 미결 772 ⓐ · 773) — «안내만 받기»에서 며칠 늦게 적는 사람(시험 받침 = `sim_advisory_phone.dart`).
//
// 잣대 = 같은 세상에서 그날그날 적은 사람. 늦게 적어도 보유와 다음 안내가 그 사람과 같아야 한다(두 번 사라는 안내가 나오지 않는다).

import 'dart:io';

import 'package:app_operator_android/engine/operations_loader.dart';
import 'package:app_operator_android/platform/human_inputs_loader.dart';
import 'package:core_engine/core_engine.dart'
    show AdviceRecordTexts, OperationsConfig;

import 'package:data_sync/data_sync.dart' show P0sHumanDecision;

import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' show Row;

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
    Future<void> Function(AdvisoryPhone p)? person,
  }) async {
    final AdvisoryPhone p = AdvisoryPhone(ops, human, at)..person = person;
    await p.open(cash, OperatingMode.advisory);
    return p;
  }

  // [day] 에 난 안내들(화면 값).
  Future<List<AdviceItem>> issuedOn(AdvisoryPhone p, String day) async {
    final List<Row> rows = p.q(
      "SELECT advice_id FROM advice WHERE trade_date = '$day' ORDER BY rowid",
    );
    return <AdviceItem>[
      for (final Row r in rows)
        (await p.advice.findById(r['advice_id']! as String))!,
    ];
  }

  // 기록 화면이 고르게 하는 날.
  Future<List<String>> datesFor(
    AdvisoryPhone p,
    AdviceItem a,
  ) async => <String>[
    for (final TradeDateOption o
        in (await p.advice.watchManualFillFormSpec().first).tradeDateOptions)
      o.date.yyyyMmDd,
  ];

  // [day] 에 난 안내를 그날 값 · 그날 날짜로 적는다.
  Future<void> recordDay(AdvisoryPhone p, String day) async {
    for (final AdviceItem a in await issuedOn(p, day)) {
      expect(await datesFor(p, a), contains(day), reason: a.symbol);
      expect(
        a.actions.map((AdviceAction x) => x.actionId),
        contains(AdviceActionId.record),
        reason: '${a.symbol} 기록 버튼',
      );
      final CommandReceipt r = await recordAdvice(
        p,
        a,
        quantity: a.quantity,
        day: day,
      );
      expect(r.state, CommandState.executed, reason: r.stateLabel);
    }
  }

  // 열린 안내를 돈이 닿는 만큼 따른다 — 늦게 적은 달에는 한두 주의 돈이 모자랄 수 있고, 그때 화면이 할 일을 말한다.
  Future<void> followsWhatCashAllows(AdvisoryPhone p) async {
    final List<AdviceItem> open = (await p.inbox()).rows
        .where((AdviceItem a) => a.effectiveStatus == AdviceStatus.open)
        .toList();
    for (final AdviceItem a in open) {
      int n = int.parse(a.prefillQuantityText!);
      CommandReceipt r = await recordAdvice(p, a, quantity: n);
      while (r.state != CommandState.executed && n > 1) {
        expect(r.stateLabel, contains(AdviceRecordTexts.cashAfterCredit));
        n -= 1;
        r = await recordAdvice(p, a, quantity: n);
      }
      // 적었거나, 한 주도 살 돈이 없다고 말한다.
      expect(
        r.stateLabel,
        anyOf(
          AdviceRecordTexts.recorded,
          contains(AdviceRecordTexts.cashAfterCredit),
        ),
      );
    }
  }

  const String jan = '2027-01-04';
  const String feb = '2027-02-01';
  final DateTime start = kst(2026, 12, 29, 8, 40);

  test(
    '🔴 773 ⓐ 기한이 지난 안내를 보름 뒤에 열어도 그 안내의 날짜로 적는다 · 그 뒤 보유와 다음 안내가 그날 적은 사람과 같다',
    () async {
      final AdvisoryPhone p = await opened(start);
      await p.alarmsUntil(kst(2027, 1, 21, 10, 0));
      expect(
        (await p.inbox()).rows.first.expiredConfirmLabel,
        isNotNull,
        reason: '아직 묻고 있다',
      );
      await recordDay(p, jan);
      expect(p.advices(), everyElement(endsWith(' EXPIRED')));
      await p.alarmsUntil(kst(2027, 2, 1, 9, 11));

      final AdvisoryPhone onTime = await opened(start, person: followsAll);
      await onTime.alarmsUntil(kst(2027, 1, 29, 21, 0));
      onTime.person = null;
      await onTime.alarmsUntil(kst(2027, 2, 1, 9, 11));
      stdout.writeln(p.advices().join('\n'));
      expect(p.held(), onTime.held());
      expect(
        p.advices("a.trade_date = '$feb'"),
        onTime.advices("a.trade_date = '$feb'"),
      );
      await p.alarmsUntil(kst(2027, 2, 1, 21, 0));
      expect(auditAdvisory(p, openedOn: '2026-12-29'), isEmpty);
    },
    timeout: kSimLong,
  );

  // 주 수가 그날 적은 사람과 똑같지는 않다: 한 주 = 주 단위 내림 · 안내가 난 뒤에 적으면 그 안내는 가진 돈에 맞춰 이미 줄어 나온 것이라
  // (사려던 321주 → 312주) 두 주까지 모자란다. 모자란 몫은 다음 달 안내가 맞춘다.
  for (final (String name, DateTime at, int slack) in <(String, DateTime, int)>[
    ('새 안내가 난 뒤', kst(2027, 2, 1, 10, 0), 2),
    ('새 계획이 선 뒤 · 안내가 나기 전', kst(2027, 2, 1, 8, 30), 1),
  ]) {
    test(
      '🔴 773 ⓑ 다음 달 안내가 대신한 안내도 제 날짜로 적는다 · 새 안내는 모자란 만큼만 더 사라고 한다 — $name',
      () async {
        final AdvisoryPhone p = await opened(start);
        await p.alarmsUntil(at);
        await recordDay(p, jan);
        await p.alarmsUntil(kst(2027, 2, 1, 10, 30));
        await followsWhatCashAllows(p);

        final AdvisoryPhone onTime = await opened(start, person: followsAll);
        await onTime.alarmsUntil(kst(2027, 2, 1, 10, 30));
        stdout.writeln('${p.advices().join('\n')}\n${onTime.advices()}');
        stdout.writeln('${p.held()} / ${onTime.held()}');
        expect(p.held().keys, onTime.held().keys);
        for (final MapEntry<String, int> e in onTime.held().entries) {
          expect(
            p.held()[e.key],
            inInclusiveRange(e.value - slack, e.value + 1),
            reason: '${e.key} — 두 번 사라고도, 덜 사라고도 하지 않는다',
          );
        }
        await p.alarmsUntil(kst(2027, 2, 5, 21, 0));
        expect(auditAdvisory(p, openedOn: '2026-12-29'), isEmpty);
      },
      timeout: kSimLong,
    );
  }

  group('🔴 772 ⓐ 사흘에 나눠 사는 계절 매매', () {
    final DateTime autumn = kst(2027, 9, 28, 8, 40);
    const List<String> days = <String>[
      '2027-10-27',
      '2027-10-28',
      '2027-10-29',
    ];
    List<String> seasonalOf(AdvisoryPhone p) => p.advices(
      "i.strategy_id = 'P0S_A' AND a.trade_date BETWEEN '${days.first}' AND '${days.last}'",
    );

    Future<AdvisoryPhone> untilFirstDay() async {
      final AdvisoryPhone p = await opened(
        autumn,
        cash: '20,000,000',
        person: followsAll,
      );
      await p.alarmsUntil(kst(2027, 10, 26, 21, 0));
      return p;
    }

    test(
      '첫날 산 것을 둘째 날 첫날 안내에 적는다 → 둘째 날 것도 적히고 셋째 날 안내는 그날 적은 사람과 같다',
      () async {
        final AdvisoryPhone p = await untilFirstDay();
        final AdvisoryPhone onTime = p.fork()..person = followsAll;
        p.person = null;
        await p.alarmsUntil(kst(2027, 10, 28, 10, 0));
        await recordDay(p, days[0]);
        await recordDay(p, days[1]);
        await p.alarmsUntil(kst(2027, 10, 29, 10, 0));
        await recordDay(p, days[2]);
        await onTime.alarmsUntil(kst(2027, 10, 29, 10, 0));
        stdout.writeln('${seasonalOf(p)}\n${seasonalOf(onTime)}');
        expect(seasonalOf(p), hasLength(3));
        expect(
          seasonalOf(p).map((String s) => s.split(' ')[4]),
          seasonalOf(onTime).map((String s) => s.split(' ')[4]),
        );
        expect(p.held(), onTime.held());
        await p.alarmsUntil(kst(2027, 11, 2, 21, 0));
        expect(auditAdvisory(p, openedOn: '2027-09-28'), isEmpty);
      },
      timeout: kSimLong,
    );

    test('이틀 치를 셋째 날 안내가 난 뒤에 적는다 → 셋째 날 안내에는 그날 몫만 남는다', () async {
      final AdvisoryPhone p = await untilFirstDay();
      final AdvisoryPhone onTime = p.fork()..person = followsAll;
      p.person = null;
      await p.alarmsUntil(kst(2027, 10, 29, 10, 0));
      await recordDay(p, days[0]);
      await recordDay(p, days[1]);
      await followsAll(p);
      await onTime.alarmsUntil(kst(2027, 10, 29, 10, 0));
      stdout.writeln('${seasonalOf(p)}\n${seasonalOf(onTime)}');
      expect(seasonalOf(p), hasLength(3));
      expect(p.held(), onTime.held());
    }, timeout: kSimLong);
  });
}
