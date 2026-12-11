// 🆕 계약 v1.48(01 §56 · K450~ · 설계 13 §8 R304 · 01 §8 미결 270) — 온보딩 남은 셋의 결과 코드 사전:
//    o_10 healthchecks 연결 · o_09 알림 · 워치독 채널(시험 알림 왕복) · o_08 GitHub 데이터 저장소.
//
// 🔴 «어떤 코드가 오는가» 의 상수 목록이지 코드 → 문구 매핑이 아니다(labels.dart 머리) — 문구 = 엔진(`ActionResult.headline`) ·
//    화면은 이 글자로 분기 · 아이콘 · 색 · 문구를 고르지 않는다(결과 줄 = `headline` + `reasonCode` 원문).
// 🔴 타입 이름 ≠ 엔진(data_sync `HealthchecksErrorKind` 등과 같으면 엔진 시험이 두 배럴을 함께 import 해 `ambiguous_import` · K80) ·
//    엔진 enum → 이 글자 매핑 = 조립 카드(13 §8 R307 · R308) 숙제.
// 🔴 키 · 토큰 · 저장소 주소 · 핑 주소 · 체크 uuid 는 어떤 코드 · 결과 · 로그에도 싣지 않는다(종류만).

/// o_10 붙여 넣은 두 키(API key · Ping key)의 입력 문제(도메인 `healthchecks_input_result` · `connectionTest{target: HEALTHCHECKS}` 의
/// `ActionResult.reasonCode` · 🔴 망에 가기 전 판정 · 꼴의 정의 = 엔진).
abstract final class HealthchecksInputResultCodes {
  /// 두 칸 가운데 비어 있는 칸이 있다.
  static const String empty = 'HEALTHCHECKS_INPUT_EMPTY';

  /// 빈칸 · 줄바꿈 · 따옴표가 섞였다.
  static const String whitespace = 'HEALTHCHECKS_INPUT_WHITESPACE';

  /// API key 꼴이 아니다.
  static const String apiKeyInvalid = 'HEALTHCHECKS_API_KEY_INVALID';

  /// Ping key 꼴이 아니다.
  static const String pingKeyInvalid = 'HEALTHCHECKS_PING_KEY_INVALID';

  static const Set<String> values = <String>{
    empty,
    whitespace,
    apiKeyInvalid,
    pingKeyInvalid,
  };
}

/// healthchecks 호출 실패(도메인 `healthchecks_result` · data_sync `watchdog/healthchecks_client.dart` `HealthchecksErrorKind` 13 1:1).
/// 🔴 o_10 연결 확인 · o_09 시험 알림 보내기에서 나오는 것 = 이 가운데 망 · 키 축 · [readOnlyKey] · [checkLimit] — 나머지
///    ([badSlug] · [unknownCheck] · [ambiguousSlug] · [refusedPause])는 잡 핑 · 멈춤 · 감시 보드 축(진단 · 로그 · 같은 사건 한 벌).
abstract final class HealthchecksResultCodes {
  /// 금고에 키가 없다 — 망에 가지 않았다.
  static const String keyMissing = 'HEALTHCHECKS_KEY_MISSING';

  /// 슬러그 꼴이 아니다 — 망에 가지 않았다.
  static const String slugInvalid = 'HEALTHCHECKS_SLUG_INVALID';

  /// 체크가 없다(슬러그 핑 404 · 관리 API 0개).
  static const String checkUnknown = 'HEALTHCHECKS_CHECK_UNKNOWN';

  /// 같은 슬러그가 여럿이다(409 · 관리 API 2개 이상).
  static const String slugAmbiguous = 'HEALTHCHECKS_SLUG_AMBIGUOUS';

  /// 과속(429).
  static const String rateLimited = 'HEALTHCHECKS_RATE_LIMITED';

  /// 요청 꼴이 틀렸다(400).
  static const String badRequest = 'HEALTHCHECKS_BAD_REQUEST';

  /// 키가 거절됐다(401 · 403).
  static const String unauthorized = 'HEALTHCHECKS_UNAUTHORIZED';

  /// 🔴 읽기 전용 API key 다 — 체크를 만들고 멈추고 다시 켤 수 없다(앱은 읽기쓰기 키만 받는다 · 06 M1-12).
  static const String readOnlyKey = 'HEALTHCHECKS_READ_ONLY_KEY';

  /// 멈춤 규칙이 거절했다(엔진 생존 체크 · 새 모드 체크 · 사유 없는 전환 — 망에 가지 않았다).
  static const String pauseRefused = 'HEALTHCHECKS_PAUSE_REFUSED';

  /// 체크 상한(생성 403 · 무료 상한).
  static const String checkLimit = 'HEALTHCHECKS_CHECK_LIMIT';

  /// 서버 오류(5xx).
  static const String serverError = 'HEALTHCHECKS_SERVER_ERROR';

  /// 망 · 시간 초과.
  static const String network = 'HEALTHCHECKS_NETWORK';

  /// 그 밖의 HTTP · 응답 꼴이 틀렸다.
  static const String badResponse = 'HEALTHCHECKS_BAD_RESPONSE';

  static const Set<String> values = <String>{
    keyMissing,
    slugInvalid,
    checkUnknown,
    slugAmbiguous,
    rateLimited,
    badRequest,
    unauthorized,
    readOnlyKey,
    pauseRefused,
    checkLimit,
    serverError,
    network,
    badResponse,
  };
}

