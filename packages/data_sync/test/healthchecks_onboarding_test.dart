// 🆕 R307 — 온보딩 o_10 healthchecks.io 연결 · o_09 시험 알림 왕복(계약 v1.48 01 §56 · 표본 `m8/onboarding_healthchecks_results` ·
// `m8/onboarding_notify_results`).
//
// 🔵 잡는 것: ① 실패 종류 13 = 계약 사전 1:1(`wire`) ② 표본 18줄 = 엔진 결과(등급 · 글자 · 사유 코드 · 재시도) 그대로
//    ③ 입력 꼴(빈 칸 → 빈칸 · 따옴표 → API key → Ping key) = 망 0 ④ o_10 = 붙여 넣은 키로만(진짜 금고 읽기 · 쓰기 0) · 차례
//    (목록 → 시험 · 잡 체크 만들기 → 첫 신호 → 멈춤) · 🔴 읽기 통과 뒤 쓰기 거절 = 읽기 전용 키 · 핑 404 = 키 거절
//    ⑤ o_09 보내기 = 연동 0 이면 망에 더 가지 않는다 · 체크 다시 만들기(연동 `*`) → `/fail` ⑥ 받음 확인 = 성공 핑 → 멈춤
//    ⑦ 🔴 키 값 = 결과 · 문자열 어디에도 0.
// 🔴 시험 키 · uuid 는 이어 붙여 만든다(저장소에 키 꼴 리터럴 0 · 실 healthchecks 호출 0).

import 'dart:convert';
import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:core_engine/testing.dart';
import 'package:data_sync/data_sync.dart';
import 'package:domain_contracts/domain_contracts.dart'
    show
        HealthchecksInputResultCodes,
        HealthchecksResultCodes,
        NotifyTestResultCodes,
        OperatingMode,
        RunMode,
        UiLevel;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

final String _apiKey = 'ak${'R' * 15}${'3' * 15}';
final String _pingKey = 'pk${'Q' * 10}${'7' * 10}';
final String _otherPing = 'pk${'Z' * 10}${'5' * 10}';

String _uuidOf(int i) =>
    '${'a' * 7}$i-${'b' * 4}-4${'c' * 3}-8${'d' * 3}-${'e' * 12}';

final WatchdogCheckSpec _test = onboardingTestCheckSpec(
  RunMode.simInternal,
  OperatingMode.autoTrade,
);
final List<WatchdogCheckSpec> _jobs = <WatchdogCheckSpec>[
  WatchdogCheckSpec(
    slug: 'sim-auto-kr_order',
    grace: const Duration(minutes: 60),
    cron: '10 9 * * 1-5',
    tags: const <String>['sim', 'auto'],
  ),
  WatchdogCheckSpec(
    slug: 'sim-auto-daily_data',
    grace: const Duration(minutes: 30),
    cron: '0 7 * * 1-5',
    tags: const <String>['sim', 'auto'],
  ),
];

/// 가짜 healthchecks(핑 · 관리 API) — 상태를 쥐고 부른 차례를 [log] 에 적는다.
class _Hc {
  _Hc({
    this.channels = 2,
    this.readOnly = false,
    this.limit = 20,
    this.listStatus = 200,
    this.createStatus,
    this.down = false,
  });

  int channels;
  final bool readOnly;
  final int limit;
  int listStatus;
  final int? createStatus;
  final bool down;

  /// 슬러그 → (uuid · 상태).
  final Map<String, ({String uuid, String status})> checks =
      <String, ({String uuid, String status})>{};
  final List<String> log = <String>[];
  final List<http.Request> requests = <http.Request>[];

  Map<String, Object?> _row(String slug) => <String, Object?>{
    'name': slug,
    'slug': slug,
    'tags': '',
    'grace': 60,
    'status': checks[slug]!.status,
    'started': false,
    'last_ping': null,
    'next_ping': null,
    if (!readOnly) 'uuid': checks[slug]!.uuid,
    if (readOnly) 'unique_key': 'f' * 40,
  };

  http.Response _json(Object body, [int code = 200]) =>
      http.Response(jsonEncode(body), code);

