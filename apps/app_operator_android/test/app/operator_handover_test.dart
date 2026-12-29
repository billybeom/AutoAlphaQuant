// E11q-c1 — M5-11 simToAuto 위저드 operator 판(설계 13 §8 R191 · 01 §35 K167~K176 · 미결 207) — 실 SQLite(sim · live 원장).
//
// 🔴 읽기 = 모의 파일(+ 실전 파일) → 엔진 VM · 동작 뒤 다시 낸다 · 동작 4 = 엔진 저장 · 결과 = 엔진 글자 ·
//    세션 시작 = 생체 → 엔진 사전 판정 → 통과 뒤에만 실전 파일 · 신뢰 시각 모름 = `SIM_TO_AUTO_TRUSTED_TIME_UNAVAILABLE`(쓰기 0) ·
//    확정 = 엔진 1단계 관문(조회 포트 0 → 쓰기 0) · args 꼴이 틀리면 [ArgumentError].

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:app_operator_android/app/operator_command_api.dart';
import 'package:app_operator_android/app/operator_handover.dart';
import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_settings_actions.dart';
import 'package:app_operator_android/app/operator_settings_repository.dart';
import 'package:app_operator_android/app/operator_view.dart';
import 'package:app_operator_android/engine/data_job_runners.dart'
    show JobParts;
import 'package:app_operator_android/engine/engine_boot.dart' show bootEngine;
import 'package:app_operator_android/engine/job_runners.dart'
    show JobContext, JobRunner, composeJobRunners;
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/engine/operator_engine.dart'
    show EngineWakeReport;
import 'package:app_operator_android/engine/wake_plan.dart'
    show WakePlan, planWake;
import 'package:app_operator_android/secret/secret_handoff.dart';
import 'package:broker_gateway/broker_gateway.dart'
    show
        KisCredentials,
        KisEnvironment,
        KisKeySet,
        KisRateGate,
        KisRestClient,
        KisTokenStore,
        MemoryKisTokenStore,
        deleteKisCredentials,
        storeKisCredentials;
import 'package:core_engine/core_engine.dart'
    show
        BiometricOutcome,
        DailyQuoteFeed,
        HandoverSessionCodes,
        HandoverWizardTexts,
        JobHeartbeat,
        JobRunEntry,
        JobRunStatus,
        LiveCredentialTexts,
        LiveObservationConfig,
        LiveObservationReport,
        Market,
        OperationsConfig,
        P0sHumanInputs,
        P0sOpsConfig,
        P0sStrategyIds,
        PingStatus,
        PriceAdjust,
        QuoteFeedDown,
        QuoteFetch,
        QuoteKind,
        RemoteCheck,
        RemoteCheckStatus,
        RuleChangeType,
        SecretId,
        SimToAutoCodes,
        SimToAutoCommitCodes,
        TaxAccountType,
        TierBCard,
        TrustedClock,
        WatchdogCheckSpec,
        WatchdogRemote,
        kHandoverCancelledHeadline,
        kNoApprovedConfig,
        kSimToAutoCommitUnknown,
        kSimToAutoWatchdogPrepareFailed,
        kSimToAutoWatchdogPrepareFailedHeadline,
        judgeLiveObservation,
        p0sRegimeConfigHash,
        simToAutoCommitHeadline;
import 'package:core_engine/testing.dart'
    show FakeOrderBroker, FakeWatchdogRemote, MemorySecretVault;
import 'package:data_sync/data_sync.dart'
    show
        FredClient,
        OfrClient,
        OpsConfigCodes,
        OpsConfigRead,
        OpsConfigReady,
        OpsConfigUnavailable,
        P0sHumanDecision,
        SqliteAlertSink,
        SqliteConfigVersionStore,
        SqliteJobRunLog,
        SqliteCredentialRegistry,
        SqliteLiveObservationFacts,
        SqliteOnboardingStore,
        SqliteRuleChangeStore,
        currentP0sOpsConfig,
        openLocalLedger;
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart' show MockClient;
import 'package:sqlite3/sqlite3.dart' show Database;
import 'package:trading_runtime/trading_runtime.dart'
    show
        JobCalendars,
        JobOccurrence,
        JobRun,
        JobSpec,
        JobStatus,
        firstPingNote,
        jobSpecOf,
        kFirstPingJobs,
        nextOccurrence,
        occurrenceOn,
        watchdogCheckSpecsFor;

import '../engine/support.dart';
import 'handover_screen.dart';

/// 🆕 리뷰 3차 A-1(R265) — 실전 잡 시험용 봉 원천(늘 장애 — 시세가 드는 잡은 이 시험 밖 · 네트워크 0).
class _DownFeed implements DailyQuoteFeed {
  @override
  MarketDataSource get source => MarketDataSource.kis;

  @override
  Future<QuoteFetch> daily({
    required Market market,
    required String symbol,
    required QuoteKind kind,
    PriceAdjust adjust = PriceAdjust.raw,
    required String from,
    required String to,
  }) async => throw const QuoteFeedDown('시험', attempts: 1);
}

class _Trusted implements TrustedClock {
  _Trusted(this.at);
  DateTime? at;
  @override
  DateTime? trustedNowUtc() => at;
}

/// 🆕 R457(미결 663 ㉮) — [failFrom] 번째 핑부터 던지는 핑 창구(망 끊김 · 키 없음 흉내) · [sent] = 받은 슬러그 · [attempts] = 불린 횟수.
class _FailingHeartbeat implements JobHeartbeat {
  _FailingHeartbeat({required this.failFrom});

  final int failFrom;
  final List<String> sent = <String>[];
  int attempts = 0;

  @override
  Future<void> ping(
    String check,
    PingStatus status, {
    String? note,
    String? rid,
  }) async {
    attempts++;
    if (attempts >= failFrom) throw StateError('핑 실패(시험)');
    sent.add(check);
  }
}

/// 한국 시각 → UTC.
DateTime _k(String day, int h, [int m = 0]) => DateTime.utc(
  int.parse(day.substring(0, 4)),
  int.parse(day.substring(5, 7)),
  int.parse(day.substring(8, 10)),
  h,
  m,
).subtract(const Duration(hours: 9));

String _iso(DateTime t) => t.toUtc().toIso8601String();

const Map<String, String> _accounts = <String, String>{
  P0sStrategyIds.sleeveA: 'general',
  P0sStrategyIds.sleeveB: 'pension',
  P0sStrategyIds.sleeveC: 'general',
  P0sStrategyIds.pot: 'general',
};

final P0sHumanInputs _inputs = P0sHumanInputs(
  aSymbol: '229200',
  accountByStrategy: _accounts,
);

/// 🆕 R441 — 시험 종합계좌 앞 8자리(위탁 · 연금저축).
const String _general = '87654321';
const String _pension = '65432109';

/// 12-22 ~ 01-07 = 10세션(12-25 · 12-31 · 01-01 휴장).
const List<String> _ten = <String>[
  '2026-12-22',
  '2026-12-23',
  '2026-12-24',
  '2026-12-28',
  '2026-12-29',
  '2026-12-30',
  '2027-01-04',
  '2027-01-05',
  '2027-01-06',
  '2027-01-07',
];

/// 판정 = 01-08(금) 12:00.
final DateTime _now = _k('2027-01-08', 12);

