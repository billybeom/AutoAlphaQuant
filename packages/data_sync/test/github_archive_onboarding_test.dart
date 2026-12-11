// 🆕 R308 — 온보딩 o_08 GitHub 데이터 저장소 연결(계약 v1.48 01 §56 K451 · K455 ~ K457 · 표본 `m8/onboarding_github_results` ·
// 01 §8 미결 362 ⓐ).
//
// 🔵 잡는 것: ① 표본 15줄 = 가짜 GitHub 를 거친 결과 그대로(등급 · 글자 · 코드 · 재시도) ② 🔴 입력 문제 = 망 0 · Classic 거부
//    ③ 🔴 공개 · 빈 저장소 = 쓰기 0 ④ 통과 = 빈 커밋 한 번(바탕 = 지금 머리 · 트리 그대로 · force false · blob · tree 0)
//    ⑤ 머리 이동 = 처음부터 한 번 더 · 둘째도 = 잠시 뒤 다시 ⑥ 만료 날글자 → UTC ⑦ 저장 = 이름 파일 → 금고 · 금고 실패 = 되돌림
//    ⑧ 🔴 토큰 · 저장소 이름 값은 어떤 글자에도 없다.

import 'dart:convert';
import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:core_engine/testing.dart' show MemorySecretVault;
import 'package:data_sync/data_sync.dart';
import 'package:domain_contracts/domain_contracts.dart' hide BreakerLevel;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

const String _repo = 'aaq-owner/aaq-archive';
// 🔵 토큰 꼴 글자는 끼워 넣기로만 짓는다(원문에 토큰 모양 0 — 비밀 스캔 · 푸시 보호).
final String _token = 'github_pat_${'T' * 22}_${'a' * 59}';

List<Map<String, Object?>> _fixture(String name) {
  final Map<String, Object?> env = jsonDecode(
    File('../domain_contracts/fixtures/m8/$name.json').readAsStringSync(),
  ) as Map<String, Object?>;
  return (env['rows']! as List<Object?>).cast<Map<String, Object?>>();
}

/// 가짜 GitHub(저장소 하나 · 기본 브랜치 `main`) — 연결 확인이 부르는 다섯 자리만.
class _Gh {
  bool private = true;

  /// 머리 sha(null = 커밋 0 → ref 409).
  String? head = 'c0';

  /// 저장소 읽기 응답 머리 `github-authentication-token-expiration`.
  String? expiry;

  /// 머리 이동을 422 로 거절할 횟수(그사이 머리가 움직인 것처럼).
  int races = 0;
  int made = 0;
  final List<http.Request> log = <http.Request>[];
  final List<Map<String, Object?>> commitBodies = <Map<String, Object?>>[];
  final List<Map<String, Object?>> patchBodies = <Map<String, Object?>>[];

  /// 자리 → 차례로 돌려줄 것(int 상태 · 'net' 던짐).
  final Map<_At, List<Object>> faults = <_At, List<Object>>{};

  late final MockClient client = MockClient(_handle);

  int count(_At at) => log.where((http.Request r) => _atOf(r) == at).length;

  int get writes => log.where((http.Request r) => r.method != 'GET').length;

  static _At _atOf(http.Request r) {
    final List<String> s = r.url.pathSegments.skip(3).toList();
    final String p = s.join('/');
    return switch ((r.method, p)) {
      ('GET', '') => _At.repo,
      ('GET', 'git/ref/heads/main') => _At.ref,
      ('POST', 'git/commits') => _At.newCommit,
      ('PATCH', 'git/refs/heads/main') => _At.moveHead,
      ('GET', _) when p.startsWith('git/commits/') => _At.commit,
      _ => _At.other,
    };
  }

  http.Response _json(
    Object body, [
    int status = 200,
    Map<String, String> extra = const <String, String>{},
  ]) => http.Response.bytes(
    utf8.encode(jsonEncode(body)),
    status,
    headers: <String, String>{'content-type': 'application/json', ...extra},
  );

