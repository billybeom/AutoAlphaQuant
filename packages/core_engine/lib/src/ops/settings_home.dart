// E11p3d-5e — M9 `S01` 설정 홈(더보기) VM 짓기(설계 13 §8 R134 · 앱 05 S01 · 01 §27).
//
// 🔴 글자 = 엔진(표본 `m9/settings_home*` 꼴) — 화면은 세지도 · 묶지도 · 고르지도 않는다(05 S01 그림 4).
// 🔴 카드 = 원천 있는 상태 한 줄이 있거나 조립 앱에 본문이 등록된 화면만 — 둘 다 없으면 싣지 않는다(지어내지 않는다) ·
//    빈 묶음 = 뺀다(계약 «빈 묶음 = 엔진이 뺀다»).
// 🔴 링크 = 본문이 등록된 화면만([SettingsHomeFacts.hasBody]) — 없는 화면으로 보내지 않는다(05 S01 «route null = 탭 부재»).
// 🔵 상태 칩 = 실행 모드 × 운영 방식(표본 `operations_sim_*` 글자) · 🆕 R468(미결 672 ⓐ) 실전은 계산 자가 검사의 마지막 결과를 S10 과
//    같은 판정으로 붙인다(`goldenChipTailOf` · 못 읽음 = 판정 보류 WATCH — «통과»로 지어내지 않는다) · 모의는 판정 칸 없이 INFO(표본
//    그대로) · 승격 줄 = 🆕 R252 실전 관찰 판정(관찰 중일 때만 · `S05` 와 같은 값 — 조립 앱이 넘긴다).
// 🔵 운영 묶음 머리 = «운영»(생체 가드 M5 전 — «들어갈 때 생체 인증»을 약속하지 않는다).
// 🔴 🆕 R295(미결 283) — «규칙» 묶음 끝 «규칙 변경 게이트» 카드 = `M5-9`(SAF-405 첫 승인 요청 · 승인)로 가는 앱의 하나뿐인 길 —
//    본문이 등록되면 늘 선다(게이트를 읽지 못해도 길은 남는다) · 상태 줄 · 색 = 게이트 머리 그대로(`ruleChangeGateVmOf` 하나가 짓는다).
// 🔴 🆕 R301(미결 290) — 문서 · 점검으로 가는 길 셋: «일반» 묶음(자물쇠 없음) «런북 목록»(`D-02` — 긴급 카드 `D-03` 도 이 목록의 행) ·
//    «핸드북»(`B-01`) · «운영» 묶음 끝 «기기 점검»(`H-03`) — 본문이 등록되면 늘 서는 줄(상태 줄 없음 · INFO).
//    키 목록을 읽지 못해도([SettingsHomeFacts.credentials] null) 키 카드 한 줄만 WATCH — 홈 전체(= 장애 때 런북으로 가는 길)를 막지 않는다.
// 🔵 12월 연간 리뷰 카드 = 🆕 E11p4l(R168) 신뢰 시각 12월 · S12 본문 등록 때만(`annualReviewHomeLinkOf` · 시각 모름 = 부재).

import 'package:domain_contracts/domain_contracts.dart'
    show
        AppRoutes,
        AsOf,
        AsOfSource,
        ContributionSetting,
        CredentialCardVm,
        CredentialListVm,
        EngineStatusChip,
        OperatingMode,
        RuleChangeGateVm,
        RunMode,
        RunModeText,
        SettingTier,
        SettingsCard,
        SettingsGroup,
        SettingsHomeVm,
        TradeDate,
        UiLevel;

import '../golden/golden_record.dart' show GoldenCardFacts, goldenChipTailOf;
import 'annual_review_index.dart' show annualReviewHomeLinkOf;
import 'ledger_event.dart' show LedgerEventTexts;
import 'ledger_views.dart' show kstDateText;

/// 설정 홈 신선도(표본 `stale_after_seconds` 93600 = 26시간).
const Duration kSettingsHomeStaleAfter = Duration(hours: 26);

/// 설정 카드 코드(표본 사전과 같은 글자 · 🔴 화면 미참조).
abstract final class SettingsCardCodes {
  /// 일반(알림 · 방해금지 · 화면).
  static const String general = 'SET_GENERAL';

