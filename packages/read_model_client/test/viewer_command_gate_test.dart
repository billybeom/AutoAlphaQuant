// 🆕 R354(설계 13 §8 R354 · 01 §8 미결 400 ⓐ · 계약 v1.51 K485 · K486) — 뷰어 명령 열기 판정 시험:
// 순수 판정 표(다섯 까닭 + 열림 + 꼴 아님) · 실패 → 까닭 · 계약 글자 차례 · 원천 구독(가짜 PostgREST · 가짜 세션 · 실 프로젝트 0).

import 'dart:async';
import 'dart:io';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:http/http.dart' as http;
import 'package:read_model_client/read_model_client.dart';
import 'package:test/test.dart';

import 'support/fake_postgrest.dart';
import 'support/poll_clock.dart';

const ViewerCommandClosed _notPushed = ViewerCommandClosed(
  ViewerCommandClosedReason.runModeNotPushed,
);
const ViewerCommandClosed _stale = ViewerCommandClosed(
  ViewerCommandClosedReason.runModeStale,
);
const ViewerCommandClosed _other = ViewerCommandClosed(
  ViewerCommandClosedReason.otherRunMode,
);
const ViewerCommandClosed _unreachable = ViewerCommandClosed(
  ViewerCommandClosedReason.runModeUnreachable,
);
const ViewerCommandClosed _serverNotReady = ViewerCommandClosed(
  ViewerCommandClosedReason.serverNotReady,
);

ReadModelRow _mode(Object? wire, Object? epoch) => <String, Object?>{
  'run_mode': wire,
  'lease_epoch': epoch,
};

ReadModelRow _lease(Object? epoch) => <String, Object?>{'epoch': epoch};

ViewerCommandGate _of(
  RunMode screen,
  List<ReadModelRow> mode,
  List<ReadModelRow> lease,
) => viewerCommandGateOf(screen, runModeRows: mode, leaseRows: lease);

/// 배치 D 원문.
final String _batchD = File('../domain_contracts/ddl/batch_d_supabase.sql')
    .readAsStringSync();

/// `create table if not exists <t> (` … `);` 의 열 이름.
Set<String> _tableColumns(String table) {
  final RegExpMatch m = RegExp(
    'create table if not exists $table \\((.*?)\\n\\);',
    dotAll: true,
  ).firstMatch(_batchD)!;
  return <String>{
    for (final String line in m.group(1)!.split('\n'))
      if (RegExp(r'^  ([a-z_]+)\s').firstMatch(line) case final RegExpMatch c
          when c.group(1) != 'unique' && c.group(1) != 'check')
        c.group(1)!,
  };
}

/// 조건이 설 때까지(주기는 손으로 울린다 — 헛돌면 시험이 시간 초과로 빨개진다).
Future<void> _until(bool Function() ok) async {
  while (!ok()) {
    await Future<void>.delayed(const Duration(milliseconds: 1));
  }
}

