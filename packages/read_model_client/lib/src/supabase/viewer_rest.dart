// 🆕 R277(설계 13 §8 R277 VC1 · VC2 · 01 §1-1 «Supabase 순수 Dart 클라이언트(지도 D2 · E11l2 · E11m 때)») — 뷰어 PostgREST 얇은 호출기.
//
// 🔵 꼴 = data_sync `SupabaseCommandOpen` · `SupabaseDeviceLedger` 와 같다 — `http` 하나 · 머리 = 공개 키 `apikey` +
//    `Authorization: Bearer <접근 토큰>` · 401 · 403 = 토큰을 새로 받아 **한 번만** 더 · 그 밖 상태 = 부르는 쪽이 가른다.
// 🔴 이 호출기는 상태 코드로 계약 코드를 짓지 않는다(01 §50 K365) — 받은 상태 · 본문을 그대로 돌려준다.
// 🔴 토큰 · 주소 · 키 · 본문(행 값)은 어떤 문자열(toString · 오류)에도 나오지 않는다.
// 🔴 실 프로젝트 호출 = 조립 앱이 실제 `http.Client` 를 넣을 때뿐 — 시험 = `MockClient`(가짜 HTTP).
// 🆕 R345(01 §8 미결 288 ⓒ) 상한을 넘긴 요청은 끊는다(`AbortableRequest`) — 조립 앱 클라이언트의 연결 · 유휴 상한에 기대지 않는다.
// 🆕 R351(01 §8 미결 392) 받은 응답마다 `Date` 머리 · 왕복을 신뢰 시각([ViewerServerClock])에 넘긴다 — 시각만 재는 요청은 따로 없다.

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'viewer_server_clock.dart';
import 'viewer_session.dart';

/// 서버에 닿지 못한 까닭.
enum ViewerRestFailure {
  /// 주소 · 공개 키 없음(페어링 전 · 보관 실패).
  notPaired,

  /// 접근 토큰 없음(세션 없음 · 끝남 — 다시 페어링).
  notSignedIn,

  /// 망 · 시간 초과 · 🆕 R298 세션이 지금은 못 준다(던짐 · 상한 — 보관소 · 인증 서버 · 조치가 같다: 잠시 뒤 다시 · «페어링 전» · «세션 없음»은
  /// 세션이 null 을 준 것만) · 🆕 R298 그 사이 다시 페어링됨(새 토큰을 옛 주소로 보내지 않고 옛 페어링의 읽기 응답을 쓰지 않는다).
  network,
}

/// 한 번의 호출 결과 — 🔴 본문 = 행 값(기록 금지 · [toString] 에 0).
final class ViewerRestResult {
  /// 응답을 받았다.
  const ViewerRestResult.response(
    int this.statusCode,
    String this.body, {
    this.contentRange,
  }) : failure = null;

  /// 서버에 닿지 못했다.
  const ViewerRestResult.failed(ViewerRestFailure this.failure)
    : statusCode = null,
      body = null,
      contentRange = null;

  /// HTTP 상태(응답을 받았을 때).
  final int? statusCode;

  /// 본문(응답을 받았을 때).
  final String? body;

  /// 🆕 R294 `Content-Range` 머리(응답에 있을 때 · `0-24/3573` 꼴) — 행 값이 아니다(자리 · 전체 개수).
  final String? contentRange;

  /// 닿지 못한 까닭.
  final ViewerRestFailure? failure;

  /// 본문 = 객체 배열이면 행 · 아니면 null(한 행이라도 객체가 아니면 전부 버린다).
  List<Map<String, Object?>>? get rows {
    final String? text = body;
    if (text == null) return null;
    Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException {
      return null;
    }
    if (decoded is! List) return null;
    final List<Map<String, Object?>> out = <Map<String, Object?>>[];
    for (final Object? row in decoded) {
      if (row is! Map<String, Object?>) return null;
      out.add(row);
    }
    return out;
  }

  @override
  String toString() => failure != null
      ? 'ViewerRestResult.failed(${failure!.name})'
      : 'ViewerRestResult($statusCode)';
}

