// test/settings_fakes.dart — ui_settings 테스트 공용 가짜·도우미
//
// 🔴 한국어 리터럴 0 · if 0 · collection-if 0.

import 'dart:async';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:domain_contracts/testing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_settings/ui_settings.dart';

// ── R6a — M9 S01 fakes ──

class FakeSettingsRepository extends UnimplementedSettingsRepository {
  FakeSettingsRepository({required this.home});

  final Stream<SettingsHomeVm> Function(int call) home;
  int homeCalls = 0;

  @override
  Stream<SettingsHomeVm> watchHome() {
    final int call = homeCalls;
    homeCalls = homeCalls + 1;
    return home(call);
  }
}

List<Override> settingsHomeOverrides({
  required FakeSettingsRepository repo,
  required RecordingLinkOpener opener,
  required Clock clock,
}) => <Override>[
  settingsRepositoryProvider.overrideWithValue(repo),
  settingsLinkOpenerProvider.overrideWithValue(opener),
  settingsClockProvider.overrideWithValue(clock),
];

Future<void> pumpSettingsHome(
  WidgetTester tester, {
  required List<Override> overrides,
}) async {
  tester.view.physicalSize = const Size(390, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: const MaterialApp(home: Scaffold(body: SettingsHome())),
    ),
  );
  await tester.pump();
  await tester.pump();
}

List<String?> shownTexts(WidgetTester tester, Finder of) => tester
    .widgetList<Text>(find.descendant(of: of, matching: find.byType(Text)))
    .map((Text t) => t.data)
    .toList();

Stream<T> one<T>(T v) => Stream<T>.value(v);

List<String> settingsCardTexts(SettingsCard k) => <String>[
  k.title,
  ?k.statusLabel,
  ?k.attentionText,
];

Set<String> settingsHomeAllowed(SettingsHomeVm v) => <String>{
  v.statusChip.label,
  ?v.statusChip.promotionLabel,
  ?v.annualReviewLink?.label,
  for (final SettingsGroup g in v.groups) g.label,
  for (final SettingsGroup g in v.groups)
    for (final SettingsCard k in g.cards) ...settingsCardTexts(k),
  v.asOf.label,
  ?v.asOf.staleLabel,
};

// ── R6b — M9 S07 fakes ──

class FakeSettingsOpsStatusRepository extends UnimplementedOpsStatusRepository {
  FakeSettingsOpsStatusRepository({required this.connections});

  final Stream<ConnectionsVm> Function(int call) connections;
  int connectionsCalls = 0;

  @override
  Stream<ConnectionsVm> watchConnections() {
    final int call = connectionsCalls;
    connectionsCalls = connectionsCalls + 1;
    return connections(call);
  }
}

class FakeSettingsActions extends UnimplementedSettingsActions {
  FakeSettingsActions({required this.result});

  final Future<ActionResult> Function(int call) result;
  final List<SettingsActionId> ids = <SettingsActionId>[];
  final List<Map<String, String>> argsSeen = <Map<String, String>>[];
  int watchCalls = 0;

  @override
  Future<ActionResult> run(
    SettingsActionId id, {
    Map<String, String> args = const <String, String>{},
  }) {
    final int call = ids.length;
    ids.add(id);
    argsSeen.add(args);
    return result(call);
  }

  @override
  Stream<ActionResult> watch(String actionRunId) {
    watchCalls = watchCalls + 1;
    return const Stream<ActionResult>.empty();
  }
}

List<Override> connectionsOverrides({
  required FakeSettingsOpsStatusRepository repo,
  required SettingsActions? actions,
  required RecordingLinkOpener opener,
  required Clock clock,
}) => <Override>[
  settingsOpsStatusRepositoryProvider.overrideWithValue(repo),
  settingsActionsProvider.overrideWithValue(actions),
  settingsLinkOpenerProvider.overrideWithValue(opener),
  settingsClockProvider.overrideWithValue(clock),
];

Future<void> pumpConnections(
  WidgetTester tester, {
  required List<Override> overrides,
}) async {
  tester.view.physicalSize = const Size(390, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: const MaterialApp(home: Scaffold(body: Connections())),
    ),
  );
  await tester.pump();
  await tester.pump();
}

List<String?> connectionRowTexts(ConnectionRow k) => <String?>[
  k.label,
  k.statusLabel,
  k.lastOkText,
  ?k.detailLine,
];

