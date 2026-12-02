// 🆕 미결 247 ⓑ — M9 S06 뷰어 페어링 동작 operator 판(설계 13 §8 R323) — 실 클라이언트(`SupabasePairingRpc`) + 가짜 HTTP.
//
// ① 발급 = 생체 한 번 → 서버 한 번 → 티켓을 메모리에 쥔다 · 결과 = 엔진 글자(표본 ar_s06_01) · 만료 = 서버 시각
// ② 🔴 망 앞 관문 차례 = 인자 → 티켓 수명(운영 설정) → 기기 id · 리스 → 생체 — 걸리면 망 0(생체 앞 갈래는 생체도 0)
// ③ 🔴 옛 티켓 = 새 발급을 보내기 전에 버린다(서버가 바꿔 넣었을 수 있다) · 실패면 티켓 0 · 만료(신뢰 시각) = 버림
// ④ 실패 옮김 = 엔진 갈래(닿지 못함 = 표본 ar_s06_02 · 읽지 못함 · 로그인 · 연결 값 + 입력 코드) · 거부 = 서버 코드 원문
// ⑤ 폐기 = 생체 0 · 성공 = 표본 ar_s06_04 · 🔴 답을 잃음 = «확인하지 못했다» · 기기 자격 = 코드 원문 · 리스 없음 = 망 0
// ⑥ 겹쳐 누름 = 발급 하나 · 폐기 기기마다 하나
// ⑦ 설정 동작 판 = 처리기 없음 → 구현 없음 그대로 · 있으면 결과를 남겨 `watch` 로 다시 준다
// ⑧ 🔴 결과 · 기록에 논스 · QR 글자 · 주소 · 키 0

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:app_operator_android/app/operator_pairing.dart';
import 'package:app_operator_android/app/operator_settings_actions.dart';
import 'package:app_operator_android/secret/secret_handoff.dart';
import 'package:broker_gateway/broker_gateway.dart'
    show KisCredentials, KisRestClient;
import 'package:core_engine/core_engine.dart'
    show DevicePairingTexts, PairingCallFailure, pairingIssueResultOf;
import 'package:core_engine/testing.dart' show MemorySecretVault;
import 'package:data_sync/data_sync.dart'
    show PairingTicket, SupabaseAuth, SupabasePairingRpc;
import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

final String _ref = 'm' * 12 + '5' * 8;
final String _url = 'https://$_ref.supabase.co';
final String _pub = 'sb_${'publishable'}_${'W' * 12}${'6' * 10}';
const String _exp = '2026-12-08T00:15:00+00:00';
final DateTime _expUtc = DateTime.utc(2026, 12, 8, 0, 15);

class _Clock implements Clock {
  @override
  DateTime nowUtc() => DateTime.utc(2026, 12, 8);
}

http.Response _row(Object? code, Object? epoch, Object? exp) => http.Response(
  jsonEncode(<Object>[
    <String, Object?>{'code': code, 'epoch': epoch, 'expires_at': exp},
  ]),
  200,
);

class _Rig {
  _Rig({
    this.ttl = 15,
    this.device = 'dev-op',
    this.epoch = 7,
    Map<String, String>? vault,
  }) : vault = MemorySecretVault(
         vault ??
             <String, String>{
               'supabase.project_url': _url,
               'supabase.publishable_key': _pub,
               'supabase.refresh_token': 'ref-${'R' * 12}',
             },
       );

  int? ttl;
  String? device;
  int epoch;
  bool biometric = true;
  Error? biometricThrows;
  final MemorySecretVault vault;

  int confirms = 0;
  Completer<void>? gate;
  final List<http.Request> rpc = <http.Request>[];
  http.Response Function(http.Request r, int i) reply =
      (http.Request r, int i) => r.url.path.endsWith('pairing_revoke')
      ? _row(null, 7, null)
      : _row(null, 7, _exp);

  late final http.Client net = MockClient((http.Request r) async {
    if (r.url.path.startsWith('/auth/')) {
      return http.Response(
        jsonEncode(<String, Object?>{
          'access_token': 'acc-${'T' * 10}',
          'expires_in': 3600,
          'refresh_token': 'ref-${'R' * 12}-n',
          'user': <String, Object?>{'id': 'uid-1'},
        }),
        200,
      );
    }
    rpc.add(r);
    final Completer<void>? g = gate;
    if (g != null) await g.future;
    return reply(r, rpc.length - 1);
  });

