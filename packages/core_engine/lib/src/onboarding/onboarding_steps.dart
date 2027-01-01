// 온보딩 단계 목록 · 상세 VM 짓기(E11p4a · 설계 13 §8 R122 · 앱 01 §25 K15 · K17 · K18 · C-50 ⑥⑦ · 04 §9 O-01 · O-02).
//
// 🔴 카탈로그 = v1.16 표본(`m8/onboarding_steps_fresh` · `_advisory`)의 id · 차례 · 필수도 · 글자 그대로 — 엔진 정본(R122 O1).
//    문구는 표본에 있는 글자만 쓴다 · 표본에 없는 칸(where · how 대부분) = null(지어내지 않는다).
// 🔴 고르기 전(onboarding_choice 없음) = 행 0 + 빈 문장(표본 `_steps_empty`) · 고른 뒤 = 그 방식의 카탈로그.
// 🔴 사실 = 진척 행(`onboarding_progress`) · 조립 앱의 실측(권한 등)을 [OnboardingStepFact] 로 받는다 —
//    원천이 없는 필수 단계 = 게이트 UNKNOWN(막힘 — 마무리로 못 간다 · 표본 `CONNECTION_STATE` · `DEVICE_LEDGER`).
// 🔴 마무리 링크 = 필수 전부 VERIFIED ∧ 게이트 전부 null · PASS · NOT_APPLICABLE(K17).

import 'package:domain_contracts/domain_contracts.dart'
    show
        AppRoutes,
        ConnectionTargetCodes,
        CredentialKindCodes,
        GateBadge,
        GateState,
        GithubArchiveResultCodes,
        HealthchecksResultCodes,
        NotifyTestResultCodes,
        OnboardingAction,
        OnboardingSlotIds,
        OnboardingStep,
        OnboardingStepDetailVm,
        OnboardingStepsVm,
        OnboardingTrack,
        OperatingMode,
        Saf309Codes,
        SettingsActionId,
        StepRequirement,
        StepState;

import '../ops/ledger_views.dart' show kstDateText;
import 'survival_probe.dart' show SurvivalProbeCodes;

/// 단계 하나의 사실(진척 행 · 실측).
class OnboardingStepFact {
  /// 사실을 만든다.
  const OnboardingStepFact({
    required this.state,
    this.verifiedUntil,
    this.failureReasonCode,
    this.stage,
  });

  /// 🔴 원천이 없다(확인할 길이 아직 없다) — 필수면 게이트 UNKNOWN.
  const OnboardingStepFact.unknown()
    : state = null,
      verifiedUntil = null,
      failureReasonCode = null,
      stage = null;

  /// 상태(null = 원천 없음).
  final StepState? state;

  /// 유효 기한.
  final DateTime? verifiedUntil;

  /// 실패 원문 코드.
  final String? failureReasonCode;

  /// 🆕 E11k-d2(R216) — 진행 중 단계의 안쪽 지점(카탈로그 `stageLabels` 의 키 · 예 [kOnboardingStageSignedIn]) · 없음 = null.
  /// 🔴 상태를 바꾸지 않는다 — 확인 글자만 고른다(슬롯 · 동작은 상태로 고른다 · 계약 v1.31 K241).
  final String? stage;
}

/// 🆕 E11k-d2(R216) — o_07 로그인을 마친 지점(조립 앱 = 이 기기 Auth 세션이 있다).
const String kOnboardingStageSignedIn = 'SIGNED_IN';

/// 🆕 R287(01 §8 미결 250 · 270) — o_07 ④ 왕복이 아직 통과하지 못한 까닭(로그인 뒤 · 확인 글자만 · 상태 · 슬롯 · 동작 무변경 — K241).
/// SQL 을 아직 안 돌림 = [kOnboardingStageSignedIn] 그대로.
const String kOnboardingStageSignupOpen = 'SIGNUP_OPEN';

/// 🆕 R287 — 이 폰의 기기 행이 은퇴 · 회수 상태.
const String kOnboardingStageDeviceBlocked = 'DEVICE_BLOCKED';

/// 🆕 R287 — 망 · 서버(잠시 뒤 다시 확인한다).
const String kOnboardingStageUnreachable = 'UNREACHABLE';

/// 🆕 R287 — 서버가 거절했거나 쓴 행이 되읽히지 않음.
const String kOnboardingStageRejected = 'REJECTED';

/// 🆕 E11k-d2 — 진행 중일 때 바꿔 끼우는 상세(안내 · 동작 · 슬롯 · 계약 v1.31 K241 «단계 안 슬롯 바뀜»).
class _Phase {
  const _Phase({
    required this.whereText,
    required this.howText,
    required this.verify,
    required this.secretSlotId,
    this.settledHowText,
  });
  final String whereText;
  final String howText;
  final OnboardingAction verify;
  final String secretSlotId;

  /// 🆕 R491 — 처음 설정이 끝난 뒤의 «어떻게 확인하나»(없음 = [howText]).
  final String? settledHowText;
}