Set<String> connectionsAllowed(ConnectionsVm v) => <String>{
  ?v.lockedLabel,
  for (final ConnectionRow k in v.rows)
    ...connectionRowTexts(k).whereType<String>(),
  for (final ConnectionRow k in v.rows) ?k.channelPicker?.label,
  for (final ConnectionRow k in v.rows)
    for (final NotifyChannelOption o
        in k.channelPicker?.options ?? const <NotifyChannelOption>[])
      o.label,
  for (final ConnectionRow k in v.rows) ?k.channelPicker?.capabilityNotice,
  for (final ConnectionRow k in v.rows) ?k.channelPicker?.tokenBadgeText,
  for (final ConnectionRow k in v.rows) ?k.channelPicker?.watchdogChannelLine,
  v.asOf.label,
  ?v.asOf.staleLabel,
};

Set<String> connectionsControlTexts(ConnectionsVm v) => <String>{
  for (final ConnectionRow k in v.rows)
    for (final SettingsActionCall call in k.actions) call.label,
  for (final ConnectionRow k in v.rows)
    for (final NotifyChannelOption o
        in k.channelPicker?.options ?? const <NotifyChannelOption>[])
      ?o.selectAction?.label,
};

// ── R6c1 — M9 S05 fakes ──

class FakeSettingsOperationsRepository extends UnimplementedSettingsRepository {
  FakeSettingsOperationsRepository({required this.operations});

  final Stream<OperationsVm> Function(int call) operations;
  int operationsCalls = 0;

  @override
  Stream<OperationsVm> watchOperations() {
    final int call = operationsCalls;
    operationsCalls = operationsCalls + 1;
    return operations(call);
  }
}

List<Override> operationsOverrides({
  required FakeSettingsOperationsRepository repo,
  required SettingsActions? actions,
  required RecordingLinkOpener opener,
  required Clock clock,
}) => <Override>[
  settingsRepositoryProvider.overrideWithValue(repo),
  settingsActionsProvider.overrideWithValue(actions),
  settingsLinkOpenerProvider.overrideWithValue(opener),
  settingsClockProvider.overrideWithValue(clock),
];

Future<void> pumpOperations(
  WidgetTester tester, {
  required List<Override> overrides,
}) async {
  tester.view.physicalSize = const Size(390, 6000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: const MaterialApp(home: Scaffold(body: Operations())),
    ),
  );
  await tester.pump();
  await tester.pump();
}

List<String?> chipTexts(EngineStatusChip c) => <String?>[
  c.label,
  ?c.promotionLabel,
];

List<String?> modeViewerTexts(RunModeCard m) => <String?>[
  m.label,
  ?m.holdLabel,
  ?m.observation?.progressText,
  ?m.observation?.stateLabel,
  ?m.switchNoticeText,
];

List<String?> modeOperatorTexts(RunModeCard m) => <String?>[
  m.label,
  ?m.holdLabel,
  ?m.observation?.progressText,
  ?m.observation?.stateLabel,
  ?m.promotionAction?.label,
  ?m.switchNoticeText,
  for (final SettingsActionCall c in m.switchActions) c.label,
];

List<String?> opModeViewerTexts(OperatingModeView v) => <String?>[
  v.label,
  v.explainLine,
  for (final OperatingModeOption o in v.options) ...<String?>[
    o.title,
    o.body,
    o.prepLine,
    o.honestyLine,
  ],
  v.trust.label,
  v.trust.consequenceLine,
  ?v.trust.upgradeHint,
  for (final GateBadge g in v.switchGates) g.label,
];

List<String?> opModeOperatorTexts(OperatingModeView v) => <String?>[
  ...opModeViewerTexts(v),
  for (final SettingsActionCall c in v.switchActions) c.label,
];

List<String?> trialTexts(SimTrialCard? t) => <String?>[
  ?t?.headline,
  ?t?.summaryText,
  for (final SimTrialCheck k
      in t?.checks ?? const <SimTrialCheck>[]) ...<String?>[
    k.label,
    k.stateLabel,
    k.detailText,
  ],
];

Set<String> operationsAllowed(OperationsVm v) => <String>{
  v.statusChip.label,
  ?v.statusChip.promotionLabel,
  v.mode.label,
  ?v.mode.holdLabel,
  ?v.mode.observation?.progressText,
  ?v.mode.observation?.stateLabel,
  ?v.mode.switchNoticeText,
  v.operatingMode.label,
  v.operatingMode.explainLine,
  for (final OperatingModeOption o in v.operatingMode.options) ...<String>[
    o.title,
    o.body,
    o.prepLine,
    o.honestyLine,
  ],
  v.operatingMode.trust.label,
  v.operatingMode.trust.consequenceLine,
  ?v.operatingMode.trust.upgradeHint,
  for (final GateBadge g in v.operatingMode.switchGates) g.label,
  ?v.trial?.headline,
  ?v.trial?.summaryText,
  for (final SimTrialCheck k
      in v.trial?.checks ?? const <SimTrialCheck>[]) ...<String>[
    k.label,
    k.stateLabel,
    k.detailText,
  ],
  v.ramp.levelLabel,
  ?v.ramp.dstNoticeText,
  ?v.ramp.emptyLabel,
  for (final RampCondition c in v.ramp.conditions) ...<String>[
    c.label,
    c.progressText,
  ],
  for (final JobRow j in v.jobs) ...<String>[
    j.label,
    j.stateLabel,
    j.scheduleText,
    j.lastRunText,
    ?j.detailLine,
  ],
  v.control.stateLabel,
  ?v.control.stopPromptText,
  ?v.updateGate?.stateLabel,
  ?v.updateGate?.bodyText,
  ?v.lastRequestNotice,
  ?v.lockedLabel,
  v.asOf.label,
  ?v.asOf.staleLabel,
};

