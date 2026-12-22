// 🆕 R351(설계 13 §8 R351 · 01 §8 미결 392) — 뷰어 신뢰 시각: 읽기 응답 `Date` 기준점 + 단조 시계.
//
// 🔵 운영 폰 E11k-a(core `AnchoredTrustedClock` · data_sync `SupabaseServerTime` · 13 §8 R197 T2~T4)와 같은 판정 · 같은 수치
//    (왕복 5초 · 기한 10분 · 두 시계 어긋남 2초). 뷰어는 엔진(core)을 import 하지 못하므로(경계 [8]) 같은 규칙을 이 파일에 따로 둔다.
// 🔵 기준점 = 뷰어가 이미 15초마다 받는 읽기 응답의 HTTP `Date` 머리(RFC 9110 §6.6.1 · 초 내림) — 시각만 재는 요청을 따로 보내지
//    않는다. 2xx 응답 · `ViewerRest` 가 보낸 곳(페어링이 정한 `https://<ref>.supabase.co` — 꼴 검사 = 페어링 때)만.
// 🔴 운영 폰 T1(주인이 바꿀 수 있는 RPC 를 시각 원천으로 쓰지 않는다)과 다른 점: 읽기 응답 머리는 주인이 PostgREST 설정
//    (`db-pre-request` · `response.headers`)으로 이론상 덧쓸 수 있다 → 이 시각은 **화면의 신선도 표시**에만 쓴다. 뷰어에는 마찰 ·
//    기한 판정이 없다(카운트다운 · 경과 = 엔진 문자열 · 01 §1-3).
// 🔴 판정 차례(하나라도 걸리면 모름 = null — 운영 폰과 같다):
//    ① 기준점 없음(아직 못 잼 · 프로세스가 새로 떴다 — 기준점은 메모리에만 있다)
//    ② 기준점이 [kViewerTimeMaxAge] 보다 낡음(단조 시계 기준 — 읽기가 그만큼 끊겼다)
//    ③ 그 사이 벽시계 경과 ↔ 단조 시계 경과가 [kViewerTimeClockAgreement] 넘게 어긋남(기기가 잠들었다 · 시계를 바꿨다)
// 🔴 잴 때: 왕복이 [kViewerTimeMaxRoundTrip] 넘음 · 2xx 아님 · `Date` 가 IMF-fixdate 꼴 아님 = 버린다(옛 기준점은 그대로 — ②③ 이 낡힌다).
// 🔵 기준점 = 받은 순간 서버 시각의 **상한**(`Date` + 1초 + 왕복) — 운영 폰(하한)과 방향이 반대다: 신선도의 닫힌 쪽은 «오래됨»이라
//    틀려도 더 낡아 보이는 쪽으로만 틀린다(많아야 1초 + 왕복).
// 🔵 기기 시계가 서버와 얼마나 다르든 기준점이 서 있으면 서버 시각으로 본다 — 차이 자체는 신선도 판정 조건이 아니다(392 결정).
// 🆕 R370(01 §8 미결 426 · 계약 v1.52 `ViewerClockText`) 까닭 한 줄([ViewerServerClock.notice]) — 모름 → «서버 시각 모름» · 기준점이
//    선 채로 기기 시계 차이가 [kViewerTimeMaxAge] 를 넘음 → «기기 시계 차이» · 그 밖 = null. 🔴 판정을 바꾸지 않는다(말하기만).
//    기준점은 읽기 응답이 세우므로 갈래가 바뀐 순간을 화면이 모른다 → [ViewerServerClock.noticeChanges] 가 알린다.
// 🔴 모름 → 화면 시계 칸([ViewerFreshnessClock])은 «모든 신선도 비교가 오래됨»인 값을 준다 — 기존 글자(«오래된 데이터» 배너)로 닫힌 쪽.

import 'dart:async';

import 'package:domain_contracts/domain_contracts.dart'
    show Clock, ViewerClockText, ViewerGateNotice;

/// 잰 표본을 받아 주는 왕복 상한 — 넘으면 그 표본을 버린다(운영 폰 R197 T2 와 같은 값).
const Duration kViewerTimeMaxRoundTrip = Duration(seconds: 5);

/// 기준점을 믿는 기한(단조 시계 기준 · R197 T3 와 같은 값 · 읽기 주기 15초의 40배) · 🆕 R370 «기기 시계 차이» 한 줄의 문턱도 이 값이다
/// (새 수치 0 · 01 §8 미결 426).
const Duration kViewerTimeMaxAge = Duration(minutes: 10);

/// 벽시계 경과 ↔ 단조 시계 경과의 허용 어긋남(R197 T4 와 같은 값).
const Duration kViewerTimeClockAgreement = Duration(seconds: 2);

/// 서버 시각 기준점 — 받은 순간 서버 시각의 상한 + 그 순간의 단조 · 벽시계 읽음.
final class ViewerTimeAnchor {
  /// 만든다.
  ViewerTimeAnchor({
    required DateTime serverUtc,
    required this.monotonicAt,
    required DateTime wallAtUtc,
  }) : serverUtc = serverUtc.toUtc(),
       wallAtUtc = wallAtUtc.toUtc();

