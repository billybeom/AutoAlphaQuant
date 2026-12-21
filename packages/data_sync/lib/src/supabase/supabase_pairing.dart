// 🆕 미결 247 ⓑ — 운영 폰 뷰어 페어링 클라이언트: 티켓 발급 · 뷰어 폐기(설계 13 §8 R323 · 01 §8 미결 247 ⓑ · R272 Y2 ⓑⓓ · Y9 E11m-c ·
// 계약 v1.41 §50 `PairingRpc*` · `PairingTicketLimits` · `PairingRpcResultCodes` · v1.45 §53 `PairingQrPayload` · 본문 =
// `sql/supabase_command_pairing_rpc.sql`).
//
// 🔵 RPC = `POST /rest/v1/rpc/pairing_ticket_issue` · `…/pairing_revoke`(공개 키 `apikey` + `Authorization: Bearer <접근 토큰>` ·
//    본문 = 계약 인자) · 반환 = 한 행(`code` · `epoch` · `expires_at` = 리스 반환 글자 — 배열 한 칸이어도 · 객체여도 받는다).
// 🔴 발급 차례(닫힌 쪽): ① 수명 = [PairingTicketLimits] 범위 밖이면 망 0 · [ArgumentError](부르는 쪽 결함 — 값 = 운영 설정 · 미결 182)
//    ② 논스 = `Random.secure()` 32바이트 base64url(43자 · X1 이전 티켓과 같은 글자 꼴) ③ **망에 나가기 전에** QR 한 벌
//    (`PairingQrPayload.of` — 금고의 주소 · 공개 키 + 논스)을 먼저 짓는다 — 못 지으면 망 0(그릴 수 없는 티켓을 서버에 남기지 않는다)
//    ④ 서버에는 sha256(논스 UTF-8) 16진 64 만 보낸다(본문에 평문 0 · 서버 `pairing_claim` 이 같은 식으로 대조) ⑤ 성공 = 그 한 벌 +
//    서버가 준 만료 시각(서버 `now()` + 수명 · 기기 시계 0) · 그 밖(거부 · 실패 · 답을 잃음) = 한 벌을 버린다(논스는 메모리에서 사라진다 —
//    답을 잃은 발급이 서버에 남긴 해시는 아무도 논스를 모르니 쓸 수 없고, 다음 발급이 바꿔 넣거나 수명이 지나면 죽는다).
// 🔴 폐기 = 같은 소유자의 뷰어 행 → `REVOKED`(이미 끊김 = 서버 성공 · 바뀜 0 — 두 번 눌러도 안전) · 답을 잃은 폐기는 «모름»(되었을 수 있다).
// 🔴 거부 = 서버가 돌려준 `code` 뿐 — RPC 마다 돌려줄 수 있는 코드만 받는다(발급 = 리스 2 ∪ `PAIRING_TICKET_INVALID` · 폐기 = 리스 2 ∪
//    `PAIRING_DEVICE_NOT_ELIGIBLE` · 그 밖 = 응답 꼴 아님) · HTTP 상태 · 오류 문장으로 코드를 짓지 않는다(K365).
// 🔴 해석기를 리스 RPC([SupabaseLeaseRpc])와 나누지 않은 까닭 = 성공의 꼴이 다르다(폐기 성공 = `expires_at` null · 리스 해석기는 그것을
//    꼴 아님으로 읽는다) — 실패 갈래 글자는 같은 [LeaseRpcFailure] 를 쓴다(같은 꼴 = 같은 글자).
// 🔴 논스 · QR 한 벌 · 토큰 · 주소 · 키는 어떤 문자열(`toString` · 오류 · 기록)에도 나오지 않는다 · 저장 0(메모리 · QR 위젯에만).
// 🆕 미결 423(설계 13 §8 R363) — 조회 전용 기기 목록 = [PairingRpc.viewers](읽기만 · 같은 http · 금고 · 로그인으로 기기 원장 읽기
//    `SupabaseDeviceLedger.viewers` 하나 — 실행 묶음 `pairingRpc` 칸 그대로라 부트스트랩 · 실행 묶음 0줄) · RLS `device_select_own` · SQL 0.

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:core_engine/core_engine.dart' show SecretVault;
import 'package:crypto/crypto.dart' show sha256;
import 'package:domain_contracts/domain_contracts.dart'
    show
        LeaseRpcResultCodes,
        PairingQrOutcome,
        PairingQrPayload,
        PairingRpcColumns,
        PairingRpcNames,
        PairingRpcParams,
        PairingRpcResultCodes,
        PairingTicketLimits;
