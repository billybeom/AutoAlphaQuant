// C-80 계약 v1.48 창 — 온보딩 남은 셋(o_10 healthchecks · o_09 알림 · 워치독 채널 · o_08 GitHub) — 01 §56
// (🆕 계약 v1.48 · 설계 13 §8 R304 · 01 §8 미결 270 · 발주자 위임 2026-11-14 — 권고대로 · K450~).
//
// 정의: 「세 단계의 입력 칸 = 슬롯 셋(`SECRET_HEALTHCHECKS` · `SECRET_GITHUB_ARCHIVE` · o_09 진행 중 `SECRET_NOTIFY_TEST`) ·
//        검증 = `connectionTest{target}`(같은 화이트리스트) + 🆕 `notifyTestConfirm{}`(o_09 받음 확인 — 보내기와 다른 동작) ·
//        결과 사전 다섯 · 표본 = 상세 넷 · 결과 셋 · 🔴 키 · 토큰 · 주소 값 0」.
//   ① 표본 등재 ② 슬롯 ③ 동작 ④ 결과 사전 ⑤ 상세 넷 ⑥ 결과 셋 ⑦ 🔴 o_09 두 걸음 = 두 동작 ⑧ 글자 꼴 · 값 0.

import 'dart:convert';
import 'dart:io';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';

import 'c00_support.dart';

Map<String, Object?> _env(String path) =>
    jsonDecode(readFixture(path)) as Map<String, Object?>;

List<Map<String, Object?>> _rows(String path) =>
    (_env(path)['rows']! as List).cast<Map<String, Object?>>();

/// data_sync `watchdog/healthchecks_client.dart` `HealthchecksErrorKind` 13 의 와이어(같은 차례 · 1:1).
const List<String> _hcKinds = <String>[
  'HEALTHCHECKS_KEY_MISSING', // missingKey
  'HEALTHCHECKS_SLUG_INVALID', // badSlug
  'HEALTHCHECKS_CHECK_UNKNOWN', // unknownCheck
  'HEALTHCHECKS_SLUG_AMBIGUOUS', // ambiguousSlug
  'HEALTHCHECKS_RATE_LIMITED', // rateLimited
  'HEALTHCHECKS_BAD_REQUEST', // badRequest
  'HEALTHCHECKS_UNAUTHORIZED', // unauthorized
  'HEALTHCHECKS_READ_ONLY_KEY', // readOnlyKey
  'HEALTHCHECKS_PAUSE_REFUSED', // refusedPause
  'HEALTHCHECKS_CHECK_LIMIT', // checkLimit
  'HEALTHCHECKS_SERVER_ERROR', // server
  'HEALTHCHECKS_NETWORK', // network
  'HEALTHCHECKS_BAD_RESPONSE', // badResponse
];

const Map<String, Set<String>> _dictionaries = <String, Set<String>>{
  'healthchecks_input_result': <String>{
    'HEALTHCHECKS_INPUT_EMPTY',
    'HEALTHCHECKS_INPUT_WHITESPACE',
    'HEALTHCHECKS_API_KEY_INVALID',
    'HEALTHCHECKS_PING_KEY_INVALID',
  },
  'notify_test_result': <String>{'NOTIFY_CHANNEL_NONE', 'NOTIFY_TEST_NOT_SENT'},
  'github_input_result': <String>{
    'GITHUB_INPUT_EMPTY',
    'GITHUB_INPUT_WHITESPACE',
    'GITHUB_REPO_INVALID',
    'GITHUB_CLASSIC_TOKEN_REJECTED',
    'GITHUB_TOKEN_INVALID',
  },
  'github_archive_result': <String>{
    'GITHUB_UNAUTHORIZED',
    'GITHUB_REPO_NOT_FOUND',
    'GITHUB_REPO_PUBLIC_REJECTED',
    'GITHUB_REPO_EMPTY',
    'GITHUB_WRITE_DENIED',
    'GITHUB_RATE_LIMITED',
    'GITHUB_SERVER_ERROR',
    'GITHUB_NETWORK',
    'GITHUB_BAD_RESPONSE',
  },
};

const List<String> _newFixtures = <String>[
  FixturePaths.m8OnboardingStepDetailHealthchecks,
  FixturePaths.m8OnboardingStepDetailNotifySend,
  FixturePaths.m8OnboardingStepDetailNotifyConfirm,
  FixturePaths.m8OnboardingStepDetailGithub,
  FixturePaths.m8OnboardingHealthchecksResults,
  FixturePaths.m8OnboardingNotifyResults,
  FixturePaths.m8OnboardingGithubResults,
];