/// 방식 하나에서의 자리(필수도 · 차례).
class _Place {
  const _Place(this.need, this.order, {this.title, this.why, this.outOfScope});
  final StepRequirement need;
  final int order;
  final String? title;
  final String? why;

  /// 이 방식에서는 해당 없음(게이트 TRACK_SCOPE · NOT_APPLICABLE) 문장.
  final String? outOfScope;
}

/// 카탈로그 한 단계.
class _Spec {
  const _Spec({
    required this.id,
    required this.title,
    required this.why,
    required this.seconds,
    required this.estimatedText,
    this.auto,
    this.advisory,
    this.verificationLabel,
    this.inProgressLabel,
    this.stageLabels = const <String, String>{},
    this.inProgressPhase,
    this.unknownGate,
    this.after,
    this.hasDetail = true,
    this.whereText,
    this.howText,
    this.settledHowText,
    this.doneText,
    this.verify,
    this.secretSlotId,
    this.failureTexts = const <String, String>{},
    this.failureInDetail = false,
  });

  final String id;
  final String title;
  final String why;
  final int seconds;
  final String estimatedText;
  final _Place? auto;
  final _Place? advisory;
  final String? verificationLabel;

  /// 🆕 E11k-c(R206) — 진행 중(`IN_PROGRESS`)일 때의 확인 글자(없음 = [verificationLabel]).
  final String? inProgressLabel;

  /// 🆕 E11k-d2(R216) — 진행 중 안쪽 지점별 확인 글자(사실 `stage` → 글자 · 없는 키 = [inProgressLabel]).
  final Map<String, String> stageLabels;

  /// 🆕 E11k-d2(R216) — 진행 중일 때의 상세(안내 · 동작 · 슬롯 · 없음 = 기본 칸 그대로).
  final _Phase? inProgressPhase;

  /// 원천 없음 게이트(code, label) — 필수일 때만 붙는다.
  final (String, String)? unknownGate;

  /// 앞 단계(id, 짧은 이름) — 그 단계가 VERIFIED 여야 열린다.
  final (String, String)? after;
  final bool hasDetail;
  final String? whereText;
  final String? howText;

  /// 🆕 R491 — 처음 설정이 끝난 뒤에도 다시 할 수 있는 단계의 «어떻게 확인하나»(없음 = 끝난 뒤에도 같은 상세).
  final String? settledHowText;

  /// 🆕 R505(01 §8 미결 781) — 처음 설정 중에 끝난 단계의 글(없음 = 끝나도 같은 상세) — 있으면 «어디서» · 동작을 걷고 이 글만 싣는다.
  final String? doneText;
  final OnboardingAction? verify;
  final String? secretSlotId;
  final Map<String, String> failureTexts;

  /// 🆕 R501(01 §8 미결 769) — 실패 문장을 단계 화면의 «어떻게» 자리에도 싣는다(누를 동작이 없는 단계 — 거절한 사람이 그 화면에서 바로 읽는다).
  final bool failureInDetail;
}

const String _connUnknown = '연결 상태를 확인하지 못했습니다. 확인될 때까지 진행할 수 없습니다.';
const (String, String) _conn = ('CONNECTION_STATE', _connUnknown);

