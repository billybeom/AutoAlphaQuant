// 🆕 R307 — 온보딩 o_10 healthchecks.io 연결 · o_09 시험 알림 왕복(계약 v1.48 01 §56 K451 ~ K458 · 표본
// `m8/onboarding_healthchecks_results` · `m8/onboarding_notify_results`).
//
// 🔴 결과 글자 · 등급 · 재시도 = 엔진 몫(이 파일) — 조립 앱은 그대로 싣는다(`ActionResult.headline` · `reasonCode`) · 표본 글자 그대로.
// 🔴 o_10 = 붙여 넣은 두 키로만 잰다(후보 금고 · 진짜 금고는 읽지도 쓰지도 않는다) — ① 꼴(망 0) ② 체크 목록(API key 읽기)
//    ③ 시험 체크 · 잡 체크 만들기(`ensure` · 멱등 · 첫 핑 전 = new · 경보 0) ④ 시험 체크 첫 신호 1회 ⑤ 시험 체크 멈춤
//    (주기 끝 거짓 경보 0 · `PauseReason.onboardingTest`) → 통과 = 부르는 쪽이 이 뒤에만 [storeHealthchecksKeys].
// 🔴 읽기 전용 키 = 거부(K454 ③) — healthchecks 는 읽기 전용 키로 쓰기를 부르면 «틀린 키»(401)로 답한다. 같은 키로 ② 읽기가
//    통과한 뒤의 쓰기 거절 = 읽기 전용 키다(그 밖 = 그대로).
// 🔴 핑 키가 이 프로젝트 것이 아님 = 방금 만든 체크에 슬러그 핑 404 → 키 거절로 읽는다(체크는 ③ 에서 있음을 확인했다).
// 🔴 o_09 보내기 = 연동 0 이면 보내지 않는다(`NOTIFY_CHANNEL_NONE`) → 시험 체크 · 잡 체크를 다시 `ensure`(연동 `*` 다시 붙임 —
//    o_10 뒤에 붙인 연동도 잡 체크에 붙는다 · 시험이 증명한 길 = 잡 경보의 길) → 시험 체크에 `/fail` 1회(멈춘 체크는 핑으로 깨어난다).
// 🔴 o_09 받음 확인 = 시험 체크에 성공 핑(경보를 거둔다) → 다시 멈춤 · «보낸 적 없음» 판정은 진척을 쥔 부르는 쪽(K452).
// 🆕 R496(미결 746) — 처음 설정이 끝난 폰의 키 바꾸기 = 같은 o_10 흐름 + ⓐ 알림 채널이 없으면 바꾸지 않는다(만들기 · 저장 0)
//    ⓑ 저장한 뒤 한 번도 신호를 못 받은 체크만 성공 신호로 켠다([HealthchecksOnboarding.startNewChecks]).
// 🔴 키 · 핑 주소 · 체크 uuid 값은 어떤 글자 · 결과에도 싣지 않는다(K456).

import 'package:core_engine/core_engine.dart'
    show
        PauseReason,
        PingStatus,
        RemoteCheck,
        RemoteCheckStatus,
        SecretId,
        SecretVault,
        SecretVaultError,
        WatchdogCheckSpec;
import 'package:domain_contracts/domain_contracts.dart'
    show
        HealthchecksInputResultCodes,
        HealthchecksResultCodes,
        NotifyTestResultCodes,
        UiLevel;
import 'package:http/http.dart' as http;

import 'healthchecks_client.dart';

/// 한 줄 결과(등급 · 글자 · 사유 코드 · 다시 해 볼 만한가) — `SupabaseConnectOutcome` 과 같은 꼴.
typedef HealthchecksOnboardingOutcome = ({
  UiLevel level,
  String headline,
  String? reasonCode,
  bool retryable,
});

/// 어느 걸음의 결과인가(글자 끝 동사 · 키 거절 안내가 갈린다).
enum HealthchecksOnboardingStep {
  /// o_10 연결 확인(붙여 넣은 키).
  connect('확인하세요'),

  /// o_09 시험 알림 보내기(저장된 키).
  notifySend('보내세요'),

  /// o_09 받음 확인(저장된 키).
  notifyConfirm('누르세요');

  const HealthchecksOnboardingStep(this.verb);

  /// «다시 …» 뒤 동사.
  final String verb;
}

