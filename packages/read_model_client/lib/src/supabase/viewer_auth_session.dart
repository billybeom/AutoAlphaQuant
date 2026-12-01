// 🆕 R298(설계 13 §8 R298 · R272 Y8 · 01 §8 미결 247 · 288 ⓐⓑ) — 뷰어 세션 구현(E11m-c 첫 조각): 새로고침 토큰 회전 · 보관.
//
// 🔵 GoTrue 새로고침 = `POST /auth/v1/token?grant_type=refresh_token` {refresh_token}(공개 키 `apikey` 머리 · `http` 하나) — 운영 폰
//    `SupabaseAuth`(data_sync)와 같은 창구 · 같은 값(상한 10초 · 만료 5분 앞). 뷰어에는 로그인 · 비밀번호 · 로그아웃이 없다(04 §9-7 — QR 만).
// 🔴 새로고침은 **동시에 하나만**(288 ⓐ) — 새로고침 토큰은 한 번 쓰면 바뀐다. 같은 토큰을 겹쳐 쓰면 서버가 재사용으로 보고 세션을 끊는다 →
//    뒤에 온 부름은 앞 결과를 함께 받는다. 상한을 넘긴 요청은 **끊고**(`abortTrigger`) 나서야 다음을 보낸다.
// 🔴 **새로고침은 늘 «보관소에 쓴 것을 아는» 토큰으로 묻는다**(메모리의 새 토큰이 아니라). 새 토큰을 아직 못 썼으면 보관한 토큰은 지금 토큰의
//    **부모**다 — GoTrue 는 부모를 받으면 회전 없이 지금 토큰을 다시 준다(응답을 잃은 클라이언트 예외). 그래서 보관소가 못 쓰든 · 쓰는 중에 앱이
//    죽든 · 응답이 사라지든 보관한 토큰은 서버보다 **한 세대 넘게 뒤지지 않는다**(두 세대 뒤진 토큰을 쓰면 서버가 세션을 끊는다). 쓰기를 기다리지
//    않아도 되므로 멎은 보관소가 토큰을 막지 않는다. 못 쓴 것은 다음 부름이 다시 쓴다.
//    🔵 예외는 부모의 행이 남아 있는 동안이다(GoTrue 는 쓰인 토큰의 행을 나중에 지운다) — 물은 토큰이 «없다»면 더 새것으로 한 번 더 묻는다.
// 🔴 **답을 받지 못한 토큰은 답을 받을 때까지 그 토큰으로만 묻는다** — 끊은 요청도 나중에 서버에 닿을 수 있다. 그 사이 자식으로 물어 회전하면
//    늦게 닿은 그 요청이 두 세대 뒤진 토큰이 된다. 같은 토큰으로 물으면 어느 차례로 닿아도 지금 토큰을 다시 줄 뿐이다.
// 🔴 보관소 쓰기는 온 차례대로 한 줄로 — 앞 쓰기가 끝나야 다음을 쓴다(늦게 끝난 옛 쓰기가 새 토큰 · 새 페어링을 덮지 않게).
// 🔵 만료 전에 스스로 새로 받는다(401 에만 기대지 않는다): 만료 5분 앞(수명이 10분보다 짧으면 수명 반)부터 **뒤에서** 새로 받고 부르는 쪽에는
//    살아 있는 토큰을 곧바로 준다 — 인증 서버가 느리거나 죽어도 명령(킬스위치)이 기다리지 않는다(401 뒤에 새로 받다 상한을 넘겨도
//    살아 있는 토큰을 준다).
// 🔵 쉬는 간격: ⓐ 새로 받아도 401 이 이어지면(토큰이 문제가 아니다) 15초 → 두 배씩 → 5분 — 쉬는 동안은 지금 토큰을 준다(부른 쪽이 401 을
//    본다) ⓑ 인증 서버가 **답했는데** 주지 않으면(과속 · 5xx · 꼴 아님) 15초 · 🔴 망이 끊긴 것은 쉬지 않는다(망이 돌아오면 곧바로).
// 🔴 세션이 끝났다(거절)는 응답 **본문의 글자**로만 안다 — 상태 400 · 401 하나로 짓지 않는다(와이파이 로그인 쪽 · 관문의 4xx 가 «다시 페어링»이
//    되지 않게). 끝난 토큰으로는 다시 묻지 않되 **지우지 않는다**(다시 페어링이 덮는다). 계약 코드를 짓지 않는다(01 §50 K365) — 폐기는
//    자기 기기 행으로만(R277 VC6 · R294 VS8).
// 🔴 토큰 · 주소 · 키 · 기기 id 는 어떤 문자열(toString · 오류 · 기록)에도 나오지 않는다 — 보관소에 쓰는 글자 하나에만 있다.

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'viewer_session.dart';