/// 망 · 서버 · 과속 = 다시 시도(WATCH · retryable) — 나머지 = 막힘(BLOCKED · retryable false).
const Set<String> _retryable = <String>{
  'HEALTHCHECKS_RATE_LIMITED',
  'HEALTHCHECKS_SERVER_ERROR',
  'HEALTHCHECKS_NETWORK',
  'GITHUB_RATE_LIMITED',
  'GITHUB_SERVER_ERROR',
  'GITHUB_NETWORK',
  'GITHUB_HEAD_MOVING', // 🆕 v1.51(01 §59 · 미결 305) — 머리 두 번 움직임 = 잠시 뒤 다시(WATCH · 재시도)
};

void _resultInvariants(List<Map<String, Object?>> rows) {
  for (final Map<String, Object?> r in rows) {
    final String? code = r['reason_code'] as String?;
    if (code == null) {
      expect(r['level'], UiLevel.ok.wire, reason: '$r');
      expect(r['retryable'], isFalse);
    } else if (_retryable.contains(code)) {
      expect(r['level'], UiLevel.watch.wire, reason: code);
      expect(r['retryable'], isTrue, reason: code);
    } else {
      expect(r['level'], UiLevel.blocked.wire, reason: code);
      expect(r['retryable'], isFalse, reason: code);
    }
    expect(r['handoff_route'], isNull);
    expect(ActionResult.fromJson(r).toJson(), r);
  }
}

