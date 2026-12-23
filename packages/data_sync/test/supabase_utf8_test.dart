// 🆕 미결 253 — Supabase 응답 본문 = 늘 UTF-8(설계 13 §8 R285 · RFC 8259 §8.1 «JSON = UTF-8»).
//
// 🔴 왜: `http.Response.body` 는 머리(content-type)를 믿고 글자를 푼다 — 머리 없음 · JSON 아닌 종류 · 다른 charset = latin1 등으로 풀려
//    뷰어가 낸 일지 근거(한글)가 **깨진 채 유효한 JSON** 으로 원장에 들어간다(조용한 손상). 바이트를 그대로 UTF-8 로 풀면 머리와 무관하다.
// ① 부르는 곳 여섯(로그인 · 가입 확인 · 리스 · 명령 당김 · op_push · rm_push) × 머리 여덟 꼴 = 같은 결과 · 글자 그대로
// ② UTF-8 이 아닌 바이트 = 응답 꼴 실패(받아 주지 않는다 · 던지지 않는다)
// ③ 🔴 다시 새지 않게 — `lib/src/supabase/` 에서 응답 본문을 읽는 곳 = `supabase_json.dart` 하나(`.body` 0 · `.bodyBytes` 1).

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:core_engine/testing.dart' show MemorySecretVault;
import 'package:data_sync/data_sync.dart';
import 'package:domain_contracts/domain_contracts.dart'
    show Clock, OpsPushTables, ReadModelTables;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

final String _ref = 'q' * 12 + '7' * 8;
final String _url = 'https://$_ref.supabase.co';
final String _pub = 'sb_${'publishable'}_${'K' * 12}${'4' * 10}';

class _Clock implements Clock {
  @override
  DateTime nowUtc() => DateTime.utc(2026, 12, 8, 9);
}

/// 뷰어가 낸 일지 근거(한글 · 이모지 — 여러 바이트).
const String _ko = '코스피 과열 — 근거 «12개월 선행 PER» 🇰🇷';

/// 토큰 응답(한글 칸 하나 — 다른 글자표로 풀면 us-ascii 는 못 푼다).
Map<String, Object?> _token() => <String, Object?>{
  'access_token': 'acc-${'A' * 10}',
  'expires_in': 3600,
  'refresh_token': 'ref-${'R' * 12}',
  'user': <String, Object?>{'id': 'uid-1', 'note': _ko},
};

/// 머리 꼴 — 프록시 · Edge 가 charset 을 떼거나 바꾼 것까지.
const Map<String, Map<String, String>> _heads = <String, Map<String, String>>{
  '머리 없음': <String, String>{},
  'application/json(charset 없음)': <String, String>{
    'content-type': 'application/json',
  },
  'text/plain': <String, String>{'content-type': 'text/plain'},
  'PostgREST 한 행 꼴': <String, String>{
    'content-type': 'application/vnd.pgrst.object+json',
  },
  'charset=iso-8859-1': <String, String>{
    'content-type': 'application/json; charset=iso-8859-1',
  },
  'charset=us-ascii': <String, String>{
    'content-type': 'application/json; charset=us-ascii',
  },
  '틀린 머리': <String, String>{'content-type': 'application-json'},
  '실 PostgREST': <String, String>{
    'content-type': 'application/json; charset=utf-8',
  },
};

http.Response _bytes(Object? json, Map<String, String> head) =>
    http.Response.bytes(utf8.encode(jsonEncode(json)), 200, headers: head);

/// 꼴은 JSON 이지만 글자 바이트가 UTF-8 이 아닌 응답.
http.Response _broken(Object? json) {
  final List<int> raw = utf8.encode(jsonEncode(json));
  final int at = raw.indexWhere((int b) => b >= 0x80);
  return http.Response.bytes(
    Uint8List.fromList(<int>[...raw.take(at), 0xff, ...raw.skip(at + 1)]),
    200,
  );
}

class _Net {
  _Net({this.auth, this.rpc, this.settings})
    : vault = MemorySecretVault(<String, String>{
        'supabase.project_url': _url,
        'supabase.publishable_key': _pub,
        'supabase.refresh_token': 'ref-${'R' * 12}',
      });

  final http.Response? auth;
  final http.Response? rpc;
  final http.Response? settings;
  final MemorySecretVault vault;

  late final http.Client net = MockClient((http.Request r) async {
    if (r.url.path.endsWith('/settings')) return settings!;
    if (r.url.path.startsWith('/auth/')) {
      return auth ??
          _bytes(_token(), const <String, String>{
            'content-type': 'application/json; charset=utf-8',
          });
    }
    return rpc!;
  });
  late final SupabaseAuth sa = SupabaseAuth(net, vault, clock: _Clock());
}

/// 부르는 곳 여섯 — (이름 · 응답 JSON · 부르고 결과 글자로 · 응답 꼴 실패 글자).
typedef _Case = ({
  String name,
  Object? json,
  Future<String> Function(http.Response reply) call,
  String ok,
  String bad,
});