// 🔴 꼴 = data_sync `supabase_server_time.dart` 와 같은 글자(시험이 원문과 대조) — 운영 폰이 받는 주소 · 키만 뷰어도 받는다.
final RegExp _projectUrl = RegExp(
  r'^https://([a-z0-9]{16,40})\.supabase\.co/?$',
);
final RegExp _publishable = RegExp(r'^sb_publishable_[A-Za-z0-9_-]{8,}$');

/// 머리 · 본문에 실을 수 있는 한 낱말(빈칸 · 줄바꿈 · 제어 글자 0).
final RegExp _word = RegExp(r'^[\x21-\x7e]+$');

/// 접근 토큰(RFC 6750 b64token).
final RegExp _bearer = RegExp(r'^[A-Za-z0-9\-._~+/]+=*$');

/// 세션이 끝났다는 GoTrue 글자(`error_code` · 새 판 `code`) — 이 새로고침 토큰은 다시 살아나지 않는다(`user_banned` 는 기한이 있어 아니다).
const Set<String> _kEnded = <String>{
  'refresh_token_not_found',
  'refresh_token_already_used',
  'session_not_found',
  'session_expired',
  'user_not_found',
};

/// 옛 판 GoTrue 의 같은 뜻(`error`).
const String _kEndedLegacy = 'invalid_grant';

/// 🆕 R311 주소 · 공개 키 → 한 쌍 · 꼴이 아니면 null(주소 = `https://<ref>.supabase.co` · 키 = publishable · 옛 anon JWT 만 — 비밀 키 ·
/// service_role 거절) — 페어링 한 벌과 페어링 클라이언트가 같은 꼴을 쓴다.
ViewerEndpoint? viewerEndpointOf(String projectUrl, String publishableKey) {
  if (!_projectUrl.hasMatch(projectUrl) || !_publicKey(publishableKey)) {
    return null;
  }
  return ViewerEndpoint(
    Uri.parse(
      projectUrl.endsWith('/')
          ? projectUrl.substring(0, projectUrl.length - 1)
          : projectUrl,
    ),
    publishableKey,
  );
}

bool _publicKey(String key) =>
    _publishable.hasMatch(key) ||
    (_bearer.hasMatch(key) && _jwtRole(key) == 'anon');

String? _jwtRole(String jwt) {
  final List<String> parts = jwt.split('.');
  if (parts.length != 3 || !jwt.startsWith('eyJ')) return null;
  try {
    final Object? body = jsonDecode(
      utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
    );
    final Object? role = body is Map<String, Object?> ? body['role'] : null;
    return role is String ? role : null;
  } on FormatException {
    return null;
  }
}

/// Supabase 접근 토큰 수명의 상한(1주) — 더 큰 수가 와도 이만큼으로 본다(시각 넘침 0).
const int _kMaxLifetimeSeconds = 604800;

/// 🆕 R298 뷰어 보관소 포트 — 글자 하나(구현 = 조립 앱 · iOS 키체인 · 시험 = 메모리). 🔴 값을 기록하지 않는다.
abstract interface class ViewerSessionVault {
  /// 보관한 글자 — 없음 = null · 읽지 못함(잠김 등) = 던진다.
  Future<String?> read();

  /// 통째로 바꿔 쓴다(반만 쓰인 값 0) — 쓰지 못함 = 던진다(던졌으면 쓰이지 않은 것이다 — 모르면 다시 읽어 본 뒤 던진다).
  Future<void> write(String value);
}

/// 🆕 R298 페어링이 정한 한 벌(주소 · 공개 키 · 기기 id · 새로고침 토큰) — 한 글자로 함께 보관한다(주소는 새것인데 토큰은 옛것인 순간 0).
final class ViewerPairing {
  const ViewerPairing._(this._endpoint, this._deviceId, this._refreshToken);

  final ViewerEndpoint _endpoint;
  final String _deviceId;
  final String _refreshToken;