/// 🔴 결과 글자(표본 글자 그대로 · 표본에 없는 줄 = 같은 꼴로 지음).
abstract final class HealthchecksOnboardingText {
  /// o_10 통과.
  static const String connected = '키를 확인하고 감시 체크를 만들었습니다. 첫 신호를 보냈습니다.';

  /// 🆕 R496(미결 746) — 처음 설정이 끝난 폰에서 키를 바꿈.
  static const String rekeyed =
      '새 키를 확인하고 저장했습니다. 이제 새 키로 감시 신호를 보냅니다. 연결 화면에는 몇 분 뒤에 반영됩니다.';

  /// 🆕 R496 — 새 키의 프로젝트에 알림 채널이 없음(바꾸지 않았다).
  static const String rekeyChannelNone =
      '이 프로젝트에 붙인 알림 채널이 없어 키를 바꾸지 않았습니다. Integrations 화면에서 이메일과 텔레그램을 붙인 뒤 다시 확인하세요.';

  /// o_09 보냄(진행 중).
  static const String notifySent = '시험 알림을 보냈습니다. 받았으면 받음 확인을 누르세요.';

  /// o_09 받음 확인(VERIFIED).
  static const String notifyConfirmed = '알림 채널을 확인했습니다.';

  /// o_09 연동 0.
  static const String channelNone =
      '붙인 알림 채널이 없습니다. Integrations 화면에서 이메일과 텔레그램을 붙인 뒤 다시 보내세요.';

  /// o_09 보낸 적 없음.
  static const String notSent = '보낸 시험 알림이 없습니다. 시험 알림을 먼저 보내세요.';

  /// 입력 문제 4(망 0).
  static String input(String code) => switch (code) {
    HealthchecksInputResultCodes.empty => 'API key와 Ping key를 모두 붙여 넣으세요.',
    HealthchecksInputResultCodes.whitespace =>
      '붙여 넣은 값에 빈칸이나 따옴표가 섞였습니다. 다시 복사하세요.',
    HealthchecksInputResultCodes.apiKeyInvalid =>
      'API key 형식이 아닙니다. API Access 화면의 키를 그대로 복사하세요.',
    HealthchecksInputResultCodes.pingKeyInvalid =>
      'Ping key 형식이 아닙니다. API Access 화면의 키를 그대로 복사하세요.',
    _ => throw ArgumentError.value(code, 'code', '입력 문제 코드가 아니다'),
  };

  /// 호출 실패 13 × 걸음 3.
  static String failure(HealthchecksErrorKind k, HealthchecksOnboardingStep s) {
    final String again = '잠시 뒤 다시 ${s.verb}';
    final bool pasted = s == HealthchecksOnboardingStep.connect;
    return switch (k) {
      HealthchecksErrorKind.missingKey =>
        '저장된 healthchecks.io 키가 없습니다. healthchecks.io 연결 단계를 먼저 끝내세요.',
      HealthchecksErrorKind.badSlug => '체크 이름이 거절되었습니다. $again.',
      HealthchecksErrorKind.unknownCheck => '시험 체크를 찾지 못했습니다. $again.',
      HealthchecksErrorKind.ambiguousSlug =>
        '같은 이름의 체크가 둘 이상입니다. healthchecks.io에서 겹치는 체크를 지운 뒤 다시 ${s.verb}.',
      HealthchecksErrorKind.rateLimited => '시도가 너무 잦습니다. $again.',
      HealthchecksErrorKind.badRequest => '요청이 거절되었습니다. $again.',
      HealthchecksErrorKind.unauthorized =>
        pasted
            ? '키가 거절되었습니다. API Access 화면에서 키를 다시 확인하세요.'
            : '키가 거절되었습니다. healthchecks.io 연결 단계를 다시 확인하세요.',
      HealthchecksErrorKind.readOnlyKey =>
        pasted
            ? '읽기 전용 키입니다. 읽기쓰기 API key를 만들어 붙여 넣으세요.'
            : '읽기 전용 키입니다. healthchecks.io 연결 단계에서 읽기쓰기 API key로 다시 연결하세요.',
      HealthchecksErrorKind.refusedPause => '시험 체크를 멈추지 못했습니다. $again.',
      HealthchecksErrorKind.checkLimit =>
        '체크를 더 만들 수 없습니다. 쓰지 않는 체크를 지운 뒤 다시 ${s.verb}.',
      HealthchecksErrorKind.server => '서버가 응답하지 못했습니다. $again.',
      HealthchecksErrorKind.network =>
        '연결되지 않았습니다. 인터넷 연결을 확인한 뒤 다시 ${s.verb}.',
      HealthchecksErrorKind.badResponse => '예상하지 못한 응답입니다. $again.',
    };
  }
}

