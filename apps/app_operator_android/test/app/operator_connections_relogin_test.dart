// R491(설계 13 §8 R491 · 01 §8 미결 743) — 처음 설정이 끝난 폰의 «연결» → 다시 로그인 · 새 토큰(실제 앱 루트 · 실제 주입 목록 · 실 SQLite).
//
// 🔵 잡는 것: ① Supabase 줄을 누르면 로그인 칸이 선다(주소 · 공개 키 칸 · SQL 칸 0) → 로그인하면 금고에 저장 · 셸에 그대로 ·
//    도는 엔진이 쥔 같은 Auth 가 새 세션 · 돌아가면 줄이 «연결됨» ② 공개 키가 거절되면 같은 화면이 주소 · 공개 키 칸 → 로그인 칸으로 이어진다
//    ③ GitHub 줄을 누르면 토큰 칸이 선다 → 저장 · 새 만료일 ④ 셋 다 = 모의 · 실전 · 기기를 넘겨받은(X1) 새 폰.
//    ⑤ 🆕 R496(미결 750) — 이 폰을 등록한 계정이 아니면 그렇게 말하고 «연결됨»이 되지 않는다 · 확인하지 못하면 모른다고 말한다 ·
//    쓰던 로그인이 있으면 그대로 산다.
//    ⑥ 🆕 R496(미결 746) — 생존 신호 줄 → 감시 보드 → «키 바꾸기» → 두 키 칸 → 저장 → 줄이 다시 선다 · 체크 묶음 = 지금 장부의 것.
// 🔴 시험 값은 이어 붙여 만든다(저장소에 키 · 토큰 꼴 리터럴 0 · 실 서버 호출 0).

import 'dart:convert';
import 'dart:io';

import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_shell.dart';
import 'package:app_operator_android/app/operator_view.dart';
import 'package:app_operator_android/engine/engine_boot.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/main.dart';
import 'package:app_operator_android/secret/github_archive_connect_field.dart'
    show GithubArchiveConnectField, GithubArchivePasteField;
import 'package:app_operator_android/secret/healthchecks_connect_field.dart'
    show HealthchecksConnectField, HealthchecksPasteField;
import 'package:app_operator_android/secret/supabase_connect_field.dart'
    show SupabaseConnectField, SupabasePasteField;
import 'package:app_operator_android/secret/supabase_login_field.dart'
    show SupabaseLoginField, SupabaseLoginPanel;
import 'package:app_operator_android/secret/supabase_sql_field.dart'
    show SupabaseSqlField;
import 'package:core_engine/core_engine.dart'
    show BackupManifest, MigrationKind, RecoveryStep, TrustedClock;
import 'package:core_engine/testing.dart' show MemorySecretVault;
import 'package:data_sync/data_sync.dart'
    show
        GithubArchiveOnboarding,
        GithubArchiveRepoFile,
        HealthchecksClient,
        HealthchecksOnboarding,
        RecoveryCardState,
        SqliteOnboardingProgressStore,
        SqliteRecoveryCardStore,
        SqliteRecoveryJournal,
        SupabaseAuth,
        SupabaseAuthFailure,
        SupabaseRoundTripState,
        SupabaseServerTime,
        kHealthchecksRekeyed,
        kSupabaseOtherAccount,
        supabaseUnconfirmedOutcome;
import 'package:domain_contracts/domain_contracts.dart'
    show AppRoutes, OperatingMode, RunMode, StepState;
import 'package:flutter/material.dart' hide StepState;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqlite3/sqlite3.dart' show Database;
import 'package:ui_settings/ui_settings.dart' show Connections;
import 'package:ui_shell/ui_shell.dart';

import '../engine/support.dart';

