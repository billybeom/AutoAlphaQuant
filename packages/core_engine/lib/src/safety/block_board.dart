// 🆕 E11q-b3 — M5-5 차단 보드 VM(설계 13 §8 R185 · 01 §34 K154 · K155 · 미결 188 M5-5 읽기 몫 · 203 · 표본 `m5/block_board_*`).
//
// 🔴 원천 = 홈과 같은 `SafetyState` 한 장(브레이커 · 플래그 · 킬스위치 · 게이지 · 재개 자격 · 기준) — 보드가 따로 읽지 않는다
//    (홈 블록 1 · 3 이 보드로 오므로 둘이 어긋나면 안 된다).
// 🔴 행 = 켜진 킬스위치 먼저 + 표식 아닌 플래그(홈 블록 3 과 같은 거름 · 엔진 차례 그대로) · 행 레벨 = 주문 판정 묶음
//    (`BlockBundles` — 전 주문 = BLOCKED · 신규 매수 · 진입 안내 = ACT · 정정 뮤텍스 = WATCH).
// 🔴 링크 = 엔진 목적지 중 조립 앱에 본문이 있는 것만(`hasBody` — 없는 화면으로 보내지 않는다) · 대사 불일치 = 이 보드 자신 → 행 링크 0
//    · 킬스위치 진입 = 늘(끄는 길은 언제나).
// 🔴 해제 버튼 0 · 카운트다운 0(게이지 = `releaseProgress` 글자 그대로) — 🆕 E11q-c4(R189 · 01 §35 K181) 하나 예외: RECON_MISMATCH 행만
//    해제 폼(`reconClear` = `reconClearFormOf` · 원인 코드 선택지 = 엔진) · 쓰기 창구 ∧ 잠김 아님(`reconClearable`)일 때만 · 그 밖 행 = null.
// 🔵 엔진 글자(미결 203) = 계약 표본이 제안한 문장(«(합성)» 표지 뗌 · 발주자 위임 — 권고대로) · 브레이커 머리 = 사다리 조치 글자.

import 'package:domain_contracts/domain_contracts.dart' as c show BreakerLevel;
import 'package:domain_contracts/domain_contracts.dart'
    show
        AppRoutes,
        BlockBoardRow,
        BlockBoardVm,
        BlockFlag,
        BreakerLadderRow,
        BreakerLadderVm,
        ClearRoute,
        FlagIds,
        LinkAction,
        SafetyState,
        UiLevel;

import '../orders/block_bundles.dart' show BlockBundles;
import '../risk/breaker.dart';
import 'breaker_ladder.dart' show BreakerLadderStep, breakerLadderOf;
import 'recon_clear.dart' show reconClearFormOf;

/// M5-5 글자(표본 제안 문장 · 엔진 사전 밖 몫).
abstract final class BlockBoardTexts {
  /// 킬스위치 행 id(계약 `BlockBoardRow.rowId` ∈ `FlagIds.values` ∪ {이것}).
  static const String killSwitchRowId = 'KILL_SWITCH';

  /// 막힌 것 0 · 정상.
  static const String clearHeadline = '막힌 것 없이 규칙대로 작동 중입니다';

  /// 빈 문장(행 0 ∧ 브레이커 정상).
  static const String empty = '지금 막힌 것이 없습니다';

  /// 킬스위치 진입(늘).
  static const String killSwitchLink = '킬스위치';

  /// 킬스위치 행 링크.
  static const String killSwitchRowLink = '킬스위치 보기';

  /// 킬스위치 행 해제 성격.
  static const String killSwitchClearKind = '재개 절차를 거쳐야만 풀립니다';

  /// STOPPED 재개 결정.
  static const String stoppedDecision = '재개 결정하기';

  /// 머리 짧은 이름(킬스위치).
  static const String killSwitchShort = '킬스위치';

