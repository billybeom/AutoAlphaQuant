// ledger_event_fakes.dart - L-4 입출금 · 분배금 기록 위젯 시험 · 골든 도우미.

import 'dart:async';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:domain_contracts/testing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_journal/journal_draft.dart';
import 'package:ui_journal/ui_journal.dart';

import 'golden/golden_support.dart';
import 'holdings_overview_fakes.dart';

/// 표본의 관측 시각 뒤 1시간(신선).
final DateTime kLedgerEventNowUtc = DateTime.utc(2026, 12, 23, 4);

LedgerEventFormVm ledgerEventForm(String path) =>
    singleFixture<LedgerEventFormVm>(path, LedgerEventFormVm.fromJson);

List<CommandReceipt> ledgerEventReceipts() => listFixture<CommandReceipt>(
  FixturePaths.m6LedgerEventReceipts8,
  CommandReceipt.fromJson,
).rows;

class FakeLedgerEventRepository implements LedgerEventRepository {
  FakeLedgerEventRepository(this.watch);

  FakeLedgerEventRepository.of(LedgerEventFormVm vm)
    : watch = (() => Stream<LedgerEventFormVm>.value(vm));

  final Stream<LedgerEventFormVm> Function() watch;

  @override
  Stream<LedgerEventFormVm> watchLedgerEventForm() => watch();
}

class FakeLedgerEventCommandApi extends UnimplementedCommandApi {
  FakeLedgerEventCommandApi(this.answer);

  /// n 번째 제출의 답.
  final Future<CommandReceipt> Function(int call) answer;

  final List<LedgerEventSubmission> sent = <LedgerEventSubmission>[];

  @override
  Future<CommandReceipt> recordLedgerEvent(LedgerEventSubmission submission) {
    final int call = sent.length;
    sent.add(submission);
    return answer(call);
  }
}

List<Override> ledgerEventOverrides({
  required LedgerEventRepository repo,
  required CommandApi cmd,
  SafetyState? safety,
  DateTime? nowUtc,
}) => <Override>[
  journalLedgerEventRepositoryProvider.overrideWithValue(repo),
  journalCommandApiProvider.overrideWithValue(cmd),
  journalSafetyRepositoryProvider.overrideWithValue(
    FakeHoldingsSafetyRepository(safety ?? safetyFixtureRow(0)),
  ),
  journalClockProvider.overrideWithValue(
    FixedClock(nowUtc ?? kLedgerEventNowUtc),
  ),
  journalLinkOpenerProvider.overrideWithValue(RecordingLinkOpener()),
];

Future<void> pumpLedgerEvent(
  WidgetTester tester, {
  required List<Override> overrides,
}) async {
  tester.view.physicalSize = const Size(390, 3000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: const MaterialApp(home: Scaffold(body: LedgerEventForm())),
    ),
  );
  await tester.pump();
  await tester.pump();
}

Future<void> ledgerEventTap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

Future<void> ledgerEventKind(WidgetTester tester, int i) =>
    _tapValue(tester, 'l4-kind-$i');

Future<void> ledgerEventRowTap(WidgetTester tester, String key) =>
    _tapValue(tester, key);

Future<void> _tapValue(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey<String>(key)));
  await tester.tap(find.byKey(ValueKey<String>(key)));
  await tester.pumpAndSettle();
}

Future<void> ledgerEventPick(
  WidgetTester tester,
  String key,
  String label,
) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

Future<void> ledgerEventType(
  WidgetTester tester,
  String key,
  String text,
) async {
  await tester.enterText(find.byKey(Key(key)), text);
  await tester.pump();
}

/// 분배금 한 건을 다 채운다.
Future<void> fillLedgerDistribution(
  WidgetTester tester,
  LedgerEventFormVm vm,
) async {
  await ledgerEventKind(tester, 1);
  await ledgerEventPick(tester, 'l4-date', vm.dates[1].label);
  await ledgerEventPick(tester, 'l4-account', vm.accounts.first.label);
  await ledgerEventPick(tester, 'l4-symbol', vm.symbols.last.label);
  await ledgerEventType(tester, 'l4-amount', '12,345');
  await ledgerEventType(tester, 'l4-tax', '1,901');
}
