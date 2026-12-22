// 🆕 미결 423 — M9 S06 조회 전용 기기 목록 조립 operator 판(설계 13 §8 R363 · 342 ⓒ 이어받음) — 실 클라이언트(`SupabasePairingRpc`) +
// 가짜 HTTP · 실 SQLite(화면 원장 · 쥔 epoch = `sync_state`) · 🔴 실 Supabase 0 · 값은 이어 붙여 만든다.
//
// ① 원천 없음(실행 묶음 `pairingRpc` 없음) = 0대 줄 그대로 · 망 0
// ② 첫 S06 읽기 = 기다리지 않는다(아직 = 행 · 줄 0) → 목록 한 번(GET `app_device` role viewer) → 0대 = 표본 빈 줄 · 다시 읽기 계기 없음 = 망 0
// ③ ACTIVE = «연결됨» + 「연결 끊기」(device_id) · REVOKED = «연결 끊김» · 버튼 0 · PENDING = 행 0 · 접속 글자 = 연결 시각 · 서버 접속 시각
// ④ 실패(캐시 0) = 행 · 줄 0 + 읽기 실패 칸(망 / 로그인 — 조치가 다르면 다른 글자 · 등급 · 🆕 R376) · 로그인 전 = 목록도 망 0
// ⑤ 끊기(설정 동작) = 서버 한 번 → 목록 다시 읽기 → 행 «연결 끊김» · 끊기 뒤 읽기 실패 = 앞 목록 그대로(캐시) + «HH:MM 에 읽은 것»
// ⑥ 읽는 중 끊기 = 끝난 뒤 한 번 더(앞선 답을 믿지 않는다)
// ⑦ 🔴 되울림 0 · `sync_state` 쓰기 0 — 스트림을 듣는 동안 읽기는 계기에만 · 화면 원장 변경 0(total_changes)
// ⑧ 주기(처리기 단위 · 짧은 간격) — 성공 · 티켓 없음 = 다시 읽기 0 · 실패 = 간격마다(알림 = 한 번) · 티켓 사는 동안 = 간격마다 ·
//    티켓 끝 = 한 번 더 · 끝(dispose) 뒤 늦은 답 = 알림 0 · 같은 목록 = 알림 0(읽은 시각만) · 간격 0 이하 = ArgumentError
// ⑨ 운영 설정 배선 — `devices.viewer_list_refresh_seconds` 있음 = 실패 뒤 다시 · 없음 = 주기 0
// ⑩ 위젯 — 조립 셸 S06 행 → 「연결 끊기」 펼침 → 확인 → 서버 한 번 → 행 «연결 끊김» · 버튼 사라짐
// 🆕 미결 438 ⓐ(설계 13 §8 R365) — 클레임 뒤 QR 닫기:
// ⑪ 처리기 단위 — 발급 시각(서버 = 만료 − 수명)과 같은 순간 이후에 연결된 행 = 티켓 버림 · 그 버림은 다시 읽기를 부르지 않는다 ·
//    1µs 앞 = 그대로 · REVOKED = 쓰인 티켓 · PENDING · RETIRED = 아님 · 읽기 실패 = 그대로 → 되살아나면 닫힘 · 새 발급 = 새 발급 시각으로만
// ⑫ 위젯 — 「QR 만들기」 → QR → 뷰어 클레임 → 다음 주기 읽기에서 QR 닫힘 · 「QR 만들기」 다시 · 새 행 «연결됨» · 🆕 R368 머리 = 연결 결과
// 🆕 미결 438 ⓑ(설계 13 §8 R368 · 계약 v1.54) — 연결 결과 한 줄:
// ⑬ 처리기 단위 — 티켓을 쓴 ACTIVE 행 = 그 기기 · 원래 만료 · 티켓 버림보다 먼저 · REVOKED 만 = 0 · 만료로 끝남 = 0 · 끊김 = 걷음(읽기 실패 =
//    그대로) · 새 발급 · clear = 걷음 · 원래 만료 순간 = 스스로 걷음(시계가 앞이면 다시 기다림)
// ⑭ S06 스트림 — QR → 결과 머리(표본) → 걷힘 = 보통 머리 · 사이에 보통 머리 0
// 🆕 미결 436(설계 13 §8 R376 · 계약 v1.55) — 다시 시도 = 다시 듣기:
// ⑮ S06 을 다시 들으면: 마지막 읽기가 실패였을 때만 목록을 한 번 다시 읽고 첫 값은 그 뒤 · 같은 실패여도 첫 값은 온다(버튼이 풀린다) ·
//    성공이었으면 읽기 0 · 듣는 중의 다른 계기(장부) = 읽기 0 · 처리기 단위 = 본 적 없음 · 성공 · 끝난 뒤 = 0 · 읽는 중 = 그 읽기
// ⑯ 위젯 — 실패 칸 + 「다시 시도」 → 읽는 동안 버튼 막힘 → 성공 = 칸 사라지고 행이 온다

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
import 'package:core_engine/core_engine.dart'
    show
        BiometricOutcome,
        OperationsConfig,
        PairingCallFailure,
        PairingTicketCardTexts,
        TrustedClock,
        kDeviceAccessNoViewers;
import 'package:core_engine/testing.dart' show MemorySecretVault;
import 'package:data_sync/data_sync.dart'
    show SupabaseAuth, SupabasePairingRpc, ViewerDevice, kViewerDeviceColumns;
import 'package:domain_contracts/domain_contracts.dart'
    show
        ActionResult,
        AppRoutes,
        BiometricPurpose,
        Clock,
        DeviceAccessVm,
        DeviceListNotice,
        DeviceRow,
        OperatingMode,
        SettingsActionId,
        UiLevel;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart' show MockClient;
import 'package:ui_shell/ui_shell.dart' show shellLinkOpenerProvider;

import '../engine/support.dart';

final String _ref = 'w' * 12 + '4' * 8;
final String _url = 'https://$_ref.supabase.co';
final String _pub = 'sb_${'publishable'}_${'W' * 12}${'7' * 10}';
const String _devId = '3f2b8c1e-9a4d-4b6f-8e2a-1c5d7f9b0a3e';
const String _network = '네트워크를 확인하세요. 잠시 뒤 다시 읽습니다.';
const String _login = '설정에서 Supabase 연결과 로그인을 확인하세요.';

class _FixedTrusted implements TrustedClock {
  const _FixedTrusted(this.at);

  final DateTime? at;

  @override
  DateTime? trustedNowUtc() => at;
}

class _Wall implements Clock {
  @override
  DateTime nowUtc() => DateTime.now().toUtc();
}

http.Response _row(Object? code, Object? epoch, Object? exp) => http.Response(
  jsonEncode(<Object>[
    <String, Object?>{'code': code, 'epoch': epoch, 'expires_at': exp},
  ]),
  200,
);

