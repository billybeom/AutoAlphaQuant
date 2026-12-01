// 🆕 R311(설계 13 §8 R311 · 01 §8 미결 247 ⓐ) — 뷰어 페어링 클라이언트 시험: 가짜 함수(+ 가짜 GoTrue) · 가짜 보관소 · 실물 세션.
// 실 프로젝트 호출 0. 함수 원문과의 왕복 = `viewer_pair_function_test.dart`.

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:http/http.dart' as http;
import 'package:read_model_client/read_model_client.dart';
import 'package:test/test.dart';

import 'support/fake_gotrue.dart';
import 'support/fake_viewer_pair.dart';

void main() {
  late FakeGoTrue auth;
  late FakeViewerPair server;
  late FakeVault vault;
  late ViewerAuthSession session;
  late ViewerPairingClient client;
  late DateTime now;

  ViewerPairingClient make({Random? random}) =>
      ViewerPairingClient(server, session, random: random, clock: () => now);

  Future<ViewerPairingResult> pair([
    String ticket = fakeTicket,
    ViewerPairingClient? c,
  ]) => (c ?? client).pair(
    projectUrl: fakeProjectUrl,
    publishableKey: fakePublicKey,
    ticketNonce: ticket,
    label: '아이폰',
    platform: 'ios',
  );

  Matcher gives(ViewerPairingOutcome o, {String? code, int? status}) =>
      isA<ViewerPairingResult>()
          .having((ViewerPairingResult r) => r.outcome, 'outcome', o)
          .having((ViewerPairingResult r) => r.reasonCode, 'reasonCode', code)
          .having((ViewerPairingResult r) => r.statusCode, 'status', status);

  final Matcher paired = gives(ViewerPairingOutcome.paired);
  final Matcher invalid = gives(
    ViewerPairingOutcome.ticketInvalid,
    code: 'PAIRING_TICKET_INVALID',
  );

  setUp(() {
    auth = FakeGoTrue();
    server = FakeViewerPair(auth)..issue(fakeTicket);
    vault = FakeVault();
    session = ViewerAuthSession(server, vault);
    now = DateTime.utc(2026, 12, 1, 9);
    client = make();
  });

  tearDown(() {
    expect(server.maxInFlight, lessThan(2), reason: '함수 부름은 하나씩');
    expect(auth.reuses, 0, reason: '새로고침 토큰을 되돌려 쓰지 않는다');
  });

  group('성공', () {
    test('세션이 그 한 벌로 선다 — 주소 · 키 · 기기 id · 그 사용자의 토큰', () async {
      expect(await session.endpoint(), isNull);
      expect(await pair(), paired);
      final String device = server.devices.single;
      expect((await session.endpoint())!.base, Uri.parse(fakeProjectUrl));
      expect((await session.endpoint())!.publishableKey, fakePublicKey);
      expect(await session.deviceId(), device);
      expect(
        vault.written.first,
        vaultText(device: device, refresh: 'ref-SECRET-f1-0'),
      );
      expect(await session.accessToken(), startsWith('acc-SECRET'));
      expect(auth.asked, <String>['ref-SECRET-f1-0']);
    });

    test('부름 = POST 하나 · 공개 키만 · 칸 넷(계약 이름) · 따라가지 않는다', () async {
      await pair();
      final http.Request r = server.calls.single;
      expect(r.method, 'POST');
      expect('${r.url}', '$fakeProjectUrl/functions/v1/viewer-pair');
      expect(r.followRedirects, isFalse);
      expect(r, isA<http.Abortable>());
      expect(r.headers, <String, String>{
        'apikey': fakePublicKey,
        'content-type': 'application/json',
      });
      expect(jsonDecode(utf8.decode(r.bodyBytes)), <String, Object?>{
        PairingRpcParams.ticketNonce: fakeTicket,
        PairingRpcParams.deviceId: server.devices.single,
        PairingRpcParams.label: '아이폰',
        PairingRpcParams.platform: 'ios',
      });
    });

    final Map<String, String> labels = <String, String>{
      ' 조회 폰 2 ': '조회 폰 2',
      'a\tb\nc': 'a b c',
      'a\u0000b\u001fc\u007fd': 'a b c d',
      '\n아이폰\t': '아이폰',
      "Bob's iPhone 📱": "Bob's iPhone 📱",
      '가' * 100: '가' * 100,
      '가' * 101: '가' * 100,
      '📱' * 101: '📱' * 100,
      '${'가' * 99} 나': '가' * 99,
      ' ${'가' * 100}': '가' * 100,
    };
    labels.forEach((String label, String sent) {
      test('라벨 ${label.length}자 — 제어 글자 0 · 100자까지', () async {
        await client.pair(
          projectUrl: fakeProjectUrl,
          publishableKey: fakePublicKey,
          ticketNonce: fakeTicket,
          label: label,
        );
        expect(server.bodies.single['p_label'], sent);
      });
    });

    test('플랫폼이 한 낱말이 아니면 ArgumentError(부르는 쪽 잘못)', () async {
      for (final String platform in <String>['', 'i os', 'ios\n', '아이폰']) {
        await expectLater(
          client.pair(
            projectUrl: fakeProjectUrl,
            publishableKey: fakePublicKey,
            ticketNonce: fakeTicket,
            label: 'x',
            platform: platform,
          ),
          throwsArgumentError,
        );
      }
      expect(server.calls, isEmpty);
    });

    test('플랫폼이 없으면 null 을 보낸다', () async {
      final ViewerPairingResult r = await client.pair(
        projectUrl: fakeProjectUrl,
        publishableKey: fakePublicKey,
        ticketNonce: fakeTicket,
        label: '아이폰',
      );
      expect(r, paired);
      expect(server.bodies.single, containsPair('p_platform', null));
    });

    test('기기 id = uuid v4 · 넣은 원천에서', () async {
      final ViewerPairingClient c = ViewerPairingClient(
        server,
        session,
        random: Random(7),
      );
      expect(await pair(fakeTicket, c), paired);
      expect(
        server.devices.single,
        matches(
          RegExp(
            r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
          ),
        ),
      );
      final FakeViewerPair again = FakeViewerPair(auth)..issue(fakeTicket);
      final ViewerPairingClient d = ViewerPairingClient(
        again,
        ViewerAuthSession(again, FakeVault()),
        random: Random(7),
      );
      expect(await pair(fakeTicket, d), paired);
      expect(again.devices, server.devices, reason: '같은 씨앗 = 같은 id');
    });

    test('기본 원천 = 부를 때마다 다른 id', () async {
      server.hook = (_) => http.Response('', 503);
      for (int i = 0; i < 5; i++) {
        await pair();
      }
      final Set<Object?> ids = <Object?>{
        for (final Map<String, Object?> b in server.bodies) b['p_device_id'],
      };
      expect(ids, hasLength(5));
    });

    test('주소 끝 빗금은 같은 주소다', () async {
      final ViewerPairingResult r = await client.pair(
        projectUrl: '$fakeProjectUrl/',
        publishableKey: fakePublicKey,
        ticketNonce: fakeTicket,
        label: '아이폰',
      );
      expect(r, paired);
      expect(await pair(), paired);
      expect(server.calls, hasLength(1));
    });

    test('다시 페어링 — 새 한 벌로 갈아탄다(세션이 그 사이를 안다)', () async {
      await pair();
      final ViewerEndpoint first = (await session.endpoint())!;
      server.issue('ticket-SECRET-2');
      expect(await pair('ticket-SECRET-2'), paired);
      expect(identical(await session.endpoint(), first), isFalse);
      expect(await session.deviceId(), server.devices.last);
      expect(server.devices, hasLength(2));
    });

    test('앱을 다시 켜도 그 한 벌이다', () async {
      await pair();
      final ViewerAuthSession next = ViewerAuthSession(server, vault);
      expect(await next.deviceId(), server.devices.single);
      expect(await next.accessToken(), isNotNull);
    });
  });

  group('서버의 거절 = 글자 그대로 · 아무것도 바꾸지 않는다', () {
    const Map<String, ViewerPairingOutcome> codes =
        <String, ViewerPairingOutcome>{
          'PAIRING_TICKET_INVALID': ViewerPairingOutcome.ticketInvalid,
          'PAIRING_TICKET_EXPIRED': ViewerPairingOutcome.ticketExpired,
          'PAIRING_DEVICE_NOT_ELIGIBLE': ViewerPairingOutcome.deviceNotEligible,
        };
    test('거절 글자 = 계약 사전 전부', () {
      expect(codes.keys.toSet(), PairingRpcResultCodes.values);
    });
    codes.forEach((String code, ViewerPairingOutcome o) {
      test(code, () async {
        server.hook = (_) => FakeGoTrue.json(<String, Object?>{
          'code': code,
          'refresh_token': 'ref-SECRET-x',
          'device_id': server.lastDeviceId,
        });
        expect(await pair(), gives(o, code: code));
        expect(vault.writes, 0);
        expect(await session.endpoint(), isNull);
      });
    });

    test('앞 페어링은 그대로다', () async {
      await pair();
      final String before = vault.value!;
      expect(await pair('ticket-SECRET-9'), invalid);
      expect(vault.value, before);
      expect(await session.deviceId(), server.devices.single);
      expect(await session.accessToken(), isNotNull);
    });

    test('거절은 쥐고 있지 않는다 — 다시 누르면 다시 묻는다', () async {
      expect(await pair('ticket-SECRET-2'), invalid);
      server.issue('ticket-SECRET-2');
      expect(await pair('ticket-SECRET-2'), paired);
      expect(server.calls, hasLength(2));
    });
  });

  group('판정이 아닌 응답 = server(상태만 · 뜻 0)', () {
    for (final int status in <int>[
      201, 202, 204, 206, 301, 302, 307, 400, 401, 403, 404, 405, 408, 409, //
      410, 413, 429, 500, 502, 503, 504, 546,
    ]) {
      test('$status — 본문에 거절 글자 · 성공 칸이 있어도', () async {
        for (final Object? code in <Object?>['PAIRING_TICKET_INVALID', null]) {
          server.hook = (_) => FakeGoTrue.json(<String, Object?>{
            'code': code,
            'refresh_token': 'ref-SECRET-x',
            'device_id': server.lastDeviceId,
          }, status);
          expect(
            await pair(),
            gives(ViewerPairingOutcome.server, status: status),
          );
        }
        expect(vault.writes, 0);
      });
    }

    final Map<String, Map<String, Object?> Function(String)> shapes =
        <String, Map<String, Object?> Function(String)>{
          'code 칸 없음': (String d) => <String, Object?>{
            'refresh_token': 'r',
            'device_id': d,
          },
          '모르는 code': (String d) => <String, Object?>{'code': 'X'},
          '리스 글자': (String d) => <String, Object?>{'code': 'LEASE_LOST'},
          '빈 code': (String d) => <String, Object?>{
            'code': '',
            'refresh_token': 'r',
            'device_id': d,
          },
          '소문자 code': (String d) => <String, Object?>{
            'code': 'pairing_ticket_invalid',
          },
          'code 수': (String d) => <String, Object?>{'code': 0},
          'code 거짓': (String d) => <String, Object?>{
            'code': false,
            'refresh_token': 'r',
            'device_id': d,
          },
          '토큰 없음': (String d) => <String, Object?>{
            'code': null,
            'device_id': d,
          },
          '토큰 수': (String d) => <String, Object?>{
            'code': null,
            'refresh_token': 7,
            'device_id': d,
          },
          '빈 토큰': (String d) => <String, Object?>{
            'code': null,
            'refresh_token': '',
            'device_id': d,
          },
          '토큰 빈칸': (String d) => <String, Object?>{
            'code': null,
            'refresh_token': 'a b',
            'device_id': d,
          },
          '토큰 줄바꿈': (String d) => <String, Object?>{
            'code': null,
            'refresh_token': 'a\n',
            'device_id': d,
          },
          '기기 없음': (String d) => <String, Object?>{
            'code': null,
            'refresh_token': 'r',
          },
          '다른 기기': (String d) => <String, Object?>{
            'code': null,
            'refresh_token': 'r',
            'device_id': '${d}x',
          },
          '기기 수': (String d) => <String, Object?>{
            'code': null,
            'refresh_token': 'r',
            'device_id': 1,
          },
        };
    shapes.forEach((String name, Map<String, Object?> Function(String) body) {
      test('200 · $name', () async {
        server.hook = (_) => FakeGoTrue.json(body(server.lastDeviceId));
        expect(await pair(), gives(ViewerPairingOutcome.server, status: 200));
        expect(vault.writes, 0);
      });
    });

    final Map<String, http.Response> raws = <String, http.Response>{
      'HTML(와이파이 로그인 쪽)': http.Response('<html></html>', 200),
      '빈 본문': http.Response('', 200),
      '배열': http.Response('[{"code":null}]', 200),
      'null': http.Response('null', 200),
      '글자': http.Response('"PAIRING_TICKET_INVALID"', 200),
      'UTF-8 아님': http.Response.bytes(<int>[0x7b, 0xff, 0x7d], 200),
    };
    raws.forEach((String name, http.Response res) {
      test('200 · $name', () async {
        server.hook = (_) => res;
        expect(await pair(), gives(ViewerPairingOutcome.server, status: 200));
      });
    });

    test('응답 = 늘 UTF-8(머리에 charset 이 없어도)', () async {
      server.hook = (http.Request r) => http.Response.bytes(
        utf8.encode(
          jsonEncode(<String, Object?>{
            'code': null,
            'refresh_token': 'ref-SECRET-0',
            'device_id': server.lastDeviceId,
            'note': '한글',
          }),
        ),
        200,
      );
      expect(await pair(), paired);
    });

    test('UTF-8 이 아니면 성공 칸이 다 있어도 판정이 아니다', () async {
      server.hook = (http.Request r) => http.Response.bytes(<int>[
        ...utf8.encode(
          '{"code":null,"refresh_token":"ref-SECRET-0",'
          '"device_id":"${server.lastDeviceId}","note":"',
        ),
        0xff,
        ...utf8.encode('"}'),
      ], 200);
      expect(await pair(), gives(ViewerPairingOutcome.server, status: 200));
      expect(vault.writes, 0);
    });

    test('다시 누르면 다시 묻는다(쥐고 있지 않는다)', () async {
      server.hook = (_) => http.Response('', 502);
      expect(await pair(), gives(ViewerPairingOutcome.server, status: 502));
      server.hook = null;
      expect(await pair(), paired);
    });
  });

  group('망 = 닿았는지 모른다', () {
    final Matcher network = gives(ViewerPairingOutcome.network);

    test('닿지 않음 — 다시 누르면 된다', () async {
      server.hook = (http.Request r) =>
          throw http.ClientException('닿지 않음 $fakeTicket', r.url);
      expect(await pair(), network);
      server.hook = null;
      expect(await pair(), paired);
    });

    final Map<String, PairHook> thrown = <String, PairHook>{
      'StateError': (_) => throw StateError('x'),
      'ArgumentError': (_) => throw ArgumentError('x'),
      'FormatException': (_) => throw const FormatException('x'),
      'TypeError': (_) => throw TypeError(),
    };
    thrown.forEach((String name, PairHook hook) {
      test('뜻밖의 던짐도 망이다($name)', () async {
        server.hook = hook;
        expect(await pair(), network);
      });
    });

    test('🔴 머리만 오고 본문이 멎어도 상한에서 끊는다 · 다음 부름은 된다', () async {
      final HandTimers timers = HandTimers(const Duration(seconds: 60));
      await timers.run(() async {
        server.stallBody = true;
        final Future<ViewerPairingResult> first = pair();
        await settle();
        expect(server.calls, hasLength(1));
        await timers.fireAll();
        expect(await first, network);
        await settle();
        expect(server.aborted, 1);
        server.stallBody = false;
        expect(await pair(), invalid, reason: '앞 부름이 닿아 티켓이 쓰였다');
      });
    });

    test('곧바로 던지는 클라이언트(async 아님)', () async {
      server.throwsSync = true;
      expect(await pair(), network);
    });

    test('본문을 받다 끊김', () async {
      server.cutBody = true;
      expect(await pair(), network);
    });

    test('응답을 잃음(서버는 성공) → 같은 QR = 무효 → 새 QR 로 된다(새 기기 id)', () async {
      server.dropNext = true;
      expect(await pair(), network);
      expect(server.devices, hasLength(1), reason: '서버에는 남았다');
      expect(vault.writes, 0);
      expect(await pair(), invalid, reason: '티켓은 이미 쓰였다');
      server.issue('ticket-SECRET-2');
      expect(await pair('ticket-SECRET-2'), paired);
      expect(server.devices, hasLength(2));
      expect(await session.deviceId(), server.devices.last);
    });

    test('스스로 다시 부르지 않는다', () async {
      server.hook = (http.Request r) => throw http.ClientException('망', r.url);
      await pair();
      expect(server.calls, hasLength(1));
    });

    test('상한(60초)을 넘기면 끊고 망 · 다음 부름은 된다', () async {
      final HandTimers timers = HandTimers(const Duration(seconds: 60));
      await timers.run(() async {
        server.gate = Completer<void>();
        final Future<ViewerPairingResult> first = pair();
        await settle();
        expect(server.inFlight, 1);
        expect(server.aborted, 0);
        await timers.fireAll();
        expect(await first, network);
        expect(server.aborted, 1, reason: '요청을 끊는다');
        server.gate = null;
        expect(await pair(), invalid, reason: '앞 부름이 닿아 티켓이 쓰였다');
      });
      expect(client.timeout, const Duration(seconds: 60));
    });

    test('상한은 바꿔 넣을 수 있다', () async {
      final ViewerPairingClient c = ViewerPairingClient(
        server,
        session,
        timeout: const Duration(milliseconds: 1),
      );
      server.gate = Completer<void>();
      expect(await pair(fakeTicket, c), network);
      server.gate = null;
    });

    test('제때 온 응답은 끊지 않는다', () async {
      await pair();
      await settle();
      expect(server.aborted, 0);
    });

    test('망이 끊긴 부름도 끊을 것이 없다', () async {
      server.hook = (http.Request r) => throw http.ClientException('망', r.url);
      await pair();
      await settle();
      expect(server.aborted, 0);
    });
  });

  group('우리 QR 이 아니다 = 부르지 않는다', () {
    final Map<String, (String, String, String)>
    wrong = <String, (String, String, String)>{
      '남의 주소': ('https://evil.example', fakePublicKey, fakeTicket),
      'http': (
        'http://secretrefsecretref00.supabase.co',
        fakePublicKey,
        fakeTicket,
      ),
      '주소 뒤 경로': ('$fakeProjectUrl/x', fakePublicKey, fakeTicket),
      '빈 주소': ('', fakePublicKey, fakeTicket),
      '비밀 키': (fakeProjectUrl, 'sb_secret_abcdefgh1', fakeTicket),
      'service_role': (
        fakeProjectUrl,
        'eyJhbGciOiJIUzI1NiJ9.${base64Url.encode(utf8.encode('{"role":"service_role"}')).replaceAll('=', '')}.x',
        fakeTicket,
      ),
      '빈 키': (fakeProjectUrl, '', fakeTicket),
      '빈 티켓': (fakeProjectUrl, fakePublicKey, ''),
      '티켓 빈칸': (fakeProjectUrl, fakePublicKey, 'a b'),
      '티켓 앞 빈칸': (fakeProjectUrl, fakePublicKey, ' a'),
      '티켓 줄바꿈': (fakeProjectUrl, fakePublicKey, 'a\n'),
      '티켓 한글': (fakeProjectUrl, fakePublicKey, '티켓'),
    };
    wrong.forEach((String name, (String, String, String) v) {
      test(name, () async {
        final ViewerPairingResult r = await client.pair(
          projectUrl: v.$1,
          publishableKey: v.$2,
          ticketNonce: v.$3,
          label: '아이폰',
        );
        expect(r, gives(ViewerPairingOutcome.notTicket));
        expect(server.calls, isEmpty);
        expect(vault.writes, 0);
      });
    });

    test('라벨이 비면 ArgumentError(부르는 쪽 잘못 · 값 0)', () async {
      for (final String label in <String>['', ' ', '\n\t', '\u0000']) {
        await expectLater(
          client.pair(
            projectUrl: fakeProjectUrl,
            publishableKey: fakePublicKey,
            ticketNonce: fakeTicket,
            label: label,
          ),
          throwsA(
            isA<ArgumentError>().having(
              (ArgumentError e) => '$e',
              '글자',
              isNot(contains('SECRET')),
            ),
          ),
        );
      }
      expect(server.calls, isEmpty);
      expect(await pair(), paired, reason: '다음 부름을 막지 않는다');
    });
  });

  group('같은 QR 을 거듭 읽는다', () {
    test('나가 있는 부름에는 함께 기다린다 — 부름 하나 · 쓰기 하나', () async {
      server.gate = Completer<void>();
      final List<Future<ViewerPairingResult>> all =
          <Future<ViewerPairingResult>>[pair(), pair(), pair()];
      await settle();
      expect(server.calls, hasLength(1));
      server.gate!.complete();
      expect(await Future.wait(all), everyElement(paired));
      expect(server.calls, hasLength(1));
      expect(vault.writes, 1);
    });

    test('함께 기다린 부름은 실패도 함께 받는다', () async {
      server
        ..gate = Completer<void>()
        ..hook = (_) => http.Response('', 503);
      final List<Future<ViewerPairingResult>> all =
          <Future<ViewerPairingResult>>[pair(), pair()];
      await settle();
      server.gate!.complete();
      expect(
        await Future.wait(all),
        everyElement(gives(ViewerPairingOutcome.server, status: 503)),
      );
      expect(server.calls, hasLength(1));
    });

    test('성공한 뒤 15초 — 부르지도 쓰지도 않고 성공', () async {
      await pair();
      expect(await pair(), paired);
      now = now.add(const Duration(milliseconds: 14999));
      expect(await pair(), paired);
      expect(server.calls, hasLength(1));
      expect(vault.writes, 1);
      expect(client.echo, const Duration(seconds: 15));
    });

    test('🔴 15초 뒤 — 서버에 다시 묻는다(쓴 티켓 = 무효 · 앞 세션은 그대로)', () async {
      await pair();
      final String before = vault.value!;
      now = now.add(const Duration(seconds: 15));
      expect(await pair(), invalid);
      expect(await pair(), invalid);
      expect(server.calls, hasLength(3));
      expect(vault.value, before);
      expect(await session.deviceId(), server.devices.single);
    });

    test('🔴 세션이 끝난 기기에 옛 QR 을 다시 대면 «성공»이 아니다', () async {
      await pair();
      expect(await session.accessToken(), isNotNull);
      auth.families.last.dead = true;
      now = now.add(const Duration(minutes: 1));
      expect(await pair(), invalid);
      server.issue('ticket-SECRET-2');
      expect(await pair('ticket-SECRET-2'), paired);
      expect(await session.accessToken(), isNotNull);
    });

    test('시계가 뒤로 돌아갔으면 다시 묻는다', () async {
      await pair();
      now = now.subtract(const Duration(milliseconds: 1));
      expect(await pair(), invalid);
    });

    test('15초는 갈아탄 때부터다(서버가 답한 때가 아니라)', () async {
      vault.writeThrows = true;
      await pair();
      now = now.add(const Duration(minutes: 14));
      vault.writeThrows = false;
      expect(await pair(), paired);
      now = now.add(const Duration(seconds: 14));
      expect(await pair(), paired);
      expect(server.calls, hasLength(1));
      now = now.add(const Duration(seconds: 1));
      expect(await pair(), invalid);
    });

    test('다른 클라이언트의 기본 시계로도 된다', () async {
      final ViewerPairingClient c = ViewerPairingClient(server, session);
      expect(await pair(fakeTicket, c), paired);
      expect(await pair(fakeTicket, c), paired);
      expect(server.calls, hasLength(1));
    });

    test('🔴 한 번 던져도(무작위 원천) 막히지 않는다 — 그 부름만 오류', () async {
      server.issue('ticket-SECRET-2', keep: true);
      final _BadRandom random = _BadRandom();
      final ViewerPairingClient c = make(random: random);
      await expectLater(pair(fakeTicket, c), throwsStateError);
      final Future<ViewerPairingResult> a = pair(fakeTicket, c);
      final Future<ViewerPairingResult> b = pair('ticket-SECRET-2', c);
      await expectLater(a, throwsStateError);
      await expectLater(b, throwsStateError);
      random.bad = false;
      expect(await pair(fakeTicket, c), paired);
      expect(await pair('ticket-SECRET-2', c), paired);
    });

    test('던진 부름 뒤에 같은 QR 을 다시 누르면 다시 한다(앞 오류를 되풀이하지 않는다)', () async {
      final _BadRandom random = _BadRandom();
      final ViewerPairingClient c = make(random: random);
      await expectLater(pair(fakeTicket, c), throwsStateError);
      random.bad = false;
      expect(await pair(fakeTicket, c), paired);
    });

    test('앞 부름이 던져도 기다리던 다른 QR 은 된다', () async {
      server.issue('ticket-SECRET-2', keep: true);
      final ViewerPairingClient c = make(random: _BadRandom(once: true));
      final Future<ViewerPairingResult> a = pair(fakeTicket, c);
      final Future<ViewerPairingResult> b = pair('ticket-SECRET-2', c);
      await expectLater(a, throwsStateError);
      expect(await b, paired);
      expect(server.calls, hasLength(1));
    });

    test('🔴 그 사이 회전한 토큰을 되돌리지 않는다', () async {
      await pair();
      await session.accessToken();
      await settle();
      expect(vault.refresh, 'ref-SECRET-f1-1');
      expect(await pair(), paired);
      expect(vault.refresh, 'ref-SECRET-f1-1');
      expect(await session.accessToken(forceRefresh: true), isNotNull);
    });

    test('🔴 그 사이 다른 길로 다시 페어링된 것을 되돌리지 않는다', () async {
      await pair();
      server.issue('ticket-SECRET-2');
      final ViewerPairingClient other = make();
      expect(await pair('ticket-SECRET-2', other), paired);
      final String device = (await session.deviceId())!;
      expect(await pair(), paired);
      expect(await session.deviceId(), device);
    });

    test('다른 QR 은 앞 부름이 끝난 뒤에 — 하나씩 · 차례대로', () async {
      server.issue('ticket-SECRET-2', keep: true);
      server.gate = Completer<void>();
      final Future<ViewerPairingResult> a = pair();
      final Future<ViewerPairingResult> b = pair('ticket-SECRET-2');
      await settle();
      expect(server.calls, hasLength(1));
      server.gate!.complete();
      server.gate = null;
      expect(await a, paired);
      expect(await b, paired);
      expect(server.maxInFlight, 1);
      expect(
        <Object?>[
          for (final Map<String, Object?> x in server.bodies)
            x['p_ticket_nonce'],
        ],
        <String>[fakeTicket, 'ticket-SECRET-2'],
      );
      expect(await session.deviceId(), server.devices.last);
    });

    test('앞 부름이 실패해도 뒤의 다른 QR 은 된다', () async {
      server.issue('ticket-SECRET-2', keep: true);
      server.gate = Completer<void>();
      final Future<ViewerPairingResult> a = pair('ticket-SECRET-9');
      final Future<ViewerPairingResult> b = pair('ticket-SECRET-2');
      server.gate!.complete();
      server.gate = null;
      expect(await a, invalid);
      expect(await b, paired);
    });

    test('셋이 섞여도 하나씩(앞 A · B 를 기다리는 A)', () async {
      server.issue('ticket-SECRET-2', keep: true);
      server.gate = Completer<void>();
      final Future<ViewerPairingResult> a = pair();
      final Future<ViewerPairingResult> b = pair('ticket-SECRET-2');
      final Future<ViewerPairingResult> a2 = pair();
      final Future<ViewerPairingResult> a3 = pair();
      server.gate!.complete();
      server.gate = null;
      expect(await a, paired);
      expect(await b, paired);
      expect(await a2, invalid, reason: '쥐고 있는 것은 마지막 하나(B)뿐 — A 는 이미 쓴 티켓');
      expect(await a3, invalid);
      expect(server.calls, hasLength(3));
    });

    test('앞 부름이 끝나도 나가 있는 뒤 부름을 잊지 않는다', () async {
      server.issue('ticket-SECRET-2', keep: true);
      final Completer<void> first = Completer<void>();
      final Completer<void> second = Completer<void>();
      server.gate = first;
      final Future<ViewerPairingResult> a = pair();
      final Future<ViewerPairingResult> b = pair('ticket-SECRET-2');
      await settle();
      server.gate = second;
      first.complete();
      expect(await a, paired);
      await settle();
      expect(server.calls, hasLength(2));
      final Future<ViewerPairingResult> b2 = pair('ticket-SECRET-2');
      await settle();
      expect(server.calls, hasLength(2), reason: '함께 기다린다');
      second.complete();
      server.gate = null;
      expect(await b, paired);
      expect(await b2, paired);
    });

    test('키가 다르면 다른 QR 이다', () async {
      await pair();
      final ViewerPairingResult r = await client.pair(
        projectUrl: fakeProjectUrl,
        publishableKey: '${fakePublicKey}x',
        ticketNonce: fakeTicket,
        label: '아이폰',
      );
      expect(r, invalid);
      expect(server.calls, hasLength(2));
    });

    test('나가 있는 부름도 — 티켓 글자가 같아도 키 · 주소가 다르면 함께 기다리지 않는다', () async {
      server.gate = Completer<void>();
      final Future<ViewerPairingResult> first = pair();
      final List<Future<ViewerPairingResult>> others =
          <Future<ViewerPairingResult>>[
            client.pair(
              projectUrl: fakeProjectUrl,
              publishableKey: '${fakePublicKey}x',
              ticketNonce: fakeTicket,
              label: '아이폰',
            ),
            client.pair(
              projectUrl: 'https://otherotherotherother.supabase.co',
              publishableKey: fakePublicKey,
              ticketNonce: fakeTicket,
              label: '아이폰',
            ),
          ];
      server.gate!.complete();
      server.gate = null;
      expect(await first, paired);
      expect(await Future.wait(others), everyElement(invalid));
      expect(server.calls, hasLength(3));
    });

    test('주소가 다르면 다른 QR 이다', () async {
      await pair();
      final ViewerPairingResult r = await client.pair(
        projectUrl: 'https://otherotherotherother.supabase.co',
        publishableKey: fakePublicKey,
        ticketNonce: fakeTicket,
        label: '아이폰',
      );
      expect(r, invalid);
      expect(server.calls.last.url.host, 'otherotherotherother.supabase.co');
    });
  });

  group('서버는 성공 · 보관소가 못 씀', () {
    final Matcher notStored = gives(ViewerPairingOutcome.vault);

    test('다시 누르면 쓰기만 다시 한다(함수를 부르지 않는다)', () async {
      vault.writeThrows = true;
      expect(await pair(), notStored);
      expect(await pair(), notStored);
      expect(await session.endpoint(), isNull);
      vault.writeThrows = false;
      expect(await pair(), paired);
      expect(server.calls, hasLength(1));
      expect(vault.writes, 3);
      expect(await session.deviceId(), server.devices.single);
      expect(await session.accessToken(), isNotNull);
      expect(await pair(), paired);
      expect(vault.writes, greaterThanOrEqualTo(3));
      expect(server.calls, hasLength(1));
    });

    test('쥐고 있는 동안 = 서버가 답한 때부터 15분', () async {
      vault.writeThrows = true;
      expect(await pair(), notStored);
      now = now.add(const Duration(minutes: 15, milliseconds: -1));
      expect(await pair(), notStored, reason: '다시 못 써도 때를 다시 재지 않는다');
      now = now.add(const Duration(milliseconds: 1));
      vault.writeThrows = false;
      expect(await pair(), invalid, reason: '버리고 서버에 묻는다');
      expect(await pair(), invalid);
      expect(await session.endpoint(), isNull);
      expect(client.hold, const Duration(minutes: 15));
    });

    test('시계가 뒤로 돌아갔으면 버리고 묻는다', () async {
      vault.writeThrows = true;
      expect(await pair(), notStored);
      vault.writeThrows = false;
      now = now.subtract(const Duration(milliseconds: 1));
      expect(await pair(), invalid);
      now = now.add(const Duration(milliseconds: 1));
      expect(await pair(), invalid, reason: '버린 것은 되살아나지 않는다');
    });

    test('🔴 몇 시간 뒤 — 그 사이 폐기된 한 벌로 살아 있는 앞 페어링을 덮지 않는다', () async {
      expect(await pair(), paired);
      final String device = (await session.deviceId())!;
      server.issue('ticket-SECRET-2');
      vault.writeThrows = true;
      expect(await pair('ticket-SECRET-2'), notStored);
      vault.writeThrows = false;
      auth.families.last.dead = true; // 운영 폰이 폐기했다.
      now = now.add(const Duration(hours: 3));
      expect(await pair('ticket-SECRET-2'), invalid);
      expect(await session.deviceId(), device);
      expect(await session.accessToken(forceRefresh: true), isNotNull);
    });

    test('🔴 늦게 끝난 쓰기로 갈아탄 세션이 끝난 뒤 — 같은 QR 이 «성공»이 아니다', () async {
      final HandTimers timers = HandTimers(const Duration(seconds: 10));
      await timers.run(() async {
        vault.writeGate = Completer<void>();
        final Future<ViewerPairingResult> first = pair();
        await settle();
        await timers.fireAll();
        expect(await first, notStored);
        vault.writeGate!.complete();
        vault.writeGate = null;
        await settle();
        auth.families.last.dead = true;
        now = now.add(const Duration(hours: 1));
        expect(await pair(), invalid);
        expect(await session.accessToken(), isNull);
      });
    });

    test('앞 페어링은 그대로 산다', () async {
      await pair();
      server.issue('ticket-SECRET-2');
      vault.writeThrows = true;
      expect(await pair('ticket-SECRET-2'), notStored);
      expect(await session.deviceId(), server.devices.first);
      expect(await session.accessToken(), isNotNull);
    });

    test('다른 QR 로 성공하면 앞의 못 쓴 것은 잊는다', () async {
      vault.writeThrows = true;
      expect(await pair(), notStored);
      vault.writeThrows = false;
      server.issue('ticket-SECRET-2');
      expect(await pair('ticket-SECRET-2'), paired);
      expect(await pair(), invalid, reason: '이미 쓴 티켓');
      expect(await session.deviceId(), server.devices.last);
    });

    test('다른 QR 이 거절돼도 못 쓴 것은 쥐고 있다', () async {
      vault.writeThrows = true;
      expect(await pair(), notStored);
      vault.writeThrows = false;
      expect(await pair('ticket-SECRET-9'), invalid);
      expect(await pair(), paired);
      expect(server.calls, hasLength(2));
    });

    test('나란히 누르면 쓰기도 하나', () async {
      vault.writeThrows = true;
      expect(await pair(), notStored);
      vault
        ..writeThrows = false
        ..writeGate = Completer<void>();
      final List<Future<ViewerPairingResult>> all =
          <Future<ViewerPairingResult>>[pair(), pair()];
      await settle();
      vault.writeGate!.complete();
      expect(await Future.wait(all), everyElement(paired));
      expect(vault.writes, 2);
    });

    test('상한(10초)을 넘긴 쓰기가 늦게 끝나면 — 다시 눌러도 되돌리지 않는다', () async {
      final HandTimers timers = HandTimers(const Duration(seconds: 10));
      await timers.run(() async {
        vault.writeGate = Completer<void>();
        final Future<ViewerPairingResult> first = pair();
        await settle();
        await timers.fireAll();
        expect(await first, notStored);
        vault.writeGate!.complete();
        vault.writeGate = null;
        await settle();
        expect(await session.accessToken(), isNotNull, reason: '늦게 갈아탔다');
        await settle();
        expect(vault.refresh, 'ref-SECRET-f1-1', reason: '회전했다');
        expect(await pair(), paired);
        expect(vault.refresh, 'ref-SECRET-f1-1');
        expect(server.calls, hasLength(1));
      });
    });
  });

  group('값이 새지 않는다', () {
    test('결과 · 오류의 글자에 토큰 · 티켓 · 주소 · 키 · 기기 id 0', () async {
      final List<String> said = <String>[];
      Future<void> say(Future<ViewerPairingResult> f) async {
        final ViewerPairingResult r = await f;
        said.add('$r ${r.reasonCode} ${r.outcome} ${r.statusCode}');
      }

      vault.writeThrows = true;
      await say(pair());
      vault.writeThrows = false;
      await say(pair());
      await say(pair('ticket-SECRET-9'));
      server.hook = (http.Request r) =>
          throw http.ClientException('$fakeTicket ${r.url}', r.url);
      await say(pair('ticket-SECRET-9'));
      server.hook = (_) => http.Response(fakeTicket, 500);
      await say(pair('ticket-SECRET-9'));
      await say(
        client.pair(
          projectUrl: fakeTicket,
          publishableKey: fakePublicKey,
          ticketNonce: fakeTicket,
          label: 'x',
        ),
      );
      said.add('$client');
      expect(said, hasLength(7));
      final String all = said.join('\n').toLowerCase();
      for (final String secret in <String>[
        ...fakeAuthSecrets,
        'ticket-secret',
        server.devices.first,
      ]) {
        expect(all, isNot(contains(secret)), reason: secret);
      }
    });

    test('결과 글자 = 갈래와 상태뿐', () async {
      expect('${await pair()}', 'ViewerPairingResult(paired)');
      server.hook = (_) => http.Response('', 502);
      expect(
        '${await pair('ticket-SECRET-9')}',
        'ViewerPairingResult(server · 502)',
      );
    });

    test('보관소에 쓰는 글자에 티켓이 없다', () async {
      await pair();
      expect(vault.value, isNot(contains('ticket-SECRET')));
    });
  });

  test('결과 갈래 — 여덟', () {
    expect(ViewerPairingOutcome.values, hasLength(8));
  });

  test('무작위 400판 — 성공이라 한 것은 산 세션이고 · 실패는 앞 세션을 건드리지 않는다', () async {
    final Map<String, int> seen = <String, int>{};
    void saw(String k) => seen[k] = (seen[k] ?? 0) + 1;
    for (int seed = 0; seed < 400; seed++) {
      final Random random = Random(seed);
      final FakeGoTrue a = FakeGoTrue();
      final FakeViewerPair s = FakeViewerPair(a);
      final FakeVault v = FakeVault();
      final ViewerAuthSession ses = ViewerAuthSession(s, v);
      DateTime at = DateTime.utc(2026, 12, 1);
      final ViewerPairingClient c = ViewerPairingClient(
        s,
        ses,
        random: Random(seed),
        clock: () => at,
      );
      String ticket = '';
      String? held; // 서버는 성공했는데 못 쓴 QR.
      for (int step = 0; step < 12; step++) {
        if (ticket.isEmpty || random.nextInt(3) == 0) {
          ticket = 'ticket-SECRET-$step';
          s.issue(ticket);
        }
        v.writeThrows = random.nextInt(4) == 0;
        s
          ..dropNext = random.nextInt(5) == 0
          ..hook = random.nextInt(6) == 0
              ? (http.Request r) => throw http.ClientException('망', r.url)
              : random.nextInt(6) == 0
              ? (_) => http.Response('', 503)
              : null;
        at = at.add(Duration(seconds: random.nextInt(12)));
        final String? before = await ses.deviceId();
        final int made = s.devices.length;
        final int asked = s.calls.length;
        final ViewerPairingResult r = await pair(ticket, c);
        saw(r.outcome.name);
        final String? after = await ses.deviceId();
        if (s.devices.length > made) saw('서버 성공');
        switch (r.outcome) {
          case ViewerPairingOutcome.paired:
            if (s.calls.length == asked) saw('부르지 않은 성공');
            expect(after, isNotNull);
            expect(s.devices, contains(after));
            expect(v.value, contains(after!));
            held = null;
          case ViewerPairingOutcome.vault:
            expect(after, before);
            held = ticket;
          case ViewerPairingOutcome.ticketInvalid:
            expect(after, before);
            expect(ticket, isNot(held), reason: '쥐고 있는 QR 은 묻지 않는다');
          case ViewerPairingOutcome.network:
            if (s.devices.length > made) saw('응답 잃은 성공');
            expect(after, before);
          case ViewerPairingOutcome.server:
            expect(after, before);
          case ViewerPairingOutcome.ticketExpired ||
              ViewerPairingOutcome.deviceNotEligible ||
              ViewerPairingOutcome.notTicket:
            fail('seed $seed: ${r.outcome}');
        }
        v.writeThrows = false;
        s
          ..hook = null
          ..dropNext = false;
        if (after != null && random.nextBool()) {
          expect(
            await ses.accessToken(forceRefresh: random.nextBool()),
            isNotNull,
          );
          await settle();
          saw('토큰');
        }
      }
      expect(a.reuses, 0, reason: 'seed $seed');
      expect(s.maxInFlight, 1, reason: 'seed $seed');
      final Set<String> ids = s.devices.toSet();
      expect(ids, hasLength(s.devices.length), reason: '기기 id 겹침 0');
    }
    for (final String k in <String>[
      'paired',
      'vault',
      'ticketInvalid',
      'network',
      'server',
      '서버 성공',
      '부르지 않은 성공',
      '응답 잃은 성공',
      '토큰',
    ]) {
      expect(seen[k] ?? 0, greaterThan(50), reason: '$k = ${seen[k]}');
    }
  });
}

/// 던지는 무작위 원천.
final class _BadRandom implements Random {
  _BadRandom({this.once = false});

  final Random _real = Random(3);
  bool bad = true;

  /// 한 번만 던진다.
  final bool once;

  @override
  int nextInt(int max) {
    if (!bad) return _real.nextInt(max);
    bad = !once;
    throw StateError('원천');
  }

  @override
  bool nextBool() => _real.nextBool();

  @override
  double nextDouble() => _real.nextDouble();
}
