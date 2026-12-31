// E11p3d-5c 설정 · 온보딩 «동작» operator 판 — 키 검증 1단(설계 13 §8 R118). 값 = 연습 값만(실키 0) · KIS = 가짜 HTTP.

import 'dart:async';
import 'dart:convert';

import 'package:app_operator_android/app/operator_command_api.dart';
import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_settings_actions.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/secret/secret_handoff.dart';
import 'package:broker_gateway/broker_gateway.dart'
    show
        KisCredentialRead,
        KisCredentials,
        KisCredentialsMissing,
        KisCredentialsStored,
        KisEnvironment,
        KisKeySet,
        KisRateGate,
        KisRestClient,
        readKisCredentials,
        storeKisCredentials;
import 'package:core_engine/core_engine.dart'
    show
        CredentialHealthRecord,
        OnboardingStepFact,
        LiveCredentialTexts,
        P0sHumanInputs,
        SecretId,
        SecretVaultError,
        kOnboardingDryRunRolledBackText,
        kOnboardingDryRunStartedText,
        kOnboardingModeCommittedText,
        kOnboardingModeSelectedText;
import 'package:core_engine/testing.dart' show MemorySecretVault;
import 'package:data_sync/data_sync.dart'
    show
        P0sHumanDecision,
        SqliteModeStore,
        SqliteOnboardingProgressStore,
        SqliteOnboardingStore,
        credentialRecordsOf;
import 'package:domain_contracts/domain_contracts.dart'
    show
        ActionResult,
        BrokerRawCodes,
        CommandReceipt,
        CommandState,
        CredentialKindCodes,
        LedgerFile,
        OnboardingResultCodes,
        OperatingMode,
        RunMode,
        SelfReportInput,
        SelfReportPurpose,
        SelfReportSubmission,
        SettingsActionId,
        StepState,
        UiLevel;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqlite3/sqlite3.dart' show Database;

import '../engine/support.dart';

const String _key = 'PSTESTAPPKEY0000000000001';
const String _secret = 'TESTSECRETVALUEabcdefghijklmnop9876';

class _Src implements KisDraftSource {
  KisCredentials? value;
  int cleared = 0;
  @override
  KisCredentials? current() => value;
  @override
  void clear() {
    cleared++;
    value = null;
  }
}

/// 🆕 R464 — 칸을 일부만 채운 화면.
class _HalfSrc extends _Src implements KisDraftProgress {
  @override
  bool started = true;
}

/// 🆕 R464 — 한 번만 쓰기에 실패하는 금고(그 뒤 = 정상) · [broken] = 계속 실패.
class _OnceVault extends MemorySecretVault {
  String? failOnce;
  bool broken = false;
  @override
  Future<void> write(SecretId id, String value) {
    if (broken) throw SecretVaultError('${id.value}: 쓰기 실패');
    if (id.value == failOnce) {
      failOnce = null;
      throw SecretVaultError('${id.value}: 쓰기 실패(한 번)');
    }
    return super.write(id, value);
  }
}

http.Response _json(Object body, [int status = 200]) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  status,
  headers: <String, String>{'content-type': 'application/json; charset=utf-8'},
);