import 'package:http/http.dart' as http;

import 'supabase_auth.dart';
import 'supabase_device_ledger.dart'
    show SupabaseDeviceLedger, ViewerDevicesRead;
import 'supabase_json.dart';
import 'supabase_lease.dart' show LeaseRpcFailure;
import 'supabase_server_time.dart';

/// 논스 바이트 수(base64url 43자 · 256비트).
const int kPairingNonceBytes = 32;

/// 발급이 서버에서 받을 수 있는 거부 코드(리스 공용 2 ∪ 티켓 무효).
final Set<String> kPairingIssueCodes = <String>{
  LeaseRpcResultCodes.lost,
  LeaseRpcResultCodes.deviceNotEligible,
  PairingRpcResultCodes.ticketInvalid,
};

/// 폐기가 서버에서 받을 수 있는 거부 코드(리스 공용 2 ∪ 기기 자격).
final Set<String> kPairingRevokeCodes = <String>{
  LeaseRpcResultCodes.lost,
  LeaseRpcResultCodes.deviceNotEligible,
  PairingRpcResultCodes.deviceNotEligible,
};

final RegExp _offset = RegExp(r'(Z|[+-]\d\d:?\d\d)$');

/// 🆕 페어링 RPC 한 번의 결과(발급 · 폐기) — 🔴 토큰 · 논스 · QR 값 없음.
class PairingRpcResult {
  /// 서버가 답했다(`code` = null 이면 성공).
  const PairingRpcResult.answered({required this.code, required this.epoch})
    : failure = null,
      statusCode = null,
      inputCode = null;

  /// 답을 받지 못했다 · 망에 나가지 않았다.
  const PairingRpcResult.failed(
    LeaseRpcFailure this.failure, {
    this.statusCode,
    this.inputCode,
  }) : code = null,
       epoch = null;

  /// 서버 거부 코드(성공 · 실패 = null).
  final String? code;

  /// 서버가 본 지금 리스 epoch(거부 · 실패면 null 일 수 있다).
  final int? epoch;

  /// 답을 받지 못한 까닭(답했으면 null).
  final LeaseRpcFailure? failure;

  /// HTTP 상태(있으면).
  final int? statusCode;

  /// 🔴 [LeaseRpcFailure.config] 가운데 QR 한 벌을 짓지 못한 까닭(`SupabaseInputResultCodes` · `PairingQrResultCodes` — 서버 거부 아님 ·
  /// 망 0) · 그 밖 = null.
  final String? inputCode;

  /// 서버가 받아들였다.
  bool get ok => failure == null && code == null;

  @override
  String toString() => failure != null
      ? 'PairingRpcResult(${failure!.name}'
            '${statusCode == null ? '' : ' · HTTP $statusCode'}'
            '${inputCode == null ? '' : ' · $inputCode'})'
      : 'PairingRpcResult(${code ?? 'OK'} · epoch $epoch)';
}

/// 🆕 발급된 티켓 — QR 한 벌 + 서버 만료 시각. 🔴 [payload] = QR 위젯에만(VM · 기록 · 클립보드 · 원장 0) · 저장 0.
final class PairingTicket {
  PairingTicket._(this.payload, this.expiresAtUtc);

  /// QR 에 그릴 한 벌(`payload.encode()` = QR 글자). 🔴 비밀.
  final PairingQrPayload payload;

  /// 서버가 정한 만료 시각(서버 `now()` + 수명 · UTC).
  final DateTime expiresAtUtc;

  /// [trustedNowUtc](신뢰 시각 — 기기 시계 아님)에 아직 살아 있나.
  bool liveAt(DateTime trustedNowUtc) =>
      trustedNowUtc.toUtc().isBefore(expiresAtUtc);

  @override
  String toString() => 'PairingTicket(…)';
}

/// 🆕 발급 한 번 — [result] 가 성공일 때만 [ticket] 이 있다.
final class PairingIssueOutcome {
  const PairingIssueOutcome._(this.result, this.ticket);

  /// 서버 답 · 실패.
  final PairingRpcResult result;

  /// 성공한 티켓(그 밖 = null).
  final PairingTicket? ticket;

  @override
  String toString() => 'PairingIssueOutcome($result)';
}

/// 🆕 페어링 RPC 포트(운영 앱 처리기가 HTTP 없이 시험되게 · 구현 = [SupabasePairingRpc]).
abstract interface class PairingRpc {
  /// 티켓을 낸다(이 기기 [deviceId] · 쥔 리스 [epoch] · 수명 [ttlMinutes] 분).
  Future<PairingIssueOutcome> issueTicket({
    required String deviceId,
    required int epoch,
    required int ttlMinutes,
  });

