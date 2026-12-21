// 🆕 R370(01 §8 미결 403 · 426) — 시험용 세상 하나: 서버(PostgREST · 인증 흉내) · 운영 폰(행을 올린다 · 멈춘다) · 기기 시계 둘.
//
// 🔵 시각 = 시험의 가짜 시계(`WidgetTester.binding.clock` — `pump` 가 흘린 만큼만 간다). 단조 시계 = 그 흐름 · 벽시계 · 서버 시각 = 그 흐름 +
//    [ViewerWorld.sleep] 만큼(기기가 잠들면 단조 시계 · 타이머만 멈춘다). 실시간 · 기계 속도와 무관.
// 🔴 실 프로젝트 0 — 가짜 주소 · 가짜 키 · 망 0(`MockClient`). 행 = 계약 표본(연습 값).

import 'dart:convert';
import 'dart:io';

import 'package:app_viewer_ios/viewer_assembly.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:read_model_client/read_model_client.dart';
import 'package:ui_shell/ui_shell.dart' show ShellRoot, shellLinkOpenerProvider;

/// HTTP `Date` 머리 글자(초 단위).
String httpDate(DateTime at) => HttpDate.format(at);

/// 계약 표본 파일의 첫 행(앱 뿌리에서).
Map<String, Object?> fixtureRow(String path) {
  final Object? env = jsonDecode(
    File('../../packages/domain_contracts/fixtures/$path').readAsStringSync(),
  );
  final Object? rows = (env! as Map<String, Object?>)['rows'];
  return (rows! as List<Object?>).first! as Map<String, Object?>;
}

/// 결속 [dto] 의 열만 — [json] 의 키에 접두를 붙이고 펼친다(제외 키 = 뺌).
Map<String, Object?> _bindingColumns(
  ReadModelTable t,
  String dto,
  Map<String, Object?> json,
) {
  final ReadModelBinding b = t.bindings.firstWhere(
    (ReadModelBinding b) => b.dto == dto,
  );
  final Set<String> excluded = b.excluded
      .map((ReadModelExclusion e) => e.key)
      .toSet();
  final Map<String, Object?> out = <String, Object?>{};
  json.forEach((String k, Object? v) {
    if (excluded.contains(k)) return;
    if (b.flatten.containsKey(k)) {
      (v! as Map<String, Object?>).forEach(
        (String sk, Object? sv) => out['${b.prefix}$sk'] = sv,
      );
      return;
    }
    out['${b.prefix}$k'] = v;
  });
  return out;
}

/// push 쪽 행 흉내 — 표 [t] 의 결속 [dto] 에 [json] 을 싣는다(그 밖 열 = null).
Map<String, Object?> pushRow(
  ReadModelTable t,
  String dto,
  Map<String, Object?> json, {
  required int version,
}) => <String, Object?>{
  for (final ReadModelColumn c in t.columns) c.name: null,
  'row_version': version,
  'lease_epoch': 4,
  'pushed_at': '2026-12-22T00:00:00.000Z',
  'mode': RunMode.live.wire,
  ..._bindingColumns(t, dto, json),
};

/// 페어링을 마친 메모리 보관소(연습 값).
final class PairedVault implements ViewerSessionVault {
  String? _value = jsonEncode(<String, Object?>{
    'v': 1,
    'url': 'https://abcdefghijklmnopqrst.supabase.co',
    'key': 'sb_publishable_TESTKEY123',
    'device': 'viewer-device-1',
    'refresh': 'refresh-1',
  });

  @override
  Future<String?> read() async => _value;

  @override
  Future<void> write(String value) async => _value = value;
}

/// 기기 벽시계(세상의 것).
final class _WorldWall implements Clock {
  const _WorldWall(this._w);

  final ViewerWorld _w;

  @override
  DateTime nowUtc() => _w.serverNow.add(_w.wallOffset);
}

