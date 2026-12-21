// 🆕 미결 423(설계 13 §8 R363) — S06 조회 전용 기기 목록 읽기(`SupabaseDeviceLedger.viewers` · `SupabasePairingRpc.viewers`) ·
// 실 Supabase 호출 0(MockClient).
//
// 🔵 잡는 것: ① 읽기 = GET 하나(`app_device` · select 열 · `role=eq.viewer` · 차례 · apikey · Bearer · 쓰기 0) → 행(상태 넷 다 ·
//    한글 라벨 UTF-8 · 접속 시각 없음 = null) · 빈 배열 = 0대 ② 연결 칸 없음 = config · 로그인 전 = notSignedIn(망 0) ③ 401 = 토큰을
//    새로 받아 한 번 더 · 또 401 = unauthorized ④ 5xx = server · 그 밖 HTTP · 꼴 = badResponse(한 행이라도 — 반쪽 목록 0) · 망 = network ·
//    새로고침 망 실패 = tokenRefresh ⑤ 페어링 포트 `viewers` = 같은 읽기(같은 로그인 · 쓰기 RPC 0) ⑥ 토큰 · 키 · 라벨은 `toString` 에 없다.
// 🔴 시험 값은 이어 붙여 만든다.

import 'dart:convert';
import 'dart:io';

import 'package:core_engine/testing.dart';
import 'package:data_sync/data_sync.dart';
import 'package:domain_contracts/domain_contracts.dart' show Clock;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

final String _ref = 'v' * 12 + '3' * 8;
final String _url = 'https://$_ref.supabase.co';
final String _pub = 'sb_${'publishable'}_${'V' * 12}${'6' * 10}';
const String _uid = '22222222-3333-4444-8555-666666666666';
String _access(int n) => 'acc-${'B' * 10}-$n';
String _refresh(int n) => 'ref-${'S' * 10}-$n';

class _Clock implements Clock {
  @override
  DateTime nowUtc() => DateTime.utc(2026, 12, 12, 5);
}

final List<Map<String, Object?>> _viewers = <Map<String, Object?>>[
  <String, Object?>{
    'device_id': 'vw-new',
    'label': '거실 태블릿',
    'status': 'ACTIVE',
    'paired_at': '2026-12-12T04:55:00.5+00:00',
    'last_seen_at': null,
  },
  <String, Object?>{
    'device_id': 'vw-old',
    'label': '예전 아이폰',
    'status': 'REVOKED',
    'paired_at': '2026-11-01T01:00:00Z',
    'last_seen_at': '2026-11-20T03:04:05+00:00',
  },
  <String, Object?>{
    'device_id': 'vw-pending',
    'label': '',
    'status': 'PENDING',
    'paired_at': '2026-10-01T00:00:00+09:00',
    'last_seen_at': null,
  },
];

http.Response _json(Object body) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), 200);

class _Rig {
  _Rig({Map<String, String>? vault})
    : vault = MemorySecretVault(
        vault ??
            <String, String>{
              'supabase.project_url': _url,
              'supabase.publishable_key': _pub,
              'supabase.refresh_token': _refresh(0),
            },
      );

  final MemorySecretVault vault;
  final List<http.Request> calls = <http.Request>[];
  int tokenN = 0;

  /// 토큰 응답(i = 몇 번째 · 없음 = 늘 새 토큰).
  http.Response Function(int i)? token;

  /// 기기 표 응답.
  http.Response Function(int i) devices = (_) => _json(_viewers);

  int _n(String path) =>
      calls.where((http.Request q) => q.url.path == path).length - 1;

  late final http.Client net = MockClient((http.Request r) async {
    calls.add(r);
    if (r.url.path.startsWith('/auth/')) {
      final http.Response Function(int)? t = token;
      if (t != null) return t(tokenN++);
      tokenN++;
      return http.Response(
        jsonEncode(<String, Object?>{
          'access_token': _access(tokenN),
          'expires_in': 3600,
          'refresh_token': _refresh(tokenN),
          'user': <String, Object?>{'id': _uid},
        }),
        200,
      );
    }
    if (r.url.path == '/rest/v1/app_device') {
      return devices(_n(r.url.path));
    }
    return http.Response('', 404);
  });

  late final SupabaseAuth auth = SupabaseAuth(net, vault, clock: _Clock());
  late final SupabaseDeviceLedger reader = SupabaseDeviceLedger(
    net,
    vault,
    auth,
  );
  late final SupabasePairingRpc rpc = SupabasePairingRpc(net, vault, auth);

  List<http.Request> get rest =>
      calls.where((http.Request r) => r.url.path.startsWith('/rest/')).toList();
}

