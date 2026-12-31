// E11q-b3 — M5-5 차단 보드 VM(설계 13 §8 R185 · 01 §34 K154 · K155).
//
// 🔴 표본 `m5/block_board_*` 와 글자 · 수준 · 차례가 같다(«(합성)» 표지 제외 · 브레이커 머리 = 사다리 조치 글자 — R185 결정) ·
//    C-59 불변식(킬스위치 진입 늘 · 빈 문장 ⇒ 행 0 · 사다리 지금 단 == 브레이커 라벨 · 재개 결정 ⇒ 목적지) · 홈 블록 3 과 같은 거름.

import 'dart:convert';
import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:domain_contracts/domain_contracts.dart' hide BreakerLevel;
import 'package:domain_contracts/domain_contracts.dart' as c show BreakerLevel;
import 'package:test/test.dart';

Map<String, Object?> _row(String f) =>
    ((jsonDecode(File('../domain_contracts/fixtures/m5/$f').readAsStringSync())
                    as Map<String, Object?>)['rows']!
                as List<Object?>)
            .first!
        as Map<String, Object?>;

String _plain(String s) => s.replaceFirst('(합성) ', '');

final DateTime _at = DateTime.utc(2026, 12, 23, 1, 2); // 10:02 KST
final DateTime _confirmed = DateTime.utc(2026, 12, 23, 1, 20); // 10:20 KST

SafetyState _state({
  BreakerLevel level = BreakerLevel.normal,
  List<StoredBlockFlag> flags = const <StoredBlockFlag>[],
  String? journalDraftId,
  KillSwitchRecord ks = const KillSwitchRecord(),
  DateTime? trusted,
  bool eligible = false,
  List<GaugeProgress> gauges = const <GaugeProgress>[],
  AsOf? asOf,
}) => safetyStateOf(
  level: level,
  drawdown: 0,
  flags: blockFlagsOf(flags, journalDraftId: journalDraftId),
  killSwitch: killSwitchViewOf(ks, trusted),
  stoppedReleaseEligible: eligible,
  releaseProgress: gauges,
  rampLevel: RampLevel.l1,
  mode: RunMode.live,
  asOf:
      asOf ??
      safetyAsOf(
        lastSnapshotDate: '2026-12-23',
        nowUtc: DateTime.utc(2026, 12, 23, 2),
      ),
);

bool _all(String _) => true;
bool _none(String _) => false;

/// 표본과 비교(글자 = «(합성)» 뗌 · 사다리 · 게이지 · 기준 = 그대로).
void _same(BlockBoardVm vm, BlockBoardVm fx, {bool headline = true}) {
  if (headline) expect(vm.headline, _plain(fx.headline));
  expect(vm.level, fx.level);
  expect(vm.breakerLabel, fx.breakerLabel);
  expect(vm.rows.length, fx.rows.length);
  for (final (int i, BlockBoardRow r) in fx.rows.indexed) {
    final BlockBoardRow g = vm.rows[i];
    expect(g.rowId, r.rowId);
    expect(g.label, r.label);
    expect(g.setAtText, r.setAtText == null ? null : _plain(r.setAtText!));
    expect(g.clearKindLabel, _plain(r.clearKindLabel));
    expect(g.clearInstruction, _plain(r.clearInstruction));
    expect(g.level, r.level, reason: r.rowId);
    expect(g.link?.deepLink, r.link?.deepLink, reason: r.rowId);
    expect(g.link?.label, r.link == null ? null : _plain(r.link!.label));
    // 🆕 R189 — RECON 해제 폼(선택지 = 엔진 · 차례 그대로 · 고지 = «(합성)» 뗌).
    expect(g.reconClear == null, r.reconClear == null, reason: r.rowId);
    expect(g.reconClear?.choices, r.reconClear?.choices, reason: r.rowId);
    expect(
      g.reconClear?.noticeText,
      r.reconClear?.noticeText == null
          ? null
          : _plain(r.reconClear!.noticeText!),
    );
  }
  expect(vm.gauges, fx.gauges);
  expect(vm.ladder, fx.ladder);
  expect(vm.killSwitchLink.deepLink, fx.killSwitchLink.deepLink);
  expect(vm.killSwitchLink.label, _plain(fx.killSwitchLink.label));
  expect(vm.stoppedDecisionLink?.deepLink, fx.stoppedDecisionLink?.deepLink);
  expect(
    vm.stoppedDecisionLink?.label,
    fx.stoppedDecisionLink == null
        ? null
        : _plain(fx.stoppedDecisionLink!.label),
  );
  expect(vm.emptyLabel, fx.emptyLabel == null ? null : _plain(fx.emptyLabel!));
  expect(vm.asOf, fx.asOf);
}