  Future<http.Response> handle(http.Request r) async {
    requests.add(r);
    if (down) throw http.ClientException('망 끊김');
    final List<String> seg = r.url.pathSegments
        .where((String s) => s.isNotEmpty)
        .toList();
    if (r.url.host == 'hc-ping.com') {
      final String key = seg[0];
      final String slug = seg[1];
      final String st = seg.length > 2 ? seg[2] : 'success';
      log.add('PING $slug $st');
      if (key != _pingKey || !checks.containsKey(slug)) {
        return http.Response('not found', 404);
      }
      final String uuid = checks[slug]!.uuid;
      checks[slug] = (uuid: uuid, status: st == 'fail' ? 'down' : 'up');
      return http.Response('OK', 200);
    }
    if (r.headers['X-Api-Key'] != _apiKey) {
      return http.Response('wrong api key', 401);
    }
    if (r.method == 'GET' && seg.last == 'channels') {
      log.add('CHANNELS');
      return _json(<String, Object?>{
        'channels': <Object?>[
          for (int i = 0; i < channels; i++)
            <String, Object?>{'id': _uuidOf(i), 'name': 'c$i', 'kind': 'email'},
        ],
      });
    }
    if (r.method == 'GET' && seg.last == 'checks') {
      final String? slug = r.url.queryParameters['slug'];
      log.add(slug == null ? 'LIST' : 'FIND $slug');
      if (listStatus != 200) return http.Response('x', listStatus);
      return _json(<String, Object?>{
        'checks': <Object?>[
          for (final String s in checks.keys)
            if (slug == null || s == slug) _row(s),
        ],
      });
    }
    if (r.method == 'POST' && seg.last == 'checks') {
      final Map<String, Object?> body =
          jsonDecode(r.body) as Map<String, Object?>;
      final String slug = body['slug']! as String;
      log.add('ENSURE $slug');
      expect(body['channels'], '*');
      expect(body['unique'], <Object?>['slug']);
      if (readOnly) return http.Response('wrong api key', 401);
      if (createStatus != null) return http.Response('x', createStatus!);
      final bool exists = checks.containsKey(slug);
      if (!exists && checks.length >= limit) {
        return http.Response('limit', 403);
      }
      if (!exists) {
        checks[slug] = (uuid: _uuidOf(checks.length), status: 'new');
      }
      return _json(_row(slug), exists ? 200 : 201);
    }
    if (r.method == 'POST' && seg.last == 'pause') {
      if (readOnly) return http.Response('wrong api key', 401);
      final String slug = checks.entries
          .singleWhere(
            (MapEntry<String, ({String uuid, String status})> e) =>
                e.value.uuid == seg[seg.length - 2],
          )
          .key;
      log.add('PAUSE $slug');
      checks[slug] = (uuid: checks[slug]!.uuid, status: 'paused');
      return _json(_row(slug));
    }
    return http.Response('?', 500);
  }
}

class _Rig {
  _Rig(this.hc, {Map<String, String>? stored})
    : vault = MemorySecretVault(stored ?? <String, String>{});

  final _Hc hc;
  final MemorySecretVault vault;
  final List<Duration> slept = <Duration>[];

  late final HealthchecksOnboarding flow = HealthchecksOnboarding(
    MockClient(hc.handle),
    vault,
    timeout: const Duration(milliseconds: 200),
    sleep: (Duration d) async => slept.add(d),
  );

  Future<HealthchecksOnboardingOutcome> connect({String? api, String? ping}) =>
      flow.connect(
        apiKey: api ?? _apiKey,
        pingKey: ping ?? _pingKey,
        testCheck: _test,
        checks: _jobs,
      );
}

Map<String, String> get _stored => <String, String>{
  'healthchecks.api_key': _apiKey,
  'healthchecks.ping_key': _pingKey,
};

List<Map<String, Object?>> _fixture(String name) =>
    ((jsonDecode(
              File('../domain_contracts/fixtures/m8/$name.json')
                  .readAsStringSync(),
            ) as Map<String, Object?>)['rows']!
            as List<Object?>)
        .cast<Map<String, Object?>>();

HealthchecksErrorKind _kindOf(String code) => HealthchecksErrorKind.values
    .singleWhere((HealthchecksErrorKind k) => k.wire == code);