/// 서버의 viewer 행(가짜 `app_device`).
List<Map<String, Object?>> _server() => <Map<String, Object?>>[
  <String, Object?>{
    'device_id': 'vw-tab',
    'label': '태블릿',
    'status': 'ACTIVE',
    'paired_at': '2026-12-07T23:55:00+00:00',
    'last_seen_at': null,
  },
  <String, Object?>{
    'device_id': 'vw-old',
    'label': '예전 폰',
    'status': 'REVOKED',
    'paired_at': '2026-11-01T00:00:00+00:00',
    'last_seen_at': '2026-11-20T01:02:00+00:00',
  },
  <String, Object?>{
    'device_id': 'vw-self',
    'label': '',
    'status': 'PENDING',
    'paired_at': '2026-12-07T00:00:00+00:00',
    'last_seen_at': null,
  },
];

/// 가짜 Supabase(로그인 · 목록 GET · 페어링 RPC) — 끊기 = 서버 행을 REVOKED 로 바꾼다 · [fail] = 목록 실패 응답 ·
/// [gate] = 목록 답을 붙잡는다(답 = 요청 순간의 행).
class _Net {
  _Net({bool signedIn = true, bool configured = true})
    : vault = MemorySecretVault(_vaultOf(signedIn, configured));

  final MemorySecretVault vault;
  List<Map<String, Object?>> rows = _server();
  // 🆕 R365 — 발급 답의 만료 시각(없음 = 지금 + 10분).
  String? issueExpires;
  http.Response Function()? fail;
  Completer<void>? gate;
  final List<http.Request> reads = <http.Request>[];
  final List<http.Request> rpc = <http.Request>[];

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
    if (listRead) return _listReply();
    if (r.url.path.endsWith('pairing_revoke')) {
      final Object? target =
          (jsonDecode(r.body) as Map<String, Object?>)['p_target_device_id'];
      rows = <Map<String, Object?>>[
        for (final Map<String, Object?> m in rows)
          m['device_id'] == target
              ? <String, Object?>{...m, 'status': 'REVOKED'}
              : m,
      ];
      return _row(null, 7, null);
    }
    return _row(
      null,
      7,
      issueExpires ??
          DateTime.now()
              .toUtc()
              .add(const Duration(minutes: 10))
              .toIso8601String(),
    );
  });

  // 🆕 R365 — 뷰어가 QR 로 연결했다(서버가 행을 넣는다 · `paired_at` = 서버 시각).
  void claim(String status, DateTime pairedAt) {
    rows = <Map<String, Object?>>[
      ...rows,
      <String, Object?>{
        'device_id': 'vw-new',
        'label': '새 태블릿',
        'status': status,
        'paired_at': pairedAt.toUtc().toIso8601String(),
        'last_seen_at': null,
      },
    ];
  }

  // 목록 답 = 요청 순간의 행(붙잡혀 있으면 놓일 때까지 기다린다).
  Future<http.Response> _listReply() async {
    final http.Response Function()? f = fail;
    final String body = jsonEncode(rows);
    final Completer<void>? g = gate;
    if (g != null) await g.future;
    return f?.call() ?? http.Response.bytes(utf8.encode(body), 200);
  }

  SupabasePairingRpc rpcOf(Clock clock) => SupabasePairingRpc(
    client,
    vault,
    SupabaseAuth(client, vault, clock: clock),
  );
}

/// 금고(로그인 전 = 새로고침 토큰 없음 · 연결 칸 없음 = 주소 · 키 없음).
Map<String, String> _vaultOf(bool signedIn, bool configured) {
  final Map<String, String> m = <String, String>{
    'supabase.project_url': _url,
    'supabase.publishable_key': _pub,
    'supabase.refresh_token': 'ref-${'R' * 12}',
  };
  final Set<String> drop = <String>{
    ...signedIn ? const <String>[] : const <String>['supabase.refresh_token'],
    ...configured
        ? const <String>[]
        : const <String>['supabase.project_url', 'supabase.publishable_key'],
  };
  return m..removeWhere((String k, String _) => drop.contains(k));
}

Map<String, Object?> _fxEmpty() {
  final Map<String, Object?> env = jsonDecode(
    File(
      '../../packages/domain_contracts/fixtures/m9/device_access_no_viewers.json',
    ).readAsStringSync(),
  ) as Map<String, Object?>;
  return (env['rows']! as List<Object?>).first! as Map<String, Object?>;
}