/// 🔴 카탈로그(v1.16 표본 그대로 · R122 O1).
const List<_Spec> _catalogue = <_Spec>[
  _Spec(
    id: 'o_01',
    title: '기기 등록',
    why: '이 폰을 운영 기기로 등록합니다.',
    seconds: 180,
    estimatedText: '약 3분',
    auto: _Place(StepRequirement.required_, 1),
    advisory: _Place(StepRequirement.required_, 1),
    verificationLabel: '이 폰을 운영 기기로 등록',
    // 🆕 R287 — 원천 = o_07 ④ 왕복이 되읽은 이 폰의 기기 행(등록 동작은 따로 없다).
    howText: 'Supabase 연결 단계에서 이 폰의 정보를 서버에 저장하고 다시 읽어서 확인합니다.',
    unknownGate: ('DEVICE_LEDGER', '기기 등록 기록을 확인하지 못했습니다. 확인될 때까지 진행할 수 없습니다.'),
  ),
  _Spec(
    id: 'o_02',
    title: 'KIS 모의 앱키 등록',
    why: '시세와 모의 주문에 쓰는 키입니다. 실전 키는 지금 넣지 않습니다.',
    seconds: 900,
    estimatedText: '약 15분',
    auto: _Place(StepRequirement.required_, 2),
    advisory: _Place(
      StepRequirement.required_,
      2,
      title: 'KIS 모의 앱키(시세)',
      why: '직접 적은 체결 가격이 맞는 범위인지 확인하려면 시세가 필요합니다.',
    ),
    verificationLabel: '토큰 발급 + 모의 잔고 조회 1회',
    whereText: '한국투자증권 KIS Developers 홈페이지의 모의투자 메뉴에서 앱키와 앱시크릿을 발급받습니다.',
    howText: '토큰을 한 번 발급하고 모의 잔고를 한 번 조회해 확인합니다.',
    verify: OnboardingAction(
      id: SettingsActionId.credentialVerify,
      args: <String, String>{'kind': CredentialKindCodes.kisPaper},
      label: '검증 실행',
    ),
    secretSlotId: OnboardingSlotIds.secretKisMock,
    // 🆕 E11p4b(R125) — 키 검증 거절(표본 `_verify_results` 글자).
    failureTexts: <String, String>{
      'CREDENTIAL_REJECTED': '앱키가 거절되었습니다. 발급 화면에서 키를 다시 확인하세요.',
    },
  ),
  _Spec(
    id: 'o_03',
    title: '계좌 연결 · 절세계좌 확인',
    why: '슬리브(역할별로 나눈 돈)마다 쓸 계좌를 연결하고, 절세계좌가 맞는지 한 번 확인합니다.',
    seconds: 600,
    estimatedText: '약 10분',
    auto: _Place(StepRequirement.required_, 3),
    advisory: _Place(StepRequirement.required_, 3),
    // 🆕 R305 — VERIFIED = POT 계좌가 절세계좌로 판정됨(SAF-309 시작 시 검사 · 실전 잣대 · 사람이 누르는 동작 0).
    verificationLabel: '절세계좌 판정 1회 통과',
    howText: '앱에 정해 둔 슬리브별 계좌 연결표를 씁니다. 모의 앱키를 확인하면 POT 계좌가 절세계좌인지 자동으로 판정합니다.',
    unknownGate: _conn,
    after: ('o_02', '모의 앱키'),
    failureTexts: <String, String>{
      Saf309Codes.denyTaxableAccount: 'POT 계좌가 일반 계좌로 정해져 있어 절세계좌 판정을 통과하지 못했습니다. 계좌 연결표를 고친 새 버전의 앱이 필요합니다.',
      Saf309Codes.denyUnverifiedFailClosed:
          'POT 계좌의 유형을 확인하지 못해 절세계좌 판정을 통과하지 못했습니다. 계좌 연결표를 고친 새 버전의 앱이 필요합니다.',
    },
  ),
  _Spec(
    id: 'o_05',
    title: '알림 권한',
    why: '안내와 경보를 놓치지 않으려면 필요합니다.',
    seconds: 120,
    estimatedText: '약 2분',
    auto: _Place(StepRequirement.recommended, 4),
    advisory: _Place(StepRequirement.recommended, 5),
    failureTexts: <String, String>{
      'PERMISSION_DENIED': '알림 권한이 꺼져 있습니다. 휴대폰 설정에서 켠 뒤 다시 확인하세요.',
    },
    failureInDetail: true,
  ),
  _Spec(
    id: 'o_06',
    title: '배터리 최적화 예외',
    why: '새벽 자동 작업이 절전 때문에 멈추지 않게 합니다.',
    seconds: 240,
    estimatedText: '약 4분',
    auto: _Place(StepRequirement.recommended, 5),
    whereText: '휴대폰 설정 → 배터리 → 앱 최적화 제외에서 이 앱을 고릅니다.',
    howText: '다음 새벽 작업이 시작되면 앱이 확인합니다.',
  ),
  _Spec(
    id: 'o_07',
    title: 'Supabase 연결',
    why: '다른 기기에서도 볼 수 있게 기록을 올립니다.',
    seconds: 600,
    estimatedText: '약 10분',
    auto: _Place(StepRequirement.required_, 6),
    advisory: _Place(StepRequirement.required_, 6),
    // 🆕 R287 — VERIFIED = ④ 왕복 통과(가입 닫힘 ∧ 이 폰의 기기 행을 쓰고 되읽음 — 미결 250).
    verificationLabel: '기기 정보 저장하고 다시 읽기 1회',
    // 🆕 E11k-c(R206 · 계약 v1.29 01 §39 · 표본 `m8/onboarding_step_detail_supabase`) — 첫 판 = ② 주소 · 공개 키 → 서버 시각
    //    1회(진행 중 · VERIFIED = 쓰기-읽기 왕복 뒤 — 로그인 · SQL = E11k-d · e · 그때 VERIFIED 글자를 단다).
    inProgressLabel: '서버 시각 확인됨: 로그인과 SQL 단계가 남았습니다',
    whereText: 'Supabase 프로젝트 설정의 API Keys 화면에서 프로젝트 주소와 publishable 키를 복사합니다. 비밀 키와 service_role 키는 넣지 않습니다.',
    howText: '서버 시각을 한 번 읽어 연결을 확인합니다. 로그인과 SQL 실행은 다음 단계에서 합니다.',
    // 🆕 R491(미결 743) — 처음 설정이 끝난 폰(«연결»에서 엶)에는 SQL 단계가 없다.
    settledHowText: '서버 시각을 한 번 읽어 연결을 확인합니다. 확인되면 이 화면에서 이어서 로그인합니다.',
    // 🆕 R505(미결 781 ⓒ) — 전에는 끝나면 빈 주소 칸으로 돌아가 덜 끝난 것처럼 보였다.
    doneText: 'Supabase 연결을 마쳤습니다. 이 단계에서 더 할 일은 없습니다.',
    verify: OnboardingAction(
      id: SettingsActionId.connectionTest,
      args: <String, String>{'target': ConnectionTargetCodes.supabase},
      label: '연결 확인',
    ),
    secretSlotId: OnboardingSlotIds.supabaseConnect,
    // 🆕 E11k-d2(R216 · 계약 v1.31 01 §40 K241 · 표본 `m8/onboarding_step_detail_supabase_login`) — ② 통과(진척 IN_PROGRESS) 뒤
    //    같은 단계에서 ③ 로그인 칸 · `supabaseSignIn{}` · 로그인 통과 = 여전히 진행 중 + 확인 글자만 바뀜(VERIFIED = 왕복 뒤).
    stageLabels: <String, String>{
      kOnboardingStageSignedIn: '로그인됨: SQL 단계가 남았습니다',
      kOnboardingStageSignupOpen:
          '로그인됨: 새 사용자 가입이 열려 있습니다. Authentication 설정에서 끄면 확인을 이어 갑니다.',
      kOnboardingStageDeviceBlocked:
          '로그인됨: 이 폰은 은퇴했거나 회수된 기기입니다. 첫 화면의 다시 시작하기로 들어가세요.',
      kOnboardingStageUnreachable:
          '로그인됨: 서버에 연결하지 못해 확인을 마치지 못했습니다. 잠시 뒤 다시 확인합니다.',
      kOnboardingStageRejected:
          '로그인됨: 서버가 확인을 받아 주지 않았습니다. SQL 실행 결과와 연결 단계를 다시 보세요.',
    },
    inProgressPhase: _Phase(
      whereText: 'Supabase 프로젝트의 Authentication 화면에서 만든 계정의 이메일과 비밀번호를 비밀번호 관리자에서 복사합니다.',
      howText: '이메일과 비밀번호로 한 번 로그인합니다. 비밀번호는 저장하지 않고 로그인 상태만 이 기기에 둡니다. SQL 실행은 다음 단계에서 합니다.',
      settledHowText: '이메일과 비밀번호로 한 번 로그인합니다. 비밀번호는 저장하지 않고 로그인 상태만 이 기기에 둡니다.',
      verify: OnboardingAction(
        id: SettingsActionId.supabaseSignIn,
        args: <String, String>{},
        label: '로그인',
      ),
      secretSlotId: OnboardingSlotIds.supabaseLogin,
    ),
    unknownGate: _conn,
  ),
  _Spec(
    id: 'o_08',
    title: 'GitHub 데이터 저장소',
    why: '매일 기록을 보관합니다.',
    seconds: 600,
    estimatedText: '약 10분',
    auto: _Place(StepRequirement.required_, 7),
    advisory: _Place(StepRequirement.required_, 7),
    // 🆕 R308(계약 v1.48 01 §56 K451 · K455 · 표본 `m8/onboarding_step_detail_github`) — 저장소 이름 + Fine-grained 토큰 →
    //    꼴(망 0 · Classic 거부) → 저장소 읽기(공개 = 거부) → 빈 커밋 1회 → 통과한 뒤에만 저장 → VERIFIED(기한 = 토큰 만료일).
    verificationLabel: '토큰으로 시험 기록 1회',
    whereText: 'GitHub의 Settings → Developer settings → Fine-grained tokens에서 데이터 저장소 하나에만 Contents 읽기쓰기를 준 토큰을 만들어 복사합니다. 저장소 이름은 소유자/이름 형식입니다.',
    howText: '저장소가 비공개인지 확인하고 토큰으로 내용 없는 시험 기록(빈 커밋)을 한 번 올립니다. 통과해야 토큰을 저장하고 만료일을 보여 줍니다.',
    verify: OnboardingAction(
      id: SettingsActionId.connectionTest,
      args: <String, String>{'target': ConnectionTargetCodes.githubArchive},
      label: '연결 확인',
    ),
    secretSlotId: OnboardingSlotIds.githubArchive,
    unknownGate: _conn,
    // 🔴 실패 문장 = 진척 FAILED 로 적는 것(사람이 토큰 · 저장소를 고칠 것)만 — 입력 문제(망 0) · 망 · 서버 · 과속 · 응답 꼴 = 진척
    //    그대로(결과 글자만) · 글자 = 결과 표본 `m8/onboarding_github_results` 의 BLOCKED 줄 그대로.
    failureTexts: <String, String>{
      'TOKEN_EXPIRED': '저장소 토큰이 만료되었습니다. 새로 발급해 다시 검증하세요.',
      GithubArchiveResultCodes.unauthorized:
          '토큰이 거절되었습니다. 만료되었거나 틀린 토큰입니다. 새로 만들어 붙여 넣으세요.',
      GithubArchiveResultCodes.repoNotFound:
          '저장소를 찾지 못했습니다. 이름과 토큰의 저장소 범위를 확인하세요.',
      GithubArchiveResultCodes.repoPublic:
          '공개 저장소에는 기록을 올리지 않습니다. 비공개 저장소를 고르세요.',
      GithubArchiveResultCodes.repoEmpty:
          '저장소가 비어 있습니다. README 파일을 하나 만들어 첫 커밋을 올린 뒤 다시 확인하세요.',
      GithubArchiveResultCodes.noWriteAccess:
          '토큰에 쓰기 권한이 없습니다. Contents 권한을 Read and write로 주세요.',
    },
  ),
  _Spec(
    id: 'o_09',
    title: '알림 채널 · 외부 감시 채널',
    why: '알림을 못 받으면 문제가 생겨도 알 수 없습니다.',
    seconds: 480,
    estimatedText: '약 8분',
    auto: _Place(StepRequirement.required_, 8),
    advisory: _Place(StepRequirement.required_, 8),
    // 🆕 R307(계약 v1.48 01 §56 K452 · 표본 `m8/onboarding_step_detail_notify_send` · `_notify_confirm`) — 두 걸음 · 두 동작:
    //    ① 보내기 = `connectionTest{NOTIFY_CHANNEL}`(시험 체크에 `/fail` → 진행 중) ② 받음 확인 = `notifyTestConfirm{}` → VERIFIED.
    verificationLabel: '시험 알림 받음 확인',
    inProgressLabel: '시험 알림을 보냈습니다. 받았으면 받음 확인을 누르세요.',
    whereText: 'healthchecks.io 프로젝트의 Integrations 화면에 이메일과 텔레그램을 붙여 둡니다.',
    howText: '시험 알림을 한 번 보냅니다. 휴대폰과 메일에서 받은 것을 확인한 뒤 받음 확인을 누릅니다.',
    verify: OnboardingAction(
      id: SettingsActionId.connectionTest,
      args: <String, String>{'target': ConnectionTargetCodes.notifyChannel},
      label: '시험 알림 보내기',
    ),
    inProgressPhase: _Phase(
      whereText: 'healthchecks.io가 보낸 시험 알림(DOWN)을 이메일과 텔레그램에서 찾습니다.',
      howText:
          '받았으면 받음 확인을 누릅니다. 받지 못했으면 연동을 고친 뒤 다시 보냅니다. 확인하면 시험 체크를 정상으로 되돌립니다.',
      verify: OnboardingAction(
        id: SettingsActionId.notifyTestConfirm,
        args: <String, String>{},
        label: '받음 확인',
      ),
      secretSlotId: OnboardingSlotIds.notifyTest,
    ),
    unknownGate: _conn,
    // 🆕 R307 — 시험 체크 = o_10 의 키로 만든다(K458).
    after: ('o_10', 'healthchecks.io 연결'),
    failureTexts: <String, String>{
      NotifyTestResultCodes.channelNone:
          '붙인 알림 채널이 없습니다. Integrations 화면에서 이메일과 텔레그램을 붙인 뒤 다시 보내세요.',
      HealthchecksResultCodes.unauthorized:
          '키가 거절되었습니다. healthchecks.io 연결 단계를 다시 확인하세요.',
    },
  ),
  _Spec(
    id: 'o_10',
    title: 'healthchecks.io 연결',
    why: '폰이 멈추면 외부 감시 서비스가 알려 줍니다.',
    seconds: 300,
    estimatedText: '약 5분',
    auto: _Place(StepRequirement.required_, 9),
    advisory: _Place(StepRequirement.required_, 9),
    // 🆕 R307(계약 v1.48 01 §56 K454 · 표본 `m8/onboarding_step_detail_healthchecks`) — 두 키 → 목록 · 시험 체크 첫 신호 · 잡 체크 만들기 →
    //    통과한 뒤에만 금고 → VERIFIED.
    verificationLabel: '키 확인 · 감시 체크 만들기 · 첫 신호 1회',
    whereText: 'healthchecks.io 프로젝트의 Settings → API Access 화면에서 API key(읽기쓰기)와 Ping key를 만들어 복사합니다. 읽기 전용 키는 넣지 않습니다.',
    howText: '키를 확인하고 운영 방식에 맞는 감시 체크를 만든 뒤 첫 신호를 한 번 보냅니다. 모두 통과해야 키를 저장합니다.',
    // 🆕 R496(미결 746) — 감시 보드에서 연 «키 바꾸기».
    settledHowText:
        '새 키를 확인한 뒤 저장합니다. 같은 프로젝트의 키를 넣으면 감시 체크를 그대로 이어서 씁니다. '
        '다른 프로젝트의 키를 넣으면 거기에 체크를 새로 만듭니다. 이때 예전 프로젝트의 체크는 healthchecks.io에서 '
        '멈추거나 지우세요. 그대로 두면 작업이 멈췄다는 알림이 옵니다.',
    verify: OnboardingAction(
      id: SettingsActionId.connectionTest,
      args: <String, String>{'target': ConnectionTargetCodes.healthchecks},
      label: '연결 확인',
    ),
    secretSlotId: OnboardingSlotIds.healthchecksConnect,
    unknownGate: _conn,
    // 🔴 실패 문장 = 진척 FAILED 로 적는 것(사람이 키 · 프로젝트를 고칠 것)만 — 입력 문제(망 0) · 망 · 서버 = 진척 그대로(결과 글자만).
    failureTexts: <String, String>{
      HealthchecksResultCodes.unauthorized:
          '키가 거절되었습니다. API Access 화면에서 키를 다시 확인하세요.',
      HealthchecksResultCodes.readOnlyKey:
          '읽기 전용 키입니다. 읽기쓰기 API key를 만들어 붙여 넣으세요.',
      HealthchecksResultCodes.checkLimit:
          '체크를 더 만들 수 없습니다. 쓰지 않는 체크를 지운 뒤 다시 확인하세요.',
    },
  ),
  _Spec(
    id: 'o_11',
    title: 'Android 권한 실제 확인',
    why: '상시 알림이 5분 동안 유지되는지, 알람이 제시간에 울리는지 확인합니다.',
    seconds: 420,
    estimatedText: '약 7분',
    auto: _Place(StepRequirement.required_, 10),
    advisory: _Place(
      StepRequirement.recommended,
      10,
      why: '앱이 주문을 내지 않아 위험은 낮지만, 자동 작업이 멈추면 안내도 나오지 않습니다.',
    ),
    // 🆕 R306 — VERIFIED = 같은 프로세스에서 5분 뒤 정확 알람이 울렸고 그때도 상시 알림이 떠 있다.
    verificationLabel: '상시 알림 5분 유지 · 정확한 알람 1회',
    inProgressLabel: '5분 확인 중입니다. 앱을 강제 종료하지 말고 5분 뒤 다시 보세요.',
    whereText: '휴대폰 설정 → 앱 → 이 앱 → 알람 및 리마인더에서 허용을 켭니다.',
    howText: '이 화면을 열면 5분 확인을 시작합니다. 화면을 꺼도 되지만 앱을 강제 종료하지 않습니다.',
    unknownGate: _conn,
    failureTexts: <String, String>{
      SurvivalProbeCodes.exactAlarmDenied:
          '정확 알람이 허용되어 있지 않습니다. 휴대폰 설정에서 켠 뒤 이 화면을 다시 여세요.',
      SurvivalProbeCodes.fgsStopped:
          '상시 알림이 떠 있지 않습니다. 앱을 다시 켠 뒤 이 화면을 다시 여세요.',
      SurvivalProbeCodes.processRestarted:
          '5분 사이에 앱이 멈췄다가 다시 켜졌습니다. 배터리 최적화 예외를 켠 뒤 이 화면을 다시 여세요.',
      SurvivalProbeCodes.unreadable: '휴대폰 상태를 읽지 못했습니다. 이 화면을 다시 여세요.',
    },
  ),
  _Spec(
    id: 'o_12',
    title: 'KIS 잔고 확인용 키',
    why: '증권사 잔고를 확인하는 데만 쓰는 키입니다.',
    seconds: 600,
    estimatedText: '약 10분',
    auto: _Place(
      StepRequirement.optional,
      11,
      outOfScope: '자동 매매에서는 필요하지 않습니다',
    ),
    advisory: _Place(
      StepRequirement.recommended,
      4,
      why: '등록하지 않으면 장부 신뢰 등급이 «직접 보고»에 머무릅니다. 그래도 다음 단계로 넘어갈 수 있습니다.',
    ),
  ),
  _Spec(
    id: 'o_13',
    title: 'Google 캘린더(선택)',
    why: '일정에 기록을 남깁니다.',
    seconds: 300,
    estimatedText: '약 5분',
    auto: _Place(StepRequirement.optional, 12),
    hasDetail: false,
  ),
];

