// ledger_event_form_test.dart - L-4 입출금 · 분배금 기록(계약 v1.59 · 01 §67 · 01 §8 미결 495).

import 'dart:async';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_journal/ui_journal.dart';

import 'ledger_event_fakes.dart';

String _text(WidgetTester t, String key) =>
    t.widget<Text>(find.byKey(Key(key))).data ?? '';

String _field(WidgetTester t, String key) =>
    t.widget<TextField>(find.byKey(Key(key))).controller?.text ?? '';

class _KeepCase {
  const _KeepCase(this.name, this.index);

  final String name;
  final int index;
}

void main() {
  final LedgerEventFormVm form = ledgerEventForm(
    FixturePaths.m6LedgerEventForm,
  );
  final LedgerEventFormVm emptyForm = ledgerEventForm(
    FixturePaths.m6LedgerEventFormEmpty,
  );
  final LedgerEventFormVm blocked = ledgerEventForm(
    FixturePaths.m6LedgerEventFormBlocked,
  );
  final List<CommandReceipt> receipts = ledgerEventReceipts();

  FakeLedgerEventCommandApi answering(List<int> rows) =>
      FakeLedgerEventCommandApi(
        (int call) => Future<CommandReceipt>.value(receipts[rows[call]]),
      );

  Future<void> open(
    WidgetTester t,
    FakeLedgerEventCommandApi cmd, {
    LedgerEventFormVm? vm,
    DateTime? nowUtc,
  }) => pumpLedgerEvent(
    t,
    overrides: ledgerEventOverrides(
      repo: FakeLedgerEventRepository.of(vm ?? form),
      cmd: cmd,
      nowUtc: nowUtc,
    ),
  );

  testWidgets('L4-01 처음 — 종류를 고르기 전에는 칸도 제출도 없다 · 최근 기록은 보인다', (
    WidgetTester t,
  ) async {
    await open(t, answering(const <int>[]));
    expect(_text(t, 'l4-title'), form.titleText);
    expect(_text(t, 'l4-notice'), form.noticeText);
    for (final LedgerEventKindOption k in form.kinds) {
      expect(find.widgetWithText(ChoiceChip, k.label), findsOneWidget);
    }
    expect(find.byKey(const Key('l4-submit')), findsNothing);
    expect(find.byKey(const Key('l4-amount')), findsNothing);
    for (final LedgerEventRow r in form.recent) {
      expect(find.text(r.summaryText), findsOneWidget);
      expect(find.text(r.detailText), findsOneWidget);
    }
    expect(find.byKey(const Key('l4-empty')), findsNothing);
  });

  testWidgets('L4-02 칸의 유무 = 라벨 — 종목 · 떼인 세금은 분배금만', (WidgetTester t) async {
    await open(t, answering(const <int>[]));
    for (final (int i, LedgerEventKindOption k) in form.kinds.indexed) {
      await ledgerEventKind(t, i);
      expect(_text(t, 'l4-kind-hint'), k.hintText);
      expect(find.text(k.dateLabel), findsOneWidget);
      expect(find.text(k.amountLabel), findsOneWidget);
      final Matcher only = k.symbolLabel == null
          ? findsNothing
          : findsOneWidget;
      expect(find.byKey(const Key('l4-symbol')), only, reason: k.label);
      expect(find.byKey(const Key('l4-tax')), only, reason: k.label);
      expect(find.text(form.dateHintText), findsOneWidget);
      expect(find.text(form.submitLabel), findsOneWidget);
    }
  });

  testWidgets('L4-03 제출 = 친 원문 그대로 · 적히면 칸을 비운다(같은 건이 두 번 나가지 않게)', (
    WidgetTester t,
  ) async {
    final FakeLedgerEventCommandApi cmd = answering(const <int>[0]);
    await open(t, cmd);
    await fillLedgerDistribution(t, form);
    await ledgerEventType(t, 'l4-note', '12월 분배금');
    await ledgerEventTap(t, 'l4-submit');
    expect(cmd.sent, <LedgerEventSubmission>[
      LedgerEventSubmission(
        kind: LedgerEventKind.distribution,
        effectiveDate: form.dates[1].date,
        accountAlias: form.accounts.first.alias,
        symbol: form.symbols.last.symbol,
        amountText: '12,345',
        taxText: '1,901',
        noteText: '12월 분배금',
      ),
    ]);
    expect(_text(t, 'l4-receipt'), receipts[0].stateLabel);
    expect(find.byKey(const Key('l4-submit')), findsNothing);
    await ledgerEventKind(t, 1);
    expect(_field(t, 'l4-amount'), '');
    expect(_field(t, 'l4-tax'), '');
    expect(_field(t, 'l4-note'), '');
    expect(find.byKey(const Key('l4-receipt')), findsNothing);
  });

  testWidgets('L4-04 고르지 않은 값은 보내지 않는다(null) · 다른 종류에서 고른 종목 · 세금이 딸려 가지 않는다', (
    WidgetTester t,
  ) async {
    final FakeLedgerEventCommandApi cmd = answering(const <int>[3]);
    await open(t, cmd);
    await fillLedgerDistribution(t, form);
    await ledgerEventKind(t, 0);
    await ledgerEventTap(t, 'l4-submit');
    expect(cmd.sent.single.kind, LedgerEventKind.withdrawal);
    expect(cmd.sent.single.symbol, isNull);
    expect(cmd.sent.single.taxText, '');
    expect(cmd.sent.single.amountText, '12,345');
  });

  testWidgets('L4-05 아무것도 고르지 않고 내면 빈칸은 빈 글자 · null — 0 으로 바꾸지 않는다', (
    WidgetTester t,
  ) async {
    final FakeLedgerEventCommandApi cmd = answering(const <int>[3]);
    await open(t, cmd);
    await ledgerEventKind(t, 2);
    await ledgerEventTap(t, 'l4-submit');
    expect(
      cmd.sent.single,
      const LedgerEventSubmission(kind: LedgerEventKind.taxWithheld),
    );
    expect(_text(t, 'l4-receipt'), receipts[3].stateLabel);
  });

  for (final _KeepCase c in const <_KeepCase>[
    _KeepCase('거부', 4),
    _KeepCase('보류(원장 무결성)', 7),
  ]) {
    testWidgets('L4-06 ${c.name} — 입력이 남고 다시 낼 수 있다', (WidgetTester t) async {
      final FakeLedgerEventCommandApi cmd = answering(<int>[c.index, 0]);
      await open(t, cmd);
      await fillLedgerDistribution(t, form);
      await ledgerEventTap(t, 'l4-submit');
      expect(_text(t, 'l4-receipt'), receipts[c.index].stateLabel);
      expect(_field(t, 'l4-amount'), '12,345');
      expect(find.byKey(const Key('l4-retry')), findsNothing);
      await ledgerEventTap(t, 'l4-submit');
      expect(cmd.sent, hasLength(2));
      expect(cmd.sent[1], cmd.sent[0]);
      expect(_text(t, 'l4-receipt'), receipts[0].stateLabel);
    });
  }

  testWidgets('L4-07 중복 의심 — 엔진이 준 버튼으로만 확인을 붙여 다시 낸다', (WidgetTester t) async {
    final FakeLedgerEventCommandApi cmd = answering(const <int>[5, 0]);
    await open(t, cmd);
    await fillLedgerDistribution(t, form);
    await ledgerEventTap(t, 'l4-submit');
    expect(cmd.sent[0].retryCodes, isEmpty);
    expect(find.text(receipts[5].retryLabel ?? ''), findsOneWidget);
    await ledgerEventTap(t, 'l4-retry');
    expect(
      cmd.sent[1],
      cmd.sent[0].copyWith(retryCodes: <String>[receipts[5].retryCode ?? '']),
    );
    expect(find.byKey(const Key('l4-retry')), findsNothing);
  });

  testWidgets('L4-08 되묻기 뒤 칸을 고치면 확인이 풀린다(다른 건에 옮겨 붙지 않는다)', (
    WidgetTester t,
  ) async {
    final FakeLedgerEventCommandApi cmd = answering(const <int>[5, 4, 0]);
    await open(t, cmd);
    await fillLedgerDistribution(t, form);
    await ledgerEventTap(t, 'l4-submit');
    await ledgerEventTap(t, 'l4-retry');
    expect(cmd.sent[1].retryCodes, hasLength(1));
    await ledgerEventType(t, 'l4-amount', '99,000');
    expect(find.byKey(const Key('l4-receipt')), findsNothing);
    expect(find.byKey(const Key('l4-retry')), findsNothing);
    await ledgerEventTap(t, 'l4-submit');
    expect(cmd.sent[2].retryCodes, isEmpty);
    expect(cmd.sent[2].amountText, '99,000');
  });

  testWidgets('L4-09 내는 동안 잠근다 · 접수가 안 되면 한 줄 · 입력은 남는다', (
    WidgetTester t,
  ) async {
    final Completer<CommandReceipt> gate = Completer<CommandReceipt>();
    final FakeLedgerEventCommandApi cmd = FakeLedgerEventCommandApi(
      (int call) => gate.future,
    );
    await open(t, cmd);
    await fillLedgerDistribution(t, form);
    await t.tap(find.byKey(const Key('l4-submit')));
    await t.pump();
    expect(
      t.widget<FilledButton>(find.byKey(const Key('l4-submit'))).onPressed,
      isNull,
    );
    expect(
      t.widget<TextField>(find.byKey(const Key('l4-amount'))).enabled,
      isFalse,
    );
    gate.completeError(StateError('화면 상태 없음'));
    await t.pumpAndSettle();
    expect(t.takeException(), isStateError);
    expect(_text(t, 'l4-submit-not-accepted'), JournalLabels.submitNotAccepted);
    expect(_field(t, 'l4-amount'), '12,345');
    expect(
      t.widget<FilledButton>(find.byKey(const Key('l4-submit'))).onPressed,
      isNotNull,
    );
  });

  testWidgets('L4-10 무효 — 한 번 더 묻고 · 물러서면 아무것도 보내지 않고 · 값 칸은 싣지 않는다', (
    WidgetTester t,
  ) async {
    final FakeLedgerEventCommandApi cmd = answering(const <int>[2]);
    await open(t, cmd);
    await ledgerEventRowTap(t, 'l4-void-1');
    expect(find.text(form.recent[1].voidConfirmText ?? ''), findsOneWidget);
    await ledgerEventRowTap(t, 'l4-void-keep-1');
    expect(find.byKey(const ValueKey<String>('l4-void-do-1')), findsNothing);
    expect(cmd.sent, isEmpty);
    await ledgerEventRowTap(t, 'l4-void-1');
    await ledgerEventRowTap(t, 'l4-void-do-1');
    expect(cmd.sent, <LedgerEventSubmission>[
      LedgerEventSubmission(
        kind: form.recent[1].kind,
        voidsEventId: form.recent[1].eventId,
      ),
    ]);
    expect(_text(t, 'l4-receipt'), receipts[2].stateLabel);
    expect(find.byKey(const ValueKey<String>('l4-void-do-1')), findsNothing);
  });

  testWidgets('L4-17 적던 중에 다른 줄을 무효로 해도 적던 입력은 남는다', (WidgetTester t) async {
    final FakeLedgerEventCommandApi cmd = answering(const <int>[2, 0]);
    await open(t, cmd);
    await fillLedgerDistribution(t, form);
    await ledgerEventRowTap(t, 'l4-void-1');
    await ledgerEventRowTap(t, 'l4-void-do-1');
    expect(_text(t, 'l4-receipt'), receipts[2].stateLabel);
    expect(_field(t, 'l4-amount'), '12,345');
    await ledgerEventTap(t, 'l4-submit');
    expect(cmd.sent, hasLength(2));
    expect(cmd.sent.last.amountText, '12,345');
    expect(cmd.sent.last.effectiveDate, isNotNull);
    expect(cmd.sent.last.voidsEventId, isNull);
  });

  testWidgets('L4-11 무효된 줄 — 상태만 있고 버튼이 없다', (WidgetTester t) async {
    await open(t, answering(const <int>[]));
    expect(
      t.widget<Text>(find.byKey(const ValueKey<String>('l4-status-2'))).data,
      form.recent[2].statusLabel,
    );
    expect(find.byKey(const ValueKey<String>('l4-void-2')), findsNothing);
    expect(find.byKey(const ValueKey<String>('l4-void-0')), findsOneWidget);
  });

  testWidgets('L4-12 막힘 — 까닭 문장만 · 종류 · 제출 · 무효 버튼 없음', (WidgetTester t) async {
    await open(t, answering(const <int>[]), vm: blocked);
    expect(_text(t, 'l4-blocked'), blocked.blockedText);
    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.byKey(const Key('l4-submit')), findsNothing);
    expect(find.byKey(const ValueKey<String>('l4-void-0')), findsNothing);
    expect(find.text(blocked.recent.first.summaryText), findsOneWidget);
  });

  testWidgets('L4-13 최근 기록 0 — 빈 문장', (WidgetTester t) async {
    await open(t, answering(const <int>[]), vm: emptyForm);
    expect(_text(t, 'l4-empty'), emptyForm.recentEmptyLabel);
    expect(find.byType(Card), findsNothing);
  });

  testWidgets('L4-14 선택지가 바뀌면 사라진 날짜는 고르지 않은 것이다(보이는 것 = 내는 것)', (
    WidgetTester t,
  ) async {
    final StreamController<LedgerEventFormVm> feed =
        StreamController<LedgerEventFormVm>();
    addTearDown(feed.close);
    final FakeLedgerEventCommandApi cmd = answering(const <int>[3]);
    await pumpLedgerEvent(
      t,
      overrides: ledgerEventOverrides(
        repo: FakeLedgerEventRepository(() => feed.stream),
        cmd: cmd,
      ),
    );
    expect(find.byKey(const Key('l4-loading')), findsOneWidget);
    feed.add(form);
    await t.pumpAndSettle();
    await fillLedgerDistribution(t, form);
    feed.add(form.copyWith(dates: <TradeDateOption>[form.dates.first]));
    await t.pumpAndSettle();
    expect(_field(t, 'l4-amount'), '12,345');
    await ledgerEventTap(t, 'l4-submit');
    expect(cmd.sent.single.effectiveDate, isNull);
    expect(cmd.sent.single.accountAlias, form.accounts.first.alias);
  });

  testWidgets('L4-15 읽기 실패 — 오류 칸 · 다시 읽기', (WidgetTester t) async {
    int reads = 0;
    await pumpLedgerEvent(
      t,
      overrides: ledgerEventOverrides(
        repo: FakeLedgerEventRepository(() {
          reads++;
          return reads == 1
              ? Stream<LedgerEventFormVm>.error(StateError('원장 읽기 실패'))
              : Stream<LedgerEventFormVm>.value(form);
        }),
        cmd: answering(const <int>[]),
      ),
    );
    expect(find.byKey(const Key('l4-fail')), findsOneWidget);
    await t.tap(find.text(JournalLabels.retry));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('l4-title')), findsOneWidget);
    expect(reads, 2);
  });

  testWidgets('L4-16 기준 시각이 오래되면 배너 · 신선하면 없다', (WidgetTester t) async {
    await open(t, answering(const <int>[]));
    expect(find.text(JournalLabels.staleBannerTitle), findsNothing);
    await t.pumpWidget(const SizedBox());
    await open(t, answering(const <int>[]), nowUtc: DateTime.utc(2026, 12, 30));
    expect(find.text(JournalLabels.staleBannerTitle), findsOneWidget);
  });
}
