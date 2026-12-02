// C-77 뷰어 페어링 글자 — QR 페이로드 쓰기 · 읽기 · V-01 글자 카탈로그 — 01 §53
// (🆕 계약 v1.45 · 발주자 위임 2026-11-14 — 권고대로 · K391~ · 01 §8 미결 291 · 156 · 247 · 13 §8 R312).
//
// 정의: 「QR 페이로드 = 판 1 한 줄 · 쓰기와 읽기가 같은 꼴만 받는다 · URL 꼴 아님 · 비밀 키 · service_role 은 둘 다 거절 · 값은 문자열로
//        새지 않는다 · V-01 글자 = 카탈로그 한 벌(코드마다 문장 · 등급 · 모르는 코드도 문장 · 표본과 같은 글자)」.
//   ① 판 · 표본 ② 왕복 ③ 꼴(URL 아님 · 글자 고정) ④ 쓰기 거절 ⑤ 읽기 거절 ⑥ 비밀 키 · service_role ⑦ 값이 새지 않음
//   ⑧ 주소 · 키 꼴 = 두 앱 원문 ⑨ 거절 사전 ⑩ 카탈로그 전수 ⑪ 표본 = 카탈로그 ⑫ 말하지 않을 것 ⑬ 사본 0 · 조립 0.

import 'dart:convert';
import 'dart:io';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';

import 'c00_support.dart';

// 🔴 전부 가짜(꼴만 흉내 낸다) — 키 글자는 이어 붙여 짓는다.
const String _ref = 'abcdefghijklmnopqrst';
const String _url = 'https://$_ref.supabase.co';
const String _pub = 'sb_${'publishable'}_FAKEfake_-12';
const String _secret = 'sb_${'secret'}_FAKEfake_-12';
const String _nonce = 'FAKE-nonce_FAKE-nonce_FAKE-nonce_0123456789';

String _b64(Object? o) =>
    base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');

String _jwt(Object? body) =>
    '${_b64(<String, Object?>{'alg': 'HS256'})}.${_b64(body)}.FAKEsig';

String _jwtRole(String role) => _jwt(<String, Object?>{'role': role});

PairingQrOutcome _of({
  String url = _url,
  String key = _pub,
  String nonce = _nonce,
}) => PairingQrPayload.of(
  projectUrl: url,
  publishableKey: key,
  ticketNonce: nonce,
);

String _line({
  String magic = 'AAQ-VIEWER-PAIR',
  String version = '1',
  String ref = _ref,
  String key = _pub,
  String nonce = _nonce,
}) => <String>[magic, version, ref, key, nonce].join('|');

Map<String, Object?> _env(String path) =>
    jsonDecode(readFixture(path)) as Map<String, Object?>;

PairingVm _vm(String path) => PairingVm.fromJson(
  ((_env(path)['rows']! as List<Object?>).single! as Map<String, Object?>)
      .cast<String, dynamic>(),
);

String _repoFile(String rel) =>
    File('${repoRoot.path}/$rel').readAsStringSync();

/// 카탈로그가 문장을 따로 둔 코드 전부 → 등급.
const Map<String, UiLevel> _levels = <String, UiLevel>{
  PairingRpcResultCodes.ticketInvalid: UiLevel.act,
  PairingRpcResultCodes.ticketExpired: UiLevel.act,
  PairingRpcResultCodes.deviceNotEligible: UiLevel.blocked,
  OnboardingResultCodes.pairingTokenRevoked: UiLevel.blocked,
  PairingQrResultCodes.notRecognized: UiLevel.act,
  PairingQrResultCodes.versionUnsupported: UiLevel.act,
  PairingQrResultCodes.invalid: UiLevel.act,
  SupabaseInputResultCodes.empty: UiLevel.act,
  SupabaseInputResultCodes.whitespace: UiLevel.act,
  SupabaseInputResultCodes.notProjectUrl: UiLevel.act,
  SupabaseInputResultCodes.notPublishableKey: UiLevel.act,
  SupabaseInputResultCodes.secretKey: UiLevel.blocked,
  SupabaseInputResultCodes.serviceRoleKey: UiLevel.blocked,
  SupabaseTimeResultCodes.network: UiLevel.watch,
  SupabaseTimeResultCodes.server: UiLevel.watch,
  SupabaseTimeResultCodes.badResponse: UiLevel.watch,
  SupabaseTimeResultCodes.unauthorized: UiLevel.act,
  SupabaseAuthResultCodes.rateLimited: UiLevel.watch,
  SupabaseAuthResultCodes.vault: UiLevel.act,
};