/// 카탈로그의 단계 id(차례 = 자동 매매 표).
List<String> get onboardingStepIds => <String>[
  for (final _Spec s in _catalogue) s.id,
];

/// 고르기 전 빈 문장(표본 `_steps_empty`).
const String kOnboardingStepsEmptyLabel =
    '받은 준비물 목록이 없습니다. 운영 방식을 고른 뒤 다시 여세요.';

/// 목록에 없는 단계(표본 `_step_detail_missing`).
const String kOnboardingStepMissingLabel =
    '이 단계는 지금 목록에 없습니다. 단계 목록에서 다시 고르세요.';

/// 권장 경고(표본).
const String kOnboardingRecommendedWarning = '권장 단계가 남았지만 계속 진행할 수 있습니다';

/// 실패 문장 — 단계 사전에 없는 코드(표본 밖 · 조치 = 다시 확인).
const String kOnboardingFailureFallback = '확인에 실패했습니다. 안내를 따라 다시 확인하세요.';

String _needLabel(StepRequirement r) => switch (r) {
  StepRequirement.required_ => '필수',
  StepRequirement.recommended => '권장',
  StepRequirement.optional => '선택',
};

_Place? _placeOf(_Spec s, OperatingMode mode) => switch (mode) {
  OperatingMode.autoTrade => s.auto,
  OperatingMode.advisory => s.advisory,
};