  /// «막힌 것 N — 이름 · 이름» · 브레이커가 정상이 아니면 « · 서킷브레이커 {단} 단계».
  static String rowsHeadline(List<String> names, String? breakerLabel) =>
      '막힌 것 ${names.length}: '
      '${names.join(' · ')}${breakerLabel == null ? '' : ' · 서킷브레이커 $breakerLabel 단계'}';

  /// 행 0 ∧ 브레이커 정상 아님 — «서킷브레이커 {단} 단계 — {사다리 조치}».
  static String breakerHeadline(String label, String action) =>
      '서킷브레이커 $label 단계: $action';

  /// «MM-DD HH:mm부터»(한국).
  static String setAt(DateTime utc) {
    final DateTime k = utc.toUtc().add(const Duration(hours: 9));
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(k.month)}-${two(k.day)} ${two(k.hour)}:${two(k.minute)}부터';
  }

  /// 플래그 행의 해제 성격 — 재개 미완만 따로 말한다(안전 정지는 사람이 확인해야 풀려 «자동»이 거짓이 된다 · 01 §73 K568).
  static String flagClearKind(BlockFlag f) =>
      f.flagId == FlagIds.resumeIncomplete
      ? resumeClearKind
      : clearKind(f.clearRoute);

  /// 재개 미완의 해제 성격.
  static const String resumeClearKind = '재개 점검에서 풀립니다';

  /// 해제 성격(`ClearRoute` 짝 글자).
  static String clearKind(ClearRoute r) => switch (r) {
    ClearRoute.automatic => '자동으로 풀립니다',
    ClearRoute.causeCodeRequired => '원인을 골라야 풀립니다',
    ClearRoute.noManualPath => '직접 풀 수 없습니다',
    ClearRoute.wizardOnly => '복구 절차에서만 풀립니다',
  };

  /// 머리 짧은 이름(플래그 — 표본 «재개 점검 · 일지» 꼴).
  static const Map<String, String> flagShort = <String, String>{
    FlagIds.ledgerIntegrity: '장부 이상',
    FlagIds.reconMismatch: '잔고 불일치',
    FlagIds.resumeIncomplete: '재개 점검',
    FlagIds.ledgerFix: '정정',
    FlagIds.adviceLedgerUnverified: '잔고 점검',
    FlagIds.selfAuditOverdue: '잔고 점검 기한',
    FlagIds.journalMissing: '일지',
    FlagIds.tierBUnjudged: 'TIER B 판정',
  };

  /// 행 링크 글자(목적지 → 글자).
  static const Map<String, String> linkLabel = <String, String>{
    AppRoutes.x2ResumeGate: '재개 화면 보기',
    AppRoutes.journalDraft: '일지 쓰기',
    AppRoutes.x5RepairWizard: '복구 절차 열기',
    AppRoutes.m5SelfAuditResolve: '잔고 점검 해결 열기',
  };
}

/// 🆕 R484(미결 693 ⓑ) — 안전 상태(`SafetyState`) **밖에서** 모든 주문을 막는 까닭 — 사람이 풀 때까지 이어지는 것만.
///
/// 🔴 말일 뿐이다 — 막는 정본 = 기동 판정 · 리스 · 명령 소비(여기서 막지 않는다). 어느 것인지는 조립 앱이 그 판정의 결과로 고른다.
/// 🔴 기다리면 풀리는 일(망 끊김 · 서버 오류 · 그 회차만의 명령 확인 실패)은 여기 없다 — 넣으면 거짓 경보가 된다.
enum OrderStop {
  /// 기동 거부 — 잡이 하나도 돌지 않는다(까닭 코드 = 운용 관리의 엔진 줄).
  startupRejected(
    '시작 전 점검을 통과하지 못해 주문을 내지 않습니다. 운용 관리에서 까닭을 확인하세요.',
    AppRoutes.settingsOperations,
  ),

  /// 기동 거부 가운데 기기 이전으로 운영을 내려놓은 옛 폰(`X1_DEMOTED` — 고장이 아니다).
  deviceRetired(
    '운영을 새 폰으로 넘겨 이 폰은 주문을 내지 않습니다. 남은 단계는 기기 이전에서 확인하세요.',
    AppRoutes.x1Migration,
  ),