  /// 만든다 — 하나라도 꼴이 아니면 null(주소 = `https://<ref>.supabase.co` · 키 = publishable · 옛 anon JWT 만(비밀 키 · service_role 거절) ·
  /// 기기 id · 새로고침 토큰 = 빈칸 없는 한 낱말).
  static ViewerPairing? tryOf({
    required String projectUrl,
    required String publishableKey,
    required String deviceId,
    required String refreshToken,
  }) {
    final ViewerEndpoint? endpoint = viewerEndpointOf(
      projectUrl,
      publishableKey,
    );
    if (endpoint == null ||
        !_word.hasMatch(deviceId) ||
        !_word.hasMatch(refreshToken)) {
      return null;
    }
    return ViewerPairing._(endpoint, deviceId, refreshToken);
  }

  /// 주소 객체는 그대로 — 호출기가 `identical` 로 «다시 페어링됐나»를 안다.
  ViewerPairing _rotated(String refreshToken) =>
      ViewerPairing._(_endpoint, _deviceId, refreshToken);

  bool _same(ViewerPairing? o) => o != null && o._encode() == _encode();

  /// 🔴 비밀 — 보관소에만.
  String _encode() => jsonEncode(<String, Object?>{
    'v': 1,
    'url': _endpoint.base.toString(),
    'key': _endpoint.publishableKey,
    'device': _deviceId,
    'refresh': _refreshToken,
  });

  /// 보관한 글자 → 한 벌 · 꼴이 아니면 null(= 페어링 전).
  static ViewerPairing? _decode(String text) {
    final Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      return null;
    }
    if (json is! Map<String, Object?> || json['v'] != 1) return null;
    final Object? url = json['url'];
    final Object? key = json['key'];
    final Object? device = json['device'];
    final Object? refresh = json['refresh'];
    if (url is! String ||
        key is! String ||
        device is! String ||
        refresh is! String) {
      return null;
    }
    return tryOf(
      projectUrl: url,
      publishableKey: key,
      deviceId: device,
      refreshToken: refresh,
    );
  }

  @override
  String toString() => 'ViewerPairing(…)';
}

/// 🆕 R298 뷰어 세션 — 앱에 하나만 만든다(보관소 쓰기 차례 · 새로고침 하나가 이 객체 안에서 지켜진다).
final class ViewerAuthSession implements ViewerSession {
  /// 만든다 — [clock] = 만료 · 쉬는 간격(기기 시계로 충분 — 서버가 다시 거른다 · 뒤로 돌아가도 멎지 않는다).
  ViewerAuthSession(
    this._http,
    this._vault, {
    DateTime Function()? clock,
    this.timeout = const Duration(seconds: 10),
    this.refreshMargin = const Duration(minutes: 5),
    this.rest = const Duration(seconds: 15),
  }) : _clock = clock ?? DateTime.now;

  final http.Client _http;
  final ViewerSessionVault _vault;
  final DateTime Function() _clock;

  /// 부름 하나 · 새로고침 요청 하나의 상한.
  final Duration timeout;

  /// 접근 토큰을 이만큼 남기고 미리 새로 받는다 = 이어지는 401 에 쉬는 간격의 상한.
  final Duration refreshMargin;

  /// 쉬는 간격의 시작 값(주기 읽기 간격 15초와 같은 값 — R277 VC7).
  final Duration rest;

  _Paired? _paired;
  Future<_Paired?>? _loading;
  Future<void> _tail = Future<void>.value();

  /// 페어링이 끝났다 — 보관소에 쓰고 이 한 벌로 갈아탄다. 같은 한 벌로 다시 부르면(«저장하지 못했다» 뒤의 다시 누름) 이미 갈아탔을 때
  /// 아무것도 하지 않는다(그 사이 회전한 토큰을 옛것으로 되돌리지 않는다).
  ///
  /// 쓰지 못하면 [ViewerSessionFailure](vault)를 던지고 아무것도 바꾸지 않는다(앞 페어링 그대로). 상한까지 쓰기를 **시작하지 못했으면**
  /// 뒤에도 하지 않고 · 시작한 쓰기가 뒤늦게 끝나면 그때 갈아탄다(보관소와 메모리가 갈리지 않게).
  Future<void> adopt(ViewerPairing pairing) async {
    bool gaveUp = false;
    try {
      await _queued(() async {
        if (gaveUp || pairing._same(_paired?.origin)) return;
        await _vault.write(pairing._encode());
        final _Paired? read = _paired;
        if (read != null && pairing._same(read.stored)) {
          read.origin = pairing; // 쓰자마자 읽은 부름이 먼저 세웠다 — 같은 토큰을 든 것을 둘 두지 않는다.
        } else {
          _paired = _Paired(pairing, rest)..origin = pairing;
        }
      }).timeout(timeout);
    } on Object {
      gaveUp = true; // 아직 시작하지 않았으면 하지 않는다.
      throw const ViewerSessionFailure(ViewerSessionFailureKind.vault);
    }
  }