Set<String> operationsControlTexts(OperationsVm v) => <String>{
  for (final SettingsActionCall c in v.mode.switchActions) c.label,
  ?v.mode.promotionAction?.label,
  for (final SettingsActionCall c in v.operatingMode.switchActions) c.label,
  ?v.control.startAction?.label,
  for (final SettingsActionCall c in v.control.stopActions) c.label,
};

// ── R6c2 — M9 S05 board fakes ──

List<String?> rampTexts(RampBoard r) => <String?>[
  r.levelLabel,
  ?r.dstNoticeText,
  ?r.emptyLabel,
  for (final RampCondition k in r.conditions) ...<String?>[
    k.label,
    k.progressText,
  ],
];

List<String?> jobTexts(JobRow j) => <String?>[
  j.label,
  j.stateLabel,
  j.scheduleText,
  j.lastRunText,
  ?j.detailLine,
];

List<String?> controlViewerTexts(EngineControl c) => <String?>[
  c.stateLabel,
  ?c.stopPromptText,
];

List<String?> controlOperatorTexts(EngineControl c) => <String?>[
  c.stateLabel,
  ?c.startAction?.label,
  ?c.stopPromptText,
  for (final SettingsActionCall s in c.stopActions) s.label,
];

List<String?> updateTexts(UpdateGateCard? u) => <String?>[
  ?u?.stateLabel,
  ?u?.bodyText,
];

// ── R7a — M9 S02 fakes ──

class FakeSettingsCredentialsRepository
    extends UnimplementedSettingsRepository {
  FakeSettingsCredentialsRepository({required this.credentials});

  final Stream<CredentialListVm> Function(int call) credentials;
  int credentialsCalls = 0;

  @override
  Stream<CredentialListVm> watchCredentials() {
    final int call = credentialsCalls;
    credentialsCalls = credentialsCalls + 1;
    return credentials(call);
  }
}

class FakeSettingsSlotRecorder {
  final List<String> slotIds = <String>[];

  Widget build(String slotId) {
    slotIds.add(slotId);
    return DecoratedBox(
      key: ValueKey<String>('fake-slot-$slotId'),
      decoration: const BoxDecoration(
        border: Border.fromBorderSide(BorderSide()),
      ),
      child: const SizedBox(height: 48, width: double.infinity),
    );
  }
}

List<Override> credentialsOverrides({
  required FakeSettingsCredentialsRepository repo,
  required SettingsActions? actions,
  required SettingsSlotBuilder? slots,
  required RecordingLinkOpener opener,
  required Clock clock,
}) => <Override>[
  settingsRepositoryProvider.overrideWithValue(repo),
  settingsActionsProvider.overrideWithValue(actions),
  settingsSlotBuilderProvider.overrideWithValue(slots),
  settingsLinkOpenerProvider.overrideWithValue(opener),
  settingsClockProvider.overrideWithValue(clock),
];

/// A slot that keeps what was pasted in its own state, like the real key field: once disposed, the value is gone.
/// Tap = paste.
class FakeHoldingSlot extends StatefulWidget {
  const FakeHoldingSlot({super.key});

  static Widget of(String slotId) =>
      FakeHoldingSlot(key: ValueKey<String>('hold-$slotId'));

  @override
  State<FakeHoldingSlot> createState() => FakeHoldingSlotState();
}

class FakeHoldingSlotState extends State<FakeHoldingSlot> {
  bool held = false;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: () => setState(() => held = true),
    child: const SizedBox(height: 320, width: double.infinity),
  );
}

Future<void> pumpCredentials(
  WidgetTester tester, {
  required List<Override> overrides,
  Size size = const Size(390, 4000),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: const MaterialApp(home: Scaffold(body: Credentials())),
    ),
  );
  await tester.pump();
  await tester.pump();
}