/// 뷰어 PostgREST 호출기.
final class ViewerRest {
  /// 만든다 — [http] = 조립 앱이 넣는 클라이언트(시험 = `MockClient`) · [session] = 페어링 세션 · 🆕 R351 [serverClock] = 받은
  /// 응답의 `Date` 로 기준점을 세울 신뢰 시각(없음 = 재지 않는다).
  ViewerRest(
    this._http,
    this._session, {
    this.timeout = const Duration(seconds: 20),
    this._serverClock,
  });

  final http.Client _http;
  final ViewerSession _session;
  final ViewerServerClock? _serverClock;

  /// 이 호출기의 세션(기기 id 를 읽는 창구가 같은 세션을 쓰게).
  ViewerSession get session => _session;

  /// 한 번의 상한.
  final Duration timeout;

  /// `GET /rest/v1/<table>?<query>` — [query] = PostgREST 꼴(`col=eq.값` · `select=a,b`) · 🆕 R294 [prefer] = `Prefer` 머리
  /// (`count=exact` — 전체 개수를 [ViewerRestResult.contentRange] 로 받는다) · [refreshOnForbidden] = 403 에도 토큰을 새로 받아
  /// 한 번 더(기본) — 주기로 읽는 쪽은 «새로 받아도 403»을 본 뒤 끈다(권한이 없는 표를 읽을 때마다 토큰을 새로 받지 않게).
  Future<ViewerRestResult> select(
    String table,
    Map<String, String> query, {
    String? prefer,
    bool refreshOnForbidden = true,
  }) => _send(
    <String>['rest', 'v1', table],
    query: query,
    prefer: prefer,
    refreshOnForbidden: refreshOnForbidden,
  );

  /// `POST /rest/v1/<table>` 한 행 넣기 — `Prefer: return=representation`(넣은 행을 돌려받는다 · RLS select 정책이 통과시킬 때).
  Future<ViewerRestResult> insert(String table, Map<String, Object?> row) =>
      _send(
        <String>['rest', 'v1', table],
        body: jsonEncode(row),
        prefer: 'return=representation',
      );

  /// `POST /rest/v1/rpc/<name>` — 인자 = 계약 이름.
  Future<ViewerRestResult> rpc(String name, Map<String, Object?> args) =>
      _send(<String>['rest', 'v1', 'rpc', name], body: jsonEncode(args));

  Future<ViewerRestResult> _send(
    List<String> path, {
    Map<String, String>? query,
    String? body,
    String? prefer,
    bool refreshOnForbidden = true,
  }) async {
    final ViewerEndpoint? ep;
    try {
      // 🆕 R294 세션도 같은 상한 — 보관소 · 새로고침이 끝나지 않으면 주기 읽기가 오류도 없이 영영 멎는다.
      ep = await _session.endpoint().timeout(timeout);
    } on Object {
      return const ViewerRestResult.failed(ViewerRestFailure.network);
    }
    if (ep == null) {
      return const ViewerRestResult.failed(ViewerRestFailure.notPaired);
    }
    final Uri uri = ep.base.replace(
      pathSegments: path,
      queryParameters: query == null || query.isEmpty ? null : query,
    );
    (String?, ViewerRestFailure?) token = await _token(ep);
    if (token.$1 == null) return ViewerRestResult.failed(token.$2!);
    http.Response? r = await _once(
      uri,
      ep.publishableKey,
      token.$1!,
      body,
      prefer,
    );
    if (r != null &&
        (r.statusCode == 401 || (r.statusCode == 403 && refreshOnForbidden))) {
      token = await _token(ep, forceRefresh: true);
      if (token.$1 == null) return ViewerRestResult.failed(token.$2!);
      r = await _once(uri, ep.publishableKey, token.$1!, body, prefer);
    }
    // 🆕 R298 읽는 사이 다시 페어링됐으면 옛 페어링의 응답이다(옛 기기의 0행을 새 기기의 «없음»으로 읽지 않게) · 넣기(POST)는 이미 닿았으니
    //    결과를 그대로 준다.
    if (r == null || (body == null && !await _still(ep))) {
      return const ViewerRestResult.failed(ViewerRestFailure.network);
    }
    // 🔴 JSON = 늘 UTF-8(RFC 8259 §8.1) — `Response.body` 는 머리에 charset 이 없으면 latin1 로 풀어 한글 엔진 글자가 깨진다(시험 실측).
    String text;
    try {
      text = utf8.decode(r.bodyBytes);
    } on FormatException {
      text = ''; // UTF-8 아님 = 꼴 아님(행 null).
    }
    return ViewerRestResult.response(
      r.statusCode,
      text,
      contentRange: r.headers['content-range'],
    );
  }

