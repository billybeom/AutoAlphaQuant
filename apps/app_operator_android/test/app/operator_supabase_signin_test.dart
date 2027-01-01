// E11k-d2 — o_07 ③ Supabase 로그인 operator 판(설계 13 §8 R216 · 계약 v1.31 01 §40 · 표본 `m8/onboarding_supabase_signin_results`).
//
// 🔵 잡는 것: ① 통과 = 넘김 값으로 로그인 · 새로고침 토큰 금고 · 🔴 칸 비움 · o_07 진행 중 · 표본 OK 글자 ② 🔴 실패도 칸 비움 ·
//    진척 그대로 · 표본 글자(자격 · 과속 · 키 · 서버 · 망) ③ 칸 없음 = 입력 문제(망 0) ④ 금고 쓰기 실패 = 인증 금고 글자
//    ⑤ 🔴 VERIFIED 는 내리지 않는다 ⑥ 두 번 누름 = 한 번 ⑦ args 더 = ArgumentError · Auth 없음 = 구현 없음
//    ⑧ 🔴 연결 칸 없음 = 먼저 넣으라고 말하고 연결 칸으로(R505) ⑨ 결과 문자열에 이메일 · 비밀번호 0.
// 🔴 시험 값은 이어 붙여 만든다(실 Supabase 호출 0).

import 'dart:async';
import 'dart:convert';

import 'package:app_operator_android/app/operator_settings_actions.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/secret/secret_handoff.dart';
import 'package:broker_gateway/broker_gateway.dart'
    show KisCredentials, KisRestClient;
import 'package:core_engine/testing.dart' show MemorySecretVault;
import 'package:data_sync/data_sync.dart'
    show
        RecoveryCardState,
        SqliteOnboardingProgressStore,
        SqliteRecoveryCardStore,
        SupabaseAuth,
        SupabaseSecretIds,
        kSupabaseOtherAccount;
import 'package:domain_contracts/domain_contracts.dart'
    show ActionResult, SettingsActionId, StepState, UiLevel;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../engine/support.dart';

final String _ref = 'q' * 12 + '7' * 8;
final String _url = 'https://$_ref.supabase.co';
final String _pub = 'sb_${'publishable'}_${'K' * 12}${'4' * 10}';
const String _email = 'owner@example.com';
final String _password = 'pw-${'Z' * 16}';

class _Draft implements SupabaseLoginDraftSource {
  _Draft(this.email, this.password);
  String? email;
  String? password;
  int cleared = 0;
  @override
  ({String? email, String? password}) current() =>
      (email: email, password: password);
  @override
  void clear() {
    cleared++;
    email = null;
    password = null;
  }
}

http.Response _tokens() => http.Response(
  jsonEncode(<String, Object?>{
    'access_token': 'acc-${'A' * 10}',
    'expires_in': 3600,
    'refresh_token': 'ref-${'R' * 10}',
    'user': <String, Object?>{'id': 'uid-1'},
  }),
  200,
);

/// 🆕 R276 ⓔ — `GET /auth/v1/settings` 응답(가입 꺼짐 = true).
http.Response _settings(Object? disableSignup) => http.Response(
  jsonEncode(<String, Object?>{
    'external': <String, Object?>{'email': true},
    'disable_signup': disableSignup,
    'mailer_autoconfirm': false,
  }),
  200,
);

bool _isSettings(http.Request r) => r.url.path == '/auth/v1/settings';

/// 🆕 R496 — 이 폰의 등록 행 읽기.
bool _isDevice(http.Request r) => r.url.path == '/rest/v1/app_device';

