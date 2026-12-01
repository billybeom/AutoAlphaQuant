// 🆕 R298(설계 13 §8 R298 · R272 Y8 · 01 §8 미결 247 · 288 ⓐⓑ) — 뷰어 세션 구현 시험: 가짜 GoTrue · 가짜 보관소 · 가짜 시계 ·
// 손으로 울리는 상한 예약. 실 프로젝트 호출 0.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:read_model_client/read_model_client.dart';
import 'package:test/test.dart';

import 'support/fake_gotrue.dart';

const Duration _second = Duration(seconds: 1);
const Duration _minute = Duration(minutes: 1);
const Duration _hour = Duration(hours: 1);

Matcher _fails(ViewerSessionFailureKind kind, [int? status]) => throwsA(
  isA<ViewerSessionFailure>()
      .having((ViewerSessionFailure f) => f.kind, 'kind', kind)
      .having((ViewerSessionFailure f) => f.statusCode, 'status', status),
);

String _jwt(Object? claims) {
  String part(Object? o) =>
      base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
  return '${part(<String, Object?>{'alg': 'HS256'})}.${part(claims)}.c2ln';
}

ViewerPairing? _pairing({
  String url = fakeProjectUrl,
  String key = fakePublicKey,
  String device = fakeDeviceId,
  String refresh = 'ref-SECRET-0',
}) => ViewerPairing.tryOf(
  projectUrl: url,
  publishableKey: key,
  deviceId: device,
  refreshToken: refresh,
);