/// 그 방식의 카탈로그(차례대로).
List<(_Spec, _Place)> _rowsFor(OperatingMode mode) {
  final List<(_Spec, _Place)> out = <(_Spec, _Place)>[
    for (final _Spec s in _catalogue)
      if (_placeOf(s, mode) case final _Place p) (s, p),
  ];
  out.sort(((_Spec, _Place) a, (_Spec, _Place) b) => a.$2.order - b.$2.order);
  return out;
}

OnboardingStep _stepOf(
  _Spec s,
  _Place p,
  int order,
  Map<String, OnboardingStepFact> facts,
  DateTime nowUtc,
) {
  final OnboardingStepFact fact =
      facts[s.id] ?? const OnboardingStepFact.unknown();
  final StepState state = fact.state ?? StepState.notStarted;
  final bool known = fact.state != null;
  final DateTime? until = fact.verifiedUntil;
  String? untilText;
  if (until != null) {
    final bool over =
        state == StepState.expired || !until.toUtc().isAfter(nowUtc.toUtc());
    untilText = '${kstDateText(until)}${over ? '에 만료됨' : '까지'}';
  }
  final String? code = fact.failureReasonCode;
  final bool failed = state == StepState.failed || code != null;
  GateBadge? gate;
  final (String, String)? after = s.after;
  final String? outOfScope = p.outOfScope;
  if (outOfScope != null) {
    gate = GateBadge(
      code: 'TRACK_SCOPE',
      label: outOfScope,
      state: GateState.notApplicable,
    );
  } else if (after != null) {
    final bool open = facts[after.$1]?.state == StepState.verified;
    gate = open
        ? const GateBadge(
            code: 'STEP_OPEN',
            label: '열렸습니다',
            state: GateState.pass,
          )
        : GateBadge(
            code: 'STEP_ORDER',
            label: '앞 단계(${after.$2})가 끝나야 열립니다',
            state: GateState.block,
          );
  }
  final (String, String)? unknownGate = s.unknownGate;
  if (!known &&
      p.need == StepRequirement.required_ &&
      unknownGate != null &&
      (gate == null || gate.state != GateState.block)) {
    gate = GateBadge(
      code: unknownGate.$1,
      label: unknownGate.$2,
      state: GateState.unknown,
    );
  }
  return OnboardingStep(
    stepId: s.id,
    track: OnboardingTrack.fresh,
    order: order,
    title: p.title ?? s.title,
    whyLine: p.why ?? s.why,
    estimated: Duration(seconds: s.seconds),
    estimatedText: s.estimatedText,
    requirement: p.need,
    state: state,
    verificationLabel: switch (state) {
      StepState.notStarted => null,
      StepState.inProgress =>
        s.stageLabels[fact.stage] ?? s.inProgressLabel ?? s.verificationLabel,
      _ => s.verificationLabel,
    },
    verifiedUntil: until,
    failureReasonCode: code,
    requirementLabel: _needLabel(p.need),
    warningLabel:
        p.need == StepRequirement.recommended && state != StepState.verified
        ? kOnboardingRecommendedWarning
        : null,
    verifiedUntilText: untilText,
    failureText: failed
        ? (code == null ? null : s.failureTexts[code]) ??
              kOnboardingFailureFallback
        : null,
    gate: gate,
    detailDeepLink: s.hasDetail ? onboardingStepLink(s.id) : null,
  );
}