void main() {
  tearDownAll(deleteTempDirs);

  late MemorySecretVault vault;
  late SecretHandoff handoff;
  late _Draft draft;
  late LedgerFiles files;
  late List<http.Request> requests;
  late Future<http.Response> Function(http.Request) respond;
  late Completer<void>? hold;
  late SupabaseAuth auth;
  late OperatorSettingsActions acts;
  late bool settled;

  setUp(() {
    settled = false;
    vault = MemorySecretVault(<String, String>{
      'supabase.project_url': _url,
      'supabase.publishable_key': _pub,
    });
    handoff = SecretHandoff();
    draft = _Draft(_email, _password);
    handoff.attachSupabaseLogin(draft);
    files = openFiles(tempLedgerDir(), FakeClock(DateTime.utc(2026, 12, 8)));
    requests = <http.Request>[];
    respond = (http.Request r) async =>
        _isSettings(r) ? _settings(true) : _tokens();
    hold = null;
    auth = SupabaseAuth(
      MockClient((http.Request r) async {
        requests.add(r);
        final Completer<void>? h = hold;
        if (h != null) await h.future;
        return respond(r);
      }),
      vault,
      clock: FakeClock(DateTime.utc(2026, 12, 8)),
      deviceId: 'dev-1',
    );
    acts = OperatorSettingsActions(
      secrets: handoff,
      vault: vault,
      clientOf: (KisCredentials c) => KisRestClient(
        MockClient((_) async => http.Response('', 500)),
        c,
        environment: c.environment,
      ),
      clock: FakeClock(DateTime.utc(2026, 12, 8)),
      sim: files.sim,
      supabaseAuth: auth,
      settled: () => settled,
      ledger: () => files.sim,
    );
  });
  tearDown(() => files.close());

  StepState? o07() => SqliteOnboardingProgressStore(
    files.sim,
    clock: FakeClock(DateTime.utc(2026, 12, 8)),
  ).lastRecord('o_07')?.state;

  Future<ActionResult> run() => acts.run(SettingsActionId.supabaseSignIn);

  test(
    '🔴 통과 = 넘김 값으로 로그인 · 새로고침 토큰 금고 · 칸 비움 · o_07 진행 중 · 표본 OK 글자',
    () async {
      final ActionResult r = await run();
      expect(r.id, SettingsActionId.supabaseSignIn);
      expect(r.level, UiLevel.ok);
      expect(r.headline, '로그인했습니다. SQL 단계가 남았습니다.');
      expect(r.reasonCode, isNull);
      expect(r.retryable, isFalse);
      expect(requests, hasLength(2));
      expect(requests.first.url.queryParameters['grant_type'], 'password');
      expect(jsonDecode(requests.first.body), <String, Object?>{
        'email': _email,
        'password': _password,
      });
      // 🆕 R276 ⓔ — 로그인 통과 뒤 공개 가입 확인 1회(GET · 공개 키 머리만 · 접근 토큰 · 본문 0).
      final http.Request s = requests[1];
      expect((s.method, s.url.toString()), ('GET', '$_url/auth/v1/settings'));
      expect(s.headers['apikey'], _pub);
      expect(s.headers.containsKey('authorization'), isFalse);
      expect(s.body, isEmpty);
      expect(vault.peek('supabase.refresh_token'), isNotNull);
      expect(auth.userId, 'uid-1');
      expect(draft.cleared, 1);
      expect(o07(), StepState.inProgress);
      expect(await acts.watch(r.actionRunId).first, r);
      expect(r.toString(), isNot(contains(_password)));
      expect(r.toString(), isNot(contains(_email)));
    },
  );

  for (final (int code, String reason, UiLevel level, bool retry, String text)
      in <(int, String, UiLevel, bool, String)>[
        (
          400,
          'SUPABASE_CREDENTIALS_REJECTED',
          UiLevel.blocked,
          false,
          '이메일 또는 비밀번호가 맞지 않습니다. 비밀번호 관리자의 값을 다시 확인하세요.',
        ),
        (
          429,
          'SUPABASE_RATE_LIMITED',
          UiLevel.watch,
          true,
          '시도가 너무 잦습니다. 잠시 뒤 다시 로그인하세요.',
        ),
        (
          401,
          'SUPABASE_UNAUTHORIZED',
          UiLevel.blocked,
          false,
          '연결 키가 거절되었습니다. 연결 단계를 다시 확인하세요.',
        ),
        (
          503,
          'SUPABASE_SERVER_ERROR',
          UiLevel.watch,
          true,
          '서버가 응답하지 못했습니다. 잠시 뒤 다시 로그인하세요.',
        ),
      ]) {
    // 🆕 R505(미결 781 ⓑ) — 키 거절만 진척에 적는다(처음 설정에서도 같은 화면이 주소 · 공개 키 칸으로 바뀐다).
    final bool rejected = code == 401;
    test(
      '🔴 HTTP $code = $reason · 칸도 비운다 · 진척 ${rejected ? '= 실패(연결 칸으로)' : '그대로'} · 금고 0',
      () async {
        respond = (_) async => http.Response('{"error":"x"}', code);
        final ActionResult r = await run();
        expect(r.reasonCode, reason);
        expect(r.level, level);
        expect(r.retryable, retry);
        expect(r.headline, text);
        expect(draft.cleared, 1);
        expect(o07(), rejected ? StepState.failed : isNull);
        expect(vault.peek('supabase.refresh_token'), isNull);
      },
    );
  }

  test('망 끊김 = SUPABASE_NETWORK(재시도)', () async {
    respond = (_) async => throw http.ClientException('끊김');
    final ActionResult r = await run();
    expect(r.reasonCode, 'SUPABASE_NETWORK');
    expect(r.retryable, isTrue);
  });

  test('칸 없음 · 비밀번호 빔 = SUPABASE_AUTH_INPUT_INVALID · 망 0', () async {
    handoff.detachSupabaseLogin(draft);
    expect((await run()).reasonCode, 'SUPABASE_AUTH_INPUT_INVALID');
    handoff.attachSupabaseLogin(draft);
    draft.password = null;
    final ActionResult r = await run();
    expect(r.reasonCode, 'SUPABASE_AUTH_INPUT_INVALID');
    expect(r.headline, '이메일과 비밀번호를 모두 붙여 넣으세요.');
    expect(requests, isEmpty);
  });

  test('🔴 금고 쓰기 실패 = SUPABASE_AUTH_VAULT_FAILED(인증 쪽 글자)', () async {
    vault.failWritesTo.add('supabase.refresh_token');
    final ActionResult r = await run();
    expect(r.reasonCode, 'SUPABASE_AUTH_VAULT_FAILED');
    expect(r.headline, '로그인 상태를 이 기기에 저장하지 못했습니다. 다시 로그인하세요.');
    expect(o07(), isNull);
  });

  test('🔴 이미 VERIFIED = 진행 중으로 내리지 않는다', () async {
    SqliteOnboardingProgressStore(
      files.sim,
      clock: FakeClock(DateTime.utc(2026, 12, 8)),
    ).record('o_07', StepState.verified);
    expect((await run()).level, UiLevel.ok);
    expect(o07(), StepState.verified);
  });

  test('두 번 누름 = 한 번 로그인 · 같은 결과 · 끝나면 다시', () async {
    hold = Completer<void>();
    final Future<ActionResult> a = run();
    final Future<ActionResult> b = run();
    await pumpEventQueue();
    expect(requests, hasLength(1));
    hold!.complete();
    expect(identical(await a, await b), isTrue);
    expect(requests, hasLength(2), reason: '로그인 1 + 가입 확인 1');
    hold = null;
    draft
      ..email = _email
      ..password = _password;
    await run();
    expect(requests, hasLength(4));
  });

  group('🆕 미결 243 ⓔ(R276 · K349 ④) — 로그인 통과 뒤 공개 가입 확인', () {
    test('🔴 열림 = SUPABASE_SIGNUP_OPEN(막힘 · 다시 해 볼 만함 · 할 일 = 대시보드에서 가입 끄기) · 로그인 상태 금고에 둠 · o_07 진행 중', () async {
      respond = (http.Request r) async =>
          _isSettings(r) ? _settings(false) : _tokens();
      final ActionResult r = await run();
      expect(
        (r.reasonCode, r.level, r.retryable),
        ('SUPABASE_SIGNUP_OPEN', UiLevel.blocked, true),
      );
      expect(r.headline, contains('누구나 가입할 수 있게 열려 있습니다'));
      expect(r.headline, contains('Allow new users to sign up'));
      expect(vault.peek('supabase.refresh_token'), isNotNull);
      expect(auth.userId, 'uid-1');
      expect(o07(), StepState.inProgress);
      expect(draft.cleared, 1);
      expect(r.toString(), isNot(contains(_password)));
    });

    for (final (
          String name,
          Future<http.Response> Function() settings,
          String reason,
        )
        in <(String, Future<http.Response> Function(), String)>[
          (
            '서버 오류',
            () async => http.Response('{}', 503),
            'SUPABASE_SERVER_ERROR',
          ),
          (
            '키 거절',
            () async => http.Response('{}', 401),
            'SUPABASE_UNAUTHORIZED',
          ),
          (
            '칸 없음',
            () async => http.Response('{"external":{}}', 200),
            'SUPABASE_BAD_RESPONSE',
          ),
          ('글자 꼴', () async => _settings('false'), 'SUPABASE_BAD_RESPONSE'),
          (
            'JSON 아님',
            () async => http.Response('<html>', 200),
            'SUPABASE_BAD_RESPONSE',
          ),
          (
            '망 끊김',
            () async => throw http.ClientException('끊김'),
            'SUPABASE_NETWORK',
          ),
        ]) {
      test(
        '🔴 확인 못 함($name) = $reason(로그인 결과와 같은 전송 글자 · 모름 = 통과 아님) · 로그인 상태 둠',
        () async {
          respond = (http.Request r) async =>
              _isSettings(r) ? settings() : _tokens();
          final ActionResult r = await run();
          expect(r.reasonCode, reason);
          expect(r.level, isNot(UiLevel.ok));
          expect(r.headline, isNot('로그인했습니다. SQL 단계가 남았습니다.'));
          expect(vault.peek('supabase.refresh_token'), isNotNull);
          expect(o07(), StepState.inProgress);
          expect(requests, hasLength(2));
        },
      );
    }

    test('로그인 실패 = 가입 확인 0(망 1번)', () async {
      respond = (http.Request r) async => http.Response('{}', 400);
      expect((await run()).reasonCode, 'SUPABASE_CREDENTIALS_REJECTED');
      expect(requests, hasLength(1));
      expect(requests.where(_isSettings), isEmpty);
    });
  });

  // 🆕 R491(미결 743) — 처음 설정이 끝난 폰이 «연결»에서 다시 로그인한다.
  group('🔴 R491 다시 로그인(처음 설정이 끝난 폰)', () {
    void had(StepState st, {String? code}) => SqliteOnboardingProgressStore(
      files.sim,
      clock: FakeClock(DateTime.utc(2026, 12, 1)),
    ).record('o_07', st, failureReasonCode: code);

    ({StepState state, DateTime at, String? code}) last() {
      final r = SqliteOnboardingProgressStore(
        files.sim,
        clock: FakeClock(DateTime.utc(2026, 12, 8)),
      ).lastRecord('o_07')!;
      return (
        state: r.state,
        at: r.updatedAtUtc.toUtc(),
        code: r.failureReasonCode,
      );
    }

    setUp(() => settled = true);

    for (final StepState before in <StepState>[
      StepState.verified,
      StepState.inProgress,
      StepState.failed,
    ]) {
      test(
        '통과 = VERIFIED 를 지금 시각으로 다시 적음 · SQL 이 남았다고 하지 않음(앞 상태 ${before.name})',
        () async {
          had(before);
          final ActionResult r = await run();
          expect(
            (r.level, r.headline, r.reasonCode),
            (UiLevel.ok, '다시 로그인했습니다. 앱을 다시 켜지 않아도 새 로그인이 적용됩니다.', null),
          );
          expect(vault.peek('supabase.refresh_token'), isNotNull);
          expect(last(), (
            state: StepState.verified,
            at: DateTime.utc(2026, 12, 8),
            code: null,
          ));
        },
      );
    }

    test('공개 가입이 열림 = 막힘 글자 그대로 · 확인 시각을 새로 적지 않음 · 로그인은 저장됨', () async {
      had(StepState.verified);
      respond = (http.Request r) async =>
          _isSettings(r) ? _settings(false) : _tokens();
      expect((await run()).reasonCode, 'SUPABASE_SIGNUP_OPEN');
      expect(last().at, DateTime.utc(2026, 12, 1));
      expect(vault.peek('supabase.refresh_token'), isNotNull);
    });

    test('🔴 서버가 공개 키를 거절 = o_07 FAILED(주소 · 공개 키 칸으로 바뀌게) · 코드', () async {
      had(StepState.verified);
      respond = (_) async => http.Response('{}', 401);
      final ActionResult r = await run();
      expect(
        (r.reasonCode, r.level),
        ('SUPABASE_UNAUTHORIZED', UiLevel.blocked),
      );
      expect(last(), (
        state: StepState.failed,
        at: DateTime.utc(2026, 12, 8),
        code: 'SUPABASE_UNAUTHORIZED',
      ));
    });

    test(
      '🔴 연결 값이 이 폰에 없음 = 오류로 터지지 않고 그 값을 넣으라고 말한다 · FAILED · 망 0',
      () async {
        had(StepState.verified);
        await vault.delete(SupabaseSecretIds.projectUrl);
        final ActionResult r = await run();
        expect(
          (r.reasonCode, r.level),
          ('SUPABASE_NOT_CONFIGURED', UiLevel.blocked),
        );
        expect(r.headline, contains('프로젝트 주소와 키를 먼저 붙여 넣으세요'));
        expect(last().state, StepState.failed);
        expect(requests, isEmpty);
      },
    );

    for (final (String name, int? code) in <(String, int?)>[
      ('비밀번호 틀림', 400),
      ('과속', 429),
      ('서버', 503),
      ('망', null),
    ]) {
      test('$name = 진척 그대로(로그인 칸에서 다시 한다)', () async {
        had(StepState.verified);
        respond = (_) async => code == null
            ? throw http.ClientException('끊김')
            : http.Response('{}', code);
        expect((await run()).level, isNot(UiLevel.ok));
        expect(last(), (
          state: StepState.verified,
          at: DateTime.utc(2026, 12, 1),
          code: null,
        ));
      });
    }
  });

  // 🆕 R496(01 §8 미결 750) — 로그인은 되지만 이 폰을 등록한 계정이 아니면 다음 깨어남부터 주문이 모두 멈춘다.
  group('🆕 미결 750(R496) — 다시 로그인한 계정이 이 폰을 등록한 계정인가', () {
    void claimed({RecoveryCardState state = RecoveryCardState.claimed}) =>
        SqliteRecoveryCardStore(
          files.sim,
          clock: FakeClock(DateTime.utc(2026, 12, 1)),
        ).append(
          commandId: 'CLAIM-${state.wire}',
          state: state,
          hash: 'sha256:${'a' * 32}:${'b' * 64}',
          epoch: state == RecoveryCardState.claimed ? 1 : null,
        );

    /// [rows] = 로그인한 계정으로 읽은 이 폰의 등록 행(수 = HTTP 상태 · null = 끊김).
    void server(Object? rows) => respond = (http.Request r) async {
      if (_isDevice(r)) {
        if (rows == null) throw http.ClientException('끊김');
        return rows is int
            ? http.Response('{}', rows)
            : http.Response(rows as String, 200);
      }
      return _isSettings(r) ? _settings(true) : _tokens();
    };

    ({StepState state, DateTime at}) last() {
      final r = SqliteOnboardingProgressStore(
        files.sim,
        clock: FakeClock(DateTime.utc(2026, 12, 8)),
      ).lastRecord('o_07')!;
      return (state: r.state, at: r.updatedAtUtc.toUtc());
    }

    setUp(() {
      settled = true;
      SqliteOnboardingProgressStore(
        files.sim,
        clock: FakeClock(DateTime.utc(2026, 12, 1)),
      ).record('o_07', StepState.verified);
    });

    test('🔴 등록한 계정 = 로그인 → 이 폰의 행 읽기 → 가입 확인 → 통과(리스 RPC 0)', () async {
      claimed();
      server('[{"device_id":"dev-1"}]');
      expect((await run()).level, UiLevel.ok);
      expect(
        requests.map((http.Request r) => '${r.method} ${r.url.path}'),
        <String>[
          'POST /auth/v1/token',
          'GET /rest/v1/app_device',
          'GET /auth/v1/settings',
        ],
      );
      expect(vault.peek('supabase.refresh_token'), isNotNull);
      expect(last().at, DateTime.utc(2026, 12, 8));
    });

    test('🔴 다른 계정 = 그렇게 말한다 · 로그인을 저장하지 않는다 · «확인됨»을 새로 적지 않는다', () async {
      claimed();
      server('[]');
      final ActionResult r = await run();
      expect(
        (r.level, r.reasonCode, r.headline),
        (
          UiLevel.blocked,
          'LEASE_DEVICE_NOT_ELIGIBLE',
          kSupabaseOtherAccount.headline,
        ),
      );
      expect(vault.peek('supabase.refresh_token'), isNull);
      expect(auth.userId, isNull);
      expect(draft.cleared, 1, reason: '비밀번호는 남기지 않는다');
      // 🔴 FAILED 로 내리면 화면이 주소 · 공개 키 칸으로 바뀐다 — 연결 값은 맞다.
      expect(last(), (
        state: StepState.verified,
        at: DateTime.utc(2026, 12, 1),
      ));
    });

    for (final (String name, Object? rows, String code)
        in <(String, Object?, String)>[
          ('망 끊김', null, 'SUPABASE_NETWORK'),
          ('서버 장애', 503, 'SUPABASE_SERVER_ERROR'),
          ('거절', 401, 'SUPABASE_UNAUTHORIZED'),
        ]) {
      test('🔴 $name = 모른다고 말한다(«다른 계정» 0) · 진척 그대로', () async {
        claimed();
        server(rows);
        final ActionResult r = await run();
        expect(
          (r.level, r.reasonCode, r.retryable),
          (UiLevel.watch, code, true),
        );
        expect(r.headline, isNot(kSupabaseOtherAccount.headline));
        expect(vault.peek('supabase.refresh_token'), isNull);
        expect(last(), (
          state: StepState.verified,
          at: DateTime.utc(2026, 12, 1),
        ));
      });
    }

    test('🔴 처음 설정 중 = 묻지 않는다(아직 등록 전)', () async {
      settled = false;
      claimed();
      server('[]');
      expect((await run()).level, UiLevel.ok);
      expect(requests.where(_isDevice), isEmpty);
    });

    for (final RecoveryCardState? s in <RecoveryCardState?>[
      null,
      RecoveryCardState.pending,
      RecoveryCardState.rejected,
    ]) {
      test('🔴 이 폰이 운영 권한을 얻은 적 없음(${s?.name ?? '기록 0'}) = 막지 않는다', () async {
        if (s != null) claimed(state: s);
        server('[]');
        expect((await run()).level, UiLevel.ok);
        expect(requests.where(_isDevice), isEmpty);
        expect(vault.peek('supabase.refresh_token'), isNotNull);
      });
    }

    test('🔴 실전 · 넘겨받은 폰 = 장부의 운영 권한 세대로 안다(첫 클레임 기록이 없어도 묻는다)', () async {
      files.sim.execute(
        'INSERT INTO sync_state (target, status, operator_epoch, updated_at) '
        "VALUES ('SUPABASE', 'OK', 3, '2026-12-01T00:00:00.000Z')",
      );
      server('[]');
      expect((await run()).reasonCode, 'LEASE_DEVICE_NOT_ELIGIBLE');
    });
  });

  test('args 더 = ArgumentError · Auth 없음 = 구현 없음', () async {
    await expectLater(
      acts.run(
        SettingsActionId.supabaseSignIn,
        args: const <String, String>{'x': '1'},
      ),
      throwsA(isA<ArgumentError>()),
    );
    final OperatorSettingsActions bare = OperatorSettingsActions(
      secrets: handoff,
      vault: vault,
      clientOf: (KisCredentials c) => KisRestClient(
        MockClient((_) async => http.Response('', 500)),
        c,
        environment: c.environment,
      ),
      clock: FakeClock(DateTime.utc(2026, 12, 8)),
    );
    await expectLater(
      bare.run(SettingsActionId.supabaseSignIn),
      throwsA(isA<UnsupportedError>()),
    );
    expect(requests, isEmpty);
  });

  test('🔴 저장된 연결 정보가 없음 = 먼저 넣으라고 말하고 연결 칸으로(R505) · 칸은 비운다 · 망 0', () async {
    await vault.delete(SupabaseSecretIds.projectUrl);
    final ActionResult r = await run();
    expect(r.level, UiLevel.blocked);
    expect(r.headline, contains('프로젝트 주소와 키를 먼저 붙여 넣으세요'));
    expect(o07(), StepState.failed);
    expect(draft.cleared, 1);
    expect(requests, isEmpty);
  });
}
