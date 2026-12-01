// 시험 도우미 — 가짜 GoTrue(새로고침 창구 하나) · 가짜 보관소(🆕 R298 · 설계 13 §8 R277 VC8 «가짜 HTTP · 실 프로젝트 호출 0»).
//
// 🔴 구현(`viewer_auth_session.dart`)을 부르지 않는다 — GoTrue `RefreshTokenGrant` 의 회전 · 재사용 판정을 따로 흉내 낸다:
//    · 지금 토큰 = 새 토큰으로 바꾸고(회전) 준다 · 지금 토큰의 **부모** = 지금 토큰을 다시 준다(응답을 잃은 클라이언트 예외 · 회전 0)
//    · 그보다 앞선 토큰 = 재사용 → **세션 전체를 끊는다**(`refresh_token_already_used`) · 모르는 토큰 = `refresh_token_not_found`
// 🔴 `http.Client` 를 손으로 짓는다(`MockClient` 는 `abortTrigger` 를 버린다) — 끊긴 요청 · 동시에 떠 있는 요청 수를 센다.

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:read_model_client/read_model_client.dart';

const String fakeProjectUrl = 'https://secretrefsecretref00.supabase.co';
const String fakePublicKey = 'sb_publishable_SECRET-key_0';
const String fakeDeviceId = 'viewer-device-SECRET';

/// 새면 안 되는 글자(대소문자 무시 — 주소 host 는 소문자가 된다).
const List<String> fakeAuthSecrets = <String>[
  'secretref',
  'sb_publishable',
  'viewer-device-secret',
  'acc-secret',
  'ref-secret',
];

/// 새로고침 응답을 가로챈다 — null = 정상 처리 · 던지면 망 실패(서버에 닿지 않음).
typedef AuthHook = FutureOr<http.Response?> Function(http.Request request);

/// 가짜 GoTrue.
final class FakeGoTrue extends http.BaseClient {
  FakeGoTrue({this.lifetime = 3600});

  /// `expires_in`.
  int lifetime;

  /// 세션(페어링마다 하나 · 첫째 = 처음 페어링).
  final List<FakeFamily> families = <FakeFamily>[FakeFamily('ref-SECRET-')];

  /// 첫 세션의 새로고침 토큰(차례 · 마지막 = 지금).
  List<String> get chain => families.first.chain;

  String get current => chain.last;

  /// 첫 세션이 끊겼다(재사용 · 로그아웃).
  bool get dead => families.first.dead;
  set dead(bool v) => families.first.dead = v;

  /// 새 페어링 — 그 세션의 첫 토큰.
  String pair() {
    families.add(FakeFamily('ref-SECRET-f${families.length}-'));
    return families.last.chain.single;
  }

  /// 부모를 받아 지금 토큰을 다시 준 횟수.
  int parents = 0;

  /// 요청이 서버에 늦게 닿는다(열릴 때까지 · 끊긴 뒤에도 닿는다) — 참 = 닿음 · 거짓 = 잃음.
  Completer<bool>? arrive;

  /// 클라이언트가 끊은 뒤에 닿은 요청 수.
  int lateArrivals = 0;

  /// 아직 닿지 않은 요청들을 지금 정한다.
  void decide(bool Function() lands) {
    final Completer<bool>? a = arrive;
    arrive = null;
    a?.complete(lands());
  }

  /// 재사용을 본 횟수(0 이어야 한다 — 겹쳐 쓰기 · 두 세대 뒤진 토큰).
  int reuses = 0;

  int issued = 0;
  final List<http.Request> requests = <http.Request>[];

  /// 물은 새로고침 토큰(차례).
  final List<String> asked = <String>[];

  /// 지금 떠 있는 요청 · 가장 많았던 때 · 끊긴 요청.
  int inFlight = 0;
  int maxInFlight = 0;
  int aborted = 0;

  AuthHook? hook;

  /// 회전까지 하고 응답을 잃는다(망 실패) — 한 번.
  bool dropNext = false;

