// R287 — o_07 ④ 쓰기-읽기 왕복 조립(설계 13 §8 R287 · 01 §8 미결 250 · 270) · 실 Supabase 호출 0.
//
// 🔵 잡는 것: ① 통과 = o_01 · o_07 VERIFIED(한 번) ② 🔴 도는 조건 넷(방식 고름 · 확정 전 · o_07 진행 중 · 로그인됨) — 하나라도 없으면 0번
//    ③ 통과 못 함 = 상태 그대로 · 확인 글자만 ④ 로그인 동작이 진척을 적으면 주기를 기다리지 않고 돈다 ⑤ 주기마다 다시 · 통과 뒤 멈춤
//    ⑥ 겹쳐 듣기 = 한 번 ⑦ 도는 사이 확정 · 다른 상태 = 적지 않는다 ⑧ 던져도 화면은 산다 ⑨ 🔴 R-01 · 마무리 · 방식 고르기 = 0번
//    ⑩ 슬롯 = 로그인 칸 위에 SQL 칸(R-01 · 왕복 없음 = 로그인 칸만) ⑪ 조립 = 기기 id 없으면 없음 ⑫ 실 왕복 부품으로 끝까지.

import 'dart:async';
import 'dart:convert';

import 'package:app_operator_android/app/operator_onboarding.dart';
import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_shell.dart'
    show operatorSlotBuilder;
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/platform/bootstrap.dart'
    show operatorRoundTrip;
import 'package:app_operator_android/secret/supabase_login_field.dart'
    show SupabaseLoginPanel;
import 'package:app_operator_android/secret/supabase_reconnect.dart'
    show SupabaseReconnectAsk;
import 'package:app_operator_android/secret/supabase_sql_field.dart'
    show SupabaseSqlField;
import 'package:core_engine/testing.dart' show MemorySecretVault;
import 'package:data_sync/data_sync.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../engine/support.dart';

