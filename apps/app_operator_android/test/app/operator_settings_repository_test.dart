// E11p3d-5d 설정 읽기 모델 operator 판 — M9 S02 키 목록(설계 13 §8 R129) — 메모리 금고 · 실 SQLite(sim) · 실제 시간(갱신 훅).
// 🆕 E11p3d-5e — M9 S01 설정 홈(R134) — 사실 = 화면 상태 · 키 목록 · 월 납입 운영값 · 레지스트리 본문 유무.

import 'dart:async';

import 'package:app_operator_android/app/operator_pledge.dart'
    show OperatorSafetyActions;
import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_settings_repository.dart';
import 'package:app_operator_android/app/operator_shell.dart'
    show kOperatorRouteBodies;
import 'package:app_operator_android/app/operator_view.dart';
import 'package:app_operator_android/engine/engine_boot.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:broker_gateway/broker_gateway.dart'
    show KisCredentials, KisEnvironment, KisKeySet, storeKisCredentials;
import 'package:core_engine/core_engine.dart'
    show
        DiagnosticsScreenTexts,
        P0sHumanInputs,
        P0sOpsConfig,
        P0sStrategyIds,
        RuleChangeGateTexts,
        SecretVaultError,
        TrustedClock,
        allocationEditorVmOfConfig,
        checkpointLabelOf,
        kSettingsAllocationLabel;
import 'package:core_engine/testing.dart' show MemorySecretVault;
import 'package:data_sync/data_sync.dart'
    show
        LedgerDiagnosticsSource,
        LedgerIntegrityCheck,
        OpsConfigCodes,
        OpsConfigUnavailable,
        SqliteConfigVersionStore,
        SqliteCredentialRegistry,
        p0sHumanDecisionFromText,
        SqliteOnboardingProgressStore,
        SqliteOnboardingStore;
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart'
    show
        AccountMappingVm,
        AccountRow,
        AllocationEditorVm,
        AppRoutes,
        CommandContext,
        CredentialCardVm,
        CredentialKindCodes,
        CredentialListVm,
        DiagnosticsScreenVm,
        FeatureFlags,
        OnboardingResultCodes,
        OnboardingSlotIds,
        OperatingMode,
        OperatingParamKeys,
        RuleChangeRequestSubmission,
        RunMode,
        SelfReportBalance,
        SelfReportPurpose,
        SettingsActionId,
        SettingsCard,
        SettingsGroup,
        SettingsHomeVm,
        SettingsSlotIds,
        SleeveMappingRow,
        StepState,
        TradeDate,
        UiLevel;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:sqlite3/sqlite3.dart' show Database;

import '../engine/support.dart';

class _Trusted implements TrustedClock {
  _Trusted(this.at);
  final DateTime at;
  @override
  DateTime? trustedNowUtc() => at;
}

