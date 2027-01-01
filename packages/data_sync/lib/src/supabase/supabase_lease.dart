// operator 리스 RPC 클라이언트 · 원격 리스 판정(E11k-e1 · 설계 13 §8 R215 · 06 M4-3 · X1-1 · R43 D3 · R70 D8 · R71 L3 ·
// 계약 v1.29 `schema/supabase_rpc.dart` · `LeaseRpcResultCodes`).
//
// 🔵 RPC = `POST /rest/v1/rpc/<이름>`(공개 키 `apikey` + `Authorization: Bearer <접근 토큰>` · 본문 = 계약 인자 이름) ·
//    반환 = 한 행(`code` · `epoch` · `expires_at` — 배열 한 칸이어도 · 객체여도 받는다). `code` = 계약 거부 사전 ∪ null(성공).
// 🔴 클라이언트는 HTTP 상태 · 오류 문장으로 거부 코드를 짓지 않는다(계약) — 거부 = 서버가 돌려준 `code` 뿐. HTTP 실패 = 모름 쪽.
// 🔴 판정(당겨 쓰는 리스 · 주문 직전 · R71 L1 · L2):
//    · 이 기기가 쥔 epoch(sync_state SUPABASE `operator_epoch`) > 0 → `lease_renew` · `LEASE_LOST` 면 🆕 서버 epoch = 쥔 epoch 일 때만
//      `lease_claim` 한 번(만료 · 같은 기기 = 되찾음 · 다른 기기가 쥠 = `LEASE_HELD_BY_OTHER`) · 🆕 다르면 클레임 0 · 봉인(리뷰 3차 C-1 ·
//      01 §8 미결 236 ⓐ · R267 — 다른 기기 인계 · 회수가 끼었다).
//    · epoch 0(쥔 적 없음) → 클레임하지 않는다 = 무효(첫 클레임 = 복구 코드 해시가 드는 명시 흐름 · 다른 기기에서 넘어오기 = X1).
//    · 성공 = 유효 + sync_state SUPABASE 행(epoch · `last_ok_at` · OK) · 서버 거부 = 무효 · 망 · 인증 · 꼴 = 모름(🔴 둘 다 막는다).
// 🔴 이 판정은 실전 · 브로커 모의만 쓴다(`simInternal` = 로컬 단독 리스 그대로 · R70 D8) — 배선 = E11k-e3.
// 🔴 토큰 · 주소 · 키 · 복구 코드는 어떤 문자열(`toString` · 오류 · 기록)에도 나오지 않는다.
// 🆕 E11k-e3(설계 13 §8 R229) — ① 운영 기기 행 등록(`POST /rest/v1/app_device` · 계약 v1.34 RLS `device_insert_viewer_only` —
//    `auth_uid = owner_uid = 로그인 사용자` · viewer · PENDING · 201 = 넣음 · 409 = 이미 있음 → 둘 다 다음 · 승격 = 리스 RPC) ·
//    ② «쥔 epoch» = sync_state 행이 없거나 0 이면 이 기기의 첫 클레임 기록(`claimedEpoch` · 복구 카드 — 실전 원장은 simToAuto
//    때 처음 생겨 온보딩 첫 클레임을 그 원장에 적을 수 없다) · 🔴 기록이 0 이면 여전히 자동 클레임 0 ·
//    ③ 성공 기록이 SUPABASE 행의 상태(파생 FORK · PUSH_*)를 덮지 않는다(새 행만 OK · 같은 행 = 파생 대상 · 끈적 FORK).
// 🆕 D9e1(설계 13 §8 R339 · 계약 v1.37 01 §46 K324 · K325 · 01 §8 미결 228 ⓑ) X1 계획 이전 리스 넘김 — [SupabaseLeaseRpc.retire]
//    (`device_retire` · 옛 폰 «RETIRED 서명» · 성공 `expiresAtUtc` = **티켓 만료**) · [SupabaseLeaseRpc.claim] `ticketNonce`(새 폰 ·
//    `p_ticket_nonce`). 받는 거부 = `LeaseRpcResultCodes` ∪ `LeaseHandoverResultCodes`(클레임 · 은퇴만 — 갱신 · 회수 = 앞 사전만).
//    🔴 논스가 없으면 셋째 인자를 보내지 않는다 — 이주 SQL 전 서버(두 인자 `lease_claim`)에서도 지금 클레임이 그대로 돈다.
//    🔴 이주 SQL 전 서버의 `device_retire` = PostgREST 404 → [LeaseRpcFailure.badResponse](HTTP 404 · 모름 쪽 · 은퇴 0).
//    🔴 논스 평문 · 논스 해시는 어떤 문자열(`toString` · 오류 · 기록)에도 나오지 않는다.