  @override
  Future<ViewerEndpoint?> endpoint() async => (await _load())?.stored._endpoint;

  @override
  Future<String?> deviceId() async => (await _load())?.stored._deviceId;

  @override
  Future<String?> accessToken({bool forceRefresh = false}) async {
    try {
      return await _token(forceRefresh).timeout(timeout);
    } on ViewerSessionFailure {
      rethrow;
    } on Object {
      // 상한 — 살아 있는 토큰이 있으면 그것으로 버틴다(새로고침은 뒤에서 이어진다).
      final _Access? a = _paired?.access;
      if (a != null && a.alive(_clock())) return a.token;
      throw const ViewerSessionFailure(ViewerSessionFailureKind.network);
    }
  }

  Future<String?> _token(bool force) async {
    final _Paired? p = await _load();
    if (p == null) return null;
    if (p.fresh != null) unawaited(_save(p)); // 앞에서 못 쓴 회전.
    final DateTime now = _clock();
    final _Access? a = p.access;
    final bool alive = a != null && a.alive(now);
    if (alive && !force) {
      if (a.due(now) && !p.ended && !_refused(p, now)) unawaited(_renewed(p));
      return a.token;
    }
    if (p.ended) return null;
    if (alive && _justRenewed(p, now)) return a.token;
    if (_refused(p, now)) {
      if (alive) return a.token;
      throw p.refusal!;
    }
    final ViewerSessionFailure? failure = await _renewed(
      p,
      alive ? _longer(p, now) : null,
    );
    if (!identical(_paired, p)) {
      // 그 사이 다시 페어링됐다 — 옛 한 벌의 결과(«끝남»도)를 새것인 듯 주지 않는다.
      throw const ViewerSessionFailure(ViewerSessionFailureKind.network);
    }
    if (failure == null) return p.access!.token;
    if (p.ended) return null;
    final _Access? b = p.access;
    if (b != null && b.alive(_clock())) return b.token; // 아직 산 토큰으로 버틴다.
    throw failure;
  }

  /// 인증 서버가 방금 주지 않았다(쉬는 동안).
  bool _refused(_Paired p, DateTime now) =>
      p.refusal != null && _within(now.difference(p.refusedAt!), rest);

  /// 방금 새로 받았다 — 앞 부름들의 401 이 늦게 닿았거나(새 토큰이 이미 있다) 새 토큰으로도 401 이다.
  bool _justRenewed(_Paired p, DateTime now) =>
      _within(now.difference(p.renewedAt!), p.pause);

  /// 다음 쉬는 간격 — 쉬자마자 또 401 이면 두 배(상한 [refreshMargin]) · 한참 만이면 처음 값(401 없이 새로 받아도 처음 값 — [_renew]).
  Duration _longer(_Paired p, DateTime now) {
    final Duration twice = p.pause * 2;
    if (!_within(now.difference(p.renewedAt!), twice)) return rest;
    return twice < refreshMargin ? twice : refreshMargin;
  }

  /// 지난 시간이 [span] 안인가 — 🔴 시계가 뒤로 돌아갔으면(음수) 아니다(되돌린 만큼 멎지 않게).
  static bool _within(Duration since, Duration span) =>
      !since.isNegative && since < span;

  // ───── 보관소 ─────

  Future<_Paired?> _load() {
    final _Paired? p = _paired;
    if (p != null) return Future<_Paired?>.value(p);
    return _loading ??= _read().whenComplete(() => _loading = null);
  }

  Future<_Paired?> _read() async {
    final String? text;
    try {
      text = await _vault.read().timeout(timeout);
    } on Object {
      throw const ViewerSessionFailure(ViewerSessionFailureKind.vault);
    }
    if (_paired case final _Paired adopted) return adopted; // 읽는 사이 페어링이 끝났다.
    final ViewerPairing? pairing = text == null
        ? null
        : ViewerPairing._decode(text);
    return _paired = pairing == null ? null : _Paired(pairing, rest);
  }