/// 진척 FAILED 로 적는 o_10 사유 — 사람이 키 · 프로젝트를 고칠 것(엔진 카탈로그에 실패 문장이 있는 것)만 · 그 밖(입력 문제 = 망 0 ·
/// 망 · 서버 · 과속 · 응답 꼴) = 진척 그대로(결과 글자만) · 🔴 이미 VERIFIED 면 내리지 않는다(부르는 쪽).
const Set<String> kHealthchecksConnectFailedCodes = <String>{
  HealthchecksResultCodes.unauthorized,
  HealthchecksResultCodes.readOnlyKey,
  HealthchecksResultCodes.checkLimit,
};

/// 진척 FAILED 로 적는 o_09 보내기 사유(같은 규칙).
const Set<String> kNotifySendFailedCodes = <String>{
  NotifyTestResultCodes.channelNone,
  HealthchecksResultCodes.unauthorized,
};

/// 다시 해 볼 만한가 = 망 · 서버 · 과속만(K457 — 그 밖 = 다시 눌러도 같다).
bool healthchecksRetryable(HealthchecksErrorKind k) => switch (k) {
  HealthchecksErrorKind.rateLimited ||
  HealthchecksErrorKind.server ||
  HealthchecksErrorKind.network => true,
  _ => false,
};

/// 호출 실패 → 결과(망 · 서버 · 과속 = WATCH · 그 밖 = BLOCKED).
HealthchecksOnboardingOutcome healthchecksFailureOutcome(
  HealthchecksErrorKind k,
  HealthchecksOnboardingStep s,
) {
  final bool retry = healthchecksRetryable(k);
  return (
    level: retry ? UiLevel.watch : UiLevel.blocked,
    headline: HealthchecksOnboardingText.failure(k, s),
    reasonCode: k.wire,
    retryable: retry,
  );
}

/// 입력 문제 → 결과(망 0 · BLOCKED · 다시 붙여 넣어야 하므로 재시도 아님).
HealthchecksOnboardingOutcome healthchecksInputOutcome(String code) => (
  level: UiLevel.blocked,
  headline: HealthchecksOnboardingText.input(code),
  reasonCode: code,
  retryable: false,
);

/// o_10 통과.
const HealthchecksOnboardingOutcome kHealthchecksConnected = (
  level: UiLevel.ok,
  headline: HealthchecksOnboardingText.connected,
  reasonCode: null,
  retryable: false,
);

/// 🆕 R496(미결 746) — 처음 설정이 끝난 폰에서 키를 바꿈(체크는 이미 있을 수 있다 = «만들었습니다»라고 하지 않는다).
const HealthchecksOnboardingOutcome kHealthchecksRekeyed = (
  level: UiLevel.ok,
  headline: HealthchecksOnboardingText.rekeyed,
  reasonCode: null,
  retryable: false,
);

/// 🆕 R496 — 키를 바꾸려는 프로젝트에 알림 채널이 없음(체크 만들기 · 저장 0) — 그대로 바꾸면 작업이 멈춰도 알림이 갈 곳이 없다.
const HealthchecksOnboardingOutcome kHealthchecksRekeyChannelNone = (
  level: UiLevel.blocked,
  headline: HealthchecksOnboardingText.rekeyChannelNone,
  reasonCode: NotifyTestResultCodes.channelNone,
  retryable: false,
);

/// 🆕 R454 — 시험 체크에 싣는 신호 메모(텔레그램 · 메일에 그대로 나온다) — o_10 연결 확인.
const String kOnboardingConnectedPing = 'healthchecks 연결을 확인했습니다.';

/// o_09 시험 알림.
const String kNotifyTestPing = '시험 알림입니다. 실제 문제가 생긴 것은 아닙니다.';

/// o_09 받음 확인.
const String kNotifyTestConfirmedPing = '시험 알림을 받은 것을 확인했습니다.';

