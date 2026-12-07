// 🆕 R308 — o_08 GitHub 데이터 저장소 연결 operator 판(설계 13 §8 R308 · 계약 v1.48 01 §56 K451 · K455 ~ K457 · 01 §8 미결 270 ⓔ ·
// 362 ⓐ).
//
// 🔵 잡는 것: ① 통과 = 저장소 읽기 → 빈 커밋 한 번 → 이름 파일 + 금고 토큰 → 칸 비움 → VERIFIED(기한 = 토큰 만료일) · 표본 글자
//    ② 칸 없음 = 입력 문제 · 망 0 · 저장 0 · 진척 0 ③ 🔴 공개 저장소 = FAILED · 쓰기 0 · 저장 0 · 칸 그대로 → 고쳐 다시 = VERIFIED
//    ④ 🔴 VERIFIED 는 내리지 않는다 · 망 = WATCH · 진척 그대로 ⑤ 응답 꼴 = BLOCKED 지만 FAILED 아님 ⑥ 금고 쓰기 실패 = 저장 실패
//    글자 · 이름 파일 되돌림 ⑦ 만료 머리 없음 = 기한 없음 ⑧ 두 번 누름 = 한 번 ⑨ args · 흐름 없음 = 오류 ⑩ 🔴 FAILED 로 적는 코드 =
//    엔진 카탈로그 실패 문장 = 결과 글자 ⑪ 🔴 결과에 토큰 · 저장소 이름 0 · 저장소 이름은 금고에 없다.
// 🔴 시험 토큰은 이어 붙여 만든다(저장소에 토큰 꼴 리터럴 0 · 실 GitHub 호출 0).

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:app_operator_android/app/operator_settings_actions.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/secret/secret_handoff.dart';
import 'package:broker_gateway/broker_gateway.dart'
    show KisCredentials, KisRestClient;
import 'package:core_engine/core_engine.dart'
    show OnboardingStepFact, SecretId, SecretVault, onboardingStepsVmOf;
import 'package:core_engine/testing.dart' show MemorySecretVault;
import 'package:data_sync/data_sync.dart'
    show
        GithubArchiveErrorKind,
        GithubArchiveOnboarding,
        GithubArchiveRemote,
        GithubArchiveRepoFile,
        SqliteOnboardingProgressStore,
        SqliteOnboardingStore,
        githubArchiveFailureOutcome,
        kGithubArchiveConnectFailedCodes;
import 'package:domain_contracts/domain_contracts.dart'
    show
        ActionResult,
        ConnectionTargetCodes,
        GithubArchiveResultCodes,
        GithubInputResultCodes,
        OnboardingStep,
        OperatingMode,
        SettingsActionId,
        StepState,
        UiLevel;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../engine/support.dart';

const String _repo = 'aaq-owner/aaq-archive';
final String _token = 'github_pat_${'R' * 22}_${'3' * 59}';
final String _badToken = 'github_pat_${'W' * 22}_${'9' * 59}';

const Map<String, String> _ghArgs = <String, String>{
  'target': 'GITHUB_ARCHIVE',
};

class _Draft implements GithubArchiveDraftSource {
  _Draft(this.repo, this.token);
  String? repo;
  String? token;
  int cleared = 0;
  @override
  ({String? repo, String? token}) current() => (repo: repo, token: token);
  @override
  void clear() {
    cleared++;
    repo = null;
    token = null;
  }
}

/// 가짜 GitHub(저장소 하나 · 기본 브랜치 `main` · 부른 차례).
class _Gh {
  bool private = true;
  bool down = false;
  bool garbled = false;
  String? expiry = '2027-03-01 03:00:00 UTC';
  String head = 'c0';
  int made = 0;
  Completer<void>? hold;
  final List<String> log = <String>[];

  http.Response _json(
    Object body, [
    int code = 200,
    Map<String, String> extra = const <String, String>{},
  ]) => http.Response(jsonEncode(body), code, headers: extra);

  Future<http.Response> handle(http.Request r) async {
    final Completer<void>? h = hold;
    if (h != null) await h.future;
    if (down) throw http.ClientException('망 끊김');
    if (r.headers['Authorization'] != 'Bearer $_token') return _unauthorized();
    final String p = r.url.pathSegments.skip(3).join('/');
    return switch ((r.method, p)) {
      ('GET', '') => _repoRead(),
      ('GET', 'git/ref/heads/main') => _ref(),
      ('POST', 'git/commits') => _commit(r.body),
      ('PATCH', 'git/refs/heads/main') => _move(r.body),
      ('GET', _) => _parent(p),
      _ => http.Response('?', 500),
    };
  }