/// 운영 폰이 올리는 읽기 모델 하나(표 · 결속 · 표본).
typedef WorldRow = ({ReadModelTable table, String dto, String fixture});

/// 시험 세상.
final class ViewerWorld {
  /// 만든다 — [tester] 의 가짜 시계를 시각으로 쓴다.
  ViewerWorld(this.tester) : _born = tester.binding.clock.now();

  /// 시험.
  final WidgetTester tester;

  final DateTime _born;

  /// 서버 시각의 처음.
  static final DateTime epoch = DateTime.utc(2026, 12, 22, 3);

  /// 화면마다의 신선도 기한(표본 값 대신 — 시험이 짧게 흐르게).
  static const Duration staleAfter = Duration(seconds: 60);

  /// 운영 홈(H-01 · ui_shell).
  static final WorldRow home = (
    table: ReadModelTables.opsSummary,
    dto: 'OpsDailySummary',
    fixture: 'm8/ops_home_normal.json',
  );

  /// 슬리브 비중(H6-3 · ui_journal).
  static final WorldRow sleeves = (
    table: ReadModelTables.sleeveAllocation,
    dto: 'SleeveAllocationVm',
    fixture: 'm6/allocation_in_band.json',
  );

  /// 전략 배분(S04 · ui_settings — 설정 행의 결속).
  static final WorldRow strategy = (
    table: ReadModelTables.configView,
    dto: 'AllocationEditorVm',
    fixture: 'm9/allocation_editor.json',
  );

  /// 리포트 보관함(S7-1b · ui_analytics — 한 번 읽는 화면).
  static final WorldRow archive = (
    table: ReadModelTables.reportArchive,
    dto: 'ReportArchiveVm',
    fixture: 'm7/m7_report_archive_18.json',
  );

  Duration _slept = Duration.zero;

  /// 기기 시계가 서버보다 앞선 만큼(음수 = 늦다).
  Duration wallOffset = Duration.zero;

  /// 망이 끊겼다(모든 요청이 던진다).
  bool offline = false;

  /// 읽기 응답에 `Date` 머리가 없다.
  bool dateless = false;

  int _version = 0;

  final Map<String, Map<String, Object?>> _rows =
      <String, Map<String, Object?>>{};

  /// 올리는 설정 행의 스키마 판(다르면 게이트 = `incompatible`).
  int schema = schemaVersion;

  /// 받은 읽기 요청 수(`GET` — 표 이름마다).
  final Map<String, int> readsOf = <String, int>{};

  /// 받은 읽기 요청 수 전부.
  int get reads => readsOf.values.fold(0, (int a, int b) => a + b);

  /// 프로세스가 돈 시간(잠든 동안 0).
  Duration get monotonic => tester.binding.clock.now().difference(_born);

  /// 서버 시각.
  DateTime get serverNow => epoch.add(monotonic + _slept);

  /// 기기가 [d] 동안 잠들었다 — 벽시계 · 서버만 흐른다(타이머 · 단조 시계는 멈춤).
  void sleep(Duration d) => _slept += d;

  /// 운영 폰 엔진이 [rows] 를 지금 시각으로 올린다(설정 행 = 늘 함께) — 부르지 않으면 엔진이 멈춘 것이다.
  void push([List<WorldRow>? rows]) {
    _version++;
    for (final WorldRow r in rows ?? <WorldRow>[home, strategy]) {
      _rows[r.table.name] = <String, Object?>{
        ...pushRow(r.table, r.dto, <String, Object?>{
          ...fixtureRow(r.fixture),
          'as_of': <String, Object?>{
            'observed_at': serverNow.toIso8601String(),
            'trade_date': '2026-12-21',
            'source': AsOfSource.localSqlite.wire,
            'stale_after_seconds': staleAfter.inSeconds,
            'label': 'as-of',
            'stale_reason_code': null,
            'stale_label': null,
          },
        }, version: _version),
        ...?_configStamp(r.table),
      };
    }
  }