  /// 뷰어 [targetDeviceId] 를 끊는다(이 기기 [deviceId] · 쥔 리스 [epoch]).
  Future<PairingRpcResult> revoke({
    required String deviceId,
    required int epoch,
    required String targetDeviceId,
  });

  /// 🆕 미결 423(R363) — 이 소유자의 조회 전용 기기 목록(읽기만 · 쓰기 0 · 리스 · 생체 0 — 보기는 권한을 바꾸지 않는다).
  Future<ViewerDevicesRead> viewers();
}

/// 🆕 운영 폰 뷰어 페어링 클라이언트(계약 이름 · 인자 · 반환 칸 그대로).
class SupabasePairingRpc implements PairingRpc {
  /// 만든다 — 연결 칸 = [vault] · 접근 토큰 = [auth] · 논스 원천 = [random](기본 `Random.secure()` · 시험 = 고정 씨앗).
  SupabasePairingRpc(
    this._http,
    this._vault,
    this._auth, {
    Random? random,
    this.timeout = const Duration(seconds: 10),
  }) : _random = random ?? Random.secure();

  final http.Client _http;
  final SecretVault _vault;
  final SupabaseAuth _auth;
  final Random _random;

  /// 한 번의 상한.
  final Duration timeout;

  /// 🆕 R363 — 조회 전용 기기 목록 읽기(같은 연결 · 같은 로그인 · 같은 상한).
  late final SupabaseDeviceLedger _ledger = SupabaseDeviceLedger(
    _http,
    _vault,
    _auth,
    timeout: timeout,
  );

  @override
  Future<ViewerDevicesRead> viewers() => _ledger.viewers();

  @override
  Future<PairingIssueOutcome> issueTicket({
    required String deviceId,
    required int epoch,
    required int ttlMinutes,
  }) async {
    if (ttlMinutes < PairingTicketLimits.ttlMinutesMin ||
        ttlMinutes > PairingTicketLimits.ttlMinutesMax) {
      throw ArgumentError.value(
        ttlMinutes,
        'ttlMinutes',
        'PairingTicketLimits 밖',
      );
    }
    PairingIssueOutcome fail(LeaseRpcFailure f, {int? status, String? input}) =>
        PairingIssueOutcome._(
          PairingRpcResult.failed(f, statusCode: status, inputCode: input),
          null,
        );
    final (Uri, String)? cfg = await _config();
    if (cfg == null) return fail(LeaseRpcFailure.config);
    final String nonce = _nonce();
    // 🔴 QR 한 벌을 먼저 — 못 지으면 서버에 티켓을 남기지 않는다.
    final PairingQrOutcome qr = PairingQrPayload.of(
      projectUrl: cfg.$1.toString(),
      publishableKey: cfg.$2,
      ticketNonce: nonce,
    );
    final PairingQrPayload? payload = qr.payload;
    if (payload == null) {
      return fail(LeaseRpcFailure.config, input: qr.reasonCode);
    }
    final _Answer a = await _call(
      cfg,
      PairingRpcNames.ticketIssue,
      <String, Object?>{
        PairingRpcParams.deviceId: deviceId,
        PairingRpcParams.epoch: epoch,
        PairingRpcParams.ticketNonceHash: sha256
            .convert(utf8.encode(nonce))
            .toString(),
        PairingRpcParams.ticketTtlMinutes: ttlMinutes,
      },
      kPairingIssueCodes,
    );
    final PairingRpcResult r = a.result;
    if (!r.ok) return PairingIssueOutcome._(r, null);
    // 성공 = 만료 시각이 있어야 한다(없으면 꼴 아님 — 그릴 수 없다).
    final DateTime? exp = a.expiresAtUtc;
    if (exp == null) {
      return fail(LeaseRpcFailure.badResponse, status: 200);
    }
    return PairingIssueOutcome._(r, PairingTicket._(payload, exp));
  }

  @override
  Future<PairingRpcResult> revoke({
    required String deviceId,
    required int epoch,
    required String targetDeviceId,
  }) async {
    final (Uri, String)? cfg = await _config();
    if (cfg == null) {
      return const PairingRpcResult.failed(LeaseRpcFailure.config);
    }
    final _Answer a = await _call(
      cfg,
      PairingRpcNames.revoke,
      <String, Object?>{
        PairingRpcParams.deviceId: deviceId,
        PairingRpcParams.epoch: epoch,
        PairingRpcParams.targetDeviceId: targetDeviceId,
      },
      kPairingRevokeCodes,
    );
    // 폐기 성공 = 만료 시각 없음(있으면 꼴 아님).
    if (a.result.ok && a.expiresAtUtc != null) {
      return const PairingRpcResult.failed(
        LeaseRpcFailure.badResponse,
        statusCode: 200,
      );
    }
    return a.result;
  }

