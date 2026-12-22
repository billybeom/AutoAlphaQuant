// 🆕 미결 247 ⓑ — M9 `S06` 뷰어 페어링 동작 결과 글자(설계 13 §8 R323 · 05 S06 · 01 §29 K15 · K18 · 표본 `m9/device_action_results` ·
// 계약 v1.41 §50 K363 · K365).
//
// 🔴 글자 = 엔진(표본 꼴) — 화면은 `headline` + `reasonCode` 원문만 읽는다(`retryable` 늘 false · `handoffRoute` 늘 null · R7 세 화면 규칙).
// 🔴 만료 = 서버가 정한 시각을 한국 시각 `HH:MM` 로만(남은 초를 세지 않는다 · K15) · 기기 시계 0.
// 🔴 거부 코드 = 서버가 돌려준 원문(리스 공용 2 ∪ `PairingRpcResultCodes`) · 망에 나가지 않은 갈래의 코드 = 계약에 있는 것만
//    (`BIOMETRIC_UNAVAILABLE` · 연결 값 축 `SupabaseInputResultCodes`) · 그 밖 = null(지어내지 않는다).
// 🔴 답을 받지 못한 폐기 = «확인하지 못했다»(서버에서는 끊겼을 수 있다 · 서버 폐기는 멱등이라 다시 눌러도 안전) — «끊지 못했다»고 말하지 않는다.
// 🔴 `DEVICE_ALREADY_REVOKED`(표본 ar_s06_06) = 서버가 «이미 끊김»을 성공과 가르지 않는다(K363 멱등) → 이 글자를 짓지 않는다
//    (01 §8 247 ⓑ 착수 판단 · 13 §8 R323).
// 🆕 미결 342 ⓑ(설계 13 §8 R358) — S06 QR 카드(`PairingTicketCard` · 표본 `m9/device_access*`) = [pairingTicketCardOf]:
//    잠김 밖 = 발급 버튼 XOR QR 자리(`PAIRING_QR_DISPLAY`) · 만료 = 서버 만료의 한국 시각 · 지금 ≥ 만료 = 카드를 닫는다(발급 버튼) ·
//    잠김 = 머리만(K35). 🔴 지금 = 조립이 넘긴 신뢰 시각(모르면 이 폰 시각 — 가리기만 · 유효 판정 = 서버가 클레임 때).
// 🆕 계약 v1.54(01 §62 K507 · 미결 438 ⓑ · 설계 13 §8 R368) — 연결 결과 = 같은 카드의 머리 한 줄(표본 `m9/device_access_claimed` ·
//    칸 0): QR 로 연결된 뒤 그 QR 의 원래 만료까지만(지나면 보통 머리 — 오래된 «연결됐습니다» 0 · 새 수치 0) · 발급 버튼은 그대로.

import 'package:domain_contracts/domain_contracts.dart'
    show
        ActionResult,
        LeaseRpcResultCodes,
        PairingRpcResultCodes,
        PairingTicketCard,
        SettingsActionCall,
        SettingsActionId,
        SettingsResultCodes,
        SettingsSlotIds,
        UiLevel;

/// 페어링 동작이 서버 답을 받지 못한(· 망에 나가지 않은) 까닭 — 조립이 클라이언트 실패를 이 갈래로 옮긴다.
enum PairingCallFailure {
  /// Supabase 연결 값이 없거나 꼴이 아니다 · 금고를 읽지 못했다 · QR 한 벌을 지을 수 없다(망 0).
  notConfigured,

  /// 로그인 세션이 없다 · 새 토큰으로도 401 · 403.
  notSignedIn,

  /// 망 · 시간 초과 · 서버 오류(5xx).
  unreachable,

  /// 답의 꼴이 아니다 · 그 밖 HTTP.
  unreadable,

  /// 이 폰이 원격 리스를 쥔 적이 없다(epoch 0 — 모의 내부 · 첫 클레임 전 · 망 0).
  noLease,

  /// 발급만 — 운영 설정의 티켓 수명을 읽지 못했다 · 받는 범위 밖(망 0 · 미결 182).
  noTicketTtl,

  /// 발급만 — 생체 확인을 받지 못했다(망 0).
  biometric,
}

/// 페어링 결과 글자(엔진).
abstract final class DevicePairingTexts {
  /// 발급 성공 — `{hhmm}` 자리 = 서버 만료 한국 시각(표본 ar_s06_01).
  static String issued(String hhmm) => 'QR 을 만들었습니다. $hhmm 까지 스캔하세요.';

  /// 발급 — 서버에 닿지 못함(표본 ar_s06_02).
  static const String issueUnreachable =
      '서버에 닿지 못해 QR 을 만들지 못했습니다. 네트워크를 확인하세요.';

