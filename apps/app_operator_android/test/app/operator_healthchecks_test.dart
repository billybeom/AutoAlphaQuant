// 🆕 R307 — o_10 healthchecks.io 연결 · o_09 시험 알림 왕복 operator 판(설계 13 §8 R307 · 계약 v1.48 01 §56 K451 ~ K458).
//
// 🔵 잡는 것: ① o_10 통과 = 체크(시험 + 고른 방식 × 모의 잡) · 시험 체크 멈춤 → 금고 두 칸 → 칸 비움 → VERIFIED · 표본 글자
//    ② 칸 없음 = 입력 문제 · 망 0 · 금고 0 · 진척 0 ③ 키 거절 = FAILED(코드) · 금고 0 · 칸 그대로 → 다시 = VERIFIED
//    ④ 🔴 VERIFIED 는 실패로 내리지 않는다 ⑤ 망 = WATCH · 진척 그대로 ⑥ 금고 쓰기 실패 = 저장 실패 글자 ⑦ 고르기 전 = 오류
//    ⑧ o_09 보내기 = IN_PROGRESS · 시험 체크 down · 연동 0 = FAILED `NOTIFY_CHANNEL_NONE`(핑 0) ⑨ 🔴 받음 확인 = 진행 중일 때만
//    (아님 = `NOTIFY_TEST_NOT_SENT` · 망 0) → VERIFIED · 멈춤 · 다시 보내기 = 다시 진행 중 ⑩ args · 대상 · 흐름 없음 = 오류
//    ⑪ 두 번 누름 = 한 번 ⑫ 🔴 FAILED 로 적는 코드 = 엔진 카탈로그 실패 문장이 결과 글자와 같다 ⑬ 🔴 결과에 키 0.
//    ⑭ 🆕 R496(미결 746) — 실전 폰의 새 키 = 지금 장부의 체크 묶음(실전) · 있는 체크는 상태 그대로(겹침 0 · 이름 그대로 · 핑 0) · 새
//    프로젝트면 처음 신호로 켠다 · 실패하면 쓰던 키 그대로 · 기기를 넘겨받은 폰 · 모의 폰.
// 🔴 시험 키 · uuid 는 이어 붙여 만든다(저장소에 키 꼴 리터럴 0 · 실 healthchecks 호출 0).

import 'dart:async';
import 'dart:convert';
import 'dart:io' show Directory;

import 'package:app_operator_android/app/operator_settings_actions.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/secret/secret_handoff.dart';
import 'package:broker_gateway/broker_gateway.dart'
    show KisCredentials, KisRestClient;
import 'package:core_engine/core_engine.dart'
    show
        OnboardingStepFact,
        SecretId,
        SecretVault,
        WatchdogCheckSpec,
        kOnboardingTestCheck,
        onboardingStepsVmOf;
import 'package:core_engine/testing.dart' show MemorySecretVault;
import 'package:data_sync/data_sync.dart'
    show
        HealthchecksErrorKind,
        HealthchecksOnboarding,
        HealthchecksOnboardingStep,
        SqliteOnboardingProgressStore,
        SqliteOnboardingStore,
        healthchecksFailureOutcome,
        kHealthchecksConnectFailedCodes,
        kHealthchecksConnected,
        kHealthchecksRekeyChannelNone,
        kHealthchecksRekeyed,
        kNotifyChannelNone,
        kNotifySendFailedCodes;
import 'package:domain_contracts/domain_contracts.dart'
    show
        ActionResult,
        HealthchecksInputResultCodes,
        HealthchecksResultCodes,
        NotifyTestResultCodes,
        OnboardingStep,
        OperatingMode,
        RunMode,
        SettingsActionId,
        StepState,
        UiLevel;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqlite3/sqlite3.dart' show Database;
import 'package:trading_runtime/trading_runtime.dart'
    show firstPingChecksFor, newKeyPingNote, watchdogCheckSpecsFor;

import '../engine/support.dart';

final String _apiKey = 'ak${'R' * 15}${'3' * 15}';
final String _pingKey = 'pk${'Q' * 10}${'7' * 10}';
final String _badApi = 'ak${'W' * 30}';

const Map<String, String> _hcArgs = <String, String>{'target': 'HEALTHCHECKS'};
const Map<String, String> _ntfArgs = <String, String>{
  'target': 'NOTIFY_CHANNEL',
};