void main() {
  group('C-80 v1.48 온보딩 남은 셋 (01 §56)', () {
    // 🔵 v1.49(01 §57) — 판 글자 · 수 고정 = 최신 창 시험(C-81 ①)만.
    test(
      'C-80 ① 판 · 표본 — 1.48.0 이상 · 410 이상(신설 7) · 새 7 = 등재 · 봉투 판 = 계약 판',
      () {
        expect(contractVersion.compareTo('1.48.0'), greaterThanOrEqualTo(0));
        expect(FixturePaths.all.length, greaterThanOrEqualTo(410));
        expect(allFixtureFilesOnDisk(), hasLength(FixturePaths.all.length));
        for (final String path in FixturePaths.all) {
          final Map<String, Object?> meta =
              _env(path)['meta']! as Map<String, Object?>;
          expect(meta['contract_version'], contractVersion, reason: path);
        }
        for (final String path in _newFixtures) {
          expect(FixturePaths.all, contains(path));
          final Map<String, Object?> meta =
              _env(path)['meta']! as Map<String, Object?>;
          expect(meta['contract_version'], contractVersion, reason: path);
        }
        expect(allFixtureFilesOnDisk(), hasLength(FixturePaths.all.length));
      },
    );

    test('C-80 ② 슬롯 셋 — SECRET_ 접두 · onboarding_slot 등재 · 서로 · 옛 슬롯과 다름', () {
      final List<String> slots = <String>[
        OnboardingSlotIds.healthchecksConnect,
        OnboardingSlotIds.notifyTest,
        OnboardingSlotIds.githubArchive,
      ];
      expect(slots, <String>[
        'SECRET_HEALTHCHECKS',
        'SECRET_NOTIFY_TEST',
        'SECRET_GITHUB_ARCHIVE',
      ]);
      expect(slots.toSet(), hasLength(3));
      for (final String s in slots) {
        expect(s, startsWith('SECRET_'));
        expect(ContractCodes.byDomain['onboarding_slot'], contains(s));
        expect(ContractCodes.domainsOf(s), <String>{'onboarding_slot'});
      }
      expect(
        slots.toSet().intersection(<String>{
          OnboardingSlotIds.supabaseConnect,
          OnboardingSlotIds.supabaseLogin,
          OnboardingSlotIds.secretKisMock,
        }),
        isEmpty,
      );
    });

    test('C-80 ③ 동작 — NOTIFY_TEST_CONFIRM 하나 · connectionTest · supabaseSignIn 과 다름 · 대상 글자 셋은 이미 있다', () {
      expect(SettingsActionId.notifyTestConfirm.wire, 'NOTIFY_TEST_CONFIRM');
      expect(
        SettingsActionId.values.where(
          (SettingsActionId id) => id.wire == 'NOTIFY_TEST_CONFIRM',
        ),
        hasLength(1),
      );
      expect(
        SettingsActionId.notifyTestConfirm,
        isNot(SettingsActionId.connectionTest),
      );
      expect(
        ConnectionTargetCodes.values,
        containsAll(<String>[
          ConnectionTargetCodes.healthchecks,
          ConnectionTargetCodes.notifyChannel,
          ConnectionTargetCodes.githubArchive,
        ]),
      );
    });

    test('C-80 ④ 결과 사전 다섯 — 글자 · byDomain · 다른 도메인과 겹침 0 · 이름 ≠ 엔진', () {
      expect(HealthchecksResultCodes.values.toList(), _hcKinds);
      expect(ContractCodes.byDomain['healthchecks_result'], _hcKinds.toSet());
      expect(
        HealthchecksInputResultCodes.values,
        _dictionaries['healthchecks_input_result'],
      );
      expect(NotifyTestResultCodes.values, _dictionaries['notify_test_result']);
      expect(
        GithubInputResultCodes.values,
        _dictionaries['github_input_result'],
      );
      // 🔵 v1.51(01 §59 · 미결 305) — `GITHUB_HEAD_MOVING` +1 → 이 창의 아홉이 그대로 있는지(전량 고정 = C-83).
      expect(
        GithubArchiveResultCodes.values,
        containsAll(_dictionaries['github_archive_result']!),
      );
      final Map<String, Set<String>> all = <String, Set<String>>{
        ..._dictionaries,
        'healthchecks_result': _hcKinds.toSet(),
      };
      for (final MapEntry<String, Set<String>> d in all.entries) {
        expect(
          ContractCodes.byDomain[d.key],
          containsAll(d.value),
          reason: d.key,
        ); // 🔵 v1.51 — 사전 전량 고정 = 최신 창(C-83 · `github_archive_result` 10)
        for (final String c in d.value) {
          expect(ContractCodes.domainsOf(c), <String>{d.key}, reason: c);
        }
      }
      final String lib = <String>[
        for (final File f in dartSourcesIn(libDir)) f.readAsStringSync(),
      ].join('\n');
      for (final String engineName in <String>[
        'HealthchecksErrorKind',
        'HealthchecksError',
        'HealthchecksClient',
      ]) {
        expect(
          RegExp('(?:class|enum)\\s+$engineName\\b').hasMatch(lib),
          isFalse,
          reason: '계약 이름이 엔진 이름과 같다(K80) — $engineName',
        );
      }
    });

    test('C-80 ⑤ 상세 넷 — 단계 · 상태 · 검증 동작 · 슬롯 · 왕복', () {
      Map<String, Object?> row(String path) => _rows(path).single;
      Map<String, Object?> step(Map<String, Object?> r) =>
          r['step']! as Map<String, Object?>;
      Map<String, Object?> verify(Map<String, Object?> r) =>
          r['verify']! as Map<String, Object?>;

      final Map<String, Object?> hc = row(
        FixturePaths.m8OnboardingStepDetailHealthchecks,
      );
      expect(step(hc)['step_id'], 'o_10');
      expect(verify(hc)['id'], SettingsActionId.connectionTest.wire);
      expect(verify(hc)['args'], <String, Object?>{
        'target': ConnectionTargetCodes.healthchecks,
      });
      expect(hc['secret_slot_id'], OnboardingSlotIds.healthchecksConnect);

      final Map<String, Object?> gh = row(
        FixturePaths.m8OnboardingStepDetailGithub,
      );
      expect(step(gh)['step_id'], 'o_08');
      expect(verify(gh)['id'], SettingsActionId.connectionTest.wire);
      expect(verify(gh)['args'], <String, Object?>{
        'target': ConnectionTargetCodes.githubArchive,
      });
      expect(gh['secret_slot_id'], OnboardingSlotIds.githubArchive);

      for (final String path in <String>[
        FixturePaths.m8OnboardingStepDetailHealthchecks,
        FixturePaths.m8OnboardingStepDetailNotifySend,
        FixturePaths.m8OnboardingStepDetailNotifyConfirm,
        FixturePaths.m8OnboardingStepDetailGithub,
      ]) {
        final Map<String, Object?> r = row(path);
        expect(step(r)['requirement'], StepRequirement.required_.wire);
        expect(r['missing_label'], isNull);
        expect(r['where_text'], isA<String>());
        expect(r['how_text'], isA<String>());
        final OnboardingStepDetailVm vm = OnboardingStepDetailVm.fromJson(r);
        expect(vm.toJson(), r, reason: path);
      }
    });

    test(
      'C-80 ⑥ 결과 셋 — 행 수 · 동작 · 코드 ⊂ 사전 · 접수 1 · 다시 시도 = 망 · 서버 · 과속 · 왕복',
      () {
        final List<Map<String, Object?>> hc = _rows(
          FixturePaths.m8OnboardingHealthchecksResults,
        );
        expect(hc, hasLength(12));
        expect(hc.map((Map<String, Object?> r) => r['id']).toSet(), <Object?>{
          SettingsActionId.connectionTest.wire,
        });
        expect(
          hc
              .map((Map<String, Object?> r) => r['reason_code'])
              .whereType<String>(),
          everyElement(
            anyOf(
              isIn(HealthchecksInputResultCodes.values),
              isIn(HealthchecksResultCodes.values),
            ),
          ),
        );
        expect(
          hc.map((Map<String, Object?> r) => r['reason_code']).toSet(),
          containsAll(<Object?>[
            null,
            ...HealthchecksInputResultCodes.values,
            HealthchecksResultCodes.readOnlyKey,
            HealthchecksResultCodes.checkLimit,
            HealthchecksResultCodes.unauthorized,
          ]),
        );
        _resultInvariants(hc);

        final List<Map<String, Object?>> gh = _rows(
          FixturePaths.m8OnboardingGithubResults,
        );
        expect(
          gh.length,
          greaterThanOrEqualTo(15),
        ); // 🔵 v1.51 +1(머리 움직임 · C-83)
        expect(gh.map((Map<String, Object?> r) => r['id']).toSet(), <Object?>{
          SettingsActionId.connectionTest.wire,
        });
        expect(
          gh.map((Map<String, Object?> r) => r['reason_code']).toSet(),
          <Object?>{
            null,
            ...GithubInputResultCodes.values,
            ...GithubArchiveResultCodes.values,
          },
        );
        _resultInvariants(gh);

        final List<Map<String, Object?>> ntf = _rows(
          FixturePaths.m8OnboardingNotifyResults,
        );
        expect(ntf, hasLength(6));
        _resultInvariants(ntf);
        for (final List<Map<String, Object?>> rows
            in <List<Map<String, Object?>>>[hc, gh, ntf]) {
          expect(rows.first['reason_code'], isNull);
          expect(
            rows.where((Map<String, Object?> r) => r['reason_code'] == null),
            hasLength(ntf == rows ? 2 : 1),
          );
        }
      },
    );

    test('C-80 ⑦ 🔴 o_09 두 걸음 = 두 동작 — 같은 단계 · 보내기 ↔ 받음 확인 · 결과가 섞이지 않는다', () {
      final Map<String, Object?> send = _rows(
        FixturePaths.m8OnboardingStepDetailNotifySend,
      ).single;
      final Map<String, Object?> confirm = _rows(
        FixturePaths.m8OnboardingStepDetailNotifyConfirm,
      ).single;
      final Map<String, Object?> s = send['step']! as Map<String, Object?>;
      final Map<String, Object?> c = confirm['step']! as Map<String, Object?>;
      expect(s['step_id'], 'o_09');
      expect(c['step_id'], 'o_09');
      expect(s['state'], StepState.notStarted.wire);
      expect(c['state'], StepState.inProgress.wire);
      expect(c['state'], isNot(StepState.verified.wire));
      final Map<String, Object?> sv = send['verify']! as Map<String, Object?>;
      final Map<String, Object?> cv =
          confirm['verify']! as Map<String, Object?>;
      expect(sv['id'], SettingsActionId.connectionTest.wire);
      expect(sv['args'], <String, Object?>{
        'target': ConnectionTargetCodes.notifyChannel,
      });
      expect(cv['id'], SettingsActionId.notifyTestConfirm.wire);
      expect(cv['args'], isEmpty);
      expect(send['secret_slot_id'], isNull);
      expect(confirm['secret_slot_id'], OnboardingSlotIds.notifyTest);

      final List<Map<String, Object?>> rows = _rows(
        FixturePaths.m8OnboardingNotifyResults,
      );
      final Set<Object?> sendCodes = <Object?>{
        for (final Map<String, Object?> r in rows)
          if (r['id'] == SettingsActionId.connectionTest.wire) r['reason_code'],
      };
      final Set<Object?> confirmCodes = <Object?>{
        for (final Map<String, Object?> r in rows)
          if (r['id'] == SettingsActionId.notifyTestConfirm.wire)
            r['reason_code'],
      };
      expect(sendCodes, contains(NotifyTestResultCodes.channelNone));
      expect(sendCodes, isNot(contains(NotifyTestResultCodes.testNotSent)));
      expect(confirmCodes, <Object?>{null, NotifyTestResultCodes.testNotSent});
      expect(
        sendCodes.whereType<String>(),
        everyElement(
          anyOf(
            isIn(NotifyTestResultCodes.values),
            isIn(HealthchecksResultCodes.values),
          ),
        ),
      );
    });

    test('C-80 ⑧ 글자 꼴 · 값 0 — 새 상수 = 대문자 · 숫자 · _ · 표본에 이메일 · 토큰 · 핑 주소 · 키 칸 이름 0', () {
      final RegExp wire = RegExp(r'^[A-Z][A-Z0-9_]*$');
      for (final String c in <String>[
        ..._hcKinds,
        for (final Set<String> d in _dictionaries.values) ...d,
        SettingsActionId.notifyTestConfirm.wire,
      ]) {
        expect(c, matches(wire));
      }
      for (final String path in _newFixtures) {
        final String txt = readFixture(path);
        for (final String bad in <String>[
          '@',
          'ghp_',
          'github_pat_',
          'hc-ping.com',
          'https://',
          'api_key',
          'ping_key',
        ]) {
          expect(txt, isNot(contains(bad)), reason: '$path $bad');
        }
      }
    });
  });
}