  /// 발급 — 답을 읽지 못함.
  static const String issueUnreadable =
      '서버 답을 읽지 못해 QR 을 만들지 못했습니다. 잠시 뒤 다시 시도하세요.';

  /// 발급 — 생체(표본 ar_s06_03).
  static const String issueBiometric = '생체 확인이 없어 QR 을 만들지 않았습니다.';

  /// 발급 — 티켓 수명 설정.
  static const String issueNoTtl = '운영 설정의 QR 유효 시간을 읽지 못해 QR 을 만들지 않았습니다.';

  /// 발급 — 서버가 티켓을 받지 않음(`PAIRING_TICKET_INVALID` — 해시는 늘 맞는 꼴이라 남는 까닭 = 수명).
  static const String issueTicketInvalid =
      '서버가 QR 티켓을 받지 않았습니다. 운영 설정의 QR 유효 시간을 확인하세요.';

  /// 폐기 성공(표본 ar_s06_04).
  static const String revoked = '연결을 끊었습니다. 지금부터 그 기기의 조회가 차단됩니다.';

  /// 🔴 폐기 — 답을 받지 못함(끊겼을 수 있다 · 다시 눌러도 안전).
  static const String revokeUnknown =
      '연결 끊기 결과를 확인하지 못했습니다 — 이미 끊겼을 수 있습니다. 목록에 그대로 남아 있으면 다시 누르세요(다시 눌러도 안전합니다).';

  /// 폐기 — 대상이 이 계정의 조회 전용 기기가 아님(`PAIRING_DEVICE_NOT_ELIGIBLE`).
  static const String revokeNotViewer =
      '그 기기는 이 계정의 조회 전용 기기가 아니어서 연결을 끊지 않았습니다.';

  /// 공용 — 연결 값.
  static String notConfigured(String what) =>
      'Supabase 연결 값이 없거나 맞지 않아 $what — 온보딩의 Supabase 연결을 먼저 마치세요.';

  /// 공용 — 로그인.
  static String notSignedIn(String what) =>
      'Supabase 로그인이 풀려 $what — 설정에서 다시 로그인하세요.';

  /// 공용 — 리스를 쥔 적 없음.
  static String noLease(String what) =>
      '이 폰이 아직 운영 리스를 쥔 적이 없어 $what — 첫 리스(온보딩 마무리) 뒤에 할 수 있습니다.';

  /// 공용 — 리스를 잃음(`LEASE_LOST`).
  static String leaseLost(String what) =>
      '이 폰이 지금 운영 리스를 쥐고 있지 않아 $what — 리스가 돌아온 뒤 다시 시도하세요.';

  /// 공용 — 운영 기기 아님(`LEASE_DEVICE_NOT_ELIGIBLE`).
  static String notOperator(String what) =>
      '이 폰이 서버에 운영 기기로 올라 있지 않아 $what — 기기 이전 · 복구 화면을 확인하세요.';
}

const String _issueWhat = 'QR 을 만들지 않았습니다';
const String _revokeWhat = '연결을 끊지 않았습니다';

String _two(int n) => n.toString().padLeft(2, '0');

/// 서버 만료 시각 → 한국 시각 `HH:MM`.
String pairingExpiryClockText(DateTime expiresAtUtc) {
  final DateTime k = expiresAtUtc.toUtc().add(const Duration(hours: 9));
  return '${_two(k.hour)}:${_two(k.minute)}';
}

/// QR 카드 만료 글자(«09:15 까지 유효» · `PairingTicketCard.expiresText` 원천 · 표본 `m9/device_access_ticket`).
String pairingExpiresText(DateTime expiresAtUtc) =>
    '${pairingExpiryClockText(expiresAtUtc)} 까지 유효';

/// 🆕 R358 — S06 QR 카드 글자(엔진 · 표본 `m9/device_access` · `device_access_ticket` · `device_access_locked`).
abstract final class PairingTicketCardTexts {
  /// 머리 — 티켓 없음 · 잠김(표본 그대로 — 조회 전용 0대여도 같은 문장).
  static const String headlineIssue = '조회 전용 기기를 하나 더 연결합니다.';

  /// 머리 — QR 을 보이는 동안.
  static const String headlineShowing =
      '조회 전용 기기에서 이 QR 을 스캔하세요. 다른 사람에게 보이지 마세요.';

  /// 🆕 v1.54 — 머리 — 방금 이 QR 로 연결됐다(표본 `m9/device_access_claimed` · 원래 QR 만료까지만).
  static const String headlineClaimed =
      '조회 전용 기기가 연결됐습니다. 하나 더 연결하려면 «QR 만들기»를 누르세요.';