String _uuidOf(int i) =>
    '${'a' * 6}${i.toString().padLeft(2, '0')}-${'b' * 4}-4${'c' * 3}-8${'d' * 3}-${'e' * 12}';

class _Draft implements HealthchecksDraftSource {
  _Draft(this.api, this.ping);
  String? api;
  String? ping;
  int cleared = 0;
  @override
  ({String? apiKey, String? pingKey}) current() => (apiKey: api, pingKey: ping);
  @override
  void clear() {
    cleared++;
    api = null;
    ping = null;
  }
}

/// 가짜 healthchecks(상태 · 부른 차례).
class _Hc {
  int channels = 2;
  bool down = false;
  Completer<void>? hold;
  final Map<String, ({String uuid, String status})> checks =
      <String, ({String uuid, String status})>{};
  final List<String> log = <String>[];

  /// 만들기 · 고치기 요청에 실린 이름(슬러그 → 이름).
  final Map<String, String> names = <String, String>{};

  /// 핑에 실린 메모(슬러그 → 마지막 메모).
  final Map<String, String> notes = <String, String>{};

  /// 이 이름으로 시작하는 체크의 핑만 끊는다.
  String? pingDownFor;

  Map<String, Object?> _row(String slug) => <String, Object?>{
    'name': slug,
    'slug': slug,
    'status': checks[slug]!.status,
    'uuid': checks[slug]!.uuid,
  };

  http.Response _json(Object body, [int code = 200]) =>
      http.Response(jsonEncode(body), code);

  Future<http.Response> handle(http.Request r) async {
    final Completer<void>? h = hold;
    if (h != null) await h.future;
    if (down) throw http.ClientException('망 끊김');
    final List<String> seg = r.url.pathSegments
        .where((String s) => s.isNotEmpty)
        .toList();
    if (r.url.host == 'hc-ping.com') return _ping(seg, r.body);
    if (r.headers['X-Api-Key'] != _apiKey) return _unauthorized();
    return switch ((r.method, seg.last)) {
      ('GET', 'channels') => _channels(),
      ('GET', 'checks') => _list(r.url.queryParameters['slug']),
      ('POST', 'checks') => _ensure(r.body),
      ('POST', 'pause') => _pause(seg[seg.length - 2]),
      _ => http.Response('?', 500),
    };
  }

  http.Response _ping(List<String> seg, String note) {
    final String slug = seg[1];
    final String st = seg.length > 2 ? seg[2] : 'success';
    log.add('PING $slug $st');
    final String? cut = pingDownFor;
    if (cut != null && slug.startsWith(cut)) {
      throw http.ClientException('망 끊김');
    }
    notes[slug] = note;
    if (seg[0] != _pingKey || !checks.containsKey(slug)) {
      return http.Response('not found', 404);
    }
    checks[slug] = (
      uuid: checks[slug]!.uuid,
      status: st == 'fail' ? 'down' : 'up',
    );
    return http.Response('OK', 200);
  }

  http.Response _unauthorized() {
    log.add('401');
    return http.Response('wrong api key', 401);
  }

  http.Response _channels() {
    log.add('CHANNELS');
    return _json(<String, Object?>{
      'channels': List<Object?>.generate(
        channels,
        (int _) => <String, Object?>{'kind': 'email'},
      ),
    });
  }

  http.Response _list(String? slug) {
    log.add(slug == null ? 'LIST' : 'FIND');
    return _json(<String, Object?>{
      'checks': checks.keys
          .where((String s) => slug == null || s == slug)
          .map(_row)
          .toList(),
    });
  }

  http.Response _ensure(String body) {
    final Map<String, Object?> sent = jsonDecode(body) as Map<String, Object?>;
    final String slug = sent['slug']! as String;
    log.add('ENSURE $slug');
    names[slug] = sent['name']! as String;
    final bool exists = checks.containsKey(slug);
    if (!exists) {
      checks[slug] = (uuid: _uuidOf(checks.length), status: 'new');
    }
    return _json(_row(slug), exists ? 200 : 201);
  }

  http.Response _pause(String uuid) {
    final String slug = checks.entries
        .singleWhere(
          (MapEntry<String, ({String uuid, String status})> e) =>
              e.value.uuid == uuid,
        )
        .key;
    log.add('PAUSE $slug');
    checks[slug] = (uuid: checks[slug]!.uuid, status: 'paused');
    return _json(_row(slug));
  }
}