  Future<http.Response> _handle(http.Request r) async {
    log.add(r);
    final _At at = _atOf(r);
    final List<Object> q = faults[at] ?? <Object>[];
    final Object? fault = q.isEmpty ? null : q.removeAt(0);
    switch (fault) {
      case 'net':
        throw http.ClientException('down');
      case final int status:
        return _json(<String, Object?>{'message': 'fault'}, status);
    }
    return switch (at) {
      _At.repo => _json(
        <String, Object?>{'private': private, 'default_branch': 'main'},
        200,
        <String, String>{'github-authentication-token-expiration': ?expiry},
      ),
      _At.ref =>
        head == null
            ? _json(<String, Object?>{
                'message': 'Git Repository is empty.',
              }, 409)
            : _json(<String, Object?>{
                'object': <String, Object?>{'sha': head},
              }),
      _At.commit => _json(<String, Object?>{
        'tree': <String, Object?>{'sha': 'tree-${r.url.pathSegments.last}'},
      }),
      _At.newCommit => _newCommit(r),
      _At.moveHead => _moveHead(r),
      _At.other => _json(<String, Object?>{'message': 'unexpected'}, 418),
    };
  }

  http.Response _newCommit(http.Request r) {
    commitBodies.add(jsonDecode(r.body) as Map<String, Object?>);
    made++;
    return _json(<String, Object?>{'sha': 'c$made'}, 201);
  }

  http.Response _moveHead(http.Request r) {
    final Map<String, Object?> body =
        jsonDecode(r.body) as Map<String, Object?>;
    patchBodies.add(body);
    if (races > 0) {
      races--;
      head = 'other-$races';
      return _json(<String, Object?>{
        'message': 'Update is not a fast forward',
      }, 422);
    }
    head = body['sha']! as String;
    return _json(<String, Object?>{});
  }
}

enum _At { repo, ref, commit, newCommit, moveHead, other }

GithubArchiveOnboarding _flow(_Gh gh) =>
    GithubArchiveOnboarding(gh.client, sleep: (Duration _) async {});

void _same(GithubArchiveOnboardingOutcome got, Map<String, Object?> r) {
  final String? code = r['reason_code'] as String?;
  expect(got.level.wire, r['level'], reason: '$code');
  expect(got.headline, r['headline'], reason: '$code');
  expect(got.reasonCode, code);
  expect(got.retryable, r['retryable'], reason: '$code');
}