  /// 발급 버튼.
  static const String issueLabel = 'QR 만들기';

  /// QR 칸 읽어 주기 이름(실린 글자가 아니다).
  static const String qrLabel = '조회 기기 연결 QR';

  /// QR 칸 — 이 폰 메모리에 티켓이 없거나 만료가 지났다(카드가 닫히기 전 잠깐 · 앱을 다시 열었다).
  static const String qrGone = 'QR 유효 시간이 지났거나 QR 이 없습니다. «QR 만들기»로 새로 만드세요.';
}

/// 🆕 R358 — S06 QR 카드 사실(조립 → 엔진).
class DevicePairingFacts {
  /// 만든다 — [nowUtc] = 신뢰 시각(모르면 이 폰 시각 · 가리기만) · [ticketExpiresAtUtc] = 이 폰 메모리에 쥔 티켓의 서버 만료(없음 = null) ·
  /// 🆕 v1.54 [claimedUntilUtc] = 이미 쓰인(뷰어가 연결한) 티켓의 원래 서버 만료(없음 = null).
  const DevicePairingFacts({
    required this.nowUtc,
    this.ticketExpiresAtUtc,
    this.claimedUntilUtc,
  });

  /// 지금(UTC).
  final DateTime nowUtc;

  /// 쥔 티켓의 서버 만료(UTC · 없음 = null).
  final DateTime? ticketExpiresAtUtc;

  /// 🆕 v1.54 — 연결 결과 머리의 끝 = 쓰인 티켓의 원래 서버 만료(UTC · 없음 = null).
  final DateTime? claimedUntilUtc;
}

/// 🆕 R358 — 「QR 만들기」 동작(`devicePairingTicketCreate{}` · 처리기 = 조립 앱).
const SettingsActionCall kPairingIssueAction = SettingsActionCall(
  id: SettingsActionId.devicePairingTicketCreate,
  args: <String, String>{},
  label: PairingTicketCardTexts.issueLabel,
);

/// 🆕 R358 — 🔴 S06 QR 카드: [locked] = 머리만(K35 — 버튼 · 자리 · 만료 0) · 지금 < 쥔 티켓 만료 = QR 자리 + 만료 글자(버튼 0) ·
/// 그 밖(티켓 없음 · 만료가 지남) = 발급 버튼(자리 · 만료 0) · 🆕 v1.54 그 머리 = 지금 < 쓰인 티켓의 원래 만료이면 연결 결과 한 줄.
PairingTicketCard pairingTicketCardOf(
  DevicePairingFacts f, {
  bool locked = false,
}) {
  if (locked) {
    return const PairingTicketCard(
      headline: PairingTicketCardTexts.headlineIssue,
    );
  }
  final DateTime? exp = f.ticketExpiresAtUtc;
  if (exp != null && f.nowUtc.toUtc().isBefore(exp.toUtc())) {
    return PairingTicketCard(
      headline: PairingTicketCardTexts.headlineShowing,
      qrSlotId: SettingsSlotIds.pairingQrDisplay,
      expiresText: pairingExpiresText(exp),
    );
  }
  final DateTime? until = f.claimedUntilUtc;
  final bool claimed =
      until != null && f.nowUtc.toUtc().isBefore(until.toUtc());
  return PairingTicketCard(
    headline: claimed
        ? PairingTicketCardTexts.headlineClaimed
        : PairingTicketCardTexts.headlineIssue,
    issueAction: kPairingIssueAction,
  );
}

void _exactlyOne(Object? a, Object? b, Object? c) {
  final int n = <Object?>[a, b, c].where((Object? x) => x != null).length;
  if (n != 1) {
    throw ArgumentError('성공 · 거부 코드 · 실패 가운데 정확히 하나');
  }
}

ActionResult _r(
  String run,
  SettingsActionId id,
  UiLevel level,
  String headline, [
  String? code,
]) => ActionResult(
  actionRunId: run,
  id: id,
  level: level,
  headline: headline,
  reasonCode: code,
  retryable: false,
);