  /// 응답을 붙잡는다(열릴 때까지 · 서버 처리는 앞에서 끝났다).
  Completer<void>? gate;

  /// 응답이 늦는다(서버 처리 뒤 · 0 예약 개수).
  int slow = 0;

  static http.Response json(Object? body, [int status = 200]) =>
      http.Response.bytes(
        utf8.encode(jsonEncode(body)),
        status,
        headers: const <String, String>{'content-type': 'application/json'},
      );

  static http.Response error(String code, [int status = 400]) => json(
    <String, Object?>{'code': status, 'error_code': code, 'msg': '거절'},
    status,
  );

  @override
  Future<http.StreamedResponse> send(http.BaseRequest base) async {
    final http.Request r = base as http.Request;
    requests.add(r);
    r.finalize();
    inFlight++;
    if (inFlight > maxInFlight) maxInFlight = inFlight;
    final Completer<void> cut = Completer<void>();
    if (r case http.Abortable(:final Future<void> abortTrigger)) {
      unawaited(abortTrigger.then((_) => cut.complete()));
    }
    try {
      final http.Response res = await Future.any(<Future<http.Response>>[
        _answer(r, cut),
        cut.future.then((_) {
          aborted++;
          throw http.RequestAbortedException(r.url);
        }),
      ]);
      return http.StreamedResponse(
        Stream<List<int>>.value(res.bodyBytes),
        res.statusCode,
        headers: res.headers,
        request: r,
      );
    } finally {
      inFlight--;
    }
  }

  Future<http.Response> _answer(http.Request r, Completer<void> cut) async {
    final http.Response? hooked = await hook?.call(r);
    if (hooked != null) return hooked;
    if (arrive case final Completer<bool> a) {
      if (!await a.future) throw http.ClientException('닿지 않음', r.url);
      if (cut.isCompleted) lateArrivals++;
    }
    final http.Response res = _grant(r);
    final bool drop = dropNext;
    dropNext = false;
    await gate?.future;
    for (int i = slow; i > 0; i--) {
      await Future<void>.delayed(Duration.zero);
    }
    if (drop) throw http.ClientException('응답 유실', r.url);
    return res;
  }

  http.Response _grant(http.Request r) {
    if (r.method != 'POST' ||
        r.url.path != '/auth/v1/token' ||
        r.url.queryParameters['grant_type'] != 'refresh_token') {
      return json(<String, Object?>{'message': 'no Route matched'}, 404);
    }
    final Object? body = jsonDecode(utf8.decode(r.bodyBytes));
    final Object? token = body is Map<String, Object?>
        ? body['refresh_token']
        : null;
    asked.add('$token');
    final FakeFamily? f = families
        .where((FakeFamily f) => f.chain.contains(token))
        .firstOrNull;
    if (f == null) return error('refresh_token_not_found');
    if (f.dead) return error('session_not_found');
    final int at = f.chain.indexOf(token! as String);
    if (at < f.chain.length - 2) {
      f.dead = true;
      reuses++;
      return error('refresh_token_already_used');
    }
    if (at == f.chain.length - 1) {
      f.rotate();
    } else {
      parents++;
    }
    return grant(f);
  }

  /// 지금 세션의 성공 응답.
  http.Response grant([FakeFamily? f]) => json(<String, Object?>{
    'access_token': 'acc-SECRET-${++issued}',
    'token_type': 'bearer',
    'expires_in': lifetime,
    'refresh_token': (f ?? families.first).chain.last,
    'user': <String, Object?>{'id': 'u'},
  });
}

/// 한 세션의 새로고침 토큰.
final class FakeFamily {
  FakeFamily(this._prefix) {
    rotate();
  }

  final String _prefix;
  final List<String> chain = <String>[];
  bool dead = false;

  void rotate() => chain.add('$_prefix${chain.length}');