List<String?> credentialViewerTexts(CredentialCardVm k) => <String?>[
  k.kindLabel,
  k.healthLabel,
  k.usageLabel,
  ?k.accountText,
  ?k.expiresText,
  ?k.lastVerifiedText,
  ?k.requirementLabel,
  ?k.whyLine,
  ?k.accountWarnText,
  ?k.sealLabel,
  ?k.rotateLink?.label,
];

List<String?> credentialOperatorTexts(CredentialCardVm k) => <String?>[
  k.kindLabel,
  k.healthLabel,
  k.usageLabel,
  ?k.accountText,
  ?k.expiresText,
  ?k.lastVerifiedText,
  ?k.requirementLabel,
  ?k.whyLine,
  ?k.accountWarnText,
  ?k.sealLabel,
  ?k.verifyAction?.label,
  ?k.change?.openLabel,
  ?k.rotateLink?.label,
];

List<String> credentialSlotIds(CredentialListVm v) => <String>[
  for (final CredentialCardVm k in v.cards) ?k.credentialSlotId,
];

Set<String> credentialsAllowed(CredentialListVm v) => <String>{
  ?v.lockedLabel,
  ?v.modeNotice,
  for (final CredentialCardVm k in v.cards) ...<String>[
    k.kindLabel,
    k.healthLabel,
    k.usageLabel,
    ?k.accountText,
    ?k.expiresText,
    ?k.lastVerifiedText,
    ?k.requirementLabel,
    ?k.whyLine,
    ?k.accountWarnText,
    ?k.sealLabel,
    ?k.rotateLink?.label,
  ],
  ?v.leakRunbookLink?.label,
  v.asOf.label,
  ?v.asOf.staleLabel,
};

Set<String> credentialsControlTexts(CredentialListVm v) => <String>{
  for (final CredentialCardVm k in v.cards) ...<String>[
    ?k.verifyAction?.label,
    ?k.change?.openLabel,
  ],
};

// ── R7b — M9 S06 fakes ──

class FakeSettingsDeviceAccessRepository
    extends UnimplementedOpsStatusRepository {
  FakeSettingsDeviceAccessRepository({required this.devices});

  final Stream<DeviceAccessVm> Function(int call) devices;
  int devicesCalls = 0;

  @override
  Stream<DeviceAccessVm> watchDeviceAccess() {
    final int call = devicesCalls;
    devicesCalls = devicesCalls + 1;
    return devices(call);
  }
}

List<Override> devicesOverrides({
  required FakeSettingsDeviceAccessRepository repo,
  required SettingsActions? actions,
  required SettingsSlotBuilder? slots,
  required RecordingLinkOpener opener,
  required Clock clock,
}) => <Override>[
  settingsOpsStatusRepositoryProvider.overrideWithValue(repo),
  settingsActionsProvider.overrideWithValue(actions),
  settingsSlotBuilderProvider.overrideWithValue(slots),
  settingsLinkOpenerProvider.overrideWithValue(opener),
  settingsClockProvider.overrideWithValue(clock),
];

Future<void> pumpDevices(
  WidgetTester tester, {
  required List<Override> overrides,
}) async {
  tester.view.physicalSize = const Size(390, 4000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: const MaterialApp(home: Scaffold(body: Devices())),
    ),
  );
  await tester.pump();
  await tester.pump();
}

List<String?> deviceViewerTexts(DeviceRow d) => <String?>[
  d.label,
  d.roleLabel,
  d.statusLabel,
  d.lastSeenText,
];

List<String?> deviceOperatorTexts(DeviceRow d) => <String?>[
  d.label,
  d.roleLabel,
  d.statusLabel,
  d.lastSeenText,
  ?d.revokeAction?.label,
];

List<String?> deviceConfirmTexts(DeviceRow d) => <String?>[
  ?d.revokeConfirmText,
  SettingsLabels.confirm,
  SettingsLabels.cancel,
];

List<String?> pairingViewerTexts(DeviceAccessVm v) => <String?>[
  ?v.pairing?.headline,
  ?v.pairing?.expiresText,
];

List<String?> pairingOperatorTexts(DeviceAccessVm v) => <String?>[
  ?v.pairing?.headline,
  ?v.pairing?.issueAction?.label,
  ?v.pairing?.expiresText,
];

List<String?> leaseTexts(DeviceAccessVm v) => <String?>[
  v.leaseHolderLabel,
  v.leaseStateLabel,
  ?v.leaseEtaText,
  ?v.leaseEpochText,
];

// R376 (contract v1.55) -- list notice block: engine text, then the static retry label.
List<String?> listNoticeTexts(DeviceAccessVm v) => switch (v.listNotice) {
  null => const <String?>[],
  final DeviceListNotice n => <String?>[n.text, SettingsLabels.retry],
};