/// C-59 ⑩~⑫ 불변식.
void _invariants(BlockBoardVm vm) {
  expect(vm.killSwitchLink.deepLink, AppRoutes.m5KillSwitch);
  if (vm.emptyLabel != null) expect(vm.rows, isEmpty);
  expect(
    vm.ladder.rows.where((BreakerLadderRow r) => r.current).single.label,
    vm.breakerLabel,
  );
  if (vm.stoppedDecisionLink != null) {
    expect(vm.stoppedDecisionLink!.deepLink, AppRoutes.m5StoppedDecision);
  }
  for (final BlockBoardRow r in vm.rows) {
    expect(<String>{
      ...FlagIds.values,
      BlockBoardTexts.killSwitchRowId,
    }, contains(r.rowId));
  }
}

void main() {
  test('막힌 것 0 = 표본 block_board_clear(머리 · 빈 문장 · 사다리 5 단 · 킬스위치 진입)', () {
    final BlockBoardVm fx = BlockBoardVm.fromJson(
      _row('block_board_clear.json'),
    );
    final BlockBoardVm vm = blockBoardVmOf(
      state: _state(asOf: fx.asOf),
      hasBody: _all,
    );
    _same(vm, fx);
    _invariants(vm);
  });

  test('킬스위치 켜짐(기록 뒤) = 표본 block_board_kill_active(행 1 · 해제 예정 · 게이지 그대로)', () {
    final BlockBoardVm fx = BlockBoardVm.fromJson(
      _row('block_board_kill_active.json'),
    );
    final BlockBoardVm vm = blockBoardVmOf(
      state: _state(
        ks: KillSwitchRecord(
          activatedAtUtc: _at,
          checklistConfirmedAtUtc: _confirmed,
          activatedByDeviceLabel: KillSwitchScreenTexts.operatorPhone,
        ),
        trusted: fx.asOf.observedAt,
        gauges: fx.gauges,
        asOf: fx.asOf,
      ),
      hasBody: _all,
    );
    _same(vm, fx);
    _invariants(vm);
  });

  test('재개 미완 + 일지 = 표본 block_board_resume_incomplete(엔진 차례 · 묶음 수준 · 링크 = 엔진 목적지)', () {
    final BlockBoardVm fx = BlockBoardVm.fromJson(
      _row('block_board_resume_incomplete.json'),
    );
    final BlockBoardVm vm = blockBoardVmOf(
      state: _state(
        flags: <StoredBlockFlag>[
          StoredBlockFlag(
            FlagIds.journalMissing,
            DateTime.utc(2026, 12, 21, 21, 30),
          ),
          StoredBlockFlag(
            FlagIds.resumeIncomplete,
            DateTime.utc(2026, 12, 22, 0, 12),
          ),
        ],
        journalDraftId: 'dj_x2_01',
        asOf: fx.asOf,
      ),
      hasBody: _all,
    );
    _same(vm, fx);
    _invariants(vm);
  });

  test('정지 · 재개 자격 = 표본 block_board_stopped(행 0 · 빈 문장 0 · 재개 결정 링크) · 머리 = 사다리 조치 글자', () {
    final BlockBoardVm fx = BlockBoardVm.fromJson(
      _row('block_board_stopped.json'),
    );
    final BlockBoardVm vm = blockBoardVmOf(
      state: _state(
        level: BreakerLevel.stopped,
        eligible: true,
        gauges: fx.gauges,
        asOf: fx.asOf,
      ),
      hasBody: _all,
    );
    _same(vm, fx, headline: false);
    // 🔵 R185 — 브레이커 머리 = 사다리 지금 단 조치(설정 한 원천 · P0S 에 없는 새틀라이트를 말하지 않는다).
    expect(vm.headline, '서킷브레이커 정지 단계: 새 주문 모두 중단 · 보유 유지 · 자동 매도 없음');
    _invariants(vm);
    // 자격 없음 · 본문 없음 = 재개 결정 링크 0(정지 아님도 0).
    expect(
      blockBoardVmOf(
        state: _state(level: BreakerLevel.stopped),
        hasBody: _all,
      ).stoppedDecisionLink,
      isNull,
    );
    expect(
      blockBoardVmOf(
        state: _state(level: BreakerLevel.stopped, eligible: true),
        hasBody: _none,
      ).stoppedDecisionLink,
      isNull,
    );
    expect(
      blockBoardVmOf(
        state: _state(level: BreakerLevel.halted, eligible: true),
        hasBody: _all,
      ).stoppedDecisionLink,
      isNull,
    );
  });

  test('🆕 R189 대사 불일치 + 일지 = 표본 block_board_recon_mismatch(RECON 행만 해제 폼 · 선택지 = 브로커 6)', () {
    final BlockBoardVm fx = BlockBoardVm.fromJson(
      _row('block_board_recon_mismatch.json'),
    );
    SafetyState st() => _state(
      flags: <StoredBlockFlag>[
        StoredBlockFlag(
          FlagIds.journalMissing,
          DateTime.utc(2027, 1, 13, 7, 30),
        ),
        StoredBlockFlag(
          FlagIds.reconMismatch,
          DateTime.utc(2027, 1, 13, 22, 5),
        ),
      ],
      journalDraftId: 'dj_rc_01',
      asOf: fx.asOf,
    );
    final BlockBoardVm vm = blockBoardVmOf(
      state: st(),
      hasBody: _all,
      reconClearable: true,
    );
    _same(vm, fx);
    _invariants(vm);
    expect(vm.rows.first.reconClear, reconClearFormOf());
    // 🔴 쓰기 창구 없음 · 잠김(기본 거짓) = 폼 0 · 그 밖은 같다.
    final BlockBoardVm ro = blockBoardVmOf(state: st(), hasBody: _all);
    expect(
      <ReconClearForm?>[for (final BlockBoardRow r in ro.rows) r.reconClear],
      <ReconClearForm?>[null, null],
    );
    expect(
      ro.copyWith(rows: const <BlockBoardRow>[]),
      vm.copyWith(rows: const <BlockBoardRow>[]),
    );
    expect(<BlockBoardRow>[
      for (final BlockBoardRow r in vm.rows) r.copyWith(reconClear: null),
    ], ro.rows);
  });

  test('🔴 R189 해제 폼 = RECON_MISMATCH 행만(전 플래그 · 킬스위치 켜짐에서도)', () {
    final DateTime t = DateTime.utc(2026, 11, 1);
    final BlockBoardVm vm = blockBoardVmOf(
      state: _state(
        flags: <StoredBlockFlag>[
          for (final String f in FlagIds.values) StoredBlockFlag(f, t),
        ],
        journalDraftId: 'J-9',
        ks: KillSwitchRecord(activatedAtUtc: _at),
      ),
      hasBody: _all,
      reconClearable: true,
    );
    expect(
      <String>[
        for (final BlockBoardRow r in vm.rows)
          if (r.reconClear != null) r.rowId,
      ],
      <String>[FlagIds.reconMismatch],
    );
    // RECON 이 서 있지 않으면 폼 0.
    expect(
      blockBoardVmOf(
        state: _state(
          flags: <StoredBlockFlag>[StoredBlockFlag(FlagIds.journalMissing, t)],
        ),
        hasBody: _all,
        reconClearable: true,
      ).rows.single.reconClear,
      isNull,
    );
  });

  test('🔴 행 = 홈 블록 3 과 같은 거름(표식 4 제외 · 정정 포함) · 수준 = 주문 판정 묶음', () {
    final DateTime t = DateTime.utc(2026, 11, 1);
    final BlockBoardVm vm = blockBoardVmOf(
      state: _state(
        flags: <StoredBlockFlag>[
          for (final String f in FlagIds.values) StoredBlockFlag(f, t),
        ],
        journalDraftId: 'J-9',
      ),
      hasBody: _all,
    );
    final List<String> want = <String>[
      for (final BlockFlag f in blockFlagsOf(<StoredBlockFlag>[
        for (final String f in FlagIds.values) StoredBlockFlag(f, t),
      ]))
        if (!FlagIds.markerOnly.contains(f.flagId)) f.flagId,
    ];
    expect(vm.rows.map((BlockBoardRow r) => r.rowId).toList(), want);
    expect(want, hasLength(FlagIds.blocking.length + 1));
    final Map<String, UiLevel> lv = <String, UiLevel>{
      for (final BlockBoardRow r in vm.rows) r.rowId: r.level,
    };
    for (final String f in BlockBundles.allOrders) {
      expect(lv[f], UiLevel.blocked, reason: f);
    }
    for (final String f in <String>{
      ...BlockBundles.newBuys,
      ...BlockBundles.entryAdvice,
    }) {
      expect(lv[f], UiLevel.act, reason: f);
    }
    expect(lv[FlagIds.ledgerFix], UiLevel.watch);
    expect(vm.level, UiLevel.blocked);
    expect(vm.emptyLabel, isNull);
    _invariants(vm);
    // 표식만 = 행 0 · 빈 문장.
    final BlockBoardVm markers = blockBoardVmOf(
      state: _state(
        flags: <StoredBlockFlag>[
          for (final String f in FlagIds.markerOnly) StoredBlockFlag(f, t),
        ],
      ),
      hasBody: _all,
    );
    expect(markers.rows, isEmpty);
    expect(markers.emptyLabel, BlockBoardTexts.empty);
    expect(markers.level, UiLevel.ok);
  });

  test('🔴 링크 — 대사 불일치 = 보드 자신 → 0 · 본문 없음 = 0 · 킬스위치 진입은 늘', () {
    final DateTime t = DateTime.utc(2026, 11, 1);
    final List<StoredBlockFlag> all = <StoredBlockFlag>[
      for (final String f in FlagIds.blocking) StoredBlockFlag(f, t),
    ];
    final BlockBoardVm on = blockBoardVmOf(
      state: _state(
        flags: all,
        journalDraftId: 'J-9',
        ks: KillSwitchRecord(activatedAtUtc: _at),
      ),
      hasBody: _all,
    );
    final Map<String, String?> links = <String, String?>{
      for (final BlockBoardRow r in on.rows) r.rowId: r.link?.deepLink,
    };
    expect(links, <String, String?>{
      BlockBoardTexts.killSwitchRowId: AppRoutes.m5KillSwitch,
      FlagIds.ledgerIntegrity: AppRoutes.x5RepairWizard,
      FlagIds.reconMismatch: null,
      FlagIds.resumeIncomplete: AppRoutes.x2ResumeGate,
      FlagIds.adviceLedgerUnverified: AppRoutes.m5SelfAuditResolve,
      FlagIds.selfAuditOverdue: null,
      FlagIds.journalMissing: 'aaq://journal/draft/J-9',
      FlagIds.tierBUnjudged: null,
    });
    final BlockBoardVm off = blockBoardVmOf(
      state: _state(
        flags: all,
        journalDraftId: 'J-9',
        ks: KillSwitchRecord(activatedAtUtc: _at),
      ),
      hasBody: _none,
    );
    expect(off.rows.where((BlockBoardRow r) => r.link != null), isEmpty);
    expect(off.killSwitchLink.deepLink, AppRoutes.m5KillSwitch);
    // 등록된 패턴만 — 일지 초안 패턴이 있으면 구체 링크로.
    final BlockBoardVm journal = blockBoardVmOf(
      state: _state(flags: all, journalDraftId: 'J-9'),
      hasBody: (String r) => r == AppRoutes.journalDraft,
    );
    expect(
      <String?>[for (final BlockBoardRow r in journal.rows) r.link?.deepLink]
          .whereType<String>()
          .toList(),
      <String>['aaq://journal/draft/J-9'],
    );
  });

  test('🔴 엔진 목적지마다 계약 패턴 · 보드 글자가 있다(보드 자신 제외 — 링크가 소리 없이 사라지지 않게)', () {
    final List<BlockFlag> flags = blockFlagsOf(<StoredBlockFlag>[
      for (final String f in FlagIds.values)
        StoredBlockFlag(f, DateTime.utc(2026, 11, 1)),
    ], journalDraftId: 'J-9');
    int n = 0;
    for (final BlockFlag f in flags) {
      if (f.clearDeepLink == null) continue;
      final String? p = routePatternOf(f.clearDeepLink!);
      expect(p, isNotNull, reason: f.flagId);
      if (p == AppRoutes.m5BlockBoard) {
        expect(BlockBoardTexts.linkLabel, isNot(contains(p)));
        continue;
      }
      expect(BlockBoardTexts.linkLabel, contains(p), reason: f.flagId);
      n++;
    }
    expect(n, 4);
    expect(routePatternOf('aaq://journal/draft/J-9'), AppRoutes.journalDraft);
    expect(routePatternOf('aaq://journal/draft/'), isNull);
    expect(routePatternOf('aaq://nowhere'), isNull);
    expect(routePatternOf(AppRoutes.m5BlockBoard), AppRoutes.m5BlockBoard);
  });

  test('킬스위치 행 — 기록 전 = 체크리스트 문장 · 신뢰 시각 모름 = 엔진 문장 · 링크 본문 없음 = 0', () {
    final BlockBoardRow before = blockBoardVmOf(
      state: _state(ks: KillSwitchRecord(activatedAtUtc: _at)),
      hasBody: _all,
    ).rows.single;
    expect(before.clearInstruction, '체크리스트를 먼저 마치세요. 마친 때부터 48시간을 셉니다.');
    expect(before.setAtText, '12-23 10:02부터');
    final BlockBoardRow unknown = blockBoardVmOf(
      state: _state(
        ks: KillSwitchRecord(
          activatedAtUtc: _at,
          checklistConfirmedAtUtc: _confirmed,
        ),
      ),
      hasBody: _none,
    ).rows.single;
    expect(unknown.clearInstruction, '서버 시각을 확인하지 못해 해제 시각을 셀 수 없습니다');
    expect(unknown.link, isNull);
    expect(unknown.level, UiLevel.blocked);
  });

  test(
    '머리 · 수준 — 행 + 브레이커 비정상 = 이름 뒤 단계 · 수준 = 가장 무거운 것 · 행 0 + 경보 = 사다리 조치',
    () {
      final BlockBoardVm both = blockBoardVmOf(
        state: _state(
          level: BreakerLevel.alert,
          flags: <StoredBlockFlag>[
            StoredBlockFlag(FlagIds.journalMissing, DateTime.utc(2026, 11, 1)),
          ],
        ),
        hasBody: _all,
      );
      expect(both.headline, '막힌 것 1: 일지 · 서킷브레이커 경보 단계');
      expect(both.level, UiLevel.act);
      expect(both.emptyLabel, isNull);
      _invariants(both);
      for (final BreakerLevel l in BreakerLevel.values) {
        final BlockBoardVm vm = blockBoardVmOf(
          state: _state(level: l),
          hasBody: _all,
        );
        _invariants(vm);
        final BreakerLadderStep cur = breakerLadderOf(current: l)
            .firstWhere((BreakerLadderStep s) => s.current);
        expect(
          vm.headline,
          l == BreakerLevel.normal
              ? BlockBoardTexts.clearHeadline
              : '서킷브레이커 ${cur.label} 단계: ${cur.actionText}',
        );
        expect(vm.emptyLabel == null, l != BreakerLevel.normal);
        expect(vm.level, switch (l) {
          BreakerLevel.normal => UiLevel.ok,
          BreakerLevel.alert => UiLevel.watch,
          BreakerLevel.reduced => UiLevel.act,
          BreakerLevel.halted || BreakerLevel.stopped => UiLevel.blocked,
        });
        expect(
          vm.ladder.rows.map((BreakerLadderRow r) => r.level).toList(),
          c.BreakerLevel.values,
        );
      }
    },
  );

  test('🔴 R468(미결 693 ⓐ) — 홈 큰 카드의 «모든 주문이 막힌 까닭»: 전 주문 차단 표시 → hold · 낙폭 정지면 비킨다 · 매수만 막음 = 없음', () {
    final DateTime at = DateTime.utc(2026, 11, 1);
    SafetyState flags(
      List<String> ids, {
      BreakerLevel level = BreakerLevel.normal,
    }) => _state(
      level: level,
      flags: <StoredBlockFlag>[
        for (final String id in ids) StoredBlockFlag(id, at),
      ],
    );
    final String hold = kSafetyHoldLabels[SafetyHoldCodes.liveAwaitingKeys]!;
    SafetyState held(SafetyState s) => s.copyWith(
      holds: <String>[SafetyHoldCodes.liveAwaitingKeys],
      holdLabels: <String>[hold],
    );

    expect(allOrdersStoppedLineOf(_state()), isNull);
    expect(allOrdersStoppedOf(_state()), isFalse);
    for (final (String id, String name) in <(String, String)>[
      (FlagIds.ledgerIntegrity, '장부 이상'),
      (FlagIds.reconMismatch, '잔고 불일치'),
      (FlagIds.resumeIncomplete, '재개 점검'),
    ]) {
      expect(allOrdersStoppedLineOf(flags(<String>[id])), '막힌 것 1: $name');
      expect(allOrdersStoppedOf(flags(<String>[id])), isTrue);
    }
    // 매수만 막는 것 · 표식은 «모든 주문»이 아니다 — 섞여 있으면 세지 않는다.
    final List<String> partial = <String>[
      FlagIds.journalMissing,
      FlagIds.tierBUnjudged,
      FlagIds.ledgerFix,
      FlagIds.dstWeek,
    ];
    expect(allOrdersStoppedLineOf(flags(partial)), isNull);
    expect(allOrdersStoppedOf(flags(partial)), isFalse);
    expect(
      allOrdersStoppedLineOf(
        flags(<String>[...partial, FlagIds.reconMismatch]),
      ),
      '막힌 것 1: 잔고 불일치',
    );
    // hold = 짝 문장 · 차단 표시가 있으면 그것이 먼저.
    expect(allOrdersStoppedLineOf(held(_state())), hold);
    expect(allOrdersStoppedOf(held(_state())), isTrue);
    expect(
      allOrdersStoppedLineOf(held(flags(<String>[FlagIds.reconMismatch]))),
      '막힌 것 1: 잔고 불일치',
    );
    // 낙폭 «정지» = 카드가 이미 그 단계를 큰 글자로 말한다 · 그보다 가벼우면 막음이 먼저.
    final SafetyState stopped = flags(<String>[
      FlagIds.reconMismatch,
    ], level: BreakerLevel.stopped);
    expect(allOrdersStoppedLineOf(stopped), isNull);
    expect(allOrdersStoppedOf(_state(level: BreakerLevel.stopped)), isTrue);
    expect(
      allOrdersStoppedLineOf(
        flags(<String>[FlagIds.reconMismatch], level: BreakerLevel.halted),
      ),
      '막힌 것 1: 잔고 불일치',
    );
    expect(allOrdersStoppedOf(_state(level: BreakerLevel.halted)), isFalse);
    // 킬스위치 글자는 여기서 짓지 않는다(`ui_safety` 몫) — 막힘 판정에는 든다.
    final SafetyState kill = _state(ks: KillSwitchRecord(activatedAtUtc: at));
    expect(allOrdersStoppedLineOf(kill), isNull);
    expect(allOrdersStoppedOf(kill), isTrue);
    // 🔴 «모든 주문을 막는 표시»마다 짧은 이름이 있다(없으면 긴 문장이 큰 글자가 된다).
    expect(BlockBoardTexts.flagShort.keys, containsAll(BlockBundles.allOrders));
  });

  group('🔴 R484(미결 693 ⓑ) — 안전 상태 밖의 까닭(기동 거부 · 리스 · 연결)', () {
    final DateTime at = DateTime.utc(2027, 2, 1);
    final String hold = kSafetyHoldLabels[SafetyHoldCodes.liveAwaitingKeys]!;
    SafetyState flag(String id, {BreakerLevel level = BreakerLevel.normal}) =>
        _state(level: level, flags: <StoredBlockFlag>[StoredBlockFlag(id, at)]);
    SafetyState held(SafetyState s) => s.copyWith(
      holds: <String>[SafetyHoldCodes.liveAwaitingKeys],
      holdLabels: <String>[hold],
    );

    test('차례 = 킬스위치 · 낙폭 정지 · 차단 표시 · hold 뒤 — 그때만 그 화면으로 보낸다', () {
      for (final OrderStop stop in OrderStop.values) {
        expect(allOrdersStoppedLineOf(_state(), stop: stop), stop.text);
        expect(allOrdersStoppedOf(_state(), stop: stop), isTrue);
        expect(orderStopLinkOf(_state(), stop: stop), stop.link);
        // 매수만 막는 표시는 이 까닭을 가리지 않는다.
        final SafetyState partial = flag(FlagIds.journalMissing);
        expect(allOrdersStoppedLineOf(partial, stop: stop), stop.text);
        expect(orderStopLinkOf(partial, stop: stop), stop.link);

        final SafetyState kill = _state(
          ks: KillSwitchRecord(activatedAtUtc: at),
        );
        expect(orderStopLinkOf(kill, stop: stop), isNull);
        final SafetyState stopped = _state(level: BreakerLevel.stopped);
        expect(allOrdersStoppedLineOf(stopped, stop: stop), isNull);
        expect(orderStopLinkOf(stopped, stop: stop), isNull);
        final SafetyState recon = flag(FlagIds.reconMismatch);
        expect(allOrdersStoppedLineOf(recon, stop: stop), '막힌 것 1: 잔고 불일치');
        expect(orderStopLinkOf(recon, stop: stop), isNull);
        expect(allOrdersStoppedLineOf(held(_state()), stop: stop), hold);
        expect(orderStopLinkOf(held(_state()), stop: stop), isNull);
      }
      expect(orderStopLinkOf(_state()), isNull);
    });

    test('같은 일을 말하는 알림과 말 · 화면이 같다', () {
      final AlertText lease = alertTextOf(AlertCodes.operatorLeaseRefused);
      expect(OrderStop.leaseRefused.text, startsWith(lease.title));
      expect(OrderStop.leaseRefused.link, lease.deepLink);
      expect(
        OrderStop.connectionBroken.link,
        alertTextOf(AlertCodes.viewerCommandPullBlocked).deepLink,
      );
      for (final OrderStop s in OrderStop.values) {
        expect(AppRoutes.all, contains(s.link));
        expect(s.text, contains('주문을 내지 않습니다'));
      }
    });

    test('🔴 차단 현황이 카드를 뒤집지 않는다 — 머리 = 그 까닭 · BLOCKED · «막힌 것이 없습니다» 0', () {
      BlockBoardVm board(SafetyState s, {OrderStop? stop}) {
        final BlockBoardVm vm = blockBoardVmOf(
          state: s,
          hasBody: _all,
          stop: stop,
        );
        _invariants(vm);
        return vm;
      }

      for (final (SafetyState s, OrderStop? stop, String text)
          in <(SafetyState, OrderStop?, String)>[
            (
              _state(),
              OrderStop.startupRejected,
              OrderStop.startupRejected.text,
            ),
            (held(_state()), null, hold),
            (held(_state()), OrderStop.leaseRefused, hold),
            (
              _state(level: BreakerLevel.reduced),
              OrderStop.leaseRefused,
              OrderStop.leaseRefused.text,
            ),
          ]) {
        final BlockBoardVm vm = board(s, stop: stop);
        expect(vm.headline, text);
        expect(vm.level, UiLevel.blocked);
        expect(vm.emptyLabel, isNull);
      }
      // 줄이 이미 전부 막힘을 말하면(차단 표시 · 킬스위치 · 낙폭 정지) 머리는 지금까지와 같다.
      for (final SafetyState s in <SafetyState>[
        flag(FlagIds.reconMismatch),
        flag(FlagIds.reconMismatch, level: BreakerLevel.reduced),
        _state(ks: KillSwitchRecord(activatedAtUtc: at)),
        _state(level: BreakerLevel.stopped),
      ]) {
        expect(
          board(s, stop: OrderStop.startupRejected),
          board(s),
          reason: board(s).headline,
        );
      }
    });
  });
}