import 'dart:async';
import 'dart:convert';

import 'package:core_engine/core_engine.dart';
import 'package:domain_contracts/domain_contracts.dart'
    show
        Clock,
        LeaseHandoverResultCodes,
        LeaseHandoverRpcNames,
        LeaseHandoverRpcParams,
        LeaseRpcColumns,
        LeaseRpcNames,
        LeaseRpcParams,
        LeaseRpcResultCodes;
import 'package:http/http.dart' as http;
import 'package:sqlite3/sqlite3.dart';

import '../local/lease_store.dart'
    show RecordedLeaseGate, kLeaseSyncTarget, sealLeaseRow;
import 'supabase_auth.dart';
import 'supabase_json.dart';
import 'supabase_server_time.dart';

/// 🆕 리스 RPC 실패(서버 거부가 아닌 것 — 전부 «모름» 쪽).
enum LeaseRpcFailure {
  /// 연결 칸 없음 · 꼴 아님 · 금고 실패.
  config,

  /// 로그인 세션 없음 · 잃음(접근 토큰 없음).
  notSignedIn,

  /// 401 · 403(토큰을 새로 받아 한 번 더 해도).
  unauthorized,

  /// 서버 오류(5xx).
  server,

  /// 그 밖의 HTTP · 응답 꼴 · 모르는 코드.
  badResponse,

  /// 망 · 시간 초과.
  network,
}

/// 🆕 리스 RPC 한 번의 결과 — 🔴 토큰 · 복구 코드 없음.
class LeaseRpcResult {
  /// 서버가 답했다(거부 코드 · null = 성공).
  const LeaseRpcResult.answered({
    required this.code,
    required this.epoch,
    required this.expiresAtUtc,
  }) : failure = null,
       authFailure = null,
       statusCode = null;

  /// 답을 못 받았다(🆕 R458 [authFailure] = 접근 토큰을 못 받은 까닭).
  const LeaseRpcResult.failed(
    LeaseRpcFailure this.failure, {
    this.statusCode,
    this.authFailure,
  }) : code = null,
       epoch = null,
       expiresAtUtc = null;

  /// 서버 거부 코드(`LeaseRpcResultCodes` · 🆕 클레임 · 은퇴 = `LeaseHandoverResultCodes` 도 · 성공 = null · 실패 = null).
  final String? code;

  /// 리스 epoch(서버 값).
  final int? epoch;

  /// 리스 만료 시각(서버 `now()` 기준 · 🆕 [SupabaseLeaseRpc.retire] 성공 = 넘김 티켓 만료 시각).
  final DateTime? expiresAtUtc;

  /// 답을 못 받은 까닭(답했으면 null).
  final LeaseRpcFailure? failure;

  /// 🆕 R458(01 §8 미결 644 ⓐ) — [LeaseRpcFailure.notSignedIn] 일 때 접근 토큰을 못 받은 진짜 까닭(그 밖 = null).
  /// 🔴 망이 끊겨 새로고침을 못 한 것도 `notSignedIn` 이다 — 사람 몫(로그인 풀림)과 저절로 풀릴 것(망 · 서버)을 가르려면 이 칸을 본다.
  final SupabaseAuthFailure? authFailure;

  /// HTTP 상태(있으면).
  final int? statusCode;

  /// 리스를 얻었다 · 이어 쥐었다.
  bool get granted => failure == null && code == null && epoch != null;

  @override
  String toString() => failure != null
      ? 'LeaseRpcResult(${failure!.name}'
            '${statusCode == null ? '' : ' · HTTP $statusCode'})'
      : 'LeaseRpcResult(${code ?? 'OK'} · epoch $epoch)';
}

