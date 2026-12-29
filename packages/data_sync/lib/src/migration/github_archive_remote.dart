// GitHub 비공개 아카이브 저장소 — [ArchiveRemote] 실물(D9 · 설계 13 §8 R336 · R330 D9b · 01 §6-7 · SPEC v2.48 04 §3-1 v2.45 ⑧).
//
// 🔵 GitHub REST 문서(2026-12-03 직접 확인): 내용 읽기 `GET /repos/{o}/{r}/contents/{path}` + `application/vnd.github.raw+json`
//    = 날바이트(1~100 MB 는 raw · object 만 · 100 MB 넘으면 안 됨) · 폴더 목록은 1,000개 상한 → 목록은 Git Trees API(`tree_sha` =
//    SHA 또는 브랜치 이름) · 쓰기 = Git Data API(blob 201 → tree 201(`base_tree` = 기존 항목 유지 · 같은 경로만 덮음) →
//    commit 201 → `PATCH git/refs/heads/{브랜치}` 200 · `force` 기본 false) · 과속 = 403 또는 429 + `x-ratelimit-remaining: 0`
//    (2차 상한 = 403 · 429 · `retry-after` 는 있을 때만).
// 🔴 쓰기 = **비공개 저장소만**(SPEC ⑧ · 계약 1.48 o_08 `GITHUB_REPO_PUBLIC_REJECTED` 결) — 커밋마다 먼저 저장소를 읽어 `private` 가
//    참이 아니면 아무것도 쓰지 않는다(blob 도 0). 읽기는 막지 않는다(받기 · 복원은 sha · 체인이 지킨다).
// 🔴 force 0 — 머리 이동 = 언제나 `force: false`. 그사이 머리가 움직였으면(422 · 409) [GithubArchiveErrorKind.nonFastForward] 로
//    던지고 다시 하지 않는다(부르는 쪽이 머리를 다시 읽고 처음부터 — 올리기는 멱등).
// 🔴 토큰 = 금고 [GithubArchiveRemote.tokenId] 를 부를 때마다 읽는다(E11d 회전이 재기동 없이 먹게) · 토큰은 어떤 문자열(`toString` ·
//    오류 · 기록)에도 나오지 않는다. 저장소 이름은 금고에 두지 않고 만들 때 받는다 — 금고 값은 백업 시크릿 스캔의 정확 값이 된다(R336).
// 🔵 다시 하기 = 망 · 시간 초과 · 5xx 만([backoff]) — 과속은 기다려도 바로 풀리지 않으니 곧장 [GithubArchiveErrorKind.rateLimited].
//    blob · tree · commit 은 내용 주소라 같은 것을 두 번 만들어도 같은 sha · 머리 이동을 다시 보내도 같은 sha 면 그대로다.
//    🆕 R463(미결 628) — 보안 연결을 맺다가 끊긴 것도 망이다(요청은 아직 나가지 않았다). commit 은 만든 시각이 달라 다른 sha 가 될 수 있지만
//    머리는 마지막에 받은 sha 로 한 번만 옮긴다 = 브랜치에는 하나만 선다. 인증서가 틀린 것은 되풀이하지 않는다.
// 🟡 오류 종류 9 = 계약 1.48(R304 · PR #409 · 미병합) `GithubArchiveResultCodes` 와 1:1(연결 시험 o_08 = R308 이 잇는다) ·
//    [GithubArchiveErrorKind.missingToken] · [GithubArchiveErrorKind.nonFastForward] = 엔진만.
// 🟡 부르는 곳(일일 아카이브 커밋 D9c · S09 «지금 백업» D9d · 옛 폰 4단계 D9e · 새 폰 받기 D9f · 비상 복원 D9g · o_08 연결 시험 R308)
//    = 다음 조각들 — 지금 앱에서 부르는 곳 0.
// 🆕 R356(01 §8 미결 366 ⓑ) — [GithubArchiveRemote.commitReplacing] = 같은 한 커밋에 지우기(트리 항목 `sha: null` — 문서 2026-12-11
//    확인: «null 이면 그 파일을 지운다» · 없는 파일을 지우면 오류) · 지우기도 비공개 · 머리 · force 0 규칙 그대로.

import 'dart:async';
import 'dart:convert';
import 'dart:io' show TlsException;
import 'dart:typed_data';

