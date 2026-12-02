// 🆕 미결 247 ⓑ — 운영 폰 페어링 클라이언트(티켓 발급 · 뷰어 폐기) 시험(설계 13 §8 R323 · 계약 v1.41 §50 · v1.45 §53).
//
// ① 발급 = 계약 인자 4 · 경로 rpc/pairing_ticket_issue · 🔴 서버에는 sha256 만(본문에 논스 0) · 해시 = 서버 `pairing_claim` 식
//    (UTF-8 sha256 16진 64) · 성공 = QR 한 벌(읽기 함수가 되읽는다) + 서버 만료 시각 · 논스 = base64url 43 · 부를 때마다 새 논스
// ② 🔴 망에 나가기 전 — 수명 범위 밖 = ArgumentError · 금고 없음 · 꼴 아님 = config · QR 한 벌을 못 지으면 config + 입력 코드(망 0)
// ③ 거부 = 이 RPC 가 돌려줄 수 있는 코드만(발급 = 리스 2 ∪ 티켓 무효 · 폐기 = 리스 2 ∪ 기기 자격) · 성공 꼴(발급 = 만료 있음 · 폐기 = 없음) ·
//    401 새 토큰 한 번 · 5xx · 망 · 로그인 없음
// ④ 폐기 = 계약 인자 3 · 경로 rpc/pairing_revoke · 성공 = epoch · 만료 없음
// ⑤ 🔴 값이 새지 않는다 — 결과 · 티켓 · 오류의 toString 에 논스 · 주소 · 키 · 토큰 0

import 'dart:convert';
import 'dart:math';

import 'package:core_engine/core_engine.dart' show SecretVault;
import 'package:core_engine/testing.dart' show MemorySecretVault;
import 'package:crypto/crypto.dart' show sha256;
import 'package:data_sync/data_sync.dart';
import 'package:domain_contracts/domain_contracts.dart'
    show
        Clock,
        PairingQrPayload,
        PairingRpcNames,
        PairingRpcParams,
        PairingTicketLimits;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

final String _ref = 'p' * 12 + '3' * 8;
final String _url = 'https://$_ref.supabase.co';
final String _pub = 'sb_${'publishable'}_${'Q' * 12}${'8' * 10}';
String _access(int n) => 'acc-${'T' * 10}-$n';
const String _exp = '2026-12-08T00:15:00+00:00';

class _Clock implements Clock {
  _Clock(this.now);
  DateTime now;
  @override
  DateTime nowUtc() => now;
}

class _Rig {
  _Rig({Map<String, String>? vault, this.random, bool signedIn = true})
    : vault = MemorySecretVault(
        vault ??
            <String, String>{
              'supabase.project_url': '$_url/',
              'supabase.publishable_key': _pub,
              if (signedIn) 'supabase.refresh_token': 'ref-${'R' * 12}',
            },
      );

  final MemorySecretVault vault;
  final Random? random;
  final List<http.Request> rpc = <http.Request>[];
  int tokenN = 0;
  bool authFails = false;
  http.Response Function(int i) reply = (int i) =>
      _answer(null, 7, _exp); // 기본 = 발급 성공

  late final http.Client net = MockClient((http.Request r) async {
    if (r.url.path.startsWith('/auth/')) {
      if (authFails) return http.Response('{}', 400);
      return http.Response(
        jsonEncode(<String, Object?>{
          'access_token': _access(++tokenN),
          'expires_in': 3600,
          'refresh_token': 'ref-${'R' * 12}-$tokenN',
          'user': <String, Object?>{'id': 'uid-1'},
        }),
        200,
      );
    }
    rpc.add(r);
    return reply(rpc.length - 1);
  });
  late final SupabasePairingRpc client = SupabasePairingRpc(
    net,
    vault,
    SupabaseAuth(net, vault, clock: _Clock(DateTime.utc(2026, 12, 8))),
    random: random,
  );

  Future<PairingIssueOutcome> issue({int ttl = 15}) =>
      client.issueTicket(deviceId: 'dev-op', epoch: 7, ttlMinutes: ttl);

  Future<PairingRpcResult> revoke() =>
      client.revoke(deviceId: 'dev-op', epoch: 7, targetDeviceId: 'dev-vw');
}

