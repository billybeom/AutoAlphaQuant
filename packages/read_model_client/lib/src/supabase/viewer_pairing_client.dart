// 🆕 R311(설계 13 §8 R311 · R272 Y8 · R298 VT11 · VT13 · 01 §8 미결 247 ⓐ · 04 §9-7) — 뷰어 페어링 클라이언트: QR 의 티켓 → Edge Function
// `viewer-pair` → 한 벌 [ViewerPairing] → 세션 [ViewerAuthSession.adopt].
//
// 🔵 함수 = `supabase/functions/viewer-pair/index.ts`(티켓을 먼저 확인하고 이 기기의 Auth 사용자를 만들어 그 사용자로 `pairing_claim` 을 부른다) —
//    보내는 칸 = 계약 `PairingRpcParams` 넷 · 받는 뜻 = 본문 `code` 하나(null = 성공 · 글자 = 서버의 거절 그대로).
// 🔴 이 클라이언트는 HTTP 상태 · 문장으로 거절을 짓지 않는다(01 §50 K365) — 200 이 아니거나 약속한 꼴이 아니면 [ViewerPairingOutcome.server].
//    모르는 `code` 도 같다(뜻을 지어내지 않는다).
// 🔴 **기기 id 는 부를 때마다 새로 짓는다** — 응답을 잃은 앞 부름이 서버에서는 성공했을 수 있다. 같은 id 로 다시 부르면 새 QR 로도
//    «이미 있는 기기»(`PAIRING_DEVICE_NOT_ELIGIBLE`)에 갇힌다.
// 🔴 **스스로 다시 부르지 않는다** — 응답을 잃었으면 티켓이 쓰였는지 모른다. 사람이 같은 QR 로 다시 눌러 무효면 새 QR 을 띄운다(앞 부름이 남긴
//    기기 행의 토큰은 아무도 갖고 있지 않다 · 운영 폰 S06 에서 폐기할 수 있다).
// 🔴 **서버는 성공했는데 보관소에 쓰지 못했으면**([ViewerPairingOutcome.vault]) 받은 한 벌을 쥐고 있는다 — 15분 안에 같은 QR 로 다시 누르면 함수를
//    부르지 않고(티켓은 이미 쓰였다) 쓰기만 다시 한다. 🔴 그 뒤에는 버리고 서버에 묻는다(무효 → 새 QR) — 몇 시간 뒤의 다시 누름이 그 사이 폐기된
//    한 벌로 **살아 있는 앞 페어링을 덮지** 않게.
// 🔴 **같은 QR 을 거듭 읽어도 한 번이다** — 스캐너는 한 QR 을 여러 번 알린다. 나가 있는 부름에는 함께 기다리고, 성공한 뒤 15초 동안은 그 성공을
//    그대로 준다(«성공» 바로 뒤에 «무효»가 뜨지 않게). 🔴 그 뒤에는 서버에 다시 묻는다 — 폐기됐거나 세션이 끝난 기기에 옛 QR 을 다시 대고 «성공»을
//    보게 하지 않는다(쓴 티켓 = 무효가 참이다). 다른 QR 은 앞 부름이 끝난 뒤에 부른다(받은 한 벌이 섞이지 않게).
// 🔵 라벨 = 사람이 지은 기기 이름이라 무엇이든 온다 — 제어 글자를 빈칸으로 · 100자까지(서버가 거절해 막다른 길이 되지 않게).
// 🔴 토큰 · 티켓 · 주소 · 키 · 기기 id 는 어떤 문자열(toString · 오류 · 기록)에도 나오지 않는다 · 이 파일은 문장(V-01 글자)을 짓지 않는다(미결 291).

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:domain_contracts/domain_contracts.dart'
    show PairingRpcColumns, PairingRpcParams, PairingRpcResultCodes;
import 'package:http/http.dart' as http;

import 'viewer_auth_session.dart';
import 'viewer_random.dart';
import 'viewer_session.dart';

/// Edge Function 이름(배포 이름 — 17 절차서 «V-01 때»).
const String _kFunction = 'viewer-pair';

