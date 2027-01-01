// E11k-c — o_07 ② 연결 확인 결과(설계 13 §8 R206 · 계약 v1.29 01 §39 · 표본 `m8/onboarding_supabase_connect_results`).
//
// 🔵 잡는 것: ① 표본 12줄 = 엔진 결과(등급 · 글자 · 사유 코드 · 재시도) 글자 그대로 ② 입력 6 · 망 5 전수 · 🔴 금고 3 = StateError
//    ③ 첫 문제 차례(빈 칸 → 주소 → 키) ④ 연결 확인 = 입력 문제면 망 0 · 통과 = 1회 · 🔴 금고를 읽지도 쓰지도 않는다
//    ⑤ 저장 = 꼴 맞을 때만(바탕 주소 · 앞뒤 빈칸 뗌) · 꼴 아님 = 금고 쓰기 0.
// 🔴 시험 주소 · 키는 이어 붙여 만든다(저장소에 키 꼴 리터럴 0 · 실 Supabase 호출 0).

import 'dart:convert';
import 'dart:io';

import 'package:core_engine/testing.dart';
import 'package:data_sync/data_sync.dart';
import 'package:domain_contracts/domain_contracts.dart' show UiLevel;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

final String _ref = 'q' * 12 + '7' * 8;
final String _url = 'https://$_ref.supabase.co';
final String _pub = 'sb_${'publishable'}_${'K' * 12}${'4' * 10}';
final String _secret = 'sb_${'secret'}_${'K' * 12}${'4' * 10}';
const String _date = 'Tue, 08 Dec 2026 00:00:07 GMT';

List<Map<String, Object?>> _fixture() =>
    ((jsonDecode(
              File(
                '../domain_contracts/fixtures/m8/onboarding_supabase_connect_results.json',
              ).readAsStringSync(),
            ) as Map<String, Object?>)['rows']!
            as List<Object?>)
        .cast<Map<String, Object?>>();

SupabaseConnectOutcome _engineFor(String? code) {
  if (code == null) return kSupabaseConnectOk;
  for (final SupabaseInputProblem p in SupabaseInputProblem.values) {
    if (p.wire == code) return supabaseInputOutcome(p);
  }
  for (final SupabaseTimeFailure f in SupabaseTimeFailure.values) {
    if (f.wire == code) return supabaseTimeOutcome(f);
  }
  throw StateError('엔진에 없는 코드: $code');
}

class _Rig {
  _Rig(this.respond);
  final Future<http.Response> Function(http.Request r) respond;
  final List<http.Request> requests = <http.Request>[];
  final MemorySecretVault vault = MemorySecretVault();
  late final SupabaseServerTime time = SupabaseServerTime(
    MockClient((http.Request r) async {
      requests.add(r);
      return respond(r);
    }),
    vault,
    timeout: const Duration(milliseconds: 200),
  );
}

http.Response _ok({int code = 200}) =>
    http.Response('{}', code, headers: <String, String>{'date': _date});