Future<void> _until(bool Function() ok) async {
  final Stopwatch w = Stopwatch()..start();
  while (!ok() && w.elapsed < const Duration(seconds: 5)) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  tearDownAll(deleteTempDirs);

  late FakeClock clock;
  late LedgerFiles files;
  late _Net net;

  setUp(() {
    clock = FakeClock(kst(2026, 12, 8, 9, 0));
    files = openFiles(tempLedgerDir(), clock);
    net = _Net();
  });
  tearDown(() => files.close());

  OperatorRuntime runtime({bool rpc = true, int? every}) => OperatorRuntime(
    files: files,
    clock: clock,
    deviceId: _devId,
    trusted: _FixedTrusted(DateTime.utc(2026, 12, 8)),
    vault: net.vault,
    kisHttp: MockClient((http.Request r) async => http.Response('', 500)),
    pairingRpc: rpc ? net.rpcOf(clock) : null,
    operations: OperationsConfig.fromJson(<String, Object?>{
      'migration': <String, Object?>{'ticket_ttl_minutes': 15},
      // 간격 없음 = 값 null(키 있음 · 주기 0).
      'devices': <String, Object?>{'viewer_list_refresh_seconds': every},
    }),
    biometricSign: (BiometricPurpose p) async => BiometricOutcome.ok,
  );

  Future<OperatorRuntime> ready(OperatorRuntime rt) async {
    writeSimMode(files.sim, clock, committed: OperatingMode.autoTrade);
    rt.view.value = operatorViewOf(
      await bootEngine(files, clock: clock),
      files,
    );
    files.sim.execute(
      "INSERT INTO sync_state(target, last_ok_at, status, operator_epoch, updated_at) VALUES ('SUPABASE', NULL, 'OK', 7, '2026-12-08T00:00:00.000Z')",
    );
    return rt;
  }

  ProviderContainer containerOf(OperatorRuntime rt) {
    final ProviderContainer c = ProviderContainer(
      overrides: operatorShellOverrides(rt),
    );
    addTearDown(c.dispose);
    return c;
  }

  /// S06 VM 을 한 번 읽고 · 처리기 읽기가 끝나면 다시 읽는다.
  Future<DeviceAccessVm> loaded(ProviderContainer c) async {
    await c.read(operatorOpsStatusProvider).deviceAccess();
    await c.read(operatorPairingProvider)!.viewersSettled();
    return c.read(operatorOpsStatusProvider).deviceAccess();
  }

  Future<ActionResult> revoke(ProviderContainer c, String id) => c
      .read(operatorSettingsActionsProvider)!
      .run(
        SettingsActionId.deviceTokenRevoke,
        args: <String, String>{'device_id': id},
      );

  test('① 원천 없음 = 이 폰 한 행 · 0대 줄 그대로(R358 전과 같다) · 망 0', () async {
    final ProviderContainer c = containerOf(await ready(runtime(rpc: false)));
    final DeviceAccessVm vm = await c
        .read(operatorOpsStatusProvider)
        .deviceAccess();
    expect(vm.devices, hasLength(1));
    expect(vm.emptyLabel, kDeviceAccessNoViewers);
    expect(net.reads, isEmpty);
  });

  test('🔴 ② 첫 읽기 = 기다리지 않음(아직 = 줄 0) → GET 하나(role viewer) → 0대 = 표본 빈 줄 · 계기 없음 = 다시 읽기 0', () async {
    net.rows = <Map<String, Object?>>[];
    final ProviderContainer c = containerOf(await ready(runtime()));
    final OperatorOpsStatusRepository ops = c.read(operatorOpsStatusProvider);
    final DeviceAccessVm first = await ops.deviceAccess();
    expect(first.devices, hasLength(1));
    expect(first.emptyLabel, isNull);
    expect(first.asOf.label, '기기 기준 2026-12-08 09:00');
    await c.read(operatorPairingProvider)!.viewersSettled();
    final DeviceAccessVm vm = await ops.deviceAccess();
    expect(vm.devices, hasLength(1));
    expect(vm.emptyLabel, _fxEmpty()['empty_label']);
    expect(vm.asOf.label, '기기 기준 2026-12-08 09:00');
    expect(net.reads, hasLength(1));
    final http.Request q = net.reads.single;
    expect(q.method, 'GET');
    expect(q.url.queryParameters, <String, String>{
      'select': kViewerDeviceColumns,
      'role': 'eq.viewer',
      'order': 'paired_at.desc,device_id.asc',
    });
    for (int i = 0; i < 3; i++) {
      await ops.deviceAccess();
    }
    await c.read(operatorPairingProvider)!.viewersSettled();
    expect(net.reads, hasLength(1));
    expect(net.rpc, isEmpty);
  });

  test('🔴 ③ ACTIVE = «연결됨» + 연결 끊기(device_id) · REVOKED = «연결 끊김» · 버튼 0 · PENDING 행 0 · 접속 글자', () async {
    final ProviderContainer c = containerOf(await ready(runtime()));
    final DeviceAccessVm vm = await loaded(c);
    expect(vm.devices.map((DeviceRow r) => r.deviceId), <String>[
      _devId,
      'vw-tab',
      'vw-old',
    ]);
    final DeviceRow tab = vm.devices[1];
    expect(
      (tab.label, tab.roleLabel, tab.statusLabel, tab.lastSeenText),
      ('태블릿', '조회 전용', '연결됨', '연결 시각 12-08 08:55'),
    );
    expect(tab.level, UiLevel.ok);
    expect(tab.revokeAction!.id, SettingsActionId.deviceTokenRevoke);
    expect(tab.revokeAction!.args, <String, String>{'device_id': 'vw-tab'});
    expect(tab.revokeConfirmText, startsWith('태블릿의 조회 연결을 지금 끊습니다.'));
    final DeviceRow old = vm.devices[2];
    expect(
      (old.statusLabel, old.lastSeenText, old.level),
      ('연결 끊김', '11-20 10:02', UiLevel.info),
    );
    expect(old.revokeAction, isNull);
    expect(vm.emptyLabel, isNull);
  });

  test('④ 실패(캐시 0) = 행 · 줄 0 + 읽기 실패 칸 — 망 / 서버 = 망 글자 WATCH · 로그인 전 = 로그인 글자 ACT(목록 망 0) · 기준 고지 = 시각만', () async {
    net.fail = () => http.Response('', 503);
    final ProviderContainer c = containerOf(await ready(runtime()));
    final DeviceAccessVm vm = await loaded(c);
    expect(vm.devices, hasLength(1));
    expect(vm.emptyLabel, isNull);
    expect(
      vm.listNotice,
      const DeviceListNotice(
        text: '조회 기기 목록을 읽지 못했습니다. $_network',
        level: UiLevel.watch,
      ),
    );
    expect(vm.asOf.label, '기기 기준 2026-12-08 09:00');
    expect(
      c.read(operatorPairingProvider)!.viewers.value!.failure,
      PairingCallFailure.unreachable,
    );
    // 로그인 전.
    files.close();
    files = openFiles(tempLedgerDir(), clock);
    net = _Net(signedIn: false);
    final ProviderContainer out = containerOf(await ready(runtime()));
    final DeviceAccessVm o = await loaded(out);
    expect(o.devices, hasLength(1));
    expect(
      o.listNotice,
      const DeviceListNotice(
        text: '조회 기기 목록을 읽지 못했습니다. $_login',
        level: UiLevel.act,
      ),
    );
    expect(net.reads, isEmpty);
  });

  test(
    '🔴 ⑤ 끊기 = 서버 한 번 → 목록 다시 읽기 → «연결 끊김» · 끊기 뒤 읽기 실패 = 앞 목록 그대로 + 읽은 시각',
    () async {
      final ProviderContainer c = containerOf(await ready(runtime()));
      final OperatorPairing p = c.read(operatorPairingProvider)!;
      expect((await loaded(c)).devices[1].statusLabel, '연결됨');
      final ActionResult r = await revoke(c, 'vw-tab');
      expect(r.level, UiLevel.ok);
      expect(net.rpc.single.url.path, '/rest/v1/rpc/pairing_revoke');
      await p.viewersSettled();
      expect(net.reads, hasLength(2));
      final DeviceAccessVm after = await c
          .read(operatorOpsStatusProvider)
          .deviceAccess();
      expect(after.devices, hasLength(3));
      expect(
        after.devices.skip(1).map((DeviceRow d) => d.statusLabel),
        <String>['연결 끊김', '연결 끊김'],
      );
      expect(
        after.devices.every((DeviceRow d) => d.revokeAction == null),
        true,
      );
      // ACTIVE 0 = 0대 줄.
      expect(after.emptyLabel, kDeviceAccessNoViewers);
      // 시계가 흐른 뒤 끊기 · 다시 읽기 실패 = 앞 목록 + «09:00 에 읽은 것».
      clock.now = clock.now.add(const Duration(minutes: 7));
      net.fail = () => http.Response('', 500);
      await revoke(c, 'vw-old');
      await p.viewersSettled();
      expect(net.reads, hasLength(3));
      final DeviceAccessVm held = await c
          .read(operatorOpsStatusProvider)
          .deviceAccess();
      expect(held.devices, hasLength(3));
      expect(
        held.listNotice,
        const DeviceListNotice(
          text: '조회 기기 목록은 12-08 09:00 에 읽은 것입니다. 지금은 읽지 못했습니다. $_network',
          level: UiLevel.watch,
        ),
      );
      expect(held.asOf.label, '기기 기준 2026-12-08 09:07');
    },
  );

  test('⑥ 읽는 중 끊기 = 끝난 뒤 한 번 더(끊기 전 답을 믿지 않는다)', () async {
    final ProviderContainer c = containerOf(await ready(runtime()));
    final OperatorPairing p = c.read(operatorPairingProvider)!;
    net.gate = Completer<void>();
    await c.read(operatorOpsStatusProvider).deviceAccess();
    await _until(() => net.reads.isNotEmpty);
    await revoke(c, 'vw-tab');
    expect(net.reads, hasLength(1));
    net.gate!.complete();
    net.gate = null;
    await p.viewersSettled();
    expect(net.reads, hasLength(2));
    final DeviceAccessVm vm = await c
        .read(operatorOpsStatusProvider)
        .deviceAccess();
    expect(vm.devices[1].deviceId, 'vw-tab');
    expect(vm.devices[1].statusLabel, '연결 끊김');
  });

  test('🔴 ⑦ 되울림 0 · sync_state 쓰기 0 — 듣는 동안 읽기는 계기에만 · 화면 원장 변경 0', () async {
    final OperatorRuntime rt = await ready(runtime(every: 1));
    final ProviderContainer c = containerOf(rt);
    String syncState() => files.sim
        .select('SELECT * FROM sync_state ORDER BY target')
        .rows
        .toString();
    Object? changes() =>
        files.sim.select('SELECT total_changes() AS n').first['n'];
    final String before = syncState();
    final Object? n0 = changes();
    final List<DeviceAccessVm> got = <DeviceAccessVm>[];
    final StreamSubscription<DeviceAccessVm> sub = c
        .read(operatorOpsStatusProvider)
        .watchDeviceAccess()
        .listen(got.add);
    addTearDown(sub.cancel);
    await _until(() => got.length >= 2);
    expect(got.first.devices, hasLength(1));
    expect(got.last.devices, hasLength(3));
    // 간격(1초)이 지나도 티켓 없음 · 실패 아님 = 다시 읽기 0 · 다시 냄 0.
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    expect(net.reads, hasLength(1));
    expect(got, hasLength(2));
    expect(syncState(), before);
    expect(changes(), n0);
    // 끊기 → 다시 읽기 한 번 → 다시 냄 한 번 · 그 뒤 조용.
    await revoke(c, 'vw-tab');
    await _until(() => got.length >= 3);
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    expect(net.reads, hasLength(2));
    expect(got, hasLength(3));
    expect(got.last.devices[1].statusLabel, '연결 끊김');
    expect(syncState(), before);
    expect(changes(), n0);
  });

  group('⑧ 주기(처리기 단위)', () {
    OperatorPairing unit({Duration? every, DateTime Function()? at}) {
      final OperatorPairing p = OperatorPairing(
        rpc: net.rpcOf(_Wall()),
        deviceId: () => _devId,
        epoch: () => 7,
        ticketTtlMinutes: 15,
        confirm: () async => true,
        viewerRefresh: every,
        viewerNow: at,
      );
      addTearDown(p.dispose);
      return p;
    }

    const Duration every = Duration(milliseconds: 40);
    Future<void> wait() =>
        Future<void>.delayed(const Duration(milliseconds: 250));

    test('🔴 성공 · 티켓 없음 = 다시 읽기 0 · S06 을 본 적 없음 = 끊기 · 티켓 끝도 읽기 0', () async {
      final OperatorPairing idle = unit(every: every);
      await idle.revoke('ar-1', const <String, String>{'device_id': 'vw-tab'});
      await idle.issue('ar-2', const <String, String>{});
      idle.clear();
      await wait();
      expect(net.reads, isEmpty);
      final OperatorPairing p = unit(every: every);
      await p.ensureViewers();
      await wait();
      expect(net.reads, hasLength(1));
      expect(p.viewers.value!.rows, hasLength(3));
    });

    test('🔴 실패 = 간격마다 다시(알림 = 처음 한 번 · 같은 실패) → 되살아나면 멈춘다', () async {
      net.fail = () => http.Response('', 502);
      final OperatorPairing p = unit(every: every);
      int notes = 0;
      p.viewers.addListener(() => notes++);
      await p.ensureViewers();
      await _until(() => net.reads.length >= 3);
      expect(notes, 1);
      net.fail = null;
      await _until(() => p.viewers.value!.failure == null);
      expect(notes, 2);
      final int n = net.reads.length;
      await wait();
      expect(net.reads, hasLength(n));
    });

    test('🔴 티켓 사는 동안 = 간격마다 · 티켓 끝 = 한 번 더 · 그 뒤 멈춤', () async {
      final OperatorPairing p = unit(every: every);
      await p.ensureViewers();
      expect(net.reads, hasLength(1));
      expect(
        (await p.issue('ar-1', const <String, String>{})).level,
        UiLevel.ok,
      );
      await _until(() => net.reads.length >= 3);
      p.clear();
      await p.viewersSettled();
      await wait();
      final int m = net.reads.length;
      await wait();
      expect(net.reads, hasLength(m));
    });

    test('🔴 티켓 끝 = 주기를 기다리지 않고 곧바로 한 번 더(마지막 클레임을 줍는다)', () async {
      // 간격이 길어 주기 타이머로는 읽지 않는다 — 읽기가 늘면 티켓 끝 계기다.
      final OperatorPairing p = unit(every: const Duration(seconds: 30));
      await p.ensureViewers();
      expect(
        (await p.issue('ar-1', const <String, String>{})).level,
        UiLevel.ok,
      );
      await wait();
      expect(net.reads, hasLength(1));
      p.clear();
      await _until(() => net.reads.length >= 2);
      await p.viewersSettled();
      expect(net.reads, hasLength(2));
    });

    test('실패 갈래 맞춤 — 연결 칸 없음 · 로그인 전 · 권한 거절 · 망 · 서버 · 꼴', () async {
      Future<PairingCallFailure?> failureOf(_Net n) async {
        net = n;
        final OperatorPairing p = unit();
        await p.ensureViewers();
        await p.viewersSettled();
        return p.viewers.value!.failure;
      }

      expect(
        await failureOf(_Net(configured: false)),
        PairingCallFailure.notConfigured,
      );
      expect(
        await failureOf(_Net(signedIn: false)),
        PairingCallFailure.notSignedIn,
      );
      expect(
        await failureOf(_Net()..fail = () => http.Response('', 403)),
        PairingCallFailure.notSignedIn,
      );
      expect(
        await failureOf(
          _Net()..fail = () => throw http.ClientException('down'),
        ),
        PairingCallFailure.unreachable,
      );
      expect(
        await failureOf(_Net()..fail = () => http.Response('', 500)),
        PairingCallFailure.unreachable,
      );
      expect(
        await failureOf(_Net()..fail = () => http.Response('', 404)),
        PairingCallFailure.unreadable,
      );
    });

    test('같은 목록 = 알림 0(읽은 시각만 조용히) · 바뀐 목록 = 알림', () async {
      DateTime now = DateTime.utc(2026, 12, 8);
      final OperatorPairing p = unit(at: () => now);
      int notes = 0;
      p.viewers.addListener(() => notes++);
      await p.ensureViewers();
      expect(notes, 1);
      expect(p.viewers.value!.readAtUtc, DateTime.utc(2026, 12, 8));
      now = DateTime.utc(2026, 12, 8, 0, 5);
      await p.revoke('ar-1', const <String, String>{'device_id': 'nobody'});
      await p.viewersSettled();
      expect(net.reads, hasLength(2));
      expect(notes, 1);
      expect(p.viewers.value!.readAtUtc, DateTime.utc(2026, 12, 8, 0, 5));
      await p.revoke('ar-2', const <String, String>{'device_id': 'vw-tab'});
      await p.viewersSettled();
      expect(notes, 2);
      expect(p.viewers.value!.rows!.first.status, 'REVOKED');
    });

    test('🔴 끝(dispose) 뒤 늦은 답 = 알림 · 읽기 0 · 던짐 0', () async {
      net.gate = Completer<void>();
      final OperatorPairing p = unit(every: every);
      int notes = 0;
      p.viewers.addListener(() => notes++);
      final Future<void> reading = p.ensureViewers();
      await _until(() => net.reads.isNotEmpty);
      p.dispose();
      net.gate!.complete();
      await reading;
      await wait();
      expect(notes, 0);
      expect(net.reads, hasLength(1));
      await p.ensureViewers();
      expect(net.reads, hasLength(1));
    });

    test('간격 0 이하 = ArgumentError', () {
      for (final Duration d in <Duration>[
        Duration.zero,
        const Duration(seconds: -1),
      ]) {
        expect(
          () => OperatorPairing(
            rpc: net.rpcOf(_Wall()),
            deviceId: () => _devId,
            epoch: () => 7,
            ticketTtlMinutes: 15,
            confirm: () async => true,
            viewerRefresh: d,
          ),
          throwsArgumentError,
        );
      }
    });
  });

  test('⑨ 운영 설정 배선 — 간격 있음 = 실패 뒤 다시 읽는다 · 없음 = 주기 0', () async {
    net.fail = () => http.Response('', 500);
    final ProviderContainer none = containerOf(await ready(runtime()));
    await loaded(none);
    final ProviderContainer one = containerOf(runtime(every: 1));
    one.read(operatorRuntimeProvider).view.value = none
        .read(operatorRuntimeProvider)
        .view
        .value;
    await one.read(operatorOpsStatusProvider).deviceAccess();
    await one.read(operatorPairingProvider)!.viewersSettled();
    expect(net.reads, hasLength(2));
    await Future<void>.delayed(const Duration(milliseconds: 1600));
    // 간격 있는 쪽만 한 번 더.
    expect(net.reads, hasLength(3));
  });

  group('⑩ 위젯 — 조립 셸 S06', () {
    testWidgets('🔴 행 → 「연결 끊기」 펼침 → 확인 → 서버 한 번 → 행 «연결 끊김» · 버튼 사라짐', (
      WidgetTester tester,
    ) async {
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
      tester.view.physicalSize = const Size(390, 1600);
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
      await _settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('태블릿'), findsOneWidget);
      expect(find.text('연결됨'), findsOneWidget);
      expect(find.text('예전 폰'), findsOneWidget);
      expect(find.byKey(const Key('m9s06-empty')), findsNothing);
      final Finder open = find.byKey(const ValueKey<String>('m9s06-revoke-1'));
      expect(open, findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('m9s06-revoke-2')),
        findsNothing,
      );
      await tester.ensureVisible(open);
      await tester.tap(open);
      await tester.pump();
      final Finder yes = find.byKey(
        const ValueKey<String>('m9s06-confirm-yes-1'),
      );
      expect(find.textContaining('태블릿의 조회 연결을 지금 끊습니다.'), findsOneWidget);
      await tester.ensureVisible(yes);
      await tester.tap(yes);
      await _settle(tester);
      expect(net.rpc.single.url.path, '/rest/v1/rpc/pairing_revoke');
      expect(net.reads, hasLength(2));
      expect(find.text('연결됨'), findsNothing);
      expect(find.text('연결 끊김'), findsNWidgets(2));
      expect(
        find.byKey(const ValueKey<String>('m9s06-revoke-1')),
        findsNothing,
      );
      expect(find.byKey(const Key('m9s06-empty')), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      c.dispose();
    });
  });

  group('⑪ 클레임 뒤 QR 닫기(처리기 단위 · R365)', () {
    // 발급 시각(서버) = 만료 − 수명 15분.
    const String exp = '2026-12-08T00:15:00.000123Z';
    final DateTime issuedAt = DateTime.utc(2026, 12, 8, 0, 0, 0, 0, 123);
    const Duration every = Duration(milliseconds: 40);
    Future<void> wait() =>
        Future<void>.delayed(const Duration(milliseconds: 250));

    Future<OperatorPairing> issued() async {
      net.issueExpires ??= exp;
      final OperatorPairing p = OperatorPairing(
        rpc: net.rpcOf(_Wall()),
        deviceId: () => _devId,
        epoch: () => 7,
        ticketTtlMinutes: 15,
        confirm: () async => true,
        viewerRefresh: every,
      );
      addTearDown(p.dispose);
      await p.ensureViewers();
      expect(
        (await p.issue('ar-1', const <String, String>{})).level,
        UiLevel.ok,
      );
      expect(p.ticket.value, isNotNull);
      return p;
    }

    List<String> ids(OperatorPairing p) =>
        p.viewers.value!.rows!.map((ViewerDevice d) => d.deviceId).toList();

    test(
      '🔴 발급 시각과 같은 순간에 연결된 ACTIVE = 티켓 버림 · 새 행 · 그 버림은 다시 읽기를 부르지 않는다',
      () async {
        final OperatorPairing p = await issued();
        final List<int> drops = <int>[];
        p.ticket.addListener(() => drops.add(net.reads.length));
        net.claim('ACTIVE', issuedAt);
        await _until(() => p.ticket.value == null);
        await p.viewersSettled();
        await wait();
        expect(drops, hasLength(1));
        expect(net.reads, hasLength(drops.single));
        expect(ids(p), contains('vw-new'));
        expect(net.rpc, hasLength(1));
      },
    );

    test('발급 1µs 앞에 연결된 행 = 티켓 그대로(간격마다 계속 읽는다)', () async {
      final OperatorPairing p = await issued();
      net.claim('ACTIVE', issuedAt.subtract(const Duration(microseconds: 1)));
      final int n = net.reads.length;
      await _until(() => net.reads.length >= n + 3);
      await p.viewersSettled();
      expect(ids(p), contains('vw-new'));
      expect(p.ticket.value, isNotNull);
    });

    test(
      'REVOKED(연결 뒤 곧 끊김) = 쓰인 티켓 · PENDING · RETIRED = 클레임 흔적 아님',
      () async {
        Future<bool> closedBy(String status) async {
          net = _Net();
          final OperatorPairing p = await issued();
          net.claim(status, issuedAt.add(const Duration(seconds: 1)));
          final int n = net.reads.length;
          await _until(
            () => p.ticket.value == null || net.reads.length >= n + 3,
          );
          await p.viewersSettled();
          expect(ids(p), contains('vw-new'));
          return p.ticket.value == null;
        }

        expect(await closedBy('REVOKED'), isTrue);
        expect(await closedBy('PENDING'), isFalse);
        expect(await closedBy('RETIRED'), isFalse);
        expect(await closedBy('ACTIVE'), isTrue);
      },
    );

    test('읽기 실패 = 티켓 그대로 → 되살아난 읽기에서 닫힘', () async {
      final OperatorPairing p = await issued();
      net.claim('ACTIVE', issuedAt.add(const Duration(minutes: 1)));
      net.fail = () => http.Response('', 502);
      final int n = net.reads.length;
      await _until(() => net.reads.length >= n + 3);
      expect(p.viewers.value!.failure, PairingCallFailure.unreachable);
      expect(p.ticket.value, isNotNull);
      net.fail = null;
      await _until(() => p.ticket.value == null);
      expect(p.ticket.value, isNull);
      expect(ids(p), contains('vw-new'));
    });

    test('새 발급 = 새 발급 시각으로만 — 앞 티켓 뒤 · 새 티켓 앞에 연결된 행은 새 티켓을 닫지 않는다', () async {
      final OperatorPairing p = await issued();
      net.issueExpires = '2026-12-08T00:20:00.000Z';
      expect(
        (await p.issue('ar-2', const <String, String>{})).level,
        UiLevel.ok,
      );
      net.claim('ACTIVE', DateTime.utc(2026, 12, 8, 0, 3));
      final int n = net.reads.length;
      await _until(() => net.reads.length >= n + 3);
      await p.viewersSettled();
      expect(ids(p), contains('vw-new'));
      expect(p.ticket.value!.expiresAtUtc, DateTime.utc(2026, 12, 8, 0, 20));
    });
  });

  group('⑬ 🆕 연결 결과(처리기 단위 · R368 · 438 ⓑ)', () {
    const String exp = '2026-12-08T00:15:00.000Z';
    final DateTime expAt = DateTime.utc(2026, 12, 8, 0, 15);
    final DateTime issuedAt = DateTime.utc(2026, 12, 8);
    const Duration every = Duration(milliseconds: 40);
    late DateTime now;

    // [timed] = 만료를 가리는 시계를 준다(없음 = 타이머 0).
    Future<OperatorPairing> issued({bool timed = false}) async {
      net.issueExpires = exp;
      final OperatorPairing p = OperatorPairing(
        rpc: net.rpcOf(_Wall()),
        deviceId: () => _devId,
        epoch: () => 7,
        ticketTtlMinutes: 15,
        confirm: () async => true,
        viewerRefresh: every,
        now: timed ? () => now : null,
      );
      addTearDown(p.dispose);
      await p.ensureViewers();
      expect(
        (await p.issue('ar-1', const <String, String>{})).level,
        UiLevel.ok,
      );
      expect(p.claimed.value, isNull);
      return p;
    }

    Future<OperatorPairing> claimed({bool timed = false}) async {
      final OperatorPairing p = await issued(timed: timed);
      net.claim('ACTIVE', issuedAt.add(const Duration(minutes: 1)));
      await _until(() => p.ticket.value == null);
      await p.viewersSettled();
      return p;
    }

    setUp(() => now = DateTime.utc(2026, 12, 8, 0, 2));

    test(
      '🔴 티켓을 쓴 ACTIVE 행 = 그 기기 · 티켓의 원래 만료 · 결과가 티켓 버림보다 먼저 선다(사이에 빈 카드 0)',
      () async {
        final OperatorPairing p = await issued();
        final List<PairingClaim?> atDrop = <PairingClaim?>[];
        p.ticket.addListener(() => atDrop.add(p.claimed.value));
        net.claim('ACTIVE', issuedAt.add(const Duration(minutes: 1)));
        await _until(() => p.ticket.value == null);
        expect(p.claimed.value, (deviceId: 'vw-new', untilUtc: expAt));
        expect(atDrop, <PairingClaim?>[(deviceId: 'vw-new', untilUtc: expAt)]);
      },
    );

    test('🔴 연결 뒤 곧 끊긴 행(REVOKED)만 = 티켓은 버리되 결과 0(연결됐다고 말하지 않는다)', () async {
      final OperatorPairing p = await issued();
      // 잠깐이라도 냈다 거두면 S06 이 «연결됐습니다» 를 한 번 보인다 — 나간 값을 모두 본다.
      final List<PairingClaim?> told = <PairingClaim?>[];
      p.claimed.addListener(() => told.add(p.claimed.value));
      net.claim('REVOKED', issuedAt.add(const Duration(minutes: 1)));
      await _until(() => p.ticket.value == null);
      await p.viewersSettled();
      expect(p.ticket.value, isNull);
      expect(p.claimed.value, isNull);
      expect(told, isEmpty);
    });

    test('🔴 같은 티켓 뒤 끊긴 행과 ACTIVE 행이 함께 = ACTIVE 기기로 말한다(목록 차례 무관)', () async {
      final OperatorPairing p = await issued();
      net.rows = <Map<String, Object?>>[
        <String, Object?>{
          'device_id': 'vw-mid',
          'label': '잠깐 연결',
          'status': 'REVOKED',
          'paired_at': '2026-12-08T00:00:30.000Z',
          'last_seen_at': null,
        },
        ...net.rows,
      ];
      net.claim('ACTIVE', issuedAt.add(const Duration(minutes: 1)));
      await _until(() => p.ticket.value == null);
      expect(p.claimed.value, (deviceId: 'vw-new', untilUtc: expAt));
    });

    test('티켓이 만료로 끝남(클레임 0) = 결과 0', () async {
      final OperatorPairing p = await issued(timed: true);
      expect(p.liveAt(expAt), isNull);
      await p.viewersSettled();
      expect(p.ticket.value, isNull);
      expect(p.claimed.value, isNull);
    });

    test('🔴 그 기기를 끊으면(다음 성공한 읽기에 ACTIVE 아님) 결과를 걷는다 · 읽기 실패 = 그대로', () async {
      final OperatorPairing p = await claimed();
      expect(p.claimed.value, isNotNull);
      net.fail = () => http.Response('', 502);
      await p.revoke('ar-2', const <String, String>{
        kPairingRevokeDeviceArg: 'vw-new',
      });
      await _until(() => p.viewers.value!.failure != null);
      expect(p.claimed.value, isNotNull);
      net.fail = null;
      await _until(() => p.claimed.value == null);
      expect(p.claimed.value, isNull);
      expect(p.viewers.value!.failure, isNull);
    });

    test('🔴 새 발급 = 앞 결과를 걷는다 · clear() 도', () async {
      final OperatorPairing p = await claimed();
      expect(p.claimed.value, isNotNull);
      net.issueExpires = '2026-12-08T00:30:00.000Z';
      await p.issue('ar-2', const <String, String>{});
      expect(p.ticket.value, isNotNull);
      expect(p.claimed.value, isNull);
      net.rows = _server();
      final OperatorPairing q = await claimed();
      expect(q.claimed.value, isNotNull);
      q.clear();
      expect(q.claimed.value, isNull);
    });

    test('🔴 원래 만료 순간에 스스로 걷는다 · 만료 앞 = 그대로', () async {
      now = expAt.subtract(const Duration(milliseconds: 400));
      final OperatorPairing p = await claimed(timed: true);
      expect(p.claimed.value, isNotNull);
      now = expAt;
      await _until(() => p.claimed.value == null);
      expect(p.claimed.value, isNull);
    });

    test('만료 타이머가 깼는데 시계가 아직 앞 = 그대로 두고 다시 기다린다', () async {
      now = expAt.subtract(const Duration(milliseconds: 300));
      final OperatorPairing p = await claimed(timed: true);
      await Future<void>.delayed(const Duration(milliseconds: 600));
      expect(p.claimed.value, isNotNull);
      now = expAt;
      await _until(() => p.claimed.value == null);
      expect(p.claimed.value, isNull);
    });
  });

  test('🔴 ⑭ S06 스트림(R368) — QR → 연결 결과 머리 = 표본 device_access_claimed → 걷힘 = 보통 머리 · QR 과 결과 사이에 보통 머리 0', () async {
    net.issueExpires = '2026-12-08T00:15:00.000Z';
    final ProviderContainer c = containerOf(await ready(runtime(every: 1)));
    final OperatorPairing p = c.read(operatorPairingProvider)!;
    final OperatorOpsStatusRepository ops = c.read(operatorOpsStatusProvider);
    final List<String> heads = <String>[];
    final StreamSubscription<String> sub = ops
        .watchDeviceAccess()
        .map((DeviceAccessVm vm) => vm.pairing!.headline)
        .distinct()
        .listen(heads.add);
    addTearDown(sub.cancel);
    await _until(() => heads.isNotEmpty);
    await p.issue('ar-1', const <String, String>{});
    await _until(() => heads.length >= 2);
    net.claim('ACTIVE', DateTime.utc(2026, 12, 8, 0, 0, 30));
    await _until(() => heads.length >= 3);
    final Map<String, Object?> env = jsonDecode(
      File(
        '../../packages/domain_contracts/fixtures/m9/device_access_claimed.json',
      ).readAsStringSync(),
    ) as Map<String, Object?>;
    final Map<String, Object?> row =
        (env['rows']! as List<Object?>).single! as Map<String, Object?>;
    expect(
      jsonDecode(jsonEncode((await ops.deviceAccess()).pairing!.toJson())),
      row['pairing'],
    );
    p.clear();
    await _until(() => heads.length >= 4);
    expect(heads, <String>[
      PairingTicketCardTexts.headlineIssue,
      PairingTicketCardTexts.headlineShowing,
      PairingTicketCardTexts.headlineClaimed,
      PairingTicketCardTexts.headlineIssue,
    ]);
  });

  group('⑮ 다시 듣기 = 다시 읽기(R376)', () {
    /// S06 을 새로 듣는다(값 목록 · 구독).
    (List<DeviceAccessVm>, StreamSubscription<DeviceAccessVm>) listen(
      OperatorOpsStatusRepository ops,
    ) {
      final List<DeviceAccessVm> got = <DeviceAccessVm>[];
      final StreamSubscription<DeviceAccessVm> s = ops
          .watchDeviceAccess()
          .listen(got.add);
      addTearDown(s.cancel);
      return (got, s);
    }

    test(
      '🔴 실패 뒤 다시 들으면 목록을 한 번 다시 읽는다 · 첫 값 = 그 읽기가 끝난 뒤 · 성공 = 칸 사라짐',
      () async {
        net.fail = () => http.Response('', 503);
        final ProviderContainer c = containerOf(await ready(runtime()));
        final OperatorOpsStatusRepository ops = c.read(
          operatorOpsStatusProvider,
        );
        final (List<DeviceAccessVm> a, StreamSubscription<DeviceAccessVm> s) =
            listen(ops);
        await _until(() => a.isNotEmpty && a.last.listNotice != null);
        expect(net.reads, hasLength(1));
        await s.cancel();
        net.fail = null;
        final Completer<void> gate = net.gate = Completer<void>();
        final (List<DeviceAccessVm> b, _) = listen(ops);
        await _until(() => net.reads.length >= 2);
        await Future<void>.delayed(const Duration(milliseconds: 60));
        // 읽는 동안 = 값 0(화면은 앞 값을 쥐고 버튼을 막는다).
        expect(b, isEmpty);
        net.gate = null;
        gate.complete();
        await _until(() => b.isNotEmpty);
        expect(b.first.listNotice, isNull);
        expect(b.first.devices, hasLength(3));
        expect(net.reads, hasLength(2));
      },
    );

    test('🔴 다시 읽어도 같은 실패 = 첫 값은 온다(버튼이 풀린다) · 읽기 한 번만', () async {
      net.fail = () => http.Response('', 503);
      final ProviderContainer c = containerOf(await ready(runtime()));
      final OperatorOpsStatusRepository ops = c.read(operatorOpsStatusProvider);
      final DeviceAccessVm was = await loaded(c);
      final (List<DeviceAccessVm> b, _) = listen(ops);
      await _until(() => b.isNotEmpty);
      expect(b.first.listNotice, was.listNotice);
      expect(net.reads, hasLength(2));
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(net.reads, hasLength(2));
    });

    test(
      '🔴 실패 중에 장부가 바뀌면 값은 새로 오되 목록은 다시 읽지 않는다(다시 읽기 = 들을 때 한 번뿐)',
      () async {
        net.fail = () => http.Response('', 503);
        final ProviderContainer c = containerOf(await ready(runtime()));
        final OperatorOpsStatusRepository ops = c.read(
          operatorOpsStatusProvider,
        );
        await loaded(c);
        final (List<DeviceAccessVm> b, _) = listen(ops);
        await _until(() => b.isNotEmpty);
        expect(net.reads, hasLength(2));
        // 장부 계기 두 번(1분씩 뒤) — 기준 시각이 새로 온 것으로 «값이 다시 왔다»를 본다.
        for (final int minute in <int>[1, 2]) {
          clock.now = clock.now.add(const Duration(minutes: 1));
          files.sim.execute(
            'UPDATE sync_state SET operator_epoch = 7 + $minute',
          );
          await _until(
            () => b.last.asOf.label == '기기 기준 2026-12-08 09:0$minute',
          );
        }
        await Future<void>.delayed(const Duration(milliseconds: 60));
        expect(b.last.listNotice, isNotNull);
        expect(net.reads, hasLength(2));
      },
    );

    test('🔴 성공 뒤 다시 들어도 읽기 0(쉼 없는 읽기 0 그대로)', () async {
      final ProviderContainer c = containerOf(await ready(runtime()));
      final OperatorOpsStatusRepository ops = c.read(operatorOpsStatusProvider);
      await loaded(c);
      for (int i = 0; i < 3; i++) {
        final (List<DeviceAccessVm> b, StreamSubscription<DeviceAccessVm> s) =
            listen(ops);
        await _until(() => b.isNotEmpty);
        await s.cancel();
      }
      expect(net.reads, hasLength(1));
    });

    test('처리기 단위 — 본 적 없음 · 성공 · 끝난 뒤 = 읽기 0 · 읽는 중 = 그 읽기를 같이 기다린다', () async {
      OperatorPairing unit() => OperatorPairing(
        rpc: net.rpcOf(_Wall()),
        deviceId: () => _devId,
        epoch: () => 7,
        ticketTtlMinutes: 15,
        confirm: () async => true,
      );
      final OperatorPairing p = unit();
      await p.retryViewers();
      expect(net.reads, isEmpty);
      net.fail = () => http.Response('', 503);
      await p.ensureViewers();
      expect(net.reads, hasLength(1));
      // 겹친 두 번 = 읽기 하나.
      final Completer<void> gate = net.gate = Completer<void>();
      net.fail = null;
      int done = 0;
      final Future<void> one = p.retryViewers().then((_) => done++);
      final Future<void> two = p.retryViewers().then((_) => done++);
      await _until(() => net.reads.length >= 2);
      expect(done, 0);
      gate.complete();
      net.gate = null;
      await Future.wait(<Future<void>>[one, two]);
      expect(net.reads, hasLength(2));
      expect(p.viewers.value!.failure, isNull);
      await p.retryViewers();
      expect(net.reads, hasLength(2));
      p.dispose();
      final OperatorPairing gone = unit();
      net.fail = () => http.Response('', 503);
      await gone.ensureViewers();
      gone.dispose();
      final int n = net.reads.length;
      await gone.retryViewers();
      expect(net.reads, hasLength(n));
    });
  });

  group('⑯ 위젯 — S06 읽기 실패 칸(R376)', () {
    testWidgets('🔴 실패 칸 + 「다시 시도」 → 읽는 동안 버튼 막힘 → 성공 = 칸 사라지고 행이 온다', (
      WidgetTester tester,
    ) async {
      net.fail = () => http.Response('', 503);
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
      tester.view.physicalSize = const Size(390, 1600);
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
      await _settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('조회 기기 목록을 읽지 못했습니다. $_network'), findsOneWidget);
      expect(find.byKey(const Key('m9s06-empty')), findsNothing);
      expect(find.text('태블릿'), findsNothing);
      final Finder retry = find.byKey(const Key('m9s06-list-retry'));
      expect(tester.widget<OutlinedButton>(retry).onPressed, isNotNull);
      net.fail = null;
      final Completer<void> gate = net.gate = Completer<void>();
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await _settle(tester);
      // 읽는 동안: 앞 값 그대로 · 버튼 막힘.
      expect(net.reads, hasLength(2));
      expect(find.byKey(const Key('m9s06-loading')), findsNothing);
      expect(tester.widget<OutlinedButton>(retry).onPressed, isNull);
      net.gate = null;
      gate.complete();
      await _settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('m9s06-list-notice')), findsNothing);
      expect(find.text('태블릿'), findsOneWidget);
      expect(net.reads, hasLength(2));
      expect(net.rpc, isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
      c.dispose();
    });
  });

  group('⑫ 위젯 — S06 QR 카드가 클레임 뒤 닫힌다(R365)', () {
    testWidgets(
      '🔴 「QR 만들기」 → QR → 뷰어 클레임 → 다음 주기 읽기에서 QR 닫힘 · 「QR 만들기」 다시 · 새 행 «연결됨»',
      (WidgetTester tester) async {
        net.issueExpires = '2026-12-08T00:15:00.000Z';
        final OperatorRuntime rt = runtime(every: 1);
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
        tester.view.physicalSize = const Size(390, 1600);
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
        await _settle(tester);
        final Finder issue = find.byKey(const Key('m9s06-issue'));
        expect(issue, findsOneWidget);
        await tester.ensureVisible(issue);
        await tester.tap(issue);
        await _settle(tester);
        expect(find.byKey(const Key('pairing-qr-code')), findsOneWidget);
        expect(find.byKey(const Key('m9s06-issue')), findsNothing);
        expect(find.text('새 태블릿'), findsNothing);
        net.claim('ACTIVE', DateTime.utc(2026, 12, 8, 0, 0, 30));
        for (
          int i = 0;
          i < 40 &&
              find.byKey(const Key('pairing-qr-code')).evaluate().isNotEmpty;
          i++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 100)),
          );
          await tester.pump(const Duration(milliseconds: 100));
        }
        await _settle(tester);
        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('pairing-qr-code')), findsNothing);
        expect(find.byKey(const Key('m9s06-issue')), findsOneWidget);
        // 🆕 R368(438 ⓑ) — 카드 머리 = 연결 결과 한 줄.
        expect(
          find.text(PairingTicketCardTexts.headlineClaimed),
          findsOneWidget,
        );
        expect(find.text(PairingTicketCardTexts.headlineIssue), findsNothing);
        expect(find.text('새 태블릿'), findsOneWidget);
        expect(find.text('연결됨'), findsNWidgets(2));
        expect(net.rpc, hasLength(1));
        await tester.pumpWidget(const SizedBox.shrink());
        c.dispose();
      },
    );
  });
}

/// 가짜 HTTP · SQLite 는 실제 이벤트 루프 몫 — 실제 시간을 조금씩 주고 다시 그린다.
Future<void> _settle(WidgetTester tester) async {
  for (int i = 0; i < 8; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pump();
  }
}
