// R287 — o_07 ④ 쓰기-읽기 왕복(`SupabaseRoundTrip`) · 부트스트랩 SQL 전문 파일 · 실 Supabase 호출 0(MockClient).
//
// 🔵 잡는 것: ① 통과 = 가입 닫힘 → 읽기 → (없을 때만) 쓰기 한 번 → 되읽힘 · 이미 있으면 쓰기 0 ② 🔴 가입 열림 · 모름 = 쓰기 0 · 통과 아님
//    ③ 표 없음(404) = sqlMissing · 쓰기 0(둘째 표만 없어도) ④ RETIRED · REVOKED = deviceBlocked · 쓰기 0 ⑤ 실패 종류 나눔 ⑥ 쓴 행이
//    되읽히지 않음 = rejected ⑦ 남의 기기 행만 있으면 내 것으로 치지 않는다 ⑧ 던지지 않는다 ⑨ 전문 파일 = 앱이 복사하는 글자와 바이트 같음.
// 🔴 시험 값은 이어 붙여 만든다.

import 'dart:convert';
import 'dart:io';

import 'package:core_engine/testing.dart';
import 'package:data_sync/data_sync.dart';
import 'package:domain_contracts/domain_contracts.dart' show Clock;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

final String _ref = 'q' * 12 + '7' * 8;
final String _url = 'https://$_ref.supabase.co';
final String _pub = 'sb_${'publishable'}_${'K' * 12}${'4' * 10}';
const String _uid = '11111111-2222-4333-8444-555555555555';
const String _me = 'dev-me';

class _Clock implements Clock {
  @override
  DateTime nowUtc() => DateTime.utc(2026, 12, 8, 9);
}

http.Response _json(Object body, [int code = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), code);

Map<String, Object?> _row(String id, String status) => <String, Object?>{
  'device_id': id,
  'label': '운영 폰',
  'status': status,
  'platform': 'android',
  'last_seen_at': null,
};

/// 서버 흉내 — 쓰기(POST)가 201 이면 그 행이 다음 읽기에 보인다.
class _Server {
  _Server({this.rows = const <(String, String)>[], this.session = true});

  List<(String, String)> rows;
  final bool session;
  Object? disableSignup = true;
  int settingsCode = 200;
  int tokenCode = 200;
  int deviceCode = 200;
  int leaseCode = 200;
  int insertCode = 201;

  /// 쓴 뒤 되읽기의 HTTP(0 = 첫 읽기와 같음).
  int againCode = 0;

  /// 썼는데 되읽히지 않음(흉내).
  bool swallow = false;
  Object? Function()? boom;
  final List<http.Request> calls = <http.Request>[];

  late final MemorySecretVault vault = MemorySecretVault(<String, String>{
    'supabase.project_url': _url,
    'supabase.publishable_key': _pub,
    if (session) 'supabase.refresh_token': 'ref-${'R' * 10}',
  });

  late final http.Client net = MockClient((http.Request r) async {
    calls.add(r);
    boom?.call();
    final String p = r.url.path;
    if (p == '/auth/v1/settings') {
      return _json(<String, Object?>{
        'disable_signup': disableSignup,
      }, settingsCode);
    }
    if (p.startsWith('/auth/')) {
      return _json(<String, Object?>{
        'access_token': 'acc-${'A' * 10}',
        'expires_in': 3600,
        'refresh_token': 'ref-${'S' * 10}',
        'user': <String, Object?>{'id': _uid},
      }, tokenCode);
    }
    if (p == '/rest/v1/app_device' && r.method == 'POST') {
      if (insertCode == 201 && !swallow) {
        final Map<String, Object?> b =
            jsonDecode(r.body) as Map<String, Object?>;
        rows = <(String, String)>[
          ...rows,
          (b['device_id']! as String, b['status']! as String),
        ];
      }
      return http.Response('', insertCode);
    }
    if (p == '/rest/v1/app_device') {
      return _json(<Object?>[
        for (final (String id, String st) in rows) _row(id, st),
      ], againCode != 0 && writes.isNotEmpty ? againCode : deviceCode);
    }
    if (p == '/rest/v1/operator_lease') return _json(<Object?>[], leaseCode);
    return http.Response('', 404);
  });

  late final SupabaseAuth auth = SupabaseAuth(net, vault, clock: _Clock());
  late final SupabaseRoundTrip trip = SupabaseRoundTrip(
    auth: auth,
    ledger: SupabaseDeviceLedger(net, vault, auth),
    rpc: SupabaseLeaseRpc(net, vault, auth),
    deviceId: _me,
  );