  /// 증권사 키.
  static const String credentials = 'SET_CREDENTIALS';

  /// 계좌 · 매핑.
  static const String accounts = 'SET_ACCOUNTS';

  /// 운용 관리.
  static const String operations = 'SET_OPERATIONS';

  /// 월 납입.
  static const String contribution = 'SET_CONTRIBUTION';

  /// 기기 · 접근.
  static const String devices = 'SET_DEVICES';

  /// 연결.
  static const String connections = 'SET_CONNECTIONS';

  /// 구글 캘린더.
  static const String calendar = 'SET_CALENDAR';

  /// 백업 · 복원.
  static const String backup = 'SET_BACKUP';

  /// 진단(골든벡터 · 무결성).
  static const String diagnostics = 'SET_DIAGNOSTICS';

  /// 전략 · 배분.
  static const String allocation = 'SET_ALLOCATION';

  /// 🆕 R393(미결 495) — 입출금 · 분배금 기록(`L-4`).
  static const String ledgerEvent = 'SET_LEDGER_EVENT';

  /// 🆕 R301(미결 290) — 런북 목록(`D-02`).
  static const String runbooks = 'SET_RUNBOOKS';

  /// 🆕 R301 — 핸드북 목차(`B-01`).
  static const String handbook = 'SET_HANDBOOK';

  /// 🆕 R301 — 기기 점검(`H-03`).
  static const String deviceRisk = 'SET_DEVICE_RISK';

  /// 🆕 R295(미결 283) — 규칙 변경 게이트(`M5-9`).
  static const String ruleChange = 'SET_RULE_CHANGE';
}

/// 전략 · 배분 카드 글자(정본 = P0S · SPEC v2.31).
const String kSettingsAllocationLabel = 'balanced(P0S)';

/// 운영 설정을 못 읽었을 때의 전략 · 배분 카드 글자.
const String kSettingsAllocationMissingLabel = '운영 설정을 읽지 못했습니다';

/// 🆕 R301 — 키 목록을 읽지 못했을 때의 키 카드 글자(«미등록»으로 지어내지 않는다 · K206).
const String kSettingsCredentialsMissingLabel = '증권사 키 상태를 읽지 못했습니다';

/// 🆕 R301 — 런북 목록 카드 이름(런북 상세 «런북 목록에서 다시 고르십시오»가 부르는 이름 그대로).
const String kSettingsRunbooksTitle = '대응 절차 목록';

/// 🆕 R301 — 핸드북 카드 이름(웹 사이드바와 같은 이름).
const String kSettingsHandbookTitle = '핸드북';

/// 🆕 R301 — 기기 점검 카드 이름(`H-03` «기기 점검 기준 …»과 같은 이름).
const String kSettingsDeviceRiskTitle = '기기 점검';

/// 🆕 R295 — 규칙 변경 게이트 카드 이름(위저드 · 커밋 거부 글자가 부르는 이름 그대로).
const String kSettingsRuleChangeTitle = '규칙 변경 화면';

/// 🆕 R295 — 규칙 변경 게이트를 읽지 못했을 때의 카드 글자.
const String kSettingsRuleChangeMissingLabel = '규칙 변경 상태를 읽지 못했습니다';

/// 설정 홈 사실.
class SettingsHomeFacts {
  /// 사실을 만든다.
  const SettingsHomeFacts({
    required this.runMode,
    required this.operatingMode,
    required this.credentials,
    required this.opsConfigReady,
    required this.hasBody,
    this.contribution,
    this.trustedNowUtc,
    this.promotionLabel,
    this.observing,
    this.ruleChange,
    this.golden = const GoldenCardFacts.pending(),
    this.ordersStopped = false,
  });

  /// 🆕 R468 — 계산 자가 검사 사실(S10 과 같은 것 · 없음 · 못 읽음 = 판정 보류).
  final GoldenCardFacts golden;

  /// 🆕 R468 — 모든 주문이 막혀 있나(`allOrdersStoppedOf` · 칩 색에만 쓴다).
  final bool ordersStopped;

  /// 🆕 R295(미결 283) — 규칙 변경 게이트(`M5-9` 와 같은 VM · 읽지 못함 = null).
  final RuleChangeGateVm? ruleChange;

