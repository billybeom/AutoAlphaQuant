// 🆕 계약 v1.45(01 §53 · K392~K395 · 01 §8 미결 291 ⓐ · v1.16 K27 · v1.20 K15) — 뷰어 페어링 QR 페이로드의 꼴(쓰기 · 읽기 한 쌍).
// 🔴 쓰는 쪽 = 운영 앱 S06 QR 슬롯 · 읽는 쪽 = 뷰어 앱 V-01 스캔 — 두 앱이 함께 보는 자리가 여기뿐이라 꼴을 한 벌로 둔다(각자 짓지 않는다).
// 🔴 꼴(판 1) = `AAQ-VIEWER-PAIR|1|<프로젝트 ref>|<공개 키>|<티켓 논스>` 한 줄. 주소는 ref 로만 싣고 `|` 로 나눈다 — URL · 스킴 꼴이
//    아니라서 기기 카메라 앱이 링크로 열지 않는다(논스가 브라우저 기록 · 서버 기록에 남지 않게).
// 🔴 값(주소 · 키 · 논스)은 `toString` · 오류 · VM · 픽스처 · 기록 어디에도 나오지 않는다 — 던지지 않고(코드만 돌려준다) JSON 도 없다.
// 🔴 비밀 키(`sb_secret_…`) · service_role JWT 는 쓰기 · 읽기 **둘 다** 거절한다(모든 RLS 를 건너뛰는 키다).
// 🔴 논스의 만료 · 한 번만 · 기기 자격 = 서버(`pairing_claim`) — 여기는 꼴만 본다.

import 'dart:convert';

import 'labels/onboarding_codes.dart';
import 'labels/supabase_codes.dart';

// 🔴 주소 · 공개 키 꼴 = data_sync · read_model_client 와 같은 글자(C-77 이 원문과 대조).
final RegExp _projectUrl = RegExp(
  r'^https://([a-z0-9]{16,40})\.supabase\.co/?$',
);
final RegExp _publishable = RegExp(r'^sb_publishable_[A-Za-z0-9_-]{8,}$');

/// 옛 anon JWT — 세 조각 base64url(나눔 글자 `|` 가 섞일 수 없다).
final RegExp _jwt = RegExp(
  r'^eyJ[A-Za-z0-9_-]*\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+$',
);

/// 논스 = base64url 22~128(X1 이전 티켓 `TransferTicket` 과 같은 글자).
final RegExp _nonce = RegExp(r'^[A-Za-z0-9_-]{22,128}$');

/// 판 번호 = 앞자리 0 없는 양의 정수.
final RegExp _version = RegExp(r'^[1-9][0-9]{0,3}$');

/// 페어링 QR 에 싣는 한 벌. 🔴 [of] · [read] 로만 생긴다(꼴이 아닌 값은 이 객체가 되지 못한다).
final class PairingQrPayload {
  const PairingQrPayload._(this._ref, this.publishableKey, this.ticketNonce);

  final String _ref;

  /// 공개 키(publishable · 옛 anon JWT). 🔴 기록 금지.
  final String publishableKey;

  /// 티켓 논스 평문(서버에는 sha256 만 있다). 🔴 기록 금지.
  final String ticketNonce;

  /// 프로젝트 주소(끝 `/` 없음). 🔴 기록 금지.
  String get projectUrl => 'https://$_ref.supabase.co';

  /// 이 앱의 페어링 QR 이라는 머리 글자.
  static const String magic = 'AAQ-VIEWER-PAIR';

  /// 지금 판.
  static const int version = 1;

  /// QR 한 장(판 40 · 오류 정정 L · 바이트)이 담을 수 있는 최대 글자 — 더 긴 글자는 QR 에서 온 것이 아니다.
  static const int maxLength = 2953;

  /// 만든다(쓰는 쪽). 꼴이 아니면 [PairingQrOutcome.reasonCode] 만 — 던지지 않는다.
  static PairingQrOutcome of({
    required String projectUrl,
    required String publishableKey,
    required String ticketNonce,
  }) {
    final RegExpMatch? url = _projectUrl.firstMatch(projectUrl);
    if (url == null) {
      return const PairingQrOutcome._failed(
        SupabaseInputResultCodes.notProjectUrl,
      );
    }
    final String? key = _keyProblem(publishableKey);
    if (key != null) return PairingQrOutcome._failed(key);
    if (!_nonce.hasMatch(ticketNonce)) {
      return const PairingQrOutcome._failed(PairingQrResultCodes.invalid);
    }
    final PairingQrPayload p = PairingQrPayload._(
      url.group(1)!,
      publishableKey,
      ticketNonce,
    );
    return p.encode().length > maxLength
        ? const PairingQrOutcome._failed(PairingQrResultCodes.invalid)
        : PairingQrOutcome._ok(p);
  }

  /// QR 에 그릴 한 글자. 🔴 비밀 — QR 위젯에만 넘긴다(VM · 기록 · 클립보드 0).
  String encode() => '$magic|$version|$_ref|$publishableKey|$ticketNonce';

  /// 읽는다(읽는 쪽). 다듬지 않는다 — [encode] 가 낸 글자와 한 글자라도 다르면 받지 않는다.
  static PairingQrOutcome read(String text) {
    if (text.length > maxLength) {
      return const PairingQrOutcome._failed(PairingQrResultCodes.notRecognized);
    }
    final List<String> parts = text.split('|');
    if (parts.first != magic) {
      return const PairingQrOutcome._failed(PairingQrResultCodes.notRecognized);
    }
    if (parts.length < 2 || !_version.hasMatch(parts[1])) {
      return const PairingQrOutcome._failed(PairingQrResultCodes.invalid);
    }
    if (parts[1] != '$version') {
      return const PairingQrOutcome._failed(
        PairingQrResultCodes.versionUnsupported,
      );
    }
    if (parts.length != 5) {
      return const PairingQrOutcome._failed(PairingQrResultCodes.invalid);
    }
    return of(
      projectUrl: 'https://${parts[2]}.supabase.co',
      publishableKey: parts[3],
      ticketNonce: parts[4],
    );
  }

  static String? _keyProblem(String key) {
    if (key.startsWith('sb_secret_')) return SupabaseInputResultCodes.secretKey;
    if (_publishable.hasMatch(key)) return null;
    if (!_jwt.hasMatch(key)) return SupabaseInputResultCodes.notPublishableKey;
    final String? role = _jwtRole(key);
    if (role == 'anon') return null;
    return role == 'service_role'
        ? SupabaseInputResultCodes.serviceRoleKey
        : SupabaseInputResultCodes.notPublishableKey;
  }

  static String? _jwtRole(String jwt) {
    try {
      final Object? body = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(jwt.split('.')[1]))),
      );
      final Object? role = body is Map<String, Object?> ? body['role'] : null;
      return role is String ? role : null;
    } on FormatException {
      return null;
    }
  }

  @override
  String toString() => 'PairingQrPayload(…)';
}

/// 쓰기 · 읽기 결과 — [payload] 와 [reasonCode] 가운데 **정확히 하나**.
final class PairingQrOutcome {
  const PairingQrOutcome._ok(PairingQrPayload this.payload) : reasonCode = null;
  const PairingQrOutcome._failed(String this.reasonCode) : payload = null;

  /// 성공.
  final PairingQrPayload? payload;

  /// 거절 — [PairingQrResultCodes] 또는 주소 · 키 축 [SupabaseInputResultCodes].
  final String? reasonCode;

  @override
  String toString() => 'PairingQrOutcome(${reasonCode ?? 'OK'})';
}