import 'package:core_engine/core_engine.dart';
import 'package:http/http.dart' as http;

import '../market/tls_failure.dart';
import 'ledger_backup_remote.dart' show ArchiveRemote, ArchiveRemoteReplace;

/// GitHub 아카이브 실패 종류.
enum GithubArchiveErrorKind {
  /// 금고에 토큰이 없다(망에 가지 않았다) — 엔진만.
  missingToken,

  /// 토큰이 거절됐다(401 — 틀린 토큰 · 만료된 토큰) · 계약 `GITHUB_UNAUTHORIZED`.
  unauthorized,

  /// 저장소가 없다 · 토큰이 그 저장소를 보지 못한다(404) · 계약 `GITHUB_REPO_NOT_FOUND`.
  repoNotFound,

  /// 🔴 공개 저장소다 — 쓰기 0 · 계약 `GITHUB_REPO_PUBLIC_REJECTED`.
  repoPublic,

  /// 저장소에 커밋이 하나도 없다 — 얹을 머리가 없다(쓰기 0) · 계약 `GITHUB_REPO_EMPTY`.
  repoEmpty,

  /// 토큰에 그 저장소 권한이 없다(과속이 아닌 403) · 계약 `GITHUB_WRITE_DENIED`.
  noWriteAccess,

  /// 과속(429 · 403 + 남은 횟수 0 · `retry-after`) · 계약 `GITHUB_RATE_LIMITED`.
  rateLimited,

  /// 서버 오류(5xx) · 계약 `GITHUB_SERVER_ERROR`.
  serverError,

  /// 망 · 시간 초과 · 계약 `GITHUB_NETWORK`.
  network,

  /// 그 밖의 HTTP · 응답 꼴이 틀렸다 · 계약 `GITHUB_BAD_RESPONSE`.
  badResponse,

  /// 🔴 머리가 그사이 움직였다(머리 이동 422 · 409 — 덮지 않는다) — 엔진만 · 부르는 쪽이 처음부터 다시.
  nonFastForward,
}

/// GitHub 아카이브 실패 — 🔴 토큰 · 저장소 이름 · 경로 없음(종류 · HTTP 상태 · 시도 수만).
class GithubArchiveError implements Exception {
  /// 실패를 만든다.
  const GithubArchiveError(this.kind, {this.statusCode, this.attempts = 1});

  /// 종류.
  final GithubArchiveErrorKind kind;

  /// HTTP 상태(있으면).
  final int? statusCode;

  /// 시도 수.
  final int attempts;

  @override
  String toString() =>
      'GithubArchiveError(${kind.name}'
      '${statusCode == null ? '' : ' · HTTP $statusCode'}'
      '${attempts > 1 ? ' · 시도 $attempts' : ''})';
}

/// 기다리기(시험은 바로 돌아오는 것을 넣는다).
typedef GithubArchiveSleep = Future<void> Function(Duration);

Future<void> _realSleep(Duration d) => Future<void>.delayed(d);

/// 저장소 읽기 결과 — 연결 시험(o_08 · R308)이 쓴다. [tokenExpiration] = 응답 머리
/// `github-authentication-token-expiration` 날글자(만료 없는 토큰 · 머리 없음 = null · R304 «만료일 → `verifiedUntil`»)
/// — 꼴 풀기는 부르는 쪽(R308).
typedef GithubArchiveRepoInfo = ({
  bool private,
  String defaultBranch,
  String? headSha,
  String? tokenExpiration,
});

typedef _Repo = ({bool private, String defaultBranch, String? tokenExpiration});

// GitHub 소유자 = 영숫자 · 하이픈(1~39자 · 하이픈으로 시작 0) · 저장소 = 영숫자 · `.` · `_` · `-`(1~100자 · `.` · `..` 0).
final RegExp _ownerShape = RegExp(r'^[A-Za-z0-9][A-Za-z0-9-]{0,38}$');
final RegExp _nameShape = RegExp(r'^[A-Za-z0-9._-]{1,100}$');

/// 저장소 이름(`소유자/이름`) 꼴인가 — 망에 가지 않는다.
bool isGithubRepoName(String repo) {
  final List<String> p = repo.split('/');
  return p.length == 2 &&
      _ownerShape.hasMatch(p[0]) &&
      _nameShape.hasMatch(p[1]) &&
      p[1] != '.' &&
      p[1] != '..';
}