  /// 서버가 이 폰의 운영 권한(리스)을 거부했거나 이 원장이 봉인됐다(알림 `OPERATOR_LEASE_REFUSED` 와 같은 일 · 같은 화면).
  leaseRefused(
    '이 폰에 운영 권한이 없어 주문을 내지 않습니다. 기기·접근에서 상태를 확인하세요.',
    AppRoutes.settingsDevices,
  ),

  /// 이 폰의 기기 번호를 읽지 못했다 — 운영 권한을 물을 수도 없어 모든 회차가 «모름»으로 막힌다(앱이 새로 뜰 때만 다시 읽는다).
  deviceUnreadable(
    '이 폰의 기기 번호를 읽지 못해 주문을 내지 않습니다. 폰을 껐다가 다시 켜세요.',
    AppRoutes.settingsDevices,
  ),

  /// 연결 설정 · 로그인이 풀려 확인을 못 한다(알림 `VIEWER_COMMAND_PULL_BLOCKED` 와 같은 일 · 같은 화면).
  connectionBroken(
    '서버 연결이나 로그인이 풀려 주문을 내지 않습니다. 연결 관리에서 확인하세요.',
    AppRoutes.settingsConnections,
  );

  const OrderStop(this.text, this.link);

  /// 한 줄(까닭 + 어디서 볼지).
  final String text;

  /// 할 일이 있는 화면.
  final String link;
}

/// 전 주문 차단 표시의 짧은 이름들(엔진 차례).
List<String> _allOrderFlagNames(SafetyState s) => <String>[
  for (final BlockFlag f in s.activeFlags)
    if (BlockBundles.allOrders.contains(f.flagId))
      BlockBoardTexts.flagShort[f.flagId] ?? f.label,
];

/// 🆕 R468(미결 693 ⓐ) — 모든 주문이 막힌 까닭 한 줄(홈 큰 카드의 큰 글자) — 없으면 null.
///
/// 🔴 킬스위치는 보지 않는다 — 그 글자는 `ui_safety` 몫이고 언제나 먼저다(조립 앱이 차례를 정한다).
/// 🔴 낙폭 «정지»면 null — 카드가 이미 그 단계를 큰 글자로 말하므로 더 무거운 말을 이것이 밀어내지 않는다.
/// 🔵 차례 = 전 주문 차단 표시([BlockBundles.allOrders] · 카드를 누르면 열리는 이 보드의 머리와 같은 말) → hold 짝 문장(첫째) →
///    🆕 R484 안전 상태 밖의 까닭([stop]).
String? allOrdersStoppedLineOf(SafetyState s, {OrderStop? stop}) {
  if (s.breakerLevel == c.BreakerLevel.stopped) return null;
  final List<String> names = _allOrderFlagNames(s);
  if (names.isNotEmpty) return BlockBoardTexts.rowsHeadline(names, null);
  return s.holdLabels.firstOrNull ?? stop?.text;
}

/// 🆕 R484 — 큰 카드가 말하는 까닭이 [stop] 일 때만 그 화면(그 밖 = null — 카드는 지금처럼 차단 현황을 연다).
String? orderStopLinkOf(SafetyState s, {OrderStop? stop}) =>
    stop != null &&
        !s.killSwitch.active &&
        allOrdersStoppedLineOf(s, stop: stop) == stop.text
    ? stop.link
    : null;

/// 🆕 R468 — 지금 모든 주문이 막혀 있나(킬스위치 · 낙폭 정지 · [allOrdersStoppedLineOf]) — 🔴 화면 색에만 쓴다(주문을 막는 판정은
/// 엔진의 게이트가 따로 한다).
bool allOrdersStoppedOf(SafetyState s, {OrderStop? stop}) =>
    s.killSwitch.active ||
    s.breakerLevel == c.BreakerLevel.stopped ||
    allOrdersStoppedLineOf(s, stop: stop) != null;