List<String> pairingSlotIds(DeviceAccessVm v) => <String>[?v.pairing?.qrSlotId];

Set<String> deviceAccessAllowed(DeviceAccessVm v) => <String>{
  ?v.lockedLabel,
  ?v.pairing?.headline,
  ?v.pairing?.expiresText,
  for (final DeviceRow d in v.devices) ...<String>[
    d.label,
    d.roleLabel,
    d.statusLabel,
    d.lastSeenText,
  ],
  ?v.emptyLabel,
  ...listNoticeTexts(v).nonNulls,
  v.leaseHolderLabel,
  v.leaseStateLabel,
  ?v.leaseEtaText,
  ?v.leaseEpochText,
  ?v.migrationLink?.label,
  v.asOf.label,
  ?v.asOf.staleLabel,
};

Set<String> deviceAccessControlTexts(DeviceAccessVm v) => <String>{
  ?v.pairing?.issueAction?.label,
  for (final DeviceRow d in v.devices) ...<String>[
    ?d.revokeAction?.label,
    ?d.revokeConfirmText,
  ],
  SettingsLabels.confirm,
  SettingsLabels.cancel,
};

// ── R7c — M9 S03 fakes ──

class FakeSettingsAccountMappingRepository
    extends UnimplementedSettingsRepository {
  FakeSettingsAccountMappingRepository({required this.mapping});

  final Stream<AccountMappingVm> Function(int call) mapping;
  int mappingCalls = 0;

  @override
  Stream<AccountMappingVm> watchAccountMapping() {
    final int call = mappingCalls;
    mappingCalls = mappingCalls + 1;
    return mapping(call);
  }
}

List<Override> accountsOverrides({
  required FakeSettingsAccountMappingRepository repo,
  required SettingsActions? actions,
  required Clock clock,
}) => <Override>[
  settingsRepositoryProvider.overrideWithValue(repo),
  settingsActionsProvider.overrideWithValue(actions),
  settingsClockProvider.overrideWithValue(clock),
];

Future<void> pumpAccounts(
  WidgetTester tester, {
  required List<Override> overrides,
}) async {
  tester.view.physicalSize = const Size(390, 6000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: const MaterialApp(home: Scaffold(body: Accounts())),
    ),
  );
  await tester.pump();
  await tester.pump();
}

List<String?> accountTexts(AccountRow a) => <String?>[
  a.label,
  a.kindLabel,
  a.maskedNumberText,
  ?a.checkText,
  ?a.badgeText,
];

List<String?> optionViewerTexts(AccountMappingOption o) => <String?>[
  o.label,
  ?o.blockedText,
];

List<String?> optionOperatorTexts(AccountMappingOption o) => <String?>[
  o.label,
  ?o.blockedText,
  ?o.selectAction?.label,
];

List<String?> optionConfirmTexts(AccountMappingOption o) => <String?>[
  ...o.impacts,
  SettingsLabels.confirm,
  SettingsLabels.cancel,
];

List<String?> sleeveViewerTexts(SleeveMappingRow s) => <String?>[
  s.sleeveLabel,
  ?s.accountLabel,
  ?s.subbookLine,
  ?s.statusLine,
  for (final AccountMappingOption o in s.options) ...optionViewerTexts(o),
];

List<String?> sleeveOperatorTexts(SleeveMappingRow s) => <String?>[
  s.sleeveLabel,
  ?s.accountLabel,
  ?s.subbookLine,
  ?s.statusLine,
  for (final AccountMappingOption o in s.options) ...optionOperatorTexts(o),
];

Set<String> accountMappingAllowed(AccountMappingVm v) => <String>{
  ?v.lockedLabel,
  for (final AccountRow a in v.accounts) ...<String>[
    a.label,
    a.kindLabel,
    a.maskedNumberText,
    ?a.checkText,
    ?a.badgeText,
  ],
  for (final SleeveMappingRow s in v.mappings) ...<String>[
    s.sleeveLabel,
    ?s.accountLabel,
    ?s.subbookLine,
    ?s.statusLine,
    for (final AccountMappingOption o in s.options) ...<String>[
      o.label,
      ?o.blockedText,
    ],
  ],
  v.asOf.label,
  ?v.asOf.staleLabel,
};

Set<String> accountMappingControlTexts(AccountMappingVm v) => <String>{
  ?v.verifyAction?.label,
  for (final SleeveMappingRow s in v.mappings)
    for (final AccountMappingOption o in s.options) ...<String>[
      ?o.selectAction?.label,
      ...o.impacts,
    ],
  SettingsLabels.confirm,
  SettingsLabels.cancel,
};