/// 저장소 안 경로 꼴인가 — `/` 구분 · 빈 칸 · `.` · `..` · 역슬래시 · 제어 글자 0.
bool _isRepoPath(String path) {
  if (path.isEmpty || path.contains(r'\')) return false;
  for (final String s in path.split('/')) {
    if (s.isEmpty || s == '.' || s == '..') return false;
    if (s.codeUnits.any((int c) => c < 0x20 || c == 0x7f)) return false;
  }
  return true;
}

/// GitHub 비공개 아카이브 저장소 — [ArchiveRemote] 실물(R336 · R330 D9b) · 🆕 지우기 한 커밋 [ArchiveRemoteReplace](R356).
class GithubArchiveRemote implements ArchiveRemoteReplace {
  /// 어댑터를 만든다 — [repo] = `소유자/이름` · 토큰 = [vault] 의 [tokenId].
  GithubArchiveRemote(
    this._http,
    this._vault, {
    required this.repo,
    Uri? apiBase,
    this.timeout = const Duration(seconds: 30),
    this.transferTimeout = const Duration(minutes: 10),
    this.backoff = const <Duration>[Duration(seconds: 1), Duration(seconds: 2)],
    GithubArchiveSleep? sleep,
  }) : apiBase = apiBase ?? Uri.parse('https://api.github.com'),
       _sleep = sleep ?? _realSleep {
    if (this.apiBase.scheme != 'https' || this.apiBase.host.isEmpty) {
      throw ArgumentError('GitHub API 주소는 https 여야 한다');
    }
    if (!isGithubRepoName(repo)) {
      throw ArgumentError.value(repo.length, 'repo', '`소유자/이름` 꼴이 아니다(길이)');
    }
  }

  final http.Client _http;
  final SecretVault _vault;
  final GithubArchiveSleep _sleep;

  /// 저장소(`소유자/이름`).
  final String repo;

  /// API 바탕.
  final Uri apiBase;

  /// 시도 한 번의 상한(JSON 호출).
  final Duration timeout;

  /// 시도 한 번의 상한(큰 바이트 — blob 만들기 · 내용 읽기).
  final Duration transferTimeout;

  /// 재시도 전 기다림(길이 = 최대 재시도 수).
  final List<Duration> backoff;

  /// 🔴 Fine-grained 토큰 칸(저장소 하나 · Contents 읽기 · 쓰기) — 채우는 곳 = o_08(R308).
  static final SecretId tokenId = SecretId('github.archive_token');

  Future<String> _token() async {
    final String? v = await _vault.read(tokenId);
    if (v == null || v.isEmpty) {
      throw const GithubArchiveError(GithubArchiveErrorKind.missingToken);
    }
    return v;
  }

  Uri _api(List<String> segments) => apiBase.replace(
    pathSegments: <String>[
      ...apiBase.pathSegments.where((String s) => s.isNotEmpty),
      'repos',
      ...repo.split('/'),
      ...segments,
    ],
  );

  static Map<String, String> _headers(
    String token, {
    String accept = 'application/vnd.github+json',
    bool json = false,
  }) => <String, String>{
    'Authorization': 'Bearer $token',
    'Accept': accept,
    'X-GitHub-Api-Version': '2022-11-28',
    'User-Agent': 'AutoAlphaQuant',
    if (json) 'Content-Type': 'application/json; charset=utf-8',
  };

  /// 보내고 받는다 — 망 · 시간 초과 · 5xx 는 [backoff] 만큼 다시. 마지막 응답(망 실패 = null)과 시도 수.
  Future<(http.Response?, int)> _send(
    Future<http.Response> Function() call, {
    Duration? limit,
  }) async {
    for (int attempt = 1; ; attempt++) {
      http.Response? r;
      try {
        r = await call().timeout(limit ?? timeout);
      } on TimeoutException {
        r = null;
      } on http.ClientException {
        r = null;
      } on TlsException catch (e) {
        if (isBadCertificate(e)) return (null, attempt);
        r = null;
      }
      final bool again = r == null || r.statusCode >= 500;
      if (!again || attempt > backoff.length) return (r, attempt);
      await _sleep(backoff[attempt - 1]);
    }
  }

  static bool _rateLimited(http.Response r) {
    if (r.statusCode == 429) return true;
    if (r.statusCode != 403) return false;
    if (r.headers['x-ratelimit-remaining'] == '0') return true;
    if (r.headers.containsKey('retry-after')) return true;
    return utf8
        .decode(r.bodyBytes, allowMalformed: true)
        .toLowerCase()
        .contains('rate limit');
  }

  static GithubArchiveError _errorOf(http.Response? r, int attempts) {
    if (r == null) {
      return GithubArchiveError(
        GithubArchiveErrorKind.network,
        attempts: attempts,
      );
    }
    final int c = r.statusCode;
    final GithubArchiveErrorKind kind = switch (c) {
      401 => GithubArchiveErrorKind.unauthorized,
      403 || 429 when _rateLimited(r) => GithubArchiveErrorKind.rateLimited,
      403 => GithubArchiveErrorKind.noWriteAccess,
      404 => GithubArchiveErrorKind.repoNotFound,
      409 => GithubArchiveErrorKind.repoEmpty,
      >= 500 => GithubArchiveErrorKind.serverError,
      _ => GithubArchiveErrorKind.badResponse,
    };
    return GithubArchiveError(kind, statusCode: c, attempts: attempts);
  }

  static Object? _json(http.Response r) {
    try {
      return jsonDecode(utf8.decode(r.bodyBytes));
    } on FormatException {
      return null;
    }
  }

  static GithubArchiveError _bad(http.Response r) => GithubArchiveError(
    GithubArchiveErrorKind.badResponse,
    statusCode: r.statusCode,
  );

  /// JSON 객체 하나 — [ok] 가 아니면 [_errorOf] · 꼴이 틀리면 badResponse.
  Future<Map<String, Object?>> _object(
    Future<http.Response> Function() call,
    int ok, {
    Duration? limit,
  }) async {
    final (http.Response? r, int attempts) = await _send(call, limit: limit);
    if (r == null || r.statusCode != ok) throw _errorOf(r, attempts);
    final Object? body = _json(r);
    if (body is! Map<String, Object?>) throw _bad(r);
    return body;
  }

  static String _string(Map<String, Object?> m, String key) {
    final Object? v = m[key];
    if (v is String && v.isNotEmpty) return v;
    throw const GithubArchiveError(GithubArchiveErrorKind.badResponse);
  }

  Future<_Repo> _repoOf(String token) async {
    final (http.Response? r, int attempts) = await _send(
      () => _http.get(_api(const <String>[]), headers: _headers(token)),
    );
    if (r == null || r.statusCode != 200) throw _errorOf(r, attempts);
    final Object? m = _json(r);
    if (m is! Map<String, Object?>) throw _bad(r);
    final Object? private = m['private'];
    if (private is! bool) throw _bad(r);
    final String? expiry = r.headers['github-authentication-token-expiration']
        ?.trim();
    return (
      private: private,
      defaultBranch: _string(m, 'default_branch'),
      tokenExpiration: expiry == null || expiry.isEmpty ? null : expiry,
    );
  }

  List<String> _refPath(String branch, {bool update = false}) => <String>[
    'git',
    if (update) 'refs' else 'ref',
    'heads',
    ...branch.split('/'),
  ];

  /// 머리 sha — 커밋 0(409 · 브랜치 없음 404) = null.
  Future<String?> _headOf(String token, String branch) async {
    final (http.Response? r, int attempts) = await _send(
      () => _http.get(_api(_refPath(branch)), headers: _headers(token)),
    );
    if (r != null && (r.statusCode == 409 || r.statusCode == 404)) return null;
    if (r == null || r.statusCode != 200) throw _errorOf(r, attempts);
    final Object? body = _json(r);
    final Object? object = body is Map<String, Object?> ? body['object'] : null;
    if (object is! Map<String, Object?>) throw _bad(r);
    return _string(object, 'sha');
  }

  /// 저장소 읽기(o_08 연결 시험 · R308) — 공개 여부 · 기본 브랜치 · 머리(커밋 0 = null) · 토큰 만료 날글자. 쓰기 0.
  Future<GithubArchiveRepoInfo> probe() async {
    final String token = await _token();
    final _Repo info = await _repoOf(token);
    return (
      private: info.private,
      defaultBranch: info.defaultBranch,
      headSha: await _headOf(token, info.defaultBranch),
      tokenExpiration: info.tokenExpiration,
    );
  }

  /// 기본 브랜치 머리의 [path] 바이트 — 없음 = null(저장소가 보일 때만 · 안 보이면 그 실패를 던진다).
  @override
  Future<Uint8List?> read(String path) async {
    if (!_isRepoPath(path)) {
      throw ArgumentError.value(path.length, 'path', '저장소 경로 꼴이 아니다(길이)');
    }
    final String token = await _token();
    final (http.Response? r, int attempts) = await _send(
      () => _http.get(
        _api(<String>['contents', ...path.split('/')]),
        headers: _headers(token, accept: 'application/vnd.github.raw+json'),
      ),
      limit: transferTimeout,
    );
    if (r != null && r.statusCode == 200) return r.bodyBytes;
    if (r != null && r.statusCode == 404) {
      // 🔴 404 = 파일 없음 · 저장소를 못 봄 둘 다 — 저장소가 보일 때만 «없음»(토큰을 잃은 폰이 «백업 없음»으로 읽지 않게).
      await _repoOf(token);
      return null;
    }
    throw _errorOf(r, attempts);
  }

  /// 기본 브랜치 머리의 [dir] 바로 아래 **파일** 이름(Git Trees — 1,000개 상한 없음) · 폴더 · 커밋 없음 = 빈 목록.
  @override
  Future<List<String>> list(String dir) async {
    if (!_isRepoPath(dir)) {
      throw ArgumentError.value(dir.length, 'dir', '저장소 경로 꼴이 아니다(길이)');
    }
    final String token = await _token();
    final _Repo info = await _repoOf(token);
    // 커밋 0 · 브랜치 없음 = 트리 404 · 409 → 빈 목록.
    String tree = info.defaultBranch;
    for (final String seg in dir.split('/')) {
      final List<Map<String, Object?>>? entries = await _treeOf(token, tree);
      if (entries == null) return <String>[];
      final Map<String, Object?>? sub = entries
          .where((Map<String, Object?> e) => e['path'] == seg)
          .where((Map<String, Object?> e) => e['type'] == 'tree')
          .firstOrNull;
      if (sub == null) return <String>[];
      tree = _string(sub, 'sha');
    }
    final List<Map<String, Object?>>? entries = await _treeOf(token, tree);
    if (entries == null) return <String>[];
    return <String>[
      for (final Map<String, Object?> e in entries)
        if (e['type'] == 'blob') _string(e, 'path'),
    ];
  }

  /// 트리 항목(재귀 0) — 없음(404 · 409) = null · 잘림 = badResponse.
  Future<List<Map<String, Object?>>?> _treeOf(String token, String sha) async {
    final (http.Response? r, int attempts) = await _send(
      () => _http.get(
        _api(<String>['git', 'trees', ...sha.split('/')]),
        headers: _headers(token),
      ),
    );
    if (r != null && (r.statusCode == 404 || r.statusCode == 409)) return null;
    if (r == null || r.statusCode != 200) throw _errorOf(r, attempts);
    final Object? body = _json(r);
    if (body is! Map<String, Object?> || body['truncated'] == true) {
      throw _bad(r);
    }
    final Object? tree = body['tree'];
    if (tree is! List<Object?>) throw _bad(r);
    return <Map<String, Object?>>[
      for (final Object? e in tree)
        if (e is Map<String, Object?>) e else throw _bad(r),
    ];
  }

  /// [files] 를 기본 브랜치 머리 위 **한 커밋**으로 더한다(`base_tree` 유지 · force 0) — 비공개 저장소만 · [files] 가 비면 빈 커밋.
  ///
  /// 🔴 실패 = 던진다 · 머리를 옮기기 전 실패 = 브랜치 그대로(만든 blob · tree 는 아무 데도 이어지지 않는다).
  /// 🔴 머리 이동 응답을 끝내 못 받으면(망) 반영됐을 수도 있다 — 부르는 쪽은 원격을 다시 읽고 판단한다(올리기 = 멱등).
  @override
  Future<void> commit(
    Map<String, Uint8List> files, {
    required String message,
  }) => _commit(files, const <String>{}, message);

  /// 🆕 R356(366 ⓑ) — [files] 더하기 + [remove] 지우기(트리 항목 `sha: null`)를 **한 커밋**으로 · 나머지 = [commit] 그대로.
  ///
  /// 🔴 [remove] = 지금 머리에 있는 파일만(없는 파일 = GitHub 거부 → 머리 이동 전 던짐 · 브랜치 그대로) · [files] 와 겹침 = [ArgumentError].
  @override
  Future<void> commitReplacing(
    Map<String, Uint8List> files, {
    required Set<String> remove,
    required String message,
  }) => _commit(files, remove, message);

  Future<void> _commit(
    Map<String, Uint8List> files,
    Set<String> remove,
    String message,
  ) async {
    for (final String p in <String>[...files.keys, ...remove]) {
      if (!_isRepoPath(p)) {
        throw ArgumentError.value(p.length, 'path', '저장소 경로 꼴이 아니다(길이)');
      }
    }
    for (final String p in remove) {
      if (files.containsKey(p)) {
        throw ArgumentError.value(p.length, 'remove', '더하는 경로와 겹친다(길이)');
      }
    }
    final String token = await _token();
    final _Repo info = await _repoOf(token);
    if (!info.private) {
      throw const GithubArchiveError(GithubArchiveErrorKind.repoPublic);
    }
    final String branch = info.defaultBranch;
    final String? head = await _headOf(token, branch);
    if (head == null) {
      throw const GithubArchiveError(GithubArchiveErrorKind.repoEmpty);
    }
    final Map<String, Object?> parent = await _object(
      () => _http.get(
        _api(<String>['git', 'commits', head]),
        headers: _headers(token),
      ),
      200,
    );
    final Object? parentTree = parent['tree'];
    if (parentTree is! Map<String, Object?>) {
      throw const GithubArchiveError(GithubArchiveErrorKind.badResponse);
    }
    String tree = _string(parentTree, 'sha');
    if (files.isNotEmpty || remove.isNotEmpty) {
      final List<Map<String, Object?>> entries = <Map<String, Object?>>[];
      for (final MapEntry<String, Uint8List> f in files.entries) {
        final Map<String, Object?> blob = await _object(
          () => _http.post(
            _api(const <String>['git', 'blobs']),
            headers: _headers(token, json: true),
            body: utf8.encode(
              jsonEncode(<String, Object?>{
                'content': base64Encode(f.value),
                'encoding': 'base64',
              }),
            ),
          ),
          201,
          limit: transferTimeout,
        );
        entries.add(<String, Object?>{
          'path': f.key,
          'mode': '100644',
          'type': 'blob',
          'sha': _string(blob, 'sha'),
        });
      }
      // 🆕 R356 — 지우기 = `sha: null`(차례 고정 — 같은 입력 = 같은 요청).
      for (final String p in remove.toList()..sort()) {
        entries.add(<String, Object?>{
          'path': p,
          'mode': '100644',
          'type': 'blob',
          'sha': null,
        });
      }
      final Map<String, Object?> made = await _object(
        () => _http.post(
          _api(const <String>['git', 'trees']),
          headers: _headers(token, json: true),
          body: utf8.encode(
            jsonEncode(<String, Object?>{'base_tree': tree, 'tree': entries}),
          ),
        ),
        201,
      );
      tree = _string(made, 'sha');
    }
    final Map<String, Object?> made = await _object(
      () => _http.post(
        _api(const <String>['git', 'commits']),
        headers: _headers(token, json: true),
        body: utf8.encode(
          jsonEncode(<String, Object?>{
            'message': message,
            'tree': tree,
            'parents': <String>[head],
          }),
        ),
      ),
      201,
    );
    final String sha = _string(made, 'sha');
    final (http.Response? r, int attempts) = await _send(
      () => _http.patch(
        _api(_refPath(branch, update: true)),
        headers: _headers(token, json: true),
        body: utf8.encode(
          jsonEncode(<String, Object?>{'sha': sha, 'force': false}),
        ),
      ),
    );
    if (r != null && r.statusCode == 200) return;
    if (r != null && (r.statusCode == 422 || r.statusCode == 409)) {
      throw GithubArchiveError(
        GithubArchiveErrorKind.nonFastForward,
        statusCode: r.statusCode,
        attempts: attempts,
      );
    }
    throw _errorOf(r, attempts);
  }
}