  /// 받은 순간의 서버 시각(상한 — `Date` + 1초 + 왕복).
  final DateTime serverUtc;

  /// 받은 순간의 단조 시계 읽음.
  final Duration monotonicAt;

  /// 받은 순간의 벽시계(감시값).
  final DateTime wallAtUtc;

  /// 받은 순간 기기 시계가 서버보다 앞선 만큼(음수 = 늦다) — 신선도 판정에 쓰지 않는다 · 🆕 R370 까닭 한 줄
  /// ([ViewerServerClock.notice])만 본다. 서버 시각이 상한이라 많아야 1초 + 왕복만큼 늦어 보인다.
  Duration get deviceAhead => wallAtUtc.difference(serverUtc);
}

const List<String> _kDays = <String>[
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun',
];

const List<String> _kMonths = <String>[
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

final RegExp _kImfFixdate = RegExp(
  r'^([A-Z][a-z]{2}), (\d{2}) ([A-Z][a-z]{2}) (\d{4}) (\d{2}):(\d{2}):(\d{2}) GMT$',
);

/// HTTP `Date` 머리(IMF-fixdate · RFC 9110 §5.6.7 `Sun, 06 Nov 1994 08:49:37 GMT`) → UTC · 꼴이 아니면 null.
///
/// 🔴 서버는 IMF-fixdate 만 보내야 한다(RFC 9110 §5.6.7) — 옛 꼴(RFC 850 · asctime)은 받지 않는다 · 요일 · 날짜가 맞지 않거나
/// 넘치는 값(2월 30일 · 25시 · 윤초 60초)도 받지 않는다(모름 쪽). `dart:io` `HttpDate` 를 쓰지 않는다 — 이 패키지는 순수 Dart.
DateTime? viewerHttpDateUtc(String? header) {
  if (header == null) return null;
  final RegExpMatch? m = _kImfFixdate.firstMatch(header);
  if (m == null) return null;
  final int weekday = _kDays.indexOf(m.group(1)!) + 1;
  final int month = _kMonths.indexOf(m.group(3)!) + 1;
  if (weekday == 0 || month == 0) return null;
  final int day = int.parse(m.group(2)!);
  final int year = int.parse(m.group(4)!);
  final int hour = int.parse(m.group(5)!);
  final int minute = int.parse(m.group(6)!);
  final int second = int.parse(m.group(7)!);
  // 시 · 분 · 초는 범위로 거른다(윤초 60 = 거름 — 그 한 번 닻이 없을 뿐 · 닫힌 쪽).
  if (hour > 23 || minute > 59 || second > 59) return null;
  final DateTime t = DateTime.utc(year, month, day, hour, minute, second);
  // 그 달에 없는 날(0일 · 2월 30일 등)은 `DateTime` 이 다른 달로 넘긴다 — 달 · 요일을 되읽어 같아야 꼴이다.
  if (t.month != month || t.weekday != weekday) return null;
  return t;
}

/// 응답 하나 → 기준점(순수) — 2xx 아님 · `Date` 꼴 아님 · 왕복이 거꾸로 · [maxRoundTrip] 넘음 = null.
ViewerTimeAnchor? viewerTimeAnchorOf({
  required int statusCode,
  required String? dateHeader,
  required Duration sentAt,
  required Duration receivedAt,
  required DateTime wallAtUtc,
  Duration maxRoundTrip = kViewerTimeMaxRoundTrip,
}) {
  if (statusCode < 200 || statusCode > 299) return null;
  final DateTime? date = viewerHttpDateUtc(dateHeader);
  if (date == null) return null;
  final Duration roundTrip = receivedAt - sentAt;
  if (roundTrip.isNegative || roundTrip > maxRoundTrip) return null;
  return ViewerTimeAnchor(
    // 서버가 찍은 때 ∈ [보낸 때, 받은 때] · 초 내림 → 받은 순간 서버 시각 < `Date` + 1초 + 왕복.
    serverUtc: date.add(const Duration(seconds: 1)).add(roundTrip),
    monotonicAt: receivedAt,
    wallAtUtc: wallAtUtc,
  );
}

/// 기준점 → 지금(순수) — 판정 ①②③ 중 하나라도 걸리면 null(이 파일 머리).
DateTime? viewerAnchoredNow(
  ViewerTimeAnchor? anchor, {
  required Duration monotonicNow,
  required DateTime wallNowUtc,
  Duration maxAge = kViewerTimeMaxAge,
  Duration agreement = kViewerTimeClockAgreement,
}) {
  if (anchor == null) return null;
  final Duration mono = monotonicNow - anchor.monotonicAt;
  if (mono.isNegative || mono > maxAge) return null;
  final Duration wall = wallNowUtc.toUtc().difference(anchor.wallAtUtc);
  if ((wall - mono).abs() > agreement) return null;
  return anchor.serverUtc.add(mono);
}

/// 🆕 뷰어 신뢰 시각 — 읽기 응답 `Date` 기준점 + 단조 시계(이 파일 머리).
///
/// [observe] = `ViewerRest` 가 응답마다 부른다(새 기준점이 서면 바꾼다) · [trustedNowUtc] = 동기 판정만.
final class ViewerServerClock {
  /// 만든다 — [wall] = 기기 벽시계(감시값 · 시각 원천 아님) · [monotonic] = 단조 시계(기본 = 이 객체가 만든 `Stopwatch`).
  /// 왕복 · 기한 · 어긋남 상한 = `kViewerTime*` 고정(운영 폰 E11k-a 와 같은 값 · 객체마다 바꾸는 칸 0).
  ViewerServerClock({required this._wall, Duration Function()? monotonic})
    : _monotonic = monotonic ?? _stopwatch();

  final Clock _wall;
  final Duration Function() _monotonic;

  ViewerTimeAnchor? _anchor;

  // 앱과 함께 산다(닫지 않는다 — 듣는 이가 없으면 아무 일도 없다).
  final StreamController<void> _noticeChanges =
      StreamController<void>.broadcast();

  static Duration Function() _stopwatch() {
    final Stopwatch s = Stopwatch()..start();
    return () => s.elapsed;
  }

  /// 지금 기준점(시험 · 진단용 · 없음 = null).
  ViewerTimeAnchor? get anchor => _anchor;

  /// 단조 시계 읽음 — 보내기 전 · 받은 뒤에 `ViewerRest` 가 읽는다.
  Duration monotonicNow() => _monotonic();

  /// 신뢰할 수 있는 지금(UTC) — 모르면 null.
  DateTime? trustedNowUtc() => viewerAnchoredNow(
    _anchor,
    monotonicNow: _monotonic(),
    wallNowUtc: _wall.nowUtc(),
  );

  /// 🆕 R370(01 §8 미결 426) 지금 시각의 까닭 한 줄(계약 글자) — 모름 = «서버 시각 모름» · 기준점이 선 채로 기기 시계가
  /// [kViewerTimeMaxAge] 넘게 다름(앞 · 뒤) = «기기 시계 차이» · 그 밖 = null(말할 것 없음).
  ViewerGateNotice? get notice {
    if (trustedNowUtc() == null) return ViewerClockText.serverTimeUnknown;
    return _anchor!.deviceAhead.abs() > kViewerTimeMaxAge
        ? ViewerClockText.deviceClockOff
        : null;
  }

  /// 🆕 R370 새 기준점이 [notice] 를 바꾼 순간(모름이 풀림 · 기기 시계 차이가 생김 · 사라짐) — 값은 없다(듣는 쪽이 [notice] 를 다시 본다).
  /// 🔵 모름이 **되는** 순간은 알리지 않는다 — 사건이 아니라 시간이 흐른 것이다(화면 시계의 주기 몫).
  Stream<void> get noticeChanges => _noticeChanges.stream;

  /// 응답 하나를 본다 — 새 기준점을 세웠으면 true · 🔴 던지지 않는다 · 버린 표본 = 옛 기준점 그대로.
  bool observe({
    required int statusCode,
    required String? dateHeader,
    required Duration sentAt,
    required Duration receivedAt,
  }) {
    final ViewerTimeAnchor? next = viewerTimeAnchorOf(
      statusCode: statusCode,
      dateHeader: dateHeader,
      sentAt: sentAt,
      receivedAt: receivedAt,
      wallAtUtc: _wall.nowUtc(),
    );
    if (next == null) return false;
    final ViewerGateNotice? before = notice;
    _anchor = next;
    if (!identical(notice, before)) _noticeChanges.add(null);
    return true;
  }
}

/// 🆕 화면 시계 칸(`Clock`) — 신뢰 시각 · 🔴 모름 = [unknownNowUtc](모든 신선도 비교 `observedAt + staleAfter < now` 가 «오래됨»).
///
/// 🔴 뷰어 화면은 이 칸을 신선도 비교에만 쓴다(01 §1-3 ① — 시각을 그리지 않는다 · 카운트다운 = 엔진 문자열). 명령 페이로드의 관측
/// 시각(01 §1-3 ② · 성과 탐색 `viewedAt`)에 이 칸을 넣지 않는다 — 그 화면은 뷰어에 등록 0(01 §8 미결 394 · 열 때 따로 정한다).
final class ViewerFreshnessClock implements Clock {
  /// 만든다.
  const ViewerFreshnessClock(this.source);

  /// 신뢰 시각.
  final ViewerServerClock source;

  /// 모를 때의 «지금» — 어떤 읽기 모델 값보다 뒤(9999-12-31 23:59:59 UTC).
  static final DateTime unknownNowUtc = DateTime.utc(9999, 12, 31, 23, 59, 59);

  @override
  DateTime nowUtc() => source.trustedNowUtc() ?? unknownNowUtc;
}