/// 단계 상세 화면의 길([stepId] · 🆕 R491 «연결»의 원격 사본 · 기록 저장소 줄도 같은 길).
String onboardingStepLink(String stepId) =>
    AppRoutes.onboardingStep.replaceFirst(':stepId', stepId);

/// 🔴 `O-01` 단계 목록 — [mode] = `onboarding_choice`(null = 고르기 전 → 행 0 + 빈 문장).
OnboardingStepsVm onboardingStepsVmOf({
  required OperatingMode? mode,
  required Map<String, OnboardingStepFact> facts,
  required DateTime nowUtc,
}) {
  if (mode == null) {
    return const OnboardingStepsVm(
      progressText: '0/0 완료',
      rows: <OnboardingStep>[],
      emptyLabel: kOnboardingStepsEmptyLabel,
    );
  }
  final List<(_Spec, _Place)> spec = _rowsFor(mode);
  final List<OnboardingStep> rows = <OnboardingStep>[
    for (int i = 0; i < spec.length; i++)
      _stepOf(spec[i].$1, spec[i].$2, i + 1, facts, nowUtc),
  ];
  final int done = rows
      .where((OnboardingStep r) => r.state == StepState.verified)
      .length;
  final bool requiredDone = rows
      .where((OnboardingStep r) => r.requirement == StepRequirement.required_)
      .every((OnboardingStep r) => r.state == StepState.verified);
  final bool gatesOpen = rows.every(
    (OnboardingStep r) =>
        r.gate == null ||
        r.gate!.state == GateState.pass ||
        r.gate!.state == GateState.notApplicable,
  );
  return OnboardingStepsVm(
    progressText: '$done/${rows.length} 완료',
    rows: rows,
    finishDeepLink: requiredDone && gatesOpen
        ? AppRoutes.onboardingFinish
        : null,
  );
}