  /// 접근 토큰(없으면 까닭).
  Future<(String?, ViewerRestFailure?)> _token(
    ViewerEndpoint ep, {
    bool forceRefresh = false,
  }) async {
    try {
      final String? t = await _session
          .accessToken(forceRefresh: forceRefresh)
          .timeout(timeout);
      if (t == null || t.isEmpty) return (null, ViewerRestFailure.notSignedIn);
      // 🆕 R298 토큰을 받는 사이 다시 페어링됐으면 [ep] 는 옛 주소다 — 새 토큰을 그리로 보내지 않는다.
      if (!await _still(ep)) return (null, ViewerRestFailure.network);
      return (t, null);
    } on Object {
      return (null, ViewerRestFailure.network);
    }
  }

  /// 🆕 R298 아직 같은 페어링인가(포트 — 한 페어링이면 같은 객체).
  Future<bool> _still(ViewerEndpoint ep) async {
    try {
      return identical(await _session.endpoint().timeout(timeout), ep);
    } on Object {
      return false;
    }
  }

  /// 한 번 보낸다 — 응답을 받지 못했으면 null.
  ///
  /// 🆕 R345(01 §8 미결 288 ⓒ) 상한을 넘긴 요청은 **끊는다**(`abortTrigger`) — 시간 초과는 기다림만 그만둘 뿐 요청을 끊지 않아, 망이
  /// 멎은 동안 주기 읽기가 버린 요청(소켓)이 쌓인다. 끊는 요청은 `http` 가 주는 꼴이라 조립 앱이 어떤 클라이언트를 넣어도(시험 =
  /// `MockClient` 는 신호를 버린다) 같고, 클라이언트의 연결 · 유휴 상한에 기대지 않는다. 본문까지 받아야 «받았다»다(머리만 오고 본문이
  /// 멎어도 끊는다). 🔴 넣기(POST)를 끊어도 서버에 이미 닿았을 수 있다 — 결과 = 닿지 못함 그대로(앞과 같다 · 다시 보낼지는 부르는 쪽).
  /// 🔴 넘겨 주기(redirect)를 따르지 않는다 — 토큰 · 공개 키를 다른 곳으로 옮겨 싣지 않는다(새로고침 · 페어링 요청과 같다 · PostgREST 는
  /// 넘겨 주지 않는다 · 받은 3xx = 그 상태 그대로).
  Future<http.Response?> _once(
    Uri uri,
    String key,
    String token,
    String? body,
    String? prefer,
  ) async {
    // 🔴 sync — 끊는 신호가 다음 요청(401 뒤 새 토큰으로 한 번 더)보다 먼저 닿는다.
    final Completer<void> abort = Completer<void>.sync();
    final http.AbortableRequest request =
        http.AbortableRequest(
            body == null ? 'GET' : 'POST',
            uri,
            abortTrigger: abort.future,
          )
          ..followRedirects = false
          ..headers.addAll(<String, String>{
            'apikey': key,
            'authorization': 'Bearer $token',
            'content-type': 'application/json',
            'prefer': ?prefer,
          });
    // 머리 다음에 글자 본문 — `http.post` 가 짓던 것과 같은 길(UTF-8 · 내용 형 꼴은 `http` 판이 정한다).
    if (body != null) request.body = body;
    final ViewerServerClock? clock = _serverClock;
    // 🆕 R351 왕복 = 이 한 번(보내기 직전 → 본문까지 받은 뒤) — 세션 · 토큰을 기다린 시간은 넣지 않는다.
    final Duration? sentAt = clock?.monotonicNow();
    try {
      final http.Response r = await () async {
        return http.Response.fromStream(await _http.send(request));
      }().timeout(timeout);
      if (clock != null && sentAt != null) {
        clock.observe(
          statusCode: r.statusCode,
          dateHeader: r.headers['date'],
          sentAt: sentAt,
          receivedAt: clock.monotonicNow(),
        );
      }
      return r;
    } on TimeoutException {
      abort.complete();
      return null;
    } on Exception {
      return null;
    }
  }
}