void main() {
  late FakeGoTrue auth;
  late FakeVault vault;
  late DateTime now;
  late ViewerAuthSession session;

  ViewerAuthSession make([FakeVault? v, http.Client? client]) =>
      ViewerAuthSession(client ?? auth, v ?? vault, clock: () => now);

  void pass(Duration d) => now = now.add(d);

  setUp(() {
    auth = FakeGoTrue();
    vault = FakeVault(vaultText());
    now = DateTime.utc(2026, 12, 1, 9);
    session = make();
  });

  tearDown(() {
    expect(auth.maxInFlight, lessThan(2), reason: '새로고침은 동시에 하나만');
    expect(vault.maxWriting, lessThan(2), reason: '보관소 쓰기는 한 줄로');
  });

  group('페어링 한 벌(꼴)', () {
    test('맞는 꼴 — publishable 키 · 옛 anon JWT · 주소 끝 빗금', () {
      expect(_pairing(), isNotNull);
      expect(_pairing(url: '$fakeProjectUrl/'), isNotNull);
      expect(_pairing(key: _jwt(<String, Object?>{'role': 'anon'})), isNotNull);
    });

    final Map<String, ViewerPairing? Function()> wrong =
        <String, ViewerPairing? Function()>{
          'http': () =>
              _pairing(url: 'http://secretrefsecretref00.supabase.co'),
          '남의 호스트': () => _pairing(url: 'https://evil.example'),
          '남의 호스트(앞만 같음)': () =>
              _pairing(url: 'https://secretrefsecretref00.supabase.co.evil.io'),
          '사용자 정보': () =>
              _pairing(url: 'https://x@secretrefsecretref00.supabase.co'),
          '경로': () => _pairing(url: '$fakeProjectUrl/rest'),
          '질의': () => _pairing(url: '$fakeProjectUrl?x=1'),
          '포트': () => _pairing(url: '$fakeProjectUrl:8443'),
          '주소 대문자': () =>
              _pairing(url: 'https://SECRETREFSECRETREF00.supabase.co'),
          '짧은 ref': () => _pairing(url: 'https://abc.supabase.co'),
          '빈 주소': () => _pairing(url: ''),
          '주소 빈칸': () => _pairing(url: ' $fakeProjectUrl'),
          '주소 줄바꿈': () => _pairing(url: '$fakeProjectUrl\n'),
          '빈 키': () => _pairing(key: ''),
          '비밀 키': () => _pairing(key: 'sb_secret_abcdefgh1'),
          'service_role': () =>
              _pairing(key: _jwt(<String, Object?>{'role': 'service_role'})),
          '역할 없는 JWT': () => _pairing(key: _jwt(<String, Object?>{})),
          '역할이 글자가 아닌 JWT': () =>
              _pairing(key: _jwt(<String, Object?>{'role': 1})),
          '객체가 아닌 JWT': () => _pairing(key: _jwt(<Object?>['anon'])),
          '본문이 깨진 JWT': () => _pairing(key: 'eyJh.b.c'),
          'eyJ 로 시작하지 않는 JWT': () =>
              _pairing(key: 'x${_jwt(<String, Object?>{'role': 'anon'})}'),
          '두 토막 JWT': () => _pairing(
            key: _jwt(<String, Object?>{'role': 'anon'})
                .split('.')
                .take(2)
                .join('.'),
          ),
          'JWT 뒤 줄바꿈': () =>
              _pairing(key: '${_jwt(<String, Object?>{'role': 'anon'})}\nx'),
          '짧은 publishable': () => _pairing(key: 'sb_publishable_abc'),
          '키 빈칸': () => _pairing(key: '$fakePublicKey '),
          '빈 기기': () => _pairing(device: ''),
          '기기 빈칸': () => _pairing(device: 'a b'),
          '기기 한글': () => _pairing(device: '기기'),
          '빈 토큰': () => _pairing(refresh: ''),
          '토큰 줄바꿈': () => _pairing(refresh: 'a\nb'),
          '토큰 끝 줄바꿈': () => _pairing(refresh: 'a\n'),
        };
    wrong.forEach((String name, ViewerPairing? Function() f) {
      test('틀린 꼴 — $name = null', () => expect(f(), isNull));
    });

    test('🔴 주소 · publishable 키 꼴 = 운영 폰(data_sync)과 같은 글자', () {
      final String theirs = File(
        '../data_sync/lib/src/supabase/supabase_server_time.dart',
      ).readAsStringSync();
      final String ours = File('lib/src/supabase/viewer_auth_session.dart')
          .readAsStringSync();
      for (final String name in <String>['_projectUrl', '_publishable']) {
        final RegExp decl = RegExp(
          'final RegExp $name = RegExp\\(\\s*(r\'[^\']+\')',
        );
        final String? a = decl.firstMatch(theirs)?.group(1);
        expect(a, isNotNull, reason: name);
        expect(decl.firstMatch(ours)?.group(1), a, reason: name);
      }
    });
  });

  test(
    '기본 값 = 운영 폰 SupabaseAuth(상한 10초 · 만료 5분 앞) · 쉼 = 주기 읽기 15초 · 상한 < 호출기 상한',
    () {
      expect(session.timeout, const Duration(seconds: 10));
      expect(session.refreshMargin, const Duration(minutes: 5));
      expect(session.rest, const Duration(seconds: 15));
      final ViewerRest rest = ViewerRest(auth, session);
      expect(session.timeout, lessThan(rest.timeout));
      expect(session.rest, ViewerReadSource(rest).pollInterval);
    },
  );

  group('보관소에서 읽기', () {
    test('없음 = 셋 다 null · 망 0', () async {
      session = make(FakeVault());
      expect(await session.endpoint(), isNull);
      expect(await session.deviceId(), isNull);
      expect(await session.accessToken(), isNull);
      expect(await session.accessToken(forceRefresh: true), isNull);
      expect(auth.requests, isEmpty);
    });

    test('한 벌 — 주소(끝 빗금 없음) · 공개 키 · 기기 id · 망 0 · 한 번만 읽는다', () async {
      vault.value = vaultText(url: '$fakeProjectUrl/');
      final ViewerEndpoint ep = (await session.endpoint())!;
      expect(ep.base, Uri.parse(fakeProjectUrl));
      expect(ep.publishableKey, fakePublicKey);
      expect(await session.deviceId(), fakeDeviceId);
      expect(vault.reads, 1);
      expect(auth.requests, isEmpty);
    });

    final Map<String, String> broken = <String, String>{
      'JSON 아님': 'x',
      '빈 글자': '',
      '목록': '[]',
      '판 없음': vaultText(v: null),
      '다른 판': vaultText(v: 2),
      '판이 글자': vaultText(v: '1'),
      '주소 없음': vaultText(url: null),
      '키 없음': vaultText(key: null),
      '기기 없음': vaultText(device: null),
      '토큰 없음': vaultText(refresh: null),
      '주소가 수': vaultText(url: 1),
      '키가 수': vaultText(key: 1),
      '기기가 수': vaultText(device: 1),
      '토큰이 수': vaultText(refresh: 1),
      '남의 주소': vaultText(url: 'https://evil.example'),
      '비밀 키': vaultText(key: 'sb_secret_abcdefgh1'),
    };
    broken.forEach((String name, String text) {
      test('꼴이 아니면 페어링 전($name) — 쓰지도 지우지도 않는다 · 망 0', () async {
        vault.value = text;
        expect(await session.endpoint(), isNull);
        expect(await session.accessToken(), isNull);
        expect(await session.deviceId(), isNull);
        expect(vault.writes, 0);
        expect(vault.value, text);
        expect(auth.requests, isEmpty);
      });
    });

    for (final bool sync in <bool>[false, true]) {
      test(
        '읽지 못하면(${sync ? '곧바로' : '나중에'} 던짐) vault — «페어링 전»이 아니다 · 풀리면 다시 읽는다',
        () async {
          vault
            ..readThrows = true
            ..sync = sync;
          await expectLater(
            session.endpoint(),
            _fails(ViewerSessionFailureKind.vault),
          );
          await expectLater(
            session.deviceId(),
            _fails(ViewerSessionFailureKind.vault),
          );
          await expectLater(
            session.accessToken(),
            _fails(ViewerSessionFailureKind.vault),
          );
          vault.readThrows = false;
          expect(await session.deviceId(), fakeDeviceId);
        },
      );
    }

    test('없음은 기억하지 않는다 — 뒤에 보관되면 읽는다', () async {
      final String text = vault.value!;
      vault.value = null;
      expect(await session.deviceId(), isNull);
      vault.value = text;
      expect(await session.deviceId(), fakeDeviceId);
    });

    test('겹쳐 불러도 읽기는 하나', () async {
      vault.readGate = Completer<void>();
      final Future<List<Object?>> all = Future.wait(<Future<Object?>>[
        session.endpoint(),
        session.deviceId(),
        session.accessToken(),
        session.deviceId(),
      ]);
      await settle();
      expect(vault.reads, 1);
      vault.readGate!.complete();
      expect((await all)[1], fakeDeviceId);
      expect(vault.reads, 1);
    });

    test('🔴 읽기가 끝나지 않으면 상한 뒤 vault — 다음 부름은 새로 읽는다', () async {
      final HandTimers timers = HandTimers(session.timeout);
      await timers.run(() async {
        vault.readGate = Completer<void>();
        final Future<void> a = expectLater(
          session.endpoint(),
          _fails(ViewerSessionFailureKind.vault),
        );
        final Future<void> b = expectLater(
          session.accessToken(),
          throwsA(isA<ViewerSessionFailure>()),
        );
        await settle();
        await timers.fireAll();
        await (a, b).wait;
        vault.readGate = null;
        expect(await session.deviceId(), fakeDeviceId);
      });
    });
  });

  group('새로고침', () {
    test('요청 꼴 — 창구 · 머리 · 본문 · 접근 토큰 머리 0 · 다른 곳으로 따라가지 않음', () async {
      expect(await session.accessToken(), 'acc-SECRET-1');
      final http.Request r = auth.requests.single;
      expect(r.method, 'POST');
      expect(
        '${r.url}',
        '$fakeProjectUrl/auth/v1/token?grant_type=refresh_token',
      );
      expect(r.headers, <String, String>{
        'apikey': fakePublicKey,
        'content-type': 'application/json',
      });
      expect(jsonDecode(utf8.decode(r.bodyBytes)), <String, Object?>{
        'refresh_token': 'ref-SECRET-0',
      });
      expect(r.followRedirects, isFalse);
      expect(r, isA<http.Abortable>());
    });

    test('받은 토큰은 다시 쓴다(망 0) · 회전한 한 벌을 보관한다', () async {
      expect(await session.accessToken(), 'acc-SECRET-1');
      await settle();
      expect(await session.accessToken(), 'acc-SECRET-1');
      await settle();
      expect(auth.requests, hasLength(1));
      expect(vault.value, vaultText(refresh: 'ref-SECRET-1'));
      expect(vault.writes, 1);
    });

    test('🔴 보관을 기다리지 않는다 — 멎은 보관소가 토큰을 막지 않는다', () async {
      vault.writeGate = Completer<void>();
      expect(await session.accessToken(), 'acc-SECRET-1');
      await settle();
      expect(vault.writing, 1);
      vault.writeGate!.complete();
      await settle();
      expect(vault.refresh, 'ref-SECRET-1');
    });

    test('🔴 동시에 하나만 — 스무 부름이 한 요청의 결과를 함께 받는다', () async {
      auth.gate = Completer<void>();
      final List<Future<String?>> all = <Future<String?>>[
        for (int i = 0; i < 20; i++) session.accessToken(forceRefresh: i.isOdd),
      ];
      await settle();
      expect(auth.requests, hasLength(1));
      auth.gate!.complete();
      expect(await Future.wait(all), everyElement('acc-SECRET-1'));
      expect(auth.requests, hasLength(1));
    });

    test('🔴 실패도 함께 받는다 — 요청은 하나', () async {
      auth.gate = Completer<void>();
      auth.dropNext = true;
      final List<Future<void>> all = <Future<void>>[
        for (int i = 0; i < 5; i++)
          expectLater(
            session.accessToken(),
            _fails(ViewerSessionFailureKind.network),
          ),
      ];
      await settle();
      auth.gate!.complete();
      await Future.wait(all);
      expect(auth.requests, hasLength(1));
    });

    test('🔴 끝난 새로고침 뒤의 부름은 새로 시작한다(앞 결과에 묶이지 않는다)', () async {
      expect(await session.accessToken(), 'acc-SECRET-1');
      await settle();
      pass(_hour);
      expect(await session.accessToken(), 'acc-SECRET-2');
      expect(auth.requests, hasLength(2));
      await settle();
      expect(auth.asked, <String>['ref-SECRET-0', 'ref-SECRET-1']);
      expect(vault.refresh, auth.current);
    });

    test('회전이 꺼진 서버(같은 새로고침 토큰)에서도 이어진다', () async {
      auth.hook = (_) => auth.grant();
      expect(await session.accessToken(), 'acc-SECRET-1');
      pass(_hour);
      expect(await session.accessToken(), 'acc-SECRET-2');
      await settle();
      expect(vault.writes, 0);
    });

    final Map<String, Object?> bad = <String, Object?>{
      '객체 아님': <Object?>[],
      '빈 객체': <String, Object?>{},
      for (final String k in <String>[
        'access_token',
        'refresh_token',
        'expires_in',
      ]) ...<String, Object?>{
        '$k 없음': _grant()..remove(k),
        '$k null': _grant()..[k] = null,
        '$k 참거짓': _grant()..[k] = true,
      },
      '접근 토큰 빈 글자': _grant()..['access_token'] = '',
      '접근 토큰 줄바꿈': _grant()..['access_token'] = 'a\r\nx: y',
      '접근 토큰 끝 줄바꿈': _grant()..['access_token'] = 'a\n',
      '접근 토큰 한글': _grant()..['access_token'] = '토큰',
      '새로고침 토큰 빈 글자': _grant()..['refresh_token'] = '',
      '새로고침 토큰 빈칸': _grant()..['refresh_token'] = 'a b',
      '수명 0': _grant()..['expires_in'] = 0,
      '수명 음수': _grant()..['expires_in'] = -1,
      '수명 글자': _grant()..['expires_in'] = '3600',
      '수명 소수': _grant()..['expires_in'] = 3600.5,
    };
    bad.forEach((String name, Object? body) {
      test('200 인데 꼴이 아니면 badResponse($name) — 보관한 것을 바꾸지 않는다', () async {
        auth.hook = (_) => FakeGoTrue.json(body);
        await expectLater(
          session.accessToken(),
          _fails(ViewerSessionFailureKind.badResponse, 200),
        );
        expect(vault.writes, 0);
        auth.hook = null;
        pass(session.rest);
        expect(await session.accessToken(), 'acc-SECRET-1');
      });
    });

    for (final List<int> bytes in <List<int>>[
      utf8.encode('<html>로그인</html>'),
      <int>[0xff, 0xfe],
      <int>[],
    ]) {
      test(
        '200 인데 JSON 이 아니면(와이파이 로그인 쪽 등 ${bytes.length}바이트) badResponse',
        () async {
          auth.hook = (_) => http.Response.bytes(bytes, 200);
          await expectLater(
            session.accessToken(),
            _fails(ViewerSessionFailureKind.badResponse, 200),
          );
        },
      );
    }

    test('한글이 든 응답도 UTF-8 로 푼다(charset 없는 머리)', () async {
      auth.hook = (_) => http.Response.bytes(
        utf8.encode(jsonEncode(_grant()..['note'] = '한글')),
        200,
      );
      expect(await session.accessToken(), 'acc-ok');
    });

    for (final Map<String, String> headers in <Map<String, String>>[
      <String, String>{'content-type': 'application/json'},
      <String, String>{}, // 머리가 없으면 `Response.body` 는 latin1 로 푼다.
    ]) {
      test(
        '🔴 UTF-8 이 아닌 바이트가 섞인 응답 = badResponse · 15초 쉰다(머리 ${headers.length})',
        () async {
          auth.hook = (_) => http.Response.bytes(
            <int>[
              ...utf8.encode(
                '{"access_token":"acc-ok","refresh_token":"ref-ok","expires_in":3600,"note":"',
              ),
              0xff,
              ...utf8.encode('"}'),
            ],
            200,
            headers: headers,
          );
          for (int i = 0; i < 3; i++) {
            await expectLater(
              session.accessToken(),
              _fails(ViewerSessionFailureKind.badResponse, 200),
            );
          }
          expect(auth.requests, hasLength(1));
          pass(session.rest);
          auth.hook = null;
          expect(await session.accessToken(), 'acc-SECRET-1');
        },
      );
    }

    test('아주 큰 수명은 1주로 본다(시각 넘침 0)', () async {
      auth.lifetime = 0x7fffffffffffffff;
      expect(await session.accessToken(), 'acc-SECRET-1');
      pass(const Duration(days: 7) - _second);
      expect(await session.accessToken(), 'acc-SECRET-1');
      await settle();
      pass(const Duration(days: 8));
      expect(await session.accessToken(), isNot('acc-SECRET-1'));
    });
  });

  group('만료 전에 스스로', () {
    setUp(() => session.accessToken());

    test('🔴 5분 앞까지는 쓰고 · 5분 앞부터 뒤에서 새로 받는다(부르는 쪽은 기다리지 않는다)', () async {
      pass(_minute * 55 - _second);
      expect(await session.accessToken(), 'acc-SECRET-1');
      await settle();
      expect(auth.requests, hasLength(1));
      pass(_second);
      auth.gate = Completer<void>();
      // 인증 서버가 답하지 않아도 지금 토큰을 곧바로 준다 · 요청은 하나.
      expect(await session.accessToken(), 'acc-SECRET-1');
      await settle();
      expect(await session.accessToken(), 'acc-SECRET-1');
      await settle();
      expect(auth.requests, hasLength(2));
      auth.gate!.complete();
      await settle();
      expect(await session.accessToken(), 'acc-SECRET-2');
      expect(vault.refresh, 'ref-SECRET-2');
      await settle();
      expect(auth.requests, hasLength(2));
    });

    test('🔴 새로고침이 이어지면 401 없이 세션이 이어진다(하루 · 15초마다)', () async {
      for (int i = 0; i < 24 * 240; i++) {
        pass(session.rest);
        expect(await session.accessToken(), isNotNull);
        if (i % 20 == 0) await settle();
      }
      expect(auth.reuses, 0);
      expect(auth.requests.length, inInclusiveRange(25, 27));
      expect(vault.refresh, auth.current);
    });

    test('만료 = 청한 때부터 — 응답이 늦게 와도 만료를 늦춰 잡지 않는다', () async {
      pass(_hour);
      auth.gate = Completer<void>();
      final Future<String?> f = session.accessToken();
      await settle();
      pass(_minute); // 응답이 1분 걸렸다.
      auth.gate!.complete();
      expect(await f, 'acc-SECRET-2');
      auth.gate = null;
      pass(_minute * 59);
      auth.hook = (_) => throw http.ClientException('망');
      await expectLater(
        session.accessToken(),
        _fails(ViewerSessionFailureKind.network),
      );
    });

    for (final (int, int) c in <(int, int)>[
      (120, 60),
      (400, 200),
      (600, 300),
      (601, 301),
      (900, 600),
    ]) {
      test('수명 ${c.$1}초 — ${c.$2}초부터 새로 받는다(짧은 수명에도 부를 때마다가 아니다)', () async {
        auth.lifetime = c.$1;
        pass(_hour);
        expect(await session.accessToken(), 'acc-SECRET-2');
        pass(Duration(seconds: c.$2) - const Duration(milliseconds: 1));
        expect(await session.accessToken(), 'acc-SECRET-2');
        await settle();
        expect(auth.requests, hasLength(2));
        pass(const Duration(milliseconds: 1));
        expect(await session.accessToken(), 'acc-SECRET-2');
        await settle();
        expect(await session.accessToken(), 'acc-SECRET-3');
      });
    }

    test('🔴 만료 앞 새로고침이 실패해도 살아 있는 동안 지금 토큰 · 만료되면 실패', () async {
      auth.hook = (_) => throw http.ClientException('망');
      pass(_minute * 56);
      expect(await session.accessToken(), 'acc-SECRET-1');
      await settle();
      expect(auth.requests, hasLength(2));
      pass(_minute * 4 - _second);
      expect(await session.accessToken(), 'acc-SECRET-1');
      await settle();
      pass(_second);
      await expectLater(
        session.accessToken(),
        _fails(ViewerSessionFailureKind.network),
      );
      auth.hook = null;
      expect(await session.accessToken(), isNot('acc-SECRET-1'));
    });

    test('🔴 시계가 뒤로 돌아가면 — 지금 토큰을 주고 뒤에서 새로 받는다(멎지 않는다)', () async {
      pass(-const Duration(days: 30));
      expect(await session.accessToken(), 'acc-SECRET-1');
      await settle();
      expect(await session.accessToken(), 'acc-SECRET-2');
      pass(_hour);
      expect(await session.accessToken(), 'acc-SECRET-3');
    });
  });

  group('401 뒤 새로 받기(forceRefresh)', () {
    setUp(() => session.accessToken());

    test('새로 받는다 — 오래 쓴 토큰의 401', () async {
      pass(_minute * 20);
      expect(await session.accessToken(forceRefresh: true), 'acc-SECRET-2');
      expect(auth.requests, hasLength(2));
    });

    test('🔴 늦게 닿은 401 — 방금 새로 받았으면 그 토큰(새로고침 0)', () async {
      pass(_minute * 20);
      // 창구 여섯이 같은 토큰으로 401 을 받고 차례로 청한다.
      final List<String?> got = <String?>[];
      for (int i = 0; i < 6; i++) {
        got.add(await session.accessToken(forceRefresh: true));
        pass(_second);
      }
      expect(got, everyElement('acc-SECRET-2'));
      expect(auth.requests, hasLength(2));
    });

    test('🔴 한꺼번에 온 401 스무 개 = 새로고침 하나', () async {
      pass(_minute * 20);
      auth.gate = Completer<void>();
      final Future<List<String?>> all = Future.wait(<Future<String?>>[
        for (int i = 0; i < 20; i++) session.accessToken(forceRefresh: true),
      ]);
      await settle();
      auth.gate!.complete();
      expect(await all, everyElement('acc-SECRET-2'));
      expect(auth.requests, hasLength(2));
    });

    test('만료 앞 새로고침이 떠 있으면 그것을 함께 받는다', () async {
      pass(_minute * 56);
      auth.gate = Completer<void>();
      expect(await session.accessToken(), 'acc-SECRET-1');
      await settle();
      final Future<String?> f = session.accessToken(forceRefresh: true);
      await settle();
      auth.gate!.complete();
      expect(await f, 'acc-SECRET-2');
      expect(auth.requests, hasLength(2));
    });

    test(
      '🔴 새로 받아도 401 이 이어지면 쉰다 — 15초 · 30 · 60 · 120 · 240 · 5분 · 5분',
      () async {
        pass(_minute * 20);
        final List<int> at = <int>[];
        for (int s = 0; s < 1500; s++) {
          final int before = auth.requests.length;
          final String? t = await session.accessToken(forceRefresh: true);
          expect(t, 'acc-SECRET-${auth.issued}', reason: '쉬는 동안 = 지금 토큰');
          if (auth.requests.length > before) at.add(s);
          pass(_second);
        }
        final List<int> gaps = <int>[
          for (int i = 1; i < at.length; i++) at[i] - at[i - 1],
        ];
        expect(gaps, <int>[15, 30, 60, 120, 240, 300, 300, 300]);
        expect(auth.reuses, 0);
      },
    );

    test('쉬는 간격은 **받은** 때부터 — 응답이 늦게 와도 짧아지지 않는다', () async {
      pass(_minute * 20);
      auth.gate = Completer<void>();
      final Future<String?> f = session.accessToken(forceRefresh: true);
      await settle();
      pass(_second * 9); // 응답이 9초 걸렸다.
      auth.gate!.complete();
      expect(await f, 'acc-SECRET-2');
      auth.gate = null;
      pass(_second * 14);
      expect(await session.accessToken(forceRefresh: true), 'acc-SECRET-2');
      expect(auth.requests, hasLength(2));
    });

    test('쉬는 간격 — 한참 만의 401 은 처음 값부터', () async {
      pass(_minute * 20);
      Future<int> force() async {
        final int before = auth.requests.length;
        await session.accessToken(forceRefresh: true);
        return auth.requests.length - before;
      }

      expect(await force(), 1);
      pass(_second * 15);
      expect(await force(), 1); // 쉬자마자 또 → 다음은 30초.
      pass(_second * 29);
      expect(await force(), 0);
      pass(_second * 31); // 마지막에서 60초 = 두 배가 지났다.
      expect(await force(), 1);
      pass(_second * 14);
      expect(await force(), 0);
      pass(_second);
      expect(await force(), 1);
    });

    test('쉬는 간격은 새로 받았을 때만 는다 — 망이 끊긴 동안의 시도는 세지 않는다', () async {
      pass(_second * 15);
      auth.hook = (_) => throw http.ClientException('망');
      for (int i = 0; i < 5; i++) {
        expect(await session.accessToken(forceRefresh: true), 'acc-SECRET-1');
      }
      expect(auth.requests, hasLength(6), reason: '망은 쉬지 않는다');
      auth.hook = null;
      expect(await session.accessToken(forceRefresh: true), 'acc-SECRET-2');
      pass(_second * 15);
      expect(await session.accessToken(forceRefresh: true), 'acc-SECRET-2');
      pass(_second * 15);
      expect(await session.accessToken(forceRefresh: true), 'acc-SECRET-3');
    });

    test('🔴 쉬는 간격은 401 없이 새로 받으면 처음 값(옛 소동이 새 401 을 5분 막지 않는다)', () async {
      pass(_minute * 20);
      for (final int s in <int>[0, 15, 30, 60, 120, 240, 300]) {
        pass(_second * s);
        await session.accessToken(forceRefresh: true);
      }
      expect(auth.requests, hasLength(1 + 7));
      pass(_minute * 55);
      await session.accessToken(); // 만료 앞 — 스스로.
      await settle();
      expect(auth.requests, hasLength(1 + 7 + 1));
      pass(_second * 14);
      await session.accessToken(forceRefresh: true);
      expect(auth.requests, hasLength(1 + 7 + 1));
      pass(_second);
      await session.accessToken(forceRefresh: true);
      expect(auth.requests, hasLength(1 + 7 + 2));
    });

    test('쉬는 간격 — 함께 기다린 부름이 늘리거나 되돌리지 않는다', () async {
      pass(_minute * 20);
      await session.accessToken(forceRefresh: true);
      pass(_second * 15);
      await Future.wait(<Future<String?>>[
        for (int i = 0; i < 4; i++) session.accessToken(forceRefresh: true),
      ]);
      expect(auth.requests, hasLength(3));
      pass(_second * 29);
      await session.accessToken(forceRefresh: true);
      expect(auth.requests, hasLength(3));
      pass(_second);
      await session.accessToken(forceRefresh: true);
      expect(auth.requests, hasLength(4));
    });

    test('🔴 인증 서버가 멎어도 상한 뒤 살아 있는 토큰(401 뒤 — network 가 아니다)', () async {
      final HandTimers timers = HandTimers(session.timeout);
      await timers.run(() async {
        pass(_minute * 20);
        auth.gate = Completer<void>();
        String? got;
        final Future<void> f = session
            .accessToken(forceRefresh: true)
            .then((String? t) => got = t);
        await settle();
        expect(got, isNull);
        await timers.fireAll();
        await f;
        expect(got, 'acc-SECRET-1');
        expect(auth.aborted, 1);
      });
    });

    test('만료되어 새로 받은 것은 쉬는 간격을 늘리지 않는다', () async {
      pass(_minute * 20);
      auth.lifetime = 20;
      expect(await session.accessToken(forceRefresh: true), 'acc-SECRET-2');
      pass(_second * 20);
      auth.lifetime = 3600;
      expect(await session.accessToken(), 'acc-SECRET-3'); // 만료.
      pass(_second * 15);
      expect(await session.accessToken(forceRefresh: true), 'acc-SECRET-4');
    });

    test('🔴 쉬는 동안에도 만료된 토큰은 새로 받는다', () async {
      auth.lifetime = 10;
      pass(_minute * 20);
      expect(await session.accessToken(forceRefresh: true), 'acc-SECRET-2');
      pass(_second * 10);
      expect(await session.accessToken(forceRefresh: true), 'acc-SECRET-3');
    });

    test('🔴 시계가 뒤로 돌아가도 쉬는 간격에 갇히지 않는다', () async {
      pass(_minute * 20);
      expect(await session.accessToken(forceRefresh: true), 'acc-SECRET-2');
      pass(-const Duration(days: 1));
      expect(await session.accessToken(forceRefresh: true), 'acc-SECRET-3');
    });

    test('🔴 새로 받지 못하면(망) 살아 있는 토큰 · 만료됐으면 실패', () async {
      pass(_minute * 20);
      auth.hook = (_) => throw http.ClientException('망');
      expect(await session.accessToken(forceRefresh: true), 'acc-SECRET-1');
      pass(_hour);
      await expectLater(
        session.accessToken(forceRefresh: true),
        _fails(ViewerSessionFailureKind.network),
      );
    });

    test('새로고침이 오래 걸려 그 사이 만료됐으면 옛 토큰을 주지 않는다', () async {
      pass(_minute * 59);
      auth.gate = Completer<void>();
      auth.dropNext = true;
      final Future<void> f = expectLater(
        session.accessToken(forceRefresh: true),
        _fails(ViewerSessionFailureKind.network),
      );
      await settle();
      pass(_minute);
      auth.gate!.complete();
      await f;
    });
  });

  group('인증 서버가 답했는데 주지 않음', () {
    final Map<String, (int, http.Response Function())>
    refusals = <String, (int, http.Response Function())>{
      '과속 429': (429, () => FakeGoTrue.error('over_request_rate_limit', 429)),
      '500': (500, () => http.Response('', 500)),
      '503 HTML': (503, () => http.Response('<html>', 503)),
      '400 HTML(와이파이 로그인 쪽)': (400, () => http.Response('<html>', 400)),
      '400 모르는 코드': (400, () => FakeGoTrue.error('validation_failed')),
      '400 목록': (400, () => FakeGoTrue.json(<Object?>[], 400)),
      '🔴 400 글자만(문장으로 짓지 않는다)': (
        400,
        () => FakeGoTrue.json(<String, Object?>{
          'code': 400,
          'msg': 'Invalid Refresh Token: refresh_token_not_found',
          'error_description': 'session_expired',
        }, 400),
      ),
      '🔴 401 관문(공개 키)': (
        401,
        () => FakeGoTrue.json(<String, Object?>{
          'message': 'Invalid API key',
        }, 401),
      ),
      '🔴 기한이 있는 정지(user_banned)': (400, () => FakeGoTrue.error('user_banned')),
      '🔴 401 남의 관문이 지은 error 글자': (
        401,
        () =>
            FakeGoTrue.json(<String, Object?>{'error': 'session_expired'}, 401),
      ),
      '400 error_code 가 invalid_grant': (
        400,
        () => FakeGoTrue.error('invalid_grant'),
      ),
      '403 빈 본문': (403, () => http.Response('', 403)),
      '404': (
        404,
        () => FakeGoTrue.json(<String, Object?>{'message': 'no Route'}, 404),
      ),
      '302': (302, () => http.Response('', 302)),
      '204': (204, () => http.Response('', 204)),
      '201 성공 꼴': (201, () => FakeGoTrue.json(_grant(), 201)),
      '🔴 302 에 실린 끝남 글자': (
        302,
        () => FakeGoTrue.error('session_not_found', 302),
      ),
      '🔴 5xx 에 실린 끝남 글자(관문이 지은 본문)': (
        502,
        () => FakeGoTrue.error('session_not_found', 502),
      ),
    };
    refusals.forEach((String name, (int, http.Response Function()) c) {
      test('$name = server · 다시 페어링이 아니다 · 15초 쉬고 다시', () async {
        auth.hook = (_) => c.$2();
        await expectLater(
          session.accessToken(),
          _fails(ViewerSessionFailureKind.server, c.$1),
        );
        auth.hook = null;
        // 쉬는 동안 = 같은 실패 · 망 0.
        pass(session.rest - _second);
        await expectLater(
          session.accessToken(),
          _fails(ViewerSessionFailureKind.server, c.$1),
        );
        await expectLater(
          session.accessToken(forceRefresh: true),
          _fails(ViewerSessionFailureKind.server, c.$1),
        );
        expect(auth.requests, hasLength(1));
        expect(vault.writes, 0);
        pass(_second);
        expect(await session.accessToken(), 'acc-SECRET-1');
      });
    });

    test('쉬는 동안 살아 있는 토큰은 준다 — 만료 앞 · 401 뒤 모두 · 망 0', () async {
      await session.accessToken();
      pass(_minute * 56);
      auth.hook = (_) => http.Response('', 503);
      expect(await session.accessToken(), 'acc-SECRET-1');
      await settle();
      expect(auth.requests, hasLength(2));
      pass(_second * 14);
      expect(await session.accessToken(), 'acc-SECRET-1');
      expect(await session.accessToken(forceRefresh: true), 'acc-SECRET-1');
      await settle();
      expect(auth.requests, hasLength(2));
      pass(_second);
      expect(await session.accessToken(), 'acc-SECRET-1');
      await settle();
      expect(auth.requests, hasLength(3));
    });

    test('성공하면 앞 거절을 잊는다(시계가 거절 시각 가까이로 돌아가도)', () async {
      auth.hook = (_) => http.Response('', 503);
      await expectLater(
        session.accessToken(),
        _fails(ViewerSessionFailureKind.server, 503),
      );
      auth.hook = null;
      pass(session.rest);
      expect(await session.accessToken(), 'acc-SECRET-1');
      pass(_second - session.rest); // 거절 1초 뒤로.
      expect(await session.accessToken(forceRefresh: true), 'acc-SECRET-2');
    });

    test('🔴 시계가 뒤로 돌아가도 쉬는 간격에 갇히지 않는다', () async {
      auth.hook = (_) => http.Response('', 503);
      await expectLater(
        session.accessToken(),
        _fails(ViewerSessionFailureKind.server, 503),
      );
      auth.hook = null;
      pass(-const Duration(days: 1));
      expect(await session.accessToken(), 'acc-SECRET-1');
    });

    test('🔴 망이 끊긴 것은 쉬지 않는다 — 돌아오면 곧바로', () async {
      auth.hook = (_) => throw const SocketException('망');
      for (int i = 0; i < 3; i++) {
        await expectLater(
          session.accessToken(),
          _fails(ViewerSessionFailureKind.network),
        );
      }
      expect(auth.requests, hasLength(3));
      auth.hook = null;
      expect(await session.accessToken(), 'acc-SECRET-1');
    });

    test('호출이 Error 를 던져도 network(주소가 실린 글자를 버린다)', () async {
      auth.hook = (http.Request r) => throw ArgumentError('${r.url}');
      await expectLater(
        session.accessToken(),
        _fails(ViewerSessionFailureKind.network),
      );
    });
  });

  group('세션이 끝남', () {
    final Map<String, http.Response Function()> ended =
        <String, http.Response Function()>{
          for (final String code in <String>[
            'refresh_token_not_found',
            'refresh_token_already_used',
            'session_not_found',
            'session_expired',
            'user_not_found',
          ]) ...<String, http.Response Function()>{
            '$code · error_code': () => FakeGoTrue.error(code),
            '$code · code(새 판)': () => FakeGoTrue.json(<String, Object?>{
              'code': code,
              'message': '거절',
            }, 400),
          },
          '옛 판 invalid_grant': () => FakeGoTrue.json(<String, Object?>{
            'error': 'invalid_grant',
            'error_description': 'Invalid Refresh Token',
          }, 400),
          '상태가 달라도(401)': () => FakeGoTrue.error('session_not_found', 401),
          '상태가 달라도(403)': () => FakeGoTrue.error('session_expired', 403),
          '상태가 달라도(404)': () => FakeGoTrue.error('user_not_found', 404),
        };
    ended.forEach((String name, http.Response Function() res) {
      test('$name = null · 다시 묻지 않는다 · 🔴 보관한 것을 지우지 않는다', () async {
        final String before = vault.value!;
        auth.hook = (_) => res();
        expect(await session.accessToken(), isNull);
        auth.hook = null;
        pass(_hour);
        expect(await session.accessToken(), isNull);
        expect(await session.accessToken(forceRefresh: true), isNull);
        expect(auth.requests, hasLength(1));
        expect(vault.writes, 0);
        expect(vault.value, before);
        // 주소 · 기기는 그대로 읽힌다.
        expect(await session.endpoint(), isNotNull);
        expect(await session.deviceId(), fakeDeviceId);
      });
    });

    test('끝난 것을 만료 앞에 알았으면 — 살아 있는 동안 지금 토큰 · 401 뒤 · 만료 뒤 = null', () async {
      await session.accessToken();
      await settle();
      pass(_minute * 56);
      auth.dead = true;
      expect(await session.accessToken(), 'acc-SECRET-1');
      await settle();
      pass(session.rest);
      expect(await session.accessToken(), 'acc-SECRET-1');
      await settle();
      expect(auth.requests, hasLength(2));
      expect(await session.accessToken(forceRefresh: true), isNull);
      pass(_minute * 4);
      expect(await session.accessToken(), isNull);
      expect(auth.requests, hasLength(2));
    });

    test('401 뒤 새로고침에서 알았으면 곧바로 null', () async {
      await session.accessToken();
      pass(_minute * 20);
      auth.dead = true;
      expect(await session.accessToken(forceRefresh: true), isNull);
    });

    test('함께 기다리던 부름도 null', () async {
      auth.dead = true;
      auth.gate = Completer<void>();
      final Future<List<String?>> all = Future.wait(<Future<String?>>[
        for (int i = 0; i < 4; i++) session.accessToken(),
      ]);
      await settle();
      auth.gate!.complete();
      expect(await all, everyElement(isNull));
    });
  });

  group('회전 보관', () {
    test('🔴 못 써도 새 토큰은 쓴다 — 다음 부름이 다시 쓴다', () async {
      vault.writeThrows = true;
      expect(await session.accessToken(), 'acc-SECRET-1');
      await settle();
      expect(vault.refresh, 'ref-SECRET-0');
      vault.writeThrows = false;
      expect(await session.accessToken(), 'acc-SECRET-1');
      await settle();
      expect(vault.refresh, 'ref-SECRET-1');
      expect(auth.requests, hasLength(1));
      await session.accessToken();
      await settle();
      expect(vault.written, hasLength(1), reason: '쓴 것은 다시 쓰지 않는다');
    });

    test('곧바로 던지는 보관소도 같다', () async {
      vault
        ..writeThrows = true
        ..sync = true;
      expect(await session.accessToken(), 'acc-SECRET-1');
      await settle();
      vault.writeThrows = false;
      expect(await session.accessToken(), 'acc-SECRET-1');
      await settle();
      expect(vault.refresh, 'ref-SECRET-1');
    });

    test('🔴 못 쓴 동안은 보관한 토큰(부모)으로 묻는다 — 서버가 더 회전하지 않는다', () async {
      vault.writeThrows = true;
      for (int i = 1; i <= 5; i++) {
        expect(await session.accessToken(), 'acc-SECRET-$i');
        await settle();
        pass(_hour);
      }
      expect(auth.asked, List<String>.filled(5, 'ref-SECRET-0'));
      expect(auth.chain, <String>['ref-SECRET-0', 'ref-SECRET-1']);
      expect(auth.reuses, 0);
      vault.writeThrows = false;
      expect(await session.accessToken(), 'acc-SECRET-6');
      await settle();
      expect(vault.refresh, 'ref-SECRET-1');
      pass(_hour);
      expect(await session.accessToken(), 'acc-SECRET-7');
      expect(auth.asked.last, 'ref-SECRET-1', reason: '쓴 뒤에는 새 토큰으로');
    });

    test('🔴 쓰는 중에도 보관한 토큰으로 묻는다(끝나야 새 토큰으로)', () async {
      vault.writeGate = Completer<void>();
      expect(await session.accessToken(), 'acc-SECRET-1');
      pass(_hour);
      expect(await session.accessToken(), 'acc-SECRET-2');
      pass(_hour);
      expect(await session.accessToken(), 'acc-SECRET-3');
      await settle();
      expect(auth.asked, List<String>.filled(3, 'ref-SECRET-0'));
      expect(vault.writes, 1, reason: '쓰는 중이면 겹쳐 쓰지 않는다');
      vault.writeGate!.complete();
      await settle();
      expect(vault.refresh, 'ref-SECRET-1');
      pass(_hour);
      expect(await session.accessToken(), 'acc-SECRET-4');
      await settle();
      expect(auth.asked.last, 'ref-SECRET-1');
      expect(vault.refresh, 'ref-SECRET-2');
      expect(vault.writes, 2);
    });

    test('🔴 쓰고 나서 오류를 낸 보관소 — 못 쓴 것으로 치고 부모로 묻는다(끊기지 않는다)', () async {
      vault
        ..writeThrows = true
        ..landsAnyway = true;
      for (int i = 1; i <= 4; i++) {
        expect(await session.accessToken(), 'acc-SECRET-$i');
        await settle();
        pass(_hour);
      }
      expect(auth.reuses, 0);
      expect(vault.refresh, auth.current);
      session = make();
      expect(await session.accessToken(), 'acc-SECRET-5');
      expect(auth.reuses, 0);
    });

    test('🔴 보관소가 내내 못 쓰다 앱이 죽어도 다시 켜면 이어진다(두 세대 뒤지지 않는다)', () async {
      vault.writeThrows = true;
      for (int i = 1; i <= 3; i++) {
        await session.accessToken();
        pass(_minute * 20);
        await session.accessToken(forceRefresh: true);
        await settle();
        pass(_hour);
      }
      expect(vault.refresh, 'ref-SECRET-0');
      vault.writeThrows = false;
      session = make();
      expect(await session.accessToken(), isNotNull);
      await settle();
      expect(auth.reuses, 0);
      expect(vault.refresh, auth.current);
    });

    test('🔴 응답을 잃어도(회전은 됐다) 같은 토큰으로 이어진다', () async {
      auth.dropNext = true;
      await expectLater(
        session.accessToken(),
        _fails(ViewerSessionFailureKind.network),
      );
      expect(auth.chain, hasLength(2));
      expect(await session.accessToken(), 'acc-SECRET-2');
      await settle();
      expect(vault.refresh, auth.current);
      expect(auth.reuses, 0);
    });

    test('🔴 답을 못 받은 토큰은 답을 받을 때까지 그 토큰으로만 — 끊은 요청이 늦게 닿아도 끊기지 않는다', () async {
      final HandTimers timers = HandTimers(session.timeout);
      await timers.run(() async {
        vault.writeThrows = true;
        expect(await session.accessToken(), 'acc-SECRET-1'); // T0 → T1 · 못 씀.
        await settle();
        pass(_hour);
        // 다음 부름이 T1 을 쓰기 시작하고(이번엔 된다) T0(부모)으로 묻는데 그 요청이 망에서 멎는다.
        vault.writeThrows = false;
        auth.arrive = Completer<bool>();
        final Completer<bool> stuck = auth.arrive!;
        final Future<void> f = expectLater(
          session.accessToken(),
          _fails(ViewerSessionFailureKind.network),
        );
        await settle();
        expect(vault.refresh, 'ref-SECRET-1');
        await timers.fireAll();
        await f;
        expect(auth.aborted, 1);
        // 망이 돌아와 새 요청이 먼저 닿는다.
        auth.arrive = null;
        expect(await session.accessToken(), isNotNull);
        await settle();
        // 끊은 요청(T0)이 이제 닿는다.
        stuck.complete(true);
        await settle();
        expect(auth.lateArrivals, 1);
        expect(auth.reuses, 0);
        expect(auth.asked, List<String>.filled(3, 'ref-SECRET-0'));
        pass(_hour);
        expect(await session.accessToken(), isNotNull);
        expect(auth.asked.last, 'ref-SECRET-1', reason: '답을 받은 뒤에는 새 토큰으로');
        expect(auth.reuses, 0);
      });
    });

    for (final (String, http.Response? Function()) c
        in <(String, http.Response? Function())>[
          ('망', () => throw http.ClientException('망')),
          ('5xx', () => http.Response('', 503)),
          ('과속', () => FakeGoTrue.error('over_request_rate_limit', 429)),
          ('꼴 아님', () => http.Response('<html>', 200)),
        ]) {
      test('🔴 답이 아닌 것(${c.$1}) 뒤에도 같은 토큰으로 묻는다', () async {
        vault.writeThrows = true;
        await session.accessToken();
        await settle();
        pass(_hour);
        vault.writeThrows = false;
        final List<String> sent = <String>[];
        auth.hook = (http.Request r) {
          sent.add(
            (jsonDecode(utf8.decode(r.bodyBytes))
                    as Map<String, Object?>)['refresh_token']!
                as String,
          );
          return sent.length == 1 ? c.$2() : null;
        };
        await expectLater(
          session.accessToken(),
          throwsA(isA<ViewerSessionFailure>()),
        );
        await settle();
        expect(vault.refresh, 'ref-SECRET-1', reason: '그 사이 새 토큰을 썼다');
        pass(session.rest);
        expect(await session.accessToken(), isNotNull);
        expect(sent, <String>['ref-SECRET-0', 'ref-SECRET-0']);
      });
    }

    test('🔴 오래 못 쓴 부모의 행이 지워졌으면 더 새것으로 한 번 더 묻는다(«끝남»이 아니다)', () async {
      vault.writeThrows = true;
      await session.accessToken();
      await settle();
      pass(const Duration(days: 2));
      auth.families.first.forgetBefore(1); // 쓰인 토큰의 행을 지운다.
      expect(await session.accessToken(), 'acc-SECRET-2');
      expect(auth.asked, <String>[
        'ref-SECRET-0',
        'ref-SECRET-0',
        'ref-SECRET-1',
      ]);
      expect(auth.current, 'ref-SECRET-2');
      vault.writeThrows = false;
      await session.accessToken();
      await settle();
      expect(vault.refresh, 'ref-SECRET-2');
      pass(_hour);
      expect(await session.accessToken(), 'acc-SECRET-3');
      expect(auth.reuses, 0);
    });

    test('더 새것도 끝났으면 «없음» — 두 번만 묻는다', () async {
      vault.writeThrows = true;
      await session.accessToken();
      await settle();
      pass(_hour);
      auth.dead = true;
      expect(await session.accessToken(), isNull);
      expect(auth.requests, hasLength(3));
      pass(_hour);
      expect(await session.accessToken(), isNull);
      expect(auth.requests, hasLength(3));
    });

    test('더 새것으로 묻다 망이 끊기면 network — 다음에는 그것으로 묻는다', () async {
      vault.writeThrows = true;
      await session.accessToken();
      await settle();
      pass(const Duration(days: 2));
      auth.families.first.forgetBefore(1);
      auth.hook = (_) {
        auth.hook = (_) => throw http.ClientException('망');
        return null;
      };
      await expectLater(
        session.accessToken(),
        _fails(ViewerSessionFailureKind.network),
      );
      auth.hook = null;
      expect(await session.accessToken(), isNotNull);
      expect(auth.asked, <String>[
        'ref-SECRET-0',
        'ref-SECRET-0',
        'ref-SECRET-1',
      ]);
    });

    test('🔴 쓰는 중에 새것이 또 왔으면 그것도 마저 쓴다', () async {
      vault.writeGate = Completer<void>();
      await session.accessToken(); // T1 을 쓰는 중.
      await settle();
      pass(const Duration(days: 2));
      auth.families.first.forgetBefore(1);
      expect(await session.accessToken(), isNotNull); // T0 없음 → T1 → T2.
      await settle();
      expect(vault.writes, 1);
      vault.writeGate!.complete();
      await settle();
      expect(vault.refresh, 'ref-SECRET-1');
      await session.accessToken();
      await settle();
      expect(vault.refresh, 'ref-SECRET-2');
    });

    test('🔴 쓰기가 멎은 동안 부름이 쌓이지 않는다(저장은 한 번에 하나)', () async {
      vault.writeGate = Completer<void>();
      await session.accessToken();
      for (int i = 0; i < 30; i++) {
        await session.accessToken();
      }
      await settle();
      vault.writeThrows = true;
      vault.writeGate!.complete();
      await settle();
      expect(vault.writes, 1);
    });

    test('못 쓴 회전은 새로고침이 없어도 다음 부름마다 다시 써 본다(한 번에 하나)', () async {
      vault.writeThrows = true;
      await session.accessToken();
      await settle();
      expect(vault.writes, 1);
      await session.accessToken();
      await session.accessToken();
      await settle();
      expect(vault.writes, inInclusiveRange(2, 3));
      vault.writeThrows = false;
      await session.accessToken(forceRefresh: true); // 쉬는 중 — 새로고침 0.
      await settle();
      expect(auth.requests, hasLength(1));
      expect(vault.refresh, 'ref-SECRET-1');
    });
  });

  group('다시 페어링(adopt)', () {
    const String otherUrl = 'https://secretrefsecretref11.supabase.co';

    ViewerPairing other({String refresh = 'ref-SECRET-9'}) => _pairing(
      url: otherUrl,
      key: 'sb_publishable_SECRET-key_9',
      device: 'viewer-device-SECRET-9',
      refresh: refresh,
    )!;

    test('페어링 전 → 보관하고 쓴다 · 다시 켜도 같다', () async {
      vault.value = null;
      expect(await session.endpoint(), isNull);
      await session.adopt(_pairing()!);
      expect(vault.value, vaultText());
      expect(await session.deviceId(), fakeDeviceId);
      expect(await session.accessToken(), 'acc-SECRET-1');
      expect(await make().deviceId(), fakeDeviceId);
    });

    test('읽기 전에도 된다(보관소를 읽지 않는다)', () async {
      await session.adopt(other());
      expect(await session.deviceId(), 'viewer-device-SECRET-9');
      expect(vault.reads, 0);
    });

    test('앞 페어링을 통째로 바꾼다 — 주소 · 기기 · 토큰 · 접근 토큰', () async {
      expect(await session.accessToken(), 'acc-SECRET-1');
      auth.chain.add('ref-SECRET-9');
      await session.adopt(other());
      final ViewerEndpoint ep = (await session.endpoint())!;
      expect(ep.base, Uri.parse(otherUrl));
      expect(await session.deviceId(), 'viewer-device-SECRET-9');
      expect(await session.accessToken(), 'acc-SECRET-2');
      expect(auth.requests.last.url.host, Uri.parse(otherUrl).host);
      expect(
        auth.requests.last.headers['apikey'],
        'sb_publishable_SECRET-key_9',
      );
    });

    for (final bool sync in <bool>[false, true]) {
      test(
        '🔴 보관하지 못하면(${sync ? '곧바로' : '나중에'}) vault — 아무것도 바뀌지 않는다',
        () async {
          expect(await session.accessToken(), 'acc-SECRET-1');
          vault
            ..writeThrows = true
            ..sync = sync;
          await expectLater(
            session.adopt(other()),
            _fails(ViewerSessionFailureKind.vault),
          );
          expect(await session.deviceId(), fakeDeviceId);
          expect(await session.accessToken(), 'acc-SECRET-1');
          vault.writeThrows = false;
          await session.adopt(other());
          expect(await session.deviceId(), 'viewer-device-SECRET-9');
        },
      );
    }

    test('끝난 세션도 다시 페어링하면 선다', () async {
      auth.dead = true;
      expect(await session.accessToken(), isNull);
      auth.dead = false;
      auth.chain.add('ref-SECRET-9');
      await session.adopt(other());
      expect(await session.accessToken(), 'acc-SECRET-1');
    });

    test('쉬는 중이어도 다시 페어링하면 곧바로 묻는다', () async {
      auth.hook = (_) => http.Response('', 503);
      await expectLater(
        session.accessToken(),
        _fails(ViewerSessionFailureKind.server, 503),
      );
      auth.hook = null;
      auth.chain.add('ref-SECRET-9');
      await session.adopt(other());
      expect(await session.accessToken(), 'acc-SECRET-1');
    });

    test('🔴 옛 새로고침의 늦은 응답은 새 페어링을 건드리지 않는다(옛 토큰을 주지도 않는다)', () async {
      auth.gate = Completer<void>();
      final Future<void> old = expectLater(
        session.accessToken(),
        _fails(ViewerSessionFailureKind.network),
      );
      await settle();
      await session.adopt(other());
      auth.gate!.complete();
      await old;
      await settle();
      expect(vault.refresh, 'ref-SECRET-9');
      expect(await session.deviceId(), 'viewer-device-SECRET-9');
      expect(vault.written, hasLength(1));
      // 새 페어링은 자기 토큰으로 새로 받는다.
      auth.gate = null;
      auth.chain.add('ref-SECRET-9');
      expect(await session.accessToken(), 'acc-SECRET-2');
      expect(
        jsonDecode(utf8.decode(auth.requests.last.bodyBytes)),
        <String, Object?>{'refresh_token': 'ref-SECRET-9'},
      );
    });

    test('🔴 옛 새로고침이 «끝남»으로 와도 새 페어링은 그대로(다시 페어링하라고 하지 않는다)', () async {
      auth.gate = Completer<void>();
      auth.dead = true;
      final Future<void> old = expectLater(
        session.accessToken(),
        _fails(ViewerSessionFailureKind.network),
      );
      await settle();
      await session.adopt(other());
      auth.gate!.complete();
      await old;
      auth
        ..gate = null
        ..dead = false;
      auth.chain.add('ref-SECRET-9');
      expect(await session.accessToken(), 'acc-SECRET-1');
    });

    test('🔴 떠 있는 회전 쓰기가 끝난 뒤에 쓴다 — 마지막 글자 = 새 페어링', () async {
      vault.writeGate = Completer<void>();
      await session.accessToken();
      await settle();
      expect(vault.writing, 1);
      final Future<void> a = session.adopt(other());
      await settle();
      expect(vault.writes, 1);
      vault.writeGate!.complete();
      await a;
      await settle();
      expect(vault.refresh, 'ref-SECRET-9');
      expect(await session.deviceId(), 'viewer-device-SECRET-9');
    });

    test('🔴 새 페어링을 쓰는 동안 온 옛 회전은 쓰지 않는다', () async {
      auth.gate = Completer<void>();
      final Future<String?> old = session.accessToken();
      await settle();
      vault.writeGate = Completer<void>();
      final Future<void> a = session.adopt(other());
      await settle();
      auth.gate!.complete();
      expect(await old, 'acc-SECRET-1');
      await settle();
      vault.writeGate!.complete();
      await a;
      await settle();
      expect(vault.written, hasLength(1));
      expect(vault.refresh, 'ref-SECRET-9');
    });

    test('읽는 사이 페어링이 끝나면 그것을 쓴다', () async {
      vault.readGate = Completer<void>();
      final Future<String?> id = session.deviceId();
      await settle();
      await session.adopt(other());
      vault.readGate!.complete();
      expect(await id, 'viewer-device-SECRET-9');
      expect(await session.deviceId(), 'viewer-device-SECRET-9');
    });

    test('🔴 쓰자마자 읽은 부름이 먼저 세워도 같은 토큰을 든 것이 둘이 되지 않는다(새로고침 하나)', () async {
      // 보관소가 값을 바꾼 뒤 «다 썼다»를 알리기 전에 읽는다.
      final _SlowAckVault slow = _SlowAckVault();
      session = ViewerAuthSession(auth, slow, clock: () => now);
      final ViewerPairing p = _pairing()!;
      final Future<void> a = session.adopt(p);
      await settle();
      expect(slow.value, isNotNull);
      auth.gate = Completer<void>();
      final ViewerEndpoint? before = await session.endpoint();
      final Future<String?> t1 = session.accessToken();
      await settle();
      slow.ack.complete();
      await a;
      expect(await session.endpoint(), same(before));
      final Future<String?> t2 = session.accessToken();
      await settle();
      expect(auth.requests, hasLength(1));
      auth.gate!.complete();
      expect(await t1, 'acc-SECRET-1');
      expect(await t2, 'acc-SECRET-1');
      // 다시 누름도 아무것도 하지 않는다.
      await settle();
      final int writes = slow.writes;
      await session.adopt(p);
      expect(slow.writes, writes);
    });

    test('겹쳐 페어링하면 차례대로 — 마지막 것', () async {
      await (
        session.adopt(other()),
        session.adopt(other(refresh: 'ref-SECRET-10')),
        session.adopt(_pairing(refresh: 'ref-SECRET-11')!),
      ).wait;
      expect(vault.refresh, 'ref-SECRET-11');
      expect(await session.deviceId(), fakeDeviceId);
      expect(vault.written, hasLength(3));
    });

    test('🔴 쓰기가 끝나지 않으면 상한 뒤 vault — 시작한 쓰기가 늦게 끝나면 그때 갈아탄다', () async {
      final HandTimers timers = HandTimers(session.timeout);
      await timers.run(() async {
        expect(await session.deviceId(), fakeDeviceId);
        vault.writeGate = Completer<void>();
        final Future<void> a = expectLater(
          session.adopt(other()),
          _fails(ViewerSessionFailureKind.vault),
        );
        await settle();
        await timers.fireAll();
        await a;
        expect(await session.deviceId(), fakeDeviceId);
        vault.writeGate!.complete();
        await settle();
        expect(await session.deviceId(), 'viewer-device-SECRET-9');
        expect(vault.refresh, 'ref-SECRET-9');
      });
    });

    test('🔴 늦게 갈아탄 뒤 같은 한 벌로 다시 눌러도 — 그 사이 회전한 토큰을 되돌리지 않는다', () async {
      final ViewerPairing p = _pairing(
        url: otherUrl,
        device: 'viewer-device-SECRET-9',
        refresh: auth.pair(),
      )!;
      final HandTimers timers = HandTimers(session.timeout);
      await timers.run(() async {
        vault.writeGate = Completer<void>();
        final Future<void> a = expectLater(
          session.adopt(p),
          _fails(ViewerSessionFailureKind.vault),
        );
        await settle();
        await timers.fireAll();
        await a;
        vault.writeGate!.complete();
        await settle();
        for (int i = 0; i < 3; i++) {
          expect(await session.accessToken(), isNotNull);
          await settle();
          pass(_hour);
        }
        final String? rotated = vault.refresh;
        expect(rotated, auth.families.last.chain[3]);
        final int writes = vault.writes;
        await session.adopt(p); // «저장하지 못했습니다 — 다시» 를 눌렀다.
        expect(vault.refresh, rotated);
        expect(vault.writes, writes);
        pass(_hour);
        expect(await session.accessToken(), isNotNull);
        expect(auth.reuses, 0);
      });
    });

    test('다른 한 벌(새 토큰)이면 같은 주소 · 기기라도 갈아탄다', () async {
      await session.adopt(_pairing(refresh: auth.pair())!);
      await session.adopt(_pairing(refresh: auth.pair())!);
      expect(vault.refresh, auth.families.last.chain.single);
      expect(vault.writes, 2);
    });

    test('🔴 실패로 알린 뒤에는 시작하지 않은 페어링을 하지 않는다(앞 쓰기가 늦게 끝나도)', () async {
      final HandTimers timers = HandTimers(session.timeout);
      await timers.run(() async {
        vault.writeGate = Completer<void>();
        expect(await session.accessToken(), 'acc-SECRET-1');
        await settle();
        expect(vault.writing, 1); // 회전 쓰기가 멎었다.
        final Future<void> a = expectLater(
          session.adopt(other()),
          _fails(ViewerSessionFailureKind.vault),
        );
        await settle();
        await timers.fireAll();
        await a;
        vault.writeGate!.complete();
        await settle();
        expect(await session.deviceId(), fakeDeviceId);
        expect(vault.refresh, 'ref-SECRET-1');
        expect(vault.writes, 1);
      });
    });

    test('🔴 쓰기는 온 차례대로 — 앞 쓰기가 끝난 그 자리에서 온 것이 기다리던 것을 앞지르지 않는다', () async {
      final Completer<void> first = Completer<void>();
      vault.writeGate = first;
      final List<Future<void>> all = <Future<void>>[];
      final Future<void> a = session.adopt(_pairing(refresh: 'ref-SECRET-11')!);
      all.add(
        a.then((_) => session.adopt(_pairing(refresh: 'ref-SECRET-13')!)),
      );
      all.add(session.adopt(_pairing(refresh: 'ref-SECRET-12')!));
      await settle();
      first.complete();
      await Future.wait(all);
      expect(
        <Object?>[
          for (final String w in vault.written)
            (jsonDecode(w) as Map<String, Object?>)['refresh'],
        ],
        <String>['ref-SECRET-11', 'ref-SECRET-12', 'ref-SECRET-13'],
      );
    });

    test('앞 쓰기가 실패해도 다음 페어링은 쓴다', () async {
      vault.writeThrows = true;
      final Future<void> a = expectLater(
        session.adopt(other()),
        _fails(ViewerSessionFailureKind.vault),
      );
      await a;
      vault.writeThrows = false;
      await session.adopt(other());
      expect(vault.refresh, 'ref-SECRET-9');
    });
  });

  group('스스로 끝난다(288 ⓑ)', () {
    test('🔴 요청이 끝나지 않으면 상한 뒤 network · 그 요청을 끊는다 · 다음이 선다', () async {
      final HandTimers timers = HandTimers(session.timeout);
      await timers.run(() async {
        auth.gate = Completer<void>();
        final Future<void> f = expectLater(
          session.accessToken(),
          _fails(ViewerSessionFailureKind.network),
        );
        await settle();
        expect(auth.inFlight, 1);
        await timers.fireAll();
        await f;
        expect(auth.aborted, 1);
        expect(auth.inFlight, 0);
        auth.gate = null;
        expect(await session.accessToken(), 'acc-SECRET-2');
        expect(auth.maxInFlight, 1);
        expect(auth.reuses, 0);
      });
    });

    test('🔴 만료된 토큰만 있으면 상한 뒤 network(만료된 것을 주지 않는다)', () async {
      await session.accessToken();
      final HandTimers timers = HandTimers(session.timeout);
      await timers.run(() async {
        pass(_hour);
        auth.gate = Completer<void>();
        final Future<void> f = expectLater(
          session.accessToken(),
          _fails(ViewerSessionFailureKind.network),
        );
        await settle();
        await timers.fireAll();
        await f;
      });
    });

    test('🔴 부르는 쪽이 먼저 끝나도(보관소가 늦었다) 떠 있는 새로고침은 하나다', () async {
      final HandTimers timers = HandTimers(session.timeout);
      await timers.run(() async {
        vault.readGate = Completer<void>();
        final Future<void> first = expectLater(
          session.accessToken(),
          _fails(ViewerSessionFailureKind.network),
        );
        await settle();
        auth.gate = Completer<void>();
        vault.readGate!.complete();
        await settle();
        expect(auth.inFlight, 1);
        // 앞 부름의 상한(요청의 상한보다 먼저 걸렸다)만 울린다.
        timers.active.first.fire();
        await settle();
        await first;
        final Future<String?> second = session.accessToken();
        await settle();
        expect(auth.requests, hasLength(1));
        auth.gate!.complete();
        expect(await second, 'acc-SECRET-1');
      });
    });

    test('본문이 오다 멎어도 상한 뒤 끊는다', () async {
      final StreamController<List<int>> body = StreamController<List<int>>();
      bool cut = false;
      final http.Client half = MockClient.streaming((
        http.BaseRequest r,
        http.ByteStream _,
      ) async {
        if (r case http.Abortable(:final Future<void> abortTrigger)) {
          unawaited(abortTrigger.then((_) => cut = true));
        }
        return http.StreamedResponse(body.stream, 200);
      });
      session = make(null, half);
      final HandTimers timers = HandTimers(session.timeout);
      await timers.run(() async {
        final Future<void> f = expectLater(
          session.accessToken(),
          _fails(ViewerSessionFailureKind.network),
        );
        await settle();
        await timers.fireAll();
        await f;
        expect(cut, isTrue);
      });
      unawaited(body.close());
    });

    test('다 끝난 뒤 남는 예약 0(주기 0 — 부를 때만 일한다)', () async {
      final HandTimers timers = HandTimers(session.timeout);
      await timers.run(() async {
        await session.accessToken();
        pass(_minute * 56);
        await session.accessToken();
        await settle();
        expect(timers.active, isEmpty);
      });
    });

    test('🔴 보관소가 상한 뒤에 오류를 내도 잡히지 않은 오류가 없다', () async {
      final List<Object> uncaught = <Object>[];
      await runZonedGuarded(() async {
        final HandTimers timers = HandTimers(session.timeout);
        await timers.run(() async {
          vault.readGate = Completer<void>();
          final Future<void> r = expectLater(
            session.deviceId(),
            _fails(ViewerSessionFailureKind.vault),
          );
          await settle();
          await timers.fireAll();
          await r;
          vault.readThrows = true;
          vault.readGate!.complete();
          await settle();
          vault.readThrows = false;
          vault.writeGate = Completer<void>();
          final Future<void> a = expectLater(
            session.adopt(_pairing(refresh: 'ref-SECRET-9')!),
            _fails(ViewerSessionFailureKind.vault),
          );
          await settle();
          await timers.fireAll();
          await a;
          vault.writeThrows = true;
          vault.writeGate!.complete();
          await settle();
          expect(await session.deviceId(), fakeDeviceId);
        });
      }, (Object e, StackTrace _) => uncaught.add(e));
      expect(uncaught, isEmpty);
    });
  });

  group('새지 않는다', () {
    test('🔴 토큰 · 주소 · 키 · 기기 id 는 어떤 글자에도 없다', () async {
      final List<String> texts = <String>[
        '${_pairing()}',
        '$session',
        '${await session.endpoint()}',
      ];
      final List<AuthHook> hooks = <AuthHook>[
        (http.Request r) => throw http.ClientException('${r.url}', r.url),
        (http.Request r) => throw ArgumentError('${r.url} ${r.headers}'),
        (http.Request r) => throw FormatException(r.body),
        (http.Request r) => http.Response('${r.url} ${r.body}', 500),
        (http.Request r) => http.Response('${r.url} ${r.body}', 200),
        (_) => FakeGoTrue.json(_grant()..['expires_in'] = 'ref-SECRET-0'),
      ];
      for (final AuthHook h in hooks) {
        auth.hook = h;
        session = make();
        try {
          await session.accessToken();
          fail('던져야 한다');
        } on ViewerSessionFailure catch (e) {
          texts.add('$e');
        }
      }
      vault.readThrows = true;
      session = make();
      try {
        await session.endpoint();
        fail('던져야 한다');
      } on ViewerSessionFailure catch (e) {
        texts.add('$e');
      }
      vault.writeThrows = true;
      try {
        await session.adopt(_pairing()!);
        fail('던져야 한다');
      } on ViewerSessionFailure catch (e) {
        texts.add('$e');
      }
      for (final String t in texts) {
        for (final String s in fakeAuthSecrets) {
          expect(t.toLowerCase(), isNot(contains(s)), reason: t);
        }
      }
      expect(texts, hasLength(3 + 6 + 2));
      expect(texts[3], 'ViewerSessionFailure(network)');
      expect(texts[6], 'ViewerSessionFailure(server · 500)');
      expect(texts[9], 'ViewerSessionFailure(vault)');
    });

    test('🔴 뒤에서 도는 일의 실패가 잡히지 않은 오류로 새지 않는다', () async {
      final List<Object> uncaught = <Object>[];
      await runZonedGuarded(() async {
        session = make();
        await session.accessToken();
        pass(_minute * 56);
        for (final AuthHook h in <AuthHook>[
          (_) => throw http.ClientException('망'),
          (_) => throw ArgumentError(fakeProjectUrl),
          (_) => throw const FormatException('x'),
        ]) {
          auth.hook = h;
          await session.accessToken();
          await settle();
        }
        expect(auth.requests, hasLength(4));
        auth.hook = null;
        vault.writeThrows = true;
        await session.accessToken();
        await settle();
        await session.accessToken();
        await settle();
      }, (Object e, StackTrace _) => uncaught.add(e));
      expect(uncaught, isEmpty);
    });
  });

  group('호출기와 함께(ViewerRest)', () {
    late List<http.BaseRequest> rest;
    late http.Response Function(http.BaseRequest r) answer;
    late ViewerRest viewer;

    setUp(() {
      rest = <http.BaseRequest>[];
      answer = (_) => http.Response('[]', 200);
      viewer = ViewerRest(
        MockClient((http.Request r) async {
          rest.add(r);
          return answer(r);
        }),
        session,
      );
    });

    Future<ViewerRestResult> read() =>
        viewer.select('rm_x', const <String, String>{});

    String? bearer(http.BaseRequest r) => r.headers['authorization'];

    test('주소 · 키 · 토큰이 세션에서 온다', () async {
      expect((await read()).statusCode, 200);
      expect(rest.single.url.origin, fakeProjectUrl);
      expect(rest.single.headers['apikey'], fakePublicKey);
      expect(bearer(rest.single), 'Bearer acc-SECRET-1');
    });

    test('🔴 듣는 창구 스무 개의 401 = 새로고침 하나 · 모두 새 토큰으로 다시', () async {
      await read();
      rest.clear();
      pass(_minute * 20);
      answer = (http.BaseRequest r) => bearer(r) == 'Bearer acc-SECRET-1'
          ? http.Response('{}', 401)
          : http.Response('[]', 200);
      final List<ViewerRestResult> all = await Future.wait(
        <Future<ViewerRestResult>>[for (int i = 0; i < 20; i++) read()],
      );
      expect(all.map((ViewerRestResult r) => r.statusCode), everyElement(200));
      expect(auth.requests, hasLength(2));
      expect(rest, hasLength(40));
    });

    test('🔴 401 이 이어져도(열 창구 · 15초마다 · 한 시간) 새로고침은 쉬어 가며 · 결과는 401', () async {
      answer = (_) => http.Response('{}', 401);
      for (int i = 0; i < 240; i++) {
        for (int k = 0; k < 10; k++) {
          expect((await read()).statusCode, 401);
        }
        pass(const Duration(seconds: 15));
      }
      // 첫 새로고침 + 15 · 30 · 60 · 120 · 240 · 300 … 초 간격 — 2400번 물어도.
      expect(auth.requests.length, inInclusiveRange(14, 18));
      expect(auth.reuses, 0);
    });

    test(
      '🔴 망이 끊겨 새로 받지 못함 = network(«로그인 안 됨»이 아니다 — 다시 페어링하게 하지 않는다)',
      () async {
        auth.hook = (_) => throw http.ClientException('망');
        expect((await read()).failure, ViewerRestFailure.network);
        expect(rest, isEmpty);
      },
    );

    test('인증 서버 5xx · 꼴 아님 = network', () async {
      auth.hook = (_) => http.Response('', 503);
      expect((await read()).failure, ViewerRestFailure.network);
      session = make();
      auth.hook = (_) => http.Response('<html>', 200);
      viewer = ViewerRest(MockClient((_) async => fail('0')), session);
      expect((await read()).failure, ViewerRestFailure.network);
    });

    test('🔴 401 뒤 새로고침이 «지금은 못 준다»면 network', () async {
      await read();
      rest.clear();
      pass(_minute * 59);
      auth.hook = (_) => throw http.ClientException('망');
      answer = (_) {
        pass(_minute * 2); // 그 사이 만료.
        return http.Response('{}', 401);
      };
      expect((await read()).failure, ViewerRestFailure.network);
      expect(rest, hasLength(1));
    });

    test('보관소를 읽지 못함 = network(«페어링 전»이 아니다)', () async {
      vault.readThrows = true;
      expect((await read()).failure, ViewerRestFailure.network);
      expect(rest, isEmpty);
    });

    test('페어링 전 = notPaired · 세션 끝남 = notSignedIn', () async {
      auth.dead = true;
      expect((await read()).failure, ViewerRestFailure.notSignedIn);
      session = make(FakeVault());
      viewer = ViewerRest(MockClient((_) async => fail('0')), session);
      expect((await read()).failure, ViewerRestFailure.notPaired);
    });

    test('🔴 토큰을 받는 사이 다시 페어링되면 보내지 않는다(다른 프로젝트 · 다른 키 · 같은 프로젝트)', () async {
      for (final (String, String) to in <(String, String)>[
        ('https://secretrefsecretref11.supabase.co', fakePublicKey),
        (fakeProjectUrl, 'sb_publishable_SECRET-key_9'),
        (fakeProjectUrl, fakePublicKey),
      ]) {
        rest.clear();
        auth = FakeGoTrue();
        vault = FakeVault(vaultText());
        session = make();
        viewer = ViewerRest(
          MockClient((http.Request r) async {
            rest.add(r);
            return http.Response('[]', 200);
          }),
          session,
        );
        auth.gate = Completer<void>();
        final Future<ViewerRestResult> f = read();
        await settle();
        await session.adopt(
          _pairing(url: to.$1, key: to.$2, refresh: auth.pair())!,
        );
        auth.gate!.complete();
        expect((await f).failure, ViewerRestFailure.network);
        expect(rest, isEmpty);
        // 다음 읽기는 새 주소 · 새 키로.
        auth.gate = null;
        expect((await read()).statusCode, 200);
        expect(rest.single.url.origin, to.$1);
        expect(rest.single.headers['apikey'], to.$2);
      }
    });

    test('🔴 401 뒤에도 같다 — 새로 받는 사이 다시 페어링되면 다시 보내지 않는다', () async {
      await read();
      rest.clear();
      pass(_minute * 20);
      auth.gate = Completer<void>();
      answer = (_) => http.Response('{}', 401);
      final Future<ViewerRestResult> f = read();
      await settle();
      await session.adopt(
        _pairing(url: 'https://secretrefsecretref11.supabase.co')!,
      );
      auth.gate!.complete();
      expect((await f).failure, ViewerRestFailure.network);
      expect(rest, hasLength(1));
    });

    /// 읽기 응답을 받는 사이 [act] 를 한다.
    Future<ViewerRestResult> during(
      Future<void> Function() act,
      Future<ViewerRestResult> Function(ViewerRest r) call,
    ) async {
      await session.accessToken();
      final Completer<void> gate = Completer<void>();
      final ViewerRest slow = ViewerRest(
        MockClient((http.Request r) async {
          rest.add(r);
          await gate.future;
          return http.Response('[]', 200);
        }),
        session,
      );
      final Future<ViewerRestResult> f = call(slow);
      await settle();
      expect(rest, hasLength(1));
      await act();
      gate.complete();
      return f;
    }

    Future<void> repair() => session.adopt(
      _pairing(device: 'viewer-device-SECRET-9', refresh: auth.pair())!,
    );

    test('🔴 읽는 사이 다시 페어링되면 옛 기기의 응답(0행)을 쓰지 않는다 — 같은 프로젝트라도', () async {
      final ViewerRestResult r = await during(
        repair,
        (ViewerRest v) => v.select('rm_x', const <String, String>{}),
      );
      expect(r.failure, ViewerRestFailure.network);
    });

    test('읽는 사이 토큰만 회전한 것은 그대로 쓴다', () async {
      final ViewerRestResult r = await during(() async {
        pass(_hour);
        await session.accessToken();
        await settle();
        expect(vault.refresh, 'ref-SECRET-2');
      }, (ViewerRest v) => v.select('rm_x', const <String, String>{}));
      expect(r.statusCode, 200);
    });

    test('넣기(POST)는 이미 닿았으니 결과를 그대로 준다', () async {
      for (final Future<ViewerRestResult> Function(ViewerRest v) f
          in <Future<ViewerRestResult> Function(ViewerRest v)>[
            (ViewerRest v) => v.insert('t', const <String, Object?>{}),
            (ViewerRest v) => v.rpc('f', const <String, Object?>{}),
          ]) {
        rest.clear();
        expect((await during(repair, f)).statusCode, 200);
      }
    });

    test('🔴 호출기 스스로 — 토큰을 받는 사이 주소가 바뀌면 보내지 않는다(세션이 새 토큰을 줘도)', () async {
      int sent = 0;
      Future<ViewerRestResult> with_(_SwapSession s) => ViewerRest(
        MockClient((_) async {
          sent++;
          return http.Response('{}', s.status);
        }),
        s,
        timeout: const Duration(milliseconds: 20),
      ).insert('t', const <String, Object?>{});

      expect(
        (await with_(_SwapSession(swapAt: 1))).failure,
        ViewerRestFailure.network,
      );
      expect(sent, 0);
      // 401 뒤 새로 받는 사이.
      expect(
        (await with_(_SwapSession(swapAt: 2, status: 401))).failure,
        ViewerRestFailure.network,
      );
      expect(sent, 1);
      // 다시 확인하는 부름이 던지거나 멎어도 보내지 않는다.
      sent = 0;
      for (final String how in <String>['throw', 'hang']) {
        expect(
          (await with_(_SwapSession(swapAt: 1, how: how))).failure,
          ViewerRestFailure.network,
          reason: how,
        );
      }
      expect(sent, 0);
      // 바뀌지 않으면 보낸다.
      expect((await with_(_SwapSession(swapAt: 9))).statusCode, 200);
    });

    test('빈 글자 토큰 = notSignedIn(보내지 않는다)', () async {
      final ViewerRest r = ViewerRest(
        MockClient((_) async => fail('0')),
        _SwapSession(swapAt: 9, token: ''),
      );
      expect(
        (await r.insert('t', const <String, Object?>{})).failure,
        ViewerRestFailure.notSignedIn,
      );
    });

    test('🔴 킬스위치 — 인증 서버가 멎어도 살아 있는 토큰으로 곧바로 나간다', () async {
      const String uid = '11111111-2222-4333-8444-555555555555';
      await session.accessToken();
      pass(_minute * 56);
      auth.gate = Completer<void>();
      answer = (http.BaseRequest r) {
        final String path = r.url.path;
        if (path.endsWith('/app_device')) {
          return http.Response(
            jsonEncode(<Object?>[
              <String, Object?>{
                'owner_uid': uid,
                'role': 'viewer',
                'status': 'ACTIVE',
              },
            ]),
            200,
          );
        }
        if (path.endsWith('/rm_config_view')) {
          return http.Response(
            jsonEncode(<Object?>[
              <String, Object?>{
                'run_mode': 'SIM_BROKER',
                'operating_mode': 'ADVISORY',
              },
            ]),
            200,
          );
        }
        if (path.endsWith('/operator_lease')) {
          return http.Response('[{"epoch":1}]', 200);
        }
        final Map<String, Object?> row =
            jsonDecode((r as http.Request).body) as Map<String, Object?>;
        return http.Response(
          jsonEncode(<Object?>[
            <String, Object?>{
              ...row,
              'requested_at': '2026-12-01T09:56:00+00:00',
            },
          ]),
          201,
        );
      };
      final CommandReceipt receipt = await ViewerCommandApi(
        viewer,
        mode: RunMode.simBroker,
        random: Random(1),
        clock: () => now,
      ).activateKillSwitch();
      expect(receipt.state, CommandState.requested);
      expect(receipt.issuedByDeviceId, fakeDeviceId);
      expect(auth.inFlight, 1, reason: '새로고침은 뒤에서 아직 떠 있다');
      auth.gate!.complete();
      await settle();
    });

    test(
      '🔴 킬스위치 — 망이 끊겨 토큰을 못 받으면 접수 실패 = network(폐기 · 로그인 안 됨이 아니다)',
      () async {
        auth.hook = (_) => throw http.ClientException('망');
        await expectLater(
          ViewerCommandApi(
            viewer,
            mode: RunMode.simBroker,
          ).activateKillSwitch(),
          throwsA(
            isA<ViewerCommandFailure>()
                .having(
                  (ViewerCommandFailure f) => f.kind,
                  'kind',
                  ViewerCommandFailureKind.network,
                )
                .having(
                  (ViewerCommandFailure f) => f.reasonCode,
                  'reasonCode',
                  isNull,
                ),
          ),
        );
      },
    );

    for (final bool sync in <bool>[false, true]) {
      test(
        '🔴 킬스위치 — 보관소를 못 읽으면(${sync ? '곧바로' : '나중에'}) 접수 실패 = network(«페어링 전»이 아니다)',
        () async {
          vault
            ..readThrows = true
            ..sync = sync;
          await expectLater(
            ViewerCommandApi(
              viewer,
              mode: RunMode.simBroker,
            ).activateKillSwitch(),
            throwsA(
              isA<ViewerCommandFailure>().having(
                (ViewerCommandFailure f) => f.kind,
                'kind',
                ViewerCommandFailureKind.network,
              ),
            ),
          );
          expect(rest, isEmpty);
        },
      );
    }

    test('킬스위치 — 세션의 기기 id 부름이 멎어도 호출기 상한 뒤 network', () async {
      final ViewerRest quick = ViewerRest(
        MockClient((_) async => fail('0')),
        _SwapSession(swapAt: 9, how: 'device'),
        timeout: const Duration(milliseconds: 5),
      );
      await expectLater(
        ViewerCommandApi(quick, mode: RunMode.simBroker).activateKillSwitch(),
        throwsA(
          isA<ViewerCommandFailure>().having(
            (ViewerCommandFailure f) => f.kind,
            'kind',
            ViewerCommandFailureKind.network,
          ),
        ),
      );
    });

    test('🔴 넣기 403 뒤 기기 id 를 못 읽으면 «폐기»로 짓지 않는다(unauthorized)', () async {
      final _SwapSession s = _SwapSession(swapAt: 99);
      final ViewerRest r = ViewerRest(
        MockClient((http.Request q) async {
          final String path = q.url.path;
          if (path.endsWith('/app_device')) {
            return http.Response(
              '[{"owner_uid":"o","role":"viewer","status":"ACTIVE"}]',
              200,
            );
          }
          if (path.endsWith('/rm_config_view')) {
            return http.Response(
              '[{"run_mode":"SIM_BROKER","operating_mode":"ADVISORY"}]',
              200,
            );
          }
          if (path.endsWith('/operator_lease')) {
            return http.Response('[{"epoch":1}]', 200);
          }
          s.how = 'deviceThrows';
          return http.Response('{}', 403);
        }),
        s,
      );
      await expectLater(
        ViewerCommandApi(r, mode: RunMode.simBroker).activateKillSwitch(),
        throwsA(
          isA<ViewerCommandFailure>().having(
            (ViewerCommandFailure f) => f.kind,
            'kind',
            ViewerCommandFailureKind.unauthorized,
          ),
        ),
      );
    });
  });

  group('무작위', () {
    // 망 · 인증 서버 · 보관소(못 씀 · 썼는데 오류 · 늦음 · 멎음) · 늦게 닿는 요청 · 상한 · 앱의 죽음(요청 · 쓰기가 떠 있는 채로) · 다시 페어링을
    // 뒤섞는다. 지켜야 할 것: 재사용 0 · «없음» 0 · 한 삶에서 같은 토큰이 겹쳐 뜨지 않음 · 쓰기가 겹치지 않음 · 산 삶의 부름은 모두 끝남 ·
    // 보관한 토큰으로 다시 켜면 언제나 이어진다.
    test('🔴 무엇이 언제 죽어도 세션이 끊기지 않는다(200판)', () async {
      int aborted = 0, late = 0, parents = 0, deaths = 0, rests = 0;
      int diedFlying = 0, diedWriting = 0, adopted = 0, refusedAdopts = 0;
      for (int seed = 0; seed < 200; seed++) {
        final Random rnd = Random(seed);
        final FakeGoTrue server = FakeGoTrue();
        final FakeVault box = FakeVault(vaultText());
        final HandTimers timers = HandTimers(session.timeout);
        await timers.run(() async {
          late FakeProcess life;
          late ViewerAuthSession s;
          int open = 0; // 산 삶에서 아직 끝나지 않은 부름.
          void start() {
            life = FakeProcess(server, box);
            s = ViewerAuthSession(life.client, life.vault, clock: () => now);
            open = 0;
          }

          void call<T>(
            Future<T> f,
            void Function(T) ok, [
            void Function()? no,
          ]) {
            final FakeProcess own = life;
            open++;
            unawaited(
              f
                  .then(ok)
                  .onError<ViewerSessionFailure>((_, _) => no?.call())
                  .whenComplete(() {
                    if (identical(own, life)) open--;
                  }),
            );
          }

          /// 상한이 다 지나면 산 삶의 부름은 모두 끝나 있다(288 ⓑ).
          Future<void> finish(String where) async {
            for (int i = 0; i < 6 && open > 0; i++) {
              await timers.fireAll();
              await settle();
            }
            expect(open, 0, reason: where);
          }

          start();
          for (int step = 0; step < 40; step++) {
            final String where = 'seed $seed step $step';
            pass(Duration(seconds: rnd.nextInt(1500)));
            switch (rnd.nextInt(16)) {
              case 0:
                server.dropNext = true;
              case 1:
                server.hook = (_) => http.Response('', 503);
              case 2:
                server.hook = (_) => throw http.ClientException('망');
              case 3 || 4 || 5:
                server.hook = null;
              case 6:
                box
                  ..writeThrows = true
                  ..landsAnyway = rnd.nextBool();
              case 7:
                box.writeThrows = false;
              case 8:
                server.slow = rnd.nextInt(12);
                box.slow = rnd.nextInt(12);
              case 9:
                box.hangNext = rnd.nextInt(3) == 0;
              case 10:
                server.arrive ??= Completer<bool>();
              case 11:
                server.decide(() => true); // 늦게 닿는다(끊은 뒤일 수도).
              case 12:
                await timers.fireAll(); // 상한이 지났다.
              case 13:
                if (rnd.nextBool()) await finish(where);
                deaths++;
                if (life.flying.isNotEmpty) diedFlying++;
                if (life.pending.isNotEmpty) diedWriting++;
                life.die(rnd.nextBool);
                timers.forget();
                start();
              case 14:
                call(
                  s.adopt(_pairing(refresh: server.pair())!),
                  (_) => adopted++,
                  () => refusedAdopts++,
                );
              default:
                rests++;
            }
            for (int k = rnd.nextInt(4); k > 0; k--) {
              call(
                s.accessToken(forceRefresh: rnd.nextInt(3) == 0),
                (String? t) => expect(t, isNotNull, reason: where),
              );
            }
            for (int k = rnd.nextInt(10); k > 0; k--) {
              await Future<void>.delayed(Duration.zero);
            }
            expect(life.overlaps, 0, reason: where);
            expect(life.overwrites, 0, reason: where);
            expect(server.reuses, 0, reason: where);
          }
          await finish('seed $seed 끝');
          server
            ..hook = null
            ..slow = 0
            ..dropNext = false;
          box
            ..writeThrows = false
            ..hangNext = false
            ..slow = 0;
          life.die(rnd.nextBool);
          await settle();
          await settle();
          timers.forget();
          start();
          pass(_hour * 24);
          expect(await s.accessToken(), isNotNull, reason: 'seed $seed');
          await settle();
          expect(server.reuses, 0, reason: 'seed $seed');
          final FakeFamily f = server.families.singleWhere(
            (FakeFamily f) => f.chain.contains(box.refresh),
          );
          expect(box.refresh, f.chain.last, reason: 'seed $seed');
          aborted += server.aborted;
          late += server.lateArrivals;
          parents += server.parents;
        });
      }
      // 뒤섞은 것이 실제로 일어났다.
      for (final int n in <int>[
        aborted,
        late,
        parents,
        deaths,
        diedFlying,
        diedWriting,
        adopted,
        refusedAdopts,
        rests,
      ]) {
        expect(n, greaterThan(20));
      }
    });
  });
}