  /// 🆕 E11q-s05(R252) — 실전 관찰 칩 문구(관찰 중일 때만 · `S05` 와 같은 값 · 없으면 null).
  final String? promotionLabel;

  /// 🆕 R423(미결 552) — 실전 관찰 중인가(실전 장부의 모드 행 · 모의 · 못 읽음 = null).
  final bool? observing;

  /// 🆕 R168 — 신뢰 시각(12월 연간 리뷰 카드 · 모르면 null = 카드 부재).
  final DateTime? trustedNowUtc;

  /// 지금 실행 모드.
  final RunMode runMode;

  /// 지금 운영 방식.
  final OperatingMode operatingMode;

  /// 키 목록(S02 와 같은 VM — 카드 한 줄은 이것을 줄인다 · 🆕 R301 읽지 못함 = null → 키 카드 WATCH 한 줄).
  final CredentialListVm? credentials;

  /// 월 납입 운영값(없으면 카드 상태 줄 없음).
  final ContributionSetting? contribution;

  /// 운영 설정(P0S)을 읽었나.
  final bool opsConfigReady;

  /// 조립 앱에 이 라우트의 본문이 있나.
  final bool Function(String route) hasBody;
}

String _two(int n) => n.toString().padLeft(2, '0');

/// 🆕 v1.51(01 §59 · K486) 이름 = 계약 `RunModeText`(두 벌 → 한 벌 · 뷰어 «운영 폰 실행 모드» 줄과 같은 글자).
String _runLabel(RunMode m) => RunModeText.nameOf(m);

/// 🆕 R423(미결 552) 실전 관찰 중에는 주문을 내지 않는다 → «관찰 중»(S05 모드 칸 · 표본 `operations_live_observe` 와 같은 글자) ·
/// «자동 주문 중» = 관찰이 아닌 것을 알 때만 · 모름([observing] null) = 운영 방식 이름만.
String _operatingLabel(RunMode r, OperatingMode m, bool? observing) {
  if (r == RunMode.live && (observing ?? false)) return '관찰 중';
  return switch (m) {
    OperatingMode.autoTrade =>
      r == RunMode.live && observing == false ? '자동 주문 중' : '자동 매매',
    OperatingMode.advisory => '투자 안내',
  };
}

/// 상태 칩 — 실행 모드 × 운영 방식 · 🆕 E11q-s05(R252) [promotionLabel] = 실전 관찰 판정의 칩 문구(관찰 중일 때만 ·
/// `S01` · `S05` 가 같은 값을 넘긴다 — v1.18 K-o 생산 하나) · 🆕 R423 [observing] = 실전 관찰 중인가(모름 = null).
///
/// 🆕 R468(미결 672 ⓐ) — 실전 꼬리 · 색 = 계산 자가 검사 결과([golden]) · 🔴 관찰 중 · 관찰인지 모름 · 모든 주문이 막힘([ordersStopped])
/// 이면 검사를 통과했어도 초록이 아니다(WATCH — 표본 «실전 · 관찰 중 · 계산 자가 검사 통과»와 같은 색). 검사가 더 무거우면 그 색.
EngineStatusChip settingsStatusChipOf(
  RunMode run,
  OperatingMode op, {
  bool? observing,
  String? promotionLabel,
  GoldenCardFacts golden = const GoldenCardFacts.pending(),
  bool ordersStopped = false,
}) {
  final String head =
      '${_runLabel(run)} · ${_operatingLabel(run, op, observing)}';
  if (run != RunMode.live) {
    return EngineStatusChip(label: head, level: UiLevel.info);
  }
  final ({String label, UiLevel level}) tail = goldenChipTailOf(golden);
  final bool notTrading =
      ordersStopped || (observing ?? op == OperatingMode.autoTrade);
  return EngineStatusChip(
    label: '$head · ${tail.label}',
    level: notTrading && _rank(tail.level) < _rank(UiLevel.watch)
        ? UiLevel.watch
        : tail.level,
    promotionLabel: promotionLabel,
  );
}

/// 운용 관리 카드 한 줄(모의/실전 · 운영 방식 · 🆕 R423 실전 관찰).
String settingsOperationsLabelOf(
  RunMode run,
  OperatingMode op, {
  bool? observing,
}) =>
    '${run == RunMode.live ? '실전' : '모의'} · ${_operatingLabel(run, op, observing)}';