  /// 아직 못 쓴 회전을 쓴다(겹쳐 불러도 하나) — 던지지 않는다(못 쓰면 [_Paired.fresh] 그대로 · 다음 부름이 다시).
  Future<void> _save(_Paired p) => p.saving ??= _queued(() async {
    final ViewerPairing? fresh = p.fresh;
    if (fresh == null || !identical(_paired, p)) return;
    await _vault.write(fresh._encode());
    p.stored = fresh;
    if (identical(p.fresh, fresh)) p.fresh = null;
  }).catchError((Object _) {}).whenComplete(() => p.saving = null);

  /// 보관소 쓰기를 온 차례대로 한 줄로 세운다(앞 쓰기의 성패와 무관하게 다음).
  Future<void> _queued(Future<void> Function() body) {
    final Future<void> run = _tail.then((_) => body());
    _tail = run.catchError((Object _) {});
    return run;
  }

  // ───── 새로고침 ─────

  /// 새로 받는다(겹쳐 불러도 하나) — 던지지 않는다 · 성공 = null · [pause] = 성공하면 세울 쉬는 간격(null = 처음 값).
  Future<ViewerSessionFailure?> _renewed(_Paired p, [Duration? pause]) =>
      p.renewing ??= _renew(p, pause).whenComplete(() => p.renewing = null);

  Future<ViewerSessionFailure?> _renew(_Paired p, Duration? pause) async {
    final ViewerPairing first = p.unanswered ??= p.stored;
    _Answer answer = await _ask(first);
    if (answer.ended) {
      // 물은 토큰의 행이 지워졌을 수 있다(오래 못 쓴 부모) — 더 새것을 알면 그것으로 한 번.
      final ViewerPairing newest = p.fresh ?? p.stored;
      if (newest._refreshToken != first._refreshToken) {
        answer = await _ask(p.unanswered = newest);
      }
    }
    final ViewerSessionFailure? failure = answer.failure;
    if (failure != null) {
      p.ended = answer.ended;
      if (failure.kind != ViewerSessionFailureKind.network) {
        p
          ..refusal = failure
          ..refusedAt = _clock();
      }
      return failure;
    }
    final String refresh = answer.refresh!;
    if (refresh != p.stored._refreshToken &&
        refresh != p.fresh?._refreshToken) {
      p.fresh = p.stored._rotated(refresh);
    }
    p
      ..unanswered = null
      ..access = answer.access
      ..renewedAt = _clock()
      ..pause = pause ?? rest
      ..refusal = null;
    if (p.fresh != null) unawaited(_save(p));
    return null;
  }

  /// 한 번 묻는다 — 던지지 않는다 · 상한을 넘기면 요청을 끊는다.
  Future<_Answer> _ask(ViewerPairing pairing) async {
    final DateTime asked = _clock();
    // 🔴 sync — 끊는 신호가 다음 요청보다 먼저 닿는다(기다리던 부름이 같은 차례에 곧바로 다음 요청을 보낼 수 있다).
    final Completer<void> abort = Completer<void>.sync();
    final http.Response r;
    try {
      r = await _post(pairing, abort.future).timeout(timeout);
    } on TimeoutException {
      abort.complete();
      return const _Answer.failed(
        ViewerSessionFailure(ViewerSessionFailureKind.network),
      );
    } on Object {
      return const _Answer.failed(
        ViewerSessionFailure(ViewerSessionFailureKind.network),
      );
    }
    final Map<String, Object?>? body = _jsonOf(r);
    if (r.statusCode != 200) {
      return _Answer.failed(
        ViewerSessionFailure(
          ViewerSessionFailureKind.server,
          statusCode: r.statusCode,
        ),
        ended: _ended(r.statusCode, body),
      );
    }
    final Object? access = body?['access_token'];
    final Object? refresh = body?['refresh_token'];
    final Object? lifetime = body?['expires_in'];
    if (access is! String ||
        !_bearer.hasMatch(access) ||
        refresh is! String ||
        !_word.hasMatch(refresh) ||
        lifetime is! int ||
        lifetime <= 0) {
      return _Answer.failed(
        ViewerSessionFailure(
          ViewerSessionFailureKind.badResponse,
          statusCode: r.statusCode,
        ),
      );
    }
    return _Answer.granted(
      _Access(
        access,
        asked,
        Duration(
          seconds: lifetime < _kMaxLifetimeSeconds
              ? lifetime
              : _kMaxLifetimeSeconds,
        ),
        refreshMargin,
      ),
      refresh,
    );
  }