  http.Response _unauthorized() {
    log.add('401');
    return _json(<String, Object?>{'message': 'Bad credentials'}, 401);
  }

  http.Response _repoRead() {
    log.add('REPO');
    return garbled
        ? http.Response('<html>', 200)
        : _json(
            <String, Object?>{'private': private, 'default_branch': 'main'},
            200,
            <String, String>{'github-authentication-token-expiration': ?expiry},
          );
  }

  http.Response _ref() {
    log.add('REF');
    return _json(<String, Object?>{
      'object': <String, Object?>{'sha': head},
    });
  }

  http.Response _parent(String p) {
    log.add('PARENT');
    return _json(<String, Object?>{
      'tree': <String, Object?>{'sha': 'tree-${p.split('/').last}'},
    });
  }

  http.Response _commit(String body) {
    final Map<String, Object?> b = jsonDecode(body) as Map<String, Object?>;
    log.add('COMMIT ${(b['parents']! as List<Object?>).join(',')}');
    made++;
    return _json(<String, Object?>{'sha': 'c$made'}, 201);
  }

  http.Response _move(String body) {
    final Map<String, Object?> b = jsonDecode(body) as Map<String, Object?>;
    log.add('MOVE force=${b['force']}');
    head = b['sha']! as String;
    return _json(<String, Object?>{});
  }
}

/// 쓰기가 실패하는 금고.
class _BrokenVault implements SecretVault {
  @override
  Future<String?> read(SecretId id) async => null;
  @override
  Future<void> write(SecretId id, String value) async =>
      throw StateError('금고 쓰기 실패');
  @override
  Future<void> delete(SecretId id) async {}
  @override
  Future<Set<SecretId>> ids() async => <SecretId>{};
}