int _rank(UiLevel l) => switch (l) {
  UiLevel.info => 0,
  UiLevel.ok => 1,
  UiLevel.watch => 2,
  UiLevel.act => 3,
  UiLevel.blocked => 4,
};

bool _needsAttention(CredentialCardVm c) =>
    c.level == UiLevel.act || c.level == UiLevel.blocked;

/// 증권사 키 카드 — 한 벌이면 «종류 상태» · 여러 벌이면 확인 필요 수 · 색 = 가장 나쁜 카드 · 배지 = 확인 필요 수 ·
/// 🆕 R301 읽지 못함([list] null) = WATCH 한 줄(«미등록»으로 지어내지 않는다 · 배지 0 · 길은 남는다).
SettingsCard? settingsCredentialsCardOf(
  CredentialListVm? list, {
  required String? route,
}) {
  if (list == null) {
    return SettingsCard(
      code: SettingsCardCodes.credentials,
      title: '증권사 키',
      level: UiLevel.watch,
      statusLabel: kSettingsCredentialsMissingLabel,
      route: route,
    );
  }
  final List<CredentialCardVm> cards = list.cards;
  if (cards.isEmpty && route == null) return null;
  final int attention = cards.where(_needsAttention).length;
  // 🆕 R196 — 확인 필요 0 이어도 미등록(SIM 실전 · ISA = INFO)이 있으면 «모두 확인됨»이라 하지 않는다.
  final int unregistered = cards
      .where((CredentialCardVm c) => c.healthCode == 'NOT_REGISTERED')
      .length;
  UiLevel level = UiLevel.info;
  for (final CredentialCardVm c in cards) {
    if (_rank(c.level) > _rank(level)) level = c.level;
  }
  final String? status = cards.isEmpty
      ? null
      : cards.length == 1
      ? '${cards.single.kindLabel} ${cards.single.healthLabel}'
      : attention == 0 && unregistered > 0
      ? '${cards.length}벌 중 $unregistered벌 미등록'
      : attention == 0
      ? '${cards.length}벌 모두 확인됨'
      : '${cards.length}벌 중 $attention벌 확인 필요';
  return SettingsCard(
    code: SettingsCardCodes.credentials,
    title: '증권사 키',
    level: level,
    statusLabel: status,
    attentionText: attention == 0 ? null : '$attention',
    route: route,
  );
}

/// 🆕 R295(미결 283) — 규칙 변경 게이트 카드: 상태 줄 · 색 = 게이트 머리 그대로 · 배지 = 사람이 할 일(요청 · 승인 차례 = act)이 있을 때만 ·
/// 본문 없음 = 부재 · 읽지 못함([gate] null) = WATCH 한 줄(길은 남는다).
SettingsCard? settingsRuleChangeCardOf(
  RuleChangeGateVm? gate, {
  required String? route,
}) => route == null
    ? null
    : SettingsCard(
        code: SettingsCardCodes.ruleChange,
        title: kSettingsRuleChangeTitle,
        level: gate?.level ?? UiLevel.watch,
        statusLabel: gate?.headline ?? kSettingsRuleChangeMissingLabel,
        attentionText: gate?.level == UiLevel.act ? '1' : null,
        route: route,
      );