/// 🆕 R505(01 §8 미결 783 ⓐ) — 접근 토큰을 못 받은 까닭 → 실패 종류: 망 · 서버 · 과속 = 기다리면 풀린다(로그인은 그대로다) · 그 밖 =
/// 로그인부터([LeaseRpcFailure.notSignedIn]).
LeaseRpcFailure leaseFailureOfAuth(SupabaseAuthFailure? why) => switch (why) {
  SupabaseAuthFailure.network => LeaseRpcFailure.network,
  SupabaseAuthFailure.server ||
  SupabaseAuthFailure.rateLimited => LeaseRpcFailure.server,
  null ||
  SupabaseAuthFailure.notConfigured ||
  SupabaseAuthFailure.badConfig ||
  SupabaseAuthFailure.vault ||
  SupabaseAuthFailure.badInput ||
  SupabaseAuthFailure.notSignedIn ||
  SupabaseAuthFailure.invalidCredentials ||
  SupabaseAuthFailure.sessionLost ||
  SupabaseAuthFailure.unauthorized ||
  SupabaseAuthFailure.badResponse => LeaseRpcFailure.notSignedIn,
};

final RegExp _offset = RegExp(r'(Z|[+-]\d\d:?\d\d)$');

/// 🆕 넘김 티켓 논스 해시 꼴(sha256 16진 64 · 소문자 — 서버 `device_retire` 와 같은 글자).
final RegExp _nonceHash = RegExp(r'^[0-9a-f]{64}$');

/// 갱신 · 회수가 받는 거부(앞 사전 5).
const Set<String> _leaseCodes = LeaseRpcResultCodes.values;

/// 🆕 클레임 · 은퇴가 받는 거부(앞 사전 5 ∪ 넘김 3).
final Set<String> _handoverCodes = <String>{
  ...LeaseRpcResultCodes.values,
  ...LeaseHandoverResultCodes.values,
};

/// 🆕 리스 RPC 클라이언트(계약 표 이름 · 인자 · 반환 칸 그대로).
class SupabaseLeaseRpc {
  /// 만든다 — 연결 칸 = [vault] · 접근 토큰 = [auth].
  SupabaseLeaseRpc(
    this._http,
    this._vault,
    this._auth, {
    this.timeout = const Duration(seconds: 10),
  });

  final http.Client _http;
  final SecretVault _vault;
  final SupabaseAuth _auth;

  /// 한 번의 상한.
  final Duration timeout;

  /// 클레임(첫 클레임 = [recoveryCodeHash] 필수 · 그 밖 = null).
  ///
  /// 🆕 [ticketNonce] = 넘김 티켓 논스 평문(새 폰 · QR 에서 읽은 값 · 🔴 쥐지 않는다) — 대기 티켓이 있으면 서버가 sha256 으로 대조한다
  /// (`LEASE_TICKET_REQUIRED` · `LEASE_TICKET_INVALID` · `LEASE_TICKET_EXPIRED`). null = 셋째 인자를 보내지 않는다(이주 SQL 전 서버 그대로).
  Future<LeaseRpcResult> claim({
    required String deviceId,
    String? recoveryCodeHash,
    String? ticketNonce,
  }) {
    if (ticketNonce != null && ticketNonce.isEmpty) {
      throw ArgumentError.value('(가림)', 'ticketNonce', '빈칸 — 없으면 null');
    }
    return _call(LeaseRpcNames.claim, <String, Object?>{
      LeaseRpcParams.deviceId: deviceId,
      LeaseRpcParams.recoveryCodeHash: recoveryCodeHash,
      if (ticketNonce != null) LeaseHandoverRpcParams.ticketNonce: ticketNonce,
    }, _handoverCodes);
  }

  /// 갱신(보유 ∧ 같은 epoch ∧ 만료 전).
  Future<LeaseRpcResult> renew({
    required String deviceId,
    required int epoch,
  }) => _call(LeaseRpcNames.renew, <String, Object?>{
    LeaseRpcParams.deviceId: deviceId,
    LeaseRpcParams.epoch: epoch,
  }, _leaseCodes);