final String _host = '${'q' * 12}${'7' * 8}.supabase.co';
final String _url = 'https://$_host';
final String _oldKey = 'sb_${'publishable'}_${'K' * 12}${'4' * 10}';
final String _newKey = 'sb_${'publishable'}_${'N' * 12}${'5' * 10}';
const String _email = 'owner@example.com';
final String _password = 'pw-${'Z' * 16}';
final String _refresh = 'ref-${'R' * 10}';
final String _access = 'acc-${'A' * 10}';
const String _repo = 'aaq-owner/aaq-archive';
final String _token = 'github_pat_${'R' * 22}_${'3' * 59}';
const String _device = 'dev-new';
final String _oldApi = 'ak${'O' * 15}${'1' * 15}';
final String _newApi = 'ak${'R' * 15}${'3' * 15}';
final String _oldPing = 'pk${'O' * 10}${'1' * 10}';
final String _newPing = 'pk${'Q' * 10}${'7' * 10}';

class _Trusted implements TrustedClock {
  const _Trusted(this.at);
  final DateTime at;
  @override
  DateTime? trustedNowUtc() => at;
}

/// 어떤 폰인가.
enum _Phone {
  sim('모의 중인 폰'),
  live('실전 폰'),
  x1('기기를 넘겨받은 새 폰(이 폰의 처음 설정 기록 0)');

  const _Phone(this.label);
  final String label;
}

