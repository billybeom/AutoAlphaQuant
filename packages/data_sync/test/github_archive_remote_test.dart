// R336 D9b — GitHub 비공개 아카이브 저장소(ArchiveRemote 실물 · 01 §6-7 · SPEC v2.48 04 §3-1 v2.45 ⑧).
//
// 🔵 잡는 것: ① 쓰기 = Git Data API 한 커밋(blob → tree(base_tree 유지) → commit → 머리 이동 force false) · 읽기 = 내용 raw ·
//    목록 = Git Trees(파일만 · 폴더 걸어 내려감) ② 🔴 공개 저장소 · 빈 저장소 = 쓰기 0(blob 도 0) ③ 🔴 그사이 머리가 움직이면
//    덮지 않고 nonFastForward ④ HTTP → 종류(401 · 403 권한 · 403/429 과속 · 404 · 409 · 5xx · 망) · 다시 하기 = 망 · 5xx 만
//    ⑤ 404 읽기 = 저장소가 보일 때만 «없음» ⑥ 토큰 = 금고에서 · 어떤 오류 글자에도 없다 ⑦ D9a 올리기 → 받기 → 복원 왕복.
// 🆕 R356(01 §8 미결 366 ⓑ) ⑧ `commitReplacing` = 같은 한 커밋에 더하기 + 지우기(트리 항목 `sha: null` · 차례 고정 · base_tree 유지) ·
//    지우기만 · 겹침 · 경로 꼴 = ArgumentError(망 0) · 없는 파일 지우기 = GitHub 거부 → 머리 그대로 · 공개 저장소 = 쓰기 0
//    ⑨ 실물 클라이언트 왕복 — 정정 → 새 기준점 → 로컬 재생성 → `ArchiveRemoteSyncJob` 이 원격 옛 표 파일을 지우고 바로잡는다.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:core_engine/core_engine.dart';
import 'package:core_engine/testing.dart' show MemorySecretVault;
import 'package:crypto/crypto.dart' as crypto;
import 'package:data_sync/data_sync.dart';
import 'package:domain_contracts/domain_contracts.dart' hide BreakerLevel;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

import 'support/intervention_seed.dart';
import 'support/ledger_golden.dart';
import 'support/tls_cut.dart';

const String _token = 'github_pat_TEST0123456789abcdefTEST0123456789abcdef';

String _sha1(List<int> bytes) => crypto.sha1.convert(bytes).toString();

Uint8List _b(String s) => Uint8List.fromList(utf8.encode(s));

typedef _Commit = ({String tree, List<String> parents, String message});

/// 가짜 GitHub(저장소 하나 · 기본 브랜치 `main`) — 내용 주소 blob · 평평한 트리 · 커밋 · 머리.
class _Git {
  _Git({bool empty = false}) {
    if (!empty) {
      final String blob = _putBlob(_b('# archive\n'));
      final String tree = _putTree(<String, String>{'README.md': blob});
      head = _putCommit((tree: tree, parents: <String>[], message: 'init'));
    }
  }

  bool private = true;
  bool visible = true;
  bool writable = true;

  /// 기본 브랜치 ref 가 없다(커밋은 있어도 — 404).
  bool refMissing = false;

  /// 저장소 읽기 응답 머리 `github-authentication-token-expiration`(null = 머리 없음).
  String? tokenExpiration;
  final String branch = 'main';
  String? head;
  final Map<String, Uint8List> blobs = <String, Uint8List>{};
  final Map<String, Map<String, String>> trees =
      <String, Map<String, String>>{};
  final Map<String, ({String root, String dir})> subtrees =
      <String, ({String root, String dir})>{};
  final Map<String, _Commit> commits = <String, _Commit>{};
  final List<http.Request> requests = <http.Request>[];
  final List<Map<String, Object?>> patches = <Map<String, Object?>>[];

  /// `'메서드 경로 접두'` → 차례로 돌려줄 것(int 상태 · http.Response · 'net' 던짐 · 'hang' 끝나지 않음).
  final Map<String, List<Object>> faults = <String, List<Object>>{};

  /// blob 을 만들 때마다(경쟁 주입).
  void Function()? onBlob;

  int count(String method, String pathPart) => requests
      .where((http.Request r) => r.method == method)
      .where((http.Request r) => r.url.path.contains(pathPart))
      .length;

  int get writes =>
      requests.where((http.Request r) => r.method != 'GET').length;

  Map<String, Uint8List> filesAtHead() {
    final String? h = head;
    if (h == null) return <String, Uint8List>{};
    return <String, Uint8List>{
      for (final MapEntry<String, String> e in trees[commits[h]!.tree]!.entries)
        e.key: blobs[e.value]!,
    };
  }

  String _putBlob(Uint8List bytes) {
    final String sha = _sha1(<int>[...utf8.encode('blob:'), ...bytes]);
    blobs[sha] = bytes;
    return sha;
  }

  String _putTree(Map<String, String> files) {
    final List<String> keys = files.keys.toList()..sort();
    final String sha = _sha1(
      utf8.encode('tree:${keys.map((String k) => '$k=${files[k]}').join(';')}'),
    );
    trees[sha] = Map<String, String>.of(files);
    return sha;
  }

  String _putCommit(_Commit c) {
    final String sha = _sha1(
      utf8.encode('commit:${c.tree}:${c.parents.join(',')}:${c.message}'),
    );
    commits[sha] = c;
    return sha;
  }