/// 함수 응답의 칸(성공) — `code` 는 계약 [PairingRpcColumns].
const String _kRefreshToken = 'refresh_token';
const String _kDeviceId = 'device_id';

/// 티켓 · 플랫폼으로 쓸 수 있는 글자(빈칸 · 줄바꿈 · 제어 글자 0).
final RegExp _word = RegExp(r'^[\x21-\x7e]+$');

final RegExp _control = RegExp(r'[\x00-\x1f\x7f]');

/// 기기 이름의 길이(글자) — 이름 하나에 넉넉하고 함수가 받는 본문(4096바이트)에 늘 든다.
const int _kLabelMax = 100;

/// 🆕 R311 페어링 한 번의 결과 갈래.
enum ViewerPairingOutcome {
  /// 페어링됐다 — 세션이 새 한 벌로 갈아탔다.
  paired,

  /// 티켓이 맞지 않는다(`PAIRING_TICKET_INVALID` — 이미 쓴 · 바뀐 · 낸 기기가 회수된 티켓). 운영 폰에서 새 QR.
  ticketInvalid,

  /// 티켓이 만료됐다(`PAIRING_TICKET_EXPIRED`). 운영 폰에서 새 QR.
  ticketExpired,

  /// 이 기기로는 페어링할 수 없다(`PAIRING_DEVICE_NOT_ELIGIBLE`).
  deviceNotEligible,

  /// 우리 QR 이 아니다(주소 · 공개 키 · 티켓의 꼴) — 서버를 부르지 않았다.
  notTicket,

  /// 망 · 시간 초과 — 🔴 닿았는지 모른다(같은 QR 로 다시 · 무효면 새 QR).
  network,

  /// 서버가 판정하지 못했다(200 아님 · 응답 꼴 아님 · 모르는 글자) — 티켓은 대개 그대로다(같은 QR 로 다시).
  server,

  /// 🔴 서버는 페어링했는데 이 기기의 보관소에 쓰지 못했다 — 같은 QR 로 다시 누르면 쓰기만 다시 한다.
  vault,
}

/// 🆕 R311 페어링 한 번의 결과 — 🔴 토큰 · 티켓 · 주소 · 키 · 기기 id 0.
final class ViewerPairingResult {
  const ViewerPairingResult._(this.outcome, {this.reasonCode, this.statusCode});

  /// 갈래.
  final ViewerPairingOutcome outcome;

  /// 서버가 준 거절 글자 그대로(계약 [PairingRpcResultCodes] — `PairingResult.reasonCode` 축) · 거절이 아니면 null.
  final String? reasonCode;

  /// HTTP 상태([ViewerPairingOutcome.server] 일 때 — 진단용 · 뜻을 짓지 않는다).
  final int? statusCode;

  @override
  String toString() =>
      'ViewerPairingResult(${outcome.name}'
      '${statusCode == null ? '' : ' · $statusCode'})';
}

/// 한 QR(같은 QR 인지 견주는 글자 — 주소 · 키 · 티켓).
typedef _Ticket = (String, String, String);

/// 🆕 R311 뷰어 페어링 클라이언트 — 앱에 하나(세션과 같은 삶 · 받은 한 벌을 쥐고 있다).
final class ViewerPairingClient {
  /// 만든다 — [session] = 앱의 세션 · [random] = 기기 id 원천(기본 `Random.secure()`) · [timeout] = 함수 부름 하나의 상한
  /// (함수가 가장 오래 걸려도 답하는 55초보다 길게).
  ViewerPairingClient(
    this._http,
    this._session, {
    Random? random,
    DateTime Function()? clock,
    this.timeout = const Duration(seconds: 60),
    this.echo = const Duration(seconds: 15),
    this.hold = const Duration(minutes: 15),
  }) : _random = random ?? Random.secure(),
       _clock = clock ?? DateTime.now;

  final http.Client _http;
  final ViewerAuthSession _session;
  final Random _random;
  final DateTime Function() _clock;

  /// 함수 부름 하나의 상한.
  final Duration timeout;

  /// 성공한 뒤 같은 QR 에 그 성공을 그대로 주는 동안(스캐너의 되풀이 — 주기 읽기 간격 15초와 같은 값).
  final Duration echo;