// ── R8a — M9 S13 fakes ──

class FakeSettingsContributionRepository
    extends UnimplementedSettingsRepository {
  FakeSettingsContributionRepository({required this.contribution});

  final Stream<MonthlyContributionVm> Function(int call) contribution;
  int contributionCalls = 0;

  @override
  Stream<MonthlyContributionVm> watchContribution() {
    final int call = contributionCalls;
    contributionCalls = contributionCalls + 1;
    return contribution(call);
  }
}

class FakeSettingsContributionActions extends FakeSettingsActions {
  FakeSettingsContributionActions({required super.result});

  final List<String> inputs = <String>[];

  @override
  Future<ActionResult> runContributionUpdate(
    ContributionUpdateSubmission submission,
  ) {
    final int call = inputs.length;
    inputs.add(submission.amountInput);
    return result(call);
  }
}

List<Override> contributionOverrides({
  required FakeSettingsContributionRepository repo,
  required SettingsActions? actions,
  required Clock clock,
}) => <Override>[
  settingsRepositoryProvider.overrideWithValue(repo),
  settingsActionsProvider.overrideWithValue(actions),
  settingsClockProvider.overrideWithValue(clock),
];

Future<void> pumpContribution(
  WidgetTester tester, {
  required List<Override> overrides,
}) async {
  tester.view.physicalSize = const Size(390, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: const MaterialApp(home: Scaffold(body: MonthlyContribution())),
    ),
  );
  await tester.pump();
  await tester.pump();
}

List<String?> contributionSettingTexts(MonthlyContributionVm v) => <String?>[
  v.amountText,
  v.appliesFromText,
  v.equivalentNoteText,
  ?v.pensionLimitNoteText,
  v.lastChangedText,
];

List<String?> contributionEditTexts(MonthlyContributionVm v) => <String?>[
  SettingsLabels.contributionInputLabel,
  ?v.changeLabel,
];

Set<String> contributionAllowed(MonthlyContributionVm v) => <String>{
  ?v.lockedLabel,
  v.amountText,
  v.appliesFromText,
  v.equivalentNoteText,
  ?v.pensionLimitNoteText,
  v.lastChangedText,
  v.asOf.label,
  ?v.asOf.staleLabel,
};

Set<String> contributionControlTexts(MonthlyContributionVm v) => <String>{
  SettingsLabels.contributionInputLabel,
  ?v.changeLabel,
};

// ── R9a — M9 S09 fakes ──

class FakeSettingsBackupRepository extends UnimplementedOpsStatusRepository {
  FakeSettingsBackupRepository({required this.backup});

  final Stream<BackupVm> Function(int call) backup;
  int backupCalls = 0;

  @override
  Stream<BackupVm> watchBackup() {
    final int call = backupCalls;
    backupCalls = backupCalls + 1;
    return backup(call);
  }
}

List<Override> backupOverrides({
  required FakeSettingsBackupRepository repo,
  required SettingsActions? actions,
  required RecordingLinkOpener opener,
  required Clock clock,
}) => <Override>[
  settingsOpsStatusRepositoryProvider.overrideWithValue(repo),
  settingsActionsProvider.overrideWithValue(actions),
  settingsLinkOpenerProvider.overrideWithValue(opener),
  settingsClockProvider.overrideWithValue(clock),
];

Future<void> pumpBackup(
  WidgetTester tester, {
  required List<Override> overrides,
}) async {
  tester.view.physicalSize = const Size(390, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: const MaterialApp(home: Scaffold(body: BackupRestore())),
    ),
  );
  await tester.pump();
  await tester.pump();
}

List<String?> backupLastTexts(BackupVm v) => <String?>[
  v.lastBackupText,
  ?v.ageBadgeText,
];

List<String?> backupPointTexts(RestorePointRow p) => <String?>[
  p.label,
  p.chainHashText,
  ?p.stateLabel,
];

List<String?> backupPointsTexts(BackupVm v) => <String?>[
  for (final RestorePointRow p in v.points) ...backupPointTexts(p),
  ?v.pointsEmptyLabel,
];

bool isBackupPointRow(Widget w) {
  final Key? k = w.key;
  return k is ValueKey<String> && k.value.startsWith('m9s09-point-');
}

List<SettingsActionId> backupRunIds(BackupVm v) => <SettingsActionId>[
  ?v.runAction?.id,
];

List<Map<String, String>> backupRunArgs(BackupVm v) => <Map<String, String>>[
  ?v.runAction?.args,
];