/// 결과를 알 수 없는 코드(클레임이 서버에 닿았을 수 있다).
const Set<String> _unsure = <String>{
  SupabaseTimeResultCodes.network,
  SupabaseTimeResultCodes.server,
  SupabaseTimeResultCodes.badResponse,
};

void main() {
  group('C-77 뷰어 페어링 글자 (01 §53)', () {
    // 🔵 v1.46(01 §54) — 판 글자 · 수 고정 = 최신 창 시험(C-78 ①)만 · 여기는 «1.45.0 이상 · 403 이상 · 봉투 판 = 계약 판».
    test('C-77 ① 판 · 표본 — 1.45.0 이상 · 403 이상 · 봉투 판 = 계약 판', () {
      expect(
        int.parse(contractVersion.split('.')[1]),
        greaterThanOrEqualTo(45),
      );
      expect(FixturePaths.all.length, greaterThanOrEqualTo(403));
      expect(allFixtureFilesOnDisk().length, FixturePaths.all.length);
      for (final String path in FixturePaths.all) {
        final Map<String, Object?> meta =
            _env(path)['meta']! as Map<String, Object?>;
        expect(meta['contract_version'], contractVersion, reason: path);
      }
    });

    test('C-77 ② 왕복 — 쓴 글자를 읽으면 같은 값 · 읽은 것을 쓰면 같은 글자', () {
      final Map<String, PairingQrOutcome> made = <String, PairingQrOutcome>{
        'publishable': _of(),
        'anon JWT': _of(key: _jwtRole('anon')),
        '끝 /': _of(url: '$_url/'),
        'ref 16': _of(url: 'https://${'a' * 16}.supabase.co'),
        'ref 40': _of(url: 'https://${'9' * 40}.supabase.co'),
        '논스 22': _of(nonce: 'A' * 22),
        '논스 128': _of(nonce: '-' * 128),
      };
      made.forEach((String name, PairingQrOutcome o) {
        expect(o.reasonCode, isNull, reason: name);
        final PairingQrPayload p = o.payload!;
        final PairingQrOutcome back = PairingQrPayload.read(p.encode());
        expect(back.reasonCode, isNull, reason: name);
        expect(back.payload!.projectUrl, p.projectUrl, reason: name);
        expect(back.payload!.publishableKey, p.publishableKey, reason: name);
        expect(back.payload!.ticketNonce, p.ticketNonce, reason: name);
        expect(back.payload!.encode(), p.encode(), reason: name);
      });
      final PairingQrPayload p = _of(url: '$_url/').payload!;
      expect(p.projectUrl, _url);
      expect(p.publishableKey, _pub);
      expect(p.ticketNonce, _nonce);
    });

    test('C-77 ③ 꼴 — 판 1 글자 고정 · 한 줄 · URL · 스킴 꼴 아님', () {
      final String text = _of().payload!.encode();
      expect(text, _line());
      expect(PairingQrPayload.magic, 'AAQ-VIEWER-PAIR');
      expect(PairingQrPayload.version, 1);
      expect(PairingQrPayload.maxLength, 2953);
      expect(text, isNot(contains('://')));
      expect(text, isNot(contains(':')));
      expect(text, isNot(contains('supabase.co')));
      expect(text, matches(RegExp(r'^[\x21-\x7e]+$')));
      expect(Uri.tryParse(text)?.hasScheme ?? false, isFalse);
    });

    test('C-77 ④ 쓰기 거절 — 주소 · 키 · 논스 꼴(던지지 않고 코드만)', () {
      final Map<String, (PairingQrOutcome, String)> bad =
          <String, (PairingQrOutcome, String)>{
            for (final String u in <String>[
              '',
              'http://$_ref.supabase.co',
              'https://$_ref.supabase.co/x',
              'https://$_ref.supabase.co//',
              'https://$_ref.supabase.co.evil.test',
              'https://$_ref.supabase.com',
              'https://evil.test/$_ref.supabase.co',
              'https://${'a' * 15}.supabase.co',
              'https://${'a' * 41}.supabase.co',
              'https://${_ref.toUpperCase()}.supabase.co',
              ' $_url',
              '$_url\n',
            ])
              '주소 «$u»': (_of(url: u), SupabaseInputResultCodes.notProjectUrl),
            for (final String k in <String>[
              '',
              'sb_${'publishable'}_short',
              '$_pub\n',
              ' $_pub',
              '$_pub|x',
              'eyJ',
              'eyJ.x.y',
              _jwt(<String, Object?>{'role': 'authenticated'}),
              _jwt(<String, Object?>{'role': 1}),
              _jwt(<Object?>['anon']),
              '${_jwtRole('anon')}|x',
              '${_jwtRole('anon')}.x',
            ])
              '키 «$k»': (
                _of(key: k),
                SupabaseInputResultCodes.notPublishableKey,
              ),
            for (final String n in <String>[
              '',
              'A' * 21,
              'A' * 129,
              '${'A' * 30}|',
              '${'A' * 30}=',
              '${'A' * 30}\n',
              '${'A' * 30} ',
            ])
              '논스 «$n»': (_of(nonce: n), PairingQrResultCodes.invalid),
          };
      bad.forEach((String name, (PairingQrOutcome, String) v) {
        expect(v.$1.payload, isNull, reason: name);
        expect(v.$1.reasonCode, v.$2, reason: name);
      });
      // QR 한 장에 담기지 않는 글자는 짓지 않는다 — 딱 맞는 길이는 된다(쓰기 · 읽기 둘 다).
      String keyFor(int total) {
        final String k = 'sb_${'publishable'}_';
        return k + 'k' * (total - _line(key: k).length);
      }

      for (final int total in <int>[2952, 2953]) {
        expect(_line(key: keyFor(total)), hasLength(total));
        expect(_of(key: keyFor(total)).payload, isNotNull, reason: '$total');
        expect(
          PairingQrPayload.read(_line(key: keyFor(total))).payload,
          isNotNull,
          reason: '$total',
        );
      }
      expect(_of(key: keyFor(2954)).payload, isNull);
      expect(_of(key: keyFor(2954)).reasonCode, PairingQrResultCodes.invalid);
      expect(
        PairingQrPayload.read(_line(key: keyFor(2954))).reasonCode,
        PairingQrResultCodes.notRecognized,
      );
    });

    test('C-77 ⑤ 읽기 거절 — 남의 QR · 모르는 판 · 깨진 꼴 · 다듬지 않음', () {
      final Map<String, String> bad = <String, String>{
        '': PairingQrResultCodes.notRecognized,
        'https://example.test': PairingQrResultCodes.notRecognized,
        '{"id":"xt-1","nonce":"$_nonce"}': PairingQrResultCodes.notRecognized,
        _line(magic: 'aaq-viewer-pair'): PairingQrResultCodes.notRecognized,
        _line(magic: 'AAQ-VIEWER-PAIRX'): PairingQrResultCodes.notRecognized,
        ' ${_line()}': PairingQrResultCodes.notRecognized,
        'x' * 2954: PairingQrResultCodes.notRecognized,
        'AAQ-VIEWER-PAIR': PairingQrResultCodes.invalid,
        'AAQ-VIEWER-PAIR|': PairingQrResultCodes.invalid,
        _line(version: '01'): PairingQrResultCodes.invalid,
        _line(version: '0'): PairingQrResultCodes.invalid,
        _line(version: '1.0'): PairingQrResultCodes.invalid,
        _line(version: ' 1'): PairingQrResultCodes.invalid,
        _line(version: '10000'): PairingQrResultCodes.invalid,
        _line(version: '2'): PairingQrResultCodes.versionUnsupported,
        _line(version: '10'): PairingQrResultCodes.versionUnsupported,
        'AAQ-VIEWER-PAIR|2': PairingQrResultCodes.versionUnsupported,
        'AAQ-VIEWER-PAIR|9999|a|b': PairingQrResultCodes.versionUnsupported,
        'AAQ-VIEWER-PAIR|1|$_ref|$_pub': PairingQrResultCodes.invalid,
        '${_line()}|': PairingQrResultCodes.invalid,
        '${_line()}\n': PairingQrResultCodes.invalid,
        '${_line()} ': PairingQrResultCodes.invalid,
        _line(nonce: 'A' * 21): PairingQrResultCodes.invalid,
        _line(ref: ''): SupabaseInputResultCodes.notProjectUrl,
        _line(ref: 'a' * 15): SupabaseInputResultCodes.notProjectUrl,
        _line(ref: 'evil.test/aaaaaaaaaaaaaaaa'):
            SupabaseInputResultCodes.notProjectUrl,
        _line(ref: 'evil.test#aaaaaaaaaaaaaaaa'):
            SupabaseInputResultCodes.notProjectUrl,
        _line(key: ''): SupabaseInputResultCodes.notPublishableKey,
        _line(key: ' $_pub'): SupabaseInputResultCodes.notPublishableKey,
        _line(key: '$_pub '): SupabaseInputResultCodes.notPublishableKey,
        _line(ref: ' $_ref'): SupabaseInputResultCodes.notProjectUrl,
        _line(ref: '$_ref '): SupabaseInputResultCodes.notProjectUrl,
        _line(key: 'abc'): SupabaseInputResultCodes.notPublishableKey,
      };
      bad.forEach((String text, String code) {
        final PairingQrOutcome o = PairingQrPayload.read(text);
        expect(o.payload, isNull, reason: text);
        expect(o.reasonCode, code, reason: text);
      });
    });

    test('C-77 ⑥ 🔴 비밀 키 · service_role — 쓰기 · 읽기 둘 다 따로 짚어 거절', () {
      for (final (String key, String code) in <(String, String)>[
        (_secret, SupabaseInputResultCodes.secretKey),
        ('sb_${'secret'}_', SupabaseInputResultCodes.secretKey),
        (_jwtRole('service_role'), SupabaseInputResultCodes.serviceRoleKey),
      ]) {
        for (final PairingQrOutcome o in <PairingQrOutcome>[
          _of(key: key),
          PairingQrPayload.read(_line(key: key)),
        ]) {
          expect(o.payload, isNull);
          expect(o.reasonCode, code);
        }
      }
    });

    test('C-77 ⑦ 🔴 값이 새지 않는다 — toString · JSON · 던짐 0', () {
      final PairingQrOutcome ok = _of();
      final PairingQrOutcome no = _of(key: _secret);
      for (final String s in <String>['$ok', '$no', '${ok.payload}']) {
        for (final String v in <String>[_ref, _pub, _secret, _nonce]) {
          expect(s, isNot(contains(v)));
        }
      }
      expect('${ok.payload}', 'PairingQrPayload(…)');
      expect('$ok', 'PairingQrOutcome(OK)');
      expect('$no', 'PairingQrOutcome(SUPABASE_SECRET_KEY_REJECTED)');
      final String src = stripComments(
        _repoFile('packages/domain_contracts/lib/src/pairing_qr_payload.dart'),
      );
      for (final String no in <String>[
        'throw',
        'toJson',
        'print(',
        'log(',
        'FormatException(',
      ]) {
        expect(src, isNot(contains(no)), reason: no);
      }
      // 픽스처 · 표본에 페이로드 0(v1.16 K27 · v1.20 K15).
      for (final String path in FixturePaths.all) {
        expect(
          readFixture(path),
          isNot(contains(PairingQrPayload.magic)),
          reason: path,
        );
      }
    });

    test('C-77 ⑧ 주소 · 공개 키 · 논스 꼴 = 운영 폰 · 뷰어 · X1 원문과 같은 글자', () {
      final String mine = _repoFile(
        'packages/domain_contracts/lib/src/pairing_qr_payload.dart',
      );
      for (final String shape in <String>[
        r"r'^https://([a-z0-9]{16,40})\.supabase\.co/?$'",
        r"r'^sb_publishable_[A-Za-z0-9_-]{8,}$'",
      ]) {
        for (final String rel in <String>[
          'packages/data_sync/lib/src/supabase/supabase_server_time.dart',
          'packages/read_model_client/lib/src/supabase/viewer_auth_session.dart',
        ]) {
          expect(_repoFile(rel), contains(shape), reason: rel);
        }
        expect(mine, contains(shape));
      }
      const String nonce = r"RegExp(r'^[A-Za-z0-9_-]{22,128}$')";
      expect(mine, contains(nonce));
      expect(
        _repoFile(
          'packages/core_engine/lib/src/migration/transfer_ticket.dart',
        ),
        contains(nonce),
      );
    });

    test('C-77 ⑨ 거절 사전 — 3 · 도메인 등재 · 다른 사전과 서로소 · 글자 꼴', () {
      expect(PairingQrResultCodes.values, <String>{
        'PAIRING_QR_NOT_RECOGNIZED',
        'PAIRING_QR_VERSION_UNSUPPORTED',
        'PAIRING_QR_INVALID',
      });
      expect(
        ContractCodes.byDomain['pairing_qr_result'],
        PairingQrResultCodes.values,
      );
      for (final String c in PairingQrResultCodes.values) {
        expect(ContractCodes.domainsOf(c), hasLength(1), reason: c);
        expect(c, matches(RegExp(r'^PAIRING_QR_[A-Z_]+$')));
      }
      expect(
        PairingQrResultCodes.values.intersection(PairingRpcResultCodes.values),
        isEmpty,
      );
    });

    test('C-77 ⑩ 카탈로그 — 코드마다 문장 · 등급 · 코드 원문 · 링크 0 · 모르는 코드도 문장', () {
      _levels.forEach((String code, UiLevel level) {
        final PairingResult r = ViewerPairingText.failed(code);
        expect(r.level, level, reason: code);
        expect(r.reasonCode, code);
        expect(r.nextLink, isNull, reason: code);
        expect(r.headline, isNotEmpty, reason: code);
        expect(r.headline, isNot(ViewerPairingText.unknown), reason: code);
      });
      // 페어링 사전 둘은 전부 문장이 있다(새 코드를 더하면 여기서 멈춘다).
      expect(_levels.keys, containsAll(PairingRpcResultCodes.values));
      expect(_levels.keys, containsAll(PairingQrResultCodes.values));
      expect(_levels.keys, containsAll(SupabaseInputResultCodes.values));
      for (final String code in <String>['', 'NEW_CODE', 'P0001']) {
        final PairingResult r = ViewerPairingText.failed(code);
        expect(r.headline, ViewerPairingText.unknown);
        expect(r.level, UiLevel.act);
        expect(r.reasonCode, code);
        expect(r.nextLink, isNull);
      }
      // 티켓 셋 · QR 셋은 서로 다른 문장이다(조치가 다르다).
      final List<String> apart = <String>[
        for (final String c in <String>{
          ...PairingRpcResultCodes.values,
          ...PairingQrResultCodes.values,
          OnboardingResultCodes.pairingTokenRevoked,
          ..._unsure.difference(<String>{SupabaseTimeResultCodes.badResponse}),
          SupabaseTimeResultCodes.unauthorized,
          SupabaseAuthResultCodes.rateLimited,
          SupabaseAuthResultCodes.vault,
          SupabaseInputResultCodes.secretKey,
        })
          ViewerPairingText.failed(c).headline,
      ];
      expect(apart.toSet(), hasLength(apart.length));
      expect(
        ViewerPairingText.failed(SupabaseInputResultCodes.secretKey).headline,
        contains('비밀 키'),
      );
      expect(
        ViewerPairingText.failed(PairingRpcResultCodes.ticketExpired).headline,
        contains('유효 시간'),
      );
      expect(
        ViewerPairingText.failed(PairingQrResultCodes.versionUnsupported)
            .headline,
        contains('최신'),
      );
      expect(
        ViewerPairingText.failed(SupabaseInputResultCodes.notProjectUrl)
            .headline,
        ViewerPairingText.failed(PairingQrResultCodes.invalid).headline,
      );
    });

    test('C-77 ⑩-2 페어링 클라이언트 갈래 → 코드 — 실패 일곱 모두 문장이 있다', () {
      // 🔴 짝 짓기(갈래 → 코드)는 조립 카드 몫 — 여기는 그 코드들에 문장이 있는지와 갈래 목록이 그대로인지만 본다.
      const Map<String, String> codes = <String, String>{
        'ticketInvalid': PairingRpcResultCodes.ticketInvalid,
        'ticketExpired': PairingRpcResultCodes.ticketExpired,
        'deviceNotEligible': PairingRpcResultCodes.deviceNotEligible,
        'notTicket': PairingQrResultCodes.invalid,
        'network': SupabaseTimeResultCodes.network,
        'server': SupabaseTimeResultCodes.badResponse,
        'vault': SupabaseAuthResultCodes.vault,
      };
      final String src = stripComments(
        _repoFile(
          'packages/read_model_client/lib/src/supabase/viewer_pairing_client.dart',
        ),
      );
      final String body = RegExp(r'enum ViewerPairingOutcome \{([^}]*)\}')
          .firstMatch(src)!
          .group(1)!;
      final Set<String> names = body
          .split(',')
          .map((String s) => s.trim())
          .where((String s) => s.isNotEmpty)
          .toSet();
      expect(names, <String>{'paired', ...codes.keys});
      for (final String code in codes.values) {
        expect(
          ViewerPairingText.failed(code).headline,
          isNot(ViewerPairingText.unknown),
          reason: code,
        );
      }
    });

    test('C-77 ⑪ 표본 = 카탈로그 — 스캔 전 · 성공 · 폐기(글자 · 등급 · 링크)', () {
      final PairingVm waiting = _vm(FixturePaths.m8PairingWaiting);
      expect(waiting.headline, ViewerPairingText.waiting);
      final PairingVm ok = _vm(FixturePaths.m8PairingOk);
      expect(ok.headline, ViewerPairingText.title);
      expect(ok.result, ViewerPairingText.ok());
      final PairingVm fail = _vm(FixturePaths.m8PairingFail);
      expect(fail.headline, ViewerPairingText.title);
      expect(
        fail.result,
        ViewerPairingText.failed(OnboardingResultCodes.pairingTokenRevoked),
      );
      expect(
        ViewerPairingText.ok().nextLink!.deepLink,
        AppRoutes.holdingsOverview,
      );
    });

    test('C-77 ⑫ 🔴 말하지 않을 것 — 모르는 결과를 «연결 안 됨»이라 하지 않음 · 값 · 수치 0', () {
      for (final String code in _unsure) {
        final String h = ViewerPairingText.failed(code).headline;
        expect(h, contains('결과를 확인하지 못했습니다'), reason: code);
        expect(h, isNot(contains('연결되지 않았')), reason: code);
      }
      // 같은 QR 먼저 · 무효면 새 QR — 페어링 클라이언트(13 §8 R311)가 하는 일 그대로(곧바로 새 QR = 쓰지 않는 기기 행이 남는다).
      for (final String code in <String>{
        ..._unsure,
        SupabaseAuthResultCodes.rateLimited,
        SupabaseAuthResultCodes.vault,
      }) {
        final String h = ViewerPairingText.failed(code).headline;
        expect(
          h,
          endsWith(
            '같은 QR 코드를 다시 비추십시오. 쓸 수 없는 코드라고 나오면 운영 폰에서 QR 코드를 새로 띄워 비추십시오.',
          ),
          reason: code,
        );
      }
      // 무효 · 만료 · 깨진 꼴은 같은 QR 을 다시 비춰도 같다 — 새 QR 만.
      for (final String code in <String>{
        PairingRpcResultCodes.ticketInvalid,
        PairingRpcResultCodes.ticketExpired,
        PairingQrResultCodes.invalid,
      }) {
        final String h = ViewerPairingText.failed(code).headline;
        expect(h, endsWith('운영 폰에서 QR 코드를 새로 띄워 비추십시오.'), reason: code);
        expect(h, isNot(contains('같은 QR')), reason: code);
      }
      expect(
        ViewerPairingText.failed(PairingRpcResultCodes.ticketInvalid).headline,
        startsWith('쓸 수 없는'),
      );
      for (final String h in <String>[
        ViewerPairingText.waiting,
        ViewerPairingText.title,
        ViewerPairingText.connected,
        ViewerPairingText.nextLabel,
        ViewerPairingText.unknown,
        for (final String c in _levels.keys)
          ViewerPairingText.failed(c).headline,
      ]) {
        expect(h, isNot(matches(RegExp(r'[0-9]'))), reason: h);
        expect(h, isNot(contains('http')), reason: h);
        expect(h.trim(), h, reason: h);
        expect(h, isNot(contains('\n')), reason: h);
      }
    });

    test('C-77 ⑬ 사본 0 · 조립 0 — 앱 · 화면 · 엔진 코드에 이 글자가 없다', () {
      final List<String> texts = <String>[
        ViewerPairingText.waiting,
        ViewerPairingText.connected,
        for (final String c in _levels.keys)
          ViewerPairingText.failed(c).headline,
        PairingQrPayload.magic,
      ];
      final List<String> hits = <String>[];
      for (final String base in <String>['packages', 'apps']) {
        for (final FileSystemEntity pkg in Directory(
          '${repoRoot.path}/$base',
        ).listSync()) {
          if (pkg is! Directory) continue;
          final String name = pkg.uri.pathSegments
              .where((String s) => s.isNotEmpty)
              .last;
          final Directory lib = Directory('${pkg.path}/lib');
          if (name == 'domain_contracts' || !lib.existsSync()) continue;
          for (final File f
              in lib
                  .listSync(recursive: true)
                  .whereType<File>()
                  .where((File f) => f.path.endsWith('.dart'))) {
            final String src = f.readAsStringSync();
            for (final String t in texts) {
              if (src.contains(t)) hits.add('$name: $t');
            }
          }
        }
      }
      expect(hits, isEmpty);
    });
  });
}