void main() {
  group('순수 판정(K485)', () {
    test('«안다» = 행 있음 ∧ 세대 같음 ∧ 화면 모드 = 그 실행 모드 — 모드 셋 다', () {
      for (final RunMode m in RunMode.values) {
        expect(
          _of(m, <ReadModelRow>[_mode(m.wire, 7)], <ReadModelRow>[_lease(7)]),
          ViewerCommandOpen(m),
          reason: m.wire,
        );
      }
    });

    test('행 없음 = 아직 올리지 않음(리스가 있든 없든 · 리스 꼴 불문)', () {
      for (final List<ReadModelRow> lease in <List<ReadModelRow>>[
        <ReadModelRow>[],
        <ReadModelRow>[_lease(7)],
        <ReadModelRow>[_lease('x'), _lease(8)],
      ]) {
        expect(_of(RunMode.live, <ReadModelRow>[], lease), _notPushed);
      }
    });

    test('세대 다름 = 옛 값(앞 · 뒤 둘 다) · 리스 행 없음 = 세대 다름', () {
      for (final List<ReadModelRow> lease in <List<ReadModelRow>>[
        <ReadModelRow>[_lease(8)],
        <ReadModelRow>[_lease(6)],
        <ReadModelRow>[],
      ]) {
        expect(
          _of(RunMode.live, <ReadModelRow>[_mode('LIVE', 7)], lease),
          _stale,
          reason: '$lease',
        );
      }
    });

    test('세대 다름이 다른 모드보다 앞(옛 운영 폰의 모드로 «다른 모드»라 하지 않는다)', () {
      expect(
        _of(
          RunMode.live,
          <ReadModelRow>[_mode('SIM_BROKER', 7)],
          <ReadModelRow>[_lease(8)],
        ),
        _stale,
      );
    });

    test('세대 같음 · 화면 모드 ≠ 실행 모드 = 다른 모드(짝 여섯 다)', () {
      for (final RunMode screen in RunMode.values) {
        for (final RunMode running in RunMode.values) {
          if (screen == running) continue;
          expect(
            _of(
              screen,
              <ReadModelRow>[_mode(running.wire, 3)],
              <ReadModelRow>[_lease(3)],
            ),
            _other,
            reason: '${screen.wire} ← ${running.wire}',
          );
        }
      }
    });

    test('꼴 아님 = 못 읽음(지어내지 않는다)', () {
      final Map<String, (List<ReadModelRow>, List<ReadModelRow>)>
      cases = <String, (List<ReadModelRow>, List<ReadModelRow>)>{
        '행 둘': (
          <ReadModelRow>[_mode('LIVE', 7), _mode('LIVE', 7)],
          <ReadModelRow>[_lease(7)],
        ),
        '리스 둘': (
          <ReadModelRow>[_mode('LIVE', 7)],
          <ReadModelRow>[_lease(7), _lease(7)],
        ),
        '모르는 모드': (
          <ReadModelRow>[_mode('PAPER', 7)],
          <ReadModelRow>[_lease(7)],
        ),
        '소문자 모드': (<ReadModelRow>[_mode('live', 7)], <ReadModelRow>[_lease(7)]),
        '모드 null': (<ReadModelRow>[_mode(null, 7)], <ReadModelRow>[_lease(7)]),
        '행 세대 글자': (
          <ReadModelRow>[_mode('LIVE', '7')],
          <ReadModelRow>[_lease(7)],
        ),
        '행 세대 실수': (
          <ReadModelRow>[_mode('LIVE', 7.5)],
          <ReadModelRow>[_lease(7)],
        ),
        '행 세대 null': (
          <ReadModelRow>[_mode('LIVE', null)],
          <ReadModelRow>[_lease(7)],
        ),
        '리스 세대 글자': (
          <ReadModelRow>[_mode('LIVE', 7)],
          <ReadModelRow>[_lease('7')],
        ),
        '리스 세대 null': (
          <ReadModelRow>[_mode('LIVE', 7)],
          <ReadModelRow>[_lease(null)],
        ),
        '리스 세대 칸 없음': (
          <ReadModelRow>[_mode('LIVE', 7)],
          <ReadModelRow>[<String, Object?>{}],
        ),
        '행 칸 없음': (
          <ReadModelRow>[<String, Object?>{}],
          <ReadModelRow>[_lease(7)],
        ),
      };
      for (final MapEntry<String, (List<ReadModelRow>, List<ReadModelRow>)> e
          in cases.entries) {
        expect(
          _of(RunMode.live, e.value.$1, e.value.$2),
          _unreachable,
          reason: e.key,
        );
      }
    });

    test('모르는 칸 = 무시(판정 칸만 본다)', () {
      expect(
        _of(
          RunMode.simBroker,
          <ReadModelRow>[
            <String, Object?>{
              ..._mode('SIM_BROKER', 2),
              'id': 1,
              'updated_at': '2026-12-11T00:00:00Z',
            },
          ],
          <ReadModelRow>[
            <String, Object?>{..._lease(2), 'device_id': 'd'},
          ],
        ),
        const ViewerCommandOpen(RunMode.simBroker),
      );
    });
  });

  group('읽지 못한 까닭 → 닫힘', () {
    test('질의 오류 schema = 서버 칸 없음 · 그 밖 갈래 = 못 읽음', () {
      for (final ReadModelSourceFailureKind k
          in ReadModelSourceFailureKind.values) {
        expect(
          viewerCommandClosedOf(ReadModelSourceFailure(k, statusCode: 404)),
          k == ReadModelSourceFailureKind.schema
              ? _serverNotReady
              : _unreachable,
          reason: k.name,
        );
      }
    });

    test('모르는 오류 형 = 못 읽음', () {
      for (final Object e in <Object>[
        StateError('x'),
        const FormatException('x'),
        'schema',
        const ReadModelRowMissing('rm_config_view', <String, Object?>{
          'mode': 'LIVE',
        }),
      ]) {
        expect(viewerCommandClosedOf(e), _unreachable, reason: '$e');
      }
    });
  });

  group('계약 글자(K486)', () {
    test('까닭 다섯 = 계약 다섯 · 차례 그대로', () {
      expect(<ViewerGateNotice>[
        for (final ViewerCommandClosedReason r
            in ViewerCommandClosedReason.values)
          r.notice,
      ], ViewerCommandGateText.all);
      for (final ViewerCommandClosedReason r
          in ViewerCommandClosedReason.values) {
        expect(ViewerCommandClosed(r).notice, same(r.notice));
      }
    });

    test('같음 · 해시 · 글자(값 비교 — 같은 판정은 다시 내지 않는다)', () {
      expect(
        const ViewerCommandOpen(RunMode.live),
        ViewerCommandOpen(RunMode.values.byName('live')),
      );
      expect(
        const ViewerCommandOpen(RunMode.live).hashCode,
        ViewerCommandOpen(RunMode.values.byName('live')).hashCode,
      );
      expect(
        const ViewerCommandOpen(RunMode.live),
        isNot(const ViewerCommandOpen(RunMode.simBroker)),
      );
      expect(_stale, ViewerCommandClosed(ViewerCommandClosedReason.values[1]));
      expect(
        _stale.hashCode,
        ViewerCommandClosed(ViewerCommandClosedReason.values[1]).hashCode,
      );
      expect(_stale, isNot(_other));
      expect(_stale, isNot(const ViewerCommandOpen(RunMode.live)));
      expect(const ViewerCommandOpen(RunMode.live), isNot(_stale));
      expect(
        const ViewerCommandOpen(RunMode.simInternal).toString(),
        'ViewerCommandOpen(SIM_INTERNAL)',
      );
      expect(_other.toString(), 'ViewerCommandClosed(otherRunMode)');
    });
  });

  group('원천 구독(watchCommandGate)', () {
    late FakePostgrest server;
    late FakeSession session;
    List<ReadModelRow> modeRows = <ReadModelRow>[];
    List<ReadModelRow> leaseRows = <ReadModelRow>[];
    http.Response? modeResponse;
    http.Response? leaseResponse;
    bool modeThrows = false;

    ViewerReadSource make({Duration poll = const Duration(milliseconds: 1)}) =>
        ViewerReadSource(
          ViewerRest(server.client, session),
          pollInterval: poll,
        );

    FutureOr<http.Response?> serve(http.Request r, int i) {
      switch (r.url.path) {
        case '/rest/v1/operator_run_mode':
          if (modeThrows) throw http.ClientException('down');
          return modeResponse ?? FakePostgrest.json(modeRows);
        case '/rest/v1/operator_lease':
          return leaseResponse ?? FakePostgrest.json(leaseRows);
      }
      return null;
    }

    setUp(() {
      server = FakePostgrest();
      session = FakeSession();
      modeRows = <ReadModelRow>[_mode('LIVE', 7)];
      leaseRows = <ReadModelRow>[_lease(7)];
      modeResponse = null;
      leaseResponse = null;
      modeThrows = false;
      server.hook = serve;
    });

    List<String> paths() => <String>[
      for (final http.Request r in server.requests) r.url.path,
    ];

    Future<ViewerCommandGate> first({RunMode screen = RunMode.live}) =>
        make().watchCommandGate(screen).first;

    test('열림 — 실행 모드 행 → 리스 차례 · 칸 = 판정 칸만 · 계약 DDL 의 표 · 열', () async {
      expect(await first(), const ViewerCommandOpen(RunMode.live));
      expect(paths(), <String>[
        '/rest/v1/operator_run_mode',
        '/rest/v1/operator_lease',
      ]);
      expect(server.requests[0].url.queryParametersAll, <String, List<String>>{
        'select': <String>['run_mode,lease_epoch'],
      });
      expect(server.requests[1].url.queryParametersAll, <String, List<String>>{
        'select': <String>['epoch'],
      });
      for (final http.Request r in server.requests) {
        expect(r.method, 'GET');
        final String table = r.url.pathSegments.last;
        expect(
          _tableColumns(table),
          containsAll(r.url.queryParameters['select']!.split(',')),
          reason: table,
        );
      }
      expect(
        server.requests[0].url.pathSegments.last,
        OpsPushTables.operatorRunMode,
      );
      expect(
        _tableColumns(OpsPushTables.operatorRunMode),
        containsAll(<String>[
          OperatorRunModeColumns.runMode,
          OperatorRunModeColumns.leaseEpoch,
        ]),
      );
    });

    test('행 없음 = 폐기 확인 뒤 «아직 올리지 않음» · 리스는 묻지 않는다', () async {
      modeRows = <ReadModelRow>[];
      expect(await first(), _notPushed);
      expect(paths(), <String>[
        '/rest/v1/operator_run_mode',
        '/rest/v1/app_device',
      ]);
      expect(
        server.requests[1].url.queryParameters['device_id'],
        'eq.viewer-device-SECRET',
      );
    });

    test('행 없음 + 폐기된 기기(RLS 0행) = 못 읽음(«아직 올리지 않음»으로 둔갑 0)', () async {
      modeRows = <ReadModelRow>[];
      for (final List<Map<String, Object?>> device
          in <List<Map<String, Object?>>>[
            <Map<String, Object?>>[],
            <Map<String, Object?>>[
              <String, Object?>{
                'owner_uid': '11111111-2222-4333-8444-555555555555',
                'role': 'viewer',
                'status': 'REVOKED',
              },
            ],
          ]) {
        server.deviceRows = device;
        expect(await first(), _unreachable, reason: '$device');
      }
    });

    test('세대 다름 · 다른 모드 · 리스 행 없음 = 그 까닭', () async {
      leaseRows = <ReadModelRow>[_lease(8)];
      expect(await first(), _stale);
      leaseRows = <ReadModelRow>[];
      expect(await first(), _stale);
      leaseRows = <ReadModelRow>[_lease(7)];
      modeRows = <ReadModelRow>[_mode('SIM_INTERNAL', 7)];
      expect(await first(), _other);
      expect(
        await first(screen: RunMode.simInternal),
        const ViewerCommandOpen(RunMode.simInternal),
      );
    });

    test('서버 칸 없음(질의 오류 schema) = 그 한 줄 — 행 표 · 리스 열 어느 쪽이든', () async {
      for (final http.Response Function() r in <http.Response Function()>[
        () => FakePostgrest.error(404, 'PGRST205'),
        () => FakePostgrest.error(400, '42703'),
        () => FakePostgrest.error(400, 'PGRST204'),
      ]) {
        modeResponse = r();
        expect(await first(), _serverNotReady);
        modeResponse = null;
        leaseResponse = r();
        expect(await first(), _serverNotReady);
        leaseResponse = null;
      }
    });

    test('못 읽음 = 망 · 서버 · 응답 꼴 · 연결 없음(오류를 내지 않는다 — 값만)', () async {
      final List<void Function()> breaks = <void Function()>[
        () => modeThrows = true,
        () => modeResponse = FakePostgrest.error(500, 'XX000'),
        () => leaseResponse = FakePostgrest.error(503, 'PGRST001'),
        () => modeResponse = FakePostgrest.json(<String, Object?>{'a': 1}),
        () => leaseResponse = FakePostgrest.json(<Object?>[1, 2]),
        () => modeResponse = http.Response('not json', 200),
        () => session.ep = null,
        () => session.tokens = <String?>[null],
      ];
      for (int i = 0; i < breaks.length; i++) {
        modeThrows = false;
        modeResponse = null;
        leaseResponse = null;
        session = FakeSession();
        breaks[i]();
        final List<Object> errors = <Object>[];
        final ViewerCommandGate g = await make()
            .watchCommandGate(RunMode.live)
            .handleError(errors.add)
            .first;
        expect(g, _unreachable, reason: '$i');
        expect(errors, isEmpty, reason: '$i');
      }
    });

    test('주기 — 바뀔 때만 낸다(같은 판정 = 행이 달라도 1번 · 실패 되풀이 1번) · 실패 뒤 다시 열림', () async {
      final PollClock clock = PollClock();
      await clock.run(() async {
        final List<ViewerCommandGate> got = <ViewerCommandGate>[];
        final List<Object> errors = <Object>[];
        final StreamSubscription<ViewerCommandGate> sub = make(
          poll: clock.interval,
        ).watchCommandGate(RunMode.live).listen(got.add, onError: errors.add);
        Future<void> tick() async {
          final int before = server.requests.length;
          clock.active.single.fire();
          await _until(() => clock.active.isNotEmpty);
          expect(server.requests.length, greaterThan(before));
        }

        await _until(() => clock.active.isNotEmpty);
        expect(got, <ViewerCommandGate>[const ViewerCommandOpen(RunMode.live)]);
        // 같은 행 = 0.
        await tick();
        // 다른 행 · 같은 판정(세대 7 → 8 둘 다) = 0.
        modeRows = <ReadModelRow>[_mode('LIVE', 8)];
        leaseRows = <ReadModelRow>[_lease(8)];
        await tick();
        expect(got, hasLength(1));
        // 리스가 옮겨 갔다 = 세대 다름.
        leaseRows = <ReadModelRow>[_lease(9)];
        await tick();
        expect(got.last, _stale);
        // 실패 둘 = 한 번.
        modeThrows = true;
        await tick();
        await tick();
        expect(got.sublist(2), <ViewerCommandGate>[_unreachable]);
        // 새 운영 폰이 덮었다 = 다시 열림.
        modeThrows = false;
        modeRows = <ReadModelRow>[_mode('LIVE', 9)];
        await tick();
        expect(got, <ViewerCommandGate>[
          const ViewerCommandOpen(RunMode.live),
          _stale,
          _unreachable,
          const ViewerCommandOpen(RunMode.live),
        ]);
        expect(errors, isEmpty);
        final int seen = server.requests.length;
        await sub.cancel();
        expect(clock.active, isEmpty, reason: '취소 = 예약 0');
        expect(server.requests, hasLength(seen));
      });
    });

    test('리스는 행 **뒤에** 읽는다 — 그 사이 리스가 옮겨 가면 세대 다름', () async {
      int lease = 7;
      server.hook = (http.Request r, int i) {
        switch (r.url.path) {
          case '/rest/v1/operator_run_mode':
            final http.Response res = FakePostgrest.json(<ReadModelRow>[
              _mode('LIVE', lease),
            ]);
            lease = 8; // 행을 읽은 뒤 비상 회수 — 새 운영 폰이 아직 덮지 않았다.
            return res;
          case '/rest/v1/operator_lease':
            return FakePostgrest.json(<ReadModelRow>[_lease(lease)]);
        }
        return null;
      };
      expect(await first(), _stale);
    });
  });
}