  Future<http.Response> _post(ViewerPairing pairing, Future<void> abort) async {
    final http.AbortableRequest request =
        http.AbortableRequest(
            'POST',
            pairing._endpoint.base.replace(
              pathSegments: const <String>['auth', 'v1', 'token'],
              queryParameters: const <String, String>{
                'grant_type': 'refresh_token',
              },
            ),
            abortTrigger: abort,
          )
          ..followRedirects =
              false // 새로고침 토큰을 다른 곳으로 옮겨 싣지 않는다.
          ..headers['apikey'] = pairing._endpoint.publishableKey
          ..headers['content-type'] = 'application/json'
          ..bodyBytes = utf8.encode(
            jsonEncode(<String, String>{
              'refresh_token': pairing._refreshToken,
            }),
          );
    return http.Response.fromStream(await _http.send(request));
  }

  /// 본문 = JSON 객체(늘 UTF-8) · 아니면 null.
  static Map<String, Object?>? _jsonOf(http.Response r) {
    try {
      final Object? json = jsonDecode(utf8.decode(r.bodyBytes));
      return json is Map<String, Object?> ? json : null;
    } on FormatException {
      return null;
    }
  }

  static bool _ended(int status, Map<String, Object?>? body) =>
      status >= 400 &&
      status < 500 &&
      body != null &&
      (_kEnded.contains(body['error_code']) ||
          _kEnded.contains(body['code']) ||
          body['error'] == _kEndedLegacy);
}

/// 새로고침 한 번의 답.
final class _Answer {
  const _Answer.granted(_Access this.access, String this.refresh)
    : failure = null,
      ended = false;

  const _Answer.failed(ViewerSessionFailure this.failure, {this.ended = false})
    : access = null,
      refresh = null;

  final _Access? access;
  final String? refresh;
  final ViewerSessionFailure? failure;

  /// 세션이 끝났다는 글자를 받았다.
  final bool ended;
}

/// 한 페어링의 지금 — 다시 페어링하면 통째로 바뀐다(옛 새로고침의 늦은 응답이 새 페어링을 건드리지 않게).
final class _Paired {
  _Paired(this.stored, this.pause);

  /// [ViewerAuthSession.adopt] 가 받은 한 벌(다시 켜서 보관소에서 읽은 것 = null).
  ViewerPairing? origin;

  /// 보관소에 쓴 것을 **아는** 한 벌 — 새로고침은 늘 이 토큰으로 묻는다(이 파일 머리).
  ViewerPairing stored;

  /// 서버가 새로 준 한 벌 — 아직 보관소에 못 썼다.
  ViewerPairing? fresh;
  Future<void>? saving;

  /// 물었으나 답(새 토큰)을 받지 못한 한 벌 — 답을 받을 때까지 이것으로만 묻는다(이 파일 머리).
  ViewerPairing? unanswered;

  /// 메모리에만 있다(보관하지 않는다).
  _Access? access;

  /// 이 새로고침 토큰의 세션이 끝났다 — 다시 페어링.
  bool ended = false;
  Future<ViewerSessionFailure?>? renewing;
  DateTime? renewedAt;

  /// 새로 받아도 401 이 이어질 때 쉬는 간격.
  Duration pause;

  /// 인증 서버가 마지막에 준 거절과 그 시각(성공하면 없음).
  ViewerSessionFailure? refusal;
  DateTime? refusedAt;
}

/// 접근 토큰 하나.
final class _Access {
  _Access(this.token, this.askedAt, Duration lifetime, Duration margin)
    : expiresAt = askedAt.add(lifetime),
      dueAt = askedAt.add(
        lifetime - (margin * 2 < lifetime ? margin : lifetime ~/ 2),
      );

  final String token;

  /// 청한 시각(받은 시각보다 앞 — 만료를 늦춰 잡지 않는다).
  final DateTime askedAt;
  final DateTime expiresAt;
  final DateTime dueAt;

  bool alive(DateTime now) => now.isBefore(expiresAt);

  /// 새로 받을 때가 됐다(🔴 시계가 뒤로 돌아가 나이를 모르면 = 됐다).
  bool due(DateTime now) => now.isBefore(askedAt) || !now.isBefore(dueAt);
}
