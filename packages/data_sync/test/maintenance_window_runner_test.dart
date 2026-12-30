// 🆕 R356(01 §8 미결 405) — 유지보수 창 재개 409 = 이미 켜짐 = 재개됨(거짓 P0 0) · 실물 `HealthchecksClient` + 가짜 healthchecks
// (`MockClient`) + 실물 SQLite 창 저장소.
//
// 🔵 잡는 것: ① 🔴 창이 열린 동안 핑이 와 체크가 다시 켜짐(healthchecks 자동 재개) → 부팅 깨어남 재개 = 409 → 재개됨 · 창 닫음 ·
//    RESUME_FAILED · P0 0 ② 멈춘 채(200) · 이미 켜짐(409) 섞임 = 둘 다 재개됨 · 닫음 ③ 🔴 고칠 것이 있는 실패(5xx 끝내 · 망 ·
//    체크 없음 · 키 없음) = 던짐 → RESUME_FAILED + P0 그대로 · 창 열린 채 ④ 409 는 다시 하지 않는다(한 번 · 기다림 0).
// 🔴 시험 키 · uuid 는 이어 붙여 만든다(저장소에 키 꼴 리터럴 0) · 실 healthchecks 에 보내지 않는다.

import 'dart:convert';
import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:core_engine/testing.dart' show MemorySecretVault;
import 'package:data_sync/data_sync.dart';
import 'package:domain_contracts/domain_contracts.dart' hide BreakerLevel;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

class _Clock implements Clock {
  _Clock(this.at);
  DateTime at;
  @override
  DateTime nowUtc() => at;
}

class _Trusted implements TrustedClock {
  _Trusted(this.at);
  DateTime? at;
  @override
  DateTime? trustedNowUtc() => at;
}

final DateTime _t0 = DateTime.utc(2026, 12, 11, 1);
final String _pingKey = 'pk${'Q' * 10}${'7' * 10}';
final String _apiKey = 'ak${'R' * 15}${'3' * 15}';
const String _kr = 'live-auto-kr_order';
const String _daily = 'live-auto-daily_data';
const String _alive = 'engine_alive';

String _uuidOf(int i) =>
    '${'$i' * 8}-${'b' * 4}-4${'c' * 3}-8${'d' * 3}-${'e' * 12}';

/// 가짜 healthchecks(관리 API v3) — 슬러그 → 상태 · pause = 멈춤 · resume = 멈췄으면 200(new) · 아니면 409.
class _Hc {
  _Hc(List<String> slugs)
    : status = <String, String>{for (final String s in slugs) s: 'up'},
      uuid = <String, String>{
        for (int i = 0; i < slugs.length; i++) slugs[i]: _uuidOf(i + 1),
      };

  final Map<String, String> status;
  final Map<String, String> uuid;
  final List<String> calls = <String>[];

  /// resume 응답을 덮어쓴다(슬러그 → 차례로 돌려줄 상태 · 'net' = 망 끊김).
  final Map<String, List<Object>> resumeFaults = <String, List<Object>>{};

  /// 이 슬러그는 목록에서 사라졌다(대시보드에서 지움).
  final Set<String> gone = <String>{};

  Map<String, Object?> _row(String s) => <String, Object?>{
    'name': s,
    'slug': s,
    'tags': 'live',
    'grace': 1800,
    'status': status[s],
    'started': false,
    'last_ping': '2026-12-11T00:10:00+00:00',
    'next_ping': '2026-12-12T00:10:00+00:00',
    'uuid': uuid[s],
  };

  Future<http.Response> handle(http.Request r) async {
    final String p = r.url.path;
    if (r.method == 'GET' && p == '/api/v3/checks/') {
      final String? only = r.url.queryParameters['slug'];
      calls.add(only == null ? 'list' : 'find:$only');
      return http.Response(
        jsonEncode(<String, Object?>{
          'checks': <Object?>[
            for (final String s in status.keys)
              if (!gone.contains(s) && (only == null || only == s)) _row(s),
          ],
        }),
        200,
      );
    }
    final String slug = uuid.entries
        .firstWhere((MapEntry<String, String> e) => p.contains(e.value))
        .key;
    if (r.method == 'POST' && p.endsWith('/pause')) {
      calls.add('pause:$slug');
      status[slug] = 'paused';
      return http.Response('{}', 200);
    }
    if (r.method == 'POST' && p.endsWith('/resume')) {
      calls.add('resume:$slug');
      final List<Object>? f = resumeFaults[slug];
      if (f != null && f.isNotEmpty) {
        final Object next = f.removeAt(0);
        if (next == 'net') throw http.ClientException('망 끊김(주입)');
        return http.Response('{}', next as int);
      }
      if (status[slug] != 'paused') return http.Response('{}', 409);
      status[slug] = 'new';
      return http.Response('{}', 200);
    }
    return http.Response('{}', 400);
  }
}