  /// 보관소에 쓰지 못한 한 벌을 쥐고 있는 동안(서버가 답한 때부터 — 티켓의 잠정 수명 15분과 같은 값).
  final Duration hold;

  /// 나가 있는 부름(마지막) — 같은 QR 은 함께 · 다른 QR 은 뒤에.
  _Run? _running;

  /// 서버가 마지막으로 페어링해 준 한 벌.
  _Claimed? _claimed;

  /// QR 에서 읽은 세 값으로 페어링한다 — [label] = 운영 폰 기기 목록에 보일 이름 · [platform] = 플랫폼 한 낱말(둘이 꼴이 아니면 [ArgumentError]).
  /// 그 밖의 실패 = 결과 값(던지지 않는다).
  Future<ViewerPairingResult> pair({
    required String projectUrl,
    required String publishableKey,
    required String ticketNonce,
    required String label,
    String? platform,
  }) async {
    final String name = _labelOf(label);
    if (name.isEmpty) {
      throw ArgumentError('label 이 비었다(app_device.label)');
    }
    if (platform != null && !_word.hasMatch(platform)) {
      throw ArgumentError('platform 이 한 낱말이 아니다(app_device.platform)');
    }
    final ViewerEndpoint? endpoint = viewerEndpointOf(
      projectUrl,
      publishableKey,
    );
    if (endpoint == null || !_word.hasMatch(ticketNonce)) {
      return const ViewerPairingResult._(ViewerPairingOutcome.notTicket);
    }
    final _Ticket ticket = (
      endpoint.base.toString(),
      publishableKey,
      ticketNonce,
    );
    final _Run? before = _running;
    if (before != null && before.ticket == ticket) return before.result;
    final _Run mine = _Run(
      ticket,
      _after(before, () => _pair(ticket, endpoint, name, platform)),
    );
    _running = mine;
    try {
      return await mine.result;
    } finally {
      if (identical(_running, mine)) _running = null;
    }
  }

  /// 앞 부름이 끝난 뒤에 한다(앞 부름의 오류는 그 부름의 것이다 — 뒤 부름을 막지 않는다).
  static Future<ViewerPairingResult> _after(
    _Run? before,
    Future<ViewerPairingResult> Function() body,
  ) async {
    try {
      await before?.result;
    } on Object {
      // 앞 부름이 이미 받았다.
    }
    return body();
  }

  /// 기기 이름 — 제어 글자는 빈칸으로 · 앞뒤 빈칸을 떼고 · [_kLabelMax]자까지(글자 단위 — 반쪽 글자 0).
  static String _labelOf(String label) => String.fromCharCodes(
    label.replaceAll(_control, ' ').trim().runes.take(_kLabelMax),
  ).trim();

  Future<ViewerPairingResult> _pair(
    _Ticket ticket,
    ViewerEndpoint endpoint,
    String label,
    String? platform,
  ) async {
    final _Claimed? last = _claimed;
    if (last != null && last.ticket == ticket) {
      final ViewerPairing? held = last.pairing;
      final Duration since = _clock().difference(last.at);
      final bool recent =
          !since.isNegative && since < (held == null ? echo : hold);
      if (recent) return held == null ? _paired : _adopt(last, held);
      _claimed = null; // 오래됐다(시계가 뒤로 갔다) — 버리고 서버에 묻는다.
    }
    final String deviceId = viewerUuidV4(_random);
    final http.Response? r = await _post(endpoint, <String, Object?>{
      PairingRpcParams.ticketNonce: ticket.$3,
      PairingRpcParams.deviceId: deviceId,
      PairingRpcParams.label: label,
      PairingRpcParams.platform: platform,
    });
    if (r == null) {
      return const ViewerPairingResult._(ViewerPairingOutcome.network);
    }
    final ViewerPairingResult unjudged = ViewerPairingResult._(
      ViewerPairingOutcome.server,
      statusCode: r.statusCode,
    );
    final Map<String, Object?>? body = _answerOf(r);
    if (body == null) return unjudged;
    final Object? code = body[PairingRpcColumns.code];
    if (code != null) {
      return switch (code) {
        PairingRpcResultCodes.ticketInvalid => _refused(
          ViewerPairingOutcome.ticketInvalid,
          PairingRpcResultCodes.ticketInvalid,
        ),
        PairingRpcResultCodes.ticketExpired => _refused(
          ViewerPairingOutcome.ticketExpired,
          PairingRpcResultCodes.ticketExpired,
        ),
        PairingRpcResultCodes.deviceNotEligible => _refused(
          ViewerPairingOutcome.deviceNotEligible,
          PairingRpcResultCodes.deviceNotEligible,
        ),
        _ => unjudged, // 모르는 글자의 뜻을 지어내지 않는다.
      };
    }
    final Object? refresh = body[_kRefreshToken];
    if (refresh is! String || body[_kDeviceId] != deviceId) return unjudged;
    final ViewerPairing? pairing = ViewerPairing.tryOf(
      projectUrl: ticket.$1,
      publishableKey: ticket.$2,
      deviceId: deviceId,
      refreshToken: refresh,
    );
    if (pairing == null) return unjudged;
    return _adopt(_claimed = _Claimed(ticket, pairing, _clock()), pairing);
  }