void main() {
  tearDownAll(deleteTempDirs);

  late FakeClock clock;
  late LedgerFiles files;
  late MemorySecretVault vault;
  late OperatorRuntime rt;

  setUp(() {
    clock = FakeClock(kst(2026, 12, 1, 9, 0));
    files = openFiles(tempLedgerDir(), clock);
    vault = MemorySecretVault();
    rt = OperatorRuntime(files: files, clock: clock, vault: vault);
  });
  tearDown(() => files.close());

  Future<void> until(bool Function() ok) async {
    final Stopwatch w = Stopwatch()..start();
    while (!ok() && w.elapsed < const Duration(seconds: 5)) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }

  SqliteOnboardingProgressStore progress() =>
      SqliteOnboardingProgressStore(files.sim, clock: clock);

  // 🆕 R196 — 목록 = 실전 · ISA · 연금저축 · 모의 4벌(표본 차례) → 모의 카드는 종류로 고른다.
  CredentialCardVm card(CredentialListVm v) => v.cards.singleWhere(
    (CredentialCardVm c) => c.kind == CredentialKindCodes.kisPaper,
  );

  test('🔴 금고 비었음 · 기록 없음 = 미등록(모의 = 필수 · 할 일) · 칸 + «검증 후 저장»', () async {
    final CredentialCardVm c = card(
      await OperatorSettingsRepository(rt).credentials(),
    );
    expect(
      (c.healthCode, c.level, c.requirementLabel),
      ('NOT_REGISTERED', UiLevel.act, '필수'),
    );
    expect(c.credentialSlotId, OnboardingSlotIds.secretKisMock);
    expect(c.verifyAction?.label, '검증 후 저장');
  });

  test('🔴 금고 저장 + o_02 통과 = 정상 · 칸 없음 · «다시 검증» · 마지막 검증 줄(KST)', () async {
    await storeKisCredentials(
      vault,
      KisKeySet.paper,
      KisCredentials(
        environment: KisEnvironment.mock,
        appKey: 'PSTESTAPPKEY0000000000001',
        appSecret: 'TESTSECRETVALUEabcdefghijklmnop9876',
        accountNo: '12345678',
      ),
    );
    progress().record('o_02', StepState.verified);
    final CredentialCardVm c = card(
      await OperatorSettingsRepository(rt).credentials(),
    );
    expect((c.healthCode, c.healthLabel, c.level), ('OK', '정상', UiLevel.ok));
    expect(c.credentialSlotId, isNull);
    expect(c.verifyAction?.label, '다시 검증');
    expect(c.lastVerifiedText, '마지막 검증 12-01 09:00 · 통과');
  });

  test('🔴 거절 기록 → 다시 낸다(진척 표 · 실제 갱신 훅) · 금고 없는 조립 = 저장 안 됨으로 본다', () async {
    final List<CredentialListVm> got = <CredentialListVm>[];
    final StreamSubscription<CredentialListVm> sub = OperatorSettingsRepository(
      rt,
    ).watchCredentials().listen(got.add);
    addTearDown(sub.cancel);
    await until(() => got.isNotEmpty);
    expect(card(got.last).healthCode, 'NOT_REGISTERED');
    progress().record(
      'o_02',
      StepState.failed,
      failureReasonCode: OnboardingResultCodes.credentialRejected,
    );
    await until(() => card(got.last).healthCode == 'INVALID');
    expect(
      card(got.last).lastVerifiedText,
      '마지막 검증 12-01 09:00 · 거절(CREDENTIAL_REJECTED)',
    );
    final CredentialCardVm noVault = card(
      await OperatorSettingsRepository(
        OperatorRuntime(files: files, clock: clock),
      ).credentials(),
    );
    expect(noVault.healthCode, 'INVALID');
  });

  test('🔴 실행 모드 = 화면 상태(없음 = 모의) · 화면 상태가 바뀌면 다시 낸다', () async {
    expect(
      card(await OperatorSettingsRepository(rt).credentials()).requirementLabel,
      '필수',
    );
    final List<CredentialListVm> got = <CredentialListVm>[];
    final StreamSubscription<CredentialListVm> sub = OperatorSettingsRepository(
      rt,
    ).watchCredentials().listen(got.add);
    addTearDown(sub.cancel);
    await until(() => got.isNotEmpty);
    final int n = got.length;
    writeSimMode(files.sim, clock, committed: OperatingMode.autoTrade);
    clock.now = clock.now.add(const Duration(minutes: 1));
    rt.view.value = operatorViewOf(
      await bootEngine(files, clock: clock),
      files,
    );
    await until(() => got.length > n);
    expect(got.length, greaterThan(n));
  });

  // ── 🆕 R134 — S01 설정 홈 ──────────────────────────────────────────────

  OperatorView viewOf(
    Database db, {
    String hash = 'cfg_test',
    RunMode run = RunMode.simInternal,
    OperatingMode op = OperatingMode.autoTrade,
  }) => OperatorView(
    db: db,
    flags: FeatureFlags(
      satelliteEnabled: false,
      webViewerEnabled: false,
      calendarEnabled: false,
      runMode: run,
      operatingMode: op,
      configHash: hash,
    ),
  );

  void setContribution(Database db, int won) => db.execute(
    'INSERT INTO operating_param_log(param_key, value_text, changed_at, effective_from, action_run_id, device_id) '
    "VALUES (?, ?, ?, '2026-11-01', ?, 'test-device')",
    <Object?>[
      OperatingParamKeys.monthlyContribution,
      '$won',
      clock.nowUtc().toIso8601String(),
      'run-$won',
    ],
  );

  List<String> codes(SettingsHomeVm vm) => <String>[
    for (final SettingsGroup g in vm.groups)
      for (final SettingsCard c in g.cards) c.code,
  ];

  SettingsCard? cardOf(SettingsHomeVm vm, String code) {
    for (final SettingsGroup g in vm.groups) {
      for (final SettingsCard c in g.cards) {
        if (c.code == code) return c;
      }
    }
    return null;
  }

  bool onlyS02(String r) => r == AppRoutes.settingsCredentials;

  test('🆕 R196 · K208 — S02 실전 · ISA 카드 = 금고 + 지금 원장 키 검증 기록 · SIM 미등록 = 봉인 + 칸 + «검증 후 저장» · 기록이 바뀌면 다시 낸다', () async {
    rt.view.value = viewOf(files.sim);
    final List<CredentialListVm> got = <CredentialListVm>[];
    final StreamSubscription<CredentialListVm> sub = OperatorSettingsRepository(
      rt,
    ).watchCredentials().listen(got.add);
    addTearDown(sub.cancel);
    await until(() => got.isNotEmpty);
    expect(
      <String>[for (final CredentialCardVm c in got.last.cards) c.kind],
      <String>[
        CredentialKindCodes.kisLive,
        CredentialKindCodes.kisIsa,
        CredentialKindCodes.kisPension, // 🔵 R387
        CredentialKindCodes.kisPaper,
      ],
    );
    final CredentialCardVm live0 = got.last.cards.first;
    expect(
      (
        live0.healthCode,
        live0.sealLabel != null,
        live0.credentialSlotId,
        live0.verifyAction?.label,
      ),
      ('NOT_REGISTERED', true, SettingsSlotIds.secretKisLive, '검증 후 저장'),
    );
    expect(got.last.modeNotice, isNotNull);
    await storeKisCredentials(
      vault,
      KisKeySet.live,
      KisCredentials(
        environment: KisEnvironment.live,
        appKey: 'PSTESTAPPKEY0000000000001',
        appSecret: 'TESTSECRETVALUEabcdefghijklmnop9876',
        accountNo: '87654321',
      ),
    );
    SqliteCredentialRegistry(files.sim, clock: clock).recordVerification(
      alias: 'kis_live',
      kind: CredentialKindCodes.kisLive,
      keystoreRef: 'kis.live',
      passed: true,
    );
    await until(() => got.last.cards.first.healthCode == 'OK');
    final CredentialCardVm live1 = got.last.cards.first;
    // SIM 통과 = 봉인 그대로 · 동작 0(봉인 해제 컨트롤 0).
    expect(
      (
        live1.level,
        live1.credentialSlotId,
        live1.verifyAction,
        live1.lastVerifiedText,
      ),
      (UiLevel.info, null, null, '마지막 검증 12-01 09:00 · 통과'),
    );
    // ISA 카드는 실전 세트 기록을 집지 않는다(세트별 기록).
    expect(
      (got.last.cards[1].healthCode, got.last.cards[1].lastVerifiedText),
      ('NOT_REGISTERED', null),
    );
    // 🔴 R387 — 위탁 키가 있어도 연금저축 카드는 미등록 그대로 + 제 칸(위탁 키를 빌려 «정상» 이 되지 않는다).
    final CredentialCardVm pension = got.last.cards[2];
    expect(
      (pension.healthCode, pension.lastVerifiedText, pension.credentialSlotId),
      ('NOT_REGISTERED', null, SettingsSlotIds.secretKisPension),
    );
    expect(pension.verifyAction?.args, <String, String>{'kind': 'KIS_PENSION'});
  });

  test('🆕 H1-5 = H2-01(미결 233 ⓒ) — 금고를 못 열면 = 키 목록 스트림 오류(«미등록»으로 지어내지 않는다 · K206) · 🆕 R301 설정 홈 = 키 카드만 «읽지 못했습니다» · 다음 계기에 다시 읽는다', () async {
    rt.view.value = viewOf(files.sim);
    vault.failReadsOf.add('kis.live.app_key');
    final List<CredentialListVm> got = <CredentialListVm>[];
    final List<Object> errors = <Object>[];
    final StreamSubscription<CredentialListVm> sub = OperatorSettingsRepository(
      rt,
    ).watchCredentials().listen(got.add, onError: errors.add);
    addTearDown(sub.cancel);
    await until(() => errors.isNotEmpty || got.isNotEmpty);
    expect(got, isEmpty);
    expect(errors.single, isA<SecretVaultError>());
    expect('${errors.single}', contains('kis.live.app_key'));
    // 🆕 R301(미결 290) — 설정 홈은 서고(런북 · 백업 · 기기로 가는 길이 남는다) 키 카드만 «읽지 못했습니다»(«미등록» · 배지 0).
    final List<SettingsHomeVm> homes = <SettingsHomeVm>[];
    final List<Object> homeErrors = <Object>[];
    final StreamSubscription<SettingsHomeVm> h = OperatorSettingsRepository(
      rt,
      hasBody: (String _) => true,
    ).watchHome().listen(homes.add, onError: homeErrors.add);
    addTearDown(h.cancel);
    await until(() => homes.isNotEmpty || homeErrors.isNotEmpty);
    expect(homeErrors, isEmpty);
    expect(
      cardOf(homes.last, 'SET_CREDENTIALS'),
      const SettingsCard(
        code: 'SET_CREDENTIALS',
        title: '증권사 키',
        level: UiLevel.watch,
        statusLabel: '증권사 키 상태를 읽지 못했습니다',
        route: AppRoutes.settingsCredentials,
      ),
    );
    expect(
      codes(homes.last),
      containsAll(<String>[
        'SET_RUNBOOKS',
        'SET_HANDBOOK',
        'SET_BACKUP',
        'SET_DEVICES',
        'SET_DEVICE_RISK',
      ]),
    );
    // 금고가 다시 열리면 = 다음 계기(진척 표 갱신)에 정상 카드.
    vault.failReadsOf.clear();
    progress().record('o_02', StepState.inProgress);
    await until(() => got.isNotEmpty);
    expect(got.last.cards.first.healthCode, 'NOT_REGISTERED');
    await until(
      () => cardOf(homes.last, 'SET_CREDENTIALS')?.level == UiLevel.act,
    );
    expect(
      (
        cardOf(homes.last, 'SET_CREDENTIALS')?.statusLabel,
        cardOf(homes.last, 'SET_CREDENTIALS')?.attentionText,
      ),
      ('4벌 중 1벌 확인 필요', '1'),
    );
    expect(homeErrors, isEmpty);
  });

  test(
    '🆕 H1-5 — 모의 세트 금고를 못 열면 = 키 목록 · 계좌 스트림 오류(모의 «미등록» · «계좌 없음» 0)',
    () async {
      rt.view.value = viewOf(files.sim);
      vault.failReadsOf.add('kis.paper.app_key');
      await expectLater(
        OperatorSettingsRepository(rt).watchCredentials(),
        emitsError(isA<SecretVaultError>()),
      );
      await expectLater(
        OperatorSettingsRepository(rt).accountMapping(),
        throwsA(isA<SecretVaultError>()),
      );
    },
  );

  test('🔴 설정 홈 — 화면 상태 없음(온보딩 전) = 오류(지어내지 않는다)', () async {
    await expectLater(
      OperatorSettingsRepository(rt).watchHome(),
      emitsError(isA<StateError>()),
    );
  });

  test('🔴 설정 홈 = 엔진 VM — 칩 · 키(금고 비었음 = 미등록 ACT) · 운용 · 월 납입 기본값 · 전략 · 링크 = 본문 있는 화면만', () async {
    rt.view.value = viewOf(files.sim);
    final SettingsHomeVm vm = await OperatorSettingsRepository(
      rt,
      hasBody: onlyS02,
    ).home();
    expect(vm.statusChip.label, '모의 · 앱 안에서 가상 체결 · 자동 매매');
    expect(codes(vm), <String>[
      'SET_CREDENTIALS',
      'SET_OPERATIONS',
      'SET_CONTRIBUTION',
      'SET_ALLOCATION',
    ]);
    expect(
      cardOf(vm, 'SET_CREDENTIALS'),
      const SettingsCard(
        code: 'SET_CREDENTIALS',
        title: '증권사 키',
        level: UiLevel.act,
        statusLabel: '4벌 중 1벌 확인 필요',
        attentionText: '1',
        route: AppRoutes.settingsCredentials,
      ),
    );
    expect(cardOf(vm, 'SET_OPERATIONS')?.statusLabel, '모의 · 자동 매매');
    expect(cardOf(vm, 'SET_CONTRIBUTION')?.statusLabel, '월 10만원');
    expect(
      (
        cardOf(vm, 'SET_ALLOCATION')?.statusLabel,
        cardOf(vm, 'SET_ALLOCATION')?.level,
      ),
      ('balanced(P0S)', UiLevel.ok),
    );
    expect(vm.asOf.label, '설정 기준 2026-12-01 09:00');
    // 기본 조립(본문 판정 없음) = 링크 0.
    final SettingsHomeVm bare = await OperatorSettingsRepository(rt).home();
    expect(
      bare.groups
          .expand((SettingsGroup g) => g.cards)
          .map((SettingsCard c) => c.route),
      everyElement(isNull),
    );
  });

  test('🔴 운영 설정 지문 없음 = 전략 카드 WATCH · 실전 · 투자 안내 = 칩 «골든벡터 판정 보류»', () async {
    rt.view.value = viewOf(
      files.sim,
      hash: '',
      run: RunMode.live,
      op: OperatingMode.advisory,
    );
    final SettingsHomeVm vm = await OperatorSettingsRepository(rt).home();
    expect(
      (
        cardOf(vm, 'SET_ALLOCATION')?.statusLabel,
        cardOf(vm, 'SET_ALLOCATION')?.level,
      ),
      ('운영 설정을 읽지 못했습니다', UiLevel.watch),
    );
    expect(
      (vm.statusChip.label, vm.statusChip.level),
      ('실전 · 투자 안내 · 계산 검사 판정 보류', UiLevel.watch),
    );
    expect(cardOf(vm, 'SET_OPERATIONS')?.statusLabel, '실전 · 투자 안내');
  });

  test('🔴 월 납입 읽기 실패 = 그 카드만 빠진다(설정 홈 전체를 막지 않는다)', () async {
    rt.view.value = viewOf(files.sim);
    files.sim.execute('DROP TABLE operating_param_log');
    final SettingsHomeVm vm = await OperatorSettingsRepository(rt).home();
    expect(cardOf(vm, 'SET_CONTRIBUTION'), isNull);
    expect(cardOf(vm, 'SET_CREDENTIALS'), isNotNull);
  });

  // ── 🆕 R295(미결 283) — S01 → M5-9 규칙 변경 게이트 ──────────────────────────

  bool onlyGate(String r) => r == AppRoutes.m5RuleChangeGate;

  String register() => SqliteConfigVersionStore(
    files.sim,
    clock: clock,
  ).register(<String, Object?>{'p0s': true, 'v': 1});

  test(
    '🔴 R295 — 등재된 설정이 없으면(모의 시작 전) INFO «모의 시작을 마치면 …» · 배지 0 · 길은 있다',
    () async {
      rt.view.value = viewOf(files.sim, hash: '');
      expect(
        cardOf(
          await OperatorSettingsRepository(rt, hasBody: onlyGate).home(),
          'SET_RULE_CHANGE',
        ),
        const SettingsCard(
          code: 'SET_RULE_CHANGE',
          title: '규칙 변경 화면',
          level: UiLevel.info,
          statusLabel: RuleChangeGateTexts.headlineNoConfig,
          route: AppRoutes.m5RuleChangeGate,
        ),
      );
    },
  );

  test(
    '🔴 R295 — 첫 승인 차례 = ACT · 배지 1 → 요청하면 그 자리에서 다시 낸다(냉각 중 WATCH · 배지 0)',
    () async {
      final OperatorRuntime r = OperatorRuntime(
        files: files,
        clock: clock,
        vault: vault,
        trusted: _Trusted(clock.nowUtc()),
      );
      final String hash = register();
      r.view.value = viewOf(files.sim, hash: hash);
      final List<SettingsHomeVm> got = <SettingsHomeVm>[];
      final StreamSubscription<SettingsHomeVm> sub = OperatorSettingsRepository(
        r,
        hasBody: onlyGate,
      ).watchHome().listen(got.add);
      addTearDown(sub.cancel);
      await until(() => got.isNotEmpty);
      expect(
        cardOf(got.last, 'SET_RULE_CHANGE'),
        const SettingsCard(
          code: 'SET_RULE_CHANGE',
          title: '규칙 변경 화면',
          level: UiLevel.act,
          statusLabel: RuleChangeGateTexts.headlineFirst,
          attentionText: '1',
          route: AppRoutes.m5RuleChangeGate,
        ),
      );
      final int n = got.length;
      expect(
        (await OperatorSafetyActions(r).runRuleChangeRequest(
          RuleChangeRequestSubmission(
            candidateId: hash,
            reason: '첫 승인',
            rollbackMethod: '이전 설정으로',
            rationaleBefore: '모의 체험 결과',
            expectedOutcome: '실전 기동 조건',
            ruleCited: '03 §6-4',
          ),
        )).reasonCode,
        isNull,
      );
      await until(() => got.length > n);
      expect(
        cardOf(got.last, 'SET_RULE_CHANGE'),
        const SettingsCard(
          code: 'SET_RULE_CHANGE',
          title: '규칙 변경 화면',
          level: UiLevel.watch,
          statusLabel: RuleChangeGateTexts.headlineCooling,
          route: AppRoutes.m5RuleChangeGate,
        ),
      );
    },
  );

  test('🔴 R295 — 게이트를 읽지 못해도 설정 홈 전체를 막지 않고 길도 남는다(WATCH 한 줄)', () async {
    rt.view.value = viewOf(files.sim);
    files.sim.execute('PRAGMA foreign_keys = OFF');
    files.sim.execute('DROP TABLE rule_change_decision');
    final SettingsHomeVm vm = await OperatorSettingsRepository(
      rt,
      hasBody: onlyGate,
    ).home();
    expect(
      cardOf(vm, 'SET_RULE_CHANGE'),
      const SettingsCard(
        code: 'SET_RULE_CHANGE',
        title: '규칙 변경 화면',
        level: UiLevel.watch,
        statusLabel: '규칙 변경 상태를 읽지 못했습니다',
        route: AppRoutes.m5RuleChangeGate,
      ),
    );
    expect(cardOf(vm, 'SET_CREDENTIALS'), isNotNull);
  });

  test('🔴 R295 — 본문이 등록되지 않았으면 카드 부재(없는 화면으로 보내지 않는다)', () async {
    rt.view.value = viewOf(files.sim);
    expect(
      cardOf(
        await OperatorSettingsRepository(rt, hasBody: onlyS02).home(),
        'SET_RULE_CHANGE',
      ),
      isNull,
    );
  });

  // ── 🆕 R301(미결 290) — 런북 목록 · 핸드북 · 기기 점검으로 가는 길 ─────────────

  test(
    '🔴 R301 · R393 — 조립 레지스트리의 본문 = 네 카드가 선다(길) · 본문이 없는 조립 = 부재',
    () async {
      rt.view.value = viewOf(files.sim);
      final SettingsHomeVm vm = await OperatorSettingsRepository(
        rt,
        hasBody: kOperatorRouteBodies.byPattern.containsKey,
      ).home();
      for (final (String code, String title, String route)
          in <(String, String, String)>[
            ('SET_RUNBOOKS', '대응 절차 목록', AppRoutes.opsRunbooks),
            ('SET_HANDBOOK', '핸드북', AppRoutes.handbookIndex),
            ('SET_DEVICE_RISK', '기기 점검', AppRoutes.opsDeviceRisk),
            // 🆕 R393(미결 495) — 입출금 · 분배금 기록.
            ('SET_LEDGER_EVENT', '입출금 · 분배금 기록', AppRoutes.ledgerEvent),
          ]) {
        expect(
          cardOf(vm, code),
          SettingsCard(
            code: code,
            title: title,
            level: UiLevel.info,
            route: route,
          ),
          reason: code,
        );
        expect(
          cardOf(
            await OperatorSettingsRepository(rt, hasBody: onlyS02).home(),
            code,
          ),
          isNull,
          reason: code,
        );
      }
      // 장애 때 = 더보기 맨 위(일반 설정 본문이 아직 없다 → 문서 두 줄이 첫 묶음).
      expect(vm.groups.first.label, '일반');
      expect(vm.groups.first.cards.map((SettingsCard c) => c.title), <String>[
        '대응 절차 목록',
        '핸드북',
      ]);
    },
  );

  test(
    '🔴 다시 낸다 — 월 납입 기록(화면 상태 원장) · 키 검증 기록(sim 진척) · 같은 값은 다시 내지 않는다',
    () async {
      rt.view.value = viewOf(files.sim);
      final List<SettingsHomeVm> got = <SettingsHomeVm>[];
      final StreamSubscription<SettingsHomeVm> sub = OperatorSettingsRepository(
        rt,
      ).watchHome().listen(got.add);
      addTearDown(sub.cancel);
      await until(() => got.isNotEmpty);
      expect(cardOf(got.last, 'SET_CONTRIBUTION')?.statusLabel, '월 10만원');
      setContribution(files.sim, 200000);
      await until(
        () => cardOf(got.last, 'SET_CONTRIBUTION')?.statusLabel == '월 20만원',
      );
      expect(cardOf(got.last, 'SET_CONTRIBUTION')?.statusLabel, '월 20만원');
      // 🆕 R196 — 모의 키 저장 + 통과 기록 → 확인 필요 0 · 실전 3벌 미등록(SIM = INFO).
      await storeKisCredentials(
        vault,
        KisKeySet.paper,
        KisCredentials(
          environment: KisEnvironment.mock,
          appKey: 'PSTESTAPPKEY0000000000001',
          appSecret: 'TESTSECRETVALUEabcdefghijklmnop9876',
          accountNo: '12345678',
        ),
      );
      progress().record('o_02', StepState.verified);
      await until(
        () => cardOf(got.last, 'SET_CREDENTIALS')?.statusLabel == '4벌 중 3벌 미등록',
      );
      expect(cardOf(got.last, 'SET_CREDENTIALS')?.statusLabel, '4벌 중 3벌 미등록');
      final int n = got.length;
      // 다른 표 · 같은 값 = 다시 내지 않는다.
      progress().record('o_02', StepState.verified);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(got.length, n);
    },
  );

  test('🔴 화면 상태가 바뀌면 월 납입 감시를 새 원장으로 옮긴다', () async {
    rt.view.value = viewOf(files.sim);
    final List<SettingsHomeVm> got = <SettingsHomeVm>[];
    final StreamSubscription<SettingsHomeVm> sub = OperatorSettingsRepository(
      rt,
    ).watchHome().listen(got.add);
    addTearDown(sub.cancel);
    await until(() => got.isNotEmpty);
    final Database live = writeLiveMode(tempLedgerDir(), clock);
    addTearDown(live.close);
    rt.view.value = viewOf(live, run: RunMode.live);
    await until(() => got.last.statusChip.label.startsWith('실전'));
    expect(cardOf(got.last, 'SET_CONTRIBUTION')?.statusLabel, '월 10만원');
    setContribution(live, 300000);
    await until(
      () => cardOf(got.last, 'SET_CONTRIBUTION')?.statusLabel == '월 30만원',
    );
    expect(cardOf(got.last, 'SET_CONTRIBUTION')?.statusLabel, '월 30만원');
  });

  // ── 🆕 R151 — S03 계좌 · 매핑 ───────────────────────────────────────────

  Future<void> storePaper() => storeKisCredentials(
    vault,
    KisKeySet.paper,
    KisCredentials(
      environment: KisEnvironment.mock,
      appKey: 'PSTESTAPPKEY0000000000001',
      appSecret: 'TESTSECRETVALUEabcdefghijklmnop9876',
      accountNo: '12345678',
    ),
  );

  test(
    '🔴 계좌 — 화면 상태 없음 = 오류 · 금고 비었음 = 모의 «등록 전» · 운영 설정 없음 = 슬리브 셋 미지정',
    () async {
      await expectLater(
        OperatorSettingsRepository(rt).accountMapping(),
        throwsA(isA<StateError>()),
      );
      rt.view.value = viewOf(files.sim);
      final AccountMappingVm vm = await OperatorSettingsRepository(rt)
          .accountMapping();
      expect(vm.accounts.single.maskedNumberText, '등록 전');
      expect(vm.accounts.single.level, UiLevel.act);
      expect(
        vm.mappings.map((SleeveMappingRow m) => m.statusLine).toSet(),
        <String>{'계좌를 정하지 않았습니다. 이 슬리브의 주문은 내지 않습니다.'},
      );
    },
  );

  test(
    '🔴 계좌 — 금고의 모의 번호 = 엔진 마스킹 · 검증 통과 = 잔고 확인 줄 · 원번호 0 · 검증 기록 → 다시 낸다',
    () async {
      await storePaper();
      rt.view.value = viewOf(files.sim);
      final List<AccountMappingVm> got = <AccountMappingVm>[];
      final StreamSubscription<AccountMappingVm> sub =
          OperatorSettingsRepository(rt).watchAccountMapping().listen(got.add);
      addTearDown(sub.cancel);
      await until(() => got.isNotEmpty);
      final AccountRow first = got.last.accounts.single;
      expect(first.maskedNumberText, '****5678');
      expect(first.checkText, '모의 서버 잔고 확인 기록 없음');
      // 거절 기록 = 잔고 확인이 아니다(통과만 «잔고 확인»).
      progress().record(
        'o_02',
        StepState.failed,
        failureReasonCode: OnboardingResultCodes.credentialRejected,
      );
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(got.last.accounts.single.checkText, '모의 서버 잔고 확인 기록 없음');
      progress().record('o_02', StepState.verified);
      await until(
        () => got.last.accounts.single.checkText == '모의 서버 잔고 확인 12-01 09:00',
      );
      expect(got.last.accounts.single.level, UiLevel.info);
      expect(got.last.toJson().toString().contains('12345678'), isFalse);
    },
  );

  test(
    '🔴 계좌 — 모의 개시 판(운영 설정 등재 + 개시 결정)이 서면 슬리브 = 그 판의 별칭(다시 낸다 · 같은 원장)',
    () async {
      const Map<String, String> accounts = <String, String>{
        P0sStrategyIds.sleeveA: 'general',
        P0sStrategyIds.sleeveB: 'pension',
        P0sStrategyIds.sleeveC: 'general',
        P0sStrategyIds.pot: 'general',
      };
      rt.view.value = viewOf(files.sim);
      final List<AccountMappingVm> got = <AccountMappingVm>[];
      final StreamSubscription<AccountMappingVm> sub =
          OperatorSettingsRepository(rt).watchAccountMapping().listen(got.add);
      addTearDown(sub.cancel);
      await until(() => got.isNotEmpty);
      expect(got.last.mappings.first.accountLabel, isNull);
      final String hash = SqliteConfigVersionStore(files.sim, clock: clock)
          .register(
            P0sOpsConfig.of(
              P0sHumanInputs(aSymbol: '999990', accountByStrategy: accounts),
            ).content(),
          );
      final SqliteOnboardingStore s = SqliteOnboardingStore(
        files.sim,
        clock: clock,
      );
      expect(s.selectOperatingMode(OperatingMode.autoTrade).ok, true);
      expect(
        s
            .declareSimOpening(
              SelfReportBalance(
                asOfTradeDate: const TradeDate('2026-12-01'),
                purpose: SelfReportPurpose.simOpening,
                sessionStartedAt: clock.now,
                lines: const [],
                cashKrw: Decimal.parse('10000000'),
                accountAlias: 'general',
                declaredComplete: true,
                context: const CommandContext(
                  runMode: RunMode.simInternal,
                  operatingMode: OperatingMode.autoTrade,
                  leaseEpoch: 0,
                  deviceId: 'dev-1',
                ),
              ),
              accountByStrategy: accounts,
              configHash: hash,
            )
            .ok,
        true,
      );
      await until(() => got.last.mappings.first.accountLabel != null);
      expect(
        got.last.mappings
            .map((SleeveMappingRow m) => (m.accountLabel, m.level))
            .toList(),
        <(String?, UiLevel)>[
          ('general', UiLevel.ok),
          ('pension', UiLevel.ok),
          ('general', UiLevel.ok),
        ],
      );
      expect(
        got.last.mappings.first.subbookLine,
        'POT(슬리브 A가 쉬는 동안 굴리는 돈)도 이 계좌에서 운용합니다.',
      );
    },
  );

  test('🔴 R154 — 정한 사람 값(실행 묶음)이 있고 모의 개시 판 없음 = 슬리브 = 그 별칭 표시 글자 · «모의 개시 전» INFO', () async {
    final OperatorRuntime withHuman = OperatorRuntime(
      files: files,
      clock: clock,
      vault: vault,
      humanDecision: p0sHumanDecisionFromText(
        '{"version": 1, "decision": "R153", "sleeve_a_symbol": "229200", '
        '"accounts": {"P0S_A": "isa", "P0S_B": "pension", "P0S_C": "general", "P0S_POT": "isa"}, '
        '"account_labels": {"isa": "ISA", "pension": "연금저축", "general": "일반 위탁"}, '
        '"account_types": {"isa": "ISA", "pension": "PENSION_SAVINGS", "general": "TAXABLE"}}',
      ),
    );
    withHuman.view.value = viewOf(files.sim);
    final AccountMappingVm vm = await OperatorSettingsRepository(withHuman)
        .accountMapping();
    expect(
      vm.mappings
          .map((SleeveMappingRow m) => (m.accountLabel, m.level))
          .toList(),
      <(String?, UiLevel)>[
        ('ISA', UiLevel.info),
        ('연금저축', UiLevel.info),
        ('일반 위탁', UiLevel.info),
      ],
    );
    expect(vm.mappings.first.statusLine, '모의투자 시작 전입니다. 시작하면 이 계좌로 운영합니다.');
    expect(vm.accounts.map((AccountRow a) => a.label).toList(), <String>[
      'ISA',
      '연금저축',
      '일반 위탁',
      '모의투자',
    ]);
  });

  // 🆕 E11q-s05(R252) — S05 운용 관리 = 엔진 VM(뒤집은 단언 — 원천 없음 오류 → 화면 상태 없음만 오류 · 본 시험 = operator_operations_test).
  test('🔴 운용 관리 — 화면 상태 없음(온보딩 전) = 오류(지어내지 않는다)', () async {
    final OperatorSettingsRepository r = OperatorSettingsRepository(rt);
    await expectLater(r.watchOperations(), emitsError(isA<StateError>()));
  });

  // ── 🆕 E11q-s04a — S04 배분 첫 판(운영 설정 판 · 못 읽으면 오류 — K206) ──────────────

  const Map<String, String> s04Accounts = <String, String>{
    P0sStrategyIds.sleeveA: 'general',
    P0sStrategyIds.sleeveB: 'pension',
    P0sStrategyIds.sleeveC: 'general',
    P0sStrategyIds.pot: 'general',
  };

  /// 운영 설정 판을 등재한다(`config_versions`) — 지문.
  String registerS04() =>
      SqliteConfigVersionStore(files.sim, clock: clock).register(
        P0sOpsConfig.of(
          P0sHumanInputs(aSymbol: '999990', accountByStrategy: s04Accounts),
        ).content(),
      );

  /// 모의 개시 판(운영 설정 등재 + 개시 결정)을 세운다.
  void openSimS04([String? registered]) {
    final String hash = registered ?? registerS04();
    final SqliteOnboardingStore s = SqliteOnboardingStore(
      files.sim,
      clock: clock,
    );
    expect(s.selectOperatingMode(OperatingMode.autoTrade).ok, true);
    expect(
      s
          .declareSimOpening(
            SelfReportBalance(
              asOfTradeDate: const TradeDate('2026-12-01'),
              purpose: SelfReportPurpose.simOpening,
              sessionStartedAt: clock.now,
              lines: const [],
              cashKrw: Decimal.parse('10000000'),
              accountAlias: 'general',
              declaredComplete: true,
              context: const CommandContext(
                runMode: RunMode.simInternal,
                operatingMode: OperatingMode.autoTrade,
                leaseEpoch: 0,
                deviceId: 'dev-1',
              ),
            ),
            accountByStrategy: s04Accounts,
            configHash: hash,
          )
          .ok,
      true,
    );
  }

  test(
    '🔴 S04 — 모의 개시 판이 있으면 첫 값 = 그 판으로 지은 엔진 VM(카드 = S01 카드 상태 줄과 같은 글자)',
    () async {
      openSimS04();
      rt.view.value = viewOf(files.sim);
      final AllocationEditorVm vm = await OperatorSettingsRepository(rt)
          .watchAllocationEditor()
          .first;
      expect(
        vm,
        allocationEditorVmOfConfig(
          P0sOpsConfig.of(
            P0sHumanInputs(aSymbol: '999990', accountByStrategy: s04Accounts),
          ),
          nowUtc: clock.nowUtc(),
        ),
      );
      expect(vm.current.label, kSettingsAllocationLabel);
      expect(vm.sections, hasLength(3));
      expect(vm.asOf.observedAt, clock.nowUtc());
    },
  );

  test('🔴 S04 — 모의 개시 결정 없음 = 스트림 오류 OPS_CONFIG_NO_OPENING · 값 0(정본 기본값을 읽은 것처럼 보이지 않는다 · K206)', () async {
    rt.view.value = viewOf(files.sim);
    final List<AllocationEditorVm> got = <AllocationEditorVm>[];
    final List<Object> errors = <Object>[];
    final StreamSubscription<AllocationEditorVm> sub =
        OperatorSettingsRepository(rt)
            .watchAllocationEditor()
            .listen(got.add, onError: errors.add);
    addTearDown(sub.cancel);
    await until(() => errors.isNotEmpty);
    expect(errors.first, isA<OpsConfigUnavailable>());
    expect(
      (errors.first as OpsConfigUnavailable).code,
      OpsConfigCodes.noOpening,
    );
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(got, isEmpty);
  });

  test('🆕 리뷰 3차 A-1(R265) — 실전 원장 화면 = S04 배분 · S03 매핑 = 실전 개시 판(모의 원장 판 0 · «개시 없음» 오류 0)', () async {
    final P0sOpsConfig cfg = P0sOpsConfig.of(
      P0sHumanInputs(aSymbol: '999990', accountByStrategy: s04Accounts),
    );
    final Database live = writeLiveMode(tempLedgerDir(), clock);
    addTearDown(live.close);
    writeLiveOpening(live, clock, cfg);
    rt.view.value = viewOf(live, run: RunMode.live);
    final OperatorSettingsRepository r = OperatorSettingsRepository(rt);
    expect(
      await r.allocationEditor(),
      allocationEditorVmOfConfig(cfg, nowUtc: clock.nowUtc()),
    );
    final AccountMappingVm vm = await r.accountMapping();
    expect(
      vm.mappings.map((SleeveMappingRow m) => m.statusLine),
      isNot(contains('계좌를 정하지 않았습니다. 이 슬리브의 주문은 내지 않습니다.')),
    );
    // 같은 실전 원장을 모의 모드로 = 모의 개시 없음(실전 판을 빌리지 않는다).
    rt.view.value = viewOf(live);
    await expectLater(
      r.allocationEditor(),
      throwsA(isA<OpsConfigUnavailable>()),
    );
  });

  test('🔴 R423(미결 551 ⓐ) — S03 실전 계좌 = 금고의 그 키 세트 + 화면 원장의 조회 검증 기록 · 기록이 바뀌면 다시 낸다 · 금고를 못 열면 오류', () async {
    const Map<String, String> byAlias = <String, String>{
      P0sStrategyIds.sleeveA: 'isa',
      P0sStrategyIds.sleeveB: 'pension',
      P0sStrategyIds.sleeveC: 'general',
      P0sStrategyIds.pot: 'isa',
    };
    final Database live = writeLiveMode(tempLedgerDir(), clock);
    addTearDown(live.close);
    writeLiveOpening(
      live,
      clock,
      P0sOpsConfig.of(
        P0sHumanInputs(aSymbol: '999990', accountByStrategy: byAlias),
      ),
    );
    rt.view.value = viewOf(live, run: RunMode.live);
    void check(String kind, String ref, {bool passed = true}) =>
        SqliteCredentialRegistry(live, clock: clock).recordVerification(
          alias: ref.replaceAll('.', '_'),
          kind: kind,
          keystoreRef: ref,
          passed: passed,
        );
    for (final (KisKeySet set, String no, String product)
        in <(KisKeySet, String, String)>[
          (KisKeySet.live, '60000011', '01'),
          (KisKeySet.isa, '60000022', '01'),
          (KisKeySet.pension, '60000033', '22'),
        ]) {
      await storeKisCredentials(
        vault,
        set,
        KisCredentials(
          environment: KisEnvironment.live,
          appKey: 'PSTESTAPPKEY0000000000001',
          appSecret: 'TESTSECRETVALUEabcdefghijklmnop9876',
          accountNo: no,
          productCode: product,
        ),
      );
    }
    check(CredentialKindCodes.kisLive, 'kis.live');
    check(CredentialKindCodes.kisIsa, 'kis.isa');
    final List<AccountMappingVm> got = <AccountMappingVm>[];
    final List<Object> errors = <Object>[];
    final StreamSubscription<AccountMappingVm> sub = OperatorSettingsRepository(
      rt,
    ).watchAccountMapping().listen(got.add, onError: errors.add);
    addTearDown(sub.cancel);
    await until(() => got.isNotEmpty);
    List<(String, String, String?, UiLevel)> rows() =>
        <(String, String, String?, UiLevel)>[
          for (final AccountRow a in got.last.accounts.take(3))
            (a.label, a.maskedNumberText, a.checkText, a.level),
        ];
    expect(rows(), <(String, String, String?, UiLevel)>[
      ('isa', '****0022', '실전 서버 잔고 확인 12-01 09:00', UiLevel.ok),
      ('pension', '****0033', '실전 서버 잔고 확인 기록 없음', UiLevel.watch),
      ('general', '****0011', '실전 서버 잔고 확인 12-01 09:00', UiLevel.ok),
    ]);
    expect('${got.last.toJson()}', isNot(contains('600000')));
    clock.now = clock.now.add(const Duration(minutes: 5));
    check(CredentialKindCodes.kisPension, 'kis.pension', passed: false);
    await until(() => got.length > 1);
    expect(rows()[1], (
      'pension',
      '****0033',
      '실전 서버 잔고 확인 실패 12-01 09:05',
      UiLevel.act,
    ));
    expect(errors, isEmpty);
    // 금고를 못 열면 «등록 전»으로 지어내지 않는다(R262).
    vault.failReadsOf.add('kis.isa.app_key');
    await expectLater(
      OperatorSettingsRepository(rt).accountMapping(),
      throwsA(isA<SecretVaultError>()),
    );
  });

  test('🔴 S04 — 화면 상태 없음(온보딩 전) = 오류 · 값 0', () async {
    final OperatorSettingsRepository r = OperatorSettingsRepository(rt);
    await expectLater(r.allocationEditor(), throwsA(isA<StateError>()));
    final List<AllocationEditorVm> got = <AllocationEditorVm>[];
    final List<Object> errors = <Object>[];
    final StreamSubscription<AllocationEditorVm> sub = r
        .watchAllocationEditor()
        .listen(got.add, onError: errors.add);
    addTearDown(sub.cancel);
    await until(() => errors.isNotEmpty);
    expect(errors.first, isA<StateError>());
    expect(got, isEmpty);
  });

  test('🔴 S04 — 판 등재(config_versions) · 개시 결정(decision_log)이 따로 서도 각각 다시 읽어 VM 을 낸다', () async {
    rt.view.value = viewOf(files.sim);
    final List<AllocationEditorVm> got = <AllocationEditorVm>[];
    final List<Object> errors = <Object>[];
    final StreamSubscription<AllocationEditorVm> sub =
        OperatorSettingsRepository(rt)
            .watchAllocationEditor()
            .listen(got.add, onError: errors.add);
    addTearDown(sub.cancel);
    await until(() => errors.isNotEmpty);
    expect(got, isEmpty);
    // 등재만 = 다시 읽지만 개시 결정이 없어 여전히 오류(값 0).
    final String hash = registerS04();
    await until(() => errors.length >= 2);
    expect(errors, hasLength(2));
    expect(got, isEmpty);
    // 개시 결정 = 그 표 감시로 다시 읽어 VM.
    openSimS04(hash);
    await until(() => got.isNotEmpty);
    expect(got.single.current.label, kSettingsAllocationLabel);
  });
  // ── 🆕 R160 — S10 진단 ─────────────────────────────────────────────────

  test('🔴 S10 — 화면 상태 없음 = 오류 · 골든 = 판정 보류(버튼 부재) · 무결성 기록 없음 = WATCH · 보드 = H-01 과 같은 엔진 값 · 설정 동작 없음 = 버튼 부재', () async {
    await expectLater(
      OperatorSettingsRepository(rt).diagnosticsScreen(),
      throwsA(isA<StateError>()),
    );
    rt.view.value = viewOf(files.sim);
    final DiagnosticsScreenVm vm = await OperatorSettingsRepository(rt)
        .diagnosticsScreen();
    expect(vm.golden.statusLabel, DiagnosticsScreenTexts.goldenPending);
    expect(vm.golden.runAction, isNull);
    expect(vm.integrity.statusLabel, DiagnosticsScreenTexts.integrityNever);
    expect(vm.integrity.level, UiLevel.watch);
    expect(vm.integrity.runAction, isNull);
    expect(
      vm.board,
      LedgerDiagnosticsSource(
        files.sim,
        clock: clock,
        operatingMode: () => OperatingMode.autoTrade,
      ).diagnostics(),
    );
    expect(vm.diffsLink, isNull);
    expect(vm.recommendText, DiagnosticsScreenTexts.recommend);
    expect(vm.lockedLabel, isNull);
    expect(vm.asOf.label, startsWith('진단 기준 '));
  });

  test(
    '🔴 S10 — 무결성 검사 일치 뒤 = «마지막 검증 …» OK · 설정 동작 있음 = 무결성 버튼 · 스트림이 다시 낸다',
    () async {
      final OperatorRuntime withNet = OperatorRuntime(
        files: files,
        clock: clock,
        vault: vault,
        kisHttp: http.Client(),
      );
      withNet.view.value = viewOf(files.sim);
      final List<DiagnosticsScreenVm> got = <DiagnosticsScreenVm>[];
      final StreamSubscription<DiagnosticsScreenVm> sub =
          OperatorSettingsRepository(withNet)
              .watchDiagnosticsScreen()
              .listen(got.add);
      addTearDown(sub.cancel);
      for (int i = 0; i < 300 && got.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(
        got.last.integrity.statusLabel,
        DiagnosticsScreenTexts.integrityNever,
      );
      expect(
        got.last.integrity.runAction?.id,
        SettingsActionId.selftestIntegrityRun,
      );
      expect(got.last.integrity.runAction?.args, isEmpty);
      expect(
        LedgerIntegrityCheck(files.sim, clock: clock).run().verdict.ok,
        isTrue,
      );
      for (
        int i = 0;
        i < 300 &&
            got.last.integrity.statusLabel ==
                DiagnosticsScreenTexts.integrityNever;
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(got.last.integrity.statusLabel, checkpointLabelOf(clock.nowUtc()));
      expect(got.last.integrity.level, UiLevel.ok);
    },
  );
}