void main() {
  late Directory dir;
  late Database db;
  late _Trusted trusted;
  late _Hc hc;
  late MemorySecretVault vault;
  late List<Duration> slept;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('aaq_mwr_');
    db = openLocalLedger(dir.path, RunMode.live, clock: () => _t0);
    trusted = _Trusted(_t0);
    hc = _Hc(<String>[_kr, _daily, _alive]);
    vault = MemorySecretVault(<String, String>{
      'healthchecks.ping_key': _pingKey,
      'healthchecks.api_key': _apiKey,
    });
    slept = <Duration>[];
  });
  tearDown(() {
    db.close();
    dir.deleteSync(recursive: true);
  });

  SqliteMaintenanceWindowStore store() => SqliteMaintenanceWindowStore(
    db,
    trusted: trusted,
    alerts: SqliteAlertSink(db, clock: _Clock(_t0)),
  );

  MaintenanceWindowRunner runner() => MaintenanceWindowRunner(
    store(),
    remote: HealthchecksClient(
      MockClient(hc.handle),
      vault,
      timeout: const Duration(milliseconds: 200),
      sleep: (Duration d) async => slept.add(d),
    ),
  );

  Future<String> openWindow() async {
    final WindowOpenReport r = await runner().open(
      runMode: RunMode.live,
      operatingMode: OperatingMode.autoTrade,
    );
    expect(r.rejectCode, isNull);
    expect(r.pauseFailed, isEmpty);
    expect(hc.status[_kr], 'paused');
    expect(hc.status[_daily], 'paused');
    expect(hc.status[_alive], 'up', reason: 'engine_alive 는 멈추지 않는다');
    return r.windowId!;
  }

  Future<WindowWakeReport> bootWake([String bootId = 'b1']) {
    trusted.at = _t0.add(const Duration(hours: 2));
    return runner().onWake(
      overdueAfter: const Duration(hours: 72),
      booting: true,
      bootId: bootId,
    );
  }

  int resumeFailedRows() =>
      db
              .select(
                "SELECT COUNT(*) AS n FROM maintenance_window WHERE event = 'RESUME_FAILED'",
              )
              .single['n']
          as int;

  List<String> alertCodes() => <String>[
    for (final Row r in db.select('SELECT code FROM alert_event ORDER BY code'))
      r['code'] as String,
  ];

  test('🔴 창이 열린 동안 핑이 와 다시 켜짐(자동 재개) → 부팅 재개 409 = 재개됨 · 창 닫음 · RESUME_FAILED · P0 0', () async {
    final String id = await openWindow();
    // 핑 자동 재개 — healthchecks 기본(manual_resume 0) · 대시보드에서 켬도 같다.
    hc.status[_kr] = 'up';
    hc.status[_daily] = 'grace';
    final WindowWakeReport w = await bootWake();
    expect(w.windowId, id);
    expect(w.resumed.toSet(), <String>{_kr, _daily});
    expect(w.notResumed, isEmpty);
    expect(w.closed, isTrue);
    expect(w.closeRejectCode, isNull);
    expect(w.resumeFailedRecorded, isFalse);
    expect(store().stateOf(id).closed, isTrue);
    expect(store().openWindowId(), isNull);
    expect(resumeFailedRows(), 0);
    expect(alertCodes(), isNot(contains(kWindowResumeFailedAlertCode)));
    // 409 는 다시 하지 않는다(한 번씩 · 기다림 0) · 켜진 체크를 건드리지 않는다.
    expect(
      hc.calls.where((String c) => c.startsWith('resume:')).toSet(),
      <String>{'resume:$_kr', 'resume:$_daily'},
    );
    expect(hc.calls.where((String c) => c.startsWith('resume:')), hasLength(2));
    expect(slept, isEmpty);
    expect(hc.status[_kr], 'up');
    expect(hc.status[_daily], 'grace');
    // 다음 부팅 = 열린 창 없음 = 재개 시도 0.
    hc.calls.clear();
    final WindowWakeReport again = await bootWake('b2');
    expect(again.windowId, isNull);
    expect(hc.calls, isEmpty);
  });

  test('멈춘 채(200) · 이미 켜짐(409) 섞임 = 둘 다 재개됨 · 닫음', () async {
    final String id = await openWindow();
    hc.status[_daily] = 'down'; // 켜져서 이미 울리고 있다 — 감시는 돈다.
    final WindowWakeReport w = await bootWake();
    expect(w.resumed.toSet(), <String>{_kr, _daily});
    expect(w.notResumed, isEmpty);
    expect(w.closed, isTrue);
    expect(hc.status[_kr], 'new');
    expect(hc.status[_daily], 'down');
    expect(store().stateOf(id).closed, isTrue);
    expect(resumeFailedRows(), 0);
  });

  test('🔴 고칠 것이 있는 실패(5xx 끝내 · 망 끝내) = 던짐 → RESUME_FAILED + P0 그대로 · 창 열린 채 · 409 인 체크는 재개됨', () async {
    final String id = await openWindow();
    hc.status[_daily] = 'up'; // 409.
    hc.resumeFaults[_kr] = <Object>[503, 503, 503];
    final WindowWakeReport w = await bootWake();
    expect(w.notResumed, <String>[_kr]);
    expect(w.resumed, <String>[_daily]);
    expect(w.closed, isFalse);
    expect(w.resumeFailedRecorded, isTrue);
    expect(store().stateOf(id).closed, isFalse);
    expect(resumeFailedRows(), 1);
    expect(alertCodes(), contains(kWindowResumeFailedAlertCode));
    // 다음 부팅 · 망 끝내 끊김 = 다시 P0(부팅당 1건).
    hc.resumeFaults[_kr] = <Object>['net', 'net', 'net'];
    final WindowWakeReport b2 = await bootWake('b2');
    expect(b2.notResumed, <String>[_kr]);
    expect(b2.resumeFailedRecorded, isTrue);
    expect(resumeFailedRows(), 2);
    // 그다음 부팅에 되면 = 닫음.
    final WindowWakeReport b3 = await bootWake('b3');
    expect(b3.notResumed, isEmpty);
    expect(b3.closed, isTrue);
    expect(hc.status[_kr], 'new');
  });

  test(
    '🔴 R468(672 ⓑ) — «일부러 멈춘 때»는 창이 열려 있는 동안만: 닫힘 · 재개 실패 · 넘김이면 아니다',
    () async {
      expect(maintenancePauseExpectedOf(db), isFalse, reason: '창 없음');
      await openWindow();
      expect(maintenancePauseExpectedOf(db), isTrue);
      await bootWake();
      expect(maintenancePauseExpectedOf(db), isFalse, reason: '닫힘');

      trusted.at = _t0.add(const Duration(days: 1));
      await openWindow();
      expect(
        maintenancePauseExpectedOf(db),
        isTrue,
        reason: '닫힌 옛 창은 새 창을 가리지 않는다',
      );
      hc.resumeFaults[_kr] = <Object>[503, 503, 503];
      trusted.at = _t0.add(const Duration(days: 1, hours: 2));
      await runner().onWake(
        overdueAfter: const Duration(hours: 72),
        booting: true,
        bootId: 'b9',
      );
      expect(resumeFailedRows(), 1);
      expect(maintenancePauseExpectedOf(db), isFalse, reason: '재개 실패');
      hc.resumeFaults.clear();
      trusted.at = _t0.add(const Duration(days: 1, hours: 3));
      await runner().onWake(
        overdueAfter: const Duration(hours: 72),
        booting: true,
        bootId: 'b10',
      );

      trusted.at = _t0.add(const Duration(days: 2));
      await openWindow();
      expect(maintenancePauseExpectedOf(db), isTrue);
      trusted.at = _t0.add(const Duration(days: 6));
      await runner().onWake(
        overdueAfter: const Duration(hours: 72),
        booting: false,
        bootId: 'b11',
      );
      expect(alertCodes(), contains(AlertCodes.maintenanceWindowOverdue));
      expect(maintenancePauseExpectedOf(db), isFalse, reason: '넘김');
    },
  );

  test(
    '🔴 체크가 사라짐(대시보드에서 지움) · API 키 없음 = 던짐 → RESUME_FAILED(고칠 것이 있다)',
    () async {
      await openWindow();
      hc.gone.add(_kr);
      final WindowWakeReport w = await bootWake();
      expect(w.notResumed, <String>[_kr]);
      expect(w.resumed, <String>[_daily]);
      expect(w.resumeFailedRecorded, isTrue);
      hc.gone.clear();
      await vault.delete(HealthchecksClient.apiKeyId);
      final WindowWakeReport b2 = await bootWake('b2');
      // 키 없음 = 망 0 으로 던짐 — 이미 켜진(앞 부팅에 재개한) 체크도 «켜졌는지» 모른다 → 둘 다 못 켬.
      expect(b2.notResumed.toSet(), <String>{_kr, _daily});
      expect(b2.resumeFailedRecorded, isTrue);
      expect(resumeFailedRows(), 2);
    },
  );
}