  List<http.Request> get writes => calls
      .where(
        (http.Request r) => r.method == 'POST' && r.url.path.contains('/rest/'),
      )
      .toList();
  List<String> get order => <String>[
    for (final http.Request r in calls)
      if (!r.url.path.startsWith('/auth/v1/token'))
        '${r.method} ${r.url.path.split('/').last}',
  ];
}

void main() {
  test(
    '🔴 처음 = 가입 확인 → 읽기 → 쓰기 한 번(viewer · PENDING · 내 사용자) → 되읽기 → 통과',
    () async {
      final _Server s = _Server();
      expect(await s.trip.check(), SupabaseRoundTripState.passed);
      expect(s.order, <String>[
        'GET settings',
        'GET app_device',
        'GET operator_lease',
        'POST app_device',
        'GET app_device',
        'GET operator_lease',
      ]);
      expect(jsonDecode(s.writes.single.body), <String, Object?>{
        'device_id': _me,
        'label': '운영 폰',
        'role': 'viewer',
        'status': 'PENDING',
        'platform': 'android',
        'owner_uid': _uid,
        'auth_uid': _uid,
      });
      // 🔴 리스 · 승격 호출 0.
      expect(
        s.calls.where((http.Request r) => r.url.path.contains('/rpc/')),
        isEmpty,
      );
    },
  );

  for (final String st in <String>['PENDING', 'ACTIVE']) {
    test('이 폰의 행이 이미 있다($st) = 쓰기 0 · 통과(주기마다 불러도 쓰기는 한 번)', () async {
      final _Server s = _Server(rows: <(String, String)>[(_me, st)]);
      expect(await s.trip.check(), SupabaseRoundTripState.passed);
      expect(await s.trip.check(), SupabaseRoundTripState.passed);
      expect(s.writes, isEmpty);
    });
  }

  test('두 번 부르면 쓰기는 한 번(첫 번에 쓴 행을 되읽는다)', () async {
    final _Server s = _Server();
    await s.trip.check();
    expect(await s.trip.check(), SupabaseRoundTripState.passed);
    expect(s.writes, hasLength(1));
  });

  test('🔴 남의 기기 행만 있으면 내 것이 아니다 → 쓴다', () async {
    final _Server s = _Server(
      rows: const <(String, String)>[('dev-other', 'ACTIVE')],
    );
    expect(await s.trip.check(), SupabaseRoundTripState.passed);
    expect(s.writes, hasLength(1));
  });

  test('🔴 남의 기기가 RETIRED · REVOKED 여도 내 판정과 무관', () async {
    final _Server s = _Server(
      rows: const <(String, String)>[
        ('dev-a', 'RETIRED'),
        ('dev-b', 'REVOKED'),
      ],
    );
    expect(await s.trip.check(), SupabaseRoundTripState.passed);
  });

  for (final String st in <String>['RETIRED', 'REVOKED']) {
    test('🔴 이 폰의 행 = $st → deviceBlocked · 쓰기 0', () async {
      final _Server s = _Server(rows: <(String, String)>[(_me, st)]);
      expect(await s.trip.check(), SupabaseRoundTripState.deviceBlocked);
      expect(s.writes, isEmpty);
    });
  }

  test('🔴 가입 열림 = signupOpen · 기기 원장 호출 0 · 쓰기 0(행이 이미 있어도)', () async {
    for (final List<(String, String)> rows in <List<(String, String)>>[
      <(String, String)>[],
      <(String, String)>[(_me, 'PENDING')],
    ]) {
      final _Server s = _Server(rows: rows)..disableSignup = false;
      expect(await s.trip.check(), SupabaseRoundTripState.signupOpen);
      expect(s.order, <String>['GET settings']);
    }
  });

  for (final (String name, Object? v, int code, SupabaseRoundTripState want)
      in <(String, Object?, int, SupabaseRoundTripState)>[
        ('칸 글자 꼴', 'false', 200, SupabaseRoundTripState.rejected),
        ('칸 null', null, 200, SupabaseRoundTripState.rejected),
        ('401', true, 401, SupabaseRoundTripState.rejected),
        ('503', true, 503, SupabaseRoundTripState.unreachable),
      ]) {
    test('🔴 가입 모름($name) = ${want.name} · 쓰기 0(모름 = 닫힘 아님)', () async {
      final _Server s = _Server()
        ..disableSignup = v
        ..settingsCode = code;
      expect(await s.trip.check(), want);
      expect(s.writes, isEmpty);
      expect(s.order, <String>['GET settings']);
    });
  }

  for (final (String name, int dev, int lease) in <(String, int, int)>[
    ('기기 표 없음', 404, 200),
    ('리스 표 없음', 200, 404),
    ('둘 다 없음', 404, 404),
  ]) {
    test('🔴 $name(404) = sqlMissing · 쓰기 0', () async {
      final _Server s = _Server()
        ..deviceCode = dev
        ..leaseCode = lease;
      expect(await s.trip.check(), SupabaseRoundTripState.sqlMissing);
      expect(s.writes, isEmpty);
    });
  }

  for (final (int code, SupabaseRoundTripState want)
      in <(int, SupabaseRoundTripState)>[
        (400, SupabaseRoundTripState.rejected),
        (401, SupabaseRoundTripState.rejected),
        (403, SupabaseRoundTripState.rejected),
        (500, SupabaseRoundTripState.unreachable),
        (503, SupabaseRoundTripState.unreachable),
      ]) {
    test('읽기 HTTP $code = ${want.name} · 쓰기 0', () async {
      final _Server s = _Server()..deviceCode = code;
      expect(await s.trip.check(), want);
      expect(s.writes, isEmpty);
    });
  }

  for (final (int code, SupabaseRoundTripState want)
      in <(int, SupabaseRoundTripState)>[
        (403, SupabaseRoundTripState.rejected),
        (400, SupabaseRoundTripState.rejected),
        (404, SupabaseRoundTripState.rejected),
        (503, SupabaseRoundTripState.unreachable),
      ]) {
    test('쓰기 HTTP $code = ${want.name}(통과 아님)', () async {
      final _Server s = _Server()..insertCode = code;
      expect(await s.trip.check(), want);
    });
  }

  test('🔴 쓰기 409(이미 있음)인데 되읽히지 않음 = rejected(남이 같은 id 를 쥠)', () async {
    final _Server s = _Server()..insertCode = 409;
    expect(await s.trip.check(), SupabaseRoundTripState.rejected);
  });

  test('🔴 썼다(201)는데 되읽히지 않음 = rejected(쓰기만으로는 통과 아님)', () async {
    final _Server s = _Server()..swallow = true;
    expect(await s.trip.check(), SupabaseRoundTripState.rejected);
    expect(s.writes, hasLength(1));
  });

  for (final (int code, SupabaseRoundTripState want)
      in <(int, SupabaseRoundTripState)>[
        (503, SupabaseRoundTripState.unreachable),
        (404, SupabaseRoundTripState.sqlMissing),
        (403, SupabaseRoundTripState.rejected),
      ]) {
    test(
      '🔴 쓴 뒤 되읽기 HTTP $code = ${want.name}(되읽기 실패 ≠ 거절 하나로 뭉개지 않는다)',
      () async {
        final _Server s = _Server()..againCode = code;
        expect(await s.trip.check(), want);
        expect(s.writes, hasLength(1));
      },
    );
  }

  test('로그인 세션 없음 = notSignedIn · 쓰기 0', () async {
    final _Server s = _Server(session: false);
    expect(await s.trip.check(), SupabaseRoundTripState.notSignedIn);
    expect(s.writes, isEmpty);
  });

  test('연결 칸 없음 = notSignedIn · 망 0', () async {
    final _Server s = _Server();
    await s.vault.delete(SupabaseSecretIds.projectUrl);
    expect(await s.trip.check(), SupabaseRoundTripState.notSignedIn);
    expect(s.calls, isEmpty);
  });

  test('토큰 새로고침 서버 오류(세션은 있음) = unreachable', () async {
    final _Server s = _Server()..tokenCode = 503;
    expect(await s.trip.check(), SupabaseRoundTripState.unreachable);
    expect(s.writes, isEmpty);
  });

  test('망 끊김 = unreachable', () async {
    final _Server s = _Server()..boom = () => throw http.ClientException('끊김');
    expect(await s.trip.check(), SupabaseRoundTripState.unreachable);
  });

  test('🔴 던지지 않는다 — 예상 못 한 오류 = rejected', () async {
    final _Server s = _Server()..boom = () => throw StateError('예상 밖');
    expect(await s.trip.check(), SupabaseRoundTripState.rejected);
  });

  group('부트스트랩 SQL 전문 파일(PC 에서 복사)', () {
    final String file = File('sql/supabase_bootstrap_full.sql')
        .readAsStringSync();
    final SupabaseBootstrapSql s = SupabaseBootstrapSql.assemble(
      readModelsSql: supabaseReadModelsSql(),
    );

    test('🔴 폰 앱이 복사하는 전문과 바이트 같음 · 완성 판', () {
      expect(s.complete, isTrue);
      expect(file, s.text);
      expect(
        file,
        startsWith('-- AutoAlphaQuant Supabase 부트스트랩 SQL — 판 ${s.edition}\n'),
      );
    });

    test('🔴 비밀 0 — 주소 · 키 꼴 없음', () {
      expect(file, isNot(contains('supabase.co')));
      expect(file, isNot(contains('sb_${'secret'}_')));
      expect(file, isNot(contains('eyJ${'hbGci'}')));
    });
  });
}