  static const ViewerPairingResult _paired = ViewerPairingResult._(
    ViewerPairingOutcome.paired,
  );

  static ViewerPairingResult _refused(ViewerPairingOutcome o, String code) =>
      ViewerPairingResult._(o, reasonCode: code);

  /// 받은 한 벌로 갈아탄다 — 갈아탔으면 그 한 벌을 버린다(다시 쓸 일이 없다 — 그 사이 회전한 토큰 · 다른 페어링을 되돌리지 않는다).
  Future<ViewerPairingResult> _adopt(_Claimed c, ViewerPairing pairing) async {
    try {
      await _session.adopt(pairing);
    } on ViewerSessionFailure {
      return const ViewerPairingResult._(ViewerPairingOutcome.vault);
    }
    c
      ..pairing = null
      ..at = _clock();
    return _paired;
  }

  /// 판정이 든 응답(200 · JSON 객체 · `code` 칸 있음 · 늘 UTF-8) · 아니면 null.
  static Map<String, Object?>? _answerOf(http.Response r) {
    if (r.statusCode != 200) return null;
    try {
      final Object? json = jsonDecode(utf8.decode(r.bodyBytes));
      return json is Map<String, Object?> &&
              json.containsKey(PairingRpcColumns.code)
          ? json
          : null;
    } on FormatException {
      return null;
    }
  }

  /// 함수를 한 번 부른다 — 응답을 받지 못했으면 null(상한을 넘긴 요청은 끊는다).
  Future<http.Response?> _post(
    ViewerEndpoint endpoint,
    Map<String, Object?> body,
  ) async {
    final Completer<void> abort = Completer<void>.sync();
    try {
      final http.AbortableRequest request =
          http.AbortableRequest(
              'POST',
              endpoint.base.replace(
                pathSegments: const <String>['functions', 'v1', _kFunction],
              ),
              abortTrigger: abort.future,
            )
            ..followRedirects =
                false // 티켓을 다른 곳으로 옮겨 싣지 않는다.
            ..headers['apikey'] = endpoint.publishableKey
            ..headers['content-type'] = 'application/json'
            ..bodyBytes = utf8.encode(jsonEncode(body));
      return await () async {
        return http.Response.fromStream(await _http.send(request));
      }().timeout(timeout);
    } on TimeoutException {
      abort.complete();
      return null;
    } on Object {
      return null;
    }
  }
}

/// 나가 있는 부름 하나.
final class _Run {
  _Run(this.ticket, this.result);

  final _Ticket ticket;
  final Future<ViewerPairingResult> result;
}

/// 서버가 페어링해 준 것.
final class _Claimed {
  _Claimed(this.ticket, this.pairing, this.at);

  final _Ticket ticket;

  /// 아직 보관소에 쓰지 못한 한 벌(🔴 비밀 — 메모리에만 · 쓰면 버린다).
  ViewerPairing? pairing;

  /// 서버가 답한 때 — 갈아탔으면(보관소에 썼으면) 그때.
  DateTime at;
}