  /// base64url 43자(덧붙임 `=` 없음).
  String _nonce() {
    final List<int> b = List<int>.generate(
      kPairingNonceBytes,
      (_) => _random.nextInt(256),
    );
    return base64Url.encode(b).replaceAll('=', '');
  }

  Future<(Uri, String)?> _config() async {
    try {
      final String? url = await _vault.read(SupabaseSecretIds.projectUrl);
      final String? key = await _vault.read(SupabaseSecretIds.publishableKey);
      if (url == null || key == null) return null;
      final Uri? base = supabaseProjectUri(url);
      if (base == null || supabasePublishableKeyProblem(key) != null) {
        return null;
      }
      return (base, key.trim());
    } on Object {
      return null;
    }
  }

  Future<http.Response?> _post(
    Uri uri,
    String key,
    String token,
    String body,
  ) async {
    try {
      return await _http
          .post(
            uri,
            headers: <String, String>{
              'apikey': key,
              'authorization': 'Bearer $token',
              'content-type': 'application/json',
            },
            body: body,
          )
          .timeout(timeout);
    } on Exception {
      return null;
    }
  }

  Future<_Answer> _call(
    (Uri, String) cfg,
    String name,
    Map<String, Object?> args,
    Set<String> codes,
  ) async {
    _Answer fail(LeaseRpcFailure f, [int? status]) =>
        _Answer(PairingRpcResult.failed(f, statusCode: status), null);
    final Uri uri = cfg.$1.replace(
      pathSegments: <String>['rest', 'v1', 'rpc', name],
    );
    final String body = jsonEncode(args);
    String? token = await _auth.accessToken();
    if (token == null) return fail(LeaseRpcFailure.notSignedIn);
    http.Response? r = await _post(uri, cfg.$2, token, body);
    if (r != null && (r.statusCode == 401 || r.statusCode == 403)) {
      // 접근 토큰이 서버에서 먼저 죽었다 — 한 번만 새로 받아 다시.
      token = await _auth.accessToken(forceRefresh: true);
      if (token == null) return fail(LeaseRpcFailure.notSignedIn);
      r = await _post(uri, cfg.$2, token, body);
    }
    if (r == null) return fail(LeaseRpcFailure.network);
    final int c = r.statusCode;
    if (c == 401 || c == 403) return fail(LeaseRpcFailure.unauthorized, c);
    if (c >= 500) return fail(LeaseRpcFailure.server, c);
    if (c != 200) return fail(LeaseRpcFailure.badResponse, c);
    return _parse(r, codes) ?? fail(LeaseRpcFailure.badResponse, c);
  }

  /// 한 행(배열 한 칸 · 객체) → 답 — 꼴 · 이 RPC 가 돌려줄 수 없는 코드 = null.
  static _Answer? _parse(http.Response r, Set<String> codes) {
    Object? body = supabaseJsonOf(r);
    if (body is List) {
      if (body.length != 1) return null;
      body = body.single;
    }
    if (body is! Map<String, Object?>) return null;
    final Object? code = body[PairingRpcColumns.code];
    final Object? epoch = body[PairingRpcColumns.epoch];
    final Object? exp = body[PairingRpcColumns.expiresAt];
    if (code != null && (code is! String || !codes.contains(code))) {
      return null;
    }
    if (epoch != null && epoch is! int) return null;
    DateTime? expiresAt;
    if (exp != null) {
      if (exp is! String || !_offset.hasMatch(exp)) return null;
      expiresAt = DateTime.tryParse(exp)?.toUtc();
      if (expiresAt == null) return null;
    }
    // 성공 = 지금 epoch 가 있어야 한다 · 거부 = 만료 시각 0.
    if (code == null && epoch == null) return null;
    if (code != null && expiresAt != null) return null;
    return _Answer(
      PairingRpcResult.answered(code: code as String?, epoch: epoch as int?),
      expiresAt,
    );
  }
}

/// 해석한 한 행(결과 + 만료 시각).
final class _Answer {
  const _Answer(this.result, this.expiresAtUtc);
  final PairingRpcResult result;
  final DateTime? expiresAtUtc;
}