/// o_09 보냄.
const HealthchecksOnboardingOutcome kNotifyTestSent = (
  level: UiLevel.ok,
  headline: HealthchecksOnboardingText.notifySent,
  reasonCode: null,
  retryable: false,
);

/// o_09 받음 확인.
const HealthchecksOnboardingOutcome kNotifyTestConfirmed = (
  level: UiLevel.ok,
  headline: HealthchecksOnboardingText.notifyConfirmed,
  reasonCode: null,
  retryable: false,
);

/// o_09 연동 0.
const HealthchecksOnboardingOutcome kNotifyChannelNone = (
  level: UiLevel.blocked,
  headline: HealthchecksOnboardingText.channelNone,
  reasonCode: NotifyTestResultCodes.channelNone,
  retryable: false,
);

/// o_09 보낸 적 없음(부르는 쪽이 진척으로 판정).
const HealthchecksOnboardingOutcome kNotifyTestNotSent = (
  level: UiLevel.blocked,
  headline: HealthchecksOnboardingText.notSent,
  reasonCode: NotifyTestResultCodes.testNotSent,
  retryable: false,
);

// 🔵 꼴은 느슨하게(서버가 판정한다 — 꼴 검사는 URL · 빈칸 · 다른 칸 값 같은 «붙여넣기 실수»만 거른다).
final RegExp _apiKeyShape = RegExp(r'^[A-Za-z0-9_-]{20,64}$');
final RegExp _pingKeyShape = RegExp(r'^[A-Za-z0-9_-]{16,64}$');
final RegExp _blankOrQuote = RegExp('[\\s"\'`]');

/// 붙여 넣은 두 키의 첫 문제(`HealthchecksInputResultCodes` · 없음 = null) — 빈 칸 → 빈칸 · 따옴표 → API key → Ping key.
String? healthchecksInputProblem({
  required String? apiKey,
  required String? pingKey,
}) {
  final String a = apiKey?.trim() ?? '';
  final String p = pingKey?.trim() ?? '';
  if (a.isEmpty || p.isEmpty) return HealthchecksInputResultCodes.empty;
  if (_blankOrQuote.hasMatch(a) || _blankOrQuote.hasMatch(p)) {
    return HealthchecksInputResultCodes.whitespace;
  }
  if (!_apiKeyShape.hasMatch(a)) {
    return HealthchecksInputResultCodes.apiKeyInvalid;
  }
  if (!_pingKeyShape.hasMatch(p)) {
    return HealthchecksInputResultCodes.pingKeyInvalid;
  }
  return null;
}

/// 칸 하나의 문제(붙여넣기 칸이 쓴다 · 없음 = null) — 빈 칸 → 빈칸 · 따옴표 → 꼴.
String? _fieldProblem(String raw, RegExp shape, String invalid) {
  final String v = raw.trim();
  if (v.isEmpty) return HealthchecksInputResultCodes.empty;
  if (_blankOrQuote.hasMatch(v)) return HealthchecksInputResultCodes.whitespace;
  return shape.hasMatch(v) ? null : invalid;
}

/// API key 칸 하나의 문제(`HealthchecksInputResultCodes` · 없음 = null).
String? healthchecksApiKeyProblem(String raw) => _fieldProblem(
  raw,
  _apiKeyShape,
  HealthchecksInputResultCodes.apiKeyInvalid,
);

/// Ping key 칸 하나의 문제(`HealthchecksInputResultCodes` · 없음 = null).
String? healthchecksPingKeyProblem(String raw) => _fieldProblem(
  raw,
  _pingKeyShape,
  HealthchecksInputResultCodes.pingKeyInvalid,
);

/// 두 키를 금고에 둔다(o_10 통과 뒤에만 부른다 · 앞뒤 빈칸 뗌) — 🔴 꼴이 아니면 [ArgumentError](금고 쓰기 0) · 금고 실패 = 그대로 던진다.
Future<void> storeHealthchecksKeys(
  SecretVault vault, {
  required String apiKey,
  required String pingKey,
}) async {
  if (healthchecksInputProblem(apiKey: apiKey, pingKey: pingKey) != null) {
    throw ArgumentError('healthchecks 키 꼴이 아니다(값 생략)');
  }
  await vault.write(HealthchecksClient.apiKeyId, apiKey.trim());
  await vault.write(HealthchecksClient.pingKeyId, pingKey.trim());
}