Set<String> backupAllowed(BackupVm v) => <String>{
  ?v.lockedLabel,
  v.lastBackupText,
  ?v.ageBadgeText,
  ?v.noticeText,
  for (final RestorePointRow p in v.points) p.label,
  for (final RestorePointRow p in v.points) p.chainHashText,
  for (final RestorePointRow p in v.points) ?p.stateLabel,
  ?v.pointsEmptyLabel,
  ?v.migrationLink?.label,
  v.asOf.label,
  ?v.asOf.staleLabel,
};

Set<String> backupControlTexts(BackupVm v) => <String>{?v.runAction?.label};

// ── R9b — M9 S10 fakes ──

class FakeSettingsDiagnosticsRepository
    extends UnimplementedSettingsRepository {
  FakeSettingsDiagnosticsRepository({required this.diagnostics});

  final Stream<DiagnosticsScreenVm> Function(int call) diagnostics;
  int diagnosticsCalls = 0;

  @override
  Stream<DiagnosticsScreenVm> watchDiagnosticsScreen() {
    final int call = diagnosticsCalls;
    diagnosticsCalls = diagnosticsCalls + 1;
    return diagnostics(call);
  }
}

List<Override> diagnosticsOverrides({
  required FakeSettingsDiagnosticsRepository repo,
  required SettingsActions? actions,
  required RecordingLinkOpener opener,
  required Clock clock,
}) => <Override>[
  settingsRepositoryProvider.overrideWithValue(repo),
  settingsActionsProvider.overrideWithValue(actions),
  settingsLinkOpenerProvider.overrideWithValue(opener),
  settingsClockProvider.overrideWithValue(clock),
];

Future<void> pumpDiagnostics(
  WidgetTester tester, {
  required List<Override> overrides,
}) async {
  tester.view.physicalSize = const Size(390, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: const MaterialApp(home: Scaffold(body: Diagnostics())),
    ),
  );
  await tester.pump();
  await tester.pump();
}

List<String?> selfTestCardTexts(SelfTestCard k) => <String?>[
  k.title,
  k.statusLabel,
  ?k.lastRunText,
  ?k.summaryText,
];

List<String?> diagnosticsCellTexts(DiagnosticCell c) => <String?>[
  c.label,
  c.stateLabel,
];

List<String?> diagnosticsBoardTexts(DiagnosticsVm b) => <String?>[
  for (final DiagnosticCell c in b.cells) ...diagnosticsCellTexts(c),
  b.headline,
];

bool isDiagnosticsCellRow(Widget w) {
  final Key? k = w.key;
  return k is ValueKey<String> && k.value.startsWith('m9s10-cell-');
}

List<SettingsActionId> selfTestRunIds(SelfTestCard k) => <SettingsActionId>[
  ?k.runAction?.id,
];

List<Map<String, String>> selfTestRunArgs(SelfTestCard k) =>
    <Map<String, String>>[?k.runAction?.args];

List<String?> diagnosticsRunLabels(DiagnosticsScreenVm v) => <String?>[
  ?v.golden.runAction?.label,
  ?v.integrity.runAction?.label,
];

Set<String> diagnosticsAllowed(DiagnosticsScreenVm v) => <String>{
  ?v.lockedLabel,
  ?v.recommendText,
  v.golden.title,
  v.golden.statusLabel,
  ?v.golden.lastRunText,
  ?v.golden.summaryText,
  v.integrity.title,
  v.integrity.statusLabel,
  ?v.integrity.lastRunText,
  ?v.integrity.summaryText,
  for (final DiagnosticCell c in v.board.cells) c.label,
  for (final DiagnosticCell c in v.board.cells) c.stateLabel,
  v.board.headline,
  ?v.diffsLink?.label,
  v.asOf.label,
  ?v.asOf.staleLabel,
};

Set<String> diagnosticsControlTexts(DiagnosticsScreenVm v) => <String>{
  ?v.golden.runAction?.label,
  ?v.integrity.runAction?.label,
};

// ── R9c — M9 S12 fakes ──

class FakeSettingsAnnualReviewRepository
    extends UnimplementedOpsStatusRepository {
  FakeSettingsAnnualReviewRepository({required this.annual});

  final Stream<AnnualReviewIndexVm> Function(int call) annual;
  int annualCalls = 0;

  @override
  Stream<AnnualReviewIndexVm> watchAnnualReview() {
    final int call = annualCalls;
    annualCalls = annualCalls + 1;
    return annual(call);
  }
}

List<Override> annualReviewOverrides({
  required FakeSettingsAnnualReviewRepository repo,
  required SettingsActions? actions,
  required RecordingLinkOpener opener,
  required Clock clock,
}) => <Override>[
  settingsOpsStatusRepositoryProvider.overrideWithValue(repo),
  settingsActionsProvider.overrideWithValue(actions),
  settingsLinkOpenerProvider.overrideWithValue(opener),
  settingsClockProvider.overrideWithValue(clock),
];