void main() {
  group('🔴 o_08 연결 확인 = 표본 `_github_results`', () {
    /// 표본 코드 → 그 결과를 내는 가짜 서버 · 입력.
    Future<GithubArchiveOnboardingOutcome> run(String? code) async {
      final _Gh gh = _Gh();
      String repo = _repo;
      String token = _token;
      switch (code) {
        case null:
          break;
        case GithubInputResultCodes.empty:
          token = '  ';
        case GithubInputResultCodes.whitespace:
          token = '"$_token"';
        case GithubInputResultCodes.repoInvalid:
          repo = 'https://github.com/$_repo';
        case GithubInputResultCodes.classicToken:
          token = 'ghp_${'a' * 36}';
        case GithubInputResultCodes.tokenInvalid:
          token = 'github_pat_short';
        case GithubArchiveResultCodes.unauthorized:
          gh.faults[_At.repo] = <Object>[401];
        case GithubArchiveResultCodes.repoNotFound:
          gh.faults[_At.repo] = <Object>[404];
        case GithubArchiveResultCodes.repoPublic:
          gh.private = false;
        case GithubArchiveResultCodes.repoEmpty:
          gh.head = null;
        case GithubArchiveResultCodes.noWriteAccess:
          gh.faults[_At.newCommit] = <Object>[403];
        case GithubArchiveResultCodes.rateLimited:
          gh.faults[_At.repo] = <Object>[429];
        case GithubArchiveResultCodes.serverError:
          gh.faults[_At.repo] = <Object>[502, 502, 502];
        case GithubArchiveResultCodes.network:
          gh.faults[_At.repo] = <Object>['net', 'net', 'net'];
        case GithubArchiveResultCodes.badResponse:
          gh.faults[_At.repo] = <Object>[418];
        // 🆕 v1.51(01 §59 · 미결 305) — 머리가 두 번 연달아 움직임.
        case GithubArchiveResultCodes.headMoving:
          gh.races = 2;
        default:
          fail('표본에 모르는 코드 $code');
      }
      final GithubArchiveOnboardingOutcome o = await _flow(gh)
          .connect(repo: repo, token: token);
      // 🔴 입력 문제 = 망 0 · 공개 · 빈 저장소 = 쓰기 0.
      if (code != null && GithubInputResultCodes.values.contains(code)) {
        expect(gh.log, isEmpty, reason: code);
      }
      if (code == GithubArchiveResultCodes.repoPublic ||
          code == GithubArchiveResultCodes.repoEmpty) {
        expect(gh.writes, 0, reason: code);
      }
      return o;
    }

    test('16줄(🆕 v1.51 머리 움직임 +1) = 결과 그대로(등급 · 글자 · 코드 · 재시도)', () async {
      final List<Map<String, Object?>> rows = _fixture(
        'onboarding_github_results',
      );
      expect(rows, hasLength(16));
      final Set<String?> seen = <String?>{};
      for (final Map<String, Object?> r in rows) {
        expect(r['id'], 'CONNECTION_TEST');
        final String? code = r['reason_code'] as String?;
        seen.add(code);
        _same(await run(code), r);
      }
      expect(seen, <String?>{
        null,
        ...GithubInputResultCodes.values,
        ...GithubArchiveResultCodes.values,
      });
    });

    test('표본 BLOCKED 중 사람이 고칠 다섯 = FAILED 로 적는 사유(입력 · 응답 꼴 = 아님)', () {
      final Set<String> blockedNet = <String>{
        for (final Map<String, Object?> r in _fixture(
          'onboarding_github_results',
        ))
          if (r['level'] == 'BLOCKED' &&
              GithubArchiveResultCodes.values.contains(r['reason_code']))
            r['reason_code']! as String,
      };
      expect(
        kGithubArchiveConnectFailedCodes,
        blockedNet.difference(<String>{GithubArchiveResultCodes.badResponse}),
      );
    });
  });

  group('o_08 흐름', () {
    test('통과 = 빈 커밋 한 번(바탕 = 지금 머리 · 트리 그대로 · force false · blob · tree 0) · 토큰 = 머리글만', () async {
      final _Gh gh = _Gh()..expiry = '2027-02-28 15:00:00 UTC';
      final GithubArchiveOnboardingOutcome o = await _flow(gh)
          .connect(repo: '  $_repo\n', token: ' $_token ');
      expect(o.level, UiLevel.ok);
      expect(o.tokenExpiresUtc, DateTime.utc(2027, 2, 28, 15));
      expect(gh.commitBodies, <Map<String, Object?>>[
        <String, Object?>{
          'message': kGithubArchiveOnboardingCommitMessage,
          'tree': 'tree-c0',
          'parents': <String>['c0'],
        },
      ]);
      expect(gh.patchBodies, <Map<String, Object?>>[
        <String, Object?>{'sha': 'c1', 'force': false},
      ]);
      expect(gh.head, 'c1');
      expect(gh.count(_At.other), 0);
      expect(gh.writes, 2);
      for (final http.Request r in gh.log) {
        expect(r.url.path, startsWith('/repos/aaq-owner/aaq-archive'));
        expect(r.headers['Authorization'], 'Bearer $_token');
        expect(r.body, isNot(contains(_token)));
      }
      expect(kGithubArchiveOnboardingCommitMessage, isNot(contains('aaq-')));
    });

    test('만료 머리 없음 = 기한 null(만료 없는 토큰) · 꼴 틀림 = null(통과는 그대로)', () async {
      for (final String? raw in <String?>[null, 'someday']) {
        final _Gh gh = _Gh()..expiry = raw;
        final GithubArchiveOnboardingOutcome o = await _flow(gh)
            .connect(repo: _repo, token: _token);
        expect(o.level, UiLevel.ok, reason: raw);
        expect(o.tokenExpiresUtc, isNull, reason: raw);
      }
    });

    test('🔴 공개 저장소 = 커밋 · 머리 이동 0 · 빈 저장소 = 쓰기 0', () async {
      final _Gh pub = _Gh()..private = false;
      expect(
        (await _flow(pub).connect(repo: _repo, token: _token)).reasonCode,
        GithubArchiveResultCodes.repoPublic,
      );
      expect(pub.writes, 0);
      // 🔴 커밋 단계로 가지 않는다(저장소 읽기 한 번 · 머리 읽기 한 번뿐 — 커밋의 다시 확인에 기대지 않는다).
      expect(pub.count(_At.repo), 1);
      expect(pub.count(_At.ref), 1);
      expect(pub.log, hasLength(2));
      final _Gh empty = _Gh()..head = null;
      expect(
        (await _flow(empty).connect(repo: _repo, token: _token)).reasonCode,
        GithubArchiveResultCodes.repoEmpty,
      );
      expect(empty.writes, 0);
      expect(empty.count(_At.repo), 1);
      expect(empty.log, hasLength(2));
    });

    test('🔴 저장소 읽기 뒤 공개로 바뀜 = 커밋 단계 다시 확인에서 거부(쓰기 0)', () async {
      final _Gh gh = _Gh();
      int reads = 0;
      final MockClient c = MockClient((http.Request r) async {
        final bool repoRead =
            r.method == 'GET' && r.url.pathSegments.length == 3;
        if (repoRead) reads++;
        gh.private = !(repoRead && reads == 2);
        return gh._handle(r);
      });
      final GithubArchiveOnboardingOutcome o = await GithubArchiveOnboarding(
        c,
        sleep: (Duration _) async {},
      ).connect(repo: _repo, token: _token);
      expect(o.reasonCode, GithubArchiveResultCodes.repoPublic);
      expect(gh.writes, 0);
    });

    test('머리 이동 422 한 번 = 처음부터 한 번 더 → 통과(덮지 않음 · force false)', () async {
      final _Gh gh = _Gh()..races = 1;
      final GithubArchiveOnboardingOutcome o = await _flow(gh)
          .connect(repo: _repo, token: _token);
      expect(o.level, UiLevel.ok);
      expect(gh.count(_At.repo), 4); // probe · commit 안 읽기 × 2
      expect(gh.count(_At.newCommit), 2);
      expect(gh.commitBodies.last['parents'], <String>['other-0']);
      expect(
        gh.patchBodies.map((Map<String, Object?> b) => b['force']),
        <Object?>[false, false],
      );
    });

    test('머리 이동 422 두 번 = 🆕 v1.51 GITHUB_HEAD_MOVING(다른 곳에서 올리는 중 · WATCH · 재시도) · 세 번째 시도 0', () async {
      final _Gh gh = _Gh()..races = 2;
      final GithubArchiveOnboardingOutcome o = await _flow(gh)
          .connect(repo: _repo, token: _token);
      expect(o.level, UiLevel.watch);
      expect(o.reasonCode, GithubArchiveResultCodes.headMoving);
      expect(o.headline, '다른 곳에서 이 저장소에 올리는 중입니다. 잠시 뒤 다시 확인하십시오.');
      expect(o.headline, isNot(contains('서버')));
      expect(o.retryable, isTrue);
      expect(gh.count(_At.newCommit), 2);
    });

    test('🔴 쓰기 권한 없음 = 머리 이동 0 · 머리 이동 403 = 같은 글자', () async {
      final _Gh a = _Gh()..faults[_At.newCommit] = <Object>[403];
      expect(
        (await _flow(a).connect(repo: _repo, token: _token)).reasonCode,
        GithubArchiveResultCodes.noWriteAccess,
      );
      expect(a.count(_At.moveHead), 0);
      final _Gh b = _Gh()..faults[_At.moveHead] = <Object>[403];
      expect(
        (await _flow(b).connect(repo: _repo, token: _token)).reasonCode,
        GithubArchiveResultCodes.noWriteAccess,
      );
    });

    test('🔴 토큰 · 저장소 이름 = 결과 · 흐름 · 오류 글자에 0', () async {
      for (final List<Object> f in <List<Object>>[
        <Object>[401],
        <Object>['net', 'net', 'net'],
        <Object>[418],
      ]) {
        final _Gh gh = _Gh()..faults[_At.repo] = List<Object>.of(f);
        final GithubArchiveOnboardingOutcome o = await _flow(gh)
            .connect(repo: _repo, token: _token);
        for (final String s in <String>[
          o.headline,
          '${o.reasonCode}',
          '$o',
          '${_flow(gh)}',
        ]) {
          expect(s, isNot(contains('github_pat_')));
          expect(s, isNot(contains('aaq-')));
        }
      }
    });
  });

  group('입력 꼴(망 0)', () {
    test('차례 = 빈 칸 → 빈칸 · 따옴표 → 저장소 → Classic → 토큰', () {
      String? p(String? repo, String? token) =>
          githubArchiveInputProblem(repo: repo, token: token);
      expect(p(null, _token), GithubInputResultCodes.empty);
      expect(p(_repo, ''), GithubInputResultCodes.empty);
      expect(p('bad repo', 'ghp_x'), GithubInputResultCodes.whitespace);
      expect(p(_repo, "'$_token'"), GithubInputResultCodes.whitespace);
      expect(p(_repo, '$_token`'), GithubInputResultCodes.whitespace);
      expect(p('just-name', 'ghp_x'), GithubInputResultCodes.repoInvalid);
      expect(p('a/b/c', _token), GithubInputResultCodes.repoInvalid);
      expect(p('-owner/x', _token), GithubInputResultCodes.repoInvalid);
      expect(p('owner/..', _token), GithubInputResultCodes.repoInvalid);
      expect(p(_repo, 'ghp_whatever'), GithubInputResultCodes.classicToken);
      for (final String t in <String>[
        'gho_${'a' * 36}',
        'ghs_${'a' * 36}',
        'github_pat_tooShort',
        'github_pat_${'a' * 241}',
        'github_pat_${'a' * 20}-${'b' * 20}',
        _token.substring(11),
      ]) {
        expect(p(_repo, t), GithubInputResultCodes.tokenInvalid, reason: t);
      }
      expect(p(' $_repo ', '\n$_token\n'), isNull);
      expect(p(_repo, 'github_pat_${'a' * 30}'), isNull);
      expect(p(_repo, 'github_pat_${'a' * 240}'), isNull);
      expect(p('a/b', _token), isNull);
    });

    test('칸 하나씩 = 같은 판정(붙여넣기 칸)', () {
      expect(githubRepoProblem(''), GithubInputResultCodes.empty);
      expect(githubRepoProblem('a /b'), GithubInputResultCodes.whitespace);
      expect(githubRepoProblem('ab'), GithubInputResultCodes.repoInvalid);
      expect(githubRepoProblem(' $_repo '), isNull);
      expect(githubTokenProblem(' '), GithubInputResultCodes.empty);
      expect(githubTokenProblem('"x"'), GithubInputResultCodes.whitespace);
      expect(githubTokenProblem('ghp_x'), GithubInputResultCodes.classicToken);
      expect(githubTokenProblem('x'), GithubInputResultCodes.tokenInvalid);
      expect(githubTokenProblem('$_token\n'), isNull);
    });
  });

  group('종류 → 코드(1:1)', () {
    test('공통 아홉 + 🆕 머리 움직임 = 계약 코드 열 · 엔진만 하나 = 입력 빈 칸', () {
      final Map<GithubArchiveErrorKind, String> shared =
          <GithubArchiveErrorKind, String>{
            for (final GithubArchiveErrorKind k
                in GithubArchiveErrorKind.values)
              if (k != GithubArchiveErrorKind.missingToken &&
                  k != GithubArchiveErrorKind.nonFastForward)
                k: githubArchiveResultCodeOf(k),
          };
      expect(<String>{
        ...shared.values,
        githubArchiveResultCodeOf(GithubArchiveErrorKind.nonFastForward),
      }, GithubArchiveResultCodes.values);
      expect(shared, hasLength(9));
      expect(
        githubArchiveFailureOutcome(GithubArchiveErrorKind.missingToken),
        githubArchiveInputOutcome(GithubInputResultCodes.empty),
      );
      final GithubArchiveOnboardingOutcome nff = githubArchiveFailureOutcome(
        GithubArchiveErrorKind.nonFastForward,
      );
      expect(
        (nff.level, nff.reasonCode, nff.retryable),
        (UiLevel.watch, GithubArchiveResultCodes.headMoving, true),
      );
      expect(
        () => GithubArchiveOnboardingText.failure('NOPE'),
        throwsArgumentError,
      );
      expect(
        () => GithubArchiveOnboardingText.input('NOPE'),
        throwsArgumentError,
      );
    });
  });

  group('토큰 만료 날글자 → UTC', () {
    test('UTC · GMT · Z · ±HHMM · ±HH:MM · T 구분 · 못 읽음 = null', () {
      expect(
        githubTokenExpiryUtc('2027-01-31 15:00:00 UTC'),
        DateTime.utc(2027, 1, 31, 15),
      );
      expect(
        githubTokenExpiryUtc(' 2027-01-31 15:00:00 GMT '),
        DateTime.utc(2027, 1, 31, 15),
      );
      expect(
        githubTokenExpiryUtc('2027-01-31T15:00:00Z'),
        DateTime.utc(2027, 1, 31, 15),
      );
      expect(
        githubTokenExpiryUtc('2027-02-01 00:30:00 +0900'),
        DateTime.utc(2027, 1, 31, 15, 30),
      );
      expect(
        githubTokenExpiryUtc('2027-02-01 00:30:00 +09:30'),
        DateTime.utc(2027, 1, 31, 15),
      );
      expect(
        githubTokenExpiryUtc('2027-01-31 10:00:00 -0500'),
        DateTime.utc(2027, 1, 31, 15),
      );
      for (final String? bad in <String?>[
        null,
        '',
        '2027-01-31',
        '2027-01-31 15:00:00',
        '2027-02-30 15:00:00 UTC',
        '2027-01-31 24:00:00 UTC',
        '2027-01-31 15:00:00 +1500',
        '2027-01-31 15:00:00 +0960',
        '2027-01-31 15:00:00 KST',
        'Sun, 31 Jan 2027 15:00:00 GMT',
      ]) {
        expect(githubTokenExpiryUtc(bad), isNull, reason: bad);
      }
    });
  });

  group('저장 — 이름 = 금고 밖 파일 · 토큰 = 금고', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('r308_gh_'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('이름 파일 왕복 · 없음 · 꼴 틀림 = null · 임시 파일 0', () async {
      final GithubArchiveRepoFile f = GithubArchiveRepoFile(
        '${dir.path}/settings/github_archive.json',
      );
      expect(await f.read(), isNull);
      await f.write(_repo);
      expect(await f.read(), _repo);
      expect(jsonDecode(File(f.path).readAsStringSync()), <String, Object?>{
        'repo': _repo,
      });
      expect(File('${f.path}.tmp').existsSync(), isFalse);
      expect('$f', isNot(contains('aaq-')));
      for (final String body in <String>[
        'not json',
        '[]',
        '{"repo": 3}',
        '{"repo": "no-slash"}',
        '{}',
      ]) {
        File(f.path).writeAsStringSync(body);
        expect(await f.read(), isNull, reason: body);
      }
      await f.delete();
      expect(File(f.path).existsSync(), isFalse);
      await f.delete();
      expect(() => f.write('bad name'), throwsArgumentError);
      expect(File(f.path).existsSync(), isFalse);
    });

    test('통과 뒤 저장 = 이름 파일 + 금고 토큰(앞뒤 빈칸 뗌) · 다른 금고 칸 0', () async {
      final MemorySecretVault vault = MemorySecretVault();
      final GithubArchiveRepoFile f = GithubArchiveRepoFile(
        '${dir.path}/gh.json',
      );
      await storeGithubArchiveConnection(
        vault,
        f,
        repo: ' $_repo ',
        token: '$_token\n',
      );
      expect(await f.read(), _repo);
      expect(await vault.read(GithubArchiveRemote.tokenId), _token);
      expect(await vault.ids(), <SecretId>{GithubArchiveRemote.tokenId});
      // 🔴 저장소 이름은 금고에 없다(362 ⓐ — 금고 값 = 백업 시크릿 스캔의 정확 값).
      for (final SecretId id in await vault.ids()) {
        expect(await vault.read(id), isNot(contains('aaq-')));
      }
    });

    test('🔴 꼴 틀림 = ArgumentError · 파일 · 금고 쓰기 0', () async {
      final MemorySecretVault vault = MemorySecretVault();
      final GithubArchiveRepoFile f = GithubArchiveRepoFile(
        '${dir.path}/gh.json',
      );
      for (final (String repo, String token) in <(String, String)>[
        ('nope', _token),
        (_repo, 'ghp_classic'),
      ]) {
        await expectLater(
          storeGithubArchiveConnection(vault, f, repo: repo, token: token),
          throwsArgumentError,
        );
      }
      expect(File(f.path).existsSync(), isFalse);
      expect(await vault.ids(), isEmpty);
    });

    test('🔴 금고 실패 = 이름 파일을 앞 값으로 되돌림(없었으면 지움) · 실패는 그대로 던진다', () async {
      final _BrokenVault vault = _BrokenVault();
      final GithubArchiveRepoFile f = GithubArchiveRepoFile(
        '${dir.path}/gh.json',
      );
      await expectLater(
        storeGithubArchiveConnection(vault, f, repo: _repo, token: _token),
        throwsA(isA<SecretVaultError>()),
      );
      expect(File(f.path).existsSync(), isFalse);
      await f.write('old-owner/old-archive');
      await expectLater(
        storeGithubArchiveConnection(vault, f, repo: _repo, token: _token),
        throwsA(isA<SecretVaultError>()),
      );
      expect(await f.read(), 'old-owner/old-archive');
    });

    test(
      '🔴 이름 파일 실패 = 금고 쓰기 0(차례 = 이름 → 금고 · 새 토큰 + 옛 이름으로 남지 않게) · 실패는 그대로 던진다',
      () async {
        final MemorySecretVault vault = MemorySecretVault();
        // 폴더 자리에 파일이 있다 = 이름 파일을 쓸 수 없다.
        File('${dir.path}/blocker').writeAsStringSync('x');
        final GithubArchiveRepoFile f = GithubArchiveRepoFile(
          '${dir.path}/blocker/gh.json',
        );
        await expectLater(
          storeGithubArchiveConnection(vault, f, repo: _repo, token: _token),
          throwsA(isA<FileSystemException>()),
        );
        expect(await vault.ids(), isEmpty);
      },
    );
  });
}

/// 쓰기가 늘 실패하는 금고.
final class _BrokenVault implements SecretVault {
  @override
  Future<String?> read(SecretId id) async => null;

  @override
  Future<void> write(SecretId id, String value) async =>
      throw const SecretVaultError('broken');

  @override
  Future<void> delete(SecretId id) async {}

  @override
  Future<Set<SecretId>> ids() async => <SecretId>{};
}