  /// [index] 앞의 행을 지운다(GoTrue 는 쓰인 토큰의 행을 나중에 지운다) — 그 토큰은 «없다»가 된다.
  void forgetBefore(int index) {
    for (int i = 0; i < index; i++) {
      chain[i] = '';
    }
  }
}

/// 앱 한 번의 삶(무작위 시험) — 죽으면 떠 있던 요청 · 쓰기의 **결과**가 돌아오지 않고, 닿았는지는 죽는 순간에 정해진다(한 기기의 두 삶이
/// 겹쳐 쓰는 일은 없다).
final class FakeProcess {
  FakeProcess(this._server, this._vault);

  final FakeGoTrue _server;
  final FakeVault _vault;
  bool dead = false;

  /// 지금 떠 있는 새로고침 토큰 · 같은 토큰이 겹쳐 떠 있던 횟수.
  final List<String> flying = <String>[];
  int overlaps = 0;

  /// 떠 있는 쓰기 · 겹쳐 떠 있던 횟수.
  final List<String> pending = <String>[];
  int overwrites = 0;

  late final http.Client client = _ProcessClient(this);
  late final ViewerSessionVault vault = _ProcessVault(this);

  static Future<T> never<T>() => Completer<T>().future;

  /// 죽는다 — 떠 있던 쓰기 · 요청이 닿았는지 [lands] 가 정한다.
  void die(bool Function() lands) {
    dead = true;
    for (final String v in pending) {
      if (lands()) _vault.value = v;
    }
    _server.decide(lands);
  }
}

final class _ProcessClient extends http.BaseClient {
  _ProcessClient(this._p);

  final FakeProcess _p;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest r) async {
    if (_p.dead) return FakeProcess.never<http.StreamedResponse>();
    final Object? body = jsonDecode(utf8.decode((r as http.Request).bodyBytes));
    final String token =
        (body as Map<String, Object?>)['refresh_token']! as String;
    if (_p.flying.contains(token)) _p.overlaps++;
    _p.flying.add(token);
    bool flying = true;
    void land() {
      if (flying) _p.flying.remove(token);
      flying = false;
    }

    // 끊은 요청은 그 순간부터 떠 있는 것이 아니다(끊김이 이 함수까지 번지는 데 몇 마이크로태스크가 걸린다).
    if (r case http.Abortable(:final Future<void> abortTrigger)) {
      unawaited(abortTrigger.then((_) => land()));
    }
    try {
      final http.StreamedResponse res = await _p._server.send(r);
      if (_p.dead) return await FakeProcess.never<http.StreamedResponse>();
      return res;
    } finally {
      land();
    }
  }
}

final class _ProcessVault implements ViewerSessionVault {
  _ProcessVault(this._p);

  final FakeProcess _p;

  @override
  Future<String?> read() async {
    final String? v = _p._vault.value;
    await Future<void>.value();
    return _p.dead ? FakeProcess.never<String?>() : v;
  }

  @override
  Future<void> write(String v) async {
    if (_p.dead) return FakeProcess.never<void>();
    if (_p.pending.isNotEmpty) _p.overwrites++;
    _p.pending.add(v);
    if (_p._vault.hangNext) {
      _p._vault.hangNext = false;
      return FakeProcess.never<void>();
    }
    for (int i = _p._vault.slow; i > 0; i--) {
      await Future<void>.delayed(Duration.zero);
    }
    if (_p.dead) return FakeProcess.never<void>(); // 죽을 때 정해졌다.
    _p.pending.remove(v);
    _p._vault.put(v);
  }
}

/// 가짜 보관소.
final class FakeVault implements ViewerSessionVault {
  FakeVault([this.value]);

  String? value;
  int reads = 0;

  /// 쓴 글자(차례 — 끝난 것만).
  final List<String> written = <String>[];
  int writes = 0;
  int writing = 0;
  int maxWriting = 0;
  bool readThrows = false;

  /// 던지기 전에 값을 바꾸지 않는다.
  bool writeThrows = false;

