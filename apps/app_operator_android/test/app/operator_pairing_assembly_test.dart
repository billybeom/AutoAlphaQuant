// 🆕 미결 342 ⓐⓑⓒ — M9 S06 «조회 기기 연결» 조립 operator 판(설계 13 §8 R358) — 실 클라이언트(`SupabasePairingRpc`) + 가짜 HTTP ·
// 실 SQLite(쥔 epoch = `sync_state`) · 🔴 실 Supabase 0 · 값은 이어 붙여 만든다.
//
// ① 배선 = 실행 묶음 `pairingRpc` 없음 → 처리기 0 · S06 카드 부재 · 설정 동작 = 구현 없음 · 부트스트랩 = 기기 id 없음 → 클라이언트 0
// ② 발급 = 생체(목적 viewerPairing) 한 번 → 서버 한 번(기기 id · 쥔 epoch · 운영 설정 TTL) → 표본 ar_s06_01 · S06 카드 = QR 칸
// ③ 🔴 생체 취소 · 불가 · 던짐 · 창구 없음 = 망 0 · 표본 ar_s06_03 · 화면 상태 없음 · 리스 쥔 적 없음(epoch 0) · 수명 없음 = 생체도 0
// ④ 망 실패 = 표본 ar_s06_02 · 티켓 0 · S06 카드 = 발급 버튼 그대로
// ⑤ 만료 = 처리기 타이머가 티켓을 내린다 → S06 카드가 발급 버튼으로 돌아간다 · 가리기 시각 = 신뢰 시각(모르면 이 폰 시각)
// ⑥ 폐기 = 생체 0 · 서버 한 번(대상 기기) · 표본 ar_s06_04
// ⑦ 한 인스턴스 = 셸 provider · S06 VM · 설정 동작이 같은 처리기를 쓴다
// ⑧ 위젯 = S06 «QR 만들기» → QR 그림 · 유효 글자 · 결과 머리 · 버튼 사라짐 · 생체 거절 = 결과 글자 + 사유 코드 · QR 0 · 망 0

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:app_operator_android/app/operator_ops_status.dart';
import 'package:app_operator_android/app/operator_pairing.dart';
import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_shell.dart';
import 'package:app_operator_android/app/operator_view.dart';
import 'package:app_operator_android/engine/engine_boot.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/main.dart';
import 'package:app_operator_android/platform/bootstrap.dart'
    show operatorPairingRpc;
import 'package:core_engine/core_engine.dart'
    show
        BiometricOutcome,
        OperationsConfig,
        PairingTicketCardTexts,
        TrustedClock;
import 'package:core_engine/testing.dart' show MemorySecretVault;
import 'package:data_sync/data_sync.dart'
    show PairingTicket, SupabaseAuth, SupabasePairingRpc;
import 'package:domain_contracts/domain_contracts.dart'
    show
        ActionResult,
        AppRoutes,
        BiometricPurpose,
        Clock,
        DeviceAccessVm,
        OperatingMode,
        PairingTicketCard,
        SettingsActionId,
        SettingsSlotIds,
        UiLevel;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart' show MockClient;
import 'package:ui_shell/ui_shell.dart' show shellLinkOpenerProvider;

import '../engine/support.dart';

final String _ref = 'p' * 12 + '3' * 8;
final String _url = 'https://$_ref.supabase.co';
final String _pub = 'sb_${'publishable'}_${'Q' * 12}${'5' * 10}';
const String _devId = '3f2b8c1e-9a4d-4b6f-8e2a-1c5d7f9b0a3e';
const String _exp = '2026-12-08T00:15:00+00:00';
final DateTime _nowUtc = DateTime.utc(2026, 12, 8);

/// 고정 신뢰 시각(null = 모름).
class _FixedTrusted implements TrustedClock {
  const _FixedTrusted(this.at);

  final DateTime? at;

  @override
  DateTime? trustedNowUtc() => at;
}

