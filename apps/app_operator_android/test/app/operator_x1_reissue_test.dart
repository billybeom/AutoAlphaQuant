// 🆕 R367(설계 13 §8 R367 · 01 §8 미결 439) — X1 비상 재발급 칸 동작: 확인 → 금고 저장 → 기록 = 금고 값의 지문(실 SQLite · 실 설정 동작 ·
// 가짜 KIS · GitHub · healthchecks).
//
// 🔵 잡는 것: ① 차례 = 엔진 규칙 ② 빈 칸 = 망 0 · 저장 0(🔴 금고의 옛 KIS 키를 다시 확인하지 않는다) ③ 🔴 옛 값 = KEY_REUSED 글자 ·
//    망 0 · 저장 0 ④ KIS · GitHub · 감시 = 확인 통과 뒤 금고 → 칸 비움 → «새 값 있음» → 기록 = 새 지문 → 430 확인이 늘 맞음 ⑤ 🔴 스냅숏이
//    없으면 금고를 바꾸기 앞에 둔다 · 둘 수 없으면 저장 0 ⑥ 확인 거부 · 금고 실패 = 저장 0 · 칸 그대로 ⑦ 감시 = 온보딩 진척 0 · 잡 체크 0 ·
//    운영 방식을 고르기 전에도 된다 ⑧ 🔴 결과 · `toString` 에 값 0 ⑨ 셸 슬롯 = 차례 항목의 칸 · 설정 동작 없음 · 다 받음 = 자리 부재.
// 🔴 시험 키 · 토큰은 이어 붙여 만든다(저장소에 키 꼴 리터럴 0 · 실 호출 0).

import 'dart:convert';
import 'dart:io' show Directory, File;
import 'dart:math' show Random;

import 'package:app_operator_android/app/operator_migration.dart';
import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_settings_actions.dart'
    show CredentialVerifyText;
import 'package:app_operator_android/app/operator_shell.dart';
import 'package:app_operator_android/app/operator_x1_reissue.dart';
import 'package:app_operator_android/app/operator_x1_scan.dart'
    show X1ScanOutcome;
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/safety/x1_reissue_field.dart';
import 'package:app_operator_android/secret/github_archive_connect_field.dart';
import 'package:app_operator_android/secret/healthchecks_connect_field.dart';
import 'package:app_operator_android/secret/kis_key_set_field.dart';
import 'package:app_operator_android/secret/secret_handoff.dart';
import 'package:broker_gateway/broker_gateway.dart'
    show KisCredentials, KisEnvironment, KisKeySet;
import 'package:core_engine/core_engine.dart'
    show
        ReissueItem,
        SecretId,
        TrustedClock,
        X1ReissueRecord,
        X1ScreenTexts,
        kOnboardingTestCheck,
        secretFingerprint;
import 'package:core_engine/testing.dart' show MemorySecretVault;
import 'package:data_sync/data_sync.dart'
    show
        GithubArchiveOnboarding,
        GithubArchiveRepoFile,
        HealthchecksOnboarding,
        SqliteOnboardingProgressStore,
        SqliteX1EmergencyStore;
import 'package:domain_contracts/domain_contracts.dart'
    show
        SafetyActionId,
        StepState,
        UiLevel,
        X1RecoveryVm,
        X1ReissueResultCodes,
        X1ReissueRow,
        X1SlotIds;
import 'package:flutter/material.dart' hide StepState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../engine/support.dart';

const String _run = 'rec-2027-02-10-1';
const String _decision = 'X1EMG-1';
const String _repo = 'aaq-owner/aaq-archive';
final String _oldKis = 'PS${'k' * 34}';
final String _newKis = 'PS${'n' * 34}';
final String _oldPing = 'pk${'O' * 10}${'1' * 10}';
final String _newPing = 'pk${'Q' * 10}${'7' * 10}';
final String _api = 'ak${'R' * 15}${'3' * 15}';
final String _oldToken = 'github_pat_${'W' * 22}_${'9' * 59}';
final String _newToken = 'github_pat_${'R' * 22}_${'3' * 59}';