void main() {
  tearDownAll(deleteTempDirs);

  final FakeClock clock = FakeClock(DateTime.utc(2026, 12, 8, 0, 0, 5));
  late MemorySecretVault vault;
  late SecretHandoff handoff;
  late _Draft draft;
  late LedgerFiles files;
  late GithubArchiveRepoFile repoFile;
  late _Gh gh;

  OperatorSettingsActions acts({
    SecretVault? v,
    bool flow = true,
    bool repoSlot = true,
  }) {
    SqliteOnboardingStore(
      files.sim,
      clock: clock,
    ).selectOperatingMode(OperatingMode.autoTrade);
    return OperatorSettingsActions(
      secrets: handoff,
      vault: v ?? vault,
      clientOf: (KisCredentials c) => KisRestClient(
        MockClient((_) async => http.Response('', 500)),
        c,
        environment: c.environment,
      ),
      clock: clock,
      sim: files.sim,
      github: flow
          ? GithubArchiveOnboarding(
              MockClient(gh.handle),
              timeout: const Duration(milliseconds: 200),
              sleep: (Duration d) async {},
            )
          : null,
      githubRepo: repoSlot ? repoFile : null,
    );
  }

  setUp(() {
    vault = MemorySecretVault();
    handoff = SecretHandoff();
    draft = _Draft(_repo, _token);
    handoff.attachGithubArchive(draft);
    files = openFiles(tempLedgerDir(), clock);
    repoFile = GithubArchiveRepoFile(
      '${tempLedgerDir().path}/settings/github_archive.json',
    );
    gh = _Gh();
  });
  tearDown(() => files.close());

  SqliteOnboardingProgressStore store() =>
      SqliteOnboardingProgressStore(files.sim, clock: clock);
  StepState? state() => store().lastRecord('o_08')?.state;

  /// 🔴 결과에 토큰 · 저장소 이름 0.
  void clean(ActionResult r) {
    for (final String v in <String>[_token, _badToken, _repo, 'aaq-']) {
      expect(r.toString(), isNot(contains(v)));
    }
  }

  Future<ActionResult> press(OperatorSettingsActions a) =>
      a.run(SettingsActionId.connectionTest, args: _ghArgs);

  test('🔴 통과 = 저장소 읽기 → 빈 커밋 한 번(force false) → 이름 파일 + 금고 토큰 → 칸 비움 → VERIFIED(기한 = 만료일) · 표본 글자', () async {
    final OperatorSettingsActions a = acts();
    final ActionResult r = await press(a);
    expect(r.id, SettingsActionId.connectionTest);
    expect(r.level, UiLevel.ok);
    expect(r.headline, '비공개 저장소에 빈 커밋을 올렸습니다. 토큰 만료일을 달력에 적어 두십시오.');
    expect(r.reasonCode, isNull);
    expect(gh.log, <String>[
      'REPO',
      'REF',
      'REPO',
      'REF',
      'PARENT',
      'COMMIT c0',
      'MOVE force=false',
    ]);
    expect(gh.head, 'c1');
    expect(await repoFile.read(), _repo);
    expect(await vault.ids(), <SecretId>{GithubArchiveRemote.tokenId});
    expect(vault.peek('github.archive_token'), _token);
    expect(draft.cleared, 1);
    expect(state(), StepState.verified);
    expect(store().facts()['o_08']!.verifiedUntil, DateTime.utc(2027, 3, 1, 3));
    expect(await a.watch(r.actionRunId).first, r);
    clean(r);
  });

  test('만료 머리 없음(만료 없는 토큰) = VERIFIED · 기한 없음', () async {
    gh.expiry = null;
    expect((await press(acts())).level, UiLevel.ok);
    expect(state(), StepState.verified);
    expect(store().facts()['o_08']!.verifiedUntil, isNull);
  });

  test('🔴 칸 없음 = 입력 문제 · 망 0 · 금고 · 이름 파일 0 · 진척 0', () async {
    handoff.detachGithubArchive(draft);
    final ActionResult r = await press(acts());
    expect(r.level, UiLevel.blocked);
    expect(r.reasonCode, GithubInputResultCodes.empty);
    expect(r.headline, '저장소 이름과 토큰을 모두 붙여 넣으십시오.');
    expect(gh.log, isEmpty);
    expect(await vault.ids(), isEmpty);
    expect(await repoFile.read(), isNull);
    expect(state(), isNull);
  });

  test(
    '🔴 공개 저장소 = FAILED(코드) · 커밋 0 · 저장 0 · 칸 그대로 → 비공개로 바꿔 다시 = VERIFIED',
    () async {
      gh.private = false;
      final OperatorSettingsActions a = acts();
      final ActionResult r = await press(a);
      expect(r.level, UiLevel.blocked);
      expect(r.reasonCode, GithubArchiveResultCodes.repoPublic);
      expect(r.headline, '공개 저장소에는 기록을 올리지 않습니다. 비공개 저장소를 고르십시오.');
      expect(gh.log.where((String l) => l.startsWith('COMMIT')), isEmpty);
      expect(store().lastRecord('o_08')!.failureReasonCode, r.reasonCode);
      expect(state(), StepState.failed);
      expect(await vault.ids(), isEmpty);
      expect(await repoFile.read(), isNull);
      expect(draft.cleared, 0);
      clean(r);
      gh.private = true;
      expect((await press(a)).level, UiLevel.ok);
      expect(state(), StepState.verified);
    },
  );

  test(
    '🔴 토큰 거절 = FAILED · VERIFIED 는 내리지 않는다 · 망 = WATCH · 진척 · 기한 그대로',
    () async {
      final OperatorSettingsActions a = acts();
      await press(a);
      expect(state(), StepState.verified);
      draft
        ..repo = _repo
        ..token = _badToken;
      final ActionResult r = await press(a);
      expect(r.reasonCode, GithubArchiveResultCodes.unauthorized);
      expect(state(), StepState.verified);
      expect(vault.peek('github.archive_token'), _token);
      clean(r);
      gh.down = true;
      draft.token = _token;
      final ActionResult w = await press(a);
      expect(w.level, UiLevel.watch);
      expect(w.retryable, isTrue);
      expect(w.reasonCode, GithubArchiveResultCodes.network);
      expect(state(), StepState.verified);
      expect(
        store().facts()['o_08']!.verifiedUntil,
        DateTime.utc(2027, 3, 1, 3),
      );
    },
  );

  test('처음 토큰 거절 = FAILED · 망 · 응답 꼴 = 진척 0(FAILED 아님)', () async {
    draft.token = _badToken;
    final OperatorSettingsActions a = acts();
    expect((await press(a)).reasonCode, GithubArchiveResultCodes.unauthorized);
    expect(state(), StepState.failed);
    store().record('o_08', StepState.notStarted);
    draft.token = _token;
    gh.down = true;
    expect((await press(a)).reasonCode, GithubArchiveResultCodes.network);
    expect(state(), StepState.notStarted);
    gh
      ..down = false
      ..garbled = true;
    final ActionResult b = await press(a);
    expect(
      (b.level, b.reasonCode, b.retryable),
      (UiLevel.blocked, GithubArchiveResultCodes.badResponse, false),
    );
    expect(state(), StepState.notStarted);
  });

  test('금고 쓰기 실패 = 저장 실패 글자(재시도) · VERIFIED 아님 · 칸 그대로 · 이름 파일 되돌림', () async {
    final ActionResult r = await press(acts(v: _BrokenVault()));
    expect(r.level, UiLevel.blocked);
    expect(r.headline, CredentialVerifyText.saveFailed);
    expect(r.retryable, isTrue);
    expect(state(), isNull);
    expect(draft.cleared, 0);
    expect(await repoFile.read(), isNull);
    expect(File(repoFile.path).existsSync(), isFalse);
  });

  test('두 번 누름 = 같은 결과 한 번(빈 커밋 1회)', () async {
    final OperatorSettingsActions a = acts();
    gh.hold = Completer<void>();
    final Future<ActionResult> one = press(a);
    final Future<ActionResult> two = press(a);
    expect(identical(one, two), isTrue);
    gh.hold!.complete();
    gh.hold = null;
    expect((await one).actionRunId, (await two).actionRunId);
    expect(gh.made, 1);
    // 끝난 뒤 다시 누름 = 새 실행(저장 뒤 칸이 비었으니 다시 붙여 넣는다).
    expect(draft.cleared, 1);
    draft
      ..repo = _repo
      ..token = _token;
    final ActionResult three = await press(a);
    expect(three.actionRunId, isNot((await one).actionRunId));
    expect(gh.made, 2);
  });

  test('args · 흐름 · 이름 자리 없음 = 오류(구현 없음 · 지어내지 않는다)', () async {
    await expectLater(
      acts().run(
        SettingsActionId.connectionTest,
        args: <String, String>{..._ghArgs, 'x': 'y'},
      ),
      throwsArgumentError,
    );
    await expectLater(press(acts(flow: false)), throwsUnsupportedError);
    await expectLater(press(acts(repoSlot: false)), throwsUnsupportedError);
    // 🔴 다른 대상 = GitHub 흐름이 아니다(흐름 · 이름 자리가 있어도 — 그 대상의 길 · 여기선 구현 없음).
    await expectLater(
      acts().run(
        SettingsActionId.connectionTest,
        args: const <String, String>{'target': ConnectionTargetCodes.calendar},
      ),
      throwsUnsupportedError,
    );
    expect(gh.log, isEmpty);
    expect(draft.cleared, 0);
    expect(state(), isNull);
  });

  test('🔴 FAILED 로 적는 코드 = 엔진 카탈로그 실패 문장 = 결과 글자', () {
    String? failureText(String code) => onboardingStepsVmOf(
      mode: OperatingMode.autoTrade,
      facts: <String, OnboardingStepFact>{
        'o_08': OnboardingStepFact(
          state: StepState.failed,
          failureReasonCode: code,
        ),
      },
      nowUtc: clock.nowUtc(),
    ).rows.singleWhere((OnboardingStep s) => s.stepId == 'o_08').failureText;
    final String? fallback = failureText('X_NOT_A_CODE');
    expect(fallback, isNotNull);
    for (final String c in <String>{
      ...GithubInputResultCodes.values,
      ...GithubArchiveResultCodes.values,
    }) {
      expect(
        failureText(c) != fallback,
        kGithubArchiveConnectFailedCodes.contains(c),
        reason: c,
      );
    }
    for (final String c in kGithubArchiveConnectFailedCodes) {
      final GithubArchiveErrorKind k = GithubArchiveErrorKind.values
          .singleWhere(
            (GithubArchiveErrorKind k) =>
                githubArchiveFailureOutcome(k).reasonCode == c,
          );
      expect(
        failureText(c),
        githubArchiveFailureOutcome(k).headline,
        reason: c,
      );
    }
  });
}