/// 🔴 `S01` 설정 홈.
SettingsHomeVm settingsHomeVmOf(
  SettingsHomeFacts f, {
  required DateTime nowUtc,
}) {
  String? link(String route) => f.hasBody(route) ? route : null;

  // 원천 없는 화면 — 본문이 있을 때만 카드(상태 줄 없음 · INFO).
  SettingsCard? bare(String code, String title, String route) {
    final String? r = link(route);
    return r == null
        ? null
        : SettingsCard(code: code, title: title, level: UiLevel.info, route: r);
  }

  final ContributionSetting? contribution = f.contribution;
  final List<SettingsGroup> groups = <SettingsGroup>[
    for (final (SettingTier tier, String label, List<SettingsCard?> cards)
        in <(SettingTier, String, List<SettingsCard?>)>[
          (
            SettingTier.general,
            '일반',
            <SettingsCard?>[
              bare(
                SettingsCardCodes.general,
                '알림·방해금지·화면',
                AppRoutes.settingsGeneral,
              ),
              bare(
                SettingsCardCodes.runbooks,
                kSettingsRunbooksTitle,
                AppRoutes.opsRunbooks,
              ),
              bare(
                SettingsCardCodes.handbook,
                kSettingsHandbookTitle,
                AppRoutes.handbookIndex,
              ),
            ],
          ),
          (
            SettingTier.operational,
            '운영',
            <SettingsCard?>[
              settingsCredentialsCardOf(
                f.credentials,
                route: link(AppRoutes.settingsCredentials),
              ),
              bare(
                SettingsCardCodes.accounts,
                '계좌·매핑',
                AppRoutes.settingsAccounts,
              ),
              SettingsCard(
                code: SettingsCardCodes.operations,
                title: '운용 관리',
                level: UiLevel.info,
                statusLabel: settingsOperationsLabelOf(
                  f.runMode,
                  f.operatingMode,
                  observing: f.observing,
                ),
                route: link(AppRoutes.settingsOperations),
              ),
              if (contribution != null)
                SettingsCard(
                  code: SettingsCardCodes.contribution,
                  title: '월 납입',
                  level: UiLevel.info,
                  statusLabel: '월 ${contribution.amountText}',
                  route: link(AppRoutes.settingsContribution),
                )
              else
                bare(
                  SettingsCardCodes.contribution,
                  '월 납입',
                  AppRoutes.settingsContribution,
                ),
              // 🆕 R393(미결 495) — 출금 · 분배금 · 원천징수를 원장에 적는 자리(운영 폰만 본문이 있다).
              bare(
                SettingsCardCodes.ledgerEvent,
                LedgerEventTexts.title,
                AppRoutes.ledgerEvent,
              ),
              bare(
                SettingsCardCodes.devices,
                '기기·접근',
                AppRoutes.settingsDevices,
              ),
              bare(
                SettingsCardCodes.connections,
                '연결',
                AppRoutes.settingsConnections,
              ),
              bare(
                SettingsCardCodes.calendar,
                '구글 캘린더',
                AppRoutes.settingsCalendar,
              ),
              bare(SettingsCardCodes.backup, '백업·복원', AppRoutes.settingsBackup),
              bare(
                SettingsCardCodes.diagnostics,
                '진단',
                AppRoutes.settingsDiagnostics,
              ),
              bare(
                SettingsCardCodes.deviceRisk,
                kSettingsDeviceRiskTitle,
                AppRoutes.opsDeviceRisk,
              ),
            ],
          ),
          (
            SettingTier.rule,
            '규칙 · 12월에만 변경',
            <SettingsCard?>[
              SettingsCard(
                code: SettingsCardCodes.allocation,
                title: '전략·배분',
                level: f.opsConfigReady ? UiLevel.ok : UiLevel.watch,
                statusLabel: f.opsConfigReady
                    ? kSettingsAllocationLabel
                    : kSettingsAllocationMissingLabel,
                route: link(AppRoutes.settingsAllocation),
              ),
              settingsRuleChangeCardOf(
                f.ruleChange,
                route: link(AppRoutes.m5RuleChangeGate),
              ),
            ],
          ),
        ])
      if (cards.whereType<SettingsCard>().isNotEmpty)
        SettingsGroup(
          tier: tier,
          label: label,
          cards: cards.whereType<SettingsCard>().toList(),
        ),
  ];
  final DateTime k = nowUtc.toUtc().add(const Duration(hours: 9));
  return SettingsHomeVm(
    statusChip: settingsStatusChipOf(
      f.runMode,
      f.operatingMode,
      observing: f.observing,
      promotionLabel: f.promotionLabel,
      golden: f.golden,
      ordersStopped: f.ordersStopped,
    ),
    annualReviewLink: annualReviewHomeLinkOf(
      trustedNowUtc: f.trustedNowUtc,
      hasBody: f.hasBody,
    ),
    groups: groups,
    asOf: AsOf(
      observedAt: nowUtc.toUtc(),
      tradeDate: TradeDate(kstDateText(nowUtc)),
      source: AsOfSource.localSqlite,
      staleAfter: kSettingsHomeStaleAfter,
      label: '설정 기준 ${kstDateText(nowUtc)} ${_two(k.hour)}:${_two(k.minute)}',
    ),
  );
}