/// 엔진 목적지(구체 링크) → 계약 라우트 패턴(`:이름` 칸 = 빈 아닌 한 마디) · 없으면 null.
String? routePatternOf(String link) {
  final List<String> want = link.split('/');
  for (final String p in AppRoutes.all) {
    final List<String> seg = p.split('/');
    if (seg.length != want.length) continue;
    bool ok = true;
    for (int i = 0; i < seg.length && ok; i++) {
      ok = seg[i].startsWith(':') ? want[i].isNotEmpty : seg[i] == want[i];
    }
    if (ok) return p;
  }
  return null;
}

/// 행 레벨(주문 판정 묶음).
UiLevel _flagLevel(String flagId) {
  if (BlockBundles.allOrders.contains(flagId)) return UiLevel.blocked;
  if (BlockBundles.newBuys.contains(flagId) ||
      BlockBundles.entryAdvice.contains(flagId)) {
    return UiLevel.act;
  }
  return UiLevel.watch;
}

/// 브레이커 레벨 → 보드 레벨.
UiLevel _breakerLevel(BreakerLevel l) => switch (l) {
  BreakerLevel.normal => UiLevel.ok,
  BreakerLevel.alert => UiLevel.watch,
  BreakerLevel.reduced => UiLevel.act,
  BreakerLevel.halted || BreakerLevel.stopped => UiLevel.blocked,
};

/// 사다리 VM(M5-4 감싸기 — 엔진 `breakerLadderOf` 글자 그대로).
BreakerLadderVm breakerLadderVmOf(
  List<BreakerLadderStep> steps,
  SafetyState state,
) => BreakerLadderVm(
  rows: <BreakerLadderRow>[
    for (final BreakerLadderStep s in steps)
      BreakerLadderRow(
        level: c.BreakerLevel.values.firstWhere(
          (c.BreakerLevel x) => x.wire == s.level.code,
        ),
        label: s.label,
        triggerText: s.triggerText,
        releaseText: s.releaseText,
        actionText: s.actionText,
        current: s.current,
      ),
  ],
  asOf: state.asOf,
);