final List<_Case> _cases = <_Case>[
  (
    name: '로그인',
    json: _token(),
    call: (http.Response reply) async {
      final SupabaseAuthResult r = await _Net(auth: reply).sa
          .signIn(email: 'a@b.test', password: 'pw-${'x' * 8}');
      return r.ok ? 'ok ${r.userId}' : 'fail ${r.failure!.name}';
    },
    ok: 'ok uid-1',
    bad: 'fail badResponse',
  ),
  (
    name: '가입 확인',
    json: <String, Object?>{'disable_signup': true, 'note': _ko},
    call: (http.Response reply) async {
      final SupabaseSignupRead r = await _Net(settings: reply).sa.readSignup();
      return r.failure == null
          ? 'open ${r.signupOpen}'
          : 'fail ${r.failure!.name}';
    },
    ok: 'open false',
    bad: 'fail badResponse',
  ),
  (
    name: '운영 권한',
    json: <Object?>[
      <String, Object?>{
        'code': null,
        'epoch': 7,
        'expires_at': '2026-12-08T09:10:00Z',
        'note': _ko,
      },
    ],
    call: (http.Response reply) async {
      final _Net n = _Net(rpc: reply);
      final LeaseRpcResult r = await SupabaseLeaseRpc(
        n.net,
        n.vault,
        n.sa,
      ).renew(deviceId: 'dev-a', epoch: 7);
      return r.failure == null ? 'epoch ${r.epoch}' : 'fail ${r.failure!.name}';
    },
    ok: 'epoch 7',
    bad: 'fail badResponse',
  ),
  (
    name: '명령 당김',
    json: <Object?>[
      <String, Object?>{
        'command_id': 'a',
        'payload': <String, Object?>{'rationale': _ko},
      },
    ],
    call: (http.Response reply) async {
      final _Net n = _Net(rpc: reply);
      final CommandOpenResult r = await SupabaseCommandOpen(
        n.net,
        n.vault,
        n.sa,
      ).open();
      if (!r.ok) return 'fail ${r.failure!.name}';
      final Map<String, Object?> p =
          r.rows!.single['payload']! as Map<String, Object?>;
      return 'text ${p['rationale']}';
    },
    ok: 'text $_ko',
    bad: 'fail badResponse',
  ),
  (
    name: 'op_push',
    json: <Object?>[
      <String, Object?>{
        'code': null,
        'epoch': 7,
        'accepted': 0,
        'skipped': 0,
        'note': _ko,
      },
    ],
    call: (http.Response reply) async {
      final _Net n = _Net(rpc: reply);
      final OpsPushResult r = await SupabaseOpsPush(n.net, n.vault, n.sa).push(
        deviceId: 'dev-a',
        epoch: 7,
        table: OpsPushTables.all.first,
        rows: const <Map<String, Object?>>[],
      );
      return r.failure == null ? 'epoch ${r.epoch}' : 'fail ${r.failure!.name}';
    },
    ok: 'epoch 7',
    bad: 'fail badResponse',
  ),
  (
    name: 'rm_push',
    json: <Object?>[
      <String, Object?>{
        'code': null,
        'epoch': 7,
        'accepted': 0,
        'skipped': 0,
        'note': _ko,
      },
    ],
    call: (http.Response reply) async {
      final _Net n = _Net(rpc: reply);
      final ReadModelPushResult r =
          await SupabaseReadModelPush(n.net, n.vault, n.sa).push(
            deviceId: 'dev-a',
            epoch: 7,
            table: ReadModelTables.watchdog,
            rows: const <Map<String, Object?>>[],
          );
      return r.failure == null ? 'epoch ${r.epoch}' : 'fail ${r.failure!.name}';
    },
    ok: 'epoch 7',
    bad: 'fail badResponse',
  ),
];

void main() {
  for (final _Case c in _cases) {
    for (final MapEntry<String, Map<String, String>> h in _heads.entries) {
      test('🔴 ${c.name} — ${h.key} = UTF-8 로 풀어 같은 결과', () async {
        expect(await c.call(_bytes(c.json, h.value)), c.ok);
      });
    }
    test('🔴 ${c.name} — UTF-8 이 아닌 바이트 = 응답 꼴 실패(받지 않음 · 던지지 않음)', () async {
      expect(await c.call(_broken(c.json)), c.bad);
    });
    test('${c.name} — 앞 BOM = 떼고 읽는다(Dart utf8)', () async {
      expect(
        await c.call(
          http.Response.bytes(<int>[
            0xef,
            0xbb,
            0xbf,
            ...utf8.encode(jsonEncode(c.json)),
          ], 200),
        ),
        c.ok,
      );
    });
  }

  test('🔴 다시 새지 않게 — 응답 본문을 읽는 곳 = supabase_json.dart 하나', () {
    final List<File> files =
        Directory('lib/src/supabase')
            .listSync()
            .whereType<File>()
            .where((File f) => f.path.endsWith('.dart'))
            .toList()
          ..sort((File a, File b) => a.path.compareTo(b.path));
    expect(files.length, greaterThan(10));
    expect(
      <String>[
        for (final File f in files)
          for (final String line in f.readAsLinesSync())
            // 주석 줄은 뺀다(까닭을 적은 글에 이름이 나온다).
            if (!line.trimLeft().startsWith('//') &&
                RegExp(r'\.body(Bytes)?\b').hasMatch(line))
              '${f.uri.pathSegments.last}: ${line.trim()}',
      ],
      <String>[
        'supabase_json.dart: return jsonDecode(utf8.decode(r.bodyBytes));',
      ],
    );
  });
}
