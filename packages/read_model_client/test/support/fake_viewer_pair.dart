// 시험 도우미 — 가짜 Edge Function `viewer-pair`(🆕 R311 · 설계 13 §8 R277 VC8 «가짜 HTTP · 실 프로젝트 호출 0»).
//
// 🔴 구현(`viewer_pairing_client.dart`)도 함수 원문도 부르지 않는다 — 티켓은 한 번만 · 이미 있는 기기 id 는 거절 · 성공하면 새 Auth 사용자의
//    첫 새로고침 토큰을 준다. 그 밖의 주소(`/auth/v1/token`)는 가짜 GoTrue 로 넘긴다(세션이 실제로 서는지까지 본다).

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'fake_gotrue.dart';

const String fakeTicket = 'ticket-SECRET-1';

/// 응답을 가로챈다 — null = 정상 처리 · 던지면 망 실패(서버에 닿지 않음).
typedef PairHook = FutureOr<http.Response?> Function(http.Request request);

final class FakeViewerPair extends http.BaseClient {
  FakeViewerPair(this._auth);

  final FakeGoTrue _auth;
  final Set<String> _tickets = <String>{};

  /// 서버에 넣은 기기 id(차례).
  final List<String> devices = <String>[];

  /// 함수 부름.
  final List<http.Request> calls = <http.Request>[];

  List<Map<String, Object?>> get bodies => <Map<String, Object?>>[
    for (final http.Request r in calls)
      jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, Object?>,
  ];

  String get lastDeviceId => bodies.last['p_device_id']! as String;

  int inFlight = 0;
  int maxInFlight = 0;
  int aborted = 0;

  PairHook? hook;

  /// 처리까지 하고 응답을 잃는다 — 한 번.
  bool dropNext = false;

  /// `async` 아닌 던짐.
  bool throwsSync = false;

  /// 머리는 왔는데 본문이 끊긴다.
  bool cutBody = false;

  /// 머리는 왔는데 본문이 오지 않는다(끊을 때까지).
  bool stallBody = false;

  /// 응답을 붙잡는다(서버 처리는 앞에서 끝났다).
  Completer<void>? gate;

  /// 운영 폰이 QR 을 낸다(바꿔 넣기 — 쓰지 않은 옛 티켓은 무효).
  void issue(String ticket, {bool keep = false}) {
    if (!keep) _tickets.clear();
    _tickets.add(ticket);
  }

  @override
  Future<http.StreamedResponse> send(http.BaseRequest base) {
    if (base.url.path != '/functions/v1/viewer-pair') return _auth.send(base);
    if (throwsSync) throw StateError('곧바로');
    return _send(base as http.Request);
  }

  Future<http.StreamedResponse> _send(http.Request r) async {
    calls.add(r);
    r.finalize();
    inFlight++;
    if (inFlight > maxInFlight) maxInFlight = inFlight;
    final Completer<void> cut = Completer<void>();
    if (r case http.Abortable(:final Future<void> abortTrigger)) {
      unawaited(abortTrigger.then((_) => cut.complete()));
    }
    try {
      final http.Response res = await Future.any(<Future<http.Response>>[
        _answer(r),
        cut.future.then((_) {
          if (!stallBody) aborted++;
          throw http.RequestAbortedException(r.url);
        }),
      ]);
      return http.StreamedResponse(
        stallBody
            ? _stalled(r, cut)
            : cutBody
            ? Stream<List<int>>.error(http.ClientException('끊김', r.url))
            : Stream<List<int>>.value(res.bodyBytes),
        res.statusCode,
        headers: res.headers,
        request: r,
      );
    } finally {
      inFlight--;
    }
  }

  Stream<List<int>> _stalled(http.Request r, Completer<void> cut) async* {
    inFlight++;
    try {
      await cut.future;
      aborted++;
      throw http.RequestAbortedException(r.url);
    } finally {
      inFlight--;
    }
  }

  Future<http.Response> _answer(http.Request r) async {
    final http.Response? hooked = await hook?.call(r);
    final http.Response res = hooked ?? _claim(r);
    final bool drop = dropNext;
    dropNext = false;
    await gate?.future;
    if (drop) throw http.ClientException('응답 유실', r.url);
    return res;
  }

  http.Response _claim(http.Request r) {
    if (r.method != 'POST') return FakeGoTrue.json(<String, Object?>{}, 405);
    final Map<String, Object?> b = bodies.last;
    final String device = b['p_device_id']! as String;
    final String ticket = b['p_ticket_nonce']! as String;
    if (devices.contains(device)) return _refuse('PAIRING_DEVICE_NOT_ELIGIBLE');
    if (!_tickets.remove(ticket)) return _refuse('PAIRING_TICKET_INVALID');
    devices.add(device);
    return FakeGoTrue.json(<String, Object?>{
      'code': null,
      'refresh_token': _auth.pair(),
      'device_id': device,
    });
  }

  static http.Response _refuse(String code) =>
      FakeGoTrue.json(<String, Object?>{'code': code});
}
