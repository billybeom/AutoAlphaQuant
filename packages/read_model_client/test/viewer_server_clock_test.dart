// 🆕 R351(01 §8 미결 392 · 설계 13 §8 R351) — 뷰어 신뢰 시각: 읽기 응답 `Date` 기준점 + 단조 시계 · 화면 시계 칸(모름 = 오래됨 쪽).
//
// 🔵 판정 = 운영 폰 E11k-a(core `AnchoredTrustedClock`)와 같은 차례 · 같은 수치(왕복 5초 · 기한 10분 · 두 시계 2초) — 뷰어는 core 를
//    import 하지 못하므로 수치를 여기서 못 박는다. 기준점만 반대 방향(상한 — 신선도는 «오래됨» 쪽으로만 틀린다).
// 🔴 단조 시계 · 벽시계 = 손으로 움직인다(실시간 · 기계 속도와 무관). 망 = `MockClient`(실 프로젝트 0).

import 'dart:async';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:read_model_client/read_model_client.dart';
import 'package:test/test.dart';

import 'support/fake_postgrest.dart' show FakeSession;

/// 손으로 움직이는 벽시계.
final class _Wall implements Clock {
  _Wall(this.now);

  DateTime now;

  @override
  DateTime nowUtc() => now;
}

/// 서버 시각(이 시험의 «진짜 지금») — 2026-12-11 금요일.
final DateTime _server = DateTime.utc(2026, 12, 11, 5, 30, 7);
const String _serverDate = 'Fri, 11 Dec 2026 05:30:07 GMT';

/// 토큰을 줄 때마다 단조 시계를 [wait] 만큼 움직이는 세션(세션 기다림은 왕복에 넣지 않는다).
final class _SlowSession implements ViewerSession {
  _SlowSession(this.tick, this.wait);

  final void Function(Duration) tick;
  final Duration wait;

  final ViewerEndpoint _ep = ViewerEndpoint(
    Uri.parse('https://abcdefghijklmnopqrst.supabase.co'),
    'sb_publishable_TESTKEY123',
  );

  @override
  Future<ViewerEndpoint?> endpoint() async => _ep;

  @override
  Future<String?> accessToken({bool forceRefresh = false}) async {
    tick(wait);
    return 'tok-1';
  }

  @override
  Future<String?> deviceId() async => 'viewer-device-1';
}