void main() {
  test(
    '🔴 읽기 = GET 하나(열 · role 거르기 · 차례 · 머리 · 쓰기 0) → 행 · 상태 넷 그대로',
    () async {
      final _Rig rig = _Rig();
      final ViewerDevicesRead r = await rig.reader.viewers();
      expect(r.ok, isTrue);
      expect(r.failure, isNull);
      final List<ViewerDevice> d = r.devices!;
      expect(d.map((ViewerDevice v) => v.deviceId), <String>[
        'vw-new',
        'vw-old',
        'vw-pending',
      ]);
      expect(d.map((ViewerDevice v) => v.status), <String>[
        'ACTIVE',
        'REVOKED',
        'PENDING',
      ]);
      expect(d[0].label, '거실 태블릿');
      expect(d[0].pairedAtUtc, DateTime.utc(2026, 12, 12, 4, 55, 0, 500));
      expect(d[0].lastSeenAtUtc, isNull);
      expect(d[1].lastSeenAtUtc, DateTime.utc(2026, 11, 20, 3, 4, 5));
      expect(d[2].label, '');
      expect(d[2].pairedAtUtc, DateTime.utc(2026, 9, 30, 15));
      expect(() => d.add(d.first), throwsUnsupportedError);
      expect(rig.rest, hasLength(1));
      final http.Request q = rig.rest.single;
      expect(q.method, 'GET');
      expect(q.url.host, '$_ref.supabase.co');
      expect(q.url.path, '/rest/v1/app_device');
      expect(q.url.queryParameters, <String, String>{
        'select': kViewerDeviceColumns,
        'role': 'eq.viewer',
        'order': 'paired_at.desc,device_id.asc',
      });
      expect(
        kViewerDeviceColumns,
        'device_id,label,status,paired_at,last_seen_at',
      );
      expect(q.headers['apikey'], _pub);
      expect(q.headers['authorization'], 'Bearer ${_access(1)}');
      // 🔴 토큰 · 키 · 주소 · 라벨은 결과 글자에 없다.
      for (final String secret in <String>[_access(1), _pub, _ref, '거실']) {
        expect(r.toString(), isNot(contains(secret)));
        expect(d.first.toString(), isNot(contains(secret)));
      }
      expect(r.toString(), 'ViewerDevicesRead(조회 기기 3)');
    },
  );

  test('빈 배열 = 0대(함수 배포 전 — 늘 이 꼴)', () async {
    final _Rig rig = _Rig()..devices = (_) => http.Response('[]', 200);
    final ViewerDevicesRead r = await rig.reader.viewers();
    expect(r.ok, isTrue);
    expect(r.devices, isEmpty);
  });

  test('🔴 연결 칸 없음 = config · 로그인 전 = notSignedIn — 망 0', () async {
    final _Rig none = _Rig(vault: <String, String>{});
    final ViewerDevicesRead a = await none.reader.viewers();
    expect(a.failure, DeviceLedgerFailure.config);
    expect(a.devices, isNull);
    expect(none.calls, isEmpty);
    final _Rig out = _Rig(
      vault: <String, String>{
        'supabase.project_url': _url,
        'supabase.publishable_key': _pub,
      },
    );
    final ViewerDevicesRead b = await out.reader.viewers();
    expect(b.failure, DeviceLedgerFailure.notSignedIn);
    expect(out.calls, isEmpty);
  });

  test('🔴 401 = 토큰 새로 받아 한 번 더 · 또 403 = unauthorized(상태 그대로)', () async {
    final _Rig once = _Rig()
      ..devices = (int i) => i == 0 ? http.Response('', 401) : _json(_viewers);
    final ViewerDevicesRead ok = await once.reader.viewers();
    expect(ok.ok, isTrue);
    expect(
      once.rest.map((http.Request q) => q.headers['authorization']).toList(),
      <String>['Bearer ${_access(1)}', 'Bearer ${_access(2)}'],
    );
    final _Rig twice = _Rig()..devices = (_) => http.Response('', 403);
    final ViewerDevicesRead no = await twice.reader.viewers();
    expect(no.failure, DeviceLedgerFailure.unauthorized);
    expect(no.statusCode, 403);
    expect(no.toString(), 'ViewerDevicesRead(unauthorized · HTTP 403)');
  });

  test('5xx = server · 그 밖 HTTP = badResponse · 망 = network · 새로고침 망 실패 = tokenRefresh', () async {
    final ViewerDevicesRead s =
        await (_Rig()..devices = (_) => http.Response('', 502)).reader
            .viewers();
    expect(s.failure, DeviceLedgerFailure.server);
    expect(s.statusCode, 502);
    expect(
      (await (_Rig()..devices = (_) => http.Response('', 404)).reader.viewers())
          .failure,
      DeviceLedgerFailure.badResponse,
    );
    final _Rig down = _Rig()
      ..devices = (_) => throw const SocketException('down');
    expect((await down.reader.viewers()).failure, DeviceLedgerFailure.network);
    final _Rig net = _Rig()..token = (_) => throw const SocketException('down');
    expect(
      (await net.reader.viewers()).failure,
      DeviceLedgerFailure.tokenRefresh,
    );
    expect(net.rest, isEmpty);
  });

  test('🔴 꼴 아님 = 한 행이라도 badResponse(반쪽 목록 0)', () async {
    Future<DeviceLedgerFailure?> rows(Object body) async =>
        (await (_Rig()..devices = (_) => _json(body)).reader.viewers()).failure;
    Map<String, Object?> v(String k, Object? x) => <String, Object?>{
      ..._viewers.first,
      k: x,
    };
    Map<String, Object?> without(String k) =>
        <String, Object?>{..._viewers.first}..remove(k);
    const DeviceLedgerFailure bad = DeviceLedgerFailure.badResponse;
    expect(await rows(<Object?>[_viewers.first, v('status', 'LOST')]), bad);
    expect(await rows(<Object?>[v('device_id', '')]), bad);
    expect(await rows(<Object?>[v('device_id', 7)]), bad);
    expect(await rows(<Object?>[v('label', null)]), bad);
    expect(await rows(<Object?>[v('paired_at', null)]), bad);
    expect(await rows(<Object?>[without('paired_at')]), bad);
    expect(await rows(<Object?>[v('paired_at', '2026-12-12T04:55:00')]), bad);
    expect(await rows(<Object?>[v('last_seen_at', 'yesterday')]), bad);
    expect(await rows(<Object?>['row']), bad);
    expect(await rows(_viewers.first), bad);
    expect(
      (await (_Rig()..devices = (_) => http.Response('not json', 200)).reader
              .viewers())
          .failure,
      bad,
    );
  });

  test('🔴 페어링 포트 viewers = 같은 읽기(같은 로그인 · 쓰기 RPC 0)', () async {
    final _Rig rig = _Rig();
    final PairingRpc port = rig.rpc;
    final ViewerDevicesRead r = await port.viewers();
    expect(r.ok, isTrue);
    expect(r.devices!.map((ViewerDevice v) => v.deviceId).first, 'vw-new');
    expect(rig.rest, hasLength(1));
    expect(rig.rest.single.method, 'GET');
    expect(rig.rest.single.url.path, '/rest/v1/app_device');
    expect(
      rig.calls.where((http.Request q) => q.url.path.contains('/rpc/')),
      isEmpty,
    );
    // 실패 꼴도 그대로 건넨다.
    final _Rig down = _Rig()..devices = (_) => http.Response('', 500);
    expect((await down.rpc.viewers()).failure, DeviceLedgerFailure.server);
  });

  test('ViewerDevice 같음 = 칸 다섯 모두', () {
    final ViewerDevice a = ViewerDevice(
      deviceId: 'x',
      label: 'l',
      status: 'ACTIVE',
      pairedAtUtc: DateTime.utc(2026),
    );
    final ViewerDevice same = ViewerDevice(
      deviceId: 'x',
      label: 'l',
      status: 'ACTIVE',
      pairedAtUtc: DateTime.utc(2026),
    );
    expect(a, same);
    expect(a.hashCode, same.hashCode);
    for (final ViewerDevice b in <ViewerDevice>[
      ViewerDevice(
        deviceId: 'y',
        label: 'l',
        status: 'ACTIVE',
        pairedAtUtc: DateTime.utc(2026),
      ),
      ViewerDevice(
        deviceId: 'x',
        label: 'm',
        status: 'ACTIVE',
        pairedAtUtc: DateTime.utc(2026),
      ),
      ViewerDevice(
        deviceId: 'x',
        label: 'l',
        status: 'REVOKED',
        pairedAtUtc: DateTime.utc(2026),
      ),
      ViewerDevice(
        deviceId: 'x',
        label: 'l',
        status: 'ACTIVE',
        pairedAtUtc: DateTime.utc(2027),
      ),
      ViewerDevice(
        deviceId: 'x',
        label: 'l',
        status: 'ACTIVE',
        pairedAtUtc: DateTime.utc(2026),
        lastSeenAtUtc: DateTime.utc(2026, 2),
      ),
    ]) {
      expect(a == b, isFalse);
    }
  });
}