Future<void> pumpAnnualReview(
  WidgetTester tester, {
  required List<Override> overrides,
}) async {
  tester.view.physicalSize = const Size(390, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: const MaterialApp(home: Scaffold(body: AnnualReviewEntry())),
    ),
  );
  await tester.pump();
  await tester.pump();
}

List<String?> annualHeadTexts(AnnualReviewIndexVm v) => <String?>[
  v.yearLabel,
  v.windowStateLabel,
];

List<String?> annualEntryLabels(AnnualReviewIndexVm v) => <String?>[
  for (final LinkAction e in v.entries) e.label,
];

List<String?> annualEntryTexts(LinkAction e) => <String?>[e.label];

List<String> annualEntryLinks(AnnualReviewIndexVm v) => <String>[
  for (final LinkAction e in v.entries) e.deepLink,
];

bool isAnnualEntryRow(Widget w) {
  final Key? k = w.key;
  return k is ValueKey<String> && k.value.startsWith('m9s12-entry-');
}

bool isAnyButton(Widget w) => w is ButtonStyleButton;

Set<String> annualReviewAllowed(AnnualReviewIndexVm v) => <String>{
  v.yearLabel,
  v.windowStateLabel,
  for (final LinkAction e in v.entries) e.label,
  ?v.pledgeLink?.label,
  v.asOf.label,
  ?v.asOf.staleLabel,
};

// ── R8b — M9 S04 fakes ──

class FakeSettingsAllocationRepository extends UnimplementedSettingsRepository {
  FakeSettingsAllocationRepository({required this.allocation});

  final Stream<AllocationEditorVm> Function(int call) allocation;
  int allocationCalls = 0;

  @override
  Stream<AllocationEditorVm> watchAllocationEditor() {
    final int call = allocationCalls;
    allocationCalls = allocationCalls + 1;
    return allocation(call);
  }
}

List<Override> allocationOverrides({
  required FakeSettingsAllocationRepository repo,
  required SettingsActions? actions,
  required RecordingLinkOpener opener,
  required Clock clock,
}) => <Override>[
  settingsRepositoryProvider.overrideWithValue(repo),
  settingsActionsProvider.overrideWithValue(actions),
  settingsLinkOpenerProvider.overrideWithValue(opener),
  settingsClockProvider.overrideWithValue(clock),
];

Future<void> pumpAllocation(
  WidgetTester tester, {
  required List<Override> overrides,
}) async {
  tester.view.physicalSize = const Size(390, 6000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: const MaterialApp(home: Scaffold(body: StrategyAllocation())),
    ),
  );
  await tester.pump();
  await tester.pump();
}

List<String?> allocationCardTexts(AllocationEditorVm v) => <String?>[
  v.current.label,
  v.current.weightsText,
  v.current.backtestText,
  v.current.honestNoteText,
];

List<String?> allocationRowTexts(AllocationReadOnlyRow r) => <String?>[
  r.label,
  r.valueText,
  ?r.noteText,
];

List<String?> allocationSectionTexts(AllocationReadOnlySection s) => <String?>[
  s.title,
  for (final AllocationReadOnlyRow r in s.rows) ...allocationRowTexts(r),
];

List<String?> allocationSectionsTexts(AllocationEditorVm v) => <String?>[
  for (final AllocationReadOnlySection s in v.sections)
    ...allocationSectionTexts(s),
];

List<String?> allocationPathTexts(AllocationEditorVm v) => <String?>[
  ...v.changePathLines,
];

List<AllocationReadOnlyRow> allocationRows(AllocationEditorVm v) =>
    <AllocationReadOnlyRow>[
      for (final AllocationReadOnlySection s in v.sections) ...s.rows,
    ];

bool isAllocationSection(Widget w) {
  final Key? k = w.key;
  return k is ValueKey<String> && k.value.startsWith('m9s04-section-');
}

bool isAllocationRow(Widget w) {
  final Key? k = w.key;
  return k is ValueKey<String> && k.value.startsWith('m9s04-row-');
}

Set<String> allocationAllowed(AllocationEditorVm v) => <String>{
  v.current.label,
  v.current.weightsText,
  v.current.backtestText,
  v.current.honestNoteText,
  for (final AllocationReadOnlySection s in v.sections) s.title,
  for (final AllocationReadOnlyRow r in allocationRows(v)) r.label,
  for (final AllocationReadOnlyRow r in allocationRows(v)) r.valueText,
  for (final AllocationReadOnlyRow r in allocationRows(v)) ?r.noteText,
  ...v.changePathLines,
  v.asOf.label,
  ?v.asOf.staleLabel,
};