  /// 🆕 E11k-e3(R229) — 운영 기기 행 등록(자기 기기 · viewer · PENDING — 승격 = [claim] 성공 때 서버) ·
  /// null = 넣음 · 이미 있음(409) · 그 밖 = 실패 종류(로그인 사용자 id 없음 = [LeaseRpcFailure.notSignedIn] · 🆕 R505 토큰을 못 받음 =
  /// 그 까닭대로 [leaseFailureOfAuth]).
  Future<LeaseRpcFailure?> registerDevice({
    required String deviceId,
    required String label,
    required String platform,
  }) async {
    final (Uri, String)? cfg = await _config();
    if (cfg == null) return LeaseRpcFailure.config;
    final Uri uri = cfg.$1.replace(
      pathSegments: const <String>['rest', 'v1', 'app_device'],
    );
    Map<String, Object?>? row(String? uid) => uid == null
        ? null
        : <String, Object?>{
            'device_id': deviceId,
            'label': label,
            'role': 'viewer',
            'status': 'PENDING',
            'platform': platform,
            'owner_uid': uid,
            'auth_uid': uid,
          };
    SupabaseAuthFailure? why;
    String? token;
    (token, why) = await _auth.accessTokenOrFailure();
    Map<String, Object?>? body = row(_auth.userId);
    if (token == null || body == null) return leaseFailureOfAuth(why);
    http.Response? r = await _post(uri, cfg.$2, token, body, minimal: true);
    if (r != null && (r.statusCode == 401 || r.statusCode == 403)) {
      (token, why) = await _auth.accessTokenOrFailure(forceRefresh: true);
      body = row(_auth.userId);
      if (token == null || body == null) return leaseFailureOfAuth(why);
      r = await _post(uri, cfg.$2, token, body, minimal: true);
    }
    if (r == null) return LeaseRpcFailure.network;
    final int c = r.statusCode;
    // 201 = 넣음 · 409 = 같은 기기 id 행이 이미 있다(기기 하나 = 행 하나 · 자격 판정 = 리스 RPC).
    if (c == 201 || c == 409) return null;
    if (c == 401 || c == 403) return LeaseRpcFailure.unauthorized;
    if (c >= 500) return LeaseRpcFailure.server;
    return LeaseRpcFailure.badResponse;
  }

  /// 비상 회수(X1-3 ① · 🔴 [recoveryCode] = 평문 — 이 호출에만 · 쥐지 않는다).
  Future<LeaseRpcResult> revoke({
    required String deviceId,
    required String recoveryCode,
    required String newRecoveryCodeHash,
  }) => _call(LeaseRpcNames.revoke, <String, Object?>{
    LeaseRpcParams.deviceId: deviceId,
    LeaseRpcParams.recoveryCode: recoveryCode,
    LeaseRpcParams.newRecoveryCodeHash: newRecoveryCodeHash,
  }, _leaseCodes);

  /// 🆕 옛 폰 은퇴(X1-2 «RETIRED 서명» · `device_retire` · 계약 v1.37 K324) — 한 트랜잭션: 이 기기 RETIRED · 리스 즉시 만료 · 넘김 티켓
  /// 해시 · 만료. [epoch] = 이 기기가 쥔 리스 세대 · [ticketNonceHash] = 논스 sha256 16진 64(소문자 · 평문 0) · [ticketTtlMinutes] = 운영
  /// 설정 `migration.ticket_ttl_minutes`(잠정 값 · 이 클라이언트가 값을 정하지 않는다). 성공 `expiresAtUtc` = **티켓 만료**(엔진
  /// `TransferTicket.exp` 원천) · 같은 epoch 다시 부름 = 티켓 교체(재발급 · 응답 잃은 재시도). 꼴이 틀린 인자 = [ArgumentError](호출 0).
  Future<LeaseRpcResult> retire({
    required String deviceId,
    required int epoch,
    required String ticketNonceHash,
    required int ticketTtlMinutes,
  }) {
    if (epoch < 1) {
      throw ArgumentError.value(epoch, 'epoch', '1 이상(쥔 리스 세대)');
    }
    if (!_nonceHash.hasMatch(ticketNonceHash)) {
      throw ArgumentError.value('(가림)', 'ticketNonceHash', 'sha256 16진 64 소문자');
    }
    if (ticketTtlMinutes < 1) {
      throw ArgumentError.value(ticketTtlMinutes, 'ticketTtlMinutes', '1 이상');
    }
    return _call(LeaseHandoverRpcNames.retire, <String, Object?>{
      LeaseRpcParams.deviceId: deviceId,
      LeaseRpcParams.epoch: epoch,
      LeaseHandoverRpcParams.ticketNonceHash: ticketNonceHash,
      LeaseHandoverRpcParams.ticketTtlMinutes: ticketTtlMinutes,
    }, _handoverCodes);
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
    Object body, {
    bool minimal = false,
  }) async {
    try {
      return await _http
          .post(
            uri,
            headers: <String, String>{
              'apikey': key,
              'authorization': 'Bearer $token',
              'content-type': 'application/json',
              // 넣은 행을 돌려받지 않는다(SELECT 정책과 무관하게 201).
              if (minimal) 'prefer': 'return=minimal',
            },
            body: jsonEncode(body),
          )
          .timeout(timeout);
    } on Exception {
      return null;
    }
  }