/// 보낸 본문(한 부름).
Map<String, Object?> _bodyOf(http.Request r) =>
    jsonDecode(r.body) as Map<String, Object?>;

http.Response _answer(Object? code, Object? epoch, Object? exp) =>
    http.Response(
      jsonEncode(<Object>[
        <String, Object?>{'code': code, 'epoch': epoch, 'expires_at': exp},
      ]),
      200,
    );

/// 이 글자들이 어디에도 나오면 안 된다.
List<String> _secretsOf(PairingTicket t) => <String>[
  t.payload.ticketNonce,
  t.payload.encode(),
  _ref,
  _pub,
  'acc-',
  'ref-',
];

class _ThrowingVault implements SecretVault {
  @override
  Object? noSuchMethod(Invocation invocation) =>
      Future<Never>.error(StateError('vault'));
}

void main() {
  group('① 발급', () {
    test('인자 4 = 계약 · 경로 · 🔴 서버에는 sha256 만 · 성공 = QR 한 벌 + 서버 만료', () async {
      final _Rig rig = _Rig();
      final PairingIssueOutcome o = await rig.issue();
      expect(o.result.ok, isTrue);
      expect(o.result.epoch, 7);
      final PairingTicket t = o.ticket!;
      expect(t.expiresAtUtc, DateTime.utc(2026, 12, 8, 0, 15));
      expect(t.expiresAtUtc.isUtc, isTrue);

      final http.Request req = rig.rpc.single;
      expect(req.url.path, '/rest/v1/rpc/${PairingRpcNames.ticketIssue}');
      expect(req.url.host, '$_ref.supabase.co');
      expect(req.headers['apikey'], _pub);
      expect(req.headers['authorization'], 'Bearer ${_access(1)}');
      final Map<String, Object?> body =
          jsonDecode(req.body) as Map<String, Object?>;
      expect(body.keys.toSet(), <String>{
        PairingRpcParams.deviceId,
        PairingRpcParams.epoch,
        PairingRpcParams.ticketNonceHash,
        PairingRpcParams.ticketTtlMinutes,
      });
      expect(body[PairingRpcParams.deviceId], 'dev-op');
      expect(body[PairingRpcParams.epoch], 7);
      expect(body[PairingRpcParams.ticketTtlMinutes], 15);
      final String nonce = t.payload.ticketNonce;
      // 🔴 서버 `pairing_claim` 이 대조하는 식 = sha256(convert_to(논스, 'UTF8')) 16진 소문자.
      expect(
        body[PairingRpcParams.ticketNonceHash],
        sha256.convert(utf8.encode(nonce)).toString(),
      );
      expect(
        body[PairingRpcParams.ticketNonceHash],
        matches(r'^[0-9a-f]{64}$'),
      );
      // 🔴 평문 · QR 글자 · 키는 본문에 0.
      expect(req.body, isNot(contains(nonce)));
      expect(req.body, isNot(contains(_pub)));
      expect(req.body, isNot(contains(_ref)));

      // 논스 = base64url 43(32바이트 · 덧붙임 0).
      expect(nonce, matches(r'^[A-Za-z0-9_-]{43}$'));
      expect(base64Url.decode('$nonce=').length, kPairingNonceBytes);
      // QR 한 벌 = 계약 읽기 함수가 같은 값으로 되읽는다(금고 주소 끝 `/` 는 뗀다).
      final PairingQrPayload back = PairingQrPayload.read(t.payload.encode())
          .payload!;
      expect(back.projectUrl, _url);
      expect(back.publishableKey, _pub);
      expect(back.ticketNonce, nonce);
    });

    test('객체 하나로 와도 받는다 · 만료 시각 꼴 = 오프셋 있는 ISO', () async {
      final _Rig rig = _Rig()
        ..reply = (int i) => http.Response(
          jsonEncode(<String, Object?>{
            'code': null,
            'epoch': 9,
            'expires_at': '2026-12-08T09:15:00+09:00',
          }),
          200,
        );
      final PairingIssueOutcome o = await rig.issue();
      expect(o.result.epoch, 9);
      expect(o.ticket!.expiresAtUtc, DateTime.utc(2026, 12, 8, 0, 15));
    });

    test('부를 때마다 새 논스(기본 = Random.secure) · 고정 씨앗 = 같은 논스', () async {
      final _Rig rig = _Rig();
      final String a = (await rig.issue()).ticket!.payload.ticketNonce;
      final String b = (await rig.issue()).ticket!.payload.ticketNonce;
      expect(a, isNot(b));
      expect(
        _bodyOf(rig.rpc[0])[PairingRpcParams.ticketNonceHash],
        isNot(_bodyOf(rig.rpc[1])[PairingRpcParams.ticketNonceHash]),
      );
      final String s1 = (await _Rig(
        random: Random(5),
      ).issue()).ticket!.payload.ticketNonce;
      final String s2 = (await _Rig(
        random: Random(5),
      ).issue()).ticket!.payload.ticketNonce;
      final String s3 = (await _Rig(
        random: Random(6),
      ).issue()).ticket!.payload.ticketNonce;
      expect(s1, s2);
      expect(s1, isNot(s3));
    });

    test('liveAt = 신뢰 시각이 만료 앞일 때만', () async {
      final PairingTicket t = (await _Rig().issue()).ticket!;
      expect(t.liveAt(DateTime.utc(2026, 12, 8, 0, 14, 59)), isTrue);
      expect(t.liveAt(DateTime.utc(2026, 12, 8, 0, 15)), isFalse);
      expect(t.liveAt(DateTime.utc(2026, 12, 8, 0, 16)), isFalse);
      // 한국 시각으로 넘겨도 같은 순간으로 본다.
      expect(t.liveAt(DateTime.parse('2026-12-08T09:14:00+09:00')), isTrue);
    });
  });

  group('② 망에 나가기 전', () {
    test('🔴 수명 범위 밖 = ArgumentError · 망 0 · 경계 1 · 60 = 보낸다', () async {
      for (final int bad in <int>[
        PairingTicketLimits.ttlMinutesMin - 1,
        PairingTicketLimits.ttlMinutesMax + 1,
        -15,
      ]) {
        final _Rig rig = _Rig();
        await expectLater(rig.issue(ttl: bad), throwsArgumentError);
        expect(rig.rpc, isEmpty);
        expect(rig.tokenN, 0);
      }
      for (final int ok in <int>[
        PairingTicketLimits.ttlMinutesMin,
        PairingTicketLimits.ttlMinutesMax,
      ]) {
        final _Rig rig = _Rig();
        expect((await rig.issue(ttl: ok)).result.ok, isTrue);
        expect(_bodyOf(rig.rpc.single)[PairingRpcParams.ticketTtlMinutes], ok);
      }
    });

    test('금고 없음 · 꼴 아님 · 금고 실패 = config · 망 0 · 티켓 0', () async {
      for (final Map<String, String> v in <Map<String, String>>[
        <String, String>{},
        <String, String>{'supabase.project_url': _url},
        <String, String>{'supabase.publishable_key': _pub},
        <String, String>{
          'supabase.project_url': 'https://example.com',
          'supabase.publishable_key': _pub,
        },
        <String, String>{
          'supabase.project_url': _url,
          'supabase.publishable_key': 'sb_secret_${'x' * 20}',
        },
      ]) {
        final _Rig rig = _Rig(vault: v);
        final PairingIssueOutcome o = await rig.issue();
        expect(o.result.failure, LeaseRpcFailure.config, reason: '$v');
        expect(o.result.inputCode, isNull);
        expect(o.ticket, isNull);
        expect(rig.rpc, isEmpty);
        final PairingRpcResult r = await rig.revoke();
        expect(r.failure, LeaseRpcFailure.config);
        expect(rig.rpc, isEmpty);
      }
      final http.Client never = MockClient((http.Request r) async {
        fail('망에 나가면 안 된다');
      });
      final SupabasePairingRpc thrown = SupabasePairingRpc(
        never,
        _ThrowingVault(),
        SupabaseAuth(
          never,
          MemorySecretVault(),
          clock: _Clock(DateTime.utc(2026, 12, 8)),
        ),
      );
      expect(
        (await thrown.issueTicket(
          deviceId: 'd',
          epoch: 1,
          ttlMinutes: 15,
        )).result.failure,
        LeaseRpcFailure.config,
      );
      expect(
        (await thrown.revoke(
          deviceId: 'd',
          epoch: 1,
          targetDeviceId: 't',
        )).failure,
        LeaseRpcFailure.config,
      );
    });

    test('🔴 QR 한 벌을 못 지으면 서버에 티켓을 남기지 않는다(config + 입력 코드 · 망 0)', () async {
      // 연결 확인은 받지만(역할 anon · 세 조각) QR 꼴(base64url 세 조각)은 받지 않는 옛 JWT — `+` · `=` 가 섞인 서명.
      final String head = base64Url
          .encode(utf8.encode('{"alg":"HS256"}'))
          .replaceAll('=', '');
      final String claims = base64Url
          .encode(utf8.encode('{"role":"anon"}'))
          .replaceAll('=', '');
      final String key = '$head.$claims.ab+cd/ef==';
      expect(supabasePublishableKeyProblem(key), isNull);
      final _Rig rig = _Rig(
        vault: <String, String>{
          'supabase.project_url': _url,
          'supabase.publishable_key': key,
          'supabase.refresh_token': 'ref-${'R' * 12}',
        },
      );
      final PairingIssueOutcome o = await rig.issue();
      expect(o.result.failure, LeaseRpcFailure.config);
      expect(o.result.inputCode, 'SUPABASE_KEY_INVALID');
      expect(o.ticket, isNull);
      expect(rig.rpc, isEmpty);
      expect(rig.tokenN, 0);
      expect(o.toString(), isNot(contains(claims)));
    });

    test('로그인 없음 = notSignedIn · 망 0', () async {
      final _Rig rig = _Rig(signedIn: false);
      expect((await rig.issue()).result.failure, LeaseRpcFailure.notSignedIn);
      expect((await rig.revoke()).failure, LeaseRpcFailure.notSignedIn);
      expect(rig.rpc, isEmpty);
    });
  });

  group('③ 답 해석', () {
    test('발급 거부 = 리스 2 ∪ 티켓 무효 · 티켓 0', () async {
      expect(kPairingIssueCodes, <String>{
        'LEASE_LOST',
        'LEASE_DEVICE_NOT_ELIGIBLE',
        'PAIRING_TICKET_INVALID',
      });
      for (final String code in kPairingIssueCodes) {
        for (final Object? epoch in <Object?>[8, null]) {
          final _Rig rig = _Rig()
            ..reply = (int i) => _answer(code, epoch, null);
          final PairingIssueOutcome o = await rig.issue();
          expect(
            (o.result.code, o.result.epoch, o.result.ok, o.result.failure),
            (code, epoch, false, null),
          );
          expect(o.ticket, isNull);
        }
      }
    });

    test('폐기 거부 = 리스 2 ∪ 기기 자격 · 성공 = epoch · 만료 없음', () async {
      expect(kPairingRevokeCodes, <String>{
        'LEASE_LOST',
        'LEASE_DEVICE_NOT_ELIGIBLE',
        'PAIRING_DEVICE_NOT_ELIGIBLE',
      });
      for (final String code in kPairingRevokeCodes) {
        final _Rig rig = _Rig()..reply = (int i) => _answer(code, 8, null);
        final PairingRpcResult r = await rig.revoke();
        expect((r.code, r.epoch, r.ok, r.failure), (code, 8, false, null));
      }
      final _Rig ok = _Rig()..reply = (int i) => _answer(null, 7, null);
      final PairingRpcResult r = await ok.revoke();
      expect((r.ok, r.code, r.epoch), (true, null, 7));
      final http.Request req = ok.rpc.single;
      expect(req.url.path, '/rest/v1/rpc/${PairingRpcNames.revoke}');
      expect(jsonDecode(req.body), <String, Object?>{
        PairingRpcParams.deviceId: 'dev-op',
        PairingRpcParams.epoch: 7,
        PairingRpcParams.targetDeviceId: 'dev-vw',
      });
      expect(req.headers['apikey'], _pub);
    });

    test('꼴 아님 · 다른 RPC 의 코드 = badResponse(발급)', () async {
      for (final http.Response bad in <http.Response>[
        _answer('PAIRING_DEVICE_NOT_ELIGIBLE', 7, null), // 폐기 글자
        _answer('PAIRING_TICKET_EXPIRED', 7, null), // 클레임 글자
        _answer('LEASE_HELD_BY_OTHER', 7, null), // 리스 클레임 글자
        _answer('OPS_PUSH_ROWS_INVALID', 7, null),
        _answer(7, 7, null),
        _answer(null, 7, null), // 성공인데 만료 없음
        _answer(null, null, _exp), // 성공인데 epoch 없음
        _answer('LEASE_LOST', 7, _exp), // 거부인데 만료 있음
        _answer(null, '7', _exp),
        _answer(null, 7.5, _exp),
        _answer(null, 7, '2026-12-08T00:15:00'), // 오프셋 없음
        _answer(null, 7, 'not a time+09:00'),
        _answer(null, 7, 1733616900),
        http.Response('[]', 200),
        http.Response('[{},{}]', 200),
        http.Response('nope', 200),
        http.Response('null', 200),
        http.Response('"x"', 200),
        http.Response(jsonEncode(<Object?>[null]), 200),
      ]) {
        final _Rig rig = _Rig()..reply = (int i) => bad;
        final PairingIssueOutcome o = await rig.issue();
        expect(o.result.failure, LeaseRpcFailure.badResponse, reason: bad.body);
        expect(o.result.statusCode, 200, reason: bad.body);
        expect(o.ticket, isNull, reason: bad.body);
      }
    });

    test('꼴 아님 · 다른 RPC 의 코드 = badResponse(폐기)', () async {
      for (final http.Response bad in <http.Response>[
        _answer('PAIRING_TICKET_INVALID', 7, null), // 발급 글자
        _answer('PAIRING_TICKET_EXPIRED', 7, null),
        _answer('LEASE_HELD_BY_OTHER', 7, null),
        _answer(null, 7, _exp), // 성공인데 만료 있음
        _answer(null, null, null), // 성공인데 epoch 없음
        _answer('LEASE_LOST', 7, _exp),
        http.Response('[]', 200),
        http.Response('nope', 200),
      ]) {
        final _Rig rig = _Rig()..reply = (int i) => bad;
        final PairingRpcResult r = await rig.revoke();
        expect(r.failure, LeaseRpcFailure.badResponse, reason: bad.body);
        expect(r.statusCode, 200, reason: bad.body);
      }
    });

    test('401 · 403 = 새 토큰으로 한 번만 다시 · 그래도 = unauthorized', () async {
      for (final int c in <int>[401, 403]) {
        final _Rig again = _Rig()
          ..reply = (int i) =>
              i == 0 ? http.Response('{}', c) : _answer(null, 7, _exp);
        final PairingIssueOutcome o = await again.issue();
        expect(o.result.ok, isTrue);
        expect(again.rpc.length, 2);
        expect(again.rpc[1].headers['authorization'], 'Bearer ${_access(2)}');
        // 같은 본문을 다시 보낸다(새 논스를 짓지 않는다).
        expect(again.rpc[1].body, again.rpc[0].body);
        expect(
          sha256.convert(utf8.encode(o.ticket!.payload.ticketNonce)).toString(),
          _bodyOf(again.rpc[1])[PairingRpcParams.ticketNonceHash],
        );

        final _Rig still = _Rig()..reply = (int i) => http.Response('{}', c);
        final PairingIssueOutcome s = await still.issue();
        expect(
          (s.result.failure, s.result.statusCode),
          (LeaseRpcFailure.unauthorized, c),
        );
        expect(still.rpc.length, 2);
        final _Rig rv = _Rig()..reply = (int i) => http.Response('{}', c);
        expect((await rv.revoke()).failure, LeaseRpcFailure.unauthorized);
        expect(rv.rpc.length, 2);
      }
      // 새 토큰을 받지 못하면 notSignedIn(두 번째 부름 0) — 첫 401 뒤에 Auth 가 막힌다.
      for (final bool issue in <bool>[true, false]) {
        late final _Rig gone;
        gone = _Rig()
          ..reply = (int i) {
            gone.authFails = true;
            return http.Response('{}', 401);
          };
        final LeaseRpcFailure? f = issue
            ? (await gone.issue()).result.failure
            : (await gone.revoke()).failure;
        expect(f, LeaseRpcFailure.notSignedIn);
        expect(gone.rpc.length, 1);
      }
    });

    test('5xx = server · 그 밖 HTTP = badResponse · 망 = network', () async {
      for (final int c in <int>[500, 502, 503]) {
        final _Rig rig = _Rig()..reply = (int i) => http.Response('{}', c);
        final PairingIssueOutcome o = await rig.issue();
        expect(
          (o.result.failure, o.result.statusCode, o.ticket),
          (LeaseRpcFailure.server, c, null),
        );
        expect((await rig.revoke()).failure, LeaseRpcFailure.server);
      }
      for (final int c in <int>[201, 204, 400, 404, 409]) {
        final _Rig rig = _Rig()..reply = (int i) => http.Response('{}', c);
        final PairingIssueOutcome o = await rig.issue();
        expect(
          (o.result.failure, o.result.statusCode),
          (LeaseRpcFailure.badResponse, c),
        );
        expect((await rig.revoke()).failure, LeaseRpcFailure.badResponse);
      }
      final _Rig down = _Rig()
        ..reply = (int i) => throw http.ClientException('down');
      final PairingIssueOutcome o = await down.issue();
      expect((o.result.failure, o.ticket), (LeaseRpcFailure.network, null));
      expect((await down.revoke()).failure, LeaseRpcFailure.network);
    });

    test('시간 초과 = network(상한 = timeout)', () async {
      final MemorySecretVault vault = MemorySecretVault(<String, String>{
        'supabase.project_url': _url,
        'supabase.publishable_key': _pub,
        'supabase.refresh_token': 'ref-${'R' * 12}',
      });
      final http.Client slow = MockClient((http.Request r) async {
        if (r.url.path.startsWith('/auth/')) {
          return http.Response(
            jsonEncode(<String, Object?>{
              'access_token': _access(1),
              'expires_in': 3600,
              'refresh_token': 'ref-x',
              'user': <String, Object?>{'id': 'uid-1'},
            }),
            200,
          );
        }
        await Future<void>.delayed(const Duration(seconds: 5));
        return _answer(null, 7, _exp);
      });
      final SupabasePairingRpc c = SupabasePairingRpc(
        slow,
        vault,
        SupabaseAuth(slow, vault, clock: _Clock(DateTime.utc(2026, 12, 8))),
        timeout: const Duration(milliseconds: 50),
      );
      final PairingIssueOutcome o = await c.issueTicket(
        deviceId: 'd',
        epoch: 7,
        ttlMinutes: 15,
      );
      expect((o.result.failure, o.ticket), (LeaseRpcFailure.network, null));
    });
  });

  group('⑤ 값이 새지 않는다', () {
    test('결과 · 티켓 · 바깥 꼴의 toString 에 논스 · 주소 · 키 · 토큰 0', () async {
      final _Rig rig = _Rig();
      final PairingIssueOutcome o = await rig.issue();
      final PairingTicket t = o.ticket!;
      final List<String> texts = <String>[
        o.toString(),
        o.result.toString(),
        t.toString(),
        t.payload.toString(),
        (await rig.revoke()).toString(),
        const PairingRpcResult.failed(
          LeaseRpcFailure.config,
          statusCode: 200,
          inputCode: 'SUPABASE_KEY_INVALID',
        ).toString(),
      ];
      for (final String s in texts) {
        for (final String secret in _secretsOf(t)) {
          expect(s, isNot(contains(secret)), reason: s);
        }
      }
      expect(t.toString(), 'PairingTicket(…)');
      expect(o.result.toString(), 'PairingRpcResult(OK · epoch 7)');
      expect(
        const PairingRpcResult.failed(
          LeaseRpcFailure.server,
          statusCode: 503,
        ).toString(),
        'PairingRpcResult(server · HTTP 503)',
      );
    });
  });
}