  /// 설정 행에 더 싣는 열 — 셸이 읽는 깃발 결속 + 게이트 판 3칸(다른 표 = null).
  Map<String, Object?>? _configStamp(ReadModelTable t) =>
      t.name == ReadModelTables.configView.name
      ? <String, Object?>{
          ..._bindingColumns(
            t,
            'FeatureFlags',
            const FeatureFlags(
              satelliteEnabled: false,
              webViewerEnabled: false,
              calendarEnabled: false,
              runMode: RunMode.live,
              operatingMode: OperatingMode.autoTrade,
              configHash: 'cfg_fake_0000000000000000',
            ).toJson(),
          ),
          'schema_version': schema,
          'hash_format_version': hashFormatVersion,
          'contract_version': contractVersion,
        }
      : null;

  /// 앱 한 벌(`main` 과 같은 길).
  Widget app() => viewerApp(
    client,
    PairedVault(),
    wall: _WorldWall(this),
    monotonic: () => monotonic,
  );

  /// 앱을 세우고 첫 읽기까지 흘린다.
  Future<void> open() async {
    await tester.pumpWidget(app());
    await settle();
  }

  /// 셸 내비게이터로 [link] 화면을 연다(화면 안 링크와 같은 길).
  Future<void> go(String link) async {
    ProviderScope.containerOf(tester.element(find.byType(ShellRoot)))
        .read(shellLinkOpenerProvider)
        .open(link);
    await settle();
    // 화면 넘김 그림이 끝나게(앞 화면 = 가려짐).
    await tester.pump(const Duration(milliseconds: 500));
  }

  /// 앱을 내린다(주기가 남으면 시험 틀이 «Timer 가 남았다»로 막는다).
  Future<void> close() => tester.pumpWidget(const SizedBox.shrink());

  /// 비동기 사슬(세션 → 읽기 → 칸 → 그림)을 흘린다 — 도는 표시가 있어 settle 은 쓰지 않는다.
  Future<void> settle() async {
    for (int i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
  }

  /// [d] 만큼 1초씩 흘린다(타이머 · 응답이 제때 끼게).
  Future<void> flow(Duration d) async {
    for (int i = 0; i < d.inSeconds; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    await settle();
  }

  /// 인증 서버 · PostgREST 흉내.
  late final http.Client client = MockClient((http.Request r) async {
    if (offline) throw http.ClientException('offline');
    final String path = r.url.path;
    if (r.method == 'POST' && path == '/auth/v1/token') {
      return http.Response(
        jsonEncode(<String, Object?>{
          'access_token': 'access-1',
          'refresh_token': 'refresh-2',
          'expires_in': 360000,
        }),
        200,
      );
    }
    readsOf.update(
      r.url.pathSegments.last,
      (int n) => n + 1,
      ifAbsent: () => 1,
    );
    final List<Map<String, Object?>> rows = switch (r.url.pathSegments.last) {
      'operator_run_mode' => <Map<String, Object?>>[
        <String, Object?>{'run_mode': RunMode.live.wire, 'lease_epoch': 4},
      ],
      'operator_lease' => <Map<String, Object?>>[
        <String, Object?>{'epoch': 4},
      ],
      'app_device' => <Map<String, Object?>>[
        <String, Object?>{
          'owner_uid': 'owner-1',
          'role': 'viewer',
          'status': 'ACTIVE',
        },
      ],
      final String t => <Map<String, Object?>>[?_rows[t]],
    };
    return http.Response.bytes(
      utf8.encode(jsonEncode(rows)),
      200,
      headers: <String, String>{
        'content-type': 'application/json; charset=utf-8',
        'content-range': rows.isEmpty
            ? '*/0'
            : '0-${rows.length - 1}/${rows.length}',
        'date': ?(dateless ? null : httpDate(serverNow)),
      },
    );
  });
}