/// o_09 시험 알림 왕복의 고유 결과(도메인 `notify_test_result`) — 보내기(`connectionTest{target: NOTIFY_CHANNEL}`) ·
/// 받음 확인(`notifyTestConfirm{}`)의 `ActionResult.reasonCode` · 망 · 키 = [HealthchecksResultCodes] 한 벌(다시 적지 않는다).
abstract final class NotifyTestResultCodes {
  /// healthchecks 프로젝트에 연동(이메일 · 텔레그램 등)이 하나도 없다 — 시험 알림을 보내지 않았다.
  static const String channelNone = 'NOTIFY_CHANNEL_NONE';

  /// 받음 확인을 눌렀는데 보낸 시험 알림이 없다(o_09 가 진행 중이 아니다) — 확인하지 않았다.
  static const String testNotSent = 'NOTIFY_TEST_NOT_SENT';

  static const Set<String> values = <String>{channelNone, testNotSent};
}

/// o_08 붙여 넣은 저장소 이름 · 토큰의 입력 문제(도메인 `github_input_result` · `connectionTest{target: GITHUB_ARCHIVE}` ·
/// 🔴 망에 가기 전 판정 · 꼴의 정의 = 엔진).
abstract final class GithubInputResultCodes {
  /// 두 칸 가운데 비어 있는 칸이 있다.
  static const String empty = 'GITHUB_INPUT_EMPTY';

  /// 빈칸 · 줄바꿈 · 따옴표가 섞였다.
  static const String whitespace = 'GITHUB_INPUT_WHITESPACE';

  /// 저장소 이름이 `소유자/이름` 꼴이 아니다.
  static const String repoInvalid = 'GITHUB_REPO_INVALID';

  /// 🔴 Classic 토큰이다 — 모든 저장소에 닿는 토큰은 받지 않는다(Fine-grained · 저장소 하나만).
  static const String classicToken = 'GITHUB_CLASSIC_TOKEN_REJECTED';

  /// Fine-grained 토큰 꼴이 아니다.
  static const String tokenInvalid = 'GITHUB_TOKEN_INVALID';

  static const Set<String> values = <String>{
    empty,
    whitespace,
    repoInvalid,
    classicToken,
    tokenInvalid,
  };
}

/// o_08 저장소 확인 · 빈 커밋 1회의 실패(도메인 `github_archive_result`).
/// 🔴 만료된 토큰은 GitHub 이 «틀린 토큰»과 같은 401 로 돌려준다 → [unauthorized] 한 글자 · 검증 뒤 만료 = 진척 행의 기한
///    (`verifiedUntil` · 만료되면 `EXPIRED` · 사건 `TOKEN_EXPIRED`) — 여기 따로 두지 않는다.
abstract final class GithubArchiveResultCodes {
  /// 토큰이 거절됐다(401 — 틀린 토큰 · 만료된 토큰).
  static const String unauthorized = 'GITHUB_UNAUTHORIZED';

  /// 저장소가 없다 · 토큰이 그 저장소를 보지 못한다(404).
  static const String repoNotFound = 'GITHUB_REPO_NOT_FOUND';

  /// 🔴 공개 저장소다 — 원장 아카이브는 비공개 저장소에만 둔다(쓰기 0).
  static const String repoPublic = 'GITHUB_REPO_PUBLIC_REJECTED';

  /// 저장소에 커밋이 하나도 없다 — 빈 커밋을 얹을 머리가 없다(쓰기 0).
  static const String repoEmpty = 'GITHUB_REPO_EMPTY';

  /// 토큰에 그 저장소 쓰기 권한(Contents: Read and write)이 없다(403).
  static const String noWriteAccess = 'GITHUB_WRITE_DENIED';

  /// 과속(403 · 429 + 남은 횟수 0).
  static const String rateLimited = 'GITHUB_RATE_LIMITED';

  /// 서버 오류(5xx).
  static const String serverError = 'GITHUB_SERVER_ERROR';

  /// 망 · 시간 초과.
  static const String network = 'GITHUB_NETWORK';

  /// 그 밖의 HTTP · 응답 꼴이 틀렸다.
  static const String badResponse = 'GITHUB_BAD_RESPONSE';

  /// 🆕 v1.51(01 §59 · 01 §8 미결 305 · 13 §8 R308 GT4) — 확인하는 동안 저장소 머리가 두 번 연달아 움직였다(빈 커밋을 얹기 전에
  /// 다른 곳이 먼저 올림 · 처음부터 한 번 더 한 뒤에도) — 다른 기기 · 작업이 같은 저장소에 올리는 중 · 잠시 뒤 다시(WATCH · 재시도 ·
  /// 쓰기 0 · force 0). 🔵 그 전 = `GITHUB_SERVER_ERROR` 글자(«서버가 응답하지 못했습니다» — 사실과 어긋남).
  static const String headMoving = 'GITHUB_HEAD_MOVING';

  static const Set<String> values = <String>{
    unauthorized,
    repoNotFound,
    repoPublic,
    repoEmpty,
    noWriteAccess,
    rateLimited,
    serverError,
    network,
    badResponse,
    headMoving,
  };
}