/// 후보 금고 — 붙여 넣은 두 값만 읽힌다(쓰기 · 지우기 = 거절 · 🔴 `toString` 에 값 0).
final class _CandidateVault implements SecretVault {
  _CandidateVault(this._api, this._ping);

  final String _api;
  final String _ping;

  @override
  Future<String?> read(SecretId id) async => id == HealthchecksClient.apiKeyId
      ? _api
      : id == HealthchecksClient.pingKeyId
      ? _ping
      : null;

  @override
  Future<void> write(SecretId id, String value) async =>
      throw const SecretVaultError('후보 금고는 쓰지 않는다');

  @override
  Future<void> delete(SecretId id) async =>
      throw const SecretVaultError('후보 금고는 지우지 않는다');

  @override
  Future<Set<SecretId>> ids() async => <SecretId>{
    HealthchecksClient.apiKeyId,
    HealthchecksClient.pingKeyId,
  };

  @override
  String toString() => '_CandidateVault(2)';
}

/// o_10 · o_09 흐름(R307) — 어댑터 설정은 [HealthchecksClient] 와 같다.
class HealthchecksOnboarding {
  /// 만든다 — [vault] = 진짜 금고(o_09 만 읽는다 · o_10 은 후보 금고).
  HealthchecksOnboarding(
    this._http,
    this._vault, {
    this.pingBase,
    this.apiBase,
    this.timeout = const Duration(seconds: 10),
    this.backoff = const <Duration>[Duration(seconds: 1), Duration(seconds: 2)],
    this.sleep,
  });

  final http.Client _http;
  final SecretVault _vault;

  /// 핑 주소 바탕(없음 = 기본).
  final Uri? pingBase;

  /// 관리 API 바탕(없음 = 기본).
  final Uri? apiBase;

  /// 시도 한 번의 상한.
  final Duration timeout;

  /// 재시도 전 기다림.
  final List<Duration> backoff;

  /// 기다리기(시험).
  final HealthchecksSleep? sleep;

  HealthchecksClient _client(SecretVault v) => HealthchecksClient(
    _http,
    v,
    pingBase: pingBase,
    apiBase: apiBase,
    timeout: timeout,
    backoff: backoff,
    sleep: sleep,
  );

  /// o_10 연결 확인 — 통과 = [kHealthchecksConnected](🔴 저장 = 부르는 쪽이 이 뒤에만 [storeHealthchecksKeys]).
  /// [testCheck] = 온보딩 시험 체크 · [checks] = 지금 축의 잡 체크.
  /// 🆕 R496 [needChannel] = 키 바꾸기 — 그 프로젝트에 알림 채널이 하나도 없으면 [kHealthchecksRekeyChannelNone](체크 만들기 0). 처음
  /// 설정은 묻지 않는다(채널은 다음 단계 o_09 가 본다).
  Future<HealthchecksOnboardingOutcome> connect({
    required String? apiKey,
    required String? pingKey,
    required WatchdogCheckSpec testCheck,
    required List<WatchdogCheckSpec> checks,
    bool needChannel = false,
  }) async {
    final String? input = healthchecksInputProblem(
      apiKey: apiKey,
      pingKey: pingKey,
    );
    if (input != null) return healthchecksInputOutcome(input);
    final HealthchecksClient c = _client(
      _CandidateVault(apiKey!.trim(), pingKey!.trim()),
    );
    const HealthchecksOnboardingStep s = HealthchecksOnboardingStep.connect;
    try {
      await c.checks();
    } on HealthchecksError catch (e) {
      return healthchecksFailureOutcome(e.kind, s);
    }
    // 읽기 통과 뒤의 쓰기 거절 = 읽기 전용 키.
    HealthchecksErrorKind writeKind(HealthchecksErrorKind k) =>
        k == HealthchecksErrorKind.unauthorized
        ? HealthchecksErrorKind.readOnlyKey
        : k;
    try {
      if (needChannel && await c.channelCount() == 0) {
        return kHealthchecksRekeyChannelNone;
      }
      await c.ensure(testCheck);
      for (final WatchdogCheckSpec spec in checks) {
        await c.ensure(spec);
      }
    } on HealthchecksError catch (e) {
      return healthchecksFailureOutcome(writeKind(e.kind), s);
    }
    try {
      await c.ping(
        testCheck.slug,
        PingStatus.success,
        note: kOnboardingConnectedPing,
      );
    } on HealthchecksError catch (e) {
      // 방금 있음을 확인한 체크에 404 = 핑 키가 이 프로젝트 것이 아니다.
      return healthchecksFailureOutcome(
        e.kind == HealthchecksErrorKind.unknownCheck
            ? HealthchecksErrorKind.unauthorized
            : e.kind,
        s,
      );
    }
    try {
      await c.pause(testCheck.slug, reason: PauseReason.onboardingTest);
    } on HealthchecksError catch (e) {
      return healthchecksFailureOutcome(writeKind(e.kind), s);
    }
    return kHealthchecksConnected;
  }

