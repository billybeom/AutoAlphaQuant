// 🆕 R277(설계 13 §8 R277 VC2 · R272 Y8 · 01 §8 미결 247) — 뷰어가 Supabase 에 닿는 세션 포트.
//
// 🔴 구현 = E11m-c(🆕 R298 `viewer_auth_session.dart` · 247 Edge Function `viewer-pair` 가 준 새로고침 토큰 · iOS 키체인 = 조립 앱) — 여기는 포트만.
//    뷰어 화면에는 로그인 폼 · URL · 키 입력이 없다(04 §9-7 — QR 만) → 주소 · 공개 키 · 토큰 · 기기 id 는 모두 페어링이 정한 값이다.
// 🔴 토큰 · 주소 · 키 · 기기 id 는 어떤 문자열(toString · 오류 · 기록)에도 나오지 않는다.

/// 프로젝트 주소 · 공개 키(페어링이 QR 에서 받아 보관한 값).
final class ViewerEndpoint {
  /// 만든다 — [base] = `https://<ref>.supabase.co` 꼴(경로는 쓰지 않는다 · 꼴 검사 = 페어링 때).
  const ViewerEndpoint(this.base, this.publishableKey);

  /// 프로젝트 주소.
  final Uri base;

  /// 공개(publishable · anon) 키 — `apikey` 머리.
  final String publishableKey;

  @override
  String toString() => 'ViewerEndpoint(…)';
}

/// 🆕 R298 세션이 지금은 값을 줄 수 없는 까닭 — 모두 «잠시 뒤 다시»(다시 페어링할 일이 아니다).
enum ViewerSessionFailureKind {
  /// 보관소(iOS 키체인)를 읽거나 쓰지 못했다.
  vault,

  /// 망 · 시간 초과.
  network,

  /// 인증 서버가 답했지만 새 토큰을 주지 않았다(과속 · 5xx · 세션이 끝났다는 글자가 없는 4xx).
  server,

  /// 성공 응답인데 꼴이 아니다(와이파이 로그인 쪽 HTML 등).
  badResponse,
}

/// 🆕 R298 세션이 **지금은** 값을 줄 수 없다 — 없음(`null` = 다시 페어링해야 한다)과 가른다: 망이 끊긴 것을 «연결 해제됨»으로 읽어
/// 다시 페어링하게 하지 않는다. 🔴 토큰 · 주소 · 키 · 기기 id 0 · 계약 코드 0(상태로 코드를 짓지 않는다 — 01 §50 K365).
final class ViewerSessionFailure implements Exception {
  /// 만든다.
  const ViewerSessionFailure(this.kind, {this.statusCode});

  /// 까닭.
  final ViewerSessionFailureKind kind;

  /// HTTP 상태(있을 때).
  final int? statusCode;

  @override
  String toString() =>
      'ViewerSessionFailure(${kind.name}'
      '${statusCode == null ? '' : ' · $statusCode'})';
}

/// 뷰어 세션 — 구현 = `ViewerAuthSession`(🆕 R298) · 시험 = 가짜.
///
/// 🆕 R298 null = 없음(페어링 전 · 세션 끝남 = 다시 페어링) · 지금은 못 준다(보관소 · 망 · 인증 서버) = [ViewerSessionFailure] 를 던진다.
/// 🔴 모든 부름은 스스로 끝난다(01 §8 미결 288 ⓑ) — 호출기 상한은 마지막 그물.
abstract interface class ViewerSession {
  /// 주소 · 공개 키 — 없음(페어링 전 · 보관한 글자가 꼴이 아님) = null. 🔴 한 페어링이면 **같은 객체**를 준다(호출기가 `identical` 로 그 사이
  /// 다시 페어링됐는지 안다 — 같은 프로젝트로 다시 페어링된 것도).
  Future<ViewerEndpoint?> endpoint();

  /// 접근 토큰 — 없음(페어링 전 · 세션 끝남) = null · [forceRefresh] = 401 · 403 뒤 새로 받는다(🔴 겹쳐 불러도 새로고침은 하나 ·
  /// 새로 받아도 401 이 이어지면 쉬는 동안 지금 토큰을 준다 — 288 ⓐ).
  Future<String?> accessToken({bool forceRefresh = false});

  /// 이 기기 id(`app_device.device_id` · 페어링 때 정한 값) — 없음 = null.
  Future<String?> deviceId();
}