/// 값을 먼저 바꾸고 «다 썼다»를 늦게 알리는 보관소(첫 쓰기만).
final class _SlowAckVault implements ViewerSessionVault {
  String? value;
  int writes = 0;
  final Completer<void> ack = Completer<void>();

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String v) async {
    value = v;
    if (++writes == 1) await ack.future;
  }
}

/// [swapAt] 번째 토큰 부름에서 주소가 바뀌는 세션(호출기 스스로의 확인을 본다).
final class _SwapSession implements ViewerSession {
  _SwapSession({
    required this.swapAt,
    this.how = 'swap',
    this.status = 200,
    this.token = 'tok',
  });

  final int swapAt;
  final int status;
  final String token;
  String how;
  int _tokens = 0;
  ViewerEndpoint _ep = ViewerEndpoint(Uri.parse(fakeProjectUrl), 'k');

  bool get _swapped => _tokens >= swapAt;

  @override
  Future<ViewerEndpoint?> endpoint() async {
    if (_swapped && how == 'throw') throw StateError('보관소');
    if (_swapped && how == 'hang') return Completer<ViewerEndpoint?>().future;
    return _ep;
  }

  @override
  Future<String?> accessToken({bool forceRefresh = false}) async {
    _tokens++;
    if (_tokens == swapAt && how == 'swap') {
      _ep = ViewerEndpoint(_ep.base, _ep.publishableKey);
    }
    return token;
  }

  @override
  Future<String?> deviceId() async {
    if (how == 'device') return Completer<String?>().future;
    if (how == 'deviceThrows') throw StateError('보관소');
    return fakeDeviceId;
  }
}

Map<String, Object?> _grant() => <String, Object?>{
  'access_token': 'acc-ok',
  'refresh_token': 'ref-ok',
  'expires_in': 3600,
};