void main() {
  group('표본 12줄 = 엔진 결과', () {
    final List<Map<String, Object?>> rows = _fixture();

    test('줄 수 = 통과 1 + 입력 6 + 망 5', () {
      expect(rows, hasLength(12));
      final Set<String?> codes = rows
          .map((Map<String, Object?> r) => r['reason_code'] as String?)
          .toSet();
      expect(codes, <String?>{
        null,
        ...SupabaseInputProblem.values.map((SupabaseInputProblem p) => p.wire),
        SupabaseTimeFailure.unauthorized.wire,
        SupabaseTimeFailure.server.wire,
        SupabaseTimeFailure.badResponse.wire,
        SupabaseTimeFailure.noDate.wire,
        SupabaseTimeFailure.network.wire,
      });
    });

    for (final Map<String, Object?> row in _fixture()) {
      test(
        '${row['action_run_id']} ${row['reason_code'] ?? 'OK'} — 등급 · 글자 · 재시도 글자 그대로',
        () {
          final SupabaseConnectOutcome got = _engineFor(
            row['reason_code'] as String?,
          );
          expect(got.level.wire, row['level']);
          expect(got.headline, row['headline']);
          expect(got.reasonCode, row['reason_code']);
          expect(got.retryable, row['retryable']);
          expect(row['id'], 'CONNECTION_TEST');
          expect(row['handoff_route'], isNull);
        },
      );
    }

    for (final SupabaseTimeFailure f in <SupabaseTimeFailure>[
      SupabaseTimeFailure.notConfigured,
      SupabaseTimeFailure.badConfig,
      SupabaseTimeFailure.vault,
    ]) {
      test('🔴 금고 실패 ${f.name} = 연결 확인에서 나올 수 없음(StateError)', () {
        expect(() => supabaseTimeOutcome(f), throwsStateError);
      });
    }

    test('통과 = OK · 사유 0 · 재시도 아님', () {
      expect(kSupabaseConnectOk.level, UiLevel.ok);
      expect(kSupabaseConnectOk.reasonCode, isNull);
      expect(kSupabaseConnectOk.retryable, isFalse);
    });
  });

  group('첫 문제 차례', () {
    test('하나라도 비면(null · 빈칸만) = empty', () {
      expect(
        supabaseConnectInputProblem(url: null, key: _pub),
        SupabaseInputProblem.empty,
      );
      expect(
        supabaseConnectInputProblem(url: _url, key: null),
        SupabaseInputProblem.empty,
      );
      expect(
        supabaseConnectInputProblem(url: '  ', key: _pub),
        SupabaseInputProblem.empty,
      );
      expect(
        supabaseConnectInputProblem(url: _url, key: ' '),
        SupabaseInputProblem.empty,
      );
    });

    test('🔴 한 칸이라도 비면 다른 칸이 틀려도 empty(조치 = 둘 다 붙여 넣기)', () {
      expect(
        supabaseConnectInputProblem(
          url: 'https://$_ref.example.com',
          key: null,
        ),
        SupabaseInputProblem.empty,
      );
      expect(
        supabaseConnectInputProblem(url: null, key: _secret),
        SupabaseInputProblem.empty,
      );
    });

    test('주소 문제가 키 문제보다 먼저 · 둘 다 맞으면 null', () {
      expect(
        supabaseConnectInputProblem(
          url: 'https://$_ref.example.com',
          key: _secret,
        ),
        SupabaseInputProblem.notProjectUrl,
      );
      expect(
        supabaseConnectInputProblem(url: _url, key: _secret),
        SupabaseInputProblem.secretKey,
      );
      expect(
        supabaseConnectInputProblem(url: '$_url/', key: ' $_pub '),
        isNull,
      );
    });
  });

  group('연결 확인', () {
    test('🔴 입력 문제 = 망 0 · 금고 0', () async {
      final _Rig r = _Rig((_) async => _ok());
      final SupabaseConnectOutcome o = await checkSupabaseConnection(
        r.time,
        url: _url,
        key: _secret,
      );
      expect(o.reasonCode, SupabaseInputProblem.secretKey.wire);
      expect(r.requests, isEmpty);
      expect(r.vault.calls, isEmpty);
    });

    test('🔴 통과 = 붙여 넣은 값으로 1회(주소 · apikey) · 금고를 읽지도 쓰지도 않는다', () async {
      final _Rig r = _Rig((_) async => _ok());
      final SupabaseConnectOutcome o = await checkSupabaseConnection(
        r.time,
        url: '$_url/',
        key: ' $_pub ',
      );
      expect(o, kSupabaseConnectOk);
      expect(r.requests, hasLength(1));
      expect(r.requests.single.url.toString(), '$_url/auth/v1/health');
      expect(r.requests.single.headers['apikey'], _pub);
      expect(r.vault.calls, isEmpty);
    });

    test('망 실패 = 그 결과(401 = 키 거절 · 503 = 서버 · 끊김 = 망)', () async {
      Future<String?> code(
        Future<http.Response> Function(http.Request) f,
      ) async => (await checkSupabaseConnection(
        _Rig(f).time,
        url: _url,
        key: _pub,
      )).reasonCode;
      expect(await code((_) async => _ok(code: 401)), 'SUPABASE_UNAUTHORIZED');
      expect(await code((_) async => _ok(code: 503)), 'SUPABASE_SERVER_ERROR');
      expect(
        await code((_) async => throw http.ClientException('끊김')),
        'SUPABASE_NETWORK',
      );
    });

    test('probe — 꼴 아님 = 망 0 · badConfig', () async {
      final _Rig r = _Rig((_) async => _ok());
      expect(
        (await r.time.probe('https://$_ref.example.com', _pub)).failure,
        SupabaseTimeFailure.badConfig,
      );
      expect(
        (await r.time.probe(_url, _secret)).failure,
        SupabaseTimeFailure.badConfig,
      );
      expect(r.requests, isEmpty);
    });
  });

  group('금고 저장', () {
    test('바탕 주소(끝 / 없음) · 키 앞뒤 빈칸 뗌 → 금고 두 칸', () async {
      final MemorySecretVault v = MemorySecretVault();
      await storeSupabaseConnection(v, url: ' $_url/ ', key: ' $_pub ');
      expect(v.peek('supabase.project_url'), _url);
      expect(v.peek('supabase.publishable_key'), _pub);
    });

    test('🔴 꼴 아님 = ArgumentError · 금고 쓰기 0 · 오류 글에 값 0', () async {
      for (final (String u, String k) in <(String, String)>[
        ('https://$_ref.example.com', _pub),
        (_url, _secret),
      ]) {
        final MemorySecretVault v = MemorySecretVault();
        Object? err;
        try {
          await storeSupabaseConnection(v, url: u, key: k);
        } on ArgumentError catch (e) {
          err = e;
        }
        expect(err, isA<ArgumentError>());
        expect(err.toString(), isNot(contains(_ref)));
        expect(err.toString(), isNot(contains(_secret)));
        expect(v.calls, isEmpty);
      }
    });

    test('저장한 값으로 금고 읽기 = 시각', () async {
      final _Rig r = _Rig((_) async => _ok());
      await storeSupabaseConnection(r.vault, url: _url, key: _pub);
      expect(
        (await r.time.read()).serverUtc,
        DateTime.utc(2026, 12, 8, 0, 0, 7),
      );
    });
  });

  group('🆕 E11k-d2(R216) 로그인 결과 = 표본 9줄', () {
    List<Map<String, Object?>> rows() =>
        ((jsonDecode(
                  File(
                    '../domain_contracts/fixtures/m8/onboarding_supabase_signin_results.json',
                  ).readAsStringSync(),
                ) as Map<String, Object?>)['rows']!
                as List<Object?>)
            .cast<Map<String, Object?>>();

    SupabaseConnectOutcome engineFor(String? code) => code == null
        ? kSupabaseSignInOk
        : supabaseSignInOutcome(
            SupabaseAuthFailure.values.singleWhere(
              (SupabaseAuthFailure f) => f.wire == code,
            ),
          );

    test('줄 수 9 = 접수 1 + 인증 4 + 망 4', () {
      expect(rows(), hasLength(9));
      expect(
        rows().map((Map<String, Object?> r) => r['reason_code']).toSet(),
        <String?>{
          null,
          SupabaseAuthFailure.badInput.wire,
          SupabaseAuthFailure.invalidCredentials.wire,
          SupabaseAuthFailure.rateLimited.wire,
          SupabaseAuthFailure.vault.wire,
          SupabaseAuthFailure.unauthorized.wire,
          SupabaseAuthFailure.server.wire,
          SupabaseAuthFailure.badResponse.wire,
          SupabaseAuthFailure.network.wire,
        },
      );
    });

    for (final Map<String, Object?> row in rows()) {
      test(
        '${row['action_run_id']} ${row['reason_code'] ?? 'OK'} — 등급 · 글자 · 재시도 그대로',
        () {
          final SupabaseConnectOutcome got = engineFor(
            row['reason_code'] as String?,
          );
          expect(got.level.wire, row['level']);
          expect(got.headline, row['headline']);
          expect(got.reasonCode, row['reason_code']);
          expect(got.retryable, row['retryable']);
          expect(row['id'], 'SUPABASE_SIGN_IN');
        },
      );
    }

    for (final SupabaseAuthFailure f in <SupabaseAuthFailure>[
      SupabaseAuthFailure.notConfigured,
      SupabaseAuthFailure.badConfig,
      SupabaseAuthFailure.notSignedIn,
      SupabaseAuthFailure.sessionLost,
    ]) {
      test('🔴 ${f.name} = 로그인에서 나올 수 없음(StateError · 글자를 짓지 않는다)', () {
        expect(() => supabaseSignInOutcome(f), throwsStateError);
      });
    }
  });

  // 🆕 R491(미결 743) — 처음 설정이 끝난 폰의 «다시 로그인» 결과(표본 밖 — 그 화면에는 SQL 단계가 없다).
  group('🆕 R491 다시 로그인 결과', () {
    test('통과 글자 = 남은 단계를 말하지 않는다(SQL 0)', () {
      for (final SupabaseConnectOutcome o in <SupabaseConnectOutcome>[
        kSupabaseReconnectOk,
        kSupabaseReloginOk,
      ]) {
        expect((o.level, o.reasonCode, o.retryable), (UiLevel.ok, null, false));
        expect(o.headline, isNot(contains('SQL')));
      }
      expect(kSupabaseReconnectOk.headline, contains('로그인하세요'));
    });

    for (final SupabaseAuthFailure f in SupabaseAuthFailure.values) {
      final bool noConfig =
          f == SupabaseAuthFailure.notConfigured ||
          f == SupabaseAuthFailure.badConfig;
      final bool impossible =
          f == SupabaseAuthFailure.notSignedIn ||
          f == SupabaseAuthFailure.sessionLost;
      test(
        '${f.name} = ${noConfig
            ? '연결 값부터 넣으라고 말한다'
            : impossible
            ? '로그인에서 나올 수 없음'
            : '처음 로그인과 같은 글자'}',
        () {
          if (impossible) {
            expect(() => supabaseReloginOutcome(f), throwsStateError);
            return;
          }
          final SupabaseConnectOutcome o = supabaseReloginOutcome(f);
          expect(o.reasonCode, f.wire);
          if (noConfig) {
            expect((o.level, o.retryable), (UiLevel.blocked, false));
            expect(o.headline, contains('주소와 키를 먼저'));
          } else {
            expect(o, supabaseSignInOutcome(f));
          }
        },
      );
    }

    // 🆕 R496(미결 750) — 다른 계정 · 모름.
    test('🔴 다른 계정 = 막힘 · 처음 계정으로 하라고 말한다 · 로그인했다고 하지 않는다', () {
      final SupabaseConnectOutcome o = supabaseReloginStateOutcome((
        state: SupabaseReloginState.otherAccount,
        failure: null,
      ));
      expect(o, kSupabaseOtherAccount);
      expect(
        (o.level, o.reasonCode, o.retryable),
        (UiLevel.blocked, 'LEASE_DEVICE_NOT_ELIGIBLE', false),
      );
      expect(o.headline, contains('이 폰을 등록한 계정이 아'));
      expect(o.headline, contains('처음 설정할 때 쓴 계정'));
      expect(o.headline, isNot(contains('로그인했습니다')));
    });

    for (final SupabaseAuthFailure f in <SupabaseAuthFailure>[
      SupabaseAuthFailure.network,
      SupabaseAuthFailure.server,
      SupabaseAuthFailure.rateLimited,
      SupabaseAuthFailure.unauthorized,
      SupabaseAuthFailure.badResponse,
    ]) {
      test('🔴 확인 못 함(${f.name}) = 모른다고 말한다 · «다른 계정» 0 · 다시 할 수 있다', () {
        final SupabaseConnectOutcome o = supabaseReloginStateOutcome((
          state: SupabaseReloginState.unconfirmed,
          failure: f,
        ));
        expect(
          (o.level, o.reasonCode, o.retryable),
          (UiLevel.watch, f.wire, true),
        );
        expect(o.headline, contains('확인하지 못'));
        expect(o.headline, isNot(contains('계정이 아')));
      });
    }

    test('통과 · 로그인 실패 = 지금까지와 같은 글자', () {
      expect(
        supabaseReloginStateOutcome((
          state: SupabaseReloginState.ok,
          failure: null,
        )),
        kSupabaseReloginOk,
      );
      expect(
        supabaseReloginStateOutcome((
          state: SupabaseReloginState.signInFailed,
          failure: SupabaseAuthFailure.invalidCredentials,
        )),
        supabaseReloginOutcome(SupabaseAuthFailure.invalidCredentials),
      );
    });

    test('연결 값을 다시 넣어야 하는 실패 = 셋뿐(비밀번호 틀림 · 망은 로그인 칸 그대로)', () {
      expect(
        SupabaseAuthFailure.values.where(supabaseConnectionRejected).toSet(),
        <SupabaseAuthFailure>{
          SupabaseAuthFailure.notConfigured,
          SupabaseAuthFailure.badConfig,
          SupabaseAuthFailure.unauthorized,
        },
      );
    });
  });

  // 🆕 미결 243 ⓔ(설계 13 §8 R276 · 계약 v1.39 K349 ④) — 로그인 통과 뒤 공개 가입 확인 결과.
  group('🆕 R276 공개 가입 확인 결과', () {
    test('🔴 닫힘 = 로그인 통과 글자 · 열림 = SUPABASE_SIGNUP_OPEN(막힘 · 다시 해 볼 만함 · 할 일 = 가입 끄기)', () {
      expect(
        supabaseSignupOutcome(const SupabaseSignupRead.closed()),
        kSupabaseSignInOk,
      );
      final SupabaseConnectOutcome open = supabaseSignupOutcome(
        const SupabaseSignupRead.open(),
      );
      expect(open, kSupabaseSignupOpen);
      expect(
        (open.level, open.reasonCode, open.retryable),
        (UiLevel.blocked, 'SUPABASE_SIGNUP_OPEN', true),
      );
      expect(open.headline, contains('누구나 가입할 수 있게 열려 있습니다'));
      expect(open.headline, contains('다시 로그인하세요'));
      expect(open.headline, isNot(contains(RegExp(r'\d|SUPABASE_'))));
    });

    test('🔴 못 읽음 = 로그인 결과와 같은 전송 글자(같은 코드 = 같은 글자) · 통과 아님', () {
      for (final SupabaseAuthFailure f in <SupabaseAuthFailure>[
        SupabaseAuthFailure.unauthorized,
        SupabaseAuthFailure.rateLimited,
        SupabaseAuthFailure.server,
        SupabaseAuthFailure.badResponse,
        SupabaseAuthFailure.network,
      ]) {
        final SupabaseConnectOutcome o = supabaseSignupOutcome(
          SupabaseSignupRead.failed(f),
        );
        expect(o, supabaseSignInOutcome(f), reason: f.name);
        expect(o.level, isNot(UiLevel.ok), reason: f.name);
        expect(o.reasonCode, f.wire);
      }
    });
  });
}