void main() {
  tearDownAll(deleteTempDirs);

  late FakeClock clock;
  late LedgerFiles files;
  late OnboardingProbe probe;
  late int trips;
  late Future<SupabaseRoundTripState> Function() trip;

  setUp(() {
    clock = FakeClock(kst(2026, 12, 8, 9, 0));
    files = openFiles(tempLedgerDir(), clock);
    probe = const OnboardingProbe(
      notificationsEnabled: true,
      batteryExempt: true,
      supabaseSignedIn: true,
    );
    trips = 0;
    trip = () async => SupabaseRoundTripState.passed;
  });
  tearDown(() => files.close());

  OperatorRuntime rt({bool withTrip = true, SupabaseFirstClaim? claim}) =>
      OperatorRuntime(
        files: files,
        clock: clock,
        deviceId: 'dev-me',
        firstClaim: claim,
        onboardingProbe: () async => probe,
        supabaseRoundTrip: withTrip
            ? () {
                trips++;
                return trip();
              }
            : null,
      );

  SqliteOnboardingProgressStore progress() =>
      SqliteOnboardingProgressStore(files.sim, clock: clock);
  StepState? state(String id) => progress().lastRecord(id)?.state;
  void pick() => SqliteOnboardingStore(
    files.sim,
    clock: clock,
  ).selectOperatingMode(OperatingMode.autoTrade);
  void commit() => files.sim.execute(
    'UPDATE onboarding_choice SET committed_at = ? WHERE id = 1',
    <Object?>[clock.nowUtc().toIso8601String()],
  );

  Future<void> until(bool Function() ok) async {
    final Stopwatch w = Stopwatch()..start();
    while (!ok() && w.elapsed < const Duration(seconds: 5)) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(ok(), isTrue);
  }

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 250));

  List<OnboardingStepsVm> listen(OperatorOnboardingRepository r) {
    final List<OnboardingStepsVm> got = <OnboardingStepsVm>[];
    final StreamSubscription<OnboardingStepsVm> sub = r.watchStepList().listen(
      got.add,
    );
    addTearDown(sub.cancel);
    return got;
  }

  OnboardingStep row(OnboardingStepsVm vm, String id) =>
      vm.rows.singleWhere((OnboardingStep s) => s.stepId == id);

  test('🔴 통과 = o_01 · o_07 VERIFIED(기한 0) · 게이트 걷힘 · 한 번만 돈다', () async {
    pick();
    progress().record('o_07', StepState.inProgress);
    final List<OnboardingStepsVm> got = listen(
      OperatorOnboardingRepository(
        rt(),
        tick: const Duration(milliseconds: 20),
      ),
    );
    await until(() => state('o_07') == StepState.verified);
    expect(state('o_01'), StepState.verified);
    await until(
      () => got.isNotEmpty && row(got.last, 'o_07').state == StepState.verified,
    );
    expect(row(got.last, 'o_01').state, StepState.verified);
    expect(row(got.last, 'o_01').gate, isNull);
    expect(row(got.last, 'o_07').gate, isNull);
    expect(row(got.last, 'o_07').verificationLabel, '기기 정보 저장하고 다시 읽기 1회');
    expect(row(got.last, 'o_01').verifiedUntil, isNull);
    final int n = trips;
    expect(n, 1);
    await settle();
    expect(trips, n, reason: '통과 뒤에는 더 돌지 않는다');
  });

  test('🔴 단계 상세만 들어도 돈다(o_07 · o_01)', () async {
    for (final String id in <String>['o_07', 'o_01']) {
      pick();
      progress().record('o_07', StepState.inProgress);
      trips = 0;
      final StreamSubscription<OnboardingStepDetailVm> sub =
          OperatorOnboardingRepository(rt()).watchStep(id).listen((_) {});
      await until(() => state('o_07') == StepState.verified);
      expect(trips, 1);
      await sub.cancel();
    }
  });

  group('🔴 도는 조건', () {
    Future<void> never(OperatorOnboardingRepository r) async {
      final List<OnboardingStepsVm> got = listen(r);
      await until(() => got.isNotEmpty);
      await settle();
      expect(trips, 0);
      expect(state('o_01'), isNull);
    }

    OperatorOnboardingRepository repo({bool withTrip = true}) =>
        OperatorOnboardingRepository(
          rt(withTrip: withTrip),
          tick: const Duration(milliseconds: 20),
        );

    test('방식을 안 골랐다 = 0번', () async {
      progress().record('o_07', StepState.inProgress);
      await never(repo());
    });

    test('확정 뒤 = 0번', () async {
      pick();
      commit();
      progress().record('o_07', StepState.inProgress);
      await never(repo());
    });

    for (final StepState? s in <StepState?>[
      null,
      StepState.notStarted,
      StepState.failed,
      StepState.expired,
      StepState.verified,
    ]) {
      test('o_07 = ${s?.name ?? '기록 없음'} → 0번', () async {
        pick();
        if (s != null) progress().record('o_07', s);
        await never(repo());
        expect(state('o_07'), s);
      });
    }

    test('로그인 전 = 0번', () async {
      pick();
      progress().record('o_07', StepState.inProgress);
      probe = const OnboardingProbe(
        notificationsEnabled: true,
        batteryExempt: true,
      );
      await never(repo());
    });

    test('왕복이 조립되지 않았다 = 0번 · 글자 = 로그인됨 그대로', () async {
      pick();
      progress().record('o_07', StepState.inProgress);
      await never(repo(withTrip: false));
      expect(state('o_07'), StepState.inProgress);
    });
  });

  for (final (SupabaseRoundTripState s, String text)
      in <(SupabaseRoundTripState, String)>[
        (SupabaseRoundTripState.sqlMissing, 'SQL 단계가 남았습니다'),
        (SupabaseRoundTripState.notSignedIn, 'SQL 단계가 남았습니다'),
        (SupabaseRoundTripState.signupOpen, '새 사용자 가입이 열려 있습니다'),
        (SupabaseRoundTripState.deviceBlocked, '은퇴했거나 회수된 기기입니다'),
        (SupabaseRoundTripState.unreachable, '서버에 연결하지 못해'),
        (SupabaseRoundTripState.rejected, '서버가 확인을 받아 주지 않았습니다'),
      ]) {
    test('🔴 ${s.name} = 진행 중 그대로 · o_01 그대로 · 확인 글자만', () async {
      pick();
      progress().record('o_07', StepState.inProgress);
      trip = () async => s;
      final List<OnboardingStepsVm> got = listen(
        OperatorOnboardingRepository(rt()),
      );
      await until(
        () =>
            got.isNotEmpty &&
            trips == 1 &&
            (row(got.last, 'o_07').verificationLabel ?? '').contains(text),
      );
      await settle();
      expect(trips, 1, reason: '통과 못 함 = 표를 안 바꾸므로 스스로 되풀이하지 않는다');
      expect(state('o_07'), StepState.inProgress);
      expect(state('o_01'), isNull);
      expect(row(got.last, 'o_01').gate?.state, GateState.unknown);
      expect(got.last.finishDeepLink, isNull);
    });
  }

  test('주기마다 다시 — 처음 SQL 전 → 사람이 SQL 을 돌린 뒤 주기에 통과', () async {
    pick();
    progress().record('o_07', StepState.inProgress);
    trip = () async => SupabaseRoundTripState.sqlMissing;
    listen(
      OperatorOnboardingRepository(
        rt(),
        tick: const Duration(milliseconds: 30),
      ),
    );
    await until(() => trips >= 2);
    expect(state('o_07'), StepState.inProgress);
    trip = () async => SupabaseRoundTripState.passed;
    await until(() => state('o_07') == StepState.verified);
  });

  test('🔴 로그인 동작이 진척을 적으면 주기(1분)를 기다리지 않고 돈다', () async {
    pick();
    probe = const OnboardingProbe(
      notificationsEnabled: true,
      batteryExempt: true,
      supabaseSignedIn: true,
    );
    final List<OnboardingStepsVm> got = listen(
      OperatorOnboardingRepository(rt()),
    );
    await until(() => got.isNotEmpty);
    await settle();
    expect(trips, 0);
    // 로그인 동작이 하는 일 — 진행 중을 적는다.
    progress().record('o_07', StepState.inProgress);
    await until(() => state('o_07') == StepState.verified);
    expect(trips, 1);
  });

  test('겹쳐 들어도(목록 + 상세) 도는 중이면 하나', () async {
    pick();
    progress().record('o_07', StepState.inProgress);
    final Completer<SupabaseRoundTripState> gate =
        Completer<SupabaseRoundTripState>();
    trip = () => gate.future;
    final OperatorOnboardingRepository r = OperatorOnboardingRepository(
      rt(),
      tick: const Duration(milliseconds: 20),
    );
    listen(r);
    final StreamSubscription<OnboardingStepDetailVm> sub = r
        .watchStep('o_07')
        .listen((_) {});
    addTearDown(sub.cancel);
    await until(() => trips == 1);
    await settle();
    expect(trips, 1);
    gate.complete(SupabaseRoundTripState.passed);
    await until(() => state('o_07') == StepState.verified);
    expect(trips, 1);
  });

  for (final (String name, void Function() change)
      in <(String, void Function())>[
        ('확정됨', commit),
        (
          'o_07 이 다른 상태가 됨',
          () => progress().record(
            'o_07',
            StepState.failed,
            failureReasonCode: 'X',
          ),
        ),
      ]) {
    test('🔴 도는 사이 $name = 통과해도 적지 않는다', () async {
      pick();
      progress().record('o_07', StepState.inProgress);
      final Completer<SupabaseRoundTripState> gate =
          Completer<SupabaseRoundTripState>();
      trip = () => gate.future;
      listen(OperatorOnboardingRepository(rt()));
      await until(() => trips == 1);
      change();
      gate.complete(SupabaseRoundTripState.passed);
      await settle();
      expect(state('o_01'), isNull);
      expect(state('o_07'), isNot(StepState.verified));
    });
  }

  test('🔴 왕복이 던져도 화면은 산다(오류 흐름 0 · 진행 중 그대로 · 다음 주기에 다시)', () async {
    pick();
    progress().record('o_07', StepState.inProgress);
    trip = () => Future<SupabaseRoundTripState>.error(StateError('예상 밖'));
    final List<Object> errors = <Object>[];
    final List<OnboardingStepsVm> got = <OnboardingStepsVm>[];
    final StreamSubscription<OnboardingStepsVm> sub =
        OperatorOnboardingRepository(
          rt(),
          tick: const Duration(milliseconds: 20),
        ).watchStepList().listen(got.add, onError: errors.add);
    addTearDown(sub.cancel);
    await until(() => trips >= 2);
    expect(errors, isEmpty);
    expect(state('o_07'), StepState.inProgress);
    expect(row(got.last, 'o_07').verificationLabel, '로그인됨: SQL 단계가 남았습니다');
  });

  test('🔴 처음 화면 · 방식 고르기 · 마무리 · R-01 = 0번(R-01 = 쓰기 0)', () async {
    pick();
    progress().record('o_07', StepState.inProgress);
    final OperatorOnboardingRepository r = OperatorOnboardingRepository(
      rt(),
      tick: const Duration(milliseconds: 20),
    );
    final List<StreamSubscription<Object?>> subs =
        <StreamSubscription<Object?>>[
          r.watchStart().listen((_) {}),
          r.watchModeChoice().listen((_) {}),
          r.watchFinish().listen((_) {}),
          r.watchRestart().listen((_) {}, onError: (Object _) {}),
        ];
    await settle();
    expect(trips, 0);
    expect(state('o_01'), isNull);
    for (final StreamSubscription<Object?> s in subs) {
      await s.cancel();
    }
  });

  group('슬롯', () {
    List<Type> kinds(Widget w) => w is Column
        ? <Type>[for (final Widget c in w.children) c.runtimeType]
        : <Type>[w.runtimeType];

    test('🔴 왕복이 있으면 로그인 칸 위에 SQL 전문 칸 · 없으면 로그인 칸만', () {
      expect(
        kinds(operatorSlotBuilder(rt())(OnboardingSlotIds.supabaseLogin)),
        <Type>[SupabaseSqlField, SupabaseLoginPanel, SupabaseReconnectAsk],
      );
      expect(
        kinds(
          operatorSlotBuilder(rt(withTrip: false))(
            OnboardingSlotIds.supabaseLogin,
          ),
        ),
        <Type>[SupabaseLoginPanel, SupabaseReconnectAsk],
      );
    });

    test('🔴 R-01 로그인 자리(bootstrapSql false) = SQL 칸 0', () {
      expect(
        kinds(
          operatorSlotBuilder(rt(), bootstrapSql: false)(
            OnboardingSlotIds.supabaseLogin,
          ),
        ),
        <Type>[SupabaseLoginPanel, SupabaseReconnectAsk],
      );
    });

    // 🆕 R505(미결 781) — 끝난 단계에 빈 로그인 칸이 서면 덜 끝난 것처럼 보인다.
    test('🔴 처음 설정 중 o_07 이 끝났으면 «다시 넣기»만 · R-01 은 로그인 칸 그대로', () {
      final OperatorRuntime r = rt();
      SqliteOnboardingProgressStore(
        r.files.sim,
        clock: r.clock,
      ).record('o_07', StepState.verified);
      expect(
        kinds(operatorSlotBuilder(r)(OnboardingSlotIds.supabaseLogin)),
        <Type>[SupabaseReconnectAsk],
      );
      expect(
        kinds(
          operatorSlotBuilder(r, bootstrapSql: false)(
            OnboardingSlotIds.supabaseLogin,
          ),
        ),
        <Type>[SupabaseLoginPanel, SupabaseReconnectAsk],
      );
    });

    // 🆕 R505 — 복구 코드는 그 프로젝트에 등록된다: 바꾸면 새 프로젝트에는 운영 권한도 복구 코드도 없다.
    test('🔴 복구 코드를 등록한 뒤 = «다시 넣기» 없음(마무리 화면까지 갔다 돌아온 사람)', () async {
      final MemorySecretVault vault = MemorySecretVault();
      final SupabaseFirstClaim claim = SupabaseFirstClaim(
        SupabaseLeaseRpc(
          MockClient((_) async => http.Response('', 500)),
          vault,
          SupabaseAuth(
            MockClient((_) async => http.Response('', 500)),
            vault,
            clock: clock,
            deviceId: 'dev-me',
          ),
        ),
        files.sim,
        deviceId: 'dev-me',
        clock: clock,
      );
      final OperatorRuntime r = rt(claim: claim);
      pick();
      progress().record('o_07', StepState.verified);
      expect(
        kinds(operatorSlotBuilder(r)(OnboardingSlotIds.supabaseLogin)),
        <Type>[SupabaseReconnectAsk],
        reason: '등록 전 = 바꿀 수 있다',
      );
      SqliteRecoveryCardStore(files.sim, clock: clock)
        ..append(
          commandId: 'c-1',
          state: RecoveryCardState.pending,
          hash: 'a' * 64,
        )
        ..append(
          commandId: 'c-2',
          state: RecoveryCardState.claimed,
          hash: 'a' * 64,
          epoch: 1,
        );
      expect(
        kinds(operatorSlotBuilder(r)(OnboardingSlotIds.supabaseLogin)),
        <Type>[SizedBox],
      );
      // 눌러 둔 채 마무리까지 갔다 와도 주소 칸이 서지 않는다.
      r.secrets.supabaseReconnect.value = true;
      final OnboardingStepDetailVm vm = await OperatorOnboardingRepository(r)
          .watchStep('o_07')
          .first;
      expect(vm.secretSlotId, OnboardingSlotIds.supabaseLogin);
      expect(vm.verify, isNull);
    });

    test('SQL 칸의 전문 = 완성 판 · 저장소 파일과 같은 판', () {
      final Column c =
          operatorSlotBuilder(rt())(OnboardingSlotIds.supabaseLogin) as Column;
      final SupabaseBootstrapSql s = (c.children.first as SupabaseSqlField)
          .sql();
      expect(s.complete, isTrue);
      expect(
        s.edition,
        SupabaseBootstrapSql.assemble(readModelsSql: supabaseReadModelsSql())
            .edition,
      );
    });
  });

  group('조립(실 부품 · 가짜 서버)', () {
    final String ref = 'q' * 12 + '7' * 8;
    late List<http.Request> calls;
    late List<String> ids;
    late SupabaseAuth auth;
    late SupabaseDeviceLedger ledger;
    late SupabaseLeaseRpc rpc;

    setUp(() {
      calls = <http.Request>[];
      ids = <String>[];
      final MemorySecretVault vault = MemorySecretVault(<String, String>{
        'supabase.project_url': 'https://$ref.supabase.co',
        'supabase.publishable_key':
            'sb_${'publishable'}_${'K' * 12}${'4' * 10}',
        'supabase.refresh_token': 'ref-${'R' * 10}',
      });
      http.Response json(Object o, [int code = 200]) =>
          http.Response.bytes(utf8.encode(jsonEncode(o)), code);
      final http.Client net = MockClient((http.Request r) async {
        calls.add(r);
        return switch (r.url.path) {
          '/auth/v1/settings' => json(<String, Object?>{
            'disable_signup': true,
          }),
          '/rest/v1/app_device' when r.method == 'POST' => () {
            ids.add(
              (jsonDecode(r.body) as Map<String, Object?>)['device_id']!
                  as String,
            );
            return http.Response('', 201);
          }(),
          '/rest/v1/app_device' => json(<Object?>[
            for (final String id in ids)
              <String, Object?>{
                'device_id': id,
                'label': '운영 폰',
                'status': 'PENDING',
                'platform': 'android',
                'last_seen_at': null,
              },
          ]),
          '/rest/v1/operator_lease' => json(<Object?>[]),
          _ => json(<String, Object?>{
            'access_token': 'acc-${'A' * 10}',
            'expires_in': 3600,
            'refresh_token': 'ref-${'S' * 10}',
            'user': <String, Object?>{'id': 'uid-1'},
          }),
        };
      });
      auth = SupabaseAuth(net, vault, clock: clock);
      ledger = SupabaseDeviceLedger(net, vault, auth);
      rpc = SupabaseLeaseRpc(net, vault, auth);
    });

    test('🔴 기기 id 없음 = 왕복 없음(null)', () {
      expect(
        operatorRoundTrip(auth: auth, ledger: ledger, rpc: rpc, deviceId: null),
        isNull,
      );
      expect(calls, isEmpty);
    });

    test('🔴 실 부품으로 끝까지 — 이 폰의 기기 행 한 번 쓰기 → o_01 · o_07 VERIFIED', () async {
      final OperatorRuntime r = OperatorRuntime(
        files: files,
        clock: clock,
        deviceId: 'dev-me',
        onboardingProbe: () async => probe,
        supabaseRoundTrip: operatorRoundTrip(
          auth: auth,
          ledger: ledger,
          rpc: rpc,
          deviceId: 'dev-me',
        ),
      );
      pick();
      progress().record('o_07', StepState.inProgress);
      listen(OperatorOnboardingRepository(r));
      await until(() => state('o_07') == StepState.verified);
      expect(state('o_01'), StepState.verified);
      expect(ids, <String>['dev-me']);
      expect(
        calls.where((http.Request q) => q.url.path.contains('/rpc/')),
        isEmpty,
      );
    });
  });
}