void main() {
  late MemorySecretVault vault;
  late SecretHandoff handoff;
  late _Src src;
  late List<String> paths;
  late http.Response Function() token;
  late http.Response Function() balance;
  late OperatorSettingsActions acts;
  late int keysStored;

  setUp(() {
    vault = MemorySecretVault();
    handoff = SecretHandoff();
    src = _Src()
      ..value = KisCredentials(
        environment: KisEnvironment.mock,
        appKey: _key,
        appSecret: _secret,
        accountNo: '12345678',
        productCode: '01',
      );
    handoff.attach(KisKeySet.paper, src);
    paths = <String>[];
    keysStored = 0;
    token = () => _json(<String, Object>{
      'access_token': 'eyFAKE-TOKEN',
      'token_type': 'Bearer',
      'expires_in': 86400,
    });
    balance = () => _json(<String, Object>{
      'rt_cd': '0',
      'msg_cd': '20310000',
      'msg1': '모의투자 조회가 완료되었습니다.',
      'output1': <Object>[],
      'output2': <Object>[
        <String, String>{'prvs_rcdl_excc_amt': '10000000'},
      ],
    });
    final MockClient net = MockClient((http.Request r) async {
      paths.add(r.url.path);
      return r.url.path == '/oauth2/tokenP' ? token() : balance();
    });
    acts = OperatorSettingsActions(
      secrets: handoff,
      vault: vault,
      clientOf: (KisCredentials c) => KisRestClient(
        net,
        c,
        environment: c.environment,
        sleep: (_) async {},
        gate: KisRateGate(Duration.zero, sleep: (_) async {}),
      ),
      clock: FakeClock(kst(2026, 12, 22, 9, 30)),
      keysStored: () => keysStored++,
    );
  });

  Future<ActionResult> verify([String kind = 'KIS_PAPER']) => acts.run(
    SettingsActionId.credentialVerify,
    args: <String, String>{'kind': kind},
  );

  Future<bool> stored() async {
    final KisCredentialRead r = await readKisCredentials(
      vault,
      KisKeySet.paper,
    );
    return r is KisCredentialsStored;
  }

  test('🔴 통과 = 토큰 → 잔고 → 금고 저장 → 칸 비움 · 결과 = 엔진 문구', () async {
    final ActionResult r = await verify();
    expect(r.level, UiLevel.ok);
    expect(r.headline, CredentialVerifyText.saved);
    expect(r.reasonCode, isNull);
    expect(r.retryable, false);
    expect(paths.first, '/oauth2/tokenP');
    expect(paths, hasLength(2));
    final KisCredentialRead read = await readKisCredentials(
      vault,
      KisKeySet.paper,
    );
    expect(read, isA<KisCredentialsStored>());
    final KisCredentials c = (read as KisCredentialsStored).credentials;
    expect(c.appKey, _key);
    expect(c.accountNo, '12345678');
    expect(src.cleared, 1);
    expect(await acts.watch(r.actionRunId).single, r);
  });

  test('🔴 531 — 금고에 저장했을 때만 알린다(거절 · 다시 검증 = 0)', () async {
    balance = () => _json(<String, String>{'rt_cd': '1', 'msg_cd': 'X'});
    await verify();
    expect((await stored(), keysStored), (false, 0));
    balance = () => _json(<String, Object>{
      'rt_cd': '0',
      'msg_cd': '20310000',
      'msg1': '모의투자 조회가 완료되었습니다.',
      'output1': <Object>[],
      'output2': <Object>[
        <String, String>{'prvs_rcdl_excc_amt': '10000000'},
      ],
    });
    expect((await verify()).headline, CredentialVerifyText.saved);
    expect((await stored(), keysStored), (true, 1));
    expect((await verify()).headline, CredentialVerifyText.reverified);
    expect(keysStored, 1);
  });

  test('🔴 칸 없음 · 덜 참(금고에도 키 없음) = 다른 문구(조치가 다르다) · 서버 0 · 금고 쓰기 0', () async {
    src.value = null;
    final ActionResult half = await verify();
    expect(half.level, UiLevel.act);
    expect(half.headline, CredentialVerifyText.incomplete);
    handoff.detach(KisKeySet.paper, src);
    final ActionResult none = await verify();
    expect(none.level, UiLevel.blocked);
    expect(none.headline, CredentialVerifyText.noField);
    expect(paths, isEmpty);
    expect(vault.calls.where((String c) => !c.startsWith('read:')), isEmpty);
  });

  test(
    '🔴 새 값 없음 + 금고에 키 = «다시 검증»(금고 키 · 저장 0 · 칸 비움 0 · 표본 문장) · 거절 = 키 거절',
    () async {
      await storeKisCredentials(vault, KisKeySet.paper, src.value!);
      final int writes = vault.calls
          .where((String c) => c.startsWith('write:'))
          .length;
      // 칸이 화면에 있지만 덜 참 → 금고 키로.
      src.value = null;
      final ActionResult again = await verify();
      expect(
        (again.level, again.headline, again.reasonCode),
        (UiLevel.info, CredentialVerifyText.reverified, null),
      );
      expect(paths, <String>['/oauth2/tokenP', paths.last]);
      expect(
        vault.calls.where((String c) => c.startsWith('write:')).length,
        writes,
      );
      expect(src.cleared, 0);
      // 칸이 화면에 없어도 금고 키로.
      handoff.detach(KisKeySet.paper, src);
      paths.clear();
      token = () => _json(<String, String>{
        'error_code': 'EGW00103',
        'error_description': '유효하지 않은 AppKey입니다.',
      }, 403);
      final ActionResult bad = await verify();
      expect(bad.headline, CredentialVerifyText.keyRejected);
      expect(bad.reasonCode, OnboardingResultCodes.credentialRejected);
    },
  );

  test(
    '🔴 앱키 거절 = CREDENTIAL_REJECTED · 다시 시도 없음 · 잔고 · 저장 0 · 칸 그대로',
    () async {
      token = () => _json(<String, String>{
        'error_code': 'EGW00103',
        'error_description': '유효하지 않은 AppKey입니다.',
      }, 403);
      final ActionResult r = await verify();
      expect(r.headline, CredentialVerifyText.keyRejected);
      expect(r.reasonCode, OnboardingResultCodes.credentialRejected);
      expect(r.retryable, false);
      expect(paths, <String>['/oauth2/tokenP']);
      expect(await stored(), false);
      expect(src.cleared, 0);
    },
  );

  test('🔴 토큰 1분 1회 = 원문 코드 · 다시 시도 가능', () async {
    token = () => _json(<String, String>{
      'error_code': 'EGW00133',
      'error_description': '접근토큰 발급 잠시 후 다시 시도하세요(1분당 1회)',
    }, 403);
    final ActionResult r = await verify();
    expect(r.level, UiLevel.blocked);
    expect(r.headline, CredentialVerifyText.rateLimited);
    expect(r.reasonCode, BrokerRawCodes.kisTokenRateLimited);
    expect(r.retryable, true);
    expect(await stored(), false);
  });

  test('🔴 닿지 못함 = 다시 시도 가능 · 저장 0', () async {
    token = () => throw http.ClientException('연결 실패');
    final ActionResult r = await verify();
    expect(r.headline, CredentialVerifyText.unreachable);
    expect(r.reasonCode, isNull);
    expect(r.retryable, true);
    expect(await stored(), false);
  });

  test('🔴 계좌 거절(잔고 업무 거절) = CREDENTIAL_REJECTED · 저장 0', () async {
    balance = () => _json(<String, String>{
      'rt_cd': '1',
      'msg_cd': 'OPSQ2000',
      'msg1': 'ERROR : INPUT_FIELD_NAME CANO',
    });
    final ActionResult r = await verify();
    expect(r.headline, CredentialVerifyText.accountRejected);
    expect(r.reasonCode, OnboardingResultCodes.credentialRejected);
    expect(r.retryable, false);
    expect(await stored(), false);
    expect(src.cleared, 0);
  });

  test('🔴 응답을 읽지 못함 = 다시 시도 가능 · 저장 0', () async {
    balance = () =>
        _json(<String, Object>{'rt_cd': '0', 'output1': <Object>[]});
    final ActionResult r = await verify();
    expect(r.headline, CredentialVerifyText.unreadable);
    expect(r.retryable, true);
    expect(await stored(), false);
  });

  test('🔴 금고 저장 실패 = 다시 시도 가능 · 칸 그대로', () async {
    vault.failWritesTo.add('kis.paper.app_secret');
    final ActionResult r = await verify();
    expect(r.headline, CredentialVerifyText.saveFailed);
    expect(r.retryable, true);
    expect(src.cleared, 0);
  });

  test('🔴 진행 중 두 번 누름 = 한 번 발급 · 같은 결과', () async {
    final Completer<void> gate = Completer<void>();
    final http.Response Function() t0 = token;
    final MockClient slow = MockClient((http.Request r) async {
      paths.add(r.url.path);
      if (r.url.path == '/oauth2/tokenP') {
        await gate.future;
        return t0();
      }
      return balance();
    });
    acts = OperatorSettingsActions(
      secrets: handoff,
      vault: vault,
      clientOf: (KisCredentials c) => KisRestClient(
        slow,
        c,
        environment: c.environment,
        sleep: (_) async {},
        gate: KisRateGate(Duration.zero, sleep: (_) async {}),
      ),
      clock: FakeClock(kst(2026, 12, 22, 9, 30)),
    );
    final Future<ActionResult> a = verify();
    final Future<ActionResult> b = verify();
    gate.complete();
    final List<ActionResult> both = await Future.wait(<Future<ActionResult>>[
      a,
      b,
    ]);
    expect(identical(both[0], both[1]), true);
    expect(paths.where((String p) => p == '/oauth2/tokenP'), hasLength(1));
    // 끝난 뒤 다시 누르면 새로 한다(칸이 비었고 금고에 키 = «다시 검증» · R129).
    expect((await verify()).headline, CredentialVerifyText.reverified);
  });

  test('🔴 아직 없는 세트 = 막힘 문구 · args 꼴 위반 = 오류 · 다른 동작 = 구현 없음', () async {
    // 🆕 R196 — 실전 · ISA 는 이제 엔진 세트 · 대사 전용 = 아직 없는 세트.
    final ActionResult live = await verify('KIS_RECONCILE');
    expect(live.headline, CredentialVerifyText.setNotYet);
    expect(paths, isEmpty);
    await expectLater(
      acts.run(SettingsActionId.credentialVerify),
      throwsArgumentError,
    );
    await expectLater(
      acts.run(
        SettingsActionId.credentialVerify,
        args: <String, String>{'kind': 'KIS_PAPER', 'app_key': _key},
      ),
      throwsArgumentError,
    );
    await expectLater(
      acts.run(SettingsActionId.runtimeEngineStart),
      throwsUnsupportedError,
    );
    await expectLater(acts.watch('ar_unknown'), emitsError(isA<StateError>()));
    expect(
      await readKisCredentials(vault, KisKeySet.paper),
      isA<KisCredentialsMissing>(),
    );
  });

  group('🆕 온보딩(R125) — 운영 방식 선택 · 키 검증 → 진척', () {
    late LedgerFiles files;
    late FakeClock clock;
    late MockClient net;
    late OperatorSettingsActions withSim;

    setUp(() {
      clock = FakeClock(kst(2026, 12, 1, 9, 0));
      files = openFiles(tempLedgerDir(), clock);
      net = MockClient((http.Request r) async {
        paths.add(r.url.path);
        return r.url.path == '/oauth2/tokenP' ? token() : balance();
      });
      withSim = OperatorSettingsActions(
        secrets: handoff,
        vault: vault,
        clientOf: (KisCredentials c) => KisRestClient(
          net,
          c,
          environment: c.environment,
          sleep: (_) async {},
          gate: KisRateGate(Duration.zero, sleep: (_) async {}),
        ),
        clock: clock,
        sim: files.sim,
      );
    });
    tearDown(() => files.close());

    Map<String, OnboardingStepFact> progress() =>
        SqliteOnboardingProgressStore(files.sim, clock: clock).facts();

    Future<ActionResult> select(String wire) => withSim.run(
      SettingsActionId.onboardingOperatingModeSelect,
      args: <String, String>{'operating_mode': wire},
    );

    test(
      '🔴 선택 = sim 파일 기록 · 표본 문장 · 다시 고르기 = 덮어씀 · 확정 뒤 = 거부(표본 문장 · 코드)',
      () async {
        final ActionResult a = await select('ADVISORY');
        expect(
          (a.level, a.headline, a.reasonCode),
          (UiLevel.ok, kOnboardingModeSelectedText, null),
        );
        final SqliteOnboardingStore st = SqliteOnboardingStore(
          files.sim,
          clock: clock,
        );
        expect(st.choice()?.operatingMode, OperatingMode.advisory);
        expect((await select('AUTO_TRADE')).level, UiLevel.ok);
        expect(st.choice()?.operatingMode, OperatingMode.autoTrade);
        files.sim.execute(
          'UPDATE onboarding_choice SET committed_at = ? WHERE id = 1',
          <Object?>[clock.nowUtc().toIso8601String()],
        );
        final ActionResult c = await select('ADVISORY');
        expect(
          (c.level, c.headline, c.reasonCode),
          (
            UiLevel.blocked,
            kOnboardingModeCommittedText,
            OnboardingResultCodes.choiceCommitted,
          ),
        );
        expect(st.choice()?.operatingMode, OperatingMode.autoTrade);
      },
    );

    test('🔴 args 꼴 위반 = 오류 · sim 없는 조립 = 구현 없음', () async {
      await expectLater(select('MANUAL'), throwsArgumentError);
      await expectLater(
        withSim.run(SettingsActionId.onboardingOperatingModeSelect),
        throwsArgumentError,
      );
      await expectLater(
        withSim.run(
          SettingsActionId.onboardingOperatingModeSelect,
          args: <String, String>{'operating_mode': 'ADVISORY', 'x': '1'},
        ),
        throwsArgumentError,
      );
      await expectLater(
        acts.run(
          SettingsActionId.onboardingOperatingModeSelect,
          args: <String, String>{'operating_mode': 'ADVISORY'},
        ),
        throwsUnsupportedError,
      );
    });

    test('🔴 키 검증 통과 = o_02 VERIFIED · 거절 = FAILED CREDENTIAL_REJECTED · 닿지 못함 = 기록 없음', () async {
      token = () => throw http.ClientException('연결 실패');
      await withSim.run(
        SettingsActionId.credentialVerify,
        args: <String, String>{'kind': 'KIS_PAPER'},
      );
      expect(progress(), isEmpty);
      token = () => _json(<String, String>{
        'error_code': 'EGW00103',
        'error_description': '유효하지 않은 AppKey입니다.',
      }, 403);
      await withSim.run(
        SettingsActionId.credentialVerify,
        args: <String, String>{'kind': 'KIS_PAPER'},
      );
      expect(progress()['o_02']?.state, StepState.failed);
      expect(
        progress()['o_02']?.failureReasonCode,
        OnboardingResultCodes.credentialRejected,
      );
      token = () => _json(<String, Object>{
        'access_token': 'eyFAKE-TOKEN',
        'token_type': 'Bearer',
        'expires_in': 86400,
      });
      final ActionResult ok = await withSim.run(
        SettingsActionId.credentialVerify,
        args: <String, String>{'kind': 'KIS_PAPER'},
      );
      expect(ok.level, UiLevel.ok);
      expect(progress()['o_02']?.state, StepState.verified);
      expect(progress()['o_02']?.failureReasonCode, isNull);
    });

    test('🔴 모의 운영 시작(R127) = 엔진 dryRunStart — 앞 조건 거부 = 엔진 문장 · 코드 그대로(바뀐 것 없음) · args = {} · sim 없음 = 구현 없음', () async {
      await select('AUTO_TRADE');
      final ActionResult r = await withSim.run(
        SettingsActionId.onboardingDryRunStart,
      );
      expect(r.level, UiLevel.blocked);
      expect(r.reasonCode, isNotNull);
      expect(r.reasonCode, isNot(OnboardingResultCodes.dryRunStartRolledBack));
      expect(r.headline, isNot(kOnboardingDryRunRolledBackText));
      expect(
        SqliteOnboardingStore(files.sim, clock: clock).choice()?.committed,
        false,
      );
      await expectLater(
        withSim.run(
          SettingsActionId.onboardingDryRunStart,
          args: <String, String>{'x': '1'},
        ),
        throwsArgumentError,
      );
      await expectLater(
        acts.run(SettingsActionId.onboardingDryRunStart),
        throwsUnsupportedError,
      );
    });

    test(
      '🆕 R158 — 확정 계층 B 카드 = 모의 개시(가상 초기금) 뒤 «DRY_RUN 시작» 이 커밋된다',
      () async {
        await select('AUTO_TRADE');
        final CommandReceipt opened =
            await OperatorCommandApi(
              OperatorRuntime(
                files: files,
                clock: clock,
                deviceId: '3f2b8c1e-9a4d-4b6f-8e2a-1c5d7f9b0a3e',
                humanDecision: P0sHumanDecision(
                  inputs: P0sHumanInputs(
                    aSymbol: '229200',
                    accountByStrategy: const <String, String>{
                      'P0S_A': 'isa',
                      'P0S_B': 'pension',
                      'P0S_C': 'general',
                      'P0S_POT': 'isa',
                    },
                  ),
                  accountLabels: const <String, String>{
                    'isa': 'ISA',
                    'pension': '연금저축',
                    'general': '일반 위탁',
                  },
                  decisionRef: 'R153',
                ),
              ),
            ).submitSelfReportBalance(
              const SelfReportSubmission(
                purpose: SelfReportPurpose.simOpening,
                input: SelfReportInput(cashKrwText: '10,000,000'),
                declaredComplete: true,
              ),
            );
        expect(opened.state, CommandState.executed, reason: opened.stateLabel);
        final ActionResult r = await withSim.run(
          SettingsActionId.onboardingDryRunStart,
        );
        expect(r.level, UiLevel.ok, reason: r.headline);
        expect(r.reasonCode, isNull);
        expect(r.headline, kOnboardingDryRunStartedText);
        expect(
          SqliteOnboardingStore(files.sim, clock: clock).choice()?.committed,
          isTrue,
        );
      },
    );

    test('🆕 R160 — S10 무결성 자가진단 = 엔진 정본 자가 대조 · 결과 = 엔진 문장 · 기록 1행 · args = {} · 원장 없음 = 오류', () async {
      Database? book = files.sim;
      final OperatorSettingsActions withBook = OperatorSettingsActions(
        secrets: handoff,
        vault: vault,
        clientOf: (KisCredentials c) =>
            KisRestClient(net, c, environment: c.environment),
        clock: clock,
        sim: files.sim,
        ledger: () => book,
      );
      final ActionResult r = await withBook.run(
        SettingsActionId.selftestIntegrityRun,
      );
      expect(r.id, SettingsActionId.selftestIntegrityRun);
      expect(r.level, UiLevel.ok, reason: r.headline);
      expect(r.headline, '장부 자가 진단에서 이상이 없습니다.');
      expect(r.reasonCode, isNull);
      expect(
        files.sim
            .select(
              "SELECT COUNT(*) AS n FROM reconciliation_log WHERE action_taken = 'INTEGRITY_OK'",
            )
            .first['n'],
        1,
      );
      expect(await withBook.watch(r.actionRunId).first, r);
      await expectLater(
        withBook.run(
          SettingsActionId.selftestIntegrityRun,
          args: <String, String>{'x': '1'},
        ),
        throwsArgumentError,
      );
      book = null;
      await expectLater(
        withBook.run(SettingsActionId.selftestIntegrityRun),
        throwsStateError,
      );
      await expectLater(
        withSim.run(SettingsActionId.selftestIntegrityRun),
        throwsUnsupportedError,
      );
    });

    test('🔴 금고 키 «다시 검증»(R129) 통과도 o_02 VERIFIED 로 적는다', () async {
      await storeKisCredentials(vault, KisKeySet.paper, src.value!);
      handoff.detach(KisKeySet.paper, src);
      final ActionResult r = await withSim.run(
        SettingsActionId.credentialVerify,
        args: <String, String>{'kind': 'KIS_PAPER'},
      );
      expect(r.headline, CredentialVerifyText.reverified);
      expect(progress()['o_02']?.state, StepState.verified);
    });

    test('🔴 계좌 거절도 FAILED CREDENTIAL_REJECTED', () async {
      balance = () => _json(<String, String>{
        'rt_cd': '1',
        'msg_cd': 'OPSQ2000',
        'msg1': 'ERROR : INPUT_FIELD_NAME CANO',
      });
      await withSim.run(
        SettingsActionId.credentialVerify,
        args: <String, String>{'kind': 'KIS_PAPER'},
      );
      expect(progress()['o_02']?.state, StepState.failed);
    });
  });

  group('🆕 R196(207 ⓑ) — 실전 세트 검증 = 조회만 · 실전 서버 · 키 검증 기록(지금 원장)', () {
    late LedgerFiles files;
    late List<Uri> urls;
    late List<String?> trs;
    late _Src liveSrc;
    late OperatorSettingsActions withLedger;
    late bool ledgerOn;
    late RunMode mode;
    late KisRestClient Function(KisCredentials c) liveClient;

    setUp(() {
      files = openFiles(tempLedgerDir(), FakeClock(kst(2026, 12, 22, 9, 30)));
      urls = <Uri>[];
      trs = <String?>[];
      ledgerOn = true;
      mode = RunMode.simInternal;
      liveSrc = _Src()
        ..value = KisCredentials(
          environment: KisEnvironment.live,
          appKey: _key,
          appSecret: _secret,
          accountNo: '87654321',
          productCode: '01',
        );
      handoff.attach(KisKeySet.live, liveSrc);
      final MockClient net = MockClient((http.Request r) async {
        urls.add(r.url);
        trs.add(r.headers['tr_id']);
        return r.url.path == '/oauth2/tokenP' ? token() : balance();
      });
      liveClient = (KisCredentials c) => KisRestClient(
        net,
        c,
        environment: c.environment,
        sleep: (_) async {},
        gate: KisRateGate(Duration.zero, sleep: (_) async {}),
      );
      withLedger = OperatorSettingsActions(
        secrets: handoff,
        vault: vault,
        clientOf: liveClient,
        clock: FakeClock(kst(2026, 12, 22, 9, 30)),
        ledger: () => ledgerOn ? files.sim : null,
        runMode: () => mode,
      );
    });
    tearDown(() => files.close());

    Future<ActionResult> live([String kind = 'KIS_LIVE']) => withLedger.run(
      SettingsActionId.credentialVerify,
      args: <String, String>{'kind': kind},
    );

    List<String> registry() => <String>[
      for (final CredentialHealthRecord r in credentialRecordsOf(files.sim))
        '${r.kind}:${r.health}',
    ];

    test('🔴 통과 = 실전 서버 · 실전 잔고 TR(조회만) · 저장 · 기록 OK(kis_live)', () async {
      final ActionResult r = await live();
      expect((r.headline, r.reasonCode), (CredentialVerifyText.saved, null));
      expect(
        <String>{for (final Uri u in urls) u.host},
        <String>{'openapi.koreainvestment.com'},
      );
      expect(
        <String>[for (final Uri u in urls) u.path],
        <String>[
          '/oauth2/tokenP',
          '/uapi/domestic-stock/v1/trading/inquire-balance',
        ],
      );
      expect(trs.last, 'TTTC8434R');
      expect(
        await readKisCredentials(vault, KisKeySet.live),
        isA<KisCredentialsStored>(),
      );
      expect(registry(), <String>['KIS_LIVE:OK']);
      expect(
        files.sim
            .select('SELECT alias, keystore_ref FROM credential_registry')
            .single
            .values,
        <Object?>['kis_live', 'kis.live'],
      );
    });

    // 🔴 🆕 R483(미결 692 ⓓ) — 검증은 서버 답을 기다린다 · 그 사이 실전 확정이 끝나면 모의 장부는 닫혀 있다(K347 — 닫힌 장부 = 쓰기 0).
    for (final (String what, bool passes) in <(String, bool)>[
      ('통과', true),
      ('거절', false),
    ]) {
      for (final KisKeySet set in <KisKeySet>[
        KisKeySet.live,
        KisKeySet.paper,
      ]) {
        test(
          '🔴 🆕 R483 — 검증하는 사이 모의 장부가 닫히면 $what 기록을 적지 않는다(${set.wire}) · 결과 글 · 저장은 그대로',
          () async {
            final FakeClock at = FakeClock(kst(2026, 12, 22, 9, 30));
            final http.Response Function() pass = balance;
            int? closedAt;
            int changes() =>
                files.sim.select('SELECT total_changes() AS n').first['n']!
                    as int;
            balance = () {
              writeSimMode(files.sim, at, committed: OperatingMode.autoTrade);
              SqliteModeStore(
                files.sim,
                LedgerFile.sim,
                clock: at,
              ).close(decisionId: 'D-LIVE');
              closedAt = changes();
              return passes
                  ? pass()
                  : _json(<String, String>{
                      'rt_cd': '1',
                      'msg_cd': 'OPSQ2000',
                      'msg1': 'ERROR : INPUT_FIELD_NAME CANO',
                    });
            };
            final ActionResult r =
                await OperatorSettingsActions(
                  secrets: handoff,
                  vault: vault,
                  clientOf: liveClient,
                  clock: at,
                  sim: files.sim,
                  ledger: () => files.sim,
                  runMode: () => mode,
                ).run(
                  SettingsActionId.credentialVerify,
                  args: <String, String>{'kind': set.wire},
                );
            expect(closedAt, isNotNull);
            expect(changes(), closedAt);
            expect(registry(), isEmpty);
            expect(
              SqliteOnboardingProgressStore(files.sim, clock: at).facts(),
              isEmpty,
            );
            final bool live = set == KisKeySet.live;
            expect(
              r.headline,
              passes
                  ? CredentialVerifyText.saved
                  : live
                  ? CredentialVerifyText.accountRejectedLive
                  : CredentialVerifyText.accountRejected,
            );
            expect(
              await readKisCredentials(vault, set),
              passes
                  ? isA<KisCredentialsStored>()
                  : isA<KisCredentialsMissing>(),
            );
          },
        );
      }
    }

    test('🔴 계좌 거절 = 실전 글자 · 기록 INVALID · 저장 0 · ISA = kis_isa', () async {
      balance = () => _json(<String, String>{
        'rt_cd': '1',
        'msg_cd': 'OPSQ2000',
        'msg1': 'ERROR : INPUT_FIELD_NAME CANO',
      });
      final _Src isaSrc = _Src()
        ..value = KisCredentials(
          environment: KisEnvironment.live,
          appKey: _key,
          appSecret: _secret,
          accountNo: '11223344',
          productCode: '01',
        );
      handoff.attach(KisKeySet.isa, isaSrc);
      final ActionResult r = await live('KIS_ISA');
      expect(
        (r.headline, r.reasonCode),
        (
          CredentialVerifyText.accountRejectedLive,
          OnboardingResultCodes.credentialRejected,
        ),
      );
      expect(registry(), <String>['KIS_ISA:INVALID']);
      expect(
        await readKisCredentials(vault, KisKeySet.isa),
        isA<KisCredentialsMissing>(),
      );
      expect(
        files.sim.select('SELECT alias FROM credential_registry').single.values,
        <Object?>['kis_isa'],
      );
    });

    test('실전 서버에 닿지 못함 · 응답을 읽지 못함 = 실전 글자 · 기록 0', () async {
      token = () => throw http.ClientException('연결 실패');
      expect((await live()).headline, CredentialVerifyText.unreachableLive);
      token = () => _json(<String, Object>{
        'access_token': 'eyFAKE-TOKEN',
        'token_type': 'Bearer',
        'expires_in': 86400,
      });
      balance = () =>
          _json(<String, Object>{'rt_cd': '0', 'output1': <Object>[]});
      expect((await live()).headline, CredentialVerifyText.unreadableLive);
      expect(registry(), isEmpty);
    });

    test('토큰 거절 = 기록 INVALID · 화면 원장 없음 = 기록 0(결과 글자는 그대로)', () async {
      token = () => _json(<String, String>{
        'error_description': '유효하지 않은 AppKey입니다.',
        'error_code': 'EGW00103',
      }, 403);
      ledgerOn = false;
      expect((await live()).headline, CredentialVerifyText.keyRejected);
      expect(registry(), isEmpty);
      ledgerOn = true;
      expect((await live()).headline, CredentialVerifyText.keyRejected);
      expect(registry(), <String>['KIS_LIVE:INVALID']);
    });

    group('🔴 토큰 서버의 장애는 키 거절이 아니다(미결 582 ⓑ)', () {
      final Map<String, http.Response Function()> down =
          <String, http.Response Function()>{
            '503 점검 화면': () => http.Response('<html>maintenance</html>', 503),
            '500 + 오류 코드 꼴': () => _json(<String, String>{
              'error_code': 'EGW00500',
              'error_description': 'server error',
            }, 500),
            '200 인데 JSON 아님': () =>
                http.Response('<html>maintenance</html>', 200),
            '200 인데 토큰 칸이 없음': () => _json(<String, String>{}),
            '403 인데 JSON 아님': () => http.Response('<html>blocked</html>', 403),
          };
      for (final MapEntry<String, http.Response Function()> d in down.entries) {
        test('${d.key} = 닿지 못함 · 멀쩡한 금고 키의 기록 OK 그대로', () async {
          expect((await live()).headline, CredentialVerifyText.saved);
          liveSrc.value = null;
          token = d.value;
          final ActionResult r = await live();
          expect(
            (r.headline, r.reasonCode, r.retryable),
            (CredentialVerifyText.unreachableLive, null, true),
          );
          expect(registry(), <String>['KIS_LIVE:OK']);
        });
      }

      test('증권사가 까닭을 적어 거절한 것(4xx + 오류 코드)만 = 키 거절', () async {
        expect((await live()).headline, CredentialVerifyText.saved);
        liveSrc.value = null;
        token = () => _json(<String, String>{
          'error_description': '유효하지 않은 AppKey입니다.',
          'error_code': 'EGW00103',
        }, 403);
        expect((await live()).headline, CredentialVerifyText.keyRejected);
        expect(registry(), <String>['KIS_LIVE:INVALID']);
      });
    });

    test('금고 키 다시 검증(칸 비움) = 기록 OK · 모의 세트 검증 = 기록 0', () async {
      expect((await live()).headline, CredentialVerifyText.saved);
      liveSrc.value = null;
      expect((await live()).headline, CredentialVerifyText.reverified);
      expect(registry(), <String>['KIS_LIVE:OK']);
      final ActionResult p = await withLedger.run(
        SettingsActionId.credentialVerify,
        args: const <String, String>{'kind': 'KIS_PAPER'},
      );
      expect(p.headline, CredentialVerifyText.saved);
      expect(registry(), <String>['KIS_LIVE:OK']);
    });

    KisCredentials other() => KisCredentials(
      environment: KisEnvironment.live,
      appKey: 'PSOTHERAPPKEY000000000002',
      appSecret: _secret,
      accountNo: '87654321',
      productCode: '01',
    );

    Future<String> vaultKey() async => ((await readKisCredentials(
      vault,
      KisKeySet.live,
    )) as KisCredentialsStored).credentials.appKey;

    test('🆕 A-5(미결 233 ⓑ) — 금고에 멀쩡한 키(기록 OK)가 있을 때 새로 붙여넣은 키가 거절되면 = 금고 키 기록 그대로 OK · 금고 키 그대로', () async {
      expect((await live()).headline, CredentialVerifyText.saved);
      expect(registry(), <String>['KIS_LIVE:OK']);
      // 앱키 거절(draft).
      liveSrc.value = other();
      token = () => _json(<String, String>{
        'error_description': '유효하지 않은 AppKey입니다.',
        'error_code': 'EGW00103',
      }, 403);
      expect((await live()).headline, CredentialVerifyText.keyRejected);
      expect(registry(), <String>['KIS_LIVE:OK']);
      expect(await vaultKey(), _key);
      // 계좌 거절(draft).
      token = () => _json(<String, Object>{
        'access_token': 'eyFAKE-TOKEN',
        'token_type': 'Bearer',
        'expires_in': 86400,
      });
      balance = () => _json(<String, String>{
        'rt_cd': '1',
        'msg_cd': 'OPSQ2000',
        'msg1': 'ERROR : INPUT_FIELD_NAME CANO',
      });
      liveSrc.value = other();
      expect((await live()).headline, CredentialVerifyText.accountRejectedLive);
      expect(registry(), <String>['KIS_LIVE:OK']);
      expect(await vaultKey(), _key);
      // 🔴 금고 키 «다시 검증»(칸 비움)의 거절만 = INVALID(그 키가 거절됐다).
      liveSrc.value = null;
      expect((await live()).headline, CredentialVerifyText.accountRejectedLive);
      expect(registry(), <String>['KIS_LIVE:INVALID']);
    });

    test('🆕 R262 A-2(미결 233 ⓐ) — 실전 칸 draft 상품코드 ≠ 01 = 서버 0 · 저장 0 · 기록 0 · 실전 글자 · ISA 칸은 상품코드를 보지 않는다', () async {
      liveSrc.value = KisCredentials(
        environment: KisEnvironment.live,
        appKey: _key,
        appSecret: _secret,
        accountNo: '87654321',
        productCode: '22',
      );
      final ActionResult r = await live();
      expect(
        (r.headline, r.level, r.reasonCode),
        (CredentialVerifyText.productNotGeneralLive, UiLevel.act, null),
      );
      expect(urls, isEmpty);
      expect(
        await readKisCredentials(vault, KisKeySet.live),
        isA<KisCredentialsMissing>(),
      );
      expect(registry(), isEmpty);
      expect(liveSrc.cleared, 0);
      final _Src isaSrc = _Src()
        ..value = KisCredentials(
          environment: KisEnvironment.live,
          appKey: _key,
          appSecret: _secret,
          accountNo: '11223344',
          productCode: '22',
        );
      handoff.attach(KisKeySet.isa, isaSrc);
      expect((await live('KIS_ISA')).headline, CredentialVerifyText.saved);
    });

    test('🆕 R387(01 §66) — 연금저축 칸 = 22 만 · 통과 = 제 칸 · 제 기록(kis_pension) · 조회 계좌 = 그 번호 그대로 · 위탁 칸 · 기록 0', () async {
      final _Src src = _Src()
        ..value = KisCredentials(
          environment: KisEnvironment.live,
          appKey: _key,
          appSecret: _secret,
          accountNo: '65432109',
          productCode: '01',
        );
      handoff.attach(KisKeySet.pension, src);
      final ActionResult no = await live('KIS_PENSION');
      expect(
        (no.headline, no.level, no.reasonCode),
        (CredentialVerifyText.productNotPension, UiLevel.act, null),
      );
      expect(urls, isEmpty);
      expect(registry(), isEmpty);
      expect(src.cleared, 0);
      expect(
        await readKisCredentials(vault, KisKeySet.pension),
        isA<KisCredentialsMissing>(),
      );
      src.value = KisCredentials(
        environment: KisEnvironment.live,
        appKey: _key,
        appSecret: _secret,
        accountNo: '65432109',
        productCode: '22',
      );
      expect((await live('KIS_PENSION')).headline, CredentialVerifyText.saved);
      expect(
        (
          urls.last.queryParameters['CANO'],
          urls.last.queryParameters['ACNT_PRDT_CD'],
        ),
        ('65432109', '22'),
      );
      expect(registry(), <String>['KIS_PENSION:OK']);
      expect(
        files.sim
            .select('SELECT alias, keystore_ref FROM credential_registry')
            .single
            .values,
        <Object?>['kis_pension', 'kis.pension'],
      );
      expect(
        await readKisCredentials(vault, KisKeySet.live),
        isA<KisCredentialsMissing>(),
      );
    });

    test('🆕 A-5 — 금고를 못 열어 금고 키가 있는지 모르면 = draft 거절은 기록을 바꾸지 않는다(멀쩡한 키를 INVALID 로 만들지 않는다)', () async {
      expect((await live()).headline, CredentialVerifyText.saved);
      vault.failReadsOf.add('kis.live.app_key');
      liveSrc.value = other();
      token = () => _json(<String, String>{
        'error_description': '유효하지 않은 AppKey입니다.',
        'error_code': 'EGW00103',
      }, 403);
      expect((await live()).headline, CredentialVerifyText.keyRejected);
      expect(registry(), <String>['KIS_LIVE:OK']);
    });

    group('🔴 🆕 R464(미결 691) — 통과한 키를 다른 키로 바꾼다', () {
      test('칸을 일부만 채우고 누르면 = 다 붙이라고 말한다(금고 키를 대신 검증하고 «바뀐 내용 없음»이라 하지 않는다) · 서버 0 · 저장 0', () async {
        expect((await live()).headline, CredentialVerifyText.saved);
        handoff.attach(KisKeySet.live, _HalfSrc());
        urls.clear();
        final ActionResult half = await live();
        expect(
          (half.level, half.headline),
          (UiLevel.act, CredentialVerifyText.incomplete),
        );
        expect(urls, isEmpty);
        expect(await vaultKey(), _key);
        // 하나도 안 붙였으면 전과 같다(금고 키 «다시 검증»).
        handoff.attach(KisKeySet.live, _HalfSrc()..started = false);
        expect((await live()).headline, CredentialVerifyText.reverified);
      });

      test('새 키를 저장하다 실패하면 = 앞의 키로 되돌려 놓는다 · 기록 OK 그대로', () async {
        final _OnceVault once = _OnceVault();
        final OperatorSettingsActions a = OperatorSettingsActions(
          secrets: handoff,
          vault: once,
          clientOf: liveClient,
          clock: FakeClock(kst(2026, 12, 22, 9, 30)),
          ledger: () => files.sim,
          runMode: () => mode,
        );
        Future<ActionResult> press() => a.run(
          SettingsActionId.credentialVerify,
          args: const <String, String>{'kind': 'KIS_LIVE'},
        );
        expect((await press()).headline, CredentialVerifyText.saved);
        liveSrc.value = other();
        once.failOnce = 'kis.live.app_secret';
        final ActionResult r = await press();
        expect(
          (r.headline, r.retryable),
          (CredentialVerifyText.saveFailed, true),
        );
        final KisCredentialRead back = await readKisCredentials(
          once,
          KisKeySet.live,
        );
        expect((back as KisCredentialsStored).credentials.appKey, _key);
        expect(registry(), <String>['KIS_LIVE:OK']);
        // 붙여넣은 값은 칸에 남아 있다 → 다시 누르면 새 키로 바뀐다.
        expect((await press()).headline, CredentialVerifyText.saved);
        final KisCredentialRead now = await readKisCredentials(
          once,
          KisKeySet.live,
        );
        expect(
          (now as KisCredentialsStored).credentials.appKey,
          other().appKey,
        );
      });

      test('되돌리기까지 실패하면(금고 고장) = 저장 실패로 말한다 · 반쪽 키를 «있는 키»로 읽지 않는다 → 금고가 돌아오면 그대로 다시 저장', () async {
        final _OnceVault bad = _OnceVault();
        final OperatorSettingsActions a = OperatorSettingsActions(
          secrets: handoff,
          vault: bad,
          clientOf: liveClient,
          clock: FakeClock(kst(2026, 12, 22, 9, 30)),
          ledger: () => files.sim,
          runMode: () => mode,
        );
        Future<ActionResult> press() => a.run(
          SettingsActionId.credentialVerify,
          args: const <String, String>{'kind': 'KIS_LIVE'},
        );
        expect((await press()).headline, CredentialVerifyText.saved);
        liveSrc.value = other();
        bad.broken = true;
        expect((await press()).headline, CredentialVerifyText.saveFailed);
        expect(
          await readKisCredentials(bad, KisKeySet.live),
          isNot(isA<KisCredentialsStored>()),
        );
        bad.broken = false;
        expect((await press()).headline, CredentialVerifyText.saved);
        expect(
          await readKisCredentials(bad, KisKeySet.live),
          isA<KisCredentialsStored>(),
        );
      });

      // 새 키의 검증이 어떻게 실패하든 앞의 키와 기록은 그대로다.
      http.Response goodToken() => _json(<String, Object>{
        'access_token': 'eyFAKE-TOKEN',
        'token_type': 'Bearer',
        'expires_in': 86400,
      });
      final Map<
        String,
        ({
          http.Response Function() token,
          http.Response Function()? balance,
          String headline,
        })
      >
      failures =
          <
            String,
            ({
              http.Response Function() token,
              http.Response Function()? balance,
              String headline,
            })
          >{
            '앱키 거절': (
              token: () => _json(<String, String>{
                'error_description': '유효하지 않은 AppKey입니다.',
                'error_code': 'EGW00103',
              }, 403),
              balance: null,
              headline: CredentialVerifyText.keyRejected,
            ),
            '계좌 거절': (
              token: goodToken,
              balance: () => _json(<String, String>{
                'rt_cd': '1',
                'msg_cd': 'OPSQ2000',
                'msg1': 'ERROR : INPUT_FIELD_NAME CANO',
              }),
              headline: CredentialVerifyText.accountRejectedLive,
            ),
            '연결 실패': (
              token: () => throw http.ClientException('연결 실패'),
              balance: null,
              headline: CredentialVerifyText.unreachableLive,
            ),
            '잔고를 읽지 못함': (
              token: goodToken,
              balance: () =>
                  _json(<String, Object>{'rt_cd': '0', 'output1': <Object>[]}),
              headline: CredentialVerifyText.unreadableLive,
            ),
          };
      for (final MapEntry<
            String,
            ({
              http.Response Function() token,
              http.Response Function()? balance,
              String headline,
            })
          >
          f
          in failures.entries) {
        test('새 키가 ${f.key} = 앞의 키 · 기록 OK 그대로 · 붙여넣은 값도 칸에 남는다', () async {
          expect((await live()).headline, CredentialVerifyText.saved);
          final int cleared = liveSrc.cleared;
          liveSrc.value = other();
          token = f.value.token;
          balance = f.value.balance ?? balance;
          expect((await live()).headline, f.value.headline);
          expect(await vaultKey(), _key);
          expect(registry(), <String>['KIS_LIVE:OK']);
          expect(liveSrc.cleared, cleared);
        });
      }

      test('다른 카드와 같은 계좌 = 저장한다(거절하지 않는다) · 그 카드 이름을 WATCH 로 말한다 · 실전 모드 = 전과 같은 글', () async {
        expect((await live()).headline, CredentialVerifyText.saved);
        final _Src isa = _Src();
        handoff.attach(KisKeySet.isa, isa);
        KisCredentials same() => KisCredentials(
          environment: KisEnvironment.live,
          appKey: _key,
          appSecret: _secret,
          accountNo: '87654321',
          productCode: '01',
        );
        isa.value = same();
        final ActionResult r = await live('KIS_ISA');
        expect((r.level, r.reasonCode), (UiLevel.watch, null));
        expect(
          r.headline,
          CredentialVerifyText.savedSameAccount(<String>[
            LiveCredentialTexts.kindLabel(CredentialKindCodes.kisLive),
          ]),
        );
        expect(isa.cleared, 1);
        expect(registry(), <String>['KIS_ISA:OK', 'KIS_LIVE:OK']);
        // 번호 · 키는 결과 글에 없다.
        for (final String bad in <String>['87654321', _key, _secret]) {
          expect(r.headline, isNot(contains(bad)));
        }
        mode = RunMode.live;
        isa.value = same();
        expect((await live('KIS_ISA')).headline, CredentialVerifyText.saved);
      });
    });
  });
}