  late final OperatorPairing pairing = OperatorPairing(
    rpc: SupabasePairingRpc(
      net,
      vault,
      SupabaseAuth(net, vault, clock: _Clock()),
    ),
    deviceId: () => device,
    epoch: () => epoch,
    ticketTtlMinutes: ttl,
    confirm: () async {
      confirms++;
      final Error? t = biometricThrows;
      if (t != null) throw t;
      return biometric;
    },
  );

  Future<ActionResult> issue([String run = 'ar-1']) =>
      pairing.issue(run, const <String, String>{});

  Future<ActionResult> revoke([
    String target = 'dev-vw',
    String run = 'ar-2',
  ]) => pairing.revoke(run, <String, String>{'device_id': target});

  List<Map<String, Object?>> get bodies => <Map<String, Object?>>[
    for (final http.Request r in rpc)
      jsonDecode(r.body) as Map<String, Object?>,
  ];
}

Map<String, Object?> _fx(String runId) {
  // 표본 = 계약 패키지(앱 시험은 앱 폴더에서 돈다).
  final Map<String, Object?> env = jsonDecode(
    _readFixture('m9/device_action_results.json'),
  ) as Map<String, Object?>;
  return (env['rows']! as List<Object?>)
      .cast<Map<String, Object?>>()
      .firstWhere((Map<String, Object?> r) => r['action_run_id'] == runId);
}

String _readFixture(String rel) =>
    File('../../packages/domain_contracts/fixtures/$rel').readAsStringSync();

void _like(ActionResult r, String fixture) {
  final Map<String, Object?> fx = _fx(fixture);
  expect(
    (r.id.wire, r.level.wire, r.headline, r.reasonCode, r.retryable),
    (fx['id'], fx['level'], fx['headline'], fx['reason_code'], fx['retryable']),
  );
}