/// 실제 시간과 함께 흐르는 신뢰 시각(만료 타이머 시험).
class _WallTrusted implements TrustedClock {
  @override
  DateTime? trustedNowUtc() => DateTime.now().toUtc();
}

http.Response _row(Object? code, Object? epoch, Object? exp) => http.Response(
  jsonEncode(<Object>[
    <String, Object?>{'code': code, 'epoch': epoch, 'expires_at': exp},
  ]),
  200,
);

/// 가짜 Supabase(로그인 · RPC) — RPC 를 적는다 · [down] = 망 실패 · 🆕 R363 조회 기기 목록 읽기(GET `app_device`) = [reads] 에 따로
/// (빈 목록 — 목록 자체는 `operator_viewer_list_test.dart`).
class _Net {
  bool down = false;
  String Function() exp = () => _exp;
  final List<http.Request> rpc = <http.Request>[];
  final List<http.Request> reads = <http.Request>[];

  late final http.Client client = MockClient((http.Request r) async {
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
    final bool listRead = r.url.path == '/rest/v1/app_device';
    (listRead ? reads : rpc).add(r);
    if (listRead) return http.Response('[]', 200);
    if (down) throw http.ClientException('down');
    return r.url.path.endsWith('pairing_revoke')
        ? _row(null, 7, null)
        : _row(null, 7, exp());
  });

  final MemorySecretVault vault = MemorySecretVault(<String, String>{
    'supabase.project_url': _url,
    'supabase.publishable_key': _pub,
    'supabase.refresh_token': 'ref-${'R' * 12}',
  });

  SupabasePairingRpc rpcOf(Clock clock) => SupabasePairingRpc(
    client,
    vault,
    SupabaseAuth(client, vault, clock: clock),
  );

  List<Map<String, Object?>> get bodies => <Map<String, Object?>>[
    for (final http.Request r in rpc)
      jsonDecode(r.body) as Map<String, Object?>,
  ];
}

String _readFixture(String rel) =>
    File('../../packages/domain_contracts/fixtures/$rel').readAsStringSync();

Map<String, Object?> _resultFx(String runId) {
  final Map<String, Object?> env = jsonDecode(
    _readFixture('m9/device_action_results.json'),
  ) as Map<String, Object?>;
  return (env['rows']! as List<Object?>)
      .cast<Map<String, Object?>>()
      .firstWhere((Map<String, Object?> r) => r['action_run_id'] == runId);
}

/// 표본 S06 VM 의 QR 카드(봉투 첫 행 `pairing`).
Object? _cardFx(String name) {
  final Map<String, Object?> env =
      jsonDecode(_readFixture('m9/$name.json')) as Map<String, Object?>;
  final Map<String, Object?> vm =
      (env['rows']! as List<Object?>).first! as Map<String, Object?>;
  return vm['pairing'];
}

Object? _card(PairingTicketCard? c) =>
    c == null ? null : jsonDecode(jsonEncode(c.toJson()));

void _like(ActionResult r, String fixture) {
  final Map<String, Object?> fx = _resultFx(fixture);
  expect(
    (r.id.wire, r.level.wire, r.headline, r.reasonCode, r.retryable),
    (fx['id'], fx['level'], fx['headline'], fx['reason_code'], fx['retryable']),
  );
}