/// 쓰기가 실패하는 금고.
class _BrokenVault implements SecretVault {
  @override
  Future<String?> read(SecretId id) async => null;
  @override
  Future<void> write(SecretId id, String value) async =>
      throw StateError('금고 쓰기 실패');
  @override
  Future<void> delete(SecretId id) async {}
  @override
  Future<Set<SecretId>> ids() async => <SecretId>{};
}

void main() {
  tearDownAll(deleteTempDirs);

  final FakeClock clock = FakeClock(DateTime.utc(2026, 12, 8, 0, 0, 5));
  late MemorySecretVault vault;
  late SecretHandoff handoff;
  late _Draft draft;
  late LedgerFiles files;
  late _Hc hc;

  OperatorSettingsActions acts({
    SecretVault? v,
    bool flow = true,
    OperatingMode? mode = OperatingMode.autoTrade,
    RunMode? run,
    Database? Function()? ledger,
    bool settled = false,
  }) {
    if (mode != null) {
      SqliteOnboardingStore(files.sim, clock: clock).selectOperatingMode(mode);
    }
    final SecretVault real = v ?? vault;
    return OperatorSettingsActions(
      secrets: handoff,
      vault: real,
      clientOf: (KisCredentials c) => KisRestClient(
        MockClient((_) async => http.Response('', 500)),
        c,
        environment: c.environment,
      ),
      clock: clock,
      sim: files.sim,
      healthchecks: flow
          ? HealthchecksOnboarding(
              MockClient(hc.handle),
              real,
              timeout: const Duration(milliseconds: 200),
              sleep: (Duration d) async {},
            )
          : null,
      runMode: run == null ? null : () => run,
      ledger: ledger,
      settled: () => settled,
    );
  }

  setUp(() {
    vault = MemorySecretVault();
    handoff = SecretHandoff();
    draft = _Draft(_apiKey, _pingKey);
    handoff.attachHealthchecks(draft);
    files = openFiles(tempLedgerDir(), clock);
    hc = _Hc();
  });
  tearDown(() => files.close());

  SqliteOnboardingProgressStore store() =>
      SqliteOnboardingProgressStore(files.sim, clock: clock);
  StepState? state(String step) => store().lastRecord(step)?.state;

  String testSlug(String prefix) => '$prefix-$kOnboardingTestCheck';

  /// 🔴 결과에 키 0.
  void clean(ActionResult r) {
    for (final String v in <String>[_apiKey, _pingKey, _badApi]) {
      expect(r.toString(), isNot(contains(v)));
    }
  }

  group('o_10 연결 확인', () {
    test(
      '🔴 통과 = 시험 + 모의 잡 체크 · 시험 체크 멈춤 → 금고 두 칸 → 칸 비움 → VERIFIED · 표본 글자',
      () async {
        final OperatorSettingsActions a = acts();
        final ActionResult r = await a.run(
          SettingsActionId.connectionTest,
          args: _hcArgs,
        );
        expect(r.id, SettingsActionId.connectionTest);
        expect(r.level, UiLevel.ok);
        expect(r.headline, '키를 확인하고 감시 체크를 만들었습니다. 첫 신호를 보냈습니다.');
        expect(r.reasonCode, isNull);
        final List<String> jobs = <String>[
          for (final s in watchdogCheckSpecsFor(
            RunMode.simInternal,
            OperatingMode.autoTrade,
          ))
            s.slug,
        ];
        expect(jobs, isNotEmpty);
        expect(hc.checks.keys.toSet(), <String>{testSlug('sim-auto'), ...jobs});
        expect(hc.checks[testSlug('sim-auto')]!.status, 'paused');
        for (final String j in jobs) {
          expect(hc.checks[j]!.status, 'new', reason: j);
        }
        expect(vault.peek('healthchecks.api_key'), _apiKey);
        expect(vault.peek('healthchecks.ping_key'), _pingKey);
        expect(draft.cleared, 1);
        expect(state('o_10'), StepState.verified);
        expect(await a.watch(r.actionRunId).first, r);
        clean(r);
      },
    );

    test('투자 안내 = `sim-advisory-` 축', () async {
      await acts(mode: OperatingMode.advisory)
          .run(SettingsActionId.connectionTest, args: _hcArgs);
      expect(hc.checks.keys, everyElement(startsWith('sim-advisory-')));
      expect(hc.checks, contains(testSlug('sim-advisory')));
    });

    test('🔴 칸 없음 = 입력 문제 · 망 0 · 금고 0 · 진척 0', () async {
      handoff.detachHealthchecks(draft);
      final ActionResult r = await acts().run(
        SettingsActionId.connectionTest,
        args: _hcArgs,
      );
      expect(r.level, UiLevel.blocked);
      expect(r.reasonCode, 'HEALTHCHECKS_INPUT_EMPTY');
      expect(hc.log, isEmpty);
      expect(await vault.ids(), isEmpty);
      expect(state('o_10'), isNull);
    });

    test('🔴 키 거절 = FAILED(코드) · 금고 0 · 칸 그대로 → 고쳐 다시 = VERIFIED', () async {
      draft.api = _badApi;
      final OperatorSettingsActions a = acts();
      final ActionResult r = await a.run(
        SettingsActionId.connectionTest,
        args: _hcArgs,
      );
      expect(r.level, UiLevel.blocked);
      expect(r.reasonCode, 'HEALTHCHECKS_UNAUTHORIZED');
      expect(r.headline, '키가 거절되었습니다. API Access 화면에서 키를 다시 확인하세요.');
      expect(store().lastRecord('o_10')!.failureReasonCode, r.reasonCode);
      expect(state('o_10'), StepState.failed);
      expect(await vault.ids(), isEmpty);
      expect(draft.cleared, 0);
      clean(r);
      draft.api = _apiKey;
      expect(
        (await a.run(SettingsActionId.connectionTest, args: _hcArgs)).level,
        UiLevel.ok,
      );
      expect(state('o_10'), StepState.verified);
    });

    test('🔴 VERIFIED 는 실패로 내리지 않는다 · 망 = WATCH · 진척 그대로', () async {
      final OperatorSettingsActions a = acts();
      await a.run(SettingsActionId.connectionTest, args: _hcArgs);
      expect(state('o_10'), StepState.verified);
      draft
        ..api = _badApi
        ..ping = _pingKey;
      final ActionResult r = await a.run(
        SettingsActionId.connectionTest,
        args: _hcArgs,
      );
      expect(r.reasonCode, 'HEALTHCHECKS_UNAUTHORIZED');
      expect(state('o_10'), StepState.verified);
      // 망.
      hc.down = true;
      draft.api = _apiKey;
      final ActionResult w = await a.run(
        SettingsActionId.connectionTest,
        args: _hcArgs,
      );
      expect(w.level, UiLevel.watch);
      expect(w.retryable, isTrue);
      expect(state('o_10'), StepState.verified);
    });

    test('망 실패 = 처음이면 진척 0(FAILED 아님)', () async {
      hc.down = true;
      final ActionResult r = await acts().run(
        SettingsActionId.connectionTest,
        args: _hcArgs,
      );
      expect(r.reasonCode, 'HEALTHCHECKS_NETWORK');
      expect(state('o_10'), isNull);
    });

    test('금고 쓰기 실패 = 저장 실패 글자(재시도) · VERIFIED 아님 · 칸 그대로', () async {
      final ActionResult r = await acts(v: _BrokenVault())
          .run(SettingsActionId.connectionTest, args: _hcArgs);
      expect(r.level, UiLevel.blocked);
      expect(r.headline, CredentialVerifyText.saveFailed);
      expect(r.retryable, isTrue);
      expect(state('o_10'), isNull);
      expect(draft.cleared, 0);
    });

    test('운영 방식 고르기 전 = 오류(망 0)', () async {
      await expectLater(
        acts(mode: null).run(SettingsActionId.connectionTest, args: _hcArgs),
        throwsStateError,
      );
      expect(hc.log, isEmpty);
    });

    test('두 번 누름 = 같은 결과 한 번', () async {
      final OperatorSettingsActions a = acts();
      hc.hold = Completer<void>();
      final Future<ActionResult> one = a.run(
        SettingsActionId.connectionTest,
        args: _hcArgs,
      );
      final Future<ActionResult> two = a.run(
        SettingsActionId.connectionTest,
        args: _hcArgs,
      );
      expect(identical(one, two), isTrue);
      hc.hold!.complete();
      hc.hold = null;
      expect((await one).actionRunId, (await two).actionRunId);
      expect(hc.log.where((String l) => l == 'LIST'), hasLength(1));
    });
  });

  // 🆕 R496(01 §8 미결 746) — 처음 설정이 끝난 폰의 «연결» → 감시 보드 → 키 바꾸기. 전에는 실전 폰도 모의 체크 묶음을 만들었다.
  group('🆕 미결 746(R496) 새 키 = 지금 장부의 체크 묶음', () {
    late Database live;
    late List<String> liveJobs;
    late List<String> simJobs;

    setUp(() {
      final Directory dir = tempLedgerDir();
      live = writeLiveMode(dir, clock);
      liveJobs = <String>[
        for (final WatchdogCheckSpec s in watchdogCheckSpecsFor(
          RunMode.live,
          OperatingMode.autoTrade,
        ))
          s.slug,
      ];
      simJobs = <String>[
        for (final WatchdogCheckSpec s in watchdogCheckSpecsFor(
          RunMode.simInternal,
          OperatingMode.autoTrade,
        ))
          s.slug,
      ];
    });

    /// 실전 폰 — [handedOver] = 이 폰에서 처음 설정을 한 적이 없다(운영 방식 고름 없음).
    OperatorSettingsActions liveActs({
      bool handedOver = false,
      SecretVault? v,
    }) => acts(
      v: v,
      mode: handedOver ? null : OperatingMode.autoTrade,
      run: RunMode.live,
      ledger: () => live,
      settled: true,
    );

    /// 실전으로 옮긴 뒤의 프로젝트 — 모의 체크는 멈췄고 실전 체크는 돌고 있다(하나는 지금 끊김).
    void switchedProject() {
      void put(String slug, String status) =>
          hc.checks[slug] = (uuid: _uuidOf(hc.checks.length), status: status);
      put(testSlug('sim-auto'), 'paused');
      for (final String s in simJobs) {
        put(s, 'paused');
      }
      for (final String s in liveJobs) {
        put(s, s == liveJobs[1] ? 'down' : 'up');
      }
    }

    Map<String, String> statuses() => <String, String>{
      for (final MapEntry<String, ({String uuid, String status})> e
          in hc.checks.entries)
        e.key: e.value.status,
    };

    Iterable<String> pings(String prefix) =>
        hc.log.where((String l) => l.startsWith('PING $prefix'));

    for (final bool handedOver in <bool>[false, true]) {
      final String who = handedOver ? '넘겨받은 실전 폰' : '실전 폰';
      test(
        '🔴 $who · 같은 프로젝트의 새 키 = 새 체크 0 · 상태 · 이름 그대로 · 실전 체크에 핑 0',
        () async {
          switchedProject();
          final Map<String, String> before = statuses();
          await vault.write(SecretId('healthchecks.api_key'), 'ak-${'O' * 20}');
          final ActionResult r = await liveActs(handedOver: handedOver)
              .run(SettingsActionId.connectionTest, args: _hcArgs);
          expect(r.level, UiLevel.ok);
          expect(r.headline, kHealthchecksRekeyed.headline);
          // 겹쳐 만든 체크 0 · 끊긴 체크를 «정상»으로 덮지 않는다 · 멈춘 모의 체크가 다시 돌지 않는다.
          expect(statuses(), before);
          expect(pings('live-'), isEmpty);
          for (final WatchdogCheckSpec s in watchdogCheckSpecsFor(
            RunMode.live,
            OperatingMode.autoTrade,
          )) {
            expect(hc.names[s.slug], s.name, reason: s.slug);
          }
          // 모의 잡 체크는 건드리지도 않는다.
          for (final String s in simJobs) {
            expect(hc.log, isNot(contains('ENSURE $s')));
          }
          expect(vault.peek('healthchecks.api_key'), _apiKey);
          expect(vault.peek('healthchecks.ping_key'), _pingKey);
          expect(draft.cleared, 1);
          expect(state('o_10'), StepState.verified);
          clean(r);
        },
      );
    }

    test('🔴 실전 폰 · 다른(빈) 프로젝트의 키 = 실전 체크를 만들고 처음 신호로 켠다 · 모의 체크 0', () async {
      final ActionResult r = await liveActs().run(
        SettingsActionId.connectionTest,
        args: _hcArgs,
      );
      expect(r.level, UiLevel.ok);
      expect(statuses(), <String, String>{
        testSlug('sim-auto'): 'paused',
        // 한 번도 못 받은 체크(new)는 끊겨도 알리지 않는다 → 켜 둔다.
        for (final String s in liveJobs) s: 'up',
      });
      for (final String s in liveJobs) {
        expect(hc.log.where((String l) => l.startsWith('PING $s ')), <String>[
          'PING $s success',
        ], reason: s);
        expect(hc.notes[s], newKeyPingNote(clock.nowUtc()), reason: s);
      }
      // 저장한 뒤에만 켠다(저장 안 된 키로 켜면 폰이 신호를 못 보내 거짓 «중단»이 온다).
      expect(vault.peek('healthchecks.ping_key'), _pingKey);
    });

    test('처음 신호를 받을 체크 = 실전 확정 때와 같은 것만(빠짐없이 도는 잡)', () {
      expect(
        firstPingChecksFor(RunMode.live, OperatingMode.autoTrade).values,
        liveJobs,
      );
    });

    test('🔴 처음 신호가 실패해도 새 키는 저장됐다 = 통과 · 첫 실패에서 그친다', () async {
      hc.pingDownFor = 'live-';
      final ActionResult r = await liveActs().run(
        SettingsActionId.connectionTest,
        args: _hcArgs,
      );
      expect(r.level, UiLevel.ok);
      expect(vault.peek('healthchecks.ping_key'), _pingKey);
      expect(pings('live-').toSet(), <String>{
        'PING ${liveJobs.first} success',
      });
      expect(statuses()[liveJobs.first], 'new');
    });

    test('🔴 저장 실패 = 켜지 않는다(실전 체크에 핑 0)', () async {
      final ActionResult r = await liveActs(v: _BrokenVault())
          .run(SettingsActionId.connectionTest, args: _hcArgs);
      expect(r.headline, CredentialVerifyText.saveFailed);
      expect(pings('live-'), isEmpty);
    });

    test('🔴 키가 거절됨 = 쓰던 키 그대로 · 체크에 손대지 않는다', () async {
      switchedProject();
      final Map<String, String> before = statuses();
      final String old = 'ak-${'O' * 20}';
      await vault.write(SecretId('healthchecks.api_key'), old);
      draft.api = _badApi;
      final ActionResult r = await liveActs().run(
        SettingsActionId.connectionTest,
        args: _hcArgs,
      );
      expect(r.reasonCode, 'HEALTHCHECKS_UNAUTHORIZED');
      expect(vault.peek('healthchecks.api_key'), old);
      expect(statuses(), before);
    });

    test(
      '🔴 새 프로젝트에 알림 채널이 없음 = 그렇게 말하고 바꾸지 않는다(체크 0 · 저장 0) → 붙이고 다시 = 통과',
      () async {
        hc.channels = 0;
        final OperatorSettingsActions a = liveActs();
        final ActionResult r = await a.run(
          SettingsActionId.connectionTest,
          args: _hcArgs,
        );
        expect(r.level, UiLevel.blocked);
        expect(r.reasonCode, NotifyTestResultCodes.channelNone);
        expect(r.headline, kHealthchecksRekeyChannelNone.headline);
        expect(hc.checks, isEmpty);
        expect(await vault.ids(), isEmpty);
        expect(draft.cleared, 0, reason: '붙여 넣은 칸은 그대로 — 다시 누르기만 하면 된다');
        hc.channels = 1;
        expect(
          (await a.run(SettingsActionId.connectionTest, args: _hcArgs)).level,
          UiLevel.ok,
        );
      },
    );

    test(
      '🔴 지금 장부를 아직 모름(켜지는 중) = 만들지 않는다(망 0) — 실전 폰에 모의 체크가 생기지 않게',
      () async {
        await expectLater(
          acts(
            run: RunMode.simInternal,
            ledger: () => null,
            settled: true,
          ).run(SettingsActionId.connectionTest, args: _hcArgs),
          throwsStateError,
        );
        expect(hc.log, isEmpty);
      },
    );

    test('모의 폰(처음 설정 끝) = 모의 묶음 그대로 · 잡 체크에 핑 0', () async {
      writeSimMode(files.sim, clock);
      final ActionResult r = await acts(
        run: RunMode.simInternal,
        ledger: () => files.sim,
        settled: true,
      ).run(SettingsActionId.connectionTest, args: _hcArgs);
      expect(r.headline, kHealthchecksRekeyed.headline);
      expect(statuses(), <String, String>{
        testSlug('sim-auto'): 'paused',
        for (final String s in simJobs) s: 'new',
      });
    });

    test('🔴 처음 설정 중 = 예전 그대로(모의 묶음 · 핑 = 시험 체크만 · 예전 글자)', () async {
      final ActionResult r = await acts(
        run: RunMode.simInternal,
        ledger: () => null,
      ).run(SettingsActionId.connectionTest, args: _hcArgs);
      expect(r.headline, kHealthchecksConnected.headline);
      expect(hc.log.where((String l) => l.startsWith('PING')), <String>[
        'PING ${testSlug('sim-auto')} success',
      ]);
    });
  });

  group('o_09 시험 알림', () {
    Future<OperatorSettingsActions> connected() async {
      final OperatorSettingsActions a = acts();
      expect(
        (await a.run(SettingsActionId.connectionTest, args: _hcArgs)).level,
        UiLevel.ok,
      );
      hc.log.clear();
      return a;
    }

    test('🔴 보내기 = IN_PROGRESS · 시험 체크 down · 표본 글자', () async {
      final OperatorSettingsActions a = await connected();
      final ActionResult r = await a.run(
        SettingsActionId.connectionTest,
        args: _ntfArgs,
      );
      expect(r.level, UiLevel.ok);
      expect(r.headline, '시험 알림을 보냈습니다. 받았으면 받음 확인을 누르세요.');
      expect(state('o_09'), StepState.inProgress);
      expect(hc.checks[testSlug('sim-auto')]!.status, 'down');
      expect(hc.log.first, 'CHANNELS');
      expect(hc.log.last, 'PING ${testSlug('sim-auto')} fail');
    });

    test('🔴 연동 0 = FAILED `NOTIFY_CHANNEL_NONE` · 핑 0', () async {
      final OperatorSettingsActions a = await connected();
      hc.channels = 0;
      final ActionResult r = await a.run(
        SettingsActionId.connectionTest,
        args: _ntfArgs,
      );
      expect(r.reasonCode, NotifyTestResultCodes.channelNone);
      expect(r.headline, kNotifyChannelNone.headline);
      expect(state('o_09'), StepState.failed);
      expect(store().lastRecord('o_09')!.failureReasonCode, r.reasonCode);
      expect(hc.log, <String>['CHANNELS']);
    });

    test('🔴 받음 확인 = 진행 중일 때만 — 아님 = `NOTIFY_TEST_NOT_SENT` · 망 0', () async {
      final OperatorSettingsActions a = await connected();
      final ActionResult r = await a.run(SettingsActionId.notifyTestConfirm);
      expect(r.id, SettingsActionId.notifyTestConfirm);
      expect(r.level, UiLevel.blocked);
      expect(r.reasonCode, NotifyTestResultCodes.testNotSent);
      expect(r.headline, '보낸 시험 알림이 없습니다. 시험 알림을 먼저 보내세요.');
      expect(hc.log, isEmpty);
      expect(state('o_09'), isNull);
    });

    test('🔴 보내기 → 받음 확인 = VERIFIED · 시험 체크 멈춤 · 다시 보내기 = 다시 진행 중', () async {
      final OperatorSettingsActions a = await connected();
      await a.run(SettingsActionId.connectionTest, args: _ntfArgs);
      final ActionResult r = await a.run(SettingsActionId.notifyTestConfirm);
      expect(r.level, UiLevel.ok);
      expect(r.headline, '알림 채널을 확인했습니다.');
      expect(state('o_09'), StepState.verified);
      expect(hc.checks[testSlug('sim-auto')]!.status, 'paused');
      // 확인한 뒤 두 번째 확인 = 보낸 것 없음.
      expect(
        (await a.run(SettingsActionId.notifyTestConfirm)).reasonCode,
        NotifyTestResultCodes.testNotSent,
      );
      expect(state('o_09'), StepState.verified);
      await a.run(SettingsActionId.connectionTest, args: _ntfArgs);
      expect(state('o_09'), StepState.inProgress);
    });

    test('받음 확인 망 실패 = 진행 중 그대로(다시 누른다)', () async {
      final OperatorSettingsActions a = await connected();
      await a.run(SettingsActionId.connectionTest, args: _ntfArgs);
      hc.down = true;
      final ActionResult r = await a.run(SettingsActionId.notifyTestConfirm);
      expect(r.level, UiLevel.watch);
      expect(r.headline, '연결되지 않았습니다. 인터넷 연결을 확인한 뒤 다시 누르세요.');
      expect(state('o_09'), StepState.inProgress);
    });
  });

  test('args · 대상 · 흐름 없음 = 오류(구현 없음 · 지어내지 않는다)', () async {
    final OperatorSettingsActions a = acts();
    await expectLater(
      a.run(
        SettingsActionId.connectionTest,
        args: <String, String>{..._hcArgs, 'x': 'y'},
      ),
      throwsArgumentError,
    );
    await expectLater(
      a.run(
        SettingsActionId.notifyTestConfirm,
        args: const <String, String>{'x': 'y'},
      ),
      throwsArgumentError,
    );
    await expectLater(
      a.run(
        SettingsActionId.connectionTest,
        args: const <String, String>{'target': 'GITHUB_ARCHIVE'},
      ),
      throwsUnsupportedError,
    );
    final OperatorSettingsActions none = acts(flow: false, mode: null);
    await expectLater(
      none.run(SettingsActionId.connectionTest, args: _hcArgs),
      throwsUnsupportedError,
    );
    await expectLater(
      none.run(SettingsActionId.notifyTestConfirm),
      throwsUnsupportedError,
    );
    expect(hc.log, isEmpty);
  });

  test('🔴 FAILED 로 적는 코드 = 엔진 카탈로그 실패 문장 = 결과 글자', () {
    String? failureText(String step, String code) => onboardingStepsVmOf(
      mode: OperatingMode.autoTrade,
      facts: step == 'o_09'
          ? <String, OnboardingStepFact>{
              'o_10': const OnboardingStepFact(state: StepState.verified),
              'o_09': OnboardingStepFact(
                state: StepState.failed,
                failureReasonCode: code,
              ),
            }
          : <String, OnboardingStepFact>{
              'o_10': OnboardingStepFact(
                state: StepState.failed,
                failureReasonCode: code,
              ),
            },
      nowUtc: clock.nowUtc(),
    ).rows.singleWhere((OnboardingStep s) => s.stepId == step).failureText;
    // 🔴 짝 — 카탈로그에 실패 문장이 있는 코드 = FAILED 로 적는 코드(하나라도 어긋나면 = 문장 없는 FAILED · 쓰이지 않는 문장).
    final String? fallback = failureText('o_10', 'X_NOT_A_CODE');
    final Set<String> all = <String>{
      ...HealthchecksInputResultCodes.values,
      ...HealthchecksResultCodes.values,
      ...NotifyTestResultCodes.values,
    };
    expect(fallback, isNotNull);
    for (final String c in all) {
      expect(
        failureText('o_10', c) != fallback,
        kHealthchecksConnectFailedCodes.contains(c),
        reason: 'o_10 $c',
      );
      expect(
        failureText('o_09', c) != fallback,
        kNotifySendFailedCodes.contains(c),
        reason: 'o_09 $c',
      );
    }
    for (final String c in kHealthchecksConnectFailedCodes) {
      expect(
        failureText('o_10', c),
        healthchecksFailureOutcome(
          HealthchecksErrorKind.values.singleWhere(
            (HealthchecksErrorKind k) => k.wire == c,
          ),
          HealthchecksOnboardingStep.connect,
        ).headline,
        reason: c,
      );
    }
    for (final String c in kNotifySendFailedCodes) {
      expect(
        failureText('o_09', c),
        c == NotifyTestResultCodes.channelNone
            ? kNotifyChannelNone.headline
            : healthchecksFailureOutcome(
                HealthchecksErrorKind.values.singleWhere(
                  (HealthchecksErrorKind k) => k.wire == c,
                ),
                HealthchecksOnboardingStep.notifySend,
              ).headline,
        reason: c,
      );
    }
  });
}