void main() {
  group('① 발급', () {
    test('생체 한 번 → 서버 한 번 → 티켓을 쥔다 · 결과 = 표본 ar_s06_01(서버 만료 한국 시각)', () async {
      final _Rig rig = _Rig();
      final ActionResult r = await rig.issue();
      _like(r, 'ar_s06_01');
      expect(r.actionRunId, 'ar-1');
      expect(rig.confirms, 1);
      expect(rig.rpc.single.url.path, '/rest/v1/rpc/pairing_ticket_issue');
      expect(rig.bodies.single['p_ticket_ttl_minutes'], 15);
      expect(rig.bodies.single['p_device_id'], 'dev-op');
      expect(rig.bodies.single['p_epoch'], 7);
      final PairingTicket t = rig.pairing.ticket.value!;
      expect(t.expiresAtUtc, _expUtc);
      // 서버에 간 것 = 해시 하나(평문 0 · 해시가 논스의 sha256 인지는 data_sync 시험이 본다).
      expect(
        rig.bodies.single['p_ticket_nonce_hash'],
        matches(r'^[0-9a-f]{64}$'),
      );
      expect(rig.rpc.single.body, isNot(contains(t.payload.ticketNonce)));
      // QR 글자 = 계약 읽기 함수가 되읽는다.
      expect(
        PairingQrPayload.read(t.payload.encode()).payload!.ticketNonce,
        t.payload.ticketNonce,
      );
    });

    test('🔴 만료(신뢰 시각) = 버린다 · 만료 앞 = 그대로 · clear = 버린다', () async {
      final _Rig rig = _Rig();
      await rig.issue();
      final PairingTicket t = rig.pairing.ticket.value!;
      expect(
        rig.pairing.liveAt(_expUtc.subtract(const Duration(seconds: 1))),
        same(t),
      );
      expect(rig.pairing.ticket.value, same(t));
      expect(rig.pairing.liveAt(_expUtc), isNull);
      expect(rig.pairing.ticket.value, isNull);
      await rig.issue();
      expect(rig.pairing.ticket.value, isNotNull);
      rig.pairing.clear();
      expect(rig.pairing.ticket.value, isNull);
      expect(rig.pairing.liveAt(DateTime.utc(2026, 12, 8)), isNull);
    });
  });

  group('② 망 앞 관문', () {
    test('🔴 인자 {} 아님 = 오류 · 망 · 생체 0', () async {
      final _Rig rig = _Rig();
      await expectLater(
        rig.pairing.issue('ar', const <String, String>{'x': '1'}),
        throwsArgumentError,
      );
      expect((rig.confirms, rig.rpc.length), (0, 0));
    });

    test(
      '🔴 티켓 수명 못 읽음 · 받는 범위 밖 = noTicketTtl · 생체 · 망 0 · 경계 1 · 60 = 보낸다',
      () async {
        for (final int? bad in <int?>[
          null,
          PairingTicketLimits.ttlMinutesMin - 1,
          PairingTicketLimits.ttlMinutesMax + 1,
        ]) {
          final _Rig rig = _Rig(ttl: bad);
          final ActionResult r = await rig.issue();
          expect(r.headline, DevicePairingTexts.issueNoTtl, reason: '$bad');
          expect(r.level, UiLevel.blocked);
          expect((rig.confirms, rig.rpc.length), (0, 0));
        }
        for (final int ok in <int>[
          PairingTicketLimits.ttlMinutesMin,
          PairingTicketLimits.ttlMinutesMax,
        ]) {
          final _Rig rig = _Rig(ttl: ok);
          expect((await rig.issue()).level, UiLevel.ok);
          expect(rig.bodies.single['p_ticket_ttl_minutes'], ok);
        }
      },
    );

    test('🔴 기기 id 없음 · 리스 epoch 0 = noLease · 생체 · 망 0', () async {
      for (final _Rig rig in <_Rig>[_Rig(device: null), _Rig(epoch: 0)]) {
        final ActionResult r = await rig.issue();
        expect(
          r.headline,
          pairingIssueResultOf(
            actionRunId: 'x',
            failure: PairingCallFailure.noLease,
          ).headline,
        );
        expect((rig.confirms, rig.rpc.length), (0, 0));
        final ActionResult v = await rig.revoke();
        expect(v.headline, DevicePairingTexts.noLease('연결을 끊지 않았습니다'));
        expect(rig.rpc, isEmpty);
      }
    });

    test('🔴 생체 거절 · 던짐 = 표본 ar_s06_03 · 망 0 · 쥔 티켓 그대로', () async {
      final _Rig rig = _Rig();
      await rig.issue();
      final PairingTicket held = rig.pairing.ticket.value!;
      rig.biometric = false;
      _like(await rig.issue(), 'ar_s06_03');
      rig.biometric = true;
      rig.biometricThrows = StateError('no sensor');
      _like(await rig.issue(), 'ar_s06_03');
      expect(rig.rpc.length, 1);
      expect(rig.pairing.ticket.value, same(held));
    });
  });

  group('③ 옛 티켓', () {
    test('🔴 새 발급을 보내기 전에 버린다 · 실패 = 티켓 0 · 성공 = 새 티켓', () async {
      final _Rig rig = _Rig();
      await rig.issue();
      final PairingTicket first = rig.pairing.ticket.value!;
      PairingTicket? seen = first;
      rig.gate = Completer<void>();
      final Future<ActionResult> second = rig.issue('ar-2');
      while (rig.rpc.length < 2) {
        await Future<void>.delayed(Duration.zero);
      }
      seen = rig.pairing.ticket.value;
      expect(seen, isNull, reason: '보내는 동안 옛 QR 을 보이지 않는다');
      rig.gate!.complete();
      rig.gate = null;
      await second;
      final PairingTicket now = rig.pairing.ticket.value!;
      expect(now, isNot(same(first)));
      expect(now.payload.ticketNonce, isNot(first.payload.ticketNonce));

      rig.reply = (http.Request r, int i) => http.Response('{}', 503);
      await rig.issue('ar-3');
      expect(rig.pairing.ticket.value, isNull);
    });
  });

  group('④ 실패 옮김', () {
    test('닿지 못함(5xx · 망) = 표본 ar_s06_02 · 읽지 못함 · 로그인 · 거부 코드 원문', () async {
      final _Rig rig = _Rig()
        ..reply = (http.Request r, int i) => http.Response('{}', 503);
      _like(await rig.issue(), 'ar_s06_02');
      rig.reply = (http.Request r, int i) => throw http.ClientException('x');
      _like(await rig.issue(), 'ar_s06_02');
      rig.reply = (http.Request r, int i) => http.Response('nope', 200);
      expect((await rig.issue()).headline, DevicePairingTexts.issueUnreadable);
      rig.reply = (http.Request r, int i) => http.Response('{}', 401);
      expect(
        (await rig.issue()).headline,
        DevicePairingTexts.notSignedIn('QR 을 만들지 않았습니다'),
      );
      for (final String code in <String>[
        LeaseRpcResultCodes.lost,
        LeaseRpcResultCodes.deviceNotEligible,
        PairingRpcResultCodes.ticketInvalid,
      ]) {
        rig.reply = (http.Request r, int i) => _row(code, 8, null);
        final ActionResult x = await rig.issue();
        expect((x.reasonCode, x.level), (code, UiLevel.blocked));
        expect(rig.pairing.ticket.value, isNull);
      }
    });

    test('연결 값 없음 = notConfigured · QR 꼴 아님 = 입력 코드 · 망 0', () async {
      final _Rig none = _Rig(vault: <String, String>{});
      final ActionResult a = await none.issue();
      expect(
        (a.headline, a.reasonCode),
        (DevicePairingTexts.notConfigured('QR 을 만들지 않았습니다'), null),
      );
      expect(none.rpc, isEmpty);
      final String head = base64Url
          .encode(utf8.encode('{"alg":"HS256"}'))
          .replaceAll('=', '');
      final String claims = base64Url
          .encode(utf8.encode('{"role":"anon"}'))
          .replaceAll('=', '');
      final _Rig odd = _Rig(
        vault: <String, String>{
          'supabase.project_url': _url,
          'supabase.publishable_key': '$head.$claims.ab+cd==',
          'supabase.refresh_token': 'ref-${'R' * 12}',
        },
      );
      final ActionResult b = await odd.issue();
      expect(b.reasonCode, SupabaseInputResultCodes.notPublishableKey);
      expect(b.level, UiLevel.blocked);
      expect(odd.rpc, isEmpty);
    });
  });

  group('⑤ 폐기', () {
    test('생체 0 · 성공 = 표본 ar_s06_04 · 인자 = 계약 · 쥔 티켓 그대로', () async {
      final _Rig rig = _Rig();
      await rig.issue();
      final PairingTicket held = rig.pairing.ticket.value!;
      final int before = rig.confirms;
      final ActionResult r = await rig.revoke();
      _like(r, 'ar_s06_04');
      expect(rig.confirms, before);
      expect(rig.rpc.last.url.path, '/rest/v1/rpc/pairing_revoke');
      expect(rig.bodies.last, <String, Object?>{
        'p_device_id': 'dev-op',
        'p_epoch': 7,
        'p_target_device_id': 'dev-vw',
      });
      expect(rig.pairing.ticket.value, same(held));
    });

    test('🔴 답을 잃음 = «확인하지 못했다»(WATCH) · 기기 자격 · 리스 = 코드 원문', () async {
      final _Rig rig = _Rig()
        ..reply = (http.Request r, int i) => http.Response('{}', 502);
      ActionResult r = await rig.revoke();
      expect(
        (r.level, r.headline, r.reasonCode),
        (UiLevel.watch, DevicePairingTexts.revokeUnknown, null),
      );
      rig.reply = (http.Request r, int i) => http.Response('[]', 200);
      r = await rig.revoke();
      expect(r.headline, DevicePairingTexts.revokeUnknown);
      for (final String code in <String>[
        PairingRpcResultCodes.deviceNotEligible,
        LeaseRpcResultCodes.lost,
        LeaseRpcResultCodes.deviceNotEligible,
      ]) {
        rig.reply = (http.Request r, int i) => _row(code, 7, null);
        r = await rig.revoke();
        expect((r.reasonCode, r.level), (code, UiLevel.blocked));
      }
    });

    test('🔴 인자 = {device_id} 하나(빈 값 · 다른 키 · 더 붙음 = 오류 · 망 0)', () async {
      final _Rig rig = _Rig();
      for (final Map<String, String> bad in <Map<String, String>>[
        const <String, String>{},
        const <String, String>{'device_id': ''},
        const <String, String>{'device_id': '  '},
        const <String, String>{'target': 'dev-vw'},
        const <String, String>{'device_id': 'dev-vw', 'x': '1'},
      ]) {
        await expectLater(rig.pairing.revoke('ar', bad), throwsArgumentError);
      }
      expect(rig.rpc, isEmpty);
    });
  });

  group('⑥ 겹쳐 누름', () {
    test('발급 = 생체 · 서버 하나 · 같은 결과 · 끝나면 다시 누를 수 있다', () async {
      final _Rig rig = _Rig()..gate = Completer<void>();
      final Future<ActionResult> a = rig.issue('ar-a');
      final Future<ActionResult> b = rig.issue('ar-b');
      while (rig.rpc.isEmpty) {
        await Future<void>.delayed(Duration.zero);
      }
      rig.gate!.complete();
      rig.gate = null;
      final ActionResult ra = await a;
      final ActionResult rb = await b;
      expect(identical(ra, rb), isTrue);
      expect((rig.confirms, rig.rpc.length), (1, 1));
      await rig.issue('ar-c');
      expect((rig.confirms, rig.rpc.length), (2, 2));
    });

    test('폐기 = 기기마다 하나', () async {
      final _Rig rig = _Rig()..gate = Completer<void>();
      final Future<ActionResult> a = rig.revoke('dev-vw');
      final Future<ActionResult> b = rig.revoke('dev-vw');
      final Future<ActionResult> c = rig.revoke('dev-vw2');
      while (rig.rpc.length < 2) {
        await Future<void>.delayed(Duration.zero);
      }
      rig.gate!.complete();
      rig.gate = null;
      expect(identical(await a, await b), isTrue);
      await c;
      expect(rig.rpc.length, 2);
      expect(
        rig.bodies
            .map((Map<String, Object?> b) => b['p_target_device_id'])
            .toSet(),
        <String>{'dev-vw', 'dev-vw2'},
      );
      await rig.revoke('dev-vw');
      expect(rig.rpc.length, 3);
    });
  });

  group('⑦ 설정 동작 판', () {
    OperatorSettingsActions acts(OperatorPairing? p) => OperatorSettingsActions(
      secrets: SecretHandoff(),
      vault: MemorySecretVault(),
      clientOf: (KisCredentials c) => KisRestClient(
        MockClient((http.Request r) async => http.Response('{}', 500)),
        c,
        environment: c.environment,
      ),
      clock: _Clock(),
      pairing: p,
    );

    test('처리기 없음 = 구현 없음 그대로(두 동작)', () async {
      final OperatorSettingsActions a = acts(null);
      await expectLater(
        a.run(SettingsActionId.devicePairingTicketCreate),
        throwsUnsupportedError,
      );
      await expectLater(
        a.run(
          SettingsActionId.deviceTokenRevoke,
          args: const <String, String>{'device_id': 'dev-vw'},
        ),
        throwsUnsupportedError,
      );
    });

    test('있으면 결과를 남겨 watch 로 다시 준다 · 인자 오류 = 그대로', () async {
      final _Rig rig = _Rig();
      final OperatorSettingsActions a = acts(rig.pairing);
      final ActionResult issued = await a.run(
        SettingsActionId.devicePairingTicketCreate,
      );
      expect(issued.id, SettingsActionId.devicePairingTicketCreate);
      expect(issued.actionRunId, startsWith('ar_op_'));
      expect(await a.watch(issued.actionRunId).single, issued);
      final ActionResult revoked = await a.run(
        SettingsActionId.deviceTokenRevoke,
        args: const <String, String>{'device_id': 'dev-vw'},
      );
      expect(revoked.id, SettingsActionId.deviceTokenRevoke);
      expect(revoked.level, UiLevel.ok);
      expect(await a.watch(revoked.actionRunId).single, revoked);
      await expectLater(
        a.run(SettingsActionId.deviceTokenRevoke),
        throwsArgumentError,
      );
      await expectLater(
        a.run(
          SettingsActionId.devicePairingTicketCreate,
          args: const <String, String>{'x': '1'},
        ),
        throwsArgumentError,
      );
    });
  });

  group('⑧ 값이 새지 않는다', () {
    test('🔴 결과의 글자 · toString 에 논스 · QR 글자 · 주소 · 키 · 토큰 0', () async {
      final _Rig rig = _Rig();
      final List<ActionResult> all = <ActionResult>[await rig.issue()];
      final PairingTicket t = rig.pairing.ticket.value!;
      all.add(await rig.revoke());
      rig.reply = (http.Request r, int i) => http.Response('{}', 503);
      all
        ..add(await rig.issue())
        ..add(await rig.revoke());
      for (final ActionResult r in all) {
        final String s = '${r.headline} · $r · ${jsonEncode(r.toJson())}';
        for (final String secret in <String>[
          t.payload.ticketNonce,
          t.payload.encode(),
          _ref,
          _pub,
          'acc-',
          'ref-',
        ]) {
          expect(s, isNot(contains(secret)));
        }
      }
      expect(rig.pairing.ticket.value, isNull);
    });
  });
}