  Future<LeaseRpcResult> _call(
    String name,
    Map<String, Object?> args,
    Set<String> codes,
  ) async {
    final (Uri, String)? cfg = await _config();
    if (cfg == null) {
      return const LeaseRpcResult.failed(LeaseRpcFailure.config);
    }
    final Uri uri = cfg.$1.replace(
      pathSegments: <String>['rest', 'v1', 'rpc', name],
    );
    // 🆕 R458 — 토큰을 못 받으면 그 까닭도 싣는다(망 끊김 ≠ 로그인 풀림 · 실패 종류는 그대로).
    SupabaseAuthFailure? why;
    String? token;
    (token, why) = await _auth.accessTokenOrFailure();
    if (token == null) {
      return LeaseRpcResult.failed(
        LeaseRpcFailure.notSignedIn,
        authFailure: why,
      );
    }
    http.Response? r = await _post(uri, cfg.$2, token, args);
    if (r != null && (r.statusCode == 401 || r.statusCode == 403)) {
      // 접근 토큰이 서버에서 먼저 죽었다 — 한 번만 새로 받아 다시.
      (token, why) = await _auth.accessTokenOrFailure(forceRefresh: true);
      if (token == null) {
        return LeaseRpcResult.failed(
          LeaseRpcFailure.notSignedIn,
          authFailure: why,
        );
      }
      r = await _post(uri, cfg.$2, token, args);
    }
    if (r == null) return const LeaseRpcResult.failed(LeaseRpcFailure.network);
    final int c = r.statusCode;
    if (c == 401 || c == 403) {
      return LeaseRpcResult.failed(LeaseRpcFailure.unauthorized, statusCode: c);
    }
    if (c >= 500) {
      return LeaseRpcResult.failed(LeaseRpcFailure.server, statusCode: c);
    }
    if (c != 200) {
      return LeaseRpcResult.failed(LeaseRpcFailure.badResponse, statusCode: c);
    }
    return _parse(r, codes) ??
        LeaseRpcResult.failed(LeaseRpcFailure.badResponse, statusCode: c);
  }

  /// 한 행(배열 한 칸 · 객체) → 결과 — 꼴 · [codes] 밖 코드 = null.
  static LeaseRpcResult? _parse(http.Response r, Set<String> codes) {
    Object? body = supabaseJsonOf(r);
    if (body is List) {
      if (body.length != 1) return null;
      body = body.single;
    }
    if (body is! Map<String, Object?>) return null;
    final Object? code = body[LeaseRpcColumns.code];
    final Object? epoch = body[LeaseRpcColumns.epoch];
    final Object? exp = body[LeaseRpcColumns.expiresAt];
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
    // 성공 = epoch · 만료 둘 다 있어야 한다.
    if (code == null && (epoch == null || expiresAt == null)) return null;
    return LeaseRpcResult.answered(
      code: code as String?,
      epoch: epoch as int?,
      expiresAtUtc: expiresAt,
    );
  }
}

/// 🆕 원격 리스 판정(당겨 쓰는 리스 — `SqliteLeaseGate(remote:)` 자리 · R71 L3).
class SupabaseLeaseGate implements LeaseGate, RecordedLeaseGate {
  /// 만든다 — [db] = 이 모드의 원장(sync_state SUPABASE 행) · [deviceId] = 이 기기(`app_device.device_id`) ·
  /// 🆕 R229 [claimedEpoch] = 이 기기의 첫 클레임 기록 epoch(복구 카드 · 없음 = 0 · 원장 행이 없을 때만 읽는다).
  SupabaseLeaseGate(
    this._rpc,
    this._db, {
    required this.deviceId,
    required this._clock,
    this._claimedEpoch,
  });

  final SupabaseLeaseRpc _rpc;
  final Database _db;
  final Clock _clock;
  final int Function()? _claimedEpoch;

  /// 이 기기 id.
  final String deviceId;

  /// 마지막 판정의 RPC 결과(진단 · 시험용 · 없음 = null).
  LeaseRpcResult? last;

  int _heldEpoch() {
    final ResultSet rs = _db.select(
      'SELECT operator_epoch FROM sync_state WHERE target = ?',
      <Object?>[kLeaseSyncTarget],
    );
    final int held = rs.isEmpty ? 0 : rs.first['operator_epoch'] as int;
    if (held > 0) return held;
    // 🆕 R229 — 이 원장에 쥔 기록이 없으면 이 기기의 첫 클레임 기록(복구 카드) · 없음 = 0(자동 클레임 0 그대로).
    final int Function()? claimed = _claimedEpoch;
    return claimed == null ? 0 : claimed();
  }

