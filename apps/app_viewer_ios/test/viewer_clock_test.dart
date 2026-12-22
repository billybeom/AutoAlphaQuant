// 🆕 R351(01 §8 미결 392) — 뷰어 시계 칸 넷 = 신뢰 시각 하나(`ViewerFreshnessClock`) · 읽기 응답의 `Date` 로 기기 시계 틀어짐을 고친다.
// 연습 값만(가짜 주소 · 가짜 키 · 망 0 = MockClient).

import 'dart:convert';

import 'package:app_viewer_ios/viewer_app.dart' show viewerReadModelsProvider;
import 'package:app_viewer_ios/viewer_assembly.dart';
import 'package:app_viewer_ios/viewer_clock.dart' show viewerClockBeatProvider;
import 'package:domain_contracts/domain_contracts.dart' show Clock;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:read_model_client/read_model_client.dart';
import 'package:ui_analytics/ui_analytics.dart' show analyticsClockProvider;
import 'package:ui_journal/ui_journal.dart' show journalClockProvider;
import 'package:ui_settings/ui_settings.dart' show settingsClockProvider;
import 'package:ui_shell/ui_shell.dart' show shellClockProvider;

/// 페어링을 마친 메모리 보관소(연습 값).
final class _PairedVault implements ViewerSessionVault {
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

/// 고정 벽시계.
final class _Wall implements Clock {
  const _Wall(this._at);

  final DateTime _at;

  @override
  DateTime nowUtc() => _at;
}

/// 서버 시각(응답 `Date`) — 초 단위.
final DateTime _server = DateTime.utc(2026, 12, 11, 3, 4, 5);
const String _serverDate = 'Fri, 11 Dec 2026 03:04:05 GMT';

/// 기기 = 서버보다 2시간 늦다(벽시계).
final DateTime _wallAt = _server.subtract(const Duration(hours: 2));

/// 머리 — [date] 가 있으면 넣는다.
Map<String, String> _headers(String? date, [Map<String, String>? more]) =>
    <String, String>{...?more, 'date': ?date};

/// 인증 서버 · PostgREST 흉내 — [restDate] = 읽기 응답의 `Date`(null = 머리 없음) · [authDate] = 토큰 응답의 `Date`.
MockClient _backend(
  List<http.BaseRequest> seen, {
  String? restDate,
  String? authDate,
}) => MockClient((http.Request r) async {
  seen.add(r);
  final String path = r.url.path;
  if (r.method == 'POST' && path == '/auth/v1/token') {
    return http.Response(
      jsonEncode(<String, Object?>{
        'access_token': 'access-1',
        'refresh_token': 'refresh-2',
        'expires_in': 3600,
      }),
      200,
      headers: _headers(authDate),
    );
  }
  final Map<String, String> headers = _headers(restDate, <String, String>{
    'content-range': '*/0',
  });
  if (path.endsWith('/app_device')) {
    return http.Response(
      '[{"owner_uid":"owner-1","role":"viewer","status":"ACTIVE"}]',
      200,
      headers: headers,
    );
  }
  return http.Response('[]', 200, headers: headers);
});

/// 조립(`main` 과 같은 길 — 🆕 R357 원천 한 벌 → 화면 모드 칸) → 칸 넷의 시계.
(ProviderContainer, List<Clock>) _assembled(http.Client client) {
  final ViewerLink link = viewerLinkOf(
    client,
    _PairedVault(),
    serverClock: ViewerServerClock(wall: _Wall(_wallAt)),
  );
  final ProviderContainer c = ProviderContainer(
    overrides: viewerScopeOf(link)(
      viewerScreenModeBeforeKnown,
      () => const Stream<ViewerCommandGate>.empty(),
    ),
  );
  return (
    c,
    <Clock>[
      c.read(shellClockProvider),
      c.read(journalClockProvider),
      c.read(analyticsClockProvider),
      c.read(settingsClockProvider),
    ],
  );
}

/// 게이트 첫 사건까지(값이든 오류든) — 읽기 한 바퀴.
Future<void> _firstGate(ProviderContainer c) => c
    .read(viewerReadModelsProvider)
    .watchGate()
    .first
    .then<void>((_) {}, onError: (Object _) {});

void main() {
  test('🆕 R370 박자 하나 → 칸 넷 = 새 객체(화면이 다시 판정) · 시각 = 같은 신뢰 시각', () {
    final (ProviderContainer c, List<Clock> before) = _assembled(
      _backend(<http.BaseRequest>[]),
    );
    addTearDown(c.dispose);
    c.read(viewerClockBeatProvider.notifier).state++;
    final List<Clock> after = <Clock>[
      c.read(shellClockProvider),
      c.read(journalClockProvider),
      c.read(analyticsClockProvider),
      c.read(settingsClockProvider),
    ];
    for (final Clock k in after) {
      expect(identical(k, before.first), isFalse);
      expect(k, isNot(before.first), reason: '같음 비교도 다르다(알림 근거)');
      expect(identical(k, after.first), isTrue);
      expect(
        (k as ViewerFreshnessClock).source,
        same((before.first as ViewerFreshnessClock).source),
      );
    }
  });

  test('시계 칸 넷 = 같은 ViewerFreshnessClock 하나 · 읽기 전 = 모름(오래됨 쪽)', () {
    final (ProviderContainer c, List<Clock> clocks) = _assembled(
      _backend(<http.BaseRequest>[]),
    );
    addTearDown(c.dispose);
    expect(clocks.first, isA<ViewerFreshnessClock>());
    for (final Clock k in clocks) {
      expect(identical(k, clocks.first), isTrue);
    }
    expect(clocks.first.nowUtc(), ViewerFreshnessClock.unknownNowUtc);
  });

  test('🔴 읽기 응답 Date → 칸 넷 = 서버 시각(기기가 2시간 늦어도)', () async {
    final List<http.BaseRequest> seen = <http.BaseRequest>[];
    final (ProviderContainer c, List<Clock> clocks) = _assembled(
      _backend(seen, restDate: _serverDate),
    );
    addTearDown(c.dispose);
    await _firstGate(c);
    expect(seen.where((http.BaseRequest r) => r.method == 'GET'), isNotEmpty);
    for (final Clock k in clocks) {
      final DateTime now = k.nowUtc();
      // 위쪽 끝 = Date + 1초 + 왕복(메모리 흉내라 거의 0) + 지난 시간.
      expect(now.isBefore(_server.add(const Duration(seconds: 1))), isFalse);
      expect(now.isBefore(_server.add(const Duration(seconds: 3))), isTrue);
    }
  });

  test('인증 서버 Date 만 있음 = 닻 0(읽기 응답만 쓴다 · 모름 그대로)', () async {
    final List<http.BaseRequest> seen = <http.BaseRequest>[];
    final (ProviderContainer c, List<Clock> clocks) = _assembled(
      _backend(seen, authDate: _serverDate),
    );
    addTearDown(c.dispose);
    await _firstGate(c);
    expect(seen.where((http.BaseRequest r) => r.method == 'POST'), isNotEmpty);
    expect(clocks.first.nowUtc(), ViewerFreshnessClock.unknownNowUtc);
  });
}