void main() {
  tearDownAll(deleteTempDirs);
  late FakeClock clock;
  late LedgerFiles files;
  late _Trusted trusted;
  late String hash;

  /// 🆕 R464 — 지금 시험의 사람 값(기본 [_inputs] · 계좌 대응을 바꾸는 시험 = [useAccounts]).
  late P0sHumanInputs inputs;

  Database sim() => files.sim;

  /// 🆕 R464 — 계좌 대응표를 바꾼다(설정 판 · 지문도 그 값으로).
  void useAccounts(Map<String, String> accountByStrategy) {
    inputs = P0sHumanInputs(
      aSymbol: '229200',
      accountByStrategy: accountByStrategy,
    );
    hash = SqliteConfigVersionStore(
      files.sim,
      clock: clock,
    ).register(P0sOpsConfig.of(inputs).content());
  }

  /// SAF-405 첫 승인(규칙 변경 요청 → 냉각 30일 → 승인 · 엔진 저장) — 신뢰 시각을 돌려 놓는다.
  void approveConfig() {
    final DateTime? keep = trusted.at;
    final SqliteRuleChangeStore rc = SqliteRuleChangeStore(
      sim(),
      clock: clock,
      trusted: trusted,
    );
    trusted.at = _k('2026-12-01', 9);
    expect(
      rc
          .requestWithJournal(
            commandId: 'rq-1',
            payloadDigest: 'dg',
            changeType: RuleChangeType.strategyRule,
            hashBefore: kNoApprovedConfig,
            hashAfter: hash,
            reason: '첫 승인',
            rollbackMethod: '이전 설정으로',
            journalId: 'J-RC1',
            rationaleBefore: '모의 체험 결과',
            expectedOutcome: '실전 기동 조건',
            ruleCited: '04 §1 SAF-405',
          )
          .executed,
      isTrue,
    );
    trusted.at = _k('2027-01-02', 9);
    expect(
      rc
          .approve(
            commandId: 'ap-1',
            payloadDigest: 'dg',
            requestId: 'RC-J-RC1',
            goldenChanged: false,
            approver: '본인',
            thirdPartyNotified: true,
          )
          .executed,
      isTrue,
    );
    trusted.at = keep;
  }

  /// 온보딩(운영 방식 · 모의 개시 · 드라이런 시작) → 체험 5항목 기록 — 엔진이 «체험 완료»로 판정할 원 기록.
  Future<void> trialDone() async {
    clock.now = _k('2026-12-21', 15, 30);
    final SqliteOnboardingStore s = SqliteOnboardingStore(sim(), clock: clock);
    expect(s.selectOperatingMode(OperatingMode.autoTrade).ok, isTrue);
    expect(
      s
          .declareSimOpening(
            SelfReportBalance(
              asOfTradeDate: const TradeDate('2026-12-21'),
              purpose: SelfReportPurpose.simOpening,
              sessionStartedAt: clock.nowUtc(),
              lines: const <SelfReportLine>[],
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
            accountByStrategy: inputs.accountByStrategy,
            configHash: hash,
          )
          .ok,
      isTrue,
    );
    expect(
      s
          .dryRunStart(
            card: const TierBCard(
              b1R12mFloor: -0.15,
              b2DdFloor: -0.34,
              b3TuwMonths: 31,
            ),
          )
          .ok,
      isTrue,
    );
    for (final String d in _ten) {
      await SqliteJobRunLog(sim()).record(
        JobRunEntry(
          rid: 'sim-auto-kr_order-$d-SUCCESS',
          checkName: 'sim-auto-kr_order',
          sessionDay: TradeDate(d),
          startedAtUtc: _k(d, 9, 10),
          finishedAtUtc: _k(d, 9, 11),
          status: JobRunStatus.success,
        ),
      );
    }
    sim().execute(
      'INSERT INTO resume_run (resume_run_id, started_at, finished_at, gap_trading_days, mode, phase, counts, headline) '
      "VALUES ('RR-1', ?, ?, 1, 'NORMAL', 'R8', '{}', NULL)",
      <Object?>[_iso(_k('2026-12-24', 7)), _iso(_k('2026-12-24', 7, 5))],
    );
    for (final (String id, String kind, DateTime at)
        in <(String, String, DateTime)>[
          ('K1', 'ACTIVATED', _k('2026-12-24', 10)),
          ('K2', 'CHECKLIST_CONFIRMED', _k('2026-12-24', 10, 5)),
          ('K3', 'RESUMED', _k('2026-12-28', 11)),
        ]) {
      sim().execute(
        'INSERT INTO kill_switch_event (event_id, occurred_at, kind, channel, decision_id, summary) '
        "VALUES (?, ?, ?, 'app', ?, '{}')",
        <Object?>[id, _iso(at), kind, kind == 'ACTIVATED' ? null : 'D-$id'],
      );
    }
    sim().execute(
      'INSERT INTO rebalance_event(event_id, trade_date, mode, kind, decision_id, trigger_snapshot, '
      "weights_before, weights_after, config_hash, created_at) VALUES ('R1', '2026-12-30', 'SIM_INTERNAL', "
      "'MONTHLY_REGULAR', 'D-R1', '{}', '[]', '[]', ?, ?)",
      <Object?>[hash, _iso(_k('2027-01-04', 8))],
    );
    clock.now = _now;
  }

  setUp(() {
    clock = FakeClock(_now);
    files = openFiles(tempLedgerDir(), clock);
    trusted = _Trusted(_now);
    inputs = _inputs;
    hash = SqliteConfigVersionStore(
      files.sim,
      clock: clock,
    ).register(P0sOpsConfig.of(_inputs).content());
  });
  tearDown(() => files.close());

  bool liveFile() =>
      File('${files.directory}/${LedgerFile.live.fileName}').existsSync();

  OperatorRuntime rt({
    bool withTrusted = true,
    bool observation = true,
    BiometricAsk? bio,
    bool noBio = false,
    String? device = 'dev-1',
    MemorySecretVault? vault,
    WatchdogRemote? remote,
    JobHeartbeat? heartbeat,
    P0sHumanDecision? human,
  }) {
    final OperatorRuntime r = OperatorRuntime(
      humanDecision: human,
      files: files,
      clock: clock,
      trusted: withTrusted ? trusted : null,
      deviceId: device,
      vault: vault,
      watchdogRemote: remote,
      watchdogHeartbeat: heartbeat,
      biometricSign: noBio ? null : (bio ?? (_) async => BiometricOutcome.ok),
      liveObservation: observation
          ? LiveObservationConfig(requiredTradingDays: 2)
          : null,
    );
    r.view.value = OperatorView(
      db: files.sim,
      flags: FeatureFlags(
        satelliteEnabled: false,
        webViewerEnabled: false,
        calendarEnabled: false,
        runMode: RunMode.simInternal,
        operatingMode: OperatingMode.autoTrade,
        configHash: hash,
      ),
    );
    return r;
  }

  OperatorHandover handover(OperatorRuntime r, {bool? keys = true}) =>
      OperatorHandover(
        r,
        goldenPassed: () => true,
        liveKeysVerified: () => keys,
      );

  Future<HandoverWizardVm> wizard(
    OperatorHandover h,
    OperatorRuntime r, {
    bool canAct = true,
  }) => OperatorHandoverRepository(r, h, canAct: canAct).watchWizard().first;

  test('관찰 설정 없음 = 오류(지어내지 않는다) · 화면 상태 없음 = 오류', () async {
    final OperatorRuntime r = rt(observation: false);
    await expectLater(
      OperatorHandoverRepository(
        r,
        handover(r),
        canAct: true,
      ).watchWizard().first,
      throwsA(isA<StateError>()),
    );
    final OperatorRuntime r2 = rt()..view.value = null;
    await expectLater(
      OperatorHandoverRepository(
        r2,
        handover(r2),
        canAct: true,
      ).watchWizard().first,
      throwsA(isA<StateError>()),
    );
  });

  test('기본 원천 — 실전 키 = 아직 · 골든 = 기록 없음 → S2 · S3 «아직 확인 전» · 시작 0', () async {
    await trialDone();
    final OperatorRuntime r = rt();
    final HandoverWizardVm vm = await wizard(OperatorHandover(r), r);
    expect(vm.rows[1].step.stateLabel, '아직 확인 전');
    expect(vm.rows[2].step.stateLabel, '아직 확인 전');
    expect(vm.rows[5].actions, isEmpty);
    expect(vm.rows[2].link?.deepLink, AppRoutes.settingsCredentials);
  });

  test('🆕 R196(207 ⓑ) S3 = 대응표가 쓰는 세트의 조회 검증 기록(모의 파일) — 다 OK 통과 · 거절 = 막힘 · 대응표 밖 세트 = 판정 밖', () async {
    await trialDone();
    final OperatorRuntime r = rt();
    final OperatorHandover h = OperatorHandover(r, goldenPassed: () => true);
    final SqliteCredentialRegistry reg = SqliteCredentialRegistry(
      sim(),
      clock: clock,
    );
    void rec(String alias, String kind, {required bool passed}) =>
        reg.recordVerification(
          alias: alias,
          kind: kind,
          keystoreRef: alias.replaceAll('_', '.'),
          passed: passed,
        );
    // 이 시험의 대응표 = 위탁 · 연금저축뿐 → 🔵 R387 필요한 세트 = KIS_LIVE · KIS_PENSION 둘(ISA 기록은 판정 밖).
    HandoverWizardVm vm = await wizard(h, r);
    expect(vm.rows[2].step.stateLabel, '아직 확인 전');
    rec('kis_isa', 'KIS_ISA', passed: true);
    vm = await wizard(h, r);
    expect(vm.rows[2].step.stateLabel, '아직 확인 전');
    rec('kis_live', 'KIS_LIVE', passed: true);
    vm = await wizard(h, r);
    expect(vm.rows[2].step.stateLabel, '아직 확인 전', reason: '연금저축 키가 빠졌다');
    rec('kis_pension', 'KIS_PENSION', passed: true);
    vm = await wizard(h, r);
    expect(
      (vm.rows[2].step.state, vm.rows[2].step.stateLabel, vm.rows[2].link),
      (GateState.pass, '실전 키 조회 확인', null),
    );
    rec('kis_live', 'KIS_LIVE', passed: false);
    vm = await wizard(h, r);
    expect(
      (vm.rows[2].step.state, vm.rows[2].step.blockedReasonCode),
      (GateState.block, SimToAutoCodes.liveKeysFailed),
    );
    expect(vm.rows[2].link?.deepLink, AppRoutes.settingsCredentials);
  });

  test(
    'S5 고르기 → 모의 원장 → 다시 낸 VM 에 시작 자리 · 결과 = 엔진 글자 · args 꼴 틀림 = ArgumentError',
    () async {
      await trialDone();
      final OperatorRuntime r = rt();
      final OperatorHandover h = handover(r);
      HandoverWizardVm vm = await wizard(h, r);
      expect(vm.rows[4].actions, hasLength(2));
      expect(vm.rows[5].actions, isEmpty);
      expect(vm.noticeText, HandoverWizardTexts.configNotApproved);
      final ActionResult res = await h.run(
        SettingsActionId.handoverSimLedgerFate,
        vm.rows[4].actions.first.args,
      );
      expect(
        (res.level, res.reasonCode, res.headline),
        (UiLevel.ok, null, HandoverWizardTexts.fateKept),
      );
      vm = await wizard(h, r);
      expect(vm.rows[4].step.state, GateState.pass);
      expect(vm.rows[4].actions, isEmpty);
      expect(
        vm.rows[5].actions.single.id,
        SettingsActionId.handoverSessionStart,
      );
      expect(
        () => h.run(
          SettingsActionId.handoverSimLedgerFate,
          const <String, String>{'fate': 'MAYBE'},
        ),
        throwsArgumentError,
      );
      expect(
        () => h.run(
          SettingsActionId.handoverSimLedgerFate,
          const <String, String>{'fate': 'KEEP', 'x': 'y'},
        ),
        throwsArgumentError,
      );
      expect(
        () =>
            h.run(SettingsActionId.selftestGoldenRun, const <String, String>{}),
        throwsArgumentError,
      );
    },
  );

  Future<OperatorHandover> chosen(
    OperatorRuntime r, {
    bool? keys = true,
  }) async {
    await trialDone();
    final OperatorHandover h = handover(r, keys: keys);
    await h.run(SettingsActionId.handoverSimLedgerFate, const <String, String>{
      'fate': 'KEEP',
    });
    return h;
  }

  const Map<String, String> start = <String, String>{'path': 'SIM_TO_AUTO'};

  for (final (String name, BiometricAsk? bio) in <(String, BiometricAsk?)>[
    ('생체 창구 없음', null),
    ('취소', (_) async => BiometricOutcome.canceled),
    ('할 수 없음', (_) async => BiometricOutcome.unavailable),
  ]) {
    test('🔴 시작 — $name = BIOMETRIC_UNAVAILABLE · 실전 파일 0', () async {
      final OperatorRuntime r = rt(noBio: bio == null, bio: bio);
      final OperatorHandover h = await chosen(r);
      final ActionResult res = await h.run(
        SettingsActionId.handoverSessionStart,
        start,
      );
      expect(
        (res.reasonCode, res.level),
        (HandoverSessionCodes.biometricUnavailable, UiLevel.blocked),
      );
      expect(liveFile(), isFalse);
    });
  }

  test('🔴 시작 — 신뢰 시각 모름 = 결과 원문 거부 · 실전 파일 0(K176 · 우회 0)', () async {
    final OperatorRuntime r = rt(withTrusted: false);
    final OperatorHandover h = await chosen(r);
    final ActionResult res = await h.run(
      SettingsActionId.handoverSessionStart,
      start,
    );
    expect(
      (res.reasonCode, res.level, res.headline),
      (
        SimToAutoCodes.trustedTimeUnavailable,
        UiLevel.watch,
        '시각을 확인할 수 없어 전환을 시작하지 않았습니다.',
      ),
    );
    expect(liveFile(), isFalse);
  });

  test(
    '시작 — 앞 단계(실전 키 «아직») = 단계 id 거부 · 실전 파일 0 · path 꼴 틀림 = ArgumentError',
    () async {
      final OperatorRuntime r = rt();
      final OperatorHandover h = await chosen(r, keys: null);
      final ActionResult res = await h.run(
        SettingsActionId.handoverSessionStart,
        start,
      );
      expect((res.reasonCode, res.level), ('SIM_TO_AUTO_S3', UiLevel.act));
      expect(liveFile(), isFalse);
      expect(
        () => h.run(
          SettingsActionId.handoverSessionStart,
          const <String, String>{'path': 'FRESH_AUTO'},
        ),
        throwsArgumentError,
      );
    },
  );

  test('시작 — 기기 id 없음 = StateError(사전 판정 통과 뒤 · 실전 파일 0)', () async {
    final OperatorRuntime r = rt(device: null);
    final OperatorHandover h = await chosen(r);
    await expectLater(
      h.run(SettingsActionId.handoverSessionStart, start),
      throwsA(isA<StateError>()),
    );
    expect(liveFile(), isFalse);
  });

  test('🔴 시작 성공 → 실전 파일 · 세션 1 → 냉각 VM(취소 · 시각 글자) → 확정 = 관문 거부(쓰기 0) → 취소 → 다시 시작 자리', () async {
    final List<BiometricPurpose> asked = <BiometricPurpose>[];
    final OperatorRuntime r = rt(
      bio: (BiometricPurpose p) async {
        asked.add(p);
        return BiometricOutcome.ok;
      },
    );
    final OperatorHandover h = await chosen(r);
    expect(liveFile(), isFalse);
    final ActionResult res = await h.run(
      SettingsActionId.handoverSessionStart,
      start,
    );
    expect((res.reasonCode, res.level), (null, UiLevel.ok));
    // 🆕 미결 243 ⓑ(R276 · K350) — 대화상자 = «실전 전환 시작»(서약 글자 아님).
    expect(asked, <BiometricPurpose>[BiometricPurpose.handoverStart]);
    expect(
      res.headline,
      startsWith('생체 인증을 마쳤습니다. 24시간이 지난 뒤 2027-01-09 12:00부터'),
    );
    expect(liveFile(), isTrue);
    final Database live = files.liveIfExists()!;
    final List<Map<String, Object?>> rows = <Map<String, Object?>>[
      for (final r in live.select(
        'SELECT handover_session_id, device_id, closed_at FROM handover_session',
      ))
        <String, Object?>{...r},
    ];
    expect(rows, hasLength(1));
    expect(
      (rows.single['device_id'], rows.single['closed_at']),
      ('dev-1', null),
    );
    final String sid = rows.single['handover_session_id']! as String;

    HandoverWizardVm vm = await wizard(h, r);
    expect(vm.rows[5].step.state, GateState.pass);
    expect(vm.rows[5].actions, isEmpty);
    expect(vm.rows[6].step.blockedReasonCode, SimToAutoCodes.cooling);
    expect(vm.rows[6].actions.single.args, <String, String>{
      'handover_session_id': sid,
    });
    expect(
      vm.coolingText,
      HandoverWizardTexts.coolingEnds(_k('2027-01-09', 12)),
    );

    // 확정 — 승인 config 없음 = `…_CONFIG_NOT_APPROVED`(R192 · SAF-405) → 첫 승인(요청 → 냉각 30일 → 승인) 뒤 고지 0 →
    //    냉각 중 = 재판정 거부 · 냉각 뒤 = 계좌 조회 0 → `…_ACCOUNT_PROBE_MISSING`(조회 포트 = 207 ⓖ) · 쓰기 0.
    final ActionResult na = await h.run(
      SettingsActionId.handoverCommit,
      <String, String>{'handover_session_id': sid},
    );
    expect(
      (na.reasonCode, na.level, na.headline),
      (
        SimToAutoCommitCodes.configNotApproved,
        UiLevel.blocked,
        simToAutoCommitHeadline(SimToAutoCommitCodes.configNotApproved),
      ),
    );
    expect(vm.noticeText, HandoverWizardTexts.configNotApproved);
    approveConfig();
    expect((await wizard(h, r)).noticeText, isNull);
    final ActionResult c = await h.run(
      SettingsActionId.handoverCommit,
      <String, String>{'handover_session_id': sid},
    );
    expect(
      (c.reasonCode, c.level, c.headline, c.handoffRoute),
      (
        SimToAutoCodes.cooling,
        UiLevel.watch,
        simToAutoCommitHeadline(SimToAutoCodes.cooling),
        null,
      ),
    );
    trusted.at = _k('2027-01-09', 13);
    final ActionResult p = await h.run(
      SettingsActionId.handoverCommit,
      <String, String>{'handover_session_id': sid},
    );
    expect(
      (p.reasonCode, p.level, p.handoffRoute),
      (SimToAutoCommitCodes.probeMissing, UiLevel.blocked, null),
    );
    expect(
      live.select('SELECT COUNT(*) AS n FROM mode_transition').first['n'],
      0,
    );
    expect(
      live.select('SELECT closed_at FROM handover_session').single['closed_at'],
      isNull,
    );
    trusted.at = _now;

    final ActionResult x = await h.run(
      SettingsActionId.handoverSessionCancel,
      <String, String>{'handover_session_id': sid},
    );
    expect((x.reasonCode, x.headline), (null, kHandoverCancelledHeadline));
    vm = await wizard(h, r);
    expect(vm.rows[6].actions, isEmpty);
    expect(vm.rows[5].actions.single.label, HandoverWizardTexts.start);
    // 같은 세션 다시 취소 = 닫힌 세션.
    final ActionResult again = await h.run(
      SettingsActionId.handoverSessionCancel,
      <String, String>{'handover_session_id': sid},
    );
    expect(
      (again.reasonCode, again.level),
      (HandoverSessionCodes.sessionInvalid, UiLevel.info),
    );
  });

  test('확정 — 신뢰 시각 모름 = 시각 거부 · 실전 파일 없음 · 세션 없음 = 세션 거부 · 쓰기 0', () async {
    final OperatorRuntime r = rt(withTrusted: false);
    final OperatorHandover h = await chosen(r);
    final ActionResult t = await h.run(
      SettingsActionId.handoverCommit,
      const <String, String>{'handover_session_id': 'HS-X'},
    );
    expect(t.reasonCode, SimToAutoCodes.trustedTimeUnavailable);
    final OperatorRuntime r2 = rt();
    final ActionResult s = await handover(r2).run(
      SettingsActionId.handoverCommit,
      const <String, String>{'handover_session_id': 'HS-X'},
    );
    expect(
      (s.reasonCode, s.level),
      (HandoverSessionCodes.sessionInvalid, UiLevel.info),
    );
    expect(liveFile(), isFalse);
    expect(
      () =>
          handover(r2)
              .run(SettingsActionId.handoverCommit, const <String, String>{}),
      throwsArgumentError,
    );
  });

  test('취소 — 실전 파일 없음 = HANDOVER_SESSION_INVALID(만들지 않는다)', () async {
    final OperatorRuntime r = rt();
    final ActionResult x = await handover(r).run(
      SettingsActionId.handoverSessionCancel,
      const <String, String>{'handover_session_id': 'HS-X'},
    );
    expect(x.reasonCode, HandoverSessionCodes.sessionInvalid);
    expect(liveFile(), isFalse);
  });

  test('쓰기 창구 없음 = 행 동작 0 · 동작 뒤 흐름이 다시 낸다', () async {
    await trialDone();
    final OperatorRuntime r = rt();
    final OperatorHandover h = handover(r);
    expect(
      (await wizard(
        h,
        r,
        canAct: false,
      )).rows.every((HandoverWizardStepRow x) => x.actions.isEmpty),
      isTrue,
    );
    final List<HandoverWizardVm> seen = <HandoverWizardVm>[];
    final StreamSubscription<HandoverWizardVm> sub = OperatorHandoverRepository(
      r,
      h,
      canAct: true,
      tick: const Duration(hours: 1),
    ).watchWizard().listen(seen.add);
    for (int i = 0; i < 300 && seen.isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(seen.last.rows[4].actions, hasLength(2));
    await h.run(SettingsActionId.handoverSimLedgerFate, const <String, String>{
      'fate': 'DISCARD',
    });
    for (int i = 0; i < 300 && seen.last.rows[4].actions.isNotEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(
      seen.last.rows[4].step.stateLabel,
      '모의 기록을 지우기로 표시했습니다. 아직은 이 폰에 남아 있습니다',
    );
    await sub.cancel();
  });

  // 🔴 R425(미결 509) — S5 의 글(«이 폰에 남는다»)이 맞는 근거. 지우는 길을 조립하면 여기가 빨강 → 그때 글도 함께 고친다.
  test('🔴 모의 파일을 지우는 함수를 부르는 곳 = 0(S5 글의 근거)', () {
    final RegExp call = RegExp(
      r'(?<!SimLedgerDeleteResult )deleteClosedSimLedger\s*\(',
    );
    final List<File> sources = <File>[
      for (final String root in <String>[
        'lib',
        '../../packages/data_sync/lib',
        '../../packages/trading_runtime/lib',
        '../../packages/core_engine/lib',
      ])
        ...Directory(root)
            .listSync(recursive: true)
            .whereType<File>()
            .where((File f) => f.path.endsWith('.dart')),
    ];
    expect(sources, isNotEmpty);
    final Iterable<String> callers = sources
        .where(
          (File f) => call.hasMatch(
            f.readAsStringSync().replaceAll(RegExp('//[^\\n]*'), ''),
          ),
        )
        .map((File f) => f.path);
    expect(callers, isEmpty);
    expect(
      File('../../packages/data_sync/lib/src/local/sim_to_auto_finish.dart')
          .readAsStringSync(),
      contains('SimLedgerDeleteResult deleteClosedSimLedger('),
      reason: '함수 이름이 바뀌면 이 시험도 고친다',
    );
  });

  test('설정 동작 인스턴스 — handover 4 = 위저드 판으로 · 결과를 watch 로 다시 준다 · 판 없음 = UnsupportedError', () async {
    await trialDone();
    final OperatorRuntime r = rt();
    SettingsActions acts({OperatorHandover? h}) => OperatorSettingsActions(
      secrets: SecretHandoff(),
      vault: MemorySecretVault(),
      clientOf: (KisCredentials c) => KisRestClient(
        MockClient((http.Request _) async => http.Response('{}', 500)),
        c,
        environment: c.environment,
      ),
      clock: clock,
      handover: h,
    );
    final SettingsActions a = acts(h: handover(r));
    final ActionResult res = await a.run(
      SettingsActionId.handoverSimLedgerFate,
      args: const <String, String>{'fate': 'KEEP'},
    );
    expect(await a.watch(res.actionRunId).first, res);
    await expectLater(
      acts().run(
        SettingsActionId.handoverSimLedgerFate,
        args: const <String, String>{'fate': 'KEEP'},
      ),
      throwsA(isA<UnsupportedError>()),
    );
    for (final SettingsActionId id in kOperatorHandoverActions) {
      expect(id.wire, startsWith('HANDOVER_'));
    }
    expect(kOperatorHandoverActions, hasLength(4));
  });

  group('🆕 R202(207 ⓖ) 확정 배선 — 관문(조회 0) → 실전 조회(조회만) → 관문 → 오케스트레이터', () {
    late MemorySecretVault vault;
    late FakeWatchdogRemote remote;
    late List<http.Request> reqs;
    late int holdings;

    /// 🆕 R441 — 종합계좌(앞 8자리) → D+2 예수금(원) · 잔고 조회가 실패하는 종합계좌.
    late Map<String, int> cash;
    late Set<String> down;

    /// 🆕 R464 — 재발급으로 죽은 앱키(토큰을 거절한다).
    late Set<String> dead;

    http.Response json(Object body, [int status = 200]) => http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      status,
      headers: <String, String>{
        'content-type': 'application/json; charset=utf-8',
      },
    );

    KisRestClient client(KisCredentials c, KisTokenStore t) => KisRestClient(
      MockClient((http.Request r) async {
        reqs.add(r);
        if (r.url.path == '/oauth2/tokenP') {
          if (dead.any(r.body.contains)) {
            return json(<String, Object>{
              'error_code': 'EGW00103',
              'error_description': '유효하지 않은 AppKey입니다.',
            }, 403);
          }
          return json(<String, Object>{
            'access_token': 'eyFAKE-TOKEN',
            'token_type': 'Bearer',
            'expires_in': 86400,
          });
        }
        if (r.url.path.endsWith('/inquire-daily-ccld')) {
          return json(<String, Object>{'rt_cd': '0', 'output1': <Object>[]});
        }
        final String cano = r.url.queryParameters['CANO']!;
        if (down.contains(cano)) return http.Response('', 503);
        return json(<String, Object>{
          'rt_cd': '0',
          'output1': <Object>[
            for (int i = 0; i < holdings; i++)
              <String, String>{'pdno': '00000$i', 'hldg_qty': '3'},
          ],
          'output2': <Object>[
            <String, String>{
              'prvs_rcdl_excc_amt': '${cash[cano]}',
              'dnca_tot_amt': '${cash[cano]}',
            },
          ],
        });
      }),
      c,
      environment: c.environment,
      tokens: t,
      sleep: (_) async {},
      gate: KisRateGate(Duration.zero, sleep: (_) async {}),
    );

    setUp(() async {
      vault = MemorySecretVault();
      remote = FakeWatchdogRemote();
      reqs = <http.Request>[];
      holdings = 0;
      cash = <String, int>{_general: 1000000, _pension: 1000000};
      down = <String>{};
      dead = <String>{};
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
      // 🔵 R387 — 연금저축 = 앞 8자리가 다른 제 계좌 · 제 앱키.
      await storeKisCredentials(
        vault,
        KisKeySet.pension,
        KisCredentials(
          environment: KisEnvironment.live,
          appKey: 'PSTESTAPPKEY0000000000002',
          appSecret: 'TESTSECRETVALUEabcdefghijklmnop5432',
          accountNo: '65432109',
          productCode: '22',
        ),
      );
    });

    Set<String> called() => <String>{
      for (final http.Request q in reqs.where(
        (http.Request r) => r.url.path.endsWith('/inquire-balance'),
      ))
        '${q.headers['appkey']} ${q.url.queryParameters['CANO']}-'
            '${q.url.queryParameters['ACNT_PRDT_CD']}',
    };

    /// 세션 열고 냉각 뒤(01-09 13:00) 화면까지 + 실행 묶음(🆕 R261 — 커밋 뒤 화면 상태 · 명령 원장을 본다) · 승인 config 는 [approve] 일 때만.
    Future<(OperatorRuntime, OperatorHandover, String)> openedRt({
      bool approve = true,
      bool withRemote = true,
      bool show = true,
      JobHeartbeat? heartbeat,
    }) async {
      final OperatorRuntime r = rt(
        vault: vault,
        remote: withRemote ? remote : null,
        heartbeat: heartbeat,
        human: P0sHumanDecision(
          inputs: inputs,
          accountLabels: const <String, String>{
            'isa': 'ISA',
            'general': '일반 위탁',
            'pension': '연금저축',
          },
          decisionRef: '시험',
        ),
      );
      await trialDone();
      final OperatorHandover h = OperatorHandover(
        r,
        goldenPassed: () => true,
        liveKeysVerified: () => true,
        clientOf: client,
      );
      await h.run(
        SettingsActionId.handoverSimLedgerFate,
        const <String, String>{'fate': 'KEEP'},
      );
      if (approve) approveConfig();
      final ActionResult s0 = await h.run(
        SettingsActionId.handoverSessionStart,
        const <String, String>{'path': 'SIM_TO_AUTO'},
      );
      expect(s0.reasonCode, isNull);
      final String sid =
          files
                  .liveIfExists()!
                  .select('SELECT handover_session_id FROM handover_session')
                  .single
                  .values
                  .single!
              as String;
      trusted.at = _k('2027-01-09', 13);
      // 🆕 R441 — 확정은 화면이 보여 준 금액으로만 한다 → 화면을 먼저 연다([show] 거짓 = 열기 전).
      if (show) await openHandoverScreen(r, h);
      return (r, h, sid);
    }

    /// [openedRt] 에서 위저드 · 세션 id 만.
    Future<(OperatorHandover, String)> opened({
      bool approve = true,
      bool withRemote = true,
    }) async {
      final (_, OperatorHandover h, String sid) = await openedRt(
        approve: approve,
        withRemote: withRemote,
      );
      return (h, sid);
    }

    int liveRuns() =>
        files
                .liveIfExists()!
                .select(
                  "SELECT COUNT(*) AS n FROM mode_transition WHERE axis = 'RUN_MODE'",
                )
                .first['n']!
            as int;

    test(
      '🔴 R387(01 §66) — 확정 조회 = 계좌마다 제 앱키 · 제 번호(위탁 -01 · 연금저축 -22)',
      () async {
        final (OperatorHandover h, String sid) = await opened();
        final ActionResult r = await h.run(
          SettingsActionId.handoverCommit,
          <String, String>{'handover_session_id': sid},
        );
        expect(r.reasonCode, isNull, reason: r.headline);
        expect(called(), <String>{
          'PSTESTAPPKEY0000000000001 87654321-01',
          'PSTESTAPPKEY0000000000002 65432109-22',
        });
      },
    );

    test(
      '🔴 R387 — 연금저축 키가 없으면 = PROBE_MISSING · 위탁 키로 대신 부르지 않는다 · 실전 쓰기 0',
      () async {
        await deleteKisCredentials(vault, KisKeySet.pension);
        final (OperatorHandover h, String sid) = await opened();
        final ActionResult r = await h.run(
          SettingsActionId.handoverCommit,
          <String, String>{'handover_session_id': sid},
        );
        expect(r.reasonCode, SimToAutoCommitCodes.probeMissing);
        expect(called(), <String>{'PSTESTAPPKEY0000000000001 87654321-01'});
        expect(liveRuns(), 0);
        expect(remote.calls, isEmpty);
      },
    );

    test('🔴 통과 = 새 감시 체크 → 실전 커밋(live × dryRun) → 모의 CLOSE → 운영 화면으로 · 조회 TR 만 · 토큰 = 앱키마다 1회 · 연금저축 = 상품코드 22', () async {
      final (OperatorHandover h, String sid) = await opened();
      final ActionResult r = await h.run(
        SettingsActionId.handoverCommit,
        <String, String>{'handover_session_id': sid},
      );
      expect(
        (r.reasonCode, r.level, r.handoffRoute),
        (null, UiLevel.ok, AppRoutes.settingsOperations),
      );
      expect(r.headline, startsWith('실전 자동 매매로 옮겼습니다. 계좌 2곳'));
      expect(liveRuns(), 1);
      expect(
        files
            .liveIfExists()!
            .select(
              "SELECT exec_policy FROM mode_transition WHERE axis = 'RUN_MODE'",
            )
            .single
            .values
            .single,
        'DRY_RUN',
      );
      expect(
        files.sim
            .select(
              "SELECT COUNT(*) AS n FROM mode_transition WHERE axis = 'CLOSE'",
            )
            .first['n'],
        1,
      );
      expect(
        remote.calls.where((String c) => c.startsWith('ensure:live-auto-')),
        isNotEmpty,
      );
      // 🔴 조회만 — 주문 · 정정 · 취소 TR 0 · 토큰 = 앱키마다 한 번(🔵 R387 — 위탁 · 연금저축 = 앱키 둘).
      final Set<String?> trs = <String?>{
        for (final http.Request q in reqs) q.headers['tr_id'],
      }..remove(null);
      expect(trs, <String>{'TTTC8434R', 'TTTC0081R'});
      final List<http.Request> tokens = reqs
          .where((http.Request q) => q.url.path == '/oauth2/tokenP')
          .toList();
      expect(tokens, hasLength(2));
      expect(tokens.map((http.Request q) => q.body).toSet(), hasLength(2));
      final Set<String?> products = reqs
          .where((http.Request q) => q.url.path.endsWith('/inquire-balance'))
          .map((http.Request q) => q.url.queryParameters['ACNT_PRDT_CD'])
          .toSet();
      expect(products, <String>{'01', '22'});
      expect(
        <String>{for (final http.Request q in reqs) q.url.host},
        <String>{'openapi.koreainvestment.com'},
      );
    });

    int killRows(Database db) =>
        db.select('SELECT COUNT(*) AS n FROM kill_switch_state').first['n']!
            as int;

    test('🆕 리뷰 3차 H1-2(R261) — 커밋 뒤 깨어남 한 번을 기다린다 → 화면 상태 = 실전 원장 → 킬스위치 = 실전 파일(닫힌 모의 0)', () async {
      final (OperatorRuntime r, OperatorHandover h, String sid) =
          await openedRt();
      final List<String> order = <String>[];
      r.attachWake(() async {
        order.add('wake');
        await Future<void>.delayed(Duration.zero);
        r.onWake(EngineWakeReport(boot: await bootEngine(files, clock: clock)));
        order.add('woke');
      });
      final ActionResult c = await h.run(
        SettingsActionId.handoverCommit,
        <String, String>{'handover_session_id': sid},
      );
      order.add('result');
      expect(c.reasonCode, isNull, reason: c.headline);
      expect(order, <String>[
        'wake',
        'woke',
        'result',
      ], reason: '결과 전에 깨어남이 끝난다');
      final OperatorView v = r.view.value!;
      expect(identical(v.db, files.liveIfExists()), isTrue);
      expect(v.flags.runMode, RunMode.live);
      final CommandReceipt k = await OperatorCommandApi(r).activateKillSwitch();
      expect(k.state, CommandState.executed, reason: k.stateLabel);
      expect(killRows(files.liveIfExists()!), 1);
      expect(killRows(files.sim), 0, reason: '닫힌 모의 원장에 쓰지 않는다');
    });

    test('🆕 리뷰 3차 A-1(미결 231 ⓐ · R265) — 커밋으로 만든 실전 원장 → 화면 설정 지문 = 승인 판 → live 대사 · 주문 잡(dryRun · 가짜 브로커) 성공 → 관찰 무결일 2/2 → 승격 가능', () async {
      // 실전 키 세트 검증 기록(모의 파일 — 커밋이 옮긴다 · 실전 잡의 실키 사실 원천 · 값 0).
      for (final (String kind, String ref) in <(String, String)>[
        ('KIS_LIVE', 'kis.live'),
        ('KIS_ISA', 'kis.isa'),
        ('KIS_PENSION', 'kis.pension'), // 🆕 R387
      ]) {
        SqliteCredentialRegistry(files.sim, clock: clock).recordVerification(
          alias: ref.replaceAll('.', '_'),
          kind: kind,
          keystoreRef: ref,
          passed: true,
        );
      }
      final (OperatorRuntime r, OperatorHandover h, String sid) =
          await openedRt();
      r.attachWake(() async {
        r.onWake(EngineWakeReport(boot: await bootEngine(files, clock: clock)));
      });
      final ActionResult c = await h.run(
        SettingsActionId.handoverCommit,
        <String, String>{'handover_session_id': sid},
      );
      expect(c.reasonCode, isNull, reason: c.headline);
      final Database live = files.liveIfExists()!;
      // 🔴 원장 = 커밋이 쓴 그대로 — 개시 결정 = 실전 개시 하나(모의 개시 행을 손으로 심지 않는다).
      expect(
        live
            .select(
              "SELECT reason_code FROM decision_log WHERE reason_code LIKE '%OPENING_BALANCE'",
            )
            .map((row) => row['reason_code']),
        <String>['OPENING_BALANCE'],
      );
      // 지금 설정(실전 원장 · 실전 모드) = 승인 판 · 모의 개시 판으로 읽으면 = 개시 없음(다른 원장 판을 빌리지 않는다).
      final OpsConfigRead cfg = currentP0sOpsConfig(live, RunMode.live);
      expect(cfg, isA<OpsConfigReady>(), reason: '$cfg');
      expect((cfg as OpsConfigReady).configHash, hash);
      expect(
        currentP0sOpsConfig(live, RunMode.simInternal),
        isNot(isA<OpsConfigReady>()),
      );
      // 화면 = 실전 원장 · 기능 표지 설정 지문 = 승인 판(빈 글자 = «설정 없음» 아님).
      final OperatorView v = r.view.value!;
      expect(identical(v.db, live), isTrue);
      expect(v.flags.runMode, RunMode.live);
      expect(v.flags.configHash, hash);

      final JobCalendars cals = calendars();
      Map<String, JobRunner> runners() => composeJobRunners(
        JobContext(
          db: live,
          runMode: RunMode.live,
          operatingMode: OperatingMode.autoTrade,
          execPolicy: ExecPolicy.dryRun,
          calendars: cals,
          heartbeat: RecordingHeartbeat(),
          alerts: SqliteAlertSink(live, clock: clock),
          runLog: SqliteJobRunLog(live),
          clock: clock,
          operations: OperationsConfig.fromJson(<String, Object?>{
            'resume': <String, Object?>{
              'gap_ladder_trading_days': <int>[2, 5, 10],
              'backup_gap_days': 7,
            },
          }),
          // 🆕 R342 — 이 시험의 POT 계좌(`general`)를 절세계좌로 등록한 목록(SAF-309 · 실전 `kr_order` 가 묻는다).
          accountTypes: () async => const <String, TaxAccountType>{
            'general': TaxAccountType.isa,
          },
        ),
        parts: JobParts(
          quoteFeed: (RunMode m) async => _DownFeed(),
          priceFetch: (RunMode m) async =>
              (String code) async => throw StateError('현재가 없음(시험 · 낼 주문 0)'),
          fred: FredClient(
            MockClient((http.Request q) async => http.Response('', 503)),
            sleep: (Duration _) async {},
          ),
          ofr: OfrClient(
            MockClient((http.Request q) async => http.Response('', 503)),
            sleep: (Duration _) async {},
          ),
          regimeConfigHash: p0sRegimeConfigHash(),
          liveAccountBroker: (String alias) async => FakeOrderBroker(),
        ),
      );
      Future<JobRun<Object?>> run(String job, String day, int h, int m) {
        clock.now = _k(day, h, m);
        return runners()[job]!(
          occurrenceOn(jobSpecOf(job), TradeDate(day), cals),
        );
      }

      // 월 · 화 두 세션 — 07:05 대사 → 09:10 주문(계획 없음 = 주문 0 · 성공).
      for (final String day in <String>['2027-01-11', '2027-01-12']) {
        final JobRun<Object?> recon = await run('daily_reconcile', day, 7, 10);
        expect(recon.status, JobStatus.success, reason: '$day ${recon.error}');
        final JobRun<Object?> order = await run('kr_order', day, 9, 15);
        expect(order.status, JobStatus.success, reason: '$day ${order.error}');
        expect(order.check, 'live-auto-kr_order');
        final JobRun<Object?> close = await run('kr_order_close', day, 15, 50);
        expect(close.status, JobStatus.success, reason: '$day ${close.error}');
      }
      expect(
        live.select('SELECT COUNT(*) AS n FROM broker_orders').first['n'],
        0,
        reason: 'dryRun = 주문 0',
      );
      // 🔴 M1-22 관찰 — 무결 거래일 2/2 → 승격 가능(설정 못 읽음으로 영구 0 이 아니다).
      clock.now = _k('2027-01-12', 16);
      final LiveObservationReport obs = judgeLiveObservation(
        SqliteLiveObservationFacts(live, clock: clock).read(),
        kr: cals.kr,
        config: LiveObservationConfig(requiredTradingDays: 2),
      );
      expect(obs.observedTradingDays, 2, reason: obs.promotionLabel);
      expect(obs.promotionAvailable, isTrue, reason: obs.promotionLabel);
    });

    test('🆕 R261(H1-2) — 커밋 뒤 깨어남이 화면 상태를 못 바꾸면(창구 없음 · 실패) 비운다 → 킬스위치 = 오류 · 닫힌 모의 원장 쓰기 0', () async {
      final (OperatorRuntime r, OperatorHandover h, String sid) =
          await openedRt();
      int calls = 0;
      r.attachWake(() async {
        calls++;
        throw StateError('깨어남 실패');
      });
      final ActionResult c = await h.run(
        SettingsActionId.handoverCommit,
        <String, String>{'handover_session_id': sid},
      );
      expect(c.reasonCode, isNull, reason: c.headline);
      expect(calls, 1);
      expect(r.view.value, isNull);
      await expectLater(
        OperatorCommandApi(r).activateKillSwitch(),
        throwsA(isA<StateError>()),
      );
      expect(killRows(files.sim), 0);
    });

    group('🔴 🆕 R315(미결 295) — 실전 원장의 파일이 사라진 폰', () {
      late File place;

      // 실전 자리(`ledger.sqlite`)와 실제 연결을 따로 둔다 — Windows 에서도 «열린 채 사라짐»을 흉내 낸다.
      setUp(() {
        files.close();
        final Directory dir = tempLedgerDir();
        final Directory other = tempLedgerDir();
        place = File('${dir.path}/${LedgerFile.live.fileName}');
        files = LedgerFiles.open(
          dir.path,
          clock: clock,
          opener: (String d, RunMode m) {
            if (m == RunMode.live) place.writeAsStringSync('x');
            return openLocalLedger(
              m == RunMode.live ? other.path : d,
              m,
              clock: clock.nowUtc,
            );
          },
        );
        hash = SqliteConfigVersionStore(
          files.sim,
          clock: clock,
        ).register(P0sOpsConfig.of(_inputs).content());
      });

      int rows(Database db, String where) =>
          db
                  .select(
                    'SELECT COUNT(*) AS n FROM mode_transition WHERE $where',
                  )
                  .first['n']!
              as int;

      test('확정 = 원장 거부 · 조회 · 감시 0 · 실전 모드 행 0 · 모의 CLOSE 0', () async {
        final (_, OperatorHandover h, String sid) = await openedRt();
        final Database live = files.liveIfExists()!;
        final int before = reqs.length;
        place.deleteSync();
        await expectLater(
          h.run(SettingsActionId.handoverCommit, <String, String>{
            'handover_session_id': sid,
          }),
          throwsA(isA<LedgerOpenRefused>()),
        );
        expect(reqs, hasLength(before));
        expect(remote.calls, isEmpty);
        expect(rows(live, "axis = 'RUN_MODE'"), 0);
        expect(rows(files.sim, "axis = 'CLOSE'"), 0);
      });

      test('확정 도중(조회를 기다린 사이) 사라져도 커밋 0 · 모의 CLOSE 0', () async {
        final (OperatorRuntime r, _, String sid) = await openedRt();
        final Database live = files.liveIfExists()!;
        bool committing = false;
        final OperatorHandover h = OperatorHandover(
          r,
          goldenPassed: () => true,
          liveKeysVerified: () => true,
          clientOf: (KisCredentials c, KisTokenStore t) {
            if (committing && place.existsSync()) place.deleteSync();
            return client(c, t);
          },
        );
        await openHandoverScreen(r, h);
        committing = true;
        final ActionResult c = await h.run(
          SettingsActionId.handoverCommit,
          <String, String>{'handover_session_id': sid},
        );
        expect(place.existsSync(), isFalse, reason: '도중에 사라졌다');
        expect(c.reasonCode, kSimToAutoCommitUnknown);
        expect(rows(live, "axis = 'RUN_MODE'"), 0);
        expect(rows(files.sim, "axis = 'CLOSE'"), 0);
      });

      test('🆕 R457(미결 638 ⓒ) — «확인하지 못했습니다»로 돌아와도 깨어남 한 번을 기다린다 · 적힌 것이 없으면 그대로(모의 원장 · 닫히지 않음)', () async {
        final (OperatorRuntime r, _, String sid) = await openedRt();
        final Database live = files.liveIfExists()!;
        bool committing = false;
        final OperatorHandover h = OperatorHandover(
          r,
          goldenPassed: () => true,
          liveKeysVerified: () => true,
          clientOf: (KisCredentials c, KisTokenStore t) {
            if (committing && place.existsSync()) place.deleteSync();
            return client(c, t);
          },
        );
        await openHandoverScreen(r, h);
        final List<String> order = <String>[];
        r.attachWake(() async {
          order.add('wake');
          await Future<void>.delayed(Duration.zero);
          order.add('woke');
        });
        committing = true;
        final ActionResult c = await h.run(
          SettingsActionId.handoverCommit,
          <String, String>{'handover_session_id': sid},
        );
        order.add('result');
        expect(c.reasonCode, kSimToAutoCommitUnknown);
        expect(order, <String>[
          'wake',
          'woke',
          'result',
        ], reason: '결과 전에 깨어남이 끝난다(적혔는지는 기동 판정이 다시 읽는다)');
        // 적힌 것이 없다 = 깨워도 그대로.
        expect(rows(live, "axis = 'RUN_MODE'"), 0);
        expect(rows(files.sim, "axis = 'CLOSE'"), 0);
        expect(identical(r.view.value?.db, files.sim), isTrue);
      });

      test('🆕 R457(미결 663 ㉮) — «확인하지 못했습니다»(커밋 콜백이 던짐)로 돌아오면 첫 핑 0 — 확정이 끝난 것을 알 때만 켠다', () async {
        final RecordingHeartbeat beat = RecordingHeartbeat();
        final (OperatorRuntime r, _, String sid) = await openedRt(
          heartbeat: beat,
        );
        bool committing = false;
        final OperatorHandover h = OperatorHandover(
          r,
          goldenPassed: () => true,
          liveKeysVerified: () => true,
          clientOf: (KisCredentials c, KisTokenStore t) {
            if (committing && place.existsSync()) place.deleteSync();
            return client(c, t);
          },
        );
        await openHandoverScreen(r, h);
        committing = true;
        final ActionResult c = await h.run(
          SettingsActionId.handoverCommit,
          <String, String>{'handover_session_id': sid},
        );
        expect(c.reasonCode, kSimToAutoCommitUnknown);
        // 새 체크는 만들어졌지만(준비 단계) 한 번도 못 받은 채로 둔다.
        expect(
          remote.calls.where((String x) => x.startsWith('ensure:live-auto-')),
          hasLength(8),
        );
        expect(beat.pings, isEmpty);
      });
    });

    test('🆕 R261 — 커밋 거부 = 깨어남 0 · 화면 상태 그대로(모의 원장 · 닫히지 않음)', () async {
      holdings = 1;
      final (OperatorRuntime r, OperatorHandover h, String sid) =
          await openedRt();
      int calls = 0;
      r.attachWake(() async => calls++);
      final ActionResult c = await h.run(
        SettingsActionId.handoverCommit,
        <String, String>{'handover_session_id': sid},
      );
      expect(c.reasonCode, SimToAutoCommitCodes.holdingsNotZero);
      expect(calls, 0);
      expect(identical(r.view.value?.db, files.sim), isTrue);
    });

    test('🆕 A-2(미결 233 ⓐ) — 실전 칸에 연금저축 상품코드(22)가 저장돼 있어도 확정 조회 = 위탁 01 · 연금저축 22 두 곳(한 계좌 두 번 조회 · 개시 현금 두 번 0)', () async {
      await storeKisCredentials(
        vault,
        KisKeySet.live,
        KisCredentials(
          environment: KisEnvironment.live,
          appKey: 'PSTESTAPPKEY0000000000001',
          appSecret: 'TESTSECRETVALUEabcdefghijklmnop9876',
          accountNo: '87654321',
          productCode: '22',
        ),
      );
      final (OperatorHandover h, String sid) = await opened();
      final ActionResult r = await h.run(
        SettingsActionId.handoverCommit,
        <String, String>{'handover_session_id': sid},
      );
      expect(r.reasonCode, isNull);
      final List<String?> products = reqs
          .where((http.Request q) => q.url.path.endsWith('/inquire-balance'))
          .map((http.Request q) => q.url.queryParameters['ACNT_PRDT_CD'])
          .toList();
      expect(products.toSet(), <String>{'01', '22'});
      expect(called(), hasLength(2));
      expect(
        files
            .liveIfExists()!
            .select(
              'SELECT account_alias FROM cash_flow ORDER BY account_alias',
            )
            .map((Map<String, Object?> row) => row['account_alias'])
            .toList(),
        <Object?>['general', 'pension'],
      );
    });

    test('🔴 보유가 있으면 = 관문 거부 원문 · 바깥 감시 0 · 실전 쓰기 0', () async {
      holdings = 1;
      final (OperatorHandover h, String sid) = await opened();
      final ActionResult r = await h.run(
        SettingsActionId.handoverCommit,
        <String, String>{'handover_session_id': sid},
      );
      expect(
        (r.reasonCode, r.headline),
        (
          SimToAutoCommitCodes.holdingsNotZero,
          simToAutoCommitHeadline(SimToAutoCommitCodes.holdingsNotZero),
        ),
      );
      expect(remote.calls, isEmpty);
      expect(liveRuns(), 0);
    });

    test(
      '🔴 승인 뒤 깐 앱의 설정 판이 다르다 = 거부는 그대로 · 위저드와 확정 결과가 같은 까닭과 할 일을 말한다(미결 646)',
      () async {
        final (OperatorRuntime r, OperatorHandover h, String sid) =
            await openedRt(show: false);
        files.sim.execute(
          "UPDATE config_versions SET content = json_set(content, '\$.spec', 'v0.0')",
        );
        expect(
          currentP0sOpsConfig(files.sim, RunMode.simInternal),
          isA<OpsConfigUnavailable>().having(
            (OpsConfigUnavailable u) => u.code,
            'code',
            OpsConfigCodes.drift,
          ),
        );
        final HandoverWizardVm vm = await wizard(h, r);
        final String notice = vm.noticeText!;
        expect(notice, contains('승인받은 설정과 다르거나'));
        expect(notice, contains('앱을 지우지 말고'));
        // 계좌 대응도 같은 설정에 있다 — 못 읽은 것을 «계좌가 없다»고 하지 않는다(막는 코드는 그대로).
        final HandoverStep s4 = vm.rows[3].step;
        expect(
          (s4.state, s4.blockedReasonCode),
          (GateState.block, SimToAutoCodes.accountUnmapped),
        );
        expect(s4.stateLabel, isNot(contains('계좌가 없는 전략')));
        expect(s4.stateLabel, contains('설정을 읽지 못해'));

        final ActionResult c = await h.run(
          SettingsActionId.handoverCommit,
          <String, String>{'handover_session_id': sid},
        );
        expect(c.reasonCode, SimToAutoCommitCodes.configNotApproved);
        expect(c.level, UiLevel.blocked);
        expect(c.headline, '확정하지 않았습니다. $notice');
        expect(reqs, isEmpty);
        expect(remote.calls, isEmpty);
        expect(liveRuns(), 0);
      },
    );

    test('🔴 승인 config 없음 = 조회 · 감시 전에 거부(네트워크 0)', () async {
      final (OperatorHandover h, String sid) = await opened(approve: false);
      final ActionResult r = await h.run(
        SettingsActionId.handoverCommit,
        <String, String>{'handover_session_id': sid},
      );
      expect(r.reasonCode, SimToAutoCommitCodes.configNotApproved);
      expect(reqs, isEmpty);
      expect(remote.calls, isEmpty);
    });

    test(
      '감시 원격 없음 = 준비 실패 원문(쓰기 0) · 금고에 키 없음 = 조회 0 → PROBE_MISSING',
      () async {
        final (OperatorHandover h, String sid) = await opened(
          withRemote: false,
        );
        final ActionResult r = await h.run(
          SettingsActionId.handoverCommit,
          <String, String>{'handover_session_id': sid},
        );
        expect(
          (r.reasonCode, r.headline),
          (
            kSimToAutoWatchdogPrepareFailed,
            kSimToAutoWatchdogPrepareFailedHeadline,
          ),
        );
        expect(liveRuns(), 0);
        await deleteKisCredentials(vault, KisKeySet.live);
        await deleteKisCredentials(vault, KisKeySet.pension);
        reqs.clear();
        final ActionResult m = await h.run(
          SettingsActionId.handoverCommit,
          <String, String>{'handover_session_id': sid},
        );
        expect(m.reasonCode, SimToAutoCommitCodes.probeMissing);
        expect(reqs, isEmpty);
      },
    );

    test('바깥 감시 준비가 실패하면 = 커밋 0 · 엔진 원문 · 🆕 R261 깨어남 0', () async {
      remote.failOn[('ensure', '*')] = Exception('down');
      final (OperatorRuntime rt, OperatorHandover h, String sid) =
          await openedRt();
      int calls = 0;
      rt.attachWake(() async => calls++);
      final ActionResult r = await h.run(
        SettingsActionId.handoverCommit,
        <String, String>{'handover_session_id': sid},
      );
      expect(r.reasonCode, kSimToAutoWatchdogPrepareFailed);
      expect(liveRuns(), 0);
      expect(calls, 0, reason: '오케스트레이터가 커밋하지 않았다 = 전이 아님');
    });

    group('🔴 🆕 R457(미결 663 ㉮) — 확정 직후 새 실전 감시 체크에 첫 핑', () {
      Future<ActionResult> commit(OperatorHandover h, String sid) => h.run(
        SettingsActionId.handoverCommit,
        <String, String>{'handover_session_id': sid},
      );

      /// 새 실전 체크의 스펙(잡 표 차례 — 확정이 만드는 것과 같은 목록).
      List<String> liveSpecSlugs() => <String>[
        for (final WatchdogCheckSpec s in watchdogCheckSpecsFor(
          RunMode.live,
          OperatingMode.autoTrade,
        ))
          s.slug,
      ];

      /// 모의 운영 중 켜져 있던 옛 체크(잡 여덟 · 엔진 생존) — 확정이 멈춘다.
      void seedSimChecks() {
        for (final String job in <String>[...kFirstPingJobs, 'engine_alive']) {
          remote.store['sim-auto-$job'] = RemoteCheck(
            slug: 'sim-auto-$job',
            status: RemoteCheckStatus.up,
          );
        }
      }

      test(
        '확정 성공 = 고른 새 슬러그마다 성공 핑 정확히 1(깨어남 뒤) · 옛(sim-auto-) 체크 = 0 · 결과 글 그대로',
        () async {
          seedSimChecks();
          final RecordingHeartbeat beat = RecordingHeartbeat();
          final (OperatorRuntime r, OperatorHandover h, String sid) =
              await openedRt(heartbeat: beat);
          int pingsAtWake = -1;
          r.attachWake(() async {
            pingsAtWake = beat.pings.length;
            r.onWake(
              EngineWakeReport(boot: await bootEngine(files, clock: clock)),
            );
          });
          final ActionResult c = await commit(h, sid);
          expect(
            (c.reasonCode, c.level),
            (null, UiLevel.ok),
            reason: c.headline,
          );
          expect(liveRuns(), 1);
          // 🔴 슬러그마다 정확히 한 번(잡 표 차례) — 고른 잡 = 새 실전 체크 여덟 전부.
          final List<String> pinged = <String>[
            for (final Ping p in beat.pings) p.check,
          ];
          expect(pinged, liveSpecSlugs());
          expect(pinged, hasLength(8));
          expect(pinged.toSet(), <String>{
            for (final String job in kFirstPingJobs) 'live-auto-$job',
          });
          for (final Ping p in beat.pings) {
            // 메모 = 보낸 때 + «아직 실행 전»(비우지 않는다 — 바깥 알림에 그대로 실린다) · rid 없음(잡 실행이 아니다).
            expect(
              (p.status, p.note, p.rid),
              (PingStatus.success, firstPingNote(clock.now), null),
              reason: p.check,
            );
          }
          // 🔴 옛(모의) 체크 = 멈췄고 핑 0 · 시험 체크 · 엔진 생존 · 월말 잡 같은 다른 슬러그도 0.
          expect(pinged.where((String s) => s.startsWith('sim-')), isEmpty);
          for (final String job in kFirstPingJobs) {
            expect(
              remote.store['sim-auto-$job']!.status,
              RemoteCheckStatus.paused,
              reason: job,
            );
          }
          // 화면 상태를 실전으로 바꾸는 깨어남이 먼저다(핑이 늦어도 화면은 이미 실전).
          expect(pingsAtWake, 0);
          expect(r.view.value!.flags.runMode, RunMode.live);
          // 결과 글 = 엔진 글 그대로(핑 이야기를 보태지 않는다).
          expect(
            c.headline,
            simToAutoCommitHeadline(
              null,
              cash: const <String, int>{'general': 1000000, 'pension': 1000000},
            ),
          );
        },
      );

      test('🔴 핑이 던져도 확정 결과는 그대로 성공 · 첫 실패 뒤 나머지는 보내지 않는다(기다림만 는다)', () async {
        // 셋째 핑부터 던진다 — 앞 둘은 켜졌고, 셋째에서 멈춘다.
        final _FailingHeartbeat beat = _FailingHeartbeat(failFrom: 3);
        final (OperatorRuntime r, OperatorHandover h, String sid) =
            await openedRt(heartbeat: beat);
        int wakes = 0;
        r.attachWake(() async {
          wakes++;
          r.onWake(
            EngineWakeReport(boot: await bootEngine(files, clock: clock)),
          );
        });
        final ActionResult c = await commit(h, sid);
        expect(
          (c.reasonCode, c.level, c.handoffRoute),
          (null, UiLevel.ok, AppRoutes.settingsOperations),
          reason: c.headline,
        );
        expect(
          c.headline,
          simToAutoCommitHeadline(
            null,
            cash: const <String, int>{'general': 1000000, 'pension': 1000000},
          ),
        );
        // 확정은 끝까지 갔다 — 실전 모드 행 · 모의 CLOSE · 깨어남 한 번 · 화면 = 실전.
        expect(liveRuns(), 1);
        expect(
          files.sim
              .select(
                "SELECT COUNT(*) AS n FROM mode_transition WHERE axis = 'CLOSE'",
              )
              .first['n'],
          1,
        );
        expect(wakes, 1);
        expect(r.view.value!.flags.runMode, RunMode.live);
        expect(beat.sent, liveSpecSlugs().take(2).toList());
        expect(beat.attempts, 3, reason: '실패한 뒤로는 부르지 않는다');
      });

      test('🔴 첫 핑부터 던져도(키 없음 · 망 끊김) 확정 결과는 그대로 성공', () async {
        final _FailingHeartbeat beat = _FailingHeartbeat(failFrom: 1);
        final (_, OperatorHandover h, String sid) = await openedRt(
          heartbeat: beat,
        );
        final ActionResult c = await commit(h, sid);
        expect((c.reasonCode, c.level), (null, UiLevel.ok), reason: c.headline);
        expect(liveRuns(), 1);
        expect(beat.sent, isEmpty);
        expect(beat.attempts, 1);
      });

      test(
        '🔴 깨어남이 이미 돌린 잡(실전 실행 기록이 있다)에는 보내지 않는다 — 제 핑이 갔고, 실패 핑을 성공으로 덮지 않는다',
        () async {
          final RecordingHeartbeat beat = RecordingHeartbeat();
          final (OperatorRuntime r, OperatorHandover h, String sid) =
              await openedRt(heartbeat: beat);
          // 확정이 15:45 직전이었다고 하자 — 확정 뒤 깨어남이 «체결 확인» 회차를 돌렸고 실패했다.
          r.attachWake(() async {
            await SqliteJobRunLog(files.liveIfExists()!).record(
              JobRunEntry(
                rid: 'live-auto-kr_order_close-2027-01-08-FAILED',
                checkName: 'live-auto-kr_order_close',
                sessionDay: TradeDate('2027-01-08'),
                startedAtUtc: clock.now,
                finishedAtUtc: clock.now,
                status: JobRunStatus.failed,
              ),
            );
            r.onWake(
              EngineWakeReport(boot: await bootEngine(files, clock: clock)),
            );
          });
          final ActionResult c = await commit(h, sid);
          expect(c.reasonCode, isNull, reason: c.headline);
          final List<String> pinged = <String>[
            for (final Ping p in beat.pings) p.check,
          ];
          expect(pinged, isNot(contains('live-auto-kr_order_close')));
          expect(pinged, hasLength(7));
          expect(
            pinged,
            liveSpecSlugs()
                .where((String s) => s != 'live-auto-kr_order_close')
                .toList(),
          );
        },
      );

      test('🔴 확정이 거절이면 핑 0 — 관문 거부(실전 계좌에 보유)', () async {
        holdings = 1;
        final RecordingHeartbeat beat = RecordingHeartbeat();
        final (_, OperatorHandover h, String sid) = await openedRt(
          heartbeat: beat,
        );
        final ActionResult c = await commit(h, sid);
        expect(c.reasonCode, SimToAutoCommitCodes.holdingsNotZero);
        expect(liveRuns(), 0);
        expect(beat.pings, isEmpty);
      });

      test('🔴 확정이 실패면 핑 0 — 바깥 감시 준비 실패(커밋 0)', () async {
        remote.failOn[('ensure', '*')] = Exception('down');
        final RecordingHeartbeat beat = RecordingHeartbeat();
        final (_, OperatorHandover h, String sid) = await openedRt(
          heartbeat: beat,
        );
        final ActionResult c = await commit(h, sid);
        expect(c.reasonCode, kSimToAutoWatchdogPrepareFailed);
        expect(liveRuns(), 0);
        expect(beat.pings, isEmpty);
      });

      test(
        '🔴 거짓 경보 0 — 첫 핑 뒤 바깥이 기다리는 첫 예정 시각은 실전 엔진도 돌리는 회차다(확정 시각을 바꿔 가며)',
        () {
          final JobCalendars cals = calendars();
          // 01-25(월) 14:00 = 절차서의 확정 시각 · 15:44 = 마감 확인 1분 앞 · 01-22(금) 21:00 = 주말 앞 · 01-23(토) 10:00 = 주말.
          for (final DateTime committed in <DateTime>[
            _k('2027-01-25', 14),
            _k('2027-01-25', 15, 44),
            _k('2027-01-22', 21),
            _k('2027-01-23', 10),
          ]) {
            // 첫 핑은 커밋보다 뒤에 간다(마감 · 옛 체크 멈춤 · 깨어남 다음).
            final DateTime pinged = committed.add(const Duration(seconds: 5));
            for (final String job in kFirstPingJobs) {
              final JobSpec spec = jobSpecOf(job);
              // 바깥(cron = 잡 표의 발화 날 · 시각)이 핑 뒤 처음 기다리는 회차.
              final JobOccurrence first = nextOccurrence(spec, cals, pinged);
              // 그 예정 시각에 깨어난 실전 엔진(회차 하한 = 실전 커밋 시각 · 실전 원장에 돈 기록 0)의 그 잡 계획.
              final WakePlan plan = planWake(
                nowUtc: first.scheduledUtc,
                cals: cals,
                specs: <JobSpec>[spec],
                doneSessions: (String job, TradeDate from) =>
                    const <TradeDate>[],
                notBeforeUtc: committed,
              );
              final String why =
                  '$job · 확정 ${_iso(committed)} · 바깥이 기다리는 첫 예정 $first';
              expect(plan.runNow, <JobOccurrence>[first], reason: why);
              expect(plan.missed, isEmpty, reason: why);
            }
          }
        },
      );
    });

    group('🔴 🆕 R441(미결 603) — 확정 앞에 계좌별 예수금(D+2)', () {
      Future<HandoverWizardVm> screen(OperatorRuntime r, OperatorHandover h) =>
          openHandoverScreen(r, h);

      Future<ActionResult> commit(OperatorHandover h, String sid) => h.run(
        SettingsActionId.handoverCommit,
        <String, String>{'handover_session_id': sid},
      );

      Map<String, String> opening() => <String, String>{
        for (final row in files.liveIfExists()!.select(
          'SELECT account_alias, amount FROM cash_flow',
        ))
          row['account_alias'] as String: '${row['amount']}',
      };

      test('7단계에 계좌마다 금액 · 합계가 보이고 그대로 확정된다', () async {
        cash = <String, int>{_general: 12400000, _pension: 7600000};
        final (OperatorRuntime r, OperatorHandover h, String sid) =
            await openedRt(show: false);
        final HandoverWizardVm vm = await screen(r, h);
        final String text = vm.rows.last.step.stateLabel;
        expect(text, contains('일반 위탁: 12,400,000원'));
        expect(text, contains('연금저축: 7,600,000원'));
        expect(text, contains('합계 20,000,000원'));
        expect(vm.rows.last.level, UiLevel.ok);
        expect(vm.noticeText, isNull);
        final ActionResult c = await commit(h, sid);
        expect(c.reasonCode, isNull, reason: c.headline);
        expect(opening(), hasLength(2));
      });

      test('0원인 계좌를 이름으로 짚어 말한다(확정은 막지 않는다)', () async {
        cash[_pension] = 0;
        final (OperatorRuntime r, OperatorHandover h, String sid) =
            await openedRt(show: false);
        final HandoverWizardVm vm = await screen(r, h);
        expect(vm.rows.last.step.stateLabel, contains('연금저축: 0원'));
        expect(vm.rows.last.level, UiLevel.watch);
        expect(vm.noticeText, contains('연금저축'));
        expect(vm.noticeText, isNot(contains('일반 위탁')));
        final ActionResult c = await commit(h, sid);
        expect(c.reasonCode, isNull, reason: c.headline);
        expect(opening().keys, <String>['general']);
      });

      test('조회 실패 = «모름»(0원으로 말하지 않는다)', () async {
        down = <String>{_pension};
        final (OperatorRuntime r, OperatorHandover h, _) = await openedRt(
          show: false,
        );
        final HandoverWizardVm vm = await screen(r, h);
        final String text = vm.rows.last.step.stateLabel;
        expect(text, contains('연금저축: 모름'));
        expect(text, isNot(contains('연금저축: 0원')));
        expect(text, isNot(contains('합계')), reason: '모르는 계좌가 있으면 합계를 말하지 않는다');
        expect(vm.rows.last.level, UiLevel.watch);
        expect(vm.noticeText, contains('연금저축'));
      });

      test('금액이 나오기 전 = 읽는 중 · «확정하기» 자리 0(취소는 그대로)', () async {
        final (OperatorRuntime r, OperatorHandover h, _) = await openedRt(
          show: false,
        );
        final List<HandoverWizardVm> seen = <HandoverWizardVm>[];
        await openHandoverScreen(r, h, onVm: seen.add);
        expect(seen.first.rows.last.step.stateLabel, contains('조회하고 있습니다'));
        expect(
          seen.first.rows.last.actions.map((SettingsActionCall a) => a.id),
          <SettingsActionId>[SettingsActionId.handoverSessionCancel],
        );
      });

      test('본 적 없는 금액으로 확정하지 않는다 — 처음 = 쓰기 0 · 금액이 나옴 → 다시 = 확정', () async {
        final (OperatorRuntime r, OperatorHandover h, String sid) =
            await openedRt(show: false);
        final ActionResult first = await commit(h, sid);
        expect(first.reasonCode, SimToAutoCommitCodes.snapshotStale);
        expect(liveRuns(), 0);
        expect(remote.calls, isEmpty);
        expect(
          (await screen(r, h)).rows.last.step.stateLabel,
          contains('일반 위탁: 1,000,000원'),
        );
        final ActionResult second = await commit(h, sid);
        expect(second.reasonCode, isNull, reason: second.headline);
      });

      test('화면에 보인 금액과 확정 때 금액이 다르면 확정하지 않고 새 금액을 보여 준다', () async {
        final (OperatorRuntime r, OperatorHandover h, String sid) =
            await openedRt(show: false);
        await screen(r, h);
        cash[_pension] = 0;
        final ActionResult first = await commit(h, sid);
        expect(first.reasonCode, SimToAutoCommitCodes.snapshotStale);
        expect(liveRuns(), 0);
        expect(remote.calls, isEmpty);
        final HandoverWizardVm vm = await screen(r, h);
        expect(vm.rows.last.step.stateLabel, contains('연금저축: 0원'));
        expect(vm.rows.last.step.stateLabel, contains('확정하지 않았습니다'));
        final ActionResult second = await commit(h, sid);
        expect(second.reasonCode, isNull, reason: second.headline);
        expect(opening().keys, <String>['general']);
      });

      test('«모름»이던 계좌가 확정 때 0원으로 읽혀도 그대로 확정하지 않는다', () async {
        down = <String>{_pension};
        final (OperatorRuntime r, OperatorHandover h, String sid) =
            await openedRt(show: false);
        await screen(r, h);
        down = <String>{};
        cash[_pension] = 0;
        expect(
          (await commit(h, sid)).reasonCode,
          SimToAutoCommitCodes.snapshotStale,
        );
        expect(liveRuns(), 0);
      });

      test('확정 때 조회가 실패하면 = 관문 거부 그대로 · 화면도 «모름»으로 바뀐다', () async {
        final (OperatorRuntime r, OperatorHandover h, String sid) =
            await openedRt(show: false);
        await screen(r, h);
        down = <String>{_pension};
        expect(
          (await commit(h, sid)).reasonCode,
          SimToAutoCommitCodes.probeMissing,
        );
        expect(
          (await screen(r, h)).rows.last.step.stateLabel,
          contains('연금저축: 모름'),
        );
      });

      test('토큰 = 보여 줄 때와 확정할 때를 합쳐 앱키마다 1회(1분 1회 제한) · 조회 TR 만', () async {
        final (OperatorRuntime r, OperatorHandover h, String sid) =
            await openedRt(show: false);
        await screen(r, h);
        expect((await commit(h, sid)).reasonCode, isNull);
        final List<String> tokens = <String>[
          for (final http.Request q in reqs) q.url.path,
        ]..removeWhere((String p) => p != '/oauth2/tokenP');
        expect(tokens, hasLength(2));
        expect(
          <String?>{for (final http.Request q in reqs) q.headers['tr_id']}
            ..remove(null),
          <String>{'TTTC8434R', 'TTTC0081R'},
        );
      });

      test('확정할 수 없을 때(냉각 중 · 설정 승인 없음)는 계좌를 조회하지 않는다', () async {
        final (OperatorRuntime r, OperatorHandover h, _) = await openedRt(
          approve: false,
          show: false,
        );
        final HandoverWizardVm vm = await screen(r, h);
        expect(vm.noticeText, HandoverWizardTexts.configNotApproved);
        trusted.at = _k('2027-01-08', 13);
        final HandoverWizardVm cooling = await wizard(h, r);
        expect(cooling.reasonCode, SimToAutoCodes.cooling);
        await pumpEventQueue();
        expect(reqs, isEmpty);
      });

      test(
        '화면을 열어 두면 5분 뒤 · «모름»이 있으면 1분 뒤 다시 읽는다(그 앞 = 다시 부르지 않는다)',
        () async {
          final (OperatorRuntime r, OperatorHandover h, _) = await openedRt(
            show: false,
          );
          final DateTime t0 = trusted.at!;
          await screen(r, h);
          final int once = reqs.length;
          trusted.at = t0.add(const Duration(minutes: 4));
          await screen(r, h);
          await pumpEventQueue();
          expect(reqs, hasLength(once));
          trusted.at = t0.add(const Duration(minutes: 6));
          down = <String>{_pension};
          await screen(r, h);
          await pumpEventQueue();
          final int twice = reqs.length;
          expect(twice, greaterThan(once));
          trusted.at = t0.add(const Duration(minutes: 7, seconds: 30));
          down = <String>{};
          await screen(r, h);
          await pumpEventQueue();
          expect(reqs.length, greaterThan(twice));
          expect(
            (await screen(r, h)).rows.last.step.stateLabel,
            contains('연금저축: 1,000,000원'),
          );
        },
      );
    });

    group('🔴 🆕 R464(미결 691) — 모의에서 통과한 실전 키를 확정 전에 바꾼다', () {
      const String isa = '55443322';
      KisCredentials key(int n, String account, {String product = '01'}) =>
          KisCredentials(
            environment: KisEnvironment.live,
            appKey: 'PSTESTAPPKEY000000000000$n',
            appSecret: 'TESTSECRETVALUEabcdefghijklmnop000$n',
            accountNo: account,
            productCode: product,
          );
      final KisCredentials generalKey = key(1, _general);
      final KisCredentials pensionKey = key(2, _pension, product: '22');
      final KisCredentials isaKey = key(3, isa);
      late OperatorRuntime r;
      late OperatorHandover h;
      late String sid;
      late SecretHandoff secrets;
      late OperatorSettingsActions acts;

      Future<CredentialCardVm> cardOf(KisKeySet set) async =>
          (await OperatorSettingsRepository(r).credentials()).cards.singleWhere(
            (CredentialCardVm c) => c.kind == set.wire,
          );

      /// 사람이 하는 일 그대로 — 그 카드에 보이는 칸에 붙여넣고 그 카드의 검증 단추를 누른다(칸이나 단추가 없으면 여기서 실패).
      Future<ActionResult> put(KisKeySet set, KisCredentials value) async {
        final CredentialCardVm c = await cardOf(set);
        final String? slot = c.change?.credentialSlotId ?? c.credentialSlotId;
        final SettingsActionCall? call =
            c.change?.verifyAction ?? c.verifyAction;
        expect(slot, isNotNull, reason: '${set.wire} 카드 — 키를 넣을 칸이 없다');
        expect(call, isNotNull, reason: '${set.wire} 카드 — 검증 단추가 없다');
        expect(kisKeySetOfSlot(slot!), set);
        final _Pasted src = _Pasted(value);
        secrets.attach(set, src);
        final ActionResult out = await acts.run(call!.id, args: call.args);
        secrets.detach(set, src);
        return out;
      }

      /// 처음 넣기 — 세 벌(지금 카드가 «미등록» 이라 칸이 열려 있다).
      Future<void> enter({
        required KisCredentials live,
        required KisCredentials inIsa,
      }) async {
        useAccounts(const <String, String>{
          P0sStrategyIds.sleeveA: 'isa',
          P0sStrategyIds.sleeveB: 'pension',
          P0sStrategyIds.sleeveC: 'general',
          P0sStrategyIds.pot: 'isa',
        });
        cash = <String, int>{
          _general: 1100000,
          _pension: 2200000,
          isa: 3300000,
        };
        for (final KisKeySet s in <KisKeySet>[
          KisKeySet.live,
          KisKeySet.isa,
          KisKeySet.pension,
        ]) {
          await deleteKisCredentials(vault, s);
        }
        r = rt(vault: vault);
        secrets = SecretHandoff();
        acts = OperatorSettingsActions(
          runMode: () => RunMode.simInternal,
          secrets: secrets,
          vault: vault,
          clientOf: (KisCredentials c) => client(c, MemoryKisTokenStore()),
          clock: clock,
          sim: files.sim,
          ledger: () => files.sim,
        );
        expect((await put(KisKeySet.pension, pensionKey)).level, UiLevel.ok);
        for (final (KisKeySet s, KisCredentials c)
            in <(KisKeySet, KisCredentials)>[
              (KisKeySet.live, live),
              (KisKeySet.isa, inIsa),
            ]) {
          expect((await put(s, c)).reasonCode, isNull);
        }
        for (final KisKeySet s in <KisKeySet>[
          KisKeySet.live,
          KisKeySet.isa,
          KisKeySet.pension,
        ]) {
          expect((await cardOf(s)).healthCode, 'OK', reason: s.wire);
        }
      }

      Future<ActionResult> commit() => h.run(
        SettingsActionId.handoverCommit,
        <String, String>{'handover_session_id': sid},
      );

      /// 실전 원장의 계좌별 시작 예수금.
      Map<String, String> openings() => <String, String>{
        for (final Map<String, Object?> row in files.liveIfExists()!.select(
          'SELECT account_alias, amount FROM cash_flow ORDER BY account_alias',
        ))
          row['account_alias']! as String: '${row['amount']}',
      };

      test('㉮ ISA 키를 위탁 카드에도 넣었다 → 확정 거부(같은 계좌) → 위탁 카드에서 바꾼다 → 확정', () async {
        await enter(live: isaKey, inIsa: isaKey);
        (r, h, sid) = await openedRt();
        expect(
          (await commit()).reasonCode,
          SimToAutoCommitCodes.accountDuplicate,
        );
        expect(liveRuns(), 0);

        final ActionResult fixed = await put(KisKeySet.live, generalKey);
        expect((fixed.level, fixed.reasonCode), (UiLevel.ok, null));
        await openHandoverScreen(r, h);
        ActionResult done = await commit();
        if (done.reasonCode == SimToAutoCommitCodes.snapshotStale) {
          done = await commit();
        }
        expect(done.reasonCode, isNull, reason: done.headline);
        expect(liveRuns(), 1);
        expect(openings().keys, <String>['general', 'isa', 'pension']);
        expect(openings()['general'], startsWith('1100000'));
        expect(openings()['isa'], startsWith('3300000'));
      });

      test(
        '㉯ 위탁과 ISA 를 맞바꿔 넣었다 → 하나씩 바꿔도 첫 저장이 거절되지 않는다 → 확정(제 계좌로)',
        () async {
          await enter(live: isaKey, inIsa: generalKey);
          (r, h, sid) = await openedRt();

          // 첫 카드를 바로잡는 순간 두 카드가 같은 계좌다 — 저장은 되고 남은 카드를 바꾸라고 말한다.
          final ActionResult first = await put(KisKeySet.live, generalKey);
          expect((first.level, first.reasonCode), (UiLevel.watch, null));
          expect(first.headline, contains('ISA 중개형'));
          expect((await cardOf(KisKeySet.live)).healthCode, 'OK');
          // 여기서 멈추면 확정은 거부된다(돈이 엉뚱한 계좌로 가지 않는다).
          await openHandoverScreen(r, h);
          expect(
            (await commit()).reasonCode,
            SimToAutoCommitCodes.accountDuplicate,
          );

          final ActionResult second = await put(KisKeySet.isa, isaKey);
          expect((second.level, second.reasonCode), (UiLevel.ok, null));
          ActionResult done = await commit();
          if (done.reasonCode == SimToAutoCommitCodes.snapshotStale) {
            done = await commit();
          }
          expect(done.reasonCode, isNull, reason: done.headline);
          expect(openings()['general'], startsWith('1100000'));
          expect(openings()['isa'], startsWith('3300000'));
        },
      );

      test('㉰ 넣은 뒤 재발급해 죽은 키 → 확정 거부(조회 못 함) → 새 키로 바꾼다 → 확정', () async {
        await enter(live: generalKey, inIsa: isaKey);
        dead.add(generalKey.appKey);
        (r, h, sid) = await openedRt(show: false);
        await openHandoverScreen(r, h);
        expect((await commit()).reasonCode, SimToAutoCommitCodes.probeMissing);
        // 카드는 아직 «정상» — 검증 기록은 재발급을 모른다.
        expect((await cardOf(KisKeySet.live)).healthCode, 'OK');

        final ActionResult fixed = await put(KisKeySet.live, key(4, _general));
        expect((fixed.level, fixed.reasonCode), (UiLevel.ok, null));
        ActionResult done = await commit();
        if (done.reasonCode == SimToAutoCommitCodes.snapshotStale) {
          done = await commit();
        }
        expect(done.reasonCode, isNull, reason: done.headline);
        expect(called(), contains('PSTESTAPPKEY0000000000004 $_general-01'));
      });

      test(
        '저장 도중 앱이 꺼져 키가 반만 남았다 → 카드 = 미등록 · 칸이 바로 열린다 → 다시 넣으면 확정까지 간다',
        () async {
          await enter(live: generalKey, inIsa: isaKey);
          // «넷 다 지우고 쓰기» 의 한가운데 — 앱키만 써졌다.
          await vault.delete(SecretId('kis.live.app_secret'));
          final CredentialCardVm cut = await cardOf(KisKeySet.live);
          expect(
            (cut.healthCode, cut.credentialSlotId, cut.change, cut.accountText),
            ('NOT_REGISTERED', SettingsSlotIds.secretKisLive, null, null),
          );
          // 다른 두 카드는 그대로다.
          for (final KisKeySet s in <KisKeySet>[
            KisKeySet.isa,
            KisKeySet.pension,
          ]) {
            expect((await cardOf(s)).healthCode, 'OK', reason: s.wire);
          }
          (r, h, sid) = await openedRt(show: false);
          await openHandoverScreen(r, h);
          expect((await commit()).reasonCode, isNotNull);
          expect(liveRuns(), 0);
          expect((await put(KisKeySet.live, generalKey)).level, UiLevel.ok);
          await openHandoverScreen(r, h);
          ActionResult done = await commit();
          if (done.reasonCode == SimToAutoCommitCodes.snapshotStale) {
            done = await commit();
          }
          expect(done.reasonCode, isNull, reason: done.headline);
          expect(liveRuns(), 1);
        },
      );

      test('🔴 주문 봉인 그대로 — 바꾸는 동안 나간 요청 = 토큰 · 잔고 조회뿐 · 카드의 봉인 글자도 그대로 · 끝 4자리는 새 계좌로', () async {
        await enter(live: isaKey, inIsa: isaKey);
        final CredentialCardVm before = await cardOf(KisKeySet.live);
        expect(before.accountText, LiveCredentialTexts.account('****3322'));
        reqs.clear();
        await put(KisKeySet.live, generalKey);
        expect(
          <String>{for (final http.Request q in reqs) q.url.path},
          <String>{
            '/oauth2/tokenP',
            '/uapi/domestic-stock/v1/trading/inquire-balance',
          },
        );
        expect(
          <String>{for (final http.Request q in reqs) ?q.headers['tr_id']},
          <String>{'TTTC8434R'},
        );
        final CredentialCardVm after = await cardOf(KisKeySet.live);
        expect(
          (before.sealLabel, after.sealLabel),
          (LiveCredentialTexts.seal, LiveCredentialTexts.seal),
        );
        expect(
          after.accountText,
          LiveCredentialTexts.account(
            '****${_general.substring(_general.length - 4)}',
          ),
        );
        // 카드 어디에도 전체 번호 · 키 값이 없다.
        final String all = jsonEncode(
          (await OperatorSettingsRepository(r).credentials()).toJson(),
        );
        for (final KisCredentials k in <KisCredentials>[
          generalKey,
          isaKey,
          pensionKey,
        ]) {
          for (final String bad in <String>[
            k.accountNo,
            k.appKey,
            k.appSecret,
          ]) {
            expect(all, isNot(contains(bad)));
          }
        }
      });
    });
  });
}

/// 🆕 R464 — 붙여넣은 값(칸 흉내).
class _Pasted implements KisDraftSource {
  _Pasted(this.value);
  KisCredentials? value;
  @override
  KisCredentials? current() => value;
  @override
  void clear() => value = null;
}