class _Trusted implements TrustedClock {
  @override
  DateTime? trustedNowUtc() => DateTime.utc(2027, 2, 10, 1);
}

class _Kis implements KisDraftSource {
  _Kis(String? key) : value = key == null ? null : _creds(key);
  KisCredentials? value;
  static KisCredentials _creds(String key) => KisCredentials(
    environment: KisEnvironment.live,
    appKey: key,
    appSecret: 's' * 40,
    accountNo: '12345678',
    productCode: '01',
  );
  @override
  KisCredentials? current() => value;
  @override
  void clear() => value = null;
}

class _Hc implements HealthchecksDraftSource {
  _Hc(this.api, this.ping);
  String? api;
  String? ping;
  @override
  ({String? apiKey, String? pingKey}) current() => (apiKey: api, pingKey: ping);
  @override
  void clear() => api = ping = null;
}

class _Gh implements GithubArchiveDraftSource {
  _Gh(this.repo, this.token);
  String? repo;
  String? token;
  @override
  ({String? repo, String? token}) current() => (repo: repo, token: token);
  @override
  void clear() => repo = token = null;
}

void main() {
  tearDownAll(deleteTempDirs);
  late FakeClock clock;
  late LedgerFiles files;
  late String markers;
  late MemorySecretVault vault;
  late GithubArchiveRepoFile repoFile;
  late List<String> kisCalls;
  late List<String> ghCalls;
  late List<String> hcCalls;
  late bool kisOk;

  http.Response json(Object body, [int code = 200]) => http.Response.bytes(
    utf8.encode(jsonEncode(body)),
    code,
    headers: <String, String>{'content-type': 'application/json'},
  );

  Future<http.Response> kis(http.Request r) async {
    kisCalls.add(r.url.path);
    if (r.url.path == '/oauth2/tokenP') {
      return kisOk
          ? json(<String, Object>{
              'access_token': 'eyFAKE',
              'token_type': 'Bearer',
              'expires_in': 86400,
            })
          : json(<String, Object>{'error_code': 'EGW00103'}, 403);
    }
    return json(<String, Object>{
      'rt_cd': '0',
      'msg_cd': '20310000',
      'msg1': 'ok',
      'output': <String, String>{'ord_psbl_cash': '1000000'},
      'output1': <Object>[],
      'output2': <Object>[
        <String, String>{'prvs_rcdl_excc_amt': '1000000'},
      ],
    });
  }

  Future<http.Response> github(http.Request r) async {
    final String p = r.url.pathSegments.skip(3).join('/');
    ghCalls.add('${r.method} $p');
    if (r.headers['Authorization'] != 'Bearer $_newToken') {
      return json(<String, Object?>{'message': 'Bad credentials'}, 401);
    }
    return switch ((r.method, p)) {
      ('GET', '') => json(<String, Object?>{
        'private': true,
        'default_branch': 'main',
      }),
      ('GET', 'git/ref/heads/main') => json(<String, Object?>{
        'object': <String, Object?>{'sha': 'c0'},
      }),
      ('POST', 'git/commits') => json(<String, Object?>{'sha': 'c1'}, 201),
      ('PATCH', _) => json(<String, Object?>{}),
      _ => json(<String, Object?>{
        'tree': <String, Object?>{'sha': 'tree-c0'},
      }),
    };
  }

  Map<String, Object?> hcRow(String slug) => <String, Object?>{
    'name': slug,
    'slug': slug,
    'status': 'new',
    'uuid': '${'a' * 8}-${'b' * 4}-4${'c' * 3}-8${'d' * 3}-${'e' * 12}',
  };

  http.Response hcPing(List<String> seg) {
    hcCalls.add('PING ${seg[1]}');
    return http.Response('OK', seg[0] == _newPing ? 200 : 404);
  }

  http.Response hcPause() {
    hcCalls.add('PAUSE');
    return json(hcRow('sim-auto-$kOnboardingTestCheck'));
  }

  http.Response hcEnsure(String body) {
    final String slug =
        (jsonDecode(body) as Map<String, Object?>)['slug']! as String;
    hcCalls.add('ENSURE $slug');
    return json(hcRow(slug), 201);
  }

  Future<http.Response> healthchecks(http.Request r) async {
    final List<String> seg = r.url.pathSegments
        .where((String s) => s.isNotEmpty)
        .toList();
    return switch ((r.url.host, r.method, seg.last)) {
      ('hc-ping.com', _, _) => hcPing(seg),
      (_, 'GET', _) => json(<String, Object?>{
        'checks': <Object?>[
          for (final String s in r.url.queryParameters.values) hcRow(s),
        ],
      }),
      (_, _, 'pause') => hcPause(),
      _ => hcEnsure(r.body),
    };
  }

  OperatorRuntime runtime({bool settings = true}) => OperatorRuntime(
    files: files,
    clock: clock,
    trusted: _Trusted(),
    deviceId: 'dev-same',
    vault: vault,
    kisHttp: settings ? MockClient(kis) : null,
    githubArchiveRepo: repoFile,
    githubArchiveOnboarding: GithubArchiveOnboarding(
      MockClient(github),
      timeout: const Duration(milliseconds: 500),
      sleep: (Duration d) async {},
    ),
    healthchecksOnboarding: HealthchecksOnboarding(
      MockClient(healthchecks),
      vault,
      timeout: const Duration(milliseconds: 500),
      sleep: (Duration d) async {},
    ),
  );

  /// 회수 행 + 회수 앞 지문 스냅숏([snapshot] = 두는가).
  Future<void> revoked(OperatorRuntime rt, {bool snapshot = true}) async {
    if (snapshot) await x1SnapshotPrior(rt, _decision);
    SqliteX1EmergencyStore(files.sim).recordRevoked(
      runId: _run,
      decisionId: _decision,
      operatorEpoch: 3,
      revokedAtUtc: DateTime.utc(2027, 2, 9),
      newCodeHash: 'sha256:${'a' * 32}:${'b' * 64}',
    );
  }

  ({OperatorX1Reissue x, ProviderContainer c}) make(OperatorRuntime rt) {
    final ProviderContainer c = ProviderContainer(
      overrides: operatorShellOverrides(rt),
    );
    addTearDown(c.dispose);
    return (
      x: OperatorX1Reissue(
        rt,
        settings: c.read(operatorSettingsActionsProvider)!,
      ),
      c: c,
    );
  }

  Future<String?> record(OperatorRuntime rt, ReissueItem item) async =>
      (await OperatorMigrationActions(rt, Random(7)).run(
        SafetyActionId.x1ReissueRecord,
        <String, String>{'run_id': _run, 'item': item.wire},
      )).reasonCode;

  void clean(X1ScanOutcome r) {
    for (final String v in <String>[
      _oldKis,
      _newKis,
      _oldPing,
      _newPing,
      _api,
      _oldToken,
      _newToken,
      _repo,
    ]) {
      expect(r.toString(), isNot(contains(v)));
    }
  }

  setUp(() {
    clock = FakeClock(kst(2027, 2, 10, 10, 0));
    markers = tempLedgerDir().path;
    files = LedgerFiles.open(
      tempLedgerDir().path,
      clock: clock,
      markerDirectory: markers,
    );
    vault = MemorySecretVault(<String, String>{
      'kis.live.app_key': _oldKis,
      'kis.live.app_secret': 'o' * 40,
      'kis.live.account_no': '12345678',
      'kis.live.product_code': '01',
      'healthchecks.api_key': _api,
      'healthchecks.ping_key': _oldPing,
      'github.archive_token': _oldToken,
    });
    repoFile = GithubArchiveRepoFile('${tempLedgerDir().path}/repo.json');
    kisCalls = <String>[];
    ghCalls = <String>[];
    hcCalls = <String>[];
    kisOk = true;
  });
  tearDown(() => files.close());

  test(
    '🔴 KIS → 감시 → GitHub 한 바퀴 — 확인 · 금고 · 기록이 이어지고 기록한 지문이 늘 금고에 있다(430)',
    () async {
      final OperatorRuntime rt = runtime();
      expect(make(rt).x.turn(), isNull, reason: '회수 판 없음');
      await revoked(rt);
      final OperatorX1Reissue x = make(rt).x;
      expect(x.toString(), 'OperatorX1Reissue');

      expect(x.turn(), ReissueItem.kisAppKey);
      expect(await x.held(ReissueItem.kisAppKey), isFalse);
      final _Kis k = _Kis(_newKis);
      rt.secrets.attach(KisKeySet.live, k);
      X1ScanOutcome r = await x.save(ReissueItem.kisAppKey);
      clean(r);
      expect(r.level, UiLevel.ok);
      expect(vault.peek('kis.live.app_key'), _newKis);
      expect(k.value, isNull);
      expect(await x.held(ReissueItem.kisAppKey), isTrue);
      expect(await record(rt, ReissueItem.kisAppKey), isNull);

      expect(x.turn(), ReissueItem.watchdogPingKey);
      final _Hc h = _Hc(_api, _newPing);
      rt.secrets.attachHealthchecks(h);
      r = await x.save(ReissueItem.watchdogPingKey);
      clean(r);
      expect(r.level, UiLevel.ok);
      expect(vault.peek('healthchecks.ping_key'), _newPing);
      expect(h.ping, isNull);
      final String testCheck = 'sim-auto-$kOnboardingTestCheck';
      expect(hcCalls, <String>[
        'ENSURE $testCheck',
        'PING $testCheck',
        'PAUSE',
      ]);
      expect(await record(rt, ReissueItem.watchdogPingKey), isNull);

      expect(x.turn(), ReissueItem.githubPat);
      final _Gh g = _Gh(_repo, _newToken);
      rt.secrets.attachGithubArchive(g);
      r = await x.save(ReissueItem.githubPat);
      clean(r);
      expect(r.level, UiLevel.ok);
      expect(vault.peek('github.archive_token'), _newToken);
      expect(await repoFile.read(), _repo);
      expect(await record(rt, ReissueItem.githubPat), isNull);

      expect(x.turn(), isNull);
      for (final row in SqliteX1EmergencyStore(files.sim).reissues(_run)) {
        expect(row.fingerprint, isNotNull, reason: row.item.wire);
        expect(
          await x1VaultFingerprints(rt, row.item),
          contains(row.fingerprint),
        );
      }
      // 🔴 감시 확인은 온보딩 진척을 적지 않는다 · GitHub = o_08 그대로(만료일이 새로 적힌다).
      final SqliteOnboardingProgressStore p = SqliteOnboardingProgressStore(
        files.sim,
        clock: clock,
      );
      expect(p.lastRecord('o_10'), isNull);
      expect(p.lastRecord('o_08')?.state, StepState.verified);
    },
  );

  test('🔴 회수 앞 값 = KEY_REUSED 글자 · 망 0 · 저장 0 · 칸 그대로(셋 다)', () async {
    final OperatorRuntime rt = runtime();
    await revoked(rt);
    final OperatorX1Reissue x = make(rt).x;
    final _Kis k = _Kis(_oldKis);
    rt.secrets
      ..attach(KisKeySet.live, k)
      ..attachHealthchecks(_Hc(_api, ' $_oldPing '))
      ..attachGithubArchive(_Gh(_repo, _oldToken));
    vault.calls.clear();
    for (final ReissueItem i in <ReissueItem>[
      ReissueItem.kisAppKey,
      ReissueItem.watchdogPingKey,
      ReissueItem.githubPat,
    ]) {
      final X1ScanOutcome r = await x.save(i);
      clean(r);
      expect(r, (
        level: UiLevel.blocked,
        text: X1ScreenTexts.rejected(X1ReissueResultCodes.keyReused),
      ), reason: i.wire);
      expect(await x.held(i), isFalse);
    }
    expect(<String>[...kisCalls, ...hcCalls, ...ghCalls], isEmpty);
    expect(vault.calls.where((String c) => c.startsWith('write:')), isEmpty);
    expect(k.value, isNotNull);
  });

  test(
    '🔴 530(R412) — 복원을 끝낸 회수 판 = 차례 없음 · 새 값을 넣어도 저장하지 않는다(망 0 · 금고 그대로)',
    () async {
      final OperatorRuntime rt = runtime();
      await revoked(rt);
      final OperatorX1Reissue x = make(rt).x;
      expect(x.turn(), ReissueItem.kisAppKey);
      SqliteX1EmergencyStore(
        files.sim,
      ).recordRestored(runId: _run, restoredAtUtc: DateTime.utc(2027, 2, 10));
      expect(x.turn(), isNull);
      rt.secrets.attachHealthchecks(_Hc(_api, _newPing));
      vault.calls.clear();
      await expectLater(x.save(ReissueItem.watchdogPingKey), throwsStateError);
      expect(<String>[...kisCalls, ...hcCalls, ...ghCalls], isEmpty);
      expect(vault.calls.where((String c) => c.startsWith('write:')), isEmpty);
    },
  );

  test('🔴 빈 칸 = 망 0 · 저장 0 — KIS 칸이 비어도 금고의 옛 키를 다시 확인하지 않는다', () async {
    final OperatorRuntime rt = runtime();
    await revoked(rt);
    final OperatorX1Reissue x = make(rt).x;
    Future<void> incomplete(ReissueItem i) async {
      expect(await x.save(i), (
        level: UiLevel.act,
        text: X1ScreenTexts.reissueIncomplete,
      ), reason: i.wire);
    }

    for (final ReissueItem i in ReissueItem.values) {
      await incomplete(i);
    }
    rt.secrets.attach(KisKeySet.live, _Kis(null));
    await incomplete(ReissueItem.kisAppKey);
    for (final _Hc h in <_Hc>[_Hc(null, _newPing), _Hc(_api, null)]) {
      rt.secrets.attachHealthchecks(h);
      await incomplete(ReissueItem.watchdogPingKey);
    }
    for (final _Gh g in <_Gh>[_Gh(null, _newToken), _Gh(_repo, null)]) {
      rt.secrets.attachGithubArchive(g);
      await incomplete(ReissueItem.githubPat);
    }
    expect(<String>[...kisCalls, ...hcCalls, ...ghCalls], isEmpty);
    expect(vault.peek('kis.live.app_key'), _oldKis);
  });

  test('🔴 스냅숏이 없던 판 = 금고를 바꾸기 앞에 둔다(옛 값이 옛 값으로 남는다) → 새 값 기록이 받아진다', () async {
    final OperatorRuntime rt = runtime();
    await revoked(rt, snapshot: false);
    final OperatorX1Reissue x = make(rt).x;
    expect(x1EmergencyPriorOf(markers, _decision), isNull);
    rt.secrets.attachGithubArchive(_Gh(_repo, _newToken));
    expect((await x.save(ReissueItem.githubPat)).level, UiLevel.ok);
    expect(
      x1EmergencyPriorOf(markers, _decision)![ReissueItem.githubPat],
      <String>{secretFingerprint(_oldToken)},
    );
    expect(await record(rt, ReissueItem.githubPat), isNull);
  });

  test('🔴 스냅숏을 둘 수 없음(표식 폴더 없음 · 쓰기 실패) = 던짐 · 망 0 · 금고 그대로', () async {
    Directory('$markers/$kX1EmergencyPriorFile.tmp').createSync();
    for (final String? m in <String?>[markers, null]) {
      files.close();
      files = LedgerFiles.open(
        tempLedgerDir().path,
        clock: clock,
        markerDirectory: m,
      );
      final OperatorRuntime rt = runtime();
      await revoked(rt, snapshot: false);
      rt.secrets.attachGithubArchive(_Gh(_repo, _newToken));
      await expectLater(
        make(rt).x.save(ReissueItem.githubPat),
        throwsA(anything),
      );
      expect(ghCalls, isEmpty);
      expect(vault.peek('github.archive_token'), _oldToken);
    }
    expect(File('$markers/$kX1EmergencyPriorFile').existsSync(), isFalse);
  });

  test('🔴 확인 거부 · 금고 쓰기 실패 = 새 값 없음 · 칸 그대로 · 값 0', () async {
    final OperatorRuntime rt = runtime();
    await revoked(rt);
    final OperatorX1Reissue x = make(rt).x;
    kisOk = false;
    final _Kis k = _Kis(_newKis);
    rt.secrets.attach(KisKeySet.live, k);
    X1ScanOutcome r = await x.save(ReissueItem.kisAppKey);
    clean(r);
    expect(r.level, isNot(UiLevel.ok));
    expect(vault.peek('kis.live.app_key'), _oldKis);
    expect(k.value, isNotNull);

    final _Hc bad = _Hc(_api, 'pk${'Z' * 20}');
    rt.secrets.attachHealthchecks(bad);
    r = await x.save(ReissueItem.watchdogPingKey);
    expect(r.level, isNot(UiLevel.ok));
    expect(vault.peek('healthchecks.ping_key'), _oldPing);
    expect(bad.ping, isNotNull);

    vault.failWritesTo.add('healthchecks.ping_key');
    final _Hc h = _Hc(_api, _newPing);
    rt.secrets.attachHealthchecks(h);
    expect(await x.save(ReissueItem.watchdogPingKey), (
      level: UiLevel.blocked,
      text: CredentialVerifyText.saveFailed,
    ));
    expect(h.ping, isNotNull);
    expect(await x.held(ReissueItem.watchdogPingKey), isFalse);
  });

  test('회수 판 없음 · 감시 흐름 없음 = 던짐(지어내지 않는다) · 금고 못 읽음 = 던짐', () async {
    final OperatorRuntime rt = runtime();
    final OperatorX1Reissue x = make(rt).x;
    rt.secrets.attachHealthchecks(_Hc(_api, _newPing));
    await expectLater(x.save(ReissueItem.watchdogPingKey), throwsStateError);
    await revoked(rt);
    final OperatorRuntime bare = OperatorRuntime(
      files: files,
      clock: clock,
      vault: vault,
      kisHttp: MockClient(kis),
    );
    bare.secrets.attachHealthchecks(_Hc(_api, _newPing));
    await expectLater(
      make(bare).x.save(ReissueItem.watchdogPingKey),
      throwsUnsupportedError,
    );
    expect(hcCalls, isEmpty);
    vault.failReadsOf.add('kis.live.app_key');
    await expectLater(x.held(ReissueItem.kisAppKey), throwsA(anything));
  });

  group('🆕 R377(미결 446) 기록한 뒤 금고 값이 또 바뀜', () {
    Future<X1ReissueRow> kisRow(OperatorRuntime rt, String state) async =>
        (await OperatorMigrationRepository(rt)
                .watchEmergencyRecovery()
                .firstWhere(
                  (X1RecoveryVm v) => v.reissue.first.stateLabel == state,
                )
                .timeout(const Duration(seconds: 20)))
            .reissue
            .first;

    test('🔴 화면 = 그 항목만 다시 남음 → 새 값을 다시 기록 → 받음 · 430 통과', () async {
      final OperatorRuntime rt = runtime();
      await revoked(rt);
      final OperatorX1Reissue x = make(rt).x;
      await vault.write(SecretId('kis.live.app_key'), _newKis);
      expect(await record(rt, ReissueItem.kisAppKey), isNull);
      expect(await x1StaleReissues(rt, _run), isEmpty);
      await kisRow(rt, X1ScreenTexts.reissueDone);
      expect(x.turn(), ReissueItem.watchdogPingKey);

      final String again = 'PS${'m' * 34}';
      await vault.write(SecretId('kis.live.app_key'), again);
      expect(await x1StaleReissues(rt, _run), <ReissueItem>{
        ReissueItem.kisAppKey,
      });
      final X1ReissueRow row = await kisRow(rt, X1ScreenTexts.reissueChanged);
      expect(row.reissueSlotId, X1SlotIds.reissueSecret);
      expect(row.recordAction?.args['item'], ReissueItem.kisAppKey.wire);
      expect(x.turn(), ReissueItem.kisAppKey);
      expect(await x.held(ReissueItem.kisAppKey), isTrue);

      expect(await record(rt, ReissueItem.kisAppKey), isNull);
      expect(rt.x1ReissueStale.value, isEmpty);
      expect(x.turn(), ReissueItem.watchdogPingKey);
      expect(await x1StaleReissues(rt, _run), isEmpty);
      await kisRow(rt, X1ScreenTexts.reissueDone);
      expect(
        SqliteX1EmergencyStore(files.sim)
            .reissues(_run)
            .map((X1ReissueRecord r) => r.fingerprint),
        <String>[secretFingerprint(_newKis), secretFingerprint(again)],
      );
      expect(
        await record(rt, ReissueItem.kisAppKey),
        X1ReissueResultCodes.duplicate,
      );
    });

    test(
      '🔴 옛 값으로 되돌아감 = 다시 남음 · 기록 = KEY_REUSED(닫지 않는다) · 값이 사라짐 = 다시 남음',
      () async {
        final OperatorRuntime rt = runtime();
        await revoked(rt);
        await vault.write(SecretId('kis.live.app_key'), _newKis);
        expect(await record(rt, ReissueItem.kisAppKey), isNull);
        await vault.write(SecretId('kis.live.app_key'), _oldKis);
        await kisRow(rt, X1ScreenTexts.reissueChanged);
        expect(
          await record(rt, ReissueItem.kisAppKey),
          X1ReissueResultCodes.keyReused,
        );
        expect(rt.x1ReissueStale.value, <ReissueItem>{ReissueItem.kisAppKey});
        expect(make(rt).x.turn(), ReissueItem.kisAppKey);
        await vault.delete(SecretId('kis.live.app_key'));
        expect(await x1StaleReissues(rt, _run), <ReissueItem>{
          ReissueItem.kisAppKey,
        });
      },
    );

    test('🔴 금고 못 읽음 = 앞 판정 그대로(화면은 던지지 않는다) · 대조 함수는 던진다', () async {
      final OperatorRuntime rt = runtime();
      await revoked(rt);
      await vault.write(SecretId('kis.live.app_key'), _newKis);
      expect(await record(rt, ReissueItem.kisAppKey), isNull);
      vault.failReadsOf.add('kis.live.app_key');
      await kisRow(rt, X1ScreenTexts.reissueDone);
      await pumpEventQueue();
      expect(rt.x1ReissueStale.value, isEmpty);
      await expectLater(x1StaleReissues(rt, _run), throwsA(anything));
      x1PutStaleReissues(rt, const <ReissueItem>{ReissueItem.kisAppKey});
      await kisRow(rt, X1ScreenTexts.reissueChanged);
      await pumpEventQueue();
      expect(rt.x1ReissueStale.value, <ReissueItem>{ReissueItem.kisAppKey});
    });

    test('🔴 금고 대조 = 비상 화면만(계획 받기 화면 = 금고 읽기 0) · 확인만 항목 = 바뀌지 않음', () async {
      final OperatorRuntime rt = runtime();
      await revoked(rt);
      await vault.write(SecretId('kis.live.app_key'), _newKis);
      expect(await record(rt, ReissueItem.kisAppKey), isNull);
      expect(await record(rt, ReissueItem.supabaseSession), isNull);
      expect(await x1StaleReissues(rt, _run), isEmpty);
      vault.calls.clear();
      await OperatorMigrationRepository(rt).watchPlanRecovery().first;
      await pumpEventQueue();
      expect(vault.calls, isEmpty);
      await kisRow(rt, X1ScreenTexts.reissueDone);
      await pumpEventQueue();
      expect(vault.calls, contains('read:kis.live.app_key'));
    });

    test('같은 판정 = 알림 0(다시 읽기가 돌지 않는다)', () {
      final OperatorRuntime rt = runtime();
      int told = 0;
      rt.x1ReissueStale.addListener(() => told++);
      x1PutStaleReissues(rt, <ReissueItem>{});
      expect(told, 0);
      x1PutStaleReissues(rt, <ReissueItem>{ReissueItem.kisAppKey});
      x1PutStaleReissues(rt, <ReissueItem>{ReissueItem.kisAppKey});
      expect(told, 1);
    });
  });

  group('셸 슬롯 SECRET_X1_REISSUE', () {
    Future<void> pump(WidgetTester t, OperatorRuntime rt) async {
      final ProviderContainer c = make(rt).c;
      await t.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: operatorX1Slot(rt)(X1SlotIds.reissueSecret),
              ),
            ),
          ),
        ),
      );
      await t.pump();
      await t.pump();
    }

    testWidgets('🔴 차례 항목의 칸(KIS 실전 → 감시 → GitHub) → 다 받음 = 자리 부재', (
      WidgetTester t,
    ) async {
      final OperatorRuntime rt = runtime();
      await t.runAsync(() => revoked(rt));
      for (final (ReissueItem i, Type field, String fp)
          in <(ReissueItem, Type, String)>[
            (ReissueItem.kisAppKey, KisKeySetField, 'cccc3333'),
            (ReissueItem.watchdogPingKey, HealthchecksConnectField, 'dddd4444'),
            (ReissueItem.githubPat, GithubArchiveConnectField, 'eeee5555'),
          ]) {
        await t.pumpWidget(const SizedBox());
        await pump(t, rt);
        expect(t.widget<X1ReissueField>(find.byType(X1ReissueField)).item, i);
        expect(find.byType(field), findsOneWidget, reason: i.wire);
        // 🔴 KIS 칸 = 실전 위탁 하나(차례가 지나면 0).
        expect(
          t
              .widgetList<KisKeySetField>(find.byType(KisKeySetField))
              .map((KisKeySetField f) => f.set),
          i == ReissueItem.kisAppKey ? <KisKeySet>[KisKeySet.live] : isEmpty,
        );
        expect(
          SqliteX1EmergencyStore(files.sim).recordReissue(
            runId: _run,
            item: i,
            fingerprint: fp,
            priorFingerprints: const <String>{},
            trustedNowUtc: DateTime.utc(2027, 2, 10),
          ),
          isNull,
        );
      }
      await t.pumpWidget(const SizedBox());
      await pump(t, rt);
      expect(find.byKey(const Key('x1-slot-absent')), findsOneWidget);
      expect(find.byType(X1ReissueField), findsNothing);
    });

    testWidgets('설정 동작 없음 · 회수 판 없음 = 자리 부재(던지지 않는다)', (WidgetTester t) async {
      await pump(t, runtime());
      expect(find.byKey(const Key('x1-slot-absent')), findsOneWidget);
      final OperatorRuntime rt = runtime(settings: false);
      await t.runAsync(() => revoked(rt));
      final ProviderContainer c = ProviderContainer(
        overrides: operatorShellOverrides(rt),
      );
      addTearDown(c.dispose);
      await t.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: MaterialApp(home: operatorX1Slot(rt)(X1SlotIds.reissueSecret)),
        ),
      );
      expect(find.byKey(const Key('x1-slot-absent')), findsOneWidget);
    });
  });
}