/// 🔴 `O-02`·`O-03` 단계 상세 — 목록과 같은 객체 · 목록에 없는 id = 빈 문장만(K18).
///
/// 🆕 R491(미결 743) — [settled] = 처음 설정이 끝난 폰(«연결»에서 엶). o_07: 끝난 단계는 VERIFIED 로 굳어 진행 중에만
/// 서는 로그인 칸이 나올 수 없었다 → 로그인 칸이 먼저 선다. 주소 · 공개 키 칸 = 서버가 그 값을 거절했을 때(FAILED)만.
/// 🆕 R496(미결 746) — o_10 = 칸 · 동작은 같고 안내만 «키 바꾸기»(다른 프로젝트로 옮길 때 할 일).
///
/// 🆕 R505(미결 781) — 처음 설정 중의 o_07: 끝났으면 끝났다는 글만(칸 이름 = 로그인 칸 그대로 · 조립 앱이 그 자리에 «다시 넣기»만
/// 둔다) · [reconnect] = 사람이 «주소와 키 다시 넣기»를 눌렀다 → 진행 중 · 끝남이어도 첫 지점(주소 · 공개 키)의 상세.
OnboardingStepDetailVm onboardingStepDetailVmOf({
  required String stepId,
  required OperatingMode? mode,
  required Map<String, OnboardingStepFact> facts,
  required DateTime nowUtc,
  bool settled = false,
  bool reconnect = false,
}) {
  final OnboardingStepsVm list = onboardingStepsVmOf(
    mode: mode,
    facts: facts,
    nowUtc: nowUtc,
  );
  OnboardingStep? step;
  for (final OnboardingStep r in list.rows) {
    if (r.stepId == stepId) step = r;
  }
  if (step == null || step.detailDeepLink == null) {
    return const OnboardingStepDetailVm(
      missingLabel: kOnboardingStepMissingLabel,
    );
  }
  final _Spec s = _catalogue.singleWhere((_Spec x) => x.id == stepId);
  final bool blocked = step.gate?.state == GateState.block;
  // 🆕 R491 — 끝난 뒤에 다시 하는 단계(글이 따로 있는 단계만).
  final bool again = settled && s.settledHowText != null;
  // 🆕 R505 — 처음 설정 중에 첫 지점으로 되돌아갈 수 있는 단계 = 끝난 글이 따로 있는 단계(o_07).
  final bool first = !again && s.doneText != null;
  final bool back = first && reconnect;
  if (first && !back && step.state == StepState.verified) {
    return OnboardingStepDetailVm(
      step: step,
      howText: s.doneText,
      secretSlotId: s.inProgressPhase?.secretSlotId,
    );
  }
  // 🆕 R216 — 진행 중이면 그 단계의 진행 중 상세(K241 · 사실 = 상태 하나).
  final bool inPhase = again
      ? step.state != StepState.failed
      : !back && step.state == StepState.inProgress;
  final _Phase? phase = inPhase ? s.inProgressPhase : null;
  final String? settledHow = again
      ? (phase == null ? s.settledHowText : phase.settledHowText)
      : null;
  return OnboardingStepDetailVm(
    step: step,
    whereText: phase?.whereText ?? s.whereText,
    howText:
        (s.failureInDetail ? step.failureText : null) ??
        settledHow ??
        phase?.howText ??
        s.howText,
    verify: blocked ? null : (phase?.verify ?? s.verify),
    secretSlotId: blocked ? null : (phase?.secretSlotId ?? s.secretSlotId),
  );
}