  void _record(int epoch) {
    final String now = _clock.nowUtc().toUtc().toIso8601String();
    // 🔴 봉인된 행은 바꾸지 않는다(봉인 해제 = X1 재클레임 흐름).
    // 🆕 R229 — 있는 행의 상태는 그대로(SUPABASE = 파생 대상 — FORK · PUSH_* 를 리스 성공이 지우지 않는다) · 새 행만 OK.
    _db.execute(
      'INSERT INTO sync_state (target, last_ok_at, status, operator_epoch, updated_at) '
      "VALUES (?, ?, 'OK', ?, ?) "
      'ON CONFLICT(target) DO UPDATE SET last_ok_at = excluded.last_ok_at, '
      'operator_epoch = excluded.operator_epoch, updated_at = excluded.updated_at '
      "WHERE sync_state.status <> 'SEALED'",
      <Object?>[kLeaseSyncTarget, now, epoch, now],
    );
  }

  LeaseVerdict _verdict(LeaseRpcResult r) {
    last = r;
    if (r.failure != null) return LeaseVerdict.unknown;
    if (r.granted) {
      _record(r.epoch!);
      return LeaseVerdict.valid;
    }
    return LeaseVerdict.invalid;
  }

  @override
  Future<LeaseVerdict> check() async {
    final int held = _heldEpoch();
    if (held <= 0) {
      // 쥔 적 없음 — 첫 클레임은 복구 코드가 드는 명시 흐름(자동 클레임 0).
      last = null;
      return LeaseVerdict.invalid;
    }
    final LeaseRpcResult renewed = await _rpc.renew(
      deviceId: deviceId,
      epoch: held,
    );
    if (renewed.code == LeaseRpcResultCodes.lost) {
      // 🆕 리뷰 3차 C-1 · D-01(01 §8 미결 236 ⓐ · R267) — 되찾기는 서버 epoch = 쥔 epoch(= 이 기기가 쥔 뒤 아무도 안 가져감 ·
      //    만료만) 일 때 한 번뿐이다. 다르면 그 사이 다른 기기 인계 · 회수(lease_revoke)가 끼었다 — 이 원장은 낡았다:
      //    클레임 0 · 무효 · 봉인(옛 원장으로 다시 발주하지 않는다 · 해제 = X1 재클레임 흐름). 리스 행 없음(epoch null) = 무효만.
      final int? now = renewed.epoch;
      if (now != held) {
        last = renewed;
        if (now != null) sealLeaseRow(_db, _clock);
        return LeaseVerdict.invalid;
      }
      return _verdict(await _rpc.claim(deviceId: deviceId));
    }
    return _verdict(renewed);
  }

  /// 🆕 리뷰 3차 C-3(미결 236 ⓒ) — 기록된 사실만(RPC 0 · 원장 쓰기 0) — 쥔 epoch 0 = 무효(자동 클레임 0 · [check] 와 같음) ·
  /// 마지막 원격 성공(`sync_state` SUPABASE `last_ok_at`)이 T 안 = 유효(서버 만료 = 마지막 성공 + T) · 그 밖 = 모름(주문 직전에
  /// [check] 가 원격으로 다시 판정한다). 🔴 봉인은 부르는 쪽(`SqliteLeaseGate.recorded`)이 먼저 본다.
  @override
  LeaseVerdict recorded() {
    if (_heldEpoch() <= 0) return LeaseVerdict.invalid;
    final ResultSet rs = _db.select(
      'SELECT last_ok_at FROM sync_state WHERE target = ? AND operator_epoch > 0',
      <Object?>[kLeaseSyncTarget],
    );
    final Object? ok = rs.isEmpty ? null : rs.first['last_ok_at'];
    if (ok is! String) return LeaseVerdict.unknown;
    final DateTime? at = _offset.hasMatch(ok)
        ? DateTime.tryParse(ok)?.toUtc()
        : null;
    if (at == null) return LeaseVerdict.unknown;
    return leaseStale(lastOkAtUtc: at, nowUtc: _clock.nowUtc().toUtc())
        ? LeaseVerdict.unknown
        : LeaseVerdict.valid;
  }
}