/// 🆕 `devicePairingTicketCreate` 결과 — [expiresAtUtc](성공) · [code](서버 거부 원문) · [failure](답 없음) 가운데 정확히 하나.
/// [inputCode] = [PairingCallFailure.notConfigured] 일 때 연결 값 축 코드(있으면 그대로 · 그 밖 = 무시).
ActionResult pairingIssueResultOf({
  required String actionRunId,
  DateTime? expiresAtUtc,
  String? code,
  PairingCallFailure? failure,
  String? inputCode,
}) {
  _exactlyOne(expiresAtUtc, code, failure);
  const SettingsActionId id = SettingsActionId.devicePairingTicketCreate;
  if (expiresAtUtc != null) {
    return _r(
      actionRunId,
      id,
      UiLevel.ok,
      DevicePairingTexts.issued(pairingExpiryClockText(expiresAtUtc)),
    );
  }
  if (code != null) {
    return switch (code) {
      LeaseRpcResultCodes.lost => _r(
        actionRunId,
        id,
        UiLevel.blocked,
        DevicePairingTexts.leaseLost(_issueWhat),
        code,
      ),
      LeaseRpcResultCodes.deviceNotEligible => _r(
        actionRunId,
        id,
        UiLevel.blocked,
        DevicePairingTexts.notOperator(_issueWhat),
        code,
      ),
      PairingRpcResultCodes.ticketInvalid => _r(
        actionRunId,
        id,
        UiLevel.blocked,
        DevicePairingTexts.issueTicketInvalid,
        code,
      ),
      _ => throw ArgumentError.value(code, 'code', '발급이 받을 수 없는 거부 코드'),
    };
  }
  return switch (failure!) {
    PairingCallFailure.notConfigured => _r(
      actionRunId,
      id,
      UiLevel.blocked,
      DevicePairingTexts.notConfigured(_issueWhat),
      inputCode,
    ),
    PairingCallFailure.notSignedIn => _r(
      actionRunId,
      id,
      UiLevel.act,
      DevicePairingTexts.notSignedIn(_issueWhat),
    ),
    PairingCallFailure.unreachable => _r(
      actionRunId,
      id,
      UiLevel.act,
      DevicePairingTexts.issueUnreachable,
    ),
    PairingCallFailure.unreadable => _r(
      actionRunId,
      id,
      UiLevel.act,
      DevicePairingTexts.issueUnreadable,
    ),
    PairingCallFailure.noLease => _r(
      actionRunId,
      id,
      UiLevel.blocked,
      DevicePairingTexts.noLease(_issueWhat),
    ),
    PairingCallFailure.noTicketTtl => _r(
      actionRunId,
      id,
      UiLevel.blocked,
      DevicePairingTexts.issueNoTtl,
    ),
    PairingCallFailure.biometric => _r(
      actionRunId,
      id,
      UiLevel.blocked,
      DevicePairingTexts.issueBiometric,
      SettingsResultCodes.biometricUnavailable,
    ),
  };
}

/// 🆕 `deviceTokenRevoke` 결과 — [ok](성공) · [code](서버 거부 원문) · [failure](답 없음) 가운데 정확히 하나.
/// 🔴 [PairingCallFailure.noTicketTtl] · [PairingCallFailure.biometric] = 폐기의 갈래가 아니다(인자 오류).
ActionResult pairingRevokeResultOf({
  required String actionRunId,
  bool ok = false,
  String? code,
  PairingCallFailure? failure,
}) {
  _exactlyOne(ok ? true : null, code, failure);
  const SettingsActionId id = SettingsActionId.deviceTokenRevoke;
  if (ok) {
    return _r(actionRunId, id, UiLevel.ok, DevicePairingTexts.revoked);
  }
  if (code != null) {
    return switch (code) {
      LeaseRpcResultCodes.lost => _r(
        actionRunId,
        id,
        UiLevel.blocked,
        DevicePairingTexts.leaseLost(_revokeWhat),
        code,
      ),
      LeaseRpcResultCodes.deviceNotEligible => _r(
        actionRunId,
        id,
        UiLevel.blocked,
        DevicePairingTexts.notOperator(_revokeWhat),
        code,
      ),
      PairingRpcResultCodes.deviceNotEligible => _r(
        actionRunId,
        id,
        UiLevel.blocked,
        DevicePairingTexts.revokeNotViewer,
        code,
      ),
      _ => throw ArgumentError.value(code, 'code', '폐기가 받을 수 없는 거부 코드'),
    };
  }
  return switch (failure!) {
    PairingCallFailure.notConfigured => _r(
      actionRunId,
      id,
      UiLevel.blocked,
      DevicePairingTexts.notConfigured(_revokeWhat),
    ),
    PairingCallFailure.notSignedIn => _r(
      actionRunId,
      id,
      UiLevel.act,
      DevicePairingTexts.notSignedIn(_revokeWhat),
    ),
    PairingCallFailure.unreachable || PairingCallFailure.unreadable => _r(
      actionRunId,
      id,
      UiLevel.watch,
      DevicePairingTexts.revokeUnknown,
    ),
    PairingCallFailure.noLease => _r(
      actionRunId,
      id,
      UiLevel.blocked,
      DevicePairingTexts.noLease(_revokeWhat),
    ),
    PairingCallFailure.noTicketTtl || PairingCallFailure.biometric =>
      throw ArgumentError.value(failure, 'failure', '폐기의 갈래 아님'),
  };
}