  /// 🆕 R496(01 §8 미결 746) — 새 키를 저장한 뒤(저장된 키로), [slugs] 가운데 아직 한 번도 신호를 못 받은 체크에 성공 신호를 한 번씩
  /// 보내 켠다. 그런 체크는 바깥이 알리지 않아, 다른 프로젝트로 옮긴 뒤 작업이 한 번도 못 돌면 아무도 모른다(미결 663 과 같은 틈).
  ///
  /// 🔴 이미 신호를 받아 온 체크(정상 · 늦음 · 끊김)와 멈춘 체크에는 보내지 않는다 — 끊김을 «정상»으로 덮거나 멈춘 것을 깨우지 않는다.
  /// 🔴 던지지 않는다 · 첫 실패에서 그친다 — 못 켠 체크는 제 작업이 처음 돌 때 켜진다(키는 이미 저장됐다).
  Future<void> startNewChecks(
    Iterable<String> slugs, {
    required String note,
  }) async {
    final HealthchecksClient c = _client(_vault);
    try {
      final Set<String> fresh = <String>{
        for (final RemoteCheck r in await c.checks())
          if (r.status == RemoteCheckStatus.fresh && !r.started) r.slug,
      };
      for (final String slug in slugs) {
        if (!fresh.contains(slug)) continue;
        await c.ping(slug, PingStatus.success, note: note);
      }
    } on Object {
      // 켜지 못함 = 키 바꾸기는 그대로 끝났다.
    }
  }

  /// o_09 시험 알림 보내기 — 연동 0 = [kNotifyChannelNone](보내지 않음) · 통과 = [kNotifyTestSent](부르는 쪽 = 진행 중).
  Future<HealthchecksOnboardingOutcome> sendNotifyTest({
    required WatchdogCheckSpec testCheck,
    required List<WatchdogCheckSpec> checks,
  }) async {
    final HealthchecksClient c = _client(_vault);
    try {
      if (await c.channelCount() == 0) return kNotifyChannelNone;
      await c.ensure(testCheck);
      for (final WatchdogCheckSpec spec in checks) {
        await c.ensure(spec);
      }
      await c.ping(testCheck.slug, PingStatus.fail, note: kNotifyTestPing);
    } on HealthchecksError catch (e) {
      return healthchecksFailureOutcome(
        e.kind,
        HealthchecksOnboardingStep.notifySend,
      );
    }
    return kNotifyTestSent;
  }

  /// o_09 받음 확인 — 시험 체크에 성공 핑(경보를 거둔다) → 다시 멈춤 · 통과 = [kNotifyTestConfirmed](부르는 쪽 = VERIFIED).
  /// 🔴 «보낸 적 없음»([kNotifyTestNotSent]) = 진척을 쥔 부르는 쪽이 이것을 부르기 전에 판정한다.
  Future<HealthchecksOnboardingOutcome> confirmNotifyTest({
    required WatchdogCheckSpec testCheck,
  }) async {
    final HealthchecksClient c = _client(_vault);
    try {
      await c.ping(
        testCheck.slug,
        PingStatus.success,
        note: kNotifyTestConfirmedPing,
      );
      await c.pause(testCheck.slug, reason: PauseReason.onboardingTest);
    } on HealthchecksError catch (e) {
      return healthchecksFailureOutcome(
        e.kind,
        HealthchecksOnboardingStep.notifyConfirm,
      );
    }
    return kNotifyTestConfirmed;
  }

  @override
  String toString() => 'HealthchecksOnboarding';
}