/// M5-5 한 화면 — [state] = 홈과 같은 안전 상태 · [hasBody] = 조립 앱에 그 라우트 본문이 있나 ·
/// [config] · [satelliteActive] = 사다리 글자(`breakerLadderOf` 와 같은 뜻) ·
/// 🆕 [reconClearable] = RECON 해제를 낼 쓰기 창구가 있고 잠김이 아닌가(R189 — 거짓 = 폼 0 · 뷰어 · 잠김) ·
/// 🆕 R484 [stop] = 안전 상태 밖의 까닭(없음 = 뷰어 · 막힘 없음).
///
/// 🔴 R484 — 행이 말하지 않는 까닭(hold · [stop])으로 모든 주문이 막혀 있으면 머리 = 그 문장 · BLOCKED · «막힌 것이 없습니다» 0
/// (홈 큰 카드가 막혔다고 한 것을 이 화면이 뒤집지 않는다).
BlockBoardVm blockBoardVmOf({
  required SafetyState state,
  required bool Function(String route) hasBody,
  BreakerConfig? config,
  bool satelliteActive = false,
  bool reconClearable = false,
  OrderStop? stop,
}) {
  final BreakerLevel level = BreakerLevel.fromCode(state.breakerLevel.wire);
  final List<BreakerLadderStep> steps = breakerLadderOf(
    current: level,
    config: config,
    satelliteActive: satelliteActive,
  );
  final List<BlockBoardRow> rows = <BlockBoardRow>[
    if (state.killSwitch.active)
      BlockBoardRow(
        rowId: BlockBoardTexts.killSwitchRowId,
        label: state.killSwitch.stateLabel,
        setAtText: state.killSwitch.activatedAt == null
            ? null
            : BlockBoardTexts.setAt(state.killSwitch.activatedAt!),
        clearKindLabel: BlockBoardTexts.killSwitchClearKind,
        clearInstruction:
            state.killSwitch.releaseEtaText ??
            state.killSwitch.checklistStateLabel ??
            BlockBoardTexts.killSwitchClearKind,
        level: UiLevel.blocked,
        link: hasBody(AppRoutes.m5KillSwitch)
            ? const LinkAction(
                label: BlockBoardTexts.killSwitchRowLink,
                deepLink: AppRoutes.m5KillSwitch,
              )
            : null,
      ),
    for (final BlockFlag f in state.activeFlags)
      if (!FlagIds.markerOnly.contains(f.flagId))
        BlockBoardRow(
          rowId: f.flagId,
          label: f.label,
          setAtText: BlockBoardTexts.setAt(f.setAt),
          clearKindLabel: BlockBoardTexts.flagClearKind(f),
          clearInstruction: f.clearInstruction,
          level: _flagLevel(f.flagId),
          link: _rowLink(f, hasBody),
          reconClear: reconClearable && f.flagId == FlagIds.reconMismatch
              ? reconClearFormOf()
              : null,
        ),
  ];
  final bool normal = level == BreakerLevel.normal;
  final BreakerLadderStep current = steps.firstWhere(
    (BreakerLadderStep s) => s.current,
  );
  final List<String> names = <String>[
    for (final BlockBoardRow r in rows)
      r.rowId == BlockBoardTexts.killSwitchRowId
          ? BlockBoardTexts.killSwitchShort
          : BlockBoardTexts.flagShort[r.rowId] ?? r.label,
  ];
  final UiLevel level0 = _breakerLevel(level);
  final String? beyondRows =
      state.killSwitch.active || _allOrderFlagNames(state).isNotEmpty
      ? null
      : allOrdersStoppedLineOf(state, stop: stop);
  return BlockBoardVm(
    headline:
        beyondRows ??
        (rows.isNotEmpty
            ? BlockBoardTexts.rowsHeadline(names, normal ? null : current.label)
            : normal
            ? BlockBoardTexts.clearHeadline
            : BlockBoardTexts.breakerHeadline(
                current.label,
                current.actionText,
              )),
    level: <UiLevel>[
      if (beyondRows != null) UiLevel.blocked,
      level0,
      for (final BlockBoardRow r in rows) r.level,
    ].reduce((UiLevel a, UiLevel b) => a.index >= b.index ? a : b),
    breakerLabel: state.breakerLabel,
    rows: rows,
    gauges: state.releaseProgress,
    ladder: breakerLadderVmOf(steps, state),
    stoppedDecisionLink:
        level == BreakerLevel.stopped &&
            state.stoppedReleaseEligible &&
            hasBody(AppRoutes.m5StoppedDecision)
        ? const LinkAction(
            label: BlockBoardTexts.stoppedDecision,
            deepLink: AppRoutes.m5StoppedDecision,
          )
        : null,
    killSwitchLink: const LinkAction(
      label: BlockBoardTexts.killSwitchLink,
      deepLink: AppRoutes.m5KillSwitch,
    ),
    emptyLabel: rows.isEmpty && normal && beyondRows == null
        ? BlockBoardTexts.empty
        : null,
    asOf: state.asOf,
  );
}

/// 행 링크 — 엔진 목적지 · 본문 없음 = 0 · 계약 밖 목적지 · 글자 없는 목적지 = 0(던지지 않는다 — 보드는 킬스위치 둘째 길이라
/// 읽기 실패로 사라지면 안 된다 · 보드 밖 엔진 목적지마다 글자가 있음은 시험이 지킨다) · 🔴 이 보드 자신(대사 불일치) = 글자 표에
/// 없음 → 0(해제 = 행 폼 `reconClear` · R189).
LinkAction? _rowLink(BlockFlag f, bool Function(String route) hasBody) {
  final String? link = f.clearDeepLink;
  if (link == null) return null;
  final String? pattern = routePatternOf(link);
  final String? label = pattern == null
      ? null
      : BlockBoardTexts.linkLabel[pattern];
  if (label == null || !hasBody(pattern!)) return null;
  return LinkAction(label: label, deepLink: link);
}