/// 🆕 R248 — Supabase 로그인 한 지점(o_07 ② 연결 · ③ 로그인)의 칸 이름 · 안내 · 동작(카탈로그 한 원천).
class SupabaseSignInStage {
  /// 만든다.
  const SupabaseSignInStage({
    required this.slotId,
    required this.whereText,
    required this.howText,
    required this.submit,
  });

  /// 칸 이름(`SECRET_SUPABASE_CONNECT` · `SECRET_SUPABASE_LOGIN`).
  final String slotId;

  /// «어디서 받나».
  final String whereText;

  /// «어떻게 확인하나».
  final String howText;

  /// 제출 동작(`connectionTest{SUPABASE}` · `supabaseSignIn{}` — 글자 그대로).
  final OnboardingAction submit;
}

/// 🆕 R248 — R-01 로그인 자리(조립 앱 `RECOVERY_LOGIN` 칸)가 그릴 지점 — 연결 전 = o_07 ②(주소 · 공개 키) ·
/// 연결 뒤 = ③(이메일 · 비밀번호) · 🔴 o_07 상세와 같은 글자 · 동작(새 폰은 금고가 비어 있다 → 연결 먼저).
SupabaseSignInStage supabaseSignInStageOf({required bool connected}) {
  final _Spec s = _catalogue.singleWhere((_Spec x) => x.id == 'o_07');
  final _Phase? p = connected ? s.inProgressPhase : null;
  return SupabaseSignInStage(
    slotId: p?.secretSlotId ?? s.secretSlotId!,
    whereText: p?.whereText ?? s.whereText!,
    howText: p?.howText ?? s.howText!,
    submit: p?.verify ?? s.verify!,
  );
}