  /// `async` 아닌 던짐(플랫폼 채널이 곧바로 던지는 꼴).
  bool sync = false;

  /// 던지면서도 값은 바뀐다(쓰고 나서 오류를 낸 플랫폼).
  bool landsAnyway = false;

  /// 쓰기가 늦다(0 예약 개수 · [FakeProcess]).
  int slow = 0;

  /// 다음 쓰기 하나가 끝나지 않는다([FakeProcess]).
  bool hangNext = false;
  Completer<void>? readGate;
  Completer<void>? writeGate;

  @override
  Future<String?> read() {
    reads++;
    if (readThrows && sync) throw StateError('잠김');
    return _read();
  }

  Future<String?> _read() async {
    final String? v = value; // 청한 순간의 값 — 읽는 사이 바뀐 것을 모른다.
    await readGate?.future;
    if (readThrows) throw StateError('잠김');
    return v;
  }

  @override
  Future<void> write(String v) {
    writes++;
    if (writeThrows && sync) throw StateError('쓰지 못함');
    return _write(v);
  }

  Future<void> _write(String v) async {
    writing++;
    if (writing > maxWriting) maxWriting = writing;
    try {
      await writeGate?.future;
      await Future<void>.value();
      put(v);
    } finally {
      writing--;
    }
  }

  /// 쓴다(던질지 · 던지면서도 쓸지는 설정대로).
  void put(String v) {
    if (writeThrows && !landsAnyway) throw StateError('쓰지 못함');
    value = v;
    if (writeThrows) throw StateError('썼지만 오류');
    written.add(v);
  }

  /// 보관한 새로고침 토큰(없음 · 꼴 아님 = null).
  String? get refresh {
    final String? v = value;
    if (v == null) return null;
    final Object? j = jsonDecode(v);
    return j is Map<String, Object?> ? j['refresh'] as String? : null;
  }
}

/// 보관한 글자(꼴 — 구현과 따로 짓는다).
String vaultText({
  Object? v = 1,
  Object? url = fakeProjectUrl,
  Object? key = fakePublicKey,
  Object? device = fakeDeviceId,
  Object? refresh = 'ref-SECRET-0',
}) => jsonEncode(<String, Object?>{
  'v': v,
  'url': url,
  'key': key,
  'device': device,
  'refresh': refresh,
});

/// [durations] 길이의 예약만 손으로 울린다(실시간 시험은 부하에서 흔들린다) — 그 밖의 예약은 그대로.
final class HandTimers {
  HandTimers(this.duration);

  final Duration duration;
  final List<HandTimer> _all = <HandTimer>[];

  List<HandTimer> get active => <HandTimer>[
    for (final HandTimer t in _all)
      if (t.isActive) t,
  ];

  /// 걸려 있는 예약을 잊는다(죽은 삶의 것).
  void forget() => _all.clear();

  /// 걸려 있는 예약을 건 차례대로 모두 울린다(울리는 동안 새로 걸린 것은 빼고).
  Future<void> fireAll() async {
    for (final HandTimer t in active) {
      if (t.isActive) t.fire();
      await settle();
    }
  }

  Future<T> run<T>(Future<T> Function() body) => runZoned(
    body,
    zoneSpecification: ZoneSpecification(
      createTimer:
          (
            Zone self,
            ZoneDelegate parent,
            Zone zone,
            Duration d,
            void Function() f,
          ) {
            if (d != duration) return parent.createTimer(zone, d, f);
            final HandTimer t = HandTimer(f);
            _all.add(t);
            return t;
          },
    ),
  );
}

final class HandTimer implements Timer {
  HandTimer(this._f);

  final void Function() _f;

  @override
  bool isActive = true;

  @override
  int get tick => 0;

  @override
  void cancel() => isActive = false;

  void fire() {
    isActive = false;
    _f();
  }
}

/// 이미 할 수 있는 일을 모두 하게 한다(마이크로태스크 · 0 예약).
Future<void> settle() async {
  for (int i = 0; i < 8; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}