  /// 다른 기기가 그사이 커밋한다.
  void foreignCommit(String path, String body) {
    final Map<String, String> files = Map<String, String>.of(
      trees[commits[head]!.tree]!,
    )..[path] = _putBlob(_b(body));
    head = _putCommit((
      tree: _putTree(files),
      parents: <String>[head!],
      message: 'other',
    ));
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

  List<Map<String, Object?>> _entries(String root, String dir) {
    final Map<String, String> files = trees[root]!;
    final String prefix = dir.isEmpty ? '' : '$dir/';
    final Map<String, Map<String, Object?>> out =
        <String, Map<String, Object?>>{};
    for (final MapEntry<String, String> f in files.entries) {
      if (!f.key.startsWith(prefix)) continue;
      final String rest = f.key.substring(prefix.length);
      final int slash = rest.indexOf('/');
      if (slash < 0) {
        out[rest] = <String, Object?>{
          'path': rest,
          'mode': '100644',
          'type': 'blob',
          'sha': f.value,
        };
      } else {
        final String name = rest.substring(0, slash);
        final String sub = _sha1(utf8.encode('sub:$root:$prefix$name'));
        subtrees[sub] = (root: root, dir: '$prefix$name');
        out[name] = <String, Object?>{
          'path': name,
          'mode': '040000',
          'type': 'tree',
          'sha': sub,
        };
      }
    }
    return out.values.toList();
  }

  Future<http.Response> handle(http.Request req) async {
    requests.add(req);
    final String key = '${req.method} ${req.url.path}';
    for (final MapEntry<String, List<Object>> f in faults.entries) {
      if (!key.startsWith(f.key) || f.value.isEmpty) continue;
      final Object next = f.value.removeAt(0);
      if (next == 'net') throw http.ClientException('망 끊김(주입)');
      if (next == 'hang') return Completer<http.Response>().future;
      if (next is CutTlsServer) return next.cut(req.method);
      if (next is Exception) throw next;
      if (next is http.Response) return next;
      if (next is int) return http.Response('', next);
      if (next is Duration) {
        await Future<void>.delayed(next);
        break;
      }
    }
    if (req.headers['Authorization'] != 'Bearer $_token') {
      return http.Response('{"message":"Bad credentials"}', 401);
    }
    final List<String> seg = req.url.pathSegments;
    if (seg.length < 3 ||
        seg[0] != 'repos' ||
        seg[1] != 'own' ||
        seg[2] != 'arc') {
      return http.Response('', 404);
    }
    if (!visible) return http.Response('{"message":"Not Found"}', 404);
    final List<String> rest = seg.sublist(3);
    final String m = req.method;
    if (m == 'GET' && rest.isEmpty) {
      return _json(
        <String, Object?>{'private': private, 'default_branch': branch},
        200,
        <String, String>{
          if (tokenExpiration != null)
            'github-authentication-token-expiration': tokenExpiration!,
        },
      );
    }
    if (m == 'GET' && rest.first == 'contents') {
      expect(req.headers['Accept'], 'application/vnd.github.raw+json');
      final Uint8List? got = filesAtHead()[rest.sublist(1).join('/')];
      if (got == null) return http.Response('{"message":"Not Found"}', 404);
      return http.Response.bytes(got, 200);
    }
    final String tail = rest.join('/');
    if (m == 'GET' && tail == 'git/ref/heads/$branch') {
      if (refMissing) return http.Response('{"message":"Not Found"}', 404);
      if (head == null) {
        return http.Response('{"message":"Git Repository is empty."}', 409);
      }
      return _json(<String, Object?>{
        'ref': 'refs/heads/$branch',
        'object': <String, Object?>{'sha': head, 'type': 'commit'},
      });
    }
    if (m == 'GET' &&
        rest.length == 3 &&
        rest[0] == 'git' &&
        rest[1] == 'trees') {
      final String id = rest[2];
      if (id == branch) {
        if (refMissing) return http.Response('', 404);
        if (head == null) return http.Response('', 409);
        final String root = commits[head]!.tree;
        return _json(<String, Object?>{
          'sha': root,
          'tree': _entries(root, ''),
          'truncated': false,
        });
      }
      final ({String root, String dir})? sub = subtrees[id];
      if (blobs.containsKey(id)) return http.Response('', 422);
      if (sub == null) return http.Response('', 404);
      return _json(<String, Object?>{
        'sha': id,
        'tree': _entries(sub.root, sub.dir),
        'truncated': false,
      });
    }
    if (m == 'GET' &&
        rest.length == 3 &&
        rest[0] == 'git' &&
        rest[1] == 'commits') {
      final _Commit? c = commits[rest[2]];
      if (c == null) return http.Response('', 404);
      return _json(<String, Object?>{
        'sha': rest[2],
        'tree': <String, Object?>{'sha': c.tree},
      });
    }
    final Object? body = m == 'GET' ? null : jsonDecode(req.body);
    if (m == 'POST' && tail == 'git/blobs') {
      if (!writable) {
        return http.Response('{"message":"Resource not accessible"}', 403);
      }
      if (head == null) return http.Response('', 409);
      final Map<String, Object?> b = body! as Map<String, Object?>;
      expect(b['encoding'], 'base64');
      final String sha = _putBlob(base64Decode(b['content']! as String));
      onBlob?.call();
      return _json(<String, Object?>{'sha': sha}, 201);
    }
    if (m == 'POST' && tail == 'git/trees') {
      final Map<String, Object?> b = body! as Map<String, Object?>;
      final Map<String, String> files = Map<String, String>.of(
        trees[b['base_tree']]!,
      );
      for (final Object? e in b['tree']! as List<Object?>) {
        final Map<String, Object?> en = e! as Map<String, Object?>;
        expect(en['mode'], '100644');
        expect(en['type'], 'blob');
        // 🆕 R356 — `sha: null` = 지움(문서) · 없는 파일 지우기 = 오류(문서 «Returns an error»).
        if (en.containsKey('sha') && en['sha'] == null) {
          if (files.remove(en['path']! as String) == null) {
            return http.Response('{"message":"GitRPC::BadObjectState"}', 422);
          }
          continue;
        }
        expect(blobs.containsKey(en['sha']), isTrue);
        files[en['path']! as String] = en['sha']! as String;
      }
      return _json(<String, Object?>{'sha': _putTree(files)}, 201);
    }
    if (m == 'POST' && tail == 'git/commits') {
      final Map<String, Object?> b = body! as Map<String, Object?>;
      final String sha = _putCommit((
        tree: b['tree']! as String,
        parents: <String>[
          for (final Object? p in b['parents']! as List<Object?>) p! as String,
        ],
        message: b['message']! as String,
      ));
      return _json(<String, Object?>{'sha': sha}, 201);
    }
    if (m == 'PATCH' && tail == 'git/refs/heads/$branch') {
      final Map<String, Object?> b = body! as Map<String, Object?>;
      patches.add(b);
      if (b['force'] != false) return http.Response('force?', 400);
      final String sha = b['sha']! as String;
      if (sha != head && commits[sha]?.parents.first != head) {
        return http.Response('{"message":"Update is not a fast forward"}', 422);
      }
      head = sha;
      return _json(<String, Object?>{
        'object': <String, Object?>{'sha': sha},
      });
    }
    return http.Response('', 404);
  }
}

class _Clock implements Clock {
  _Clock(this.at);
  DateTime at;
  @override
  DateTime nowUtc() => at;
}

class _Trusted implements TrustedClock {
  _Trusted(this.at);
  DateTime? at;
  @override
  DateTime? trustedNowUtc() => at;
}

void main() {
  late _Git git;
  late MemorySecretVault vault;
  late List<Duration> slept;

  GithubArchiveRemote remoteOf({
    Duration timeout = const Duration(seconds: 30),
    String repo = 'own/arc',
  }) => GithubArchiveRemote(
    MockClient(git.handle),
    vault,
    repo: repo,
    timeout: timeout,
    transferTimeout: timeout,
    sleep: (Duration d) async => slept.add(d),
  );

  Future<GithubArchiveError> failure(Future<Object?> f) async {
    try {
      await f;
    } on GithubArchiveError catch (e) {
      return e;
    }
    fail('GithubArchiveError 가 나지 않았다');
  }

  setUp(() {
    git = _Git();
    vault = MemorySecretVault(<String, String>{
      GithubArchiveRemote.tokenId.value: _token,
    });
    slept = <Duration>[];
  });

  group('쓰기 · 읽기 · 목록', () {
    test(
      '🔴 한 커밋 = blob 들 → base_tree 위 tree → commit → 머리 이동 force false',
      () async {
        final GithubArchiveRemote r = remoteOf();
        final String before = git.head!;
        final Uint8List bin = Uint8List.fromList(<int>[0, 255, 128, 10, 13, 0]);
        await r.commit(<String, Uint8List>{
          'backup/a.sqlite': bin,
          'backup/a.manifest.json': _b('{"x":1}'),
        }, message: 'backup a');
        expect(git.count('POST', 'git/blobs'), 2);
        expect(git.count('POST', 'git/trees'), 1);
        expect(git.count('POST', 'git/commits'), 1);
        expect(git.patches, <Map<String, Object?>>[
          <String, Object?>{'sha': git.head, 'force': false},
        ]);
        expect(git.commits[git.head]!.parents, <String>[before]);
        expect(git.commits[git.head]!.message, 'backup a');
        // 기존 파일은 그대로(base_tree) · 새 두 파일 = 바이트 그대로.
        expect(git.filesAtHead().keys.toSet(), <String>{
          'README.md',
          'backup/a.sqlite',
          'backup/a.manifest.json',
        });
        expect(await r.read('backup/a.sqlite'), bin);
        expect(await r.read('README.md'), _b('# archive\n'));
        expect(await r.read('backup/none.json'), isNull);
        expect(
          await r.list('backup'),
          unorderedEquals(<String>['a.sqlite', 'a.manifest.json']),
        );
      },
    );

    test('목록 = 그 폴더 바로 아래 파일만 · 깊은 폴더 걸어 내려감 · 없는 폴더 = 빈 목록', () async {
      final GithubArchiveRemote r = remoteOf();
      await r.commit(<String, Uint8List>{
        'archive/2026/2026-11-04/orders.jsonl': _b('{}\n'),
        'archive/2026/2026-11-04/fills.jsonl': _b('{}\n'),
        'archive/checkpoint.json': _b('{}'),
      }, message: 'day');
      expect(await r.list('archive'), <String>['checkpoint.json']);
      expect(await r.list('archive/2026'), isEmpty);
      expect(
        await r.list('archive/2026/2026-11-04'),
        unorderedEquals(<String>['orders.jsonl', 'fills.jsonl']),
      );
      expect(await r.list('backup'), isEmpty);
      expect(await r.list('README.md'), isEmpty);
    });

    test('빈 [files] = 빈 커밋(트리 그대로 · 머리만 한 칸) — o_08 연결 시험 몫', () async {
      final GithubArchiveRemote r = remoteOf();
      final String before = git.head!;
      await r.commit(const <String, Uint8List>{}, message: 'probe');
      expect(git.head, isNot(before));
      expect(git.commits[git.head]!.tree, git.commits[before]!.tree);
      expect(
        git.count('POST', 'git/blobs') + git.count('POST', 'git/trees'),
        0,
      );
    });

    test(
      'probe = 공개 여부 · 기본 브랜치 · 머리(빈 저장소 = null) · 토큰 만료 날글자 · 쓰기 0',
      () async {
        expect(await remoteOf().probe(), (
          private: true,
          defaultBranch: 'main',
          headSha: git.head,
          tokenExpiration: null,
        ));
        git.tokenExpiration = ' 2027-03-01 09:00:00 +0900 ';
        expect(
          (await remoteOf().probe()).tokenExpiration,
          '2027-03-01 09:00:00 +0900',
        );
        git.tokenExpiration = '  ';
        expect((await remoteOf().probe()).tokenExpiration, isNull);
        git = _Git(empty: true)..private = false;
        expect(await remoteOf().probe(), (
          private: false,
          defaultBranch: 'main',
          headSha: null,
          tokenExpiration: null,
        ));
        expect(git.writes, 0);
      },
    );

    test('머리글 = Bearer 토큰 · API 판 · JSON 받기 · 보낼 때 JSON', () async {
      await remoteOf().commit(<String, Uint8List>{
        'f.txt': _b('x'),
      }, message: 'm');
      for (final http.Request q in git.requests) {
        expect(q.headers['Authorization'], 'Bearer $_token');
        expect(q.headers['X-GitHub-Api-Version'], '2022-11-28');
        expect(q.headers['User-Agent'], isNotEmpty);
        expect(q.url.scheme, 'https');
        expect(q.url.host, 'api.github.com');
        if (q.method != 'GET') {
          expect(q.headers['Content-Type'], startsWith('application/json'));
        }
      }
      expect(
        git.requests.first.headers['Accept'],
        'application/vnd.github+json',
      );
    });
  });

  group('🆕 R356 지우기 한 커밋(366 ⓑ)', () {
    const String dayA = 'archive/2026/2026-11-02/orders.jsonl';
    const String dayB = 'archive/2026/2026-11-02/decision_log.jsonl';
    const String cp = 'archive/checkpoint.json';

    Future<GithubArchiveRemote> seeded() async {
      final GithubArchiveRemote r = remoteOf();
      await r.commit(<String, Uint8List>{
        dayA: _b('{"a":1}\n'),
        dayB: _b('{"d":1}\n'),
        cp: _b('{"old":1}'),
      }, message: 'old chain');
      return r;
    }

    List<Object?> treeEntries() {
      final http.Request t = git.requests.lastWhere(
        (http.Request r) =>
            r.method == 'POST' && r.url.path.endsWith('git/trees'),
      );
      return (jsonDecode(t.body) as Map<String, Object?>)['tree']!
          as List<Object?>;
    }

    test('🔴 더하기 + 지우기 = 한 커밋(blob → base_tree 위 tree(지움 = sha null · 차례 고정) → commit → 머리 이동 force false)', () async {
      final GithubArchiveRemote r = await seeded();
      final String before = git.head!;
      git.requests.clear();
      git.patches.clear();
      await r.commitReplacing(
        <String, Uint8List>{dayA: _b('{"a":2}\n'), cp: _b('{"new":1}')},
        remove: <String>{dayB},
        message: 'rebase',
      );
      expect(git.count('POST', 'git/blobs'), 2);
      expect(git.count('POST', 'git/trees'), 1);
      expect(git.count('POST', 'git/commits'), 1);
      expect(git.patches, <Map<String, Object?>>[
        <String, Object?>{'sha': git.head, 'force': false},
      ]);
      expect(git.commits[git.head]!.parents, <String>[before]);
      expect(treeEntries().last, <String, Object?>{
        'path': dayB,
        'mode': '100644',
        'type': 'blob',
        'sha': null,
      });
      expect(git.filesAtHead().keys.toSet(), <String>{'README.md', dayA, cp});
      expect(await r.read(dayA), _b('{"a":2}\n'));
      expect(await r.read(dayB), isNull);
      expect(await r.list('archive/2026/2026-11-02'), <String>['orders.jsonl']);
    });

    test('지우기만(더하기 0) = 트리 한 번 · blob 0 · 머리 한 칸 · 여러 개 = 경로 차례', () async {
      final GithubArchiveRemote r = await seeded();
      git.requests.clear();
      await r.commitReplacing(
        const <String, Uint8List>{},
        // 넣는 차례 = 경로 역순(orders → decision_log) — 요청은 경로 차례로 고정된다.
        remove: <String>{dayA, dayB},
        message: 'prune',
      );
      expect(git.count('POST', 'git/blobs'), 0);
      expect(git.count('POST', 'git/trees'), 1);
      expect(
        treeEntries().map((Object? e) => (e! as Map<String, Object?>)['path']),
        <String>[dayB, dayA],
      );
      expect(git.filesAtHead().keys.toSet(), <String>{'README.md', cp});
    });

    test('🔴 없는 파일 지우기 = GitHub 거부 → 던짐 · 커밋 · 머리 이동 0(브랜치 그대로)', () async {
      final GithubArchiveRemote r = await seeded();
      final String before = git.head!;
      git.patches.clear();
      final GithubArchiveError e = await failure(
        r.commitReplacing(
          <String, Uint8List>{dayA: _b('{"a":3}\n')},
          remove: <String>{'archive/2026/2026-11-03/none.jsonl'},
          message: 'x',
        ),
      );
      expect(e.kind, GithubArchiveErrorKind.badResponse);
      expect(e.statusCode, 422);
      expect(git.head, before);
      expect(git.patches, isEmpty);
      expect(git.count('POST', 'git/commits'), 1, reason: '씨앗 커밋 하나뿐');
    });

    test('겹침(더하고 지움) · 지울 경로 꼴 = ArgumentError · 망 0', () async {
      final GithubArchiveRemote r = remoteOf();
      for (final Set<String> remove in <Set<String>>[
        <String>{dayA},
        <String>{'../x'},
        <String>{'a//b'},
      ]) {
        await expectLater(
          r.commitReplacing(
            <String, Uint8List>{dayA: _b('x')},
            remove: remove,
            message: 'x',
          ),
          throwsArgumentError,
        );
      }
      expect(git.requests, isEmpty);
    });

    test('공개 저장소 = repoPublic · blob · 트리 0', () async {
      final GithubArchiveRemote r = await seeded();
      git.private = false;
      git.requests.clear();
      final GithubArchiveError e = await failure(
        r.commitReplacing(
          const <String, Uint8List>{},
          remove: <String>{dayB},
          message: 'x',
        ),
      );
      expect(e.kind, GithubArchiveErrorKind.repoPublic);
      expect(git.writes, 0);
    });
  });

  group('🔴 쓰기 0 으로 막는 것', () {
    test('공개 저장소 = repoPublic · blob 0 · 읽기 · 목록은 된다', () async {
      git.private = false;
      final String before = git.head!;
      final GithubArchiveError e = await failure(
        remoteOf().commit(<String, Uint8List>{'f.txt': _b('x')}, message: 'm'),
      );
      expect(e.kind, GithubArchiveErrorKind.repoPublic);
      expect(git.writes, 0);
      expect(git.head, before);
      expect(await remoteOf().read('README.md'), isNotNull);
      expect(await remoteOf().list('backup'), isEmpty);
    });

    test('빈 저장소(커밋 0) = repoEmpty · 쓰기 0 · 읽기 null · 목록 빈', () async {
      git = _Git(empty: true);
      final GithubArchiveError e = await failure(
        remoteOf().commit(<String, Uint8List>{'f.txt': _b('x')}, message: 'm'),
      );
      expect(e.kind, GithubArchiveErrorKind.repoEmpty);
      expect(git.writes, 0);
      expect(await remoteOf().read('backup/x.json'), isNull);
      expect(await remoteOf().list('backup'), isEmpty);
      // 커밋은 있어도 기본 브랜치 ref 가 없다(404) = 같은 판정 · probe 머리 null.
      git = _Git()..refMissing = true;
      expect(
        (await failure(
          remoteOf().commit(<String, Uint8List>{
            'f.txt': _b('x'),
          }, message: 'm'),
        )).kind,
        GithubArchiveErrorKind.repoEmpty,
      );
      expect((await remoteOf().probe()).headSha, isNull);
      expect(await remoteOf().list('backup'), isEmpty);
      expect(git.writes, 0);
    });

    test('금고에 토큰 없음 · 빈 값 = missingToken · 망 0', () async {
      for (final String? v in <String?>[null, '']) {
        vault = MemorySecretVault(<String, String>{
          if (v != null) GithubArchiveRemote.tokenId.value: v,
        });
        final GithubArchiveRemote r = remoteOf();
        for (final Future<Object?> Function() call
            in <Future<Object?> Function()>[
              () => r.read('a.txt'),
              () => r.list('backup'),
              () =>
                  r.commit(<String, Uint8List>{'a.txt': _b('x')}, message: 'm'),
              r.probe,
            ]) {
          expect(
            (await failure(call())).kind,
            GithubArchiveErrorKind.missingToken,
          );
        }
      }
      expect(git.requests, isEmpty);
    });

    test('경로 · 저장소 이름 · 주소 꼴 = ArgumentError(망 0)', () async {
      final GithubArchiveRemote r = remoteOf();
      for (final String bad in <String>[
        '',
        '/abs',
        'a//b',
        'a/../b',
        './a',
        'a/',
        r'a\b',
        'a/\u0000b',
      ]) {
        expect(() => r.read(bad), throwsArgumentError, reason: bad);
        expect(() => r.list(bad), throwsArgumentError, reason: bad);
        expect(
          () => r.commit(<String, Uint8List>{bad: _b('x')}, message: 'm'),
          throwsArgumentError,
          reason: bad,
        );
      }
      expect(git.requests, isEmpty);
      for (final String repo in <String>[
        'own',
        'own/arc/x',
        '-own/arc',
        'own/..',
        'own/.',
        'o w/arc',
        'own/a rc',
        '/arc',
      ]) {
        expect(isGithubRepoName(repo), isFalse, reason: repo);
        expect(() => remoteOf(repo: repo), throwsArgumentError, reason: repo);
      }
      expect(isGithubRepoName('own-1/arc.data_2'), isTrue);
      expect(
        () => GithubArchiveRemote(
          MockClient(git.handle),
          vault,
          repo: 'own/arc',
          apiBase: Uri.parse('http://api.github.com'),
        ),
        throwsArgumentError,
      );
    });
  });

  group('🔴 머리가 그사이 움직이면', () {
    test('덮지 않는다 = nonFastForward · 남의 커밋 그대로 · 다시 부르면 그 위에 얹는다', () async {
      final GithubArchiveRemote r = remoteOf();
      git.onBlob = () {
        git.onBlob = null;
        git.foreignCommit('archive/checkpoint.json', '{"other":1}');
      };
      final GithubArchiveError e = await failure(
        r.commit(<String, Uint8List>{'backup/a.sqlite': _b('a')}, message: 'm'),
      );
      expect(e.kind, GithubArchiveErrorKind.nonFastForward);
      expect(e.statusCode, 422);
      expect(git.filesAtHead().containsKey('backup/a.sqlite'), isFalse);
      expect(git.filesAtHead()['archive/checkpoint.json'], _b('{"other":1}'));
      expect(
        git.patches.every((Map<String, Object?> p) => p['force'] == false),
        isTrue,
      );
      await r.commit(<String, Uint8List>{
        'backup/a.sqlite': _b('a'),
      }, message: 'm');
      expect(
        git.filesAtHead().keys,
        containsAll(<String>['backup/a.sqlite', 'archive/checkpoint.json']),
      );
    });

    test('머리 이동 409 도 nonFastForward', () async {
      git.faults['PATCH '] = <Object>[409];
      expect(
        (await failure(
          remoteOf().commit(<String, Uint8List>{'a': _b('a')}, message: 'm'),
        )).kind,
        GithubArchiveErrorKind.nonFastForward,
      );
    });
  });

  group('HTTP → 종류 · 다시 하기', () {
    test('401 = unauthorized(다시 하지 않음) · 🔴 토큰은 오류 글자에 없다', () async {
      vault = MemorySecretVault(<String, String>{
        GithubArchiveRemote.tokenId.value:
            'github_pat_WRONG000000000000000000000000000000000',
      });
      final GithubArchiveError e = await failure(remoteOf().read('README.md'));
      expect(e.kind, GithubArchiveErrorKind.unauthorized);
      expect(e.statusCode, 401);
      expect(e.attempts, 1);
      expect(slept, isEmpty);
      expect(e.toString(), isNot(contains('github_pat_')));
      expect(e.toString(), isNot(contains('own/arc')));
      expect(e.toString(), contains('unauthorized'));
    });

    test('저장소가 안 보이면 = repoNotFound — 404 읽기도 «없음»이 아니다', () async {
      git.visible = false;
      final GithubArchiveRemote r = remoteOf();
      expect(
        (await failure(r.read('README.md'))).kind,
        GithubArchiveErrorKind.repoNotFound,
      );
      expect(
        (await failure(r.list('backup'))).kind,
        GithubArchiveErrorKind.repoNotFound,
      );
      expect(
        (await failure(r.probe())).kind,
        GithubArchiveErrorKind.repoNotFound,
      );
      expect(
        (await failure(
          r.commit(<String, Uint8List>{'a': _b('a')}, message: 'm'),
        )).kind,
        GithubArchiveErrorKind.repoNotFound,
      );
      expect(git.writes, 0);
    });

    test('403 권한 = noWriteAccess(머리 그대로) · 403 + 남은 0 · retry-after · 문구 · 429 = rateLimited · 다시 하지 않음', () async {
      git.writable = false;
      final String before = git.head!;
      final GithubArchiveError denied = await failure(
        remoteOf().commit(<String, Uint8List>{'a': _b('a')}, message: 'm'),
      );
      expect(denied.kind, GithubArchiveErrorKind.noWriteAccess);
      expect(git.head, before);
      for (final http.Response limited in <http.Response>[
        http.Response(
          '',
          403,
          headers: <String, String>{'x-ratelimit-remaining': '0'},
        ),
        http.Response('', 403, headers: <String, String>{'retry-after': '60'}),
        http.Response(
          '{"message":"You have exceeded a secondary rate limit"}',
          403,
        ),
        http.Response('', 429),
      ]) {
        git.faults['GET /repos/own/arc/contents'] = <Object>[limited];
        final GithubArchiveError e = await failure(
          remoteOf().read('README.md'),
        );
        expect(e.kind, GithubArchiveErrorKind.rateLimited);
        expect(e.attempts, 1);
      }
      git.faults['GET /repos/own/arc/contents'] = <Object>[
        http.Response(
          '',
          403,
          headers: <String, String>{'x-ratelimit-remaining': '12'},
        ),
      ];
      expect(
        (await failure(remoteOf().read('README.md'))).kind,
        GithubArchiveErrorKind.noWriteAccess,
      );
      expect(slept, isEmpty);
    });

    test('5xx · 망 · 시간 초과 = 다시(1s · 2s) — 뒤에 되면 통과 · 끝내 안 되면 serverError · network', () async {
      git.faults['GET /repos/own/arc/contents'] = <Object>[502, 'net'];
      expect(await remoteOf().read('README.md'), _b('# archive\n'));
      expect(slept, <Duration>[
        const Duration(seconds: 1),
        const Duration(seconds: 2),
      ]);
      slept.clear();
      git.faults['GET /repos/own/arc/contents'] = <Object>[500, 503, 504];
      final GithubArchiveError server = await failure(
        remoteOf().read('README.md'),
      );
      expect(server.kind, GithubArchiveErrorKind.serverError);
      expect(server.statusCode, 504);
      expect(server.attempts, 3);
      git.faults['GET /repos/own/arc/contents'] = <Object>[
        'net',
        'net',
        'hang',
      ];
      final GithubArchiveError net = await failure(
        remoteOf(timeout: const Duration(milliseconds: 50)).read('README.md'),
      );
      expect(net.kind, GithubArchiveErrorKind.network);
      expect(net.statusCode, isNull);
      expect(net.attempts, 3);
    });

    test('blob 만들기 409(그사이 저장소가 비었다 · 문서된 상태) = repoEmpty · 머리 이동 0', () async {
      final String before = git.head!;
      git.faults['POST /repos/own/arc/git/blobs'] = <Object>[409];
      final GithubArchiveError e = await failure(
        remoteOf().commit(<String, Uint8List>{'a.txt': _b('a')}, message: 'm'),
      );
      expect(e.kind, GithubArchiveErrorKind.repoEmpty);
      expect(e.statusCode, 409);
      expect(git.patches, isEmpty);
      expect(git.head, before);
    });

    test('쓰는 도중 5xx 다음 성공 = 한 커밋(같은 blob · 머리 한 칸)', () async {
      final String before = git.head!;
      git.faults['POST /repos/own/arc/git/blobs'] = <Object>[502];
      git.faults['PATCH '] = <Object>[503];
      await remoteOf().commit(<String, Uint8List>{
        'a.txt': _b('a'),
      }, message: 'm');
      expect(git.commits[git.head]!.parents, <String>[before]);
      expect(git.filesAtHead()['a.txt'], _b('a'));
    });

    test(
      '🔴 R463(미결 628) 보안 연결을 맺다가 끊기면 다시 — 쓰기 네 걸음이 다 끊겨도 커밋 하나 · 머리 한 칸',
      () async {
        final CutTlsServer cut = await CutTlsServer.start();
        addTearDown(cut.close);
        final String before = git.head!;
        final int commits = git.commits.length;
        for (final String step in <String>[
          'POST /repos/own/arc/git/blobs',
          'POST /repos/own/arc/git/trees',
          'POST /repos/own/arc/git/commits',
          'PATCH ',
        ]) {
          git.faults[step] = <Object>[cut];
        }
        await remoteOf().commit(<String, Uint8List>{
          'a.txt': _b('a'),
        }, message: 'm');
        expect(cut.cuts, 4);
        expect(git.commits, hasLength(commits + 1));
        expect(git.commits[git.head]!.parents, <String>[before]);
        expect(git.filesAtHead()['a.txt'], _b('a'));
        expect(git.patches, hasLength(1));
        expect(slept, List<Duration>.filled(4, const Duration(seconds: 1)));

        slept.clear();
        git.faults['GET /repos/own/arc/contents'] = <Object>[cut, cut, cut];
        final GithubArchiveError e = await failure(
          remoteOf().read('README.md'),
        );
        expect((e.kind, e.attempts), (GithubArchiveErrorKind.network, 3));
      },
    );

    test('🔴 인증서가 틀린 것은 되풀이하지 않는다 — 한 번에 network · 토큰은 오류 글자에 없다', () async {
      for (final Exception bad in kBadCertificates) {
        slept.clear();
        git.faults['GET /repos/own/arc/contents'] = <Object>[bad];
        final GithubArchiveError e = await failure(
          remoteOf().read('README.md'),
        );
        expect((e.kind, e.attempts), (GithubArchiveErrorKind.network, 1));
        expect(slept, isEmpty);
        expect('$e', isNot(contains(_token)));
      }
    });

    test('그 밖의 상태 · 응답 꼴 = badResponse', () async {
      git.faults['GET /repos/own/arc/contents'] = <Object>[418];
      expect(
        (await failure(remoteOf().read('README.md'))).kind,
        GithubArchiveErrorKind.badResponse,
      );
      git.faults['GET /repos/own/arc'] = <Object>[
        http.Response('{"private":"yes","default_branch":"main"}', 200),
      ];
      expect(
        (await failure(remoteOf().probe())).kind,
        GithubArchiveErrorKind.badResponse,
      );
      git.faults['GET /repos/own/arc'] = <Object>[
        http.Response('not json', 200),
      ];
      expect(
        (await failure(remoteOf().list('backup'))).kind,
        GithubArchiveErrorKind.badResponse,
      );
      git.faults['GET /repos/own/arc/git/trees'] = <Object>[
        http.Response('{"sha":"x","tree":[],"truncated":true}', 200),
      ];
      expect(
        (await failure(remoteOf().list('backup'))).kind,
        GithubArchiveErrorKind.badResponse,
      );
      git.faults['POST /repos/own/arc/git/blobs'] = <Object>[
        http.Response('{}', 201),
        http.Response('{"sha":""}', 201),
      ];
      expect(
        (await failure(
          remoteOf().commit(<String, Uint8List>{'a': _b('a')}, message: 'm'),
        )).kind,
        GithubArchiveErrorKind.badResponse,
      );
    });

    test(
      '빈 sha 응답도 badResponse · 큰 바이트는 transferTimeout · JSON 은 timeout',
      () async {
        git.faults['POST /repos/own/arc/git/blobs'] = <Object>[
          http.Response('{"sha":""}', 201),
        ];
        expect(
          (await failure(
            remoteOf().commit(<String, Uint8List>{'a': _b('a')}, message: 'm'),
          )).kind,
          GithubArchiveErrorKind.badResponse,
        );
        GithubArchiveRemote slow() => GithubArchiveRemote(
          MockClient(git.handle),
          vault,
          repo: 'own/arc',
          timeout: const Duration(milliseconds: 40),
          transferTimeout: const Duration(seconds: 5),
          sleep: (Duration d) async => slept.add(d),
        );
        git.faults['GET /repos/own/arc/contents'] = <Object>[
          const Duration(milliseconds: 200),
        ];
        expect(await slow().read('README.md'), _b('# archive\n'));
        git.faults['POST /repos/own/arc/git/blobs'] = <Object>[
          const Duration(milliseconds: 200),
        ];
        await slow().commit(<String, Uint8List>{
          'b.txt': _b('b'),
        }, message: 'm');
        expect(git.filesAtHead()['b.txt'], _b('b'));
        expect(slept, isEmpty);
        git.faults['GET /repos/own/arc/git/ref'] = <Object>[
          const Duration(milliseconds: 200),
          const Duration(milliseconds: 200),
          const Duration(milliseconds: 200),
        ];
        final GithubArchiveError e = await failure(slow().probe());
        expect(e.kind, GithubArchiveErrorKind.network);
        expect(e.attempts, 3);
      },
    );

    test('🔵 종류 9 = 계약 1.48 GithubArchiveResultCodes 와 1:1 이름(엔진만 = 토큰 없음 · 머리 이동)', () {
      expect(
        GithubArchiveErrorKind.values.map((GithubArchiveErrorKind k) => k.name),
        <String>[
          'missingToken',
          'unauthorized',
          'repoNotFound',
          'repoPublic',
          'repoEmpty',
          'noWriteAccess',
          'rateLimited',
          'serverError',
          'network',
          'badResponse',
          'nonFastForward',
        ],
      );
      expect(GithubArchiveRemote.tokenId.value, 'github.archive_token');
    });
  });

  group('D9a 와 왕복', () {
    late Directory dir;
    late Database db;
    tearDown(() {
      db.close();
      dir.deleteSync(recursive: true);
    });

    test('🔴 옛 폰 올리기 → GitHub → 새 폰 받기 · 복원 = 같은 바이트 · 다시 올리기 = 멱등', () async {
      final DateTime t0 = DateTime.utc(2026, 11, 4, 21, 30);
      dir = Directory.systemTemp.createTempSync('aaq_gh_');
      final Directory root = Directory('${dir.path}/repo')..createSync();
      final _Clock clock = _Clock(t0);
      db = openLocalLedger(dir.path, RunMode.live, clock: () => t0);
      loadLedgerGolden(db);
      LedgerHashStamper(db, clock: clock).stampThrough('2026-11-04');
      final LedgerArchiveWriter writer = LedgerArchiveWriter(
        db,
        root: root.path,
        mode: RunMode.live,
        clock: clock,
        writerDeviceId: 'dev-old',
        operatorEpoch: 0,
      )..archiveStamped();
      final LedgerSnapshot point = takeLedgerBackup(
        db,
        dir: Directory('${dir.path}/backup'),
        scratch: Directory('${dir.path}/backup_scratch'),
        archive: writer.readCheckpoint(),
        deviceId: 'dev-old',
        operatorEpoch: 0,
        nowUtc: t0,
      ).snapshot!;
      final GithubArchiveRemote remote = remoteOf();
      Future<BackupUploadResult> up() => uploadLedgerBackup(
        point,
        remote: remote,
        vault: vault,
        uploadEnabled: true,
        lease: LeaseVerdict.valid,
        archiveStatus: DerivedSyncStatus.ok,
        scratch: Directory('${dir.path}/backup_scratch'),
      );
      final BackupUploadResult first = await up();
      expect(first.outcome, BackupUploadOutcome.uploaded);
      // 🔴 금고 토큰도 시크릿 스캔 정확 값 — 원장 · 매니페스트에 없으니 통과했다.
      expect(first.secretFindings, 0);
      expect((await up()).outcome, BackupUploadOutcome.alreadyThere);
      expect(git.count('PATCH', 'git/refs'), 1);
      // 일일 아카이브 커밋이 실을 체크포인트(D9c) — 지금은 손으로.
      await remote.commit(<String, Uint8List>{
        'archive/checkpoint.json': _b(
          writer.readCheckpoint()!.toCanonicalJson(),
        ),
      }, message: 'checkpoint');
      final List<String> names = await remoteBackupNamesOf(remote);
      expect(names, <String>['bk_20261104T2130Z']);
      final Directory phone = Directory('${dir.path}/new_phone')..createSync();
      final RemoteBackupFetchResult got = await fetchRemoteBackup(
        remote,
        names.single,
        inbox: Directory('${phone.path}/restore_inbox'),
      );
      expect(got.rejectCode, isNull);
      final LedgerRestoreResult placed = restoreLiveLedger(
        got.snapshot!,
        ledgerDir: phone.path,
        archive: await remoteArchiveCheckpointOf(remote),
        scratch: Directory('${phone.path}/scratch')..createSync(),
      );
      expect(placed.rejectCode, isNull);
      expect(
        File(placed.livePath!).readAsBytesSync(),
        point.file.readAsBytesSync(),
      );
    });
  });

  group('🆕 R356 실물 클라이언트 왕복 — REBASED 바로잡기(366)', () {
    late Directory dir;
    late Database db;
    tearDown(() {
      db.close();
      dir.deleteSync(recursive: true);
    });

    test('🔴 옛 체인 올림 → 정정 · 새 기준점 · 로컬 재생성 → 일일 원격 커밋 = 옛 표 파일 지움 + 다시 한 커밋 · 원격 파일 day_hash = 스탬프', () async {
      final DateTime t0 = DateTime.utc(2026, 11, 4, 21, 30);
      dir = Directory.systemTemp.createTempSync('aaq_ghr_');
      final Directory root = Directory('${dir.path}/repo')..createSync();
      final _Clock clock = _Clock(t0);
      db = openLocalLedger(dir.path, RunMode.live, clock: () => t0);
      loadLedgerGolden(db);
      LedgerHashStamper(db, clock: clock).stampThrough('2026-11-04');
      LedgerArchiveWriter writer() => LedgerArchiveWriter(
        db,
        root: root.path,
        mode: RunMode.live,
        clock: clock,
        writerDeviceId: 'dev-1',
        operatorEpoch: 1,
      );
      writer().archiveStamped();
      final GithubArchiveRemote remote = remoteOf();
      expect(remote, isA<ArchiveRemoteReplace>());
      final ArchiveRemoteSyncJob job = ArchiveRemoteSyncJob(
        db,
        clock: clock,
        root: root.path,
        mode: RunMode.live,
        remote: remote,
        vault: vault,
        derivedResyncDailyCap: 1,
      );
      Future<ArchivePushReport> run() => job.run(
        deviceId: 'dev-1',
        epoch: 1,
        lease: () async => LeaseVerdict.valid,
        backupUpload: true,
        staging: Directory('${dir.path}/staging'),
        scratch: Directory('${dir.path}/backup_scratch'),
      );
      const String gone = 'archive/2026/2026-11-02/decision_log.jsonl';
      expect((await run()).relation, DerivedRelation.empty);
      expect(git.filesAtHead().containsKey(gone), isTrue);
      // 정정 — 결정 D-1 이 11-02 → 11-04 · 새 기준점 · 로컬 재생성.
      db.execute(
        "UPDATE decision_log SET created_at = '2026-11-04T05:00:00Z' WHERE decision_id = 'D-1'",
      );
      expect(LedgerIntegrityCheck(db, clock: clock).run().verdict.ok, isFalse);
      seedExecutableSession(db, 'x5:li-base:1', nowUtc: t0, journalId: 'd');
      expect(
        SqliteLedgerRepairStore(db, trusted: _Trusted(t0))
            .applyBaseline(
              repairId: 'rp-base',
              sessionId: 'x5:li-base:1',
              originCode: OriginCodes.chainBroken,
              clearedBy: 'operator',
            )
            .applied,
        isTrue,
      );
      writer().regenerateFrom('2026-11-02');
      // 다음 깨어남(지점 이름 = 분 단위 시각 — 같은 분이면 이름 충돌로 그 회차는 올리지 않는다 · R475).
      clock.at = t0.add(const Duration(minutes: 10));
      final String before = git.head!;
      final ArchivePushReport r = await run();
      expect(r.relation, DerivedRelation.rebased);
      expect(r.removed, <String>[gone]);
      expect(git.commits[git.head]!.parents, <String>[before]);
      final Map<String, Uint8List> head = git.filesAtHead();
      expect(head.containsKey(gone), isFalse);
      for (final Row s in db.select(
        'SELECT authored_date, day_hash FROM ledger_daily_hash ORDER BY authored_date',
      )) {
        final String dayDir = archiveDayDir(
          'archive',
          s['authored_date'] as String,
        );
        expect(
          dayHashFromArchive(<String, String>{
            for (final MapEntry<String, Uint8List> e in head.entries)
              if (e.key.startsWith('$dayDir/'))
                e.key.substring(dayDir.length + 1).replaceAll('.jsonl', ''):
                    utf8.decode(e.value),
          }),
          s['day_hash'],
          reason: s['authored_date'] as String,
        );
      }
      expect(
        utf8.decode(head['archive/checkpoint.json']!),
        writer().readCheckpoint()!.toCanonicalJson(),
      );
      expect((await run()).inSync, isTrue);
    });
  });
}