void main() {
  tearDownAll(deleteTempDirs);

  late FakeClock clock;
  late Directory dir;
  late LedgerFiles files;
  late MemorySecretVault vault;
  late SupabaseAuth auth;
  late OperatorRuntime rt;
  late ProviderContainer container;
  late List<String> calls;
  late String goodKey;
  late int trips;
  late http.Response Function() device;
  late Map<String, String> checks;
  String? board;

  http.Response json(
    Object body, [
    int code = 200,
    Map<String, String> headers = const <String, String>{},
  ]) => http.Response(jsonEncode(body), code, headers: headers);

  Future<http.Response> supabase(http.Request r) async {
    calls.add(
      '${r.url.pathSegments.last} ${r.url.queryParameters['grant_type'] ?? ''}'
          .trim(),
    );
    if (r.headers['apikey'] != goodKey) return http.Response('{}', 401);
    return switch (r.url.path) {
      '/auth/v1/health' => http.Response(
        '{}',
        200,
        headers: const <String, String>{
          'date': 'Tue, 02 Mar 2027 00:30:00 GMT',
        },
      ),
      '/auth/v1/settings' => json(<String, Object?>{'disable_signup': true}),
      '/auth/v1/token' => json(<String, Object?>{
        'access_token': _access,
        'expires_in': 3600,
        'refresh_token': _refresh,
        'user': <String, Object?>{'id': 'uid-1'},
      }),
      // 🆕 R496 — 로그인한 계정으로 읽은 이 폰의 등록 행(그 계정의 기기만 보인다).
      '/rest/v1/app_device' => device(),
      _ => http.Response('?', 500),
    };
  }

  Future<http.Response> github(http.Request r) async {
    calls.add('${r.method} ${r.url.pathSegments.skip(3).join('/')}'.trim());
    if (r.headers['Authorization'] != 'Bearer $_token') {
      return http.Response('{}', 401);
    }
    return switch ((r.method, r.url.pathSegments.skip(3).join('/'))) {
      ('GET', '') => json(
        <String, Object?>{'private': true, 'default_branch': 'main'},
        200,
        const <String, String>{
          'github-authentication-token-expiration': '2028-02-28 03:00:00 UTC',
        },
      ),
      ('GET', 'git/ref/heads/main') => json(<String, Object?>{
        'object': <String, Object?>{'sha': 'c0'},
      }),
      ('POST', 'git/commits') => json(<String, Object?>{'sha': 'c1'}, 201),
      ('PATCH', 'git/refs/heads/main') => json(<String, Object?>{}),
      ('GET', _) => json(<String, Object?>{
        'tree': <String, Object?>{'sha': 'tree-c0'},
      }),
      _ => http.Response('?', 500),
    };
  }

  String uuidOf(String slug) =>
      '${slug.hashCode.toRadixString(16).padLeft(8, '0').substring(0, 8)}-'
      '${'b' * 4}-4${'c' * 3}-8${'d' * 3}-${'e' * 12}';

  /// 가짜 healthchecks — 새 키의 (빈) 프로젝트 · 옛 키는 죽었다.
  Future<http.Response> healthchecks(http.Request r) async {
    final List<String> seg = r.url.pathSegments
        .where((String s) => s.isNotEmpty)
        .toList();
    if (r.url.host == 'hc-ping.com') {
      if (seg[0] != _newPing || !checks.containsKey(seg[1])) {
        return http.Response('not found', 404);
      }
      checks[seg[1]] = 'up';
      return http.Response('OK', 200);
    }
    if (r.headers['X-Api-Key'] != _newApi) return http.Response('no', 401);
    Map<String, Object?> one(String slug) => <String, Object?>{
      'name': slug,
      'slug': slug,
      'status': checks[slug],
      'uuid': uuidOf(slug),
    };
    if (seg.last == 'channels') {
      return json(<String, Object?>{
        'channels': <Object?>[
          <String, Object?>{'kind': 'email'},
        ],
      });
    }
    if (seg.last == 'pause') {
      final String slug = checks.keys.singleWhere(
        (String s) => uuidOf(s) == seg[seg.length - 2],
      );
      checks[slug] = 'paused';
      return json(one(slug));
    }
    if (r.method == 'POST') {
      final String slug =
          (jsonDecode(r.body) as Map<String, Object?>)['slug']! as String;
      final bool exists = checks.containsKey(slug);
      checks.putIfAbsent(slug, () => 'new');
      return json(one(slug), exists ? 200 : 201);
    }
    final String? only = r.url.queryParameters['slug'];
    return json(<String, Object?>{
      'checks': <Object?>[
        for (final String s in checks.keys)
          if (only == null || only == s) one(s),
      ],
    });
  }

  setUp(() {
    checks = <String, String>{};
    clock = FakeClock(kst(2027, 3, 2, 9, 30));
    dir = tempLedgerDir();
    files = openFiles(dir, clock);
    calls = <String>[];
    goodKey = _oldKey;
    trips = 0;
    device = () => json(<Object?>[
      <String, Object?>{'device_id': _device},
    ]);
    board = null;
    vault = MemorySecretVault(<String, String>{
      'supabase.project_url': _url,
      'supabase.publishable_key': _oldKey,
      'healthchecks.api_key': _oldApi,
      'healthchecks.ping_key': _oldPing,
    });
    auth = SupabaseAuth(
      MockClient(supabase),
      vault,
      clock: clock,
      deviceId: _device,
    );
    rt = OperatorRuntime(
      files: files,
      clock: clock,
      vault: vault,
      deviceId: _device,
      trusted: _Trusted(clock.nowUtc()),
      kisHttp: MockClient((http.Request r) async => http.Response('', 500)),
      supabaseAuth: auth,
      supabaseTime: SupabaseServerTime(MockClient(supabase), vault),
      // 처음 설정의 «SQL → 왕복»이 조립된 폰(= 실제 앱) — 끝난 뒤에는 돌지 않는다.
      supabaseRoundTrip: () async {
        trips++;
        return SupabaseRoundTripState.passed;
      },
      githubArchiveOnboarding: GithubArchiveOnboarding(MockClient(github)),
      githubArchiveRepo: GithubArchiveRepoFile('${dir.path}/repo.json'),
      watchdogRemote: HealthchecksClient(MockClient(healthchecks), vault),
      healthchecksOnboarding: HealthchecksOnboarding(
        MockClient(healthchecks),
        vault,
      ),
    );
    container = ProviderContainer(overrides: operatorShellOverrides(rt));
  });
  tearDown(() => files.close());

  SqliteOnboardingProgressStore progress() =>
      SqliteOnboardingProgressStore(files.sim, clock: clock);

  /// 다른 폰에서 넘겨받아 복구를 끝낸 실전 원장(이 폰의 처음 설정 기록 = 없음).
  void handedOver() {
    final Database live = writeLiveMode(dir, clock);
    final String run =
        SqliteRecoveryJournal(
              live,
              deviceId: _device,
              trusted: _Trusted(clock.nowUtc()),
            )
            .start(
              kind: MigrationKind.plan,
              operatingMode: OperatingMode.autoTrade,
              decisionId: 'D03-x',
              operatorEpoch: 3,
              // 넘겨받을 때 운영 권한을 얻었다(실제 받기 · 비상 복원이 늘 적는 줄).
              leaseClaimedAtUtc: clock.nowUtc(),
              manifest: BackupManifest(
                sha256: 'a' * 64,
                chainHash: '3f9a1c07${'0' * 56}',
                authoredDate: '2027-03-01',
                schemaVersion: 1,
                hashFormatVersion: 1,
                operatorEpoch: 2,
                writerDeviceId: 'dev-old',
              ),
            )
            .runId!;
    for (final RecoveryStep st in <RecoveryStep>[
      RecoveryStep.gapRebuilt,
      RecoveryStep.goldenSelfTest,
      RecoveryStep.checklistConfirmed,
      RecoveryStep.biometricConfirmed,
    ]) {
      live.execute(
        'INSERT INTO migration_step (run_id, step, state, detail_json, at) '
        "VALUES (?, ?, 'DONE', '{}', '2027-03-01T01:05:00.000Z')",
        <Object?>[run, st.wire],
      );
    }
    live.close(); // 엔진 원장 묶음이 다시 연다.
  }

  Future<void> settle(WidgetTester tester) async {
    for (int i = 0; i < 4; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 15)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
    }
    expect(tester.takeException(), isNull);
  }

  /// 처음 설정이 끝난 폰을 켜고 «연결»을 연다.
  Future<void> openConnections(WidgetTester tester, _Phone phone) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (MethodCall c) async {
        if (c.method == 'Clipboard.getData') {
          return board == null ? null : <String, Object?>{'text': board};
        }
        if (c.method == 'Clipboard.setData') {
          board = (c.arguments as Map<Object?, Object?>)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    if (phone == _Phone.x1) {
      handedOver();
    } else {
      writeSimMode(files.sim, clock, committed: OperatingMode.autoTrade);
      if (phone == _Phone.live) writeLiveMode(dir, clock);
      // 처음 설정의 마지막 단계에서 운영 권한을 얻었다(이 폰이 그 계정에 등록됐다).
      SqliteRecoveryCardStore(files.sim, clock: clock).append(
        commandId: 'CLAIM-1',
        state: RecoveryCardState.claimed,
        hash: 'sha256:${'a' * 32}:${'b' * 64}',
        epoch: 1,
      );
      progress()
        ..record('o_07', StepState.verified)
        ..record(
          'o_08',
          StepState.verified,
          verifiedUntil: DateTime.utc(2027, 3, 5),
        );
    }
    // 처음 설정은 며칠 전에 끝났다.
    clock.now = clock.now.add(const Duration(days: 1));
    rt.view.value = operatorViewOf(
      (await tester.runAsync(() => bootEngine(files, clock: clock)))!,
      files,
    );
    expect(
      rt.view.value!.flags.runMode == RunMode.live,
      phone != _Phone.sim,
      reason: '시험 세상이 그 폰이 맞나',
    );
    // 시험 글꼴은 넓어 줄이 많이 접힌다 — 결과 글까지 한 화면에 들어오게 길게 둔다.
    tester.view.physicalSize = const Size(390, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const AutoAlphaQuantOperatorApp(shell: true),
      ),
    );
    await settle(tester);
    container.read(shellLinkOpenerProvider).open(AppRoutes.settingsConnections);
    await settle(tester);
    expect(find.byType(Connections), findsOneWidget);
  }

  Future<void> tapOn(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pump();
    await tester.tap(f);
    await settle(tester);
  }

  Future<void> paste(WidgetTester tester, String id, String value) async {
    board = value;
    await tapOn(tester, find.byKey(Key('$id-paste')));
  }

  Future<void> login(WidgetTester tester) async {
    await paste(
      tester,
      'm4-supabase-login-${SupabaseLoginField.email.name}',
      _email,
    );
    await paste(
      tester,
      'm4-supabase-login-${SupabaseLoginField.password.name}',
      _password,
    );
    await tapOn(tester, find.byKey(const Key('o03-run')));
  }

  Finder row(int i, String text) => find.descendant(
    of: find.byKey(ValueKey<String>('m9s07-row-$i')),
    matching: find.text(text),
  );

  Future<void> back(WidgetTester tester) async {
    container.read(shellNavigatorKeyProvider).currentState!.pop();
    await settle(tester);
    expect(find.byType(OnboardingStepDetail), findsNothing);
    expect(find.byType(Connections), findsOneWidget);
  }

  /// 60초 클립보드 정리 타이머를 흘려보내고 내린다.
  Future<void> close(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 61));
    await settle(tester); // 1분 주기가 시작한 파일 읽기를 끝낸다.
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
  }

  for (final _Phone phone in _Phone.values) {
    group(phone.label, () {
      testWidgets(
        '🔴 Supabase 줄 = 로그인 칸 → 저장 · 셸 그대로 · 도는 엔진의 로그인이 새것 · 줄 «연결됨»',
        (WidgetTester tester) async {
          await openConnections(tester, phone);
          expect(row(1, '로그인 풀림'), findsOneWidget);
          await tapOn(
            tester,
            find.byKey(const ValueKey<String>('m9s07-row-1')),
          );
          expect(find.byType(OnboardingStepDetail), findsOneWidget);
          expect(find.byKey(const Key('o02-missing')), findsNothing);
          expect(find.byType(SupabaseLoginPanel), findsOneWidget);
          expect(find.byType(SupabaseConnectField), findsNothing);
          // 처음 설정에서 끝난 SQL 을 다시 시키지 않는다.
          expect(find.byType(SupabaseSqlField), findsNothing);
          expect(find.textContaining('SQL'), findsNothing);
          await login(tester);
          expect(calls, <String>['token password', 'app_device', 'settings']);
          expect(
            find.text('다시 로그인했습니다. 앱을 다시 켜지 않아도 새 로그인이 적용됩니다.'),
            findsOneWidget,
          );
          expect(vault.peek('supabase.refresh_token'), _refresh);
          // 처음 설정으로 끌려가지 않는다.
          expect(find.byType(ShellRoot), findsOneWidget);
          expect(find.byType(OnboardingStepDetail), findsOneWidget);
          expect(find.byType(SupabaseLoginPanel), findsOneWidget);
          expect(find.textContaining('SQL'), findsNothing);
          expect(trips, 0, reason: '끝난 폰은 왕복을 다시 돌지 않는다');
          // 엔진(운영 권한 · 올리기 · 명령 받기)이 같이 쓰는 그 Auth — 새 세션을 바로 쓴다(망 0).
          expect(await auth.accessToken(), _access);
          expect(calls, hasLength(3));
          await back(tester);
          expect(row(1, '연결됨'), findsOneWidget);
          expect(row(1, '03-03 09:30 확인됨'), findsOneWidget);
          await close(tester);
        },
      );

      testWidgets(
        '🔴 이 폰을 등록한 계정이 아님 = 그렇게 말한다 · 줄은 «로그인 풀림» 그대로 · 맞는 계정이면 바로 이어진다',
        (WidgetTester tester) async {
          final http.Response Function() mine = device;
          device = () => json(<Object?>[]);
          await openConnections(tester, phone);
          await tapOn(
            tester,
            find.byKey(const ValueKey<String>('m9s07-row-1')),
          );
          await login(tester);
          expect(calls, <String>['token password', 'app_device']);
          expect(find.text(kSupabaseOtherAccount.headline), findsOneWidget);
          expect(find.textContaining('다시 로그인했습니다'), findsNothing);
          expect(vault.peek('supabase.refresh_token'), isNull);
          // 연결 값은 맞다 — 주소 · 공개 키 칸으로 바뀌지 않는다.
          expect(find.byType(SupabaseLoginPanel), findsOneWidget);
          expect(find.byType(SupabaseConnectField), findsNothing);
          await back(tester);
          expect(row(1, '연결됨'), findsNothing);
          expect(row(1, '로그인 풀림'), findsOneWidget);
          // 처음에 쓴 계정으로 다시.
          device = mine;
          await tapOn(
            tester,
            find.byKey(const ValueKey<String>('m9s07-row-1')),
          );
          await login(tester);
          expect(vault.peek('supabase.refresh_token'), _refresh);
          await back(tester);
          expect(row(1, '연결됨'), findsOneWidget);
          await close(tester);
        },
      );

      testWidgets('🔴 확인하지 못함(서버 장애) = 모른다고 말한다 · «다른 계정»이라고 하지 않는다', (
        WidgetTester tester,
      ) async {
        device = () => http.Response('{}', 503);
        await openConnections(tester, phone);
        await tapOn(tester, find.byKey(const ValueKey<String>('m9s07-row-1')));
        await login(tester);
        expect(
          find.text(
            supabaseUnconfirmedOutcome(SupabaseAuthFailure.server).headline,
          ),
          findsOneWidget,
        );
        expect(find.text(kSupabaseOtherAccount.headline), findsNothing);
        expect(vault.peek('supabase.refresh_token'), isNull);
        await back(tester);
        expect(row(1, '로그인 풀림'), findsOneWidget);
        await close(tester);
      });

      testWidgets('🔴 공개 키가 거절됨 = 같은 화면이 주소 · 공개 키 칸 → 확인되면 로그인 칸 → 저장', (
        WidgetTester tester,
      ) async {
        goodKey = _newKey; // 대시보드에서 공개 키를 새로 만들었다.
        await openConnections(tester, phone);
        await tapOn(tester, find.byKey(const ValueKey<String>('m9s07-row-1')));
        await login(tester);
        expect(find.text('SUPABASE_UNAUTHORIZED'), findsOneWidget);
        expect(find.byType(SupabaseConnectField), findsOneWidget);
        expect(find.byType(SupabaseLoginPanel), findsNothing);
        await paste(tester, 'm4-supabase-${SupabasePasteField.url.name}', _url);
        await paste(
          tester,
          'm4-supabase-${SupabasePasteField.key.name}',
          _newKey,
        );
        await tapOn(tester, find.byKey(const Key('o03-run')));
        expect(find.text('서버 시각을 확인했습니다. 이어서 로그인하세요.'), findsOneWidget);
        expect(find.byType(SupabaseLoginPanel), findsOneWidget);
        expect(find.byType(SupabaseSqlField), findsNothing);
        await login(tester);
        expect(vault.peek('supabase.publishable_key'), _newKey);
        expect(vault.peek('supabase.refresh_token'), _refresh);
        expect(trips, 0);
        await back(tester);
        expect(row(1, '연결됨'), findsOneWidget);
        await close(tester);
      });

      testWidgets(
        '🔴 생존 신호 줄 → 감시 보드 → 키 바꾸기 → 두 키 칸 → 저장 · 체크 묶음 = 지금 장부의 것 · 줄이 다시 선다',
        (WidgetTester tester) async {
          await openConnections(tester, phone);
          // 키가 죽었다 — 줄은 그대로 감시 보드(체크 목록)를 연다.
          expect(row(3, '읽지 못했습니다'), findsOneWidget);
          await tapOn(
            tester,
            find.byKey(const ValueKey<String>('m9s07-row-3')),
          );
          expect(find.byType(WatchdogBoard), findsOneWidget);
          await tapOn(tester, find.byKey(const Key('w01-rekey')));
          expect(find.byType(OnboardingStepDetail), findsOneWidget);
          expect(find.byKey(const Key('o02-missing')), findsNothing);
          expect(find.byType(HealthchecksConnectField), findsOneWidget);
          await paste(
            tester,
            'm4-healthchecks-${HealthchecksPasteField.apiKey.name}',
            _newApi,
          );
          await paste(
            tester,
            'm4-healthchecks-${HealthchecksPasteField.pingKey.name}',
            _newPing,
          );
          await tapOn(tester, find.byKey(const Key('o03-run')));
          expect(find.text(kHealthchecksRekeyed.headline), findsOneWidget);
          expect(vault.peek('healthchecks.api_key'), _newApi);
          expect(vault.peek('healthchecks.ping_key'), _newPing);
          // 처음 설정으로 끌려가지 않는다.
          expect(find.byType(ShellRoot), findsOneWidget);
          final bool sim = phone == _Phone.sim;
          expect(checks.remove('sim-auto-onboarding_test'), 'paused');
          expect(checks, hasLength(8));
          for (final MapEntry<String, String> c in checks.entries) {
            expect(c.key, startsWith(sim ? 'sim-auto-' : 'live-auto-'));
            // 실전 = 켜 뒀다(안 켜면 작업이 한 번도 못 돌아도 알림이 없다).
            expect(c.value, sim ? 'new' : 'up', reason: c.key);
          }
          container.read(shellNavigatorKeyProvider).currentState!.pop();
          await settle(tester);
          await back(tester);
          // 바깥 목록은 5분 동안 다시 묻지 않는다.
          clock.now = clock.now.add(const Duration(minutes: 6));
          await tester.pump(const Duration(minutes: 1));
          await settle(tester);
          expect(row(3, sim ? '첫 신호 대기' : '정상'), findsOneWidget);
          await close(tester);
        },
      );

      testWidgets('🔴 GitHub 줄 = 토큰 칸 → 저장 · 셸 그대로 · 새 만료일', (
        WidgetTester tester,
      ) async {
        await openConnections(tester, phone);
        await tapOn(tester, find.byKey(const ValueKey<String>('m9s07-row-2')));
        expect(find.byType(OnboardingStepDetail), findsOneWidget);
        expect(find.byKey(const Key('o02-missing')), findsNothing);
        expect(find.byType(GithubArchiveConnectField), findsOneWidget);
        await paste(
          tester,
          'm4-github-${GithubArchivePasteField.repo.name}',
          _repo,
        );
        await paste(
          tester,
          'm4-github-${GithubArchivePasteField.token.name}',
          _token,
        );
        await tapOn(tester, find.byKey(const Key('o03-run')));
        // 저장소 이름은 진짜 파일이다 — 걸음마다 실제 이벤트 루프를 돈다.
        for (
          int i = 0;
          i < 40 && find.byKey(const Key('o03-result')).evaluate().isEmpty;
          i++
        ) {
          await settle(tester);
        }
        expect(
          find.descendant(
            of: find.byKey(const Key('o03-result')),
            matching: find.byIcon(Icons.check_circle_outline),
          ),
          findsOneWidget,
        );
        expect(vault.peek('github.archive_token'), _token);
        expect(await tester.runAsync(rt.githubArchiveRepo!.read), _repo);
        expect(find.byType(ShellRoot), findsOneWidget);
        await back(tester);
        expect(row(2, '연결됨'), findsOneWidget);
        expect(row(2, '토큰 만료일 2028-02-28'), findsOneWidget);
        await close(tester);
      });
    });
  }
}