void main() {
  tearDownAll(deleteTempDirs);

  late FakeClock clock;
  late LedgerFiles files;
  late _Net net;
  final List<BiometricPurpose> asked = <BiometricPurpose>[];
  late BiometricOutcome Function() answer;

  setUp(() {
    clock = FakeClock(kst(2026, 12, 8, 9, 0));
    files = openFiles(tempLedgerDir(), clock);
    net = _Net();
    asked.clear();
    answer = () => BiometricOutcome.ok;
  });
  tearDown(() => files.close());

  OperatorRuntime runtime({
    bool rpc = true,
    int? ttl = 15,
    TrustedClock? trusted,
    bool biometric = true,
  }) => OperatorRuntime(
    files: files,
    clock: clock,
    deviceId: _devId,
    trusted: trusted ?? _FixedTrusted(_nowUtc),
    vault: net.vault,
    kisHttp: MockClient((http.Request r) async => http.Response('', 500)),
    pairingRpc: rpc ? net.rpcOf(clock) : null,
    operations: OperationsConfig.fromJson(<String, Object?>{
      'migration': <String, Object?>{'ticket_ttl_minutes': ?ttl},
    }),
    biometricSign: biometric
        ? (BiometricPurpose p) async {
            asked.add(p);
            return answer();
          }
        : null,
  );

  /// 화면 상태(모의 · 자동 매매 확정) + 쥔 epoch([epoch] = 0 → 리스 행 없음).
  Future<OperatorRuntime> ready(OperatorRuntime rt, {int epoch = 7}) async {
    writeSimMode(files.sim, clock, committed: OperatingMode.autoTrade);
    rt.view.value = operatorViewOf(
      await bootEngine(files, clock: clock),
      files,
    );
    if (epoch > 0) {
      files.sim.execute(
        "INSERT INTO sync_state(target, last_ok_at, status, operator_epoch, updated_at) VALUES ('SUPABASE', NULL, 'OK', ?, '2026-12-08T00:00:00.000Z')",
        <Object?>[epoch],
      );
    }
    return rt;
  }

  ProviderContainer containerOf(OperatorRuntime rt) {
    final ProviderContainer c = ProviderContainer(
      overrides: operatorShellOverrides(rt),
    );
    addTearDown(c.dispose);
    return c;
  }

  Future<ActionResult> issue(ProviderContainer c) => c
      .read(operatorSettingsActionsProvider)!
      .run(SettingsActionId.devicePairingTicketCreate);

  Future<void> until(bool Function() ok) async {
    final Stopwatch w = Stopwatch()..start();
    while (!ok() && w.elapsed < const Duration(seconds: 5)) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }

  group('① 배선', () {
    test(
      '실행 묶음 pairingRpc 없음 = 처리기 0 · S06 카드 부재 · 설정 동작 = 구현 없음 · 망 0',
      () async {
        final OperatorRuntime rt = await ready(runtime(rpc: false));
        expect(operatorPairingOf(rt), isNull);
        final ProviderContainer c = containerOf(rt);
        expect(c.read(operatorPairingProvider), isNull);
        final DeviceAccessVm vm = await c
            .read(operatorOpsStatusProvider)
            .deviceAccess();
        expect(vm.pairing, isNull);
        await expectLater(issue(c), throwsUnsupportedError);
        expect(net.rpc, isEmpty);
        expect(asked, isEmpty);
      },
    );

    test(
      '부트스트랩 = 기기 id 없음 → 클라이언트 0 · 있음 → 실 클라이언트(실행 묶음의 http · 금고 · 로그인)',
      () {
        final SupabaseAuth auth = SupabaseAuth(
          net.client,
          net.vault,
          clock: clock,
        );
        expect(
          operatorPairingRpc(
            http: net.client,
            vault: net.vault,
            auth: auth,
            deviceId: null,
          ),
          isNull,
        );
        expect(
          operatorPairingRpc(
            http: net.client,
            vault: net.vault,
            auth: auth,
            deviceId: _devId,
          ),
          isA<SupabasePairingRpc>(),
        );
      },
    );

    test('🔴 한 인스턴스 = 셸 provider · S06 VM · 설정 동작이 같은 처리기(설정 동작으로 낸 티켓이 S06 카드에 보인다)', () async {
      final OperatorRuntime rt = await ready(runtime());
      final ProviderContainer c = containerOf(rt);
      final OperatorPairing p = c.read(operatorPairingProvider)!;
      final OperatorOpsStatusRepository ops = c.read(operatorOpsStatusProvider);
      expect(identical(ops.pairing, p), true);
      await issue(c);
      expect(p.ticket.value, isNotNull);
      expect((await ops.deviceAccess()).pairing!.qrSlotId, isNotNull);
    });
  });

  group('② 발급', () {
    test('생체(viewerPairing) 한 번 → 서버 한 번(기기 id · 쥔 epoch 7 · TTL 15) → 표본 ar_s06_01 · 카드 = 표본 device_access_ticket', () async {
      final OperatorRuntime rt = await ready(runtime());
      final ProviderContainer c = containerOf(rt);
      final OperatorOpsStatusRepository ops = c.read(operatorOpsStatusProvider);
      expect(
        _card((await ops.deviceAccess()).pairing),
        _cardFx('device_access'),
      );
      final ActionResult r = await issue(c);
      _like(r, 'ar_s06_01');
      expect(asked, <BiometricPurpose>[BiometricPurpose.viewerPairing]);
      expect(net.rpc.single.url.path, '/rest/v1/rpc/pairing_ticket_issue');
      expect(net.bodies.single['p_device_id'], _devId);
      expect(net.bodies.single['p_epoch'], 7);
      expect(net.bodies.single['p_ticket_ttl_minutes'], 15);
      final PairingTicket t = c.read(operatorPairingProvider)!.ticket.value!;
      expect(t.expiresAtUtc, DateTime.utc(2026, 12, 8, 0, 15));
      expect(
        _card((await ops.deviceAccess()).pairing),
        _cardFx('device_access_ticket'),
      );
    });
  });

  group('③ 🔴 생체 · 망 앞 관문', () {
    for (final BiometricOutcome o in <BiometricOutcome>[
      BiometricOutcome.canceled,
      BiometricOutcome.unavailable,
    ]) {
      test('생체 ${o.wire} = 망 0 · 표본 ar_s06_03 · 티켓 0 · 카드 = 발급 버튼', () async {
        answer = () => o;
        final OperatorRuntime rt = await ready(runtime());
        final ProviderContainer c = containerOf(rt);
        _like(await issue(c), 'ar_s06_03');
        expect(asked, <BiometricPurpose>[BiometricPurpose.viewerPairing]);
        expect(net.rpc, isEmpty);
        expect(c.read(operatorPairingProvider)!.ticket.value, isNull);
        expect(
          _card(
            (await c.read(operatorOpsStatusProvider).deviceAccess()).pairing,
          ),
          _cardFx('device_access'),
        );
      });
    }

    test('생체가 던짐 = 거절과 같다(망 0 · 표본 ar_s06_03)', () async {
      answer = () => throw StateError('prompt');
      final ProviderContainer c = containerOf(await ready(runtime()));
      _like(await issue(c), 'ar_s06_03');
      expect(net.rpc, isEmpty);
    });

    test('생체 창구 없음 = 늘 거절(망 0 · 표본 ar_s06_03)', () async {
      final ProviderContainer c = containerOf(
        await ready(runtime(biometric: false)),
      );
      _like(await issue(c), 'ar_s06_03');
      expect(net.rpc, isEmpty);
    });

    test('화면 상태 없음 · 리스 쥔 적 없음(epoch 0) · 수명 없음 = 생체도 0 · 망 0 · 막힘', () async {
      final List<ProviderContainer> cs = <ProviderContainer>[
        containerOf(runtime()),
        containerOf(await ready(runtime(), epoch: 0)),
      ];
      for (final ProviderContainer c in cs) {
        final ActionResult r = await issue(c);
        expect(r.level, isNot(UiLevel.ok));
        expect(c.read(operatorPairingProvider)!.ticket.value, isNull);
      }
      files.sim.execute(
        "INSERT INTO sync_state(target, last_ok_at, status, operator_epoch, updated_at) VALUES ('SUPABASE', NULL, 'OK', 7, '2026-12-08T00:00:00.000Z')",
      );
      final ProviderContainer noTtl = containerOf(runtime(ttl: null));
      noTtl.read(operatorRuntimeProvider).view.value = cs.last
          .read(operatorRuntimeProvider)
          .view
          .value;
      expect((await issue(noTtl)).level, isNot(UiLevel.ok));
      expect(asked, isEmpty);
      expect(net.rpc, isEmpty);
    });
  });

  group('④ 망 실패', () {
    test('닿지 못함 = 표본 ar_s06_02 · 티켓 0 · 카드 = 발급 버튼', () async {
      net.down = true;
      final ProviderContainer c = containerOf(await ready(runtime()));
      _like(await issue(c), 'ar_s06_02');
      expect(net.rpc, hasLength(1));
      expect(c.read(operatorPairingProvider)!.ticket.value, isNull);
      expect(
        _card((await c.read(operatorOpsStatusProvider).deviceAccess()).pairing),
        _cardFx('device_access'),
      );
    });
  });

  group('⑤ 만료', () {
    test('🔴 처리기 타이머가 티켓을 내린다 → S06 카드 QR → 발급 버튼(신뢰 시각 · 실제 시간)', () async {
      net.exp = () => DateTime.now()
          .toUtc()
          .add(const Duration(milliseconds: 1500))
          .toIso8601String();
      final OperatorRuntime rt = await ready(runtime(trusted: _WallTrusted()));
      final ProviderContainer c = containerOf(rt);
      final List<DeviceAccessVm> got = <DeviceAccessVm>[];
      final StreamSubscription<DeviceAccessVm> sub = c
          .read(operatorOpsStatusProvider)
          .watchDeviceAccess()
          .listen(got.add);
      addTearDown(sub.cancel);
      await until(() => got.isNotEmpty);
      expect(got.last.pairing!.issueAction, isNotNull);
      expect((await issue(c)).level, UiLevel.ok);
      await until(
        () => got.any((DeviceAccessVm v) => v.pairing!.qrSlotId != null),
      );
      expect(
        got
            .firstWhere((DeviceAccessVm v) => v.pairing!.qrSlotId != null)
            .pairing!
            .qrSlotId,
        SettingsSlotIds.pairingQrDisplay,
      );
      // 만료 뒤 = 처리기 타이머가 티켓을 내리고 → S06 은 다시 읽는다(1분 tick 을 기다리지 않는다).
      await until(
        () =>
            c.read(operatorPairingProvider)!.ticket.value == null &&
            got.last.pairing!.issueAction != null,
      );
      expect(c.read(operatorPairingProvider)!.ticket.value, isNull);
      expect(_card(got.last.pairing), _cardFx('device_access'));
    });

    test('가리기 시각 = 신뢰 시각 · 모르면 이 폰 시각 — 신뢰 시각이 서버 만료를 지났으면 받자마자 내린다', () async {
      expect(
        operatorPairingNowUtc(runtime(trusted: const _FixedTrusted(null))),
        clock.nowUtc(),
      );
      final DateTime late = DateTime.utc(2026, 12, 8, 0, 20);
      final OperatorRuntime rt = await ready(
        runtime(trusted: _FixedTrusted(late)),
      );
      expect(operatorPairingNowUtc(rt), late);
      final ProviderContainer c = containerOf(rt);
      expect((await issue(c)).level, UiLevel.ok);
      expect(c.read(operatorPairingProvider)!.ticket.value, isNull);
      expect(
        _card((await c.read(operatorOpsStatusProvider).deviceAccess()).pairing),
        _cardFx('device_access'),
      );
    });
  });

  group('⑥ 폐기', () {
    test('생체 0 · 서버 한 번(대상 기기 · 쥔 epoch) · 표본 ar_s06_04', () async {
      final ProviderContainer c = containerOf(await ready(runtime()));
      final ActionResult r = await c
          .read(operatorSettingsActionsProvider)!
          .run(
            SettingsActionId.deviceTokenRevoke,
            args: const <String, String>{'device_id': 'dev-vw'},
          );
      _like(r, 'ar_s06_04');
      expect(asked, isEmpty);
      expect(net.rpc.single.url.path, '/rest/v1/rpc/pairing_revoke');
      expect(net.bodies.single['p_target_device_id'], 'dev-vw');
      expect(net.bodies.single['p_device_id'], _devId);
      expect(net.bodies.single['p_epoch'], 7);
    });
  });

  group('⑧ 위젯 — 조립 셸 S06', () {
    Future<ProviderContainer> openS06(WidgetTester tester) async {
      final OperatorRuntime rt = runtime();
      final ProviderContainer c = ProviderContainer(
        overrides: operatorShellOverrides(rt),
      );
      files.sim.execute(
        'INSERT INTO onboarding_choice (id, operating_mode, chosen_at, committed_at) VALUES (1, ?, ?, ?)',
        <Object?>[
          OperatingMode.autoTrade.wire,
          clock.nowUtc().toIso8601String(),
          clock.nowUtc().toIso8601String(),
        ],
      );
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: const AutoAlphaQuantOperatorApp(shell: true),
        ),
      );
      await tester.pump();
      writeSimMode(files.sim, clock);
      final EngineBoot b = await tester.runAsync(
        () => bootEngine(files, clock: clock),
      ) as EngineBoot;
      rt.view.value = operatorViewOf(b, files);
      files.sim.execute(
        "INSERT INTO sync_state(target, last_ok_at, status, operator_epoch, updated_at) VALUES ('SUPABASE', NULL, 'OK', 7, '2026-12-08T00:00:00.000Z')",
      );
      await tester.pump();
      await tester.pump();
      c.read(shellLinkOpenerProvider).open(AppRoutes.settingsDevices);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await settle(tester);
      return c;
    }

    Future<void> close(WidgetTester tester, ProviderContainer c) async {
      await tester.pumpWidget(const SizedBox.shrink());
      c.dispose();
    }

    testWidgets('🔴 «QR 만들기» → 생체 한 번 → QR 그림 · 유효 글자 · 결과 머리 · 버튼 사라짐', (
      WidgetTester tester,
    ) async {
      final ProviderContainer c = await openS06(tester);
      expect(tester.takeException(), isNull);
      final Finder button = find.byKey(const Key('m9s06-issue'));
      expect(button, findsOneWidget);
      expect(find.text(PairingTicketCardTexts.headlineIssue), findsOneWidget);
      expect(find.byKey(const Key('pairing-qr-code')), findsNothing);
      await tester.ensureVisible(button);
      await tester.tap(button);
      await settle(tester);
      expect(asked, <BiometricPurpose>[BiometricPurpose.viewerPairing]);
      expect(net.rpc, hasLength(1));
      expect(find.byKey(const Key('pairing-qr-code')), findsOneWidget);
      expect(find.text(PairingTicketCardTexts.headlineShowing), findsOneWidget);
      expect(find.text('09:15 까지 유효'), findsOneWidget);
      expect(
        find.text(_resultFx('ar_s06_01')['headline']! as String),
        findsOneWidget,
      );
      expect(find.byKey(const Key('m9s06-issue')), findsNothing);
      await close(tester, c);
    });

    testWidgets('🔴 생체 거절 = 결과 글자 + 사유 코드 · QR 0 · 망 0 · 버튼 그대로', (
      WidgetTester tester,
    ) async {
      answer = () => BiometricOutcome.canceled;
      final ProviderContainer c = await openS06(tester);
      final Finder button = find.byKey(const Key('m9s06-issue'));
      await tester.ensureVisible(button);
      await tester.tap(button);
      await settle(tester);
      final Map<String, Object?> fx = _resultFx('ar_s06_03');
      expect(find.text(fx['headline']! as String), findsOneWidget);
      expect(find.text(fx['reason_code']! as String), findsOneWidget);
      expect(find.byKey(const Key('pairing-qr-code')), findsNothing);
      expect(find.byKey(const Key('m9s06-issue')), findsOneWidget);
      expect(net.rpc, isEmpty);
      await close(tester, c);
    });
  });
}

/// 가짜 HTTP · SQLite 는 실제 이벤트 루프 몫 — 실제 시간을 조금씩 주고 다시 그린다.
Future<void> settle(WidgetTester tester) async {
  for (int i = 0; i < 6; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pump();
  }
}