void _same(HealthchecksOnboardingOutcome got, Map<String, Object?> row) {
  final String why = '${row['action_run_id']}';
  expect(got.level.wire, row['level'], reason: why);
  expect(got.headline, row['headline'], reason: why);
  expect(got.reasonCode, row['reason_code'], reason: why);
  expect(got.retryable, row['retryable'], reason: why);
}

/// 🔴 결과에 키 값이 없다.
void _clean(HealthchecksOnboardingOutcome o) {
  for (final String v in <String>[_apiKey, _pingKey, _otherPing]) {
    expect(o.headline, isNot(contains(v)));
    expect('${o.reasonCode}', isNot(contains(v)));
  }
}

void main() {
  group('계약 대조(01 §56 K456)', () {
    test('실패 종류 13 → `HealthchecksResultCodes`(전수 · 1:1 · 이름 ≠ 엔진)', () {
      const Map<HealthchecksErrorKind, String>
      table = <HealthchecksErrorKind, String>{
        HealthchecksErrorKind.missingKey: HealthchecksResultCodes.keyMissing,
        HealthchecksErrorKind.badSlug: HealthchecksResultCodes.slugInvalid,
        HealthchecksErrorKind.unknownCheck:
            HealthchecksResultCodes.checkUnknown,
        HealthchecksErrorKind.ambiguousSlug:
            HealthchecksResultCodes.slugAmbiguous,
        HealthchecksErrorKind.rateLimited: HealthchecksResultCodes.rateLimited,
        HealthchecksErrorKind.badRequest: HealthchecksResultCodes.badRequest,
        HealthchecksErrorKind.unauthorized:
            HealthchecksResultCodes.unauthorized,
        HealthchecksErrorKind.readOnlyKey: HealthchecksResultCodes.readOnlyKey,
        HealthchecksErrorKind.refusedPause:
            HealthchecksResultCodes.pauseRefused,
        HealthchecksErrorKind.checkLimit: HealthchecksResultCodes.checkLimit,
        HealthchecksErrorKind.server: HealthchecksResultCodes.serverError,
        HealthchecksErrorKind.network: HealthchecksResultCodes.network,
        HealthchecksErrorKind.badResponse: HealthchecksResultCodes.badResponse,
      };
      expect(table.keys.toList(), HealthchecksErrorKind.values);
      for (final HealthchecksErrorKind k in HealthchecksErrorKind.values) {
        expect(k.wire, table[k], reason: k.name);
      }
      expect(table.values.toSet(), HealthchecksResultCodes.values);
    });

    test('🔴 표본 `_healthchecks_results` 12줄 = o_10 결과 그대로', () {
      final List<Map<String, Object?>> rows = _fixture(
        'onboarding_healthchecks_results',
      );
      expect(rows, hasLength(12));
      for (final Map<String, Object?> r in rows) {
        final String? code = r['reason_code'] as String?;
        final HealthchecksOnboardingOutcome got = code == null
            ? kHealthchecksConnected
            : HealthchecksInputResultCodes.values.contains(code)
            ? healthchecksInputOutcome(code)
            : healthchecksFailureOutcome(
                _kindOf(code),
                HealthchecksOnboardingStep.connect,
              );
        _same(got, r);
      }
    });

    test('🔴 표본 `_notify_results` 6줄 = o_09 보내기 · 받음 확인 결과 그대로', () {
      final List<Map<String, Object?>> rows = _fixture(
        'onboarding_notify_results',
      );
      expect(rows, hasLength(6));
      for (final Map<String, Object?> r in rows) {
        final String? code = r['reason_code'] as String?;
        final bool send = r['id'] == 'CONNECTION_TEST';
        final HealthchecksOnboardingOutcome got = switch (code) {
          null => send ? kNotifyTestSent : kNotifyTestConfirmed,
          NotifyTestResultCodes.channelNone => kNotifyChannelNone,
          NotifyTestResultCodes.testNotSent => kNotifyTestNotSent,
          _ => healthchecksFailureOutcome(
            _kindOf(code),
            send
                ? HealthchecksOnboardingStep.notifySend
                : HealthchecksOnboardingStep.notifyConfirm,
          ),
        };
        _same(got, r);
      }
    });

    test('13 × 걸음 3 — 망 · 서버 · 과속 = WATCH · 재시도 · 그 밖 = BLOCKED · 글자 = 끝 «.» · 동사 = 걸음', () {
      for (final HealthchecksOnboardingStep s
          in HealthchecksOnboardingStep.values) {
        for (final HealthchecksErrorKind k in HealthchecksErrorKind.values) {
          final HealthchecksOnboardingOutcome o = healthchecksFailureOutcome(
            k,
            s,
          );
          final bool watch = <HealthchecksErrorKind>{
            HealthchecksErrorKind.rateLimited,
            HealthchecksErrorKind.server,
            HealthchecksErrorKind.network,
          }.contains(k);
          expect(o.level, watch ? UiLevel.watch : UiLevel.blocked);
          expect(o.retryable, watch);
          expect(o.reasonCode, k.wire);
          expect(o.headline, endsWith('.'));
          expect(o.headline, isNot(contains(r'$')));
        }
        expect(
          healthchecksFailureOutcome(HealthchecksErrorKind.network, s).headline,
          endsWith('다시 ${s.verb}.'),
        );
      }
      // 진척 FAILED 로 적는 것 = BLOCKED 만.
      for (final String c in <String>{
        ...kHealthchecksConnectFailedCodes,
        ...kNotifySendFailedCodes,
      }) {
        if (c == NotifyTestResultCodes.channelNone) continue;
        expect(
          healthchecksFailureOutcome(
            _kindOf(c),
            HealthchecksOnboardingStep.connect,
          ).level,
          UiLevel.blocked,
        );
      }
    });
  });

  test('입력 꼴 — 빈 칸 → 빈칸 · 따옴표 → API key → Ping key · 앞뒤 빈칸 = 뗌 · 망 0', () {
    String? p(String? a, String? k) =>
        healthchecksInputProblem(apiKey: a, pingKey: k);
    expect(p(_apiKey, _pingKey), isNull);
    expect(p(' $_apiKey\n', '\t$_pingKey '), isNull);
    expect(p(null, _pingKey), HealthchecksInputResultCodes.empty);
    expect(p(_apiKey, '  '), HealthchecksInputResultCodes.empty);
    expect(
      p('${_apiKey.substring(0, 5)} x', _pingKey),
      HealthchecksInputResultCodes.whitespace,
    );
    expect(p(_apiKey, '"$_pingKey"'), HealthchecksInputResultCodes.whitespace);
    expect(
      p('https://healthchecks.io/x', _pingKey),
      HealthchecksInputResultCodes.apiKeyInvalid,
    );
    expect(
      p('ak${'R' * 10}', _pingKey),
      HealthchecksInputResultCodes.apiKeyInvalid,
    );
    expect(
      p(_apiKey, 'https://hc-ping.com/x'),
      HealthchecksInputResultCodes.pingKeyInvalid,
    );
    expect(
      p(_apiKey, 'pk${'Q' * 5}'),
      HealthchecksInputResultCodes.pingKeyInvalid,
    );
    // 빈칸이 꼴보다 먼저(빈칸 섞인 URL = 빈칸).
    expect(p('https://x y', _pingKey), HealthchecksInputResultCodes.whitespace);
    // 🔵 길이 경계(느슨한 꼴 — API key 20~64 · Ping key 16~64 · 판정은 서버).
    expect(p('a' * 20, 'p' * 16), isNull);
    expect(p('a' * 64, 'p' * 64), isNull);
    expect(p('a' * 19, 'p' * 16), HealthchecksInputResultCodes.apiKeyInvalid);
    expect(p('a' * 65, 'p' * 16), HealthchecksInputResultCodes.apiKeyInvalid);
    expect(p('a' * 20, 'p' * 15), HealthchecksInputResultCodes.pingKeyInvalid);
    expect(p('a' * 20, 'p' * 65), HealthchecksInputResultCodes.pingKeyInvalid);
    expect(healthchecksPingKeyProblem('p' * 16), isNull);
    expect(
      healthchecksPingKeyProblem('p' * 15),
      HealthchecksInputResultCodes.pingKeyInvalid,
    );
  });

  test('칸 하나 = 같은 판정(빈 칸 · 빈칸 · 꼴) · 두 칸 판정과 어긋나지 않는다', () {
    expect(healthchecksApiKeyProblem(' $_apiKey '), isNull);
    expect(healthchecksPingKeyProblem(_pingKey), isNull);
    expect(healthchecksApiKeyProblem(' '), HealthchecksInputResultCodes.empty);
    expect(
      healthchecksPingKeyProblem('a b'),
      HealthchecksInputResultCodes.whitespace,
    );
    expect(
      healthchecksApiKeyProblem('https://x'),
      HealthchecksInputResultCodes.apiKeyInvalid,
    );
    expect(
      healthchecksPingKeyProblem('pk'),
      HealthchecksInputResultCodes.pingKeyInvalid,
    );
    for (final String a in <String>[_apiKey, '', 'x y', 'https://x']) {
      for (final String k in <String>[_pingKey, '', 'x y', 'pk']) {
        final String? both = healthchecksInputProblem(apiKey: a, pingKey: k);
        if (healthchecksApiKeyProblem(a) == null &&
            healthchecksPingKeyProblem(k) == null) {
          expect(both, isNull);
        } else {
          expect(both, isNotNull);
        }
      }
    }
  });

  test('저장 = 앞뒤 빈칸 뗀 두 키 · 꼴 아님 = ArgumentError · 금고 쓰기 0', () async {
    final MemorySecretVault v = MemorySecretVault();
    await expectLater(
      storeHealthchecksKeys(v, apiKey: 'x', pingKey: _pingKey),
      throwsArgumentError,
    );
    expect(await v.ids(), isEmpty);
    await storeHealthchecksKeys(
      v,
      apiKey: ' $_apiKey ',
      pingKey: '$_pingKey\n',
    );
    expect(await v.read(HealthchecksClient.apiKeyId), _apiKey);
    expect(await v.read(HealthchecksClient.pingKeyId), _pingKey);
  });

  group('o_10 연결 확인', () {
    test('🔴 통과 = 목록 → 시험 · 잡 체크 만들기 → 첫 신호 → 멈춤 · 진짜 금고 읽기 · 쓰기 0', () async {
      final _Rig rig = _Rig(_Hc());
      final HealthchecksOnboardingOutcome o = await rig.connect(
        api: ' $_apiKey',
        ping: '$_pingKey ',
      );
      expect(o, kHealthchecksConnected);
      expect(rig.hc.log, <String>[
        'LIST',
        'FIND ${_test.slug}',
        'ENSURE ${_test.slug}',
        'FIND ${_jobs[0].slug}',
        'ENSURE ${_jobs[0].slug}',
        'FIND ${_jobs[1].slug}',
        'ENSURE ${_jobs[1].slug}',
        'PING ${_test.slug} success',
        'FIND ${_test.slug}',
        'PAUSE ${_test.slug}',
      ]);
      // 시험 체크 = 멈춤(주기 끝 거짓 경보 0) · 잡 체크 = 첫 핑 전(new · 경보 0).
      expect(rig.hc.checks[_test.slug]!.status, 'paused');
      expect(rig.hc.checks[_jobs[0].slug]!.status, 'new');
      expect(await rig.vault.ids(), isEmpty);
      // 두 번 = 같은 체크(멱등 · 새로 0).
      expect(await rig.connect(), kHealthchecksConnected);
      expect(rig.hc.checks, hasLength(3));
    });

    test('입력 문제 = 망 0', () async {
      final _Rig rig = _Rig(_Hc());
      final HealthchecksOnboardingOutcome o = await rig.connect(api: '');
      expect(o.reasonCode, HealthchecksInputResultCodes.empty);
      expect(o.level, UiLevel.blocked);
      expect(rig.hc.requests, isEmpty);
    });

    test('틀린 API key = 목록 401 → 키 거절 · 만들기 0', () async {
      final _Rig rig = _Rig(_Hc());
      final HealthchecksOnboardingOutcome o = await rig.connect(
        api: 'ak${'W' * 30}',
      );
      expect(o.reasonCode, HealthchecksResultCodes.unauthorized);
      expect(o.headline, '키가 거절되었습니다. API Access 화면에서 키를 다시 확인하세요.');
      expect(rig.hc.log, isEmpty);
      _clean(o);
    });

    test('🔴 읽기 전용 키 = 읽기 통과 · 쓰기 401 → `READ_ONLY_KEY`(만든 체크 0)', () async {
      final _Rig rig = _Rig(_Hc(readOnly: true));
      final HealthchecksOnboardingOutcome o = await rig.connect();
      expect(o.reasonCode, HealthchecksResultCodes.readOnlyKey);
      expect(o.level, UiLevel.blocked);
      expect(rig.hc.checks, isEmpty);
    });

    test(
      '🔴 읽기 전용 키 · 시험 체크가 이미 있음(uuid 없는 행) = `READ_ONLY_KEY`(POST 0)',
      () async {
        final _Hc hc = _Hc(readOnly: true);
        hc.checks[_test.slug] = (uuid: _uuidOf(0), status: 'paused');
        final _Rig rig = _Rig(hc);
        final HealthchecksOnboardingOutcome o = await rig.connect();
        expect(o.reasonCode, HealthchecksResultCodes.readOnlyKey);
        expect(hc.log.where((String l) => l.startsWith('ENSURE')), isEmpty);
      },
    );

    test('체크 상한 = `CHECK_LIMIT`(핑 0)', () async {
      final _Rig rig = _Rig(_Hc(limit: 2));
      final HealthchecksOnboardingOutcome o = await rig.connect();
      expect(o.reasonCode, HealthchecksResultCodes.checkLimit);
      expect(rig.hc.log.where((String l) => l.startsWith('PING')), isEmpty);
    });

    test('🔴 다른 프로젝트 핑 키 = 방금 만든 체크에 404 → 키 거절(멈춤 0)', () async {
      final _Rig rig = _Rig(_Hc());
      final HealthchecksOnboardingOutcome o = await rig.connect(
        ping: _otherPing,
      );
      expect(o.reasonCode, HealthchecksResultCodes.unauthorized);
      expect(rig.hc.log.last, 'PING ${_test.slug} success');
      _clean(o);
    });

    test('망 끊김 = WATCH · 재시도(기다림 2) · 과속 · 5xx = WATCH', () async {
      final _Rig rig = _Rig(_Hc(down: true));
      final HealthchecksOnboardingOutcome o = await rig.connect();
      expect(o.reasonCode, HealthchecksResultCodes.network);
      expect(o.level, UiLevel.watch);
      expect(o.retryable, isTrue);
      expect(rig.slept, hasLength(2));
      final HealthchecksOnboardingOutcome rate = await _Rig(
        _Hc(listStatus: 429),
      ).connect();
      expect(rate.reasonCode, HealthchecksResultCodes.rateLimited);
      final HealthchecksOnboardingOutcome srv = await _Rig(
        _Hc(createStatus: 502),
      ).connect();
      expect(srv.reasonCode, HealthchecksResultCodes.serverError);
      expect(srv.level, UiLevel.watch);
    });
  });

  // 🆕 R496(미결 746) — 처음 설정이 끝난 폰의 키 바꾸기.
  group('🆕 R496 키 바꾸기', () {
    Future<HealthchecksOnboardingOutcome> rekey(_Rig rig) => rig.flow.connect(
      apiKey: _apiKey,
      pingKey: _pingKey,
      testCheck: _test,
      checks: _jobs,
      needChannel: true,
    );

    test('🔴 알림 채널 0 = 바꾸지 않는다(체크 만들기 0) · 있으면 예전과 같은 차례', () async {
      final _Rig none = _Rig(_Hc(channels: 0));
      final HealthchecksOnboardingOutcome o = await rekey(none);
      expect(o, kHealthchecksRekeyChannelNone);
      expect(o.reasonCode, NotifyTestResultCodes.channelNone);
      expect(none.hc.log, <String>['LIST', 'CHANNELS']);
      expect(none.hc.checks, isEmpty);
      final _Rig rig = _Rig(_Hc());
      expect(await rekey(rig), kHealthchecksConnected);
      expect(rig.hc.checks[_test.slug]!.status, 'paused');
      // 처음 설정(묻지 않음)은 그대로다 — 채널은 다음 단계가 본다.
      final _Rig first = _Rig(_Hc(channels: 0));
      expect(await first.connect(), kHealthchecksConnected);
      expect(first.hc.log, isNot(contains('CHANNELS')));
    });

    test('🔴 처음 신호 = 한 번도 못 받은 체크만 · 끊김 · 멈춤 · 정상은 그대로 · 저장된 키로', () async {
      final _Rig rig = _Rig(_Hc(), stored: _stored);
      void put(String slug, String status) => rig.hc.checks[slug] = (
        uuid: _uuidOf(rig.hc.checks.length),
        status: status,
      );
      put('a-new', 'new');
      put('b-down', 'down');
      put('c-paused', 'paused');
      put('d-up', 'up');
      put('e-new-not-asked', 'new');
      await rig.flow.startNewChecks(<String>[
        'a-new',
        'b-down',
        'c-paused',
        'd-up',
        'f-absent',
      ], note: '메모');
      expect(rig.hc.log, <String>['LIST', 'PING a-new success']);
      expect(rig.hc.requests.last.body, '메모');
      expect(rig.hc.checks['b-down']!.status, 'down');
      expect(rig.hc.checks['c-paused']!.status, 'paused');
      expect(rig.hc.checks['e-new-not-asked']!.status, 'new');
    });

    test('🔴 처음 신호 = 던지지 않는다 — 키 없음 · 목록을 못 읽음 · 망 끊김', () async {
      for (final _Rig rig in <_Rig>[
        _Rig(_Hc()),
        _Rig(_Hc(listStatus: 500), stored: _stored),
        _Rig(_Hc(down: true), stored: _stored),
      ]) {
        await rig.flow.startNewChecks(<String>['a'], note: '메모');
        expect(rig.hc.log.where((String l) => l.startsWith('PING')), isEmpty);
      }
    });

    test('등급 · 글자 — 통과는 «만들었습니다»라고 하지 않는다 · 막힘은 할 일을 말한다', () {
      expect(kHealthchecksRekeyed.level, UiLevel.ok);
      expect(kHealthchecksRekeyed.reasonCode, isNull);
      expect(kHealthchecksRekeyed.headline, isNot(contains('만들')));
      expect(kHealthchecksRekeyChannelNone.level, UiLevel.blocked);
      expect(kHealthchecksRekeyChannelNone.headline, contains('Integrations'));
      expect(kHealthchecksRekeyChannelNone.headline, contains('바꾸지 않았습니다'));
      // 사람이 붙이면 되는 일이라 단계를 «실패»로 적지 않는다.
      expect(
        kHealthchecksConnectFailedCodes,
        isNot(contains(kHealthchecksRekeyChannelNone.reasonCode)),
      );
    });
  });

  group('o_09 시험 알림', () {
    Future<_Rig> connected(_Hc hc) async {
      final _Rig rig = _Rig(hc, stored: _stored);
      expect(await rig.connect(), kHealthchecksConnected);
      hc.log.clear();
      return rig;
    }

    test(
      '🔴 보내기 = 연동 수 → 시험 · 잡 체크 다시 만들기(연동 `*`) → `/fail` · 멈춘 체크가 깨어 down',
      () async {
        final _Rig rig = await connected(_Hc());
        final HealthchecksOnboardingOutcome o = await rig.flow.sendNotifyTest(
          testCheck: _test,
          checks: _jobs,
        );
        expect(o, kNotifyTestSent);
        expect(rig.hc.log, <String>[
          'CHANNELS',
          'FIND ${_test.slug}',
          'ENSURE ${_test.slug}',
          'FIND ${_jobs[0].slug}',
          'ENSURE ${_jobs[0].slug}',
          'FIND ${_jobs[1].slug}',
          'ENSURE ${_jobs[1].slug}',
          'PING ${_test.slug} fail',
        ]);
        expect(rig.hc.checks[_test.slug]!.status, 'down');
        // 금고 = 읽기만.
        expect(await rig.vault.ids(), hasLength(2));
      },
    );

    test('🔴 연동 0 = `NOTIFY_CHANNEL_NONE` · 그 뒤 망 0(핑 0)', () async {
      final _Rig rig = await connected(_Hc(channels: 0));
      final HealthchecksOnboardingOutcome o = await rig.flow.sendNotifyTest(
        testCheck: _test,
        checks: _jobs,
      );
      expect(o, kNotifyChannelNone);
      expect(rig.hc.log, <String>['CHANNELS']);
    });

    test('키 없음 = `KEY_MISSING`(망 0) · 키 거절 = o_09 글자', () async {
      final _Rig none = _Rig(_Hc());
      final HealthchecksOnboardingOutcome a = await none.flow.sendNotifyTest(
        testCheck: _test,
        checks: _jobs,
      );
      expect(a.reasonCode, HealthchecksResultCodes.keyMissing);
      expect(a.level, UiLevel.blocked);
      expect(none.hc.requests, isEmpty);
      final _Rig bad = _Rig(
        _Hc(),
        stored: <String, String>{
          'healthchecks.api_key': 'ak${'W' * 30}',
          'healthchecks.ping_key': _pingKey,
        },
      );
      final HealthchecksOnboardingOutcome b = await bad.flow.sendNotifyTest(
        testCheck: _test,
        checks: _jobs,
      );
      expect(b.reasonCode, HealthchecksResultCodes.unauthorized);
      expect(b.headline, '키가 거절되었습니다. healthchecks.io 연결 단계를 다시 확인하세요.');
      _clean(b);
    });

    test('🔴 받음 확인 = 성공 핑(경보 거둠) → 다시 멈춤', () async {
      final _Rig rig = await connected(_Hc());
      await rig.flow.sendNotifyTest(testCheck: _test, checks: _jobs);
      rig.hc.log.clear();
      final HealthchecksOnboardingOutcome o = await rig.flow.confirmNotifyTest(
        testCheck: _test,
      );
      expect(o, kNotifyTestConfirmed);
      expect(rig.hc.log, <String>[
        'PING ${_test.slug} success',
        'FIND ${_test.slug}',
        'PAUSE ${_test.slug}',
      ]);
      expect(rig.hc.checks[_test.slug]!.status, 'paused');
    });

    test('받음 확인 망 끊김 = WATCH · «다시 누르십시오»', () async {
      final _Rig rig = _Rig(_Hc(down: true), stored: _stored);
      final HealthchecksOnboardingOutcome o = await rig.flow.confirmNotifyTest(
        testCheck: _test,
      );
      expect(o.reasonCode, HealthchecksResultCodes.network);
      expect(o.headline, '연결되지 않았습니다. 인터넷 연결을 확인한 뒤 다시 누르세요.');
    });
  });

  group('연동 수 읽기', () {
    test('수만 돌려준다 · 응답 꼴 틀림 = badResponse · 401 = unauthorized', () async {
      Future<Object> count(http.Response res) async {
        final HealthchecksClient c = HealthchecksClient(
          MockClient((http.Request r) async {
            expect(r.url.path, '/api/v3/channels/');
            expect(r.headers['X-Api-Key'], _apiKey);
            return res;
          }),
          MemorySecretVault(_stored),
          sleep: (Duration d) async {},
        );
        try {
          return await c.channelCount();
        } on HealthchecksError catch (e) {
          return e.kind;
        }
      }

      expect(
        await count(
          http.Response(
            jsonEncode(<String, Object?>{
              'channels': <Object?>[<String, Object?>{}, <String, Object?>{}],
            }),
            200,
          ),
        ),
        2,
      );
      expect(await count(http.Response('{"channels": []}', 200)), 0);
      expect(
        await count(http.Response('nope', 200)),
        HealthchecksErrorKind.badResponse,
      );
      expect(
        await count(http.Response('{"checks": []}', 200)),
        HealthchecksErrorKind.badResponse,
      );
      expect(
        await count(http.Response('x', 401)),
        HealthchecksErrorKind.unauthorized,
      );
    });
  });

  test('🔴 문자열에 키 0', () {
    expect(
      '${HealthchecksOnboarding(MockClient((_) async => http.Response('', 200)), MemorySecretVault(_stored))}',
      isNot(contains(_apiKey)),
    );
  });
}