void main() {
  group('viewerHttpDateUtc — IMF-fixdate 만', () {
    test('IMF-fixdate → UTC(RFC 9110 예 · 오늘)', () {
      expect(
        viewerHttpDateUtc('Sun, 06 Nov 1994 08:49:37 GMT'),
        DateTime.utc(1994, 11, 6, 8, 49, 37),
      );
      final DateTime? t = viewerHttpDateUtc(_serverDate);
      expect(t, _server);
      expect(t!.isUtc, isTrue);
      expect(
        viewerHttpDateUtc('Thu, 01 Jan 1970 00:00:00 GMT'),
        DateTime.utc(1970),
      );
      expect(
        viewerHttpDateUtc('Wed, 31 Dec 2025 23:59:59 GMT'),
        DateTime.utc(2025, 12, 31, 23, 59, 59),
      );
    });

    test('꼴이 아니면 null(옛 꼴 · 요일 · 넘침 · 윤초 · 빈칸 · 대소문자)', () {
      for (final String? bad in <String?>[
        null,
        '',
        'Sunday, 06-Nov-94 08:49:37 GMT', // RFC 850
        'Sun Nov  6 08:49:37 1994', // asctime
        'Mon, 06 Nov 1994 08:49:37 GMT', // 요일 틀림
        'Sat, 11 Dec 2026 05:30:07 GMT', // 요일 틀림
        'Mon, 30 Feb 2026 00:00:00 GMT', // 2월 30일
        'Fri, 11 Dec 2026 24:00:00 GMT', // 24시
        'Fri, 11 Dec 2026 05:60:07 GMT', // 60분
        'Fri, 11 Dec 2026 05:30:60 GMT', // 윤초
        'Fri, 00 Dec 2026 05:30:07 GMT', // 0일
        // 넘긴 날의 요일을 맞춘 것 — 요일 대조가 아니라 범위 · 달 대조만 거른다.
        'Sat, 11 Dec 2026 24:00:00 GMT', // 24시 → 12일(토)
        'Mon, 00 Dec 2026 05:30:07 GMT', // 0일 → 11월 30일(월)
        'Tue, 31 Nov 2026 05:30:07 GMT', // 11월 31일 → 12월 1일(화)
        'Fri, 11 Dec 2026 05:30:07 UTC',
        'Fri, 11 Dec 2026 05:30:07',
        'fri, 11 Dec 2026 05:30:07 GMT',
        'Fri, 11 dec 2026 05:30:07 GMT',
        'Fri, 11 Xyz 2026 05:30:07 GMT',
        'Fry, 11 Dec 2026 05:30:07 GMT',
        'Fri, 1 Dec 2026 05:30:07 GMT',
        'Fri, 11 Dec 2026 5:30:07 GMT',
        'Fri, 11 Dec 26 05:30:07 GMT',
        ' Fri, 11 Dec 2026 05:30:07 GMT',
        'Fri, 11 Dec 2026 05:30:07 GMT ',
        'Fri,  11 Dec 2026 05:30:07 GMT',
        'Fri, 11 Dec 2026 05:30:07 GMT\nX: y',
      ]) {
        expect(viewerHttpDateUtc(bad), isNull, reason: '$bad');
      }
    });
  });

  group('viewerTimeAnchorOf — 표본 하나', () {
    final DateTime wall = DateTime.utc(2026, 12, 11, 4, 0);

    ViewerTimeAnchor? of(int status, {String? date, Duration? rtt}) =>
        viewerTimeAnchorOf(
          statusCode: status,
          dateHeader: date ?? _serverDate,
          sentAt: const Duration(seconds: 100),
          receivedAt:
              const Duration(seconds: 100) +
              (rtt ?? const Duration(milliseconds: 250)),
          wallAtUtc: wall,
        );

    test('2xx · Date · 왕복 안 → 기준점 = 상한(Date + 1초 + 왕복) · 받은 때 단조 · 벽시계', () {
      final ViewerTimeAnchor a = of(200)!;
      expect(
        a.serverUtc,
        _server.add(const Duration(seconds: 1, milliseconds: 250)),
      );
      expect(a.serverUtc.isUtc, isTrue);
      expect(a.monotonicAt, const Duration(seconds: 100, milliseconds: 250));
      expect(a.wallAtUtc, wall);
      // 기기가 서버보다 1시간 30분 남짓 늦다(진단값 · 판정에 쓰지 않는다).
      expect(a.deviceAhead, wall.difference(a.serverUtc));
      expect(a.deviceAhead.isNegative, isTrue);
    });

    test('2xx 만(200 · 201 · 206 · 299) — 그 밖 = null', () {
      for (final int ok in <int>[200, 201, 204, 206, 299]) {
        expect(of(ok), isNotNull, reason: '$ok');
      }
      for (final int bad in <int>[100, 199, 300, 304, 400, 401, 403, 500]) {
        expect(of(bad), isNull, reason: '$bad');
      }
    });

    test('Date 없음 · 꼴 아님 = null', () {
      expect(
        viewerTimeAnchorOf(
          statusCode: 200,
          dateHeader: null,
          sentAt: Duration.zero,
          receivedAt: Duration.zero,
          wallAtUtc: wall,
        ),
        isNull,
      );
      expect(of(200, date: 'Sunday, 06-Nov-94 08:49:37 GMT'), isNull);
    });

    test('왕복: 0 · 5초 = 받음 · 5초 넘음 · 거꾸로 = null', () {
      expect(of(200, rtt: Duration.zero)!.serverUtc, _server.add(_sec(1)));
      expect(of(200, rtt: _sec(5))!.serverUtc, _server.add(_sec(6)));
      expect(of(200, rtt: _sec(5) + const Duration(microseconds: 1)), isNull);
      expect(of(200, rtt: const Duration(microseconds: -1)), isNull);
      expect(kViewerTimeMaxRoundTrip, _sec(5));
    });

    test('왕복 상한은 바꿀 수 있다(maxRoundTrip)', () {
      expect(
        viewerTimeAnchorOf(
          statusCode: 200,
          dateHeader: _serverDate,
          sentAt: Duration.zero,
          receivedAt: _sec(2),
          wallAtUtc: wall,
          maxRoundTrip: _sec(1),
        ),
        isNull,
      );
    });
  });

  group('viewerAnchoredNow — 기준점 → 지금', () {
    final ViewerTimeAnchor a = ViewerTimeAnchor(
      serverUtc: _server,
      monotonicAt: _sec(1000),
      wallAtUtc: DateTime.utc(2026, 12, 11, 4, 0),
    );

    DateTime? now(Duration mono, Duration wall) => viewerAnchoredNow(
      a,
      monotonicNow: _sec(1000) + mono,
      wallNowUtc: a.wallAtUtc.add(wall),
    );

    test('기준점 없음 = null', () {
      expect(
        viewerAnchoredNow(
          null,
          monotonicNow: Duration.zero,
          wallNowUtc: DateTime.utc(2026),
        ),
        isNull,
      );
    });

    test('= 서버 시각 + 단조 경과(벽시계 값은 쓰지 않는다)', () {
      expect(now(Duration.zero, Duration.zero), _server);
      expect(
        now(const Duration(minutes: 3), const Duration(minutes: 3)),
        _server.add(const Duration(minutes: 3)),
      );
    });

    test('기한: 10분 = 받음 · 넘음 = null · 단조 거꾸로 = null', () {
      const Duration ten = Duration(minutes: 10);
      expect(now(ten, ten), _server.add(ten));
      const Duration over = Duration(minutes: 10, microseconds: 1);
      expect(now(over, over), isNull);
      expect(now(const Duration(microseconds: -1), Duration.zero), isNull);
      expect(kViewerTimeMaxAge, ten);
    });

    test('두 시계 어긋남: ±2초 = 받음 · 넘음 = null(잠듦 · 시계 바꿈)', () {
      const Duration m = Duration(minutes: 1);
      expect(now(m, m + _sec(2)), _server.add(m));
      expect(now(m, m - _sec(2)), _server.add(m));
      expect(now(m, m + _sec(2) + const Duration(microseconds: 1)), isNull);
      expect(now(m, m - _sec(2) - const Duration(microseconds: 1)), isNull);
      // 기기가 잠들었다 — 벽시계만 1시간 흘렀다.
      expect(now(m, m + const Duration(hours: 1)), isNull);
      expect(kViewerTimeClockAgreement, _sec(2));
    });

    test('기한 · 어긋남은 바꿀 수 있다', () {
      expect(
        viewerAnchoredNow(
          a,
          monotonicNow: _sec(1002),
          wallNowUtc: a.wallAtUtc.add(_sec(2)),
          maxAge: _sec(1),
        ),
        isNull,
      );
      expect(
        viewerAnchoredNow(
          a,
          monotonicNow: _sec(1001),
          wallNowUtc: a.wallAtUtc.add(_sec(2)),
          agreement: Duration.zero,
        ),
        isNull,
      );
    });
  });

  group('ViewerServerClock', () {
    late Duration mono;
    late _Wall wall;
    late ViewerServerClock clock;

    setUp(() {
      mono = _sec(50);
      // 기기 시계가 서버보다 1시간 늦다.
      wall = _Wall(_server.subtract(const Duration(hours: 1)));
      clock = ViewerServerClock(wall: wall, monotonic: () => mono);
    });

    void pass(Duration d) {
      mono += d;
      wall.now = wall.now.add(d);
    }

    test('처음 = 모름(기준점 없음)', () {
      expect(clock.anchor, isNull);
      expect(clock.trustedNowUtc(), isNull);
      expect(clock.monotonicNow(), _sec(50));
    });

    test('응답 하나 → 서버 시각(기기 시계 1시간 늦어도) · 흐름 = 단조 시계', () {
      final Duration sent = clock.monotonicNow();
      pass(const Duration(milliseconds: 400));
      expect(
        clock.observe(
          statusCode: 200,
          dateHeader: _serverDate,
          sentAt: sent,
          receivedAt: clock.monotonicNow(),
        ),
        isTrue,
      );
      final DateTime t0 = _server.add(
        const Duration(seconds: 1, milliseconds: 400),
      );
      expect(clock.trustedNowUtc(), t0);
      expect(clock.anchor!.wallAtUtc, wall.now);
      expect(clock.anchor!.deviceAhead, wall.now.difference(t0));
      pass(const Duration(minutes: 4));
      expect(clock.trustedNowUtc(), t0.add(const Duration(minutes: 4)));
      // 기기 시계 값은 섞이지 않는다.
      expect(clock.trustedNowUtc()!.difference(wall.now).inMinutes, 60);
    });

    test('버린 표본 = 옛 기준점 그대로 · 새 표본 = 바꾼다', () {
      clock.observe(
        statusCode: 200,
        dateHeader: _serverDate,
        sentAt: mono,
        receivedAt: mono,
      );
      final ViewerTimeAnchor first = clock.anchor!;
      pass(_sec(30));
      for (final (int s, String? d, Duration rtt) in <(int, String?, Duration)>[
        (500, _serverDate, Duration.zero),
        (401, _serverDate, Duration.zero),
        (200, null, Duration.zero),
        (200, 'garbage', Duration.zero),
        (200, _serverDate, _sec(6)),
      ]) {
        expect(
          clock.observe(
            statusCode: s,
            dateHeader: d,
            sentAt: mono - rtt,
            receivedAt: mono,
          ),
          isFalse,
        );
        expect(clock.anchor, same(first));
      }
      expect(clock.trustedNowUtc(), _server.add(_sec(31)));
      expect(
        clock.observe(
          statusCode: 200,
          dateHeader: 'Fri, 11 Dec 2026 05:31:00 GMT',
          sentAt: mono,
          receivedAt: mono,
        ),
        isTrue,
      );
      expect(clock.anchor, isNot(same(first)));
      expect(clock.trustedNowUtc(), DateTime.utc(2026, 12, 11, 5, 31, 1));
    });

    test('읽기가 10분 넘게 끊기면 모름 · 다음 응답이 다시 세운다', () {
      clock.observe(
        statusCode: 200,
        dateHeader: _serverDate,
        sentAt: mono,
        receivedAt: mono,
      );
      pass(const Duration(minutes: 10));
      expect(clock.trustedNowUtc(), isNotNull);
      pass(const Duration(milliseconds: 1));
      expect(clock.trustedNowUtc(), isNull);
      clock.observe(
        statusCode: 200,
        dateHeader: 'Fri, 11 Dec 2026 05:40:08 GMT',
        sentAt: mono,
        receivedAt: mono,
      );
      expect(clock.trustedNowUtc(), DateTime.utc(2026, 12, 11, 5, 40, 9));
    });

    test('기기가 잠들었다(벽시계만 흐름) · 시계를 바꿨다 = 모름', () {
      clock.observe(
        statusCode: 200,
        dateHeader: _serverDate,
        sentAt: mono,
        receivedAt: mono,
      );
      wall.now = wall.now.add(const Duration(minutes: 5)); // 단조 0
      expect(clock.trustedNowUtc(), isNull);
      wall.now = wall.now.subtract(const Duration(minutes: 5));
      expect(clock.trustedNowUtc(), isNotNull);
      wall.now = wall.now.subtract(_sec(3)); // 시계를 뒤로
      expect(clock.trustedNowUtc(), isNull);
    });

    test('단조 시계 기본 = Stopwatch(만든 순간부터 흐른다)', () async {
      final ViewerServerClock real = ViewerServerClock(wall: wall);
      final Duration a = real.monotonicNow();
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(real.monotonicNow(), greaterThan(a));
      expect(
        real.observe(
          statusCode: 200,
          dateHeader: _serverDate,
          sentAt: a,
          receivedAt: real.monotonicNow(),
        ),
        isTrue,
      );
      final DateTime t = real.trustedNowUtc()!;
      expect(t.isAfter(_server.add(_sec(1))), isTrue);
      expect(t.isBefore(_server.add(_sec(3))), isTrue);
    });
  });

  group('🆕 R370 까닭 한 줄(426) — notice · noticeChanges', () {
    late Duration mono;
    late _Wall wall;
    late ViewerServerClock clock;

    setUp(() {
      mono = _sec(50);
      wall = _Wall(_server);
      clock = ViewerServerClock(wall: wall, monotonic: () => mono);
    });

    /// 왕복 0 인 응답 하나(신뢰 시각 = `Date` + 1초).
    bool observe([String date = _serverDate]) => clock.observe(
      statusCode: 200,
      dateHeader: date,
      sentAt: mono,
      receivedAt: mono,
    );

    void pass(Duration d) {
      mono += d;
      wall.now = wall.now.add(d);
    }

    test('🔴 모름 셋(기준점 없음 · 10분 넘음 · 잠듦) = 서버 시각 모름 · 기준점 = 말할 것 없음', () {
      expect(clock.notice, same(ViewerClockText.serverTimeUnknown));
      observe();
      expect(clock.notice, isNull);
      pass(kViewerTimeMaxAge);
      expect(clock.notice, isNull);
      pass(const Duration(milliseconds: 1));
      expect(clock.notice, same(ViewerClockText.serverTimeUnknown));
      observe();
      wall.now = wall.now.add(_sec(3)); // 벽시계만 흐름
      expect(clock.trustedNowUtc(), isNull);
      expect(clock.notice, same(ViewerClockText.serverTimeUnknown));
    });

    test('기기 시계 차이 문턱 = kViewerTimeMaxAge(넘을 때만) · 앞 · 뒤 · 시각은 그대로 안다', () {
      final DateTime trusted = _server.add(_sec(1));
      for (final (Duration ahead, ViewerGateNotice? want)
          in <(Duration, ViewerGateNotice?)>[
            (kViewerTimeMaxAge, null),
            (-kViewerTimeMaxAge, null),
            (
              kViewerTimeMaxAge + const Duration(milliseconds: 1),
              ViewerClockText.deviceClockOff,
            ),
            (
              -kViewerTimeMaxAge - const Duration(milliseconds: 1),
              ViewerClockText.deviceClockOff,
            ),
          ]) {
        wall.now = trusted.add(ahead);
        expect(observe(), isTrue);
        expect(clock.anchor!.deviceAhead, ahead);
        expect(clock.notice, same(want), reason: '$ahead');
        expect(clock.trustedNowUtc(), trusted);
      }
    });

    test('모름이 먼저 — 기기 시계가 다른 채로 기한이 넘으면 «서버 시각 모름»', () {
      wall.now = _server.add(const Duration(hours: 2));
      observe();
      expect(clock.notice, same(ViewerClockText.deviceClockOff));
      pass(kViewerTimeMaxAge + const Duration(milliseconds: 1));
      expect(clock.notice, same(ViewerClockText.serverTimeUnknown));
    });

    test(
      'noticeChanges = 새 기준점이 까닭을 바꿀 때만(같은 까닭 · 버린 표본 = 0) · 듣는 이 여럿',
      () async {
        int a = 0;
        int b = 0;
        final StreamSubscription<void> sa = clock.noticeChanges.listen(
          (_) => a++,
        );
        final StreamSubscription<void> sb = clock.noticeChanges.listen(
          (_) => b++,
        );
        Future<void> settled() => Future<void>.delayed(Duration.zero);

        expect(observe('garbage'), isFalse);
        await settled();
        expect(a, 0, reason: '버린 표본');
        observe();
        await settled();
        expect(a, 1, reason: '모름 → 없음');
        observe();
        await settled();
        expect(a, 1, reason: '없음 → 없음');
        wall.now = wall.now.add(const Duration(hours: 1));
        await settled();
        expect(a, 1, reason: '모름이 되는 순간 = 알리지 않는다(주기 몫)');
        observe();
        await settled();
        expect(a, 2, reason: '모름 → 기기 시계 차이');
        observe();
        await settled();
        expect(a, 2);
        wall.now = _server;
        observe();
        await settled();
        expect(a, 3, reason: '모름 → 없음');
        expect(b, 3);
        await sa.cancel();
        observe();
        wall.now = wall.now.add(const Duration(hours: 1));
        observe();
        await settled();
        expect(a, 3, reason: '그만 들음');
        expect(b, 4);
        await sb.cancel();
        // 듣는 이가 없어도 던지지 않는다.
        wall.now = _server;
        expect(observe(), isTrue);
      },
    );
  });

  group('ViewerFreshnessClock — 화면 시계 칸', () {
    late Duration mono;
    late _Wall wall;
    late ViewerServerClock source;

    setUp(() {
      mono = Duration.zero;
      wall = _Wall(_server.add(const Duration(hours: 2))); // 기기가 2시간 빠르다
      source = ViewerServerClock(wall: wall, monotonic: () => mono);
    });

    AsOf asOf(DateTime observedAt, Duration staleAfter) => AsOf(
      observedAt: observedAt,
      tradeDate: const TradeDate('2026-12-11'),
      source: AsOfSource.supabaseMirror,
      staleAfter: staleAfter,
      label: 'L',
    );

    bool stale(Clock c, AsOf a) =>
        a.observedAt.add(a.staleAfter).isBefore(c.nowUtc());

    test('모름 = unknownNowUtc · 모든 신선도 비교가 «오래됨»(닫힌 쪽)', () {
      final ViewerFreshnessClock c = ViewerFreshnessClock(source);
      expect(c.source, same(source));
      expect(c.nowUtc(), ViewerFreshnessClock.unknownNowUtc);
      expect(
        ViewerFreshnessClock.unknownNowUtc,
        DateTime.utc(9999, 12, 31, 23, 59, 59),
      );
      expect(ViewerFreshnessClock.unknownNowUtc.isUtc, isTrue);
      // 방금 만든 값 · 기한이 아주 긴 값도 오래됨.
      expect(stale(c, asOf(_server, const Duration(minutes: 5))), isTrue);
      expect(stale(c, asOf(_server, const Duration(days: 3650))), isTrue);
    });

    test('기준점이 서면 서버 시각 — 기기 시계가 빨라도 «멈춤» 거짓 경보 0', () {
      final ViewerFreshnessClock c = ViewerFreshnessClock(source);
      source.observe(
        statusCode: 200,
        dateHeader: _serverDate,
        sentAt: mono,
        receivedAt: mono,
      );
      expect(c.nowUtc(), _server.add(_sec(1)));
      // 4분 전에 만든 5분짜리 값 = 아직 신선(기기 시계로는 2시간 낡음).
      final AsOf fresh = asOf(
        _server.subtract(const Duration(minutes: 4)),
        const Duration(minutes: 5),
      );
      expect(stale(c, fresh), isFalse);
      expect(stale(const _Fixed(), fresh), isTrue); // 기기 시계 그대로면 거짓 경보
      mono += const Duration(minutes: 2);
      wall.now = wall.now.add(const Duration(minutes: 2));
      expect(stale(c, fresh), isTrue);
    });

    test('기기 시계가 늦어도 멈춘 엔진을 «도는 중»으로 보지 않는다', () {
      wall.now = _server.subtract(const Duration(hours: 3));
      final ViewerFreshnessClock c = ViewerFreshnessClock(
        ViewerServerClock(wall: wall, monotonic: () => mono),
      );
      c.source.observe(
        statusCode: 200,
        dateHeader: _serverDate,
        sentAt: mono,
        receivedAt: mono,
      );
      // 1시간 전 값 · 5분 기한 = 오래됨(기기 시계로는 미래 값이라 신선).
      final AsOf old = asOf(
        _server.subtract(const Duration(hours: 1)),
        const Duration(minutes: 5),
      );
      expect(stale(c, old), isTrue);
    });
  });

  group('ViewerRest → 신뢰 시각(받은 응답마다)', () {
    late Duration mono;
    late _Wall wall;
    late ViewerServerClock clock;

    setUp(() {
      mono = _sec(10);
      wall = _Wall(DateTime.utc(2026, 12, 11, 1, 0)); // 서버보다 4시간 30분 남짓 늦다
      clock = ViewerServerClock(wall: wall, monotonic: () => mono);
    });

    http.Response rows({int status = 200, String? date = _serverDate}) =>
        http.Response(
          '[]',
          status,
          headers: <String, String>{'content-range': '*/0', 'date': ?date},
        );

    test('2xx 응답의 Date → 기준점(왕복 = 보내기 → 본문 받음)', () async {
      final ViewerRest rest = ViewerRest(
        MockClient((http.Request r) async {
          mono += const Duration(milliseconds: 300);
          return rows();
        }),
        FakeSession(),
        serverClock: clock,
      );
      final ViewerRestResult r = await rest.select('rm_config_view', const {});
      expect(r.statusCode, 200);
      expect(
        clock.trustedNowUtc(),
        _server.add(const Duration(seconds: 1, milliseconds: 300)),
      );
      expect(clock.anchor!.monotonicAt, mono);
    });

    test('세션 · 토큰을 기다린 시간은 왕복에 넣지 않는다', () async {
      final ViewerRest rest = ViewerRest(
        MockClient((http.Request r) async {
          mono += const Duration(milliseconds: 100);
          return rows();
        }),
        _SlowSession((Duration d) => mono += d, _sec(30)),
        serverClock: clock,
      );
      await rest.select('rm_config_view', const {});
      expect(
        clock.trustedNowUtc(),
        _server.add(const Duration(seconds: 1, milliseconds: 100)),
      );
    });

    test('2xx 아님 · Date 없음 · 느린 왕복 = 재지 않는다', () async {
      int i = 0;
      final List<http.Response Function()> answers = <http.Response Function()>[
        () => rows(status: 500),
        () => rows(status: 404),
        () => rows(date: null),
        () {
          mono += _sec(6);
          return rows();
        },
      ];
      final ViewerRest rest = ViewerRest(
        MockClient((http.Request r) async => answers[i++]()),
        FakeSession(),
        serverClock: clock,
      );
      for (int k = 0; k < answers.length; k++) {
        await rest.select('rm_config_view', const {});
        expect(clock.anchor, isNull, reason: '$k');
      }
      expect(clock.trustedNowUtc(), isNull);
    });

    test('401 → 새 토큰으로 한 번 더 · 두 번째(200)가 기준점을 세운다', () async {
      int calls = 0;
      final ViewerRest rest = ViewerRest(
        MockClient((http.Request r) async {
          calls++;
          return calls == 1
              ? rows(status: 401, date: 'Fri, 11 Dec 2026 05:00:00 GMT')
              : rows();
        }),
        FakeSession(),
        serverClock: clock,
      );
      await rest.select('rm_config_view', const {});
      expect(calls, 2);
      expect(clock.trustedNowUtc(), _server.add(_sec(1)));
    });

    test('넣기 · RPC 의 2xx 도 같은 길', () async {
      final ViewerRest rest = ViewerRest(
        MockClient((http.Request r) async => rows(status: 201)),
        FakeSession(),
        serverClock: clock,
      );
      await rest.insert('command_inbox', const <String, Object?>{'a': 1});
      expect(clock.trustedNowUtc(), _server.add(_sec(1)));
    });

    test('상한을 넘겨 끊긴 요청 = 재지 않는다', () async {
      final ViewerRest rest = ViewerRest(
        MockClient((http.Request r) => Completer<http.Response>().future),
        FakeSession(),
        timeout: const Duration(milliseconds: 20),
        serverClock: clock,
      );
      final ViewerRestResult r = await rest.select('rm_config_view', const {});
      expect(r.failure, ViewerRestFailure.network);
      expect(clock.anchor, isNull);
    });

    test('신뢰 시각 없음(기본) = 전과 같다', () async {
      final ViewerRest rest = ViewerRest(
        MockClient((http.Request r) async => rows()),
        FakeSession(),
      );
      final ViewerRestResult r = await rest.select('rm_config_view', const {});
      expect(r.statusCode, 200);
    });
  });
}

Duration _sec(int s) => Duration(seconds: s);

/// 기기 시계(2시간 빠름)를 그대로 쓴 옛 칸 — 비교용.
final class _Fixed implements Clock {
  const _Fixed();

  @override
  DateTime nowUtc() => DateTime.utc(2026, 12, 11, 7, 30, 7);
}
