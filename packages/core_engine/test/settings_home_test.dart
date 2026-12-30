// E11p3d-5e — M9 S01 설정 홈 VM(설계 13 §8 R134) · 표본 = domain_contracts `m9/settings_home*` · `operations_sim_*`.

import 'dart:convert';
import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';

Map<String, Object?> _row(String name) {
  final Map<String, Object?> env = jsonDecode(
    File('../domain_contracts/fixtures/m9/$name.json').readAsStringSync(),
  ) as Map<String, Object?>;
  return (env['rows']! as List<Object?>).first! as Map<String, Object?>;
}

// 2026-08-31 09:00 KST.
final DateTime _now = DateTime.utc(2026, 8, 31);

CredentialListVm _creds({
  bool stored = true,
  StepState? last = StepState.verified,
  RunMode run = RunMode.simInternal,
}) => credentialListVmOf(
  runMode: run,
  paper: PaperCredentialFacts(
    stored: stored,
    lastState: last,
    lastAtUtc: last == null ? null : DateTime.utc(2026, 8, 30, 23, 42),
  ),
  nowUtc: _now,
);

final ContributionSetting _contribution = ContributionSetting.fromJson(
  _row('contribution_setting_default'),
);

bool _onlyS02(String r) => r == AppRoutes.settingsCredentials;
bool _all(String _) => true;
bool _none(String _) => false;

SettingsHomeVm _vm({
  RunMode run = RunMode.simInternal,
  OperatingMode op = OperatingMode.autoTrade,
  CredentialListVm? creds,
  bool credsGiven = true,
  ContributionSetting? contribution,
  bool contributionGiven = true,
  bool config = true,
  RuleChangeGateVm? ruleChange,
  bool? observing,
  bool Function(String) hasBody = _onlyS02,
}) => settingsHomeVmOf(
  SettingsHomeFacts(
    runMode: run,
    operatingMode: op,
    credentials: credsGiven ? (creds ?? _creds(run: run)) : null,
    contribution: contributionGiven ? (contribution ?? _contribution) : null,
    opsConfigReady: config,
    ruleChange: ruleChange,
    observing: observing,
    hasBody: hasBody,
  ),
  nowUtc: _now,
);

/// 규칙 변경 게이트 한 판(엔진 생산자 그대로 · 열린 요청 [open] · 승인된 지문 [approved] · 지금 지문 [current]).
RuleChangeGateVm _gate({
  String approved = kNoApprovedConfig,
  String? current = 'cfg_now',
  List<RuleChangeGateItem> open = const <RuleChangeGateItem>[],
  DateTime? trusted,
}) => ruleChangeGateVmOf(
  approvedHash: approved,
  currentHash: current,
  currentRegistered: current != null,
  open: open,
  drawdown: 0,
  trustedNowUtc: trusted ?? _now,
  nowUtc: _now,
  canWrite: true,
);

RuleChangeGateItem _asked(DateTime at) => RuleChangeGateItem(
  requestId: 'RC-1',
  changeType: RuleChangeType.strategyRule,
  hashBefore: kNoApprovedConfig,
  hashAfter: 'cfg_now',
  requestedAtUtc: at,
);

List<String> _codes(SettingsHomeVm vm) => <String>[
  for (final SettingsGroup g in vm.groups)
    for (final SettingsCard c in g.cards) c.code,
];

SettingsCard _card(SettingsHomeVm vm, String code) => vm.groups
    .expand((SettingsGroup g) => g.cards)
    .singleWhere((SettingsCard c) => c.code == code);

void main() {
  test('🔴 상태 칩 — 모의 = 표본 `operations_sim_auto` · `operations_sim_complete` 그대로(INFO · 승격 줄 없음)', () {
    expect(
      settingsStatusChipOf(RunMode.simInternal, OperatingMode.autoTrade),
      EngineStatusChip.fromJson(
        _row('operations_sim_auto')['status_chip']! as Map<String, Object?>,
      ),
    );
    expect(
      settingsStatusChipOf(RunMode.simBroker, OperatingMode.autoTrade),
      EngineStatusChip.fromJson(
        _row('operations_sim_complete')['status_chip']! as Map<String, Object?>,
      ),
    );
    expect(
      settingsStatusChipOf(RunMode.simInternal, OperatingMode.advisory),
      const EngineStatusChip(
        label: '모의 · 앱 안에서 가상 체결 · 투자 안내',
        level: UiLevel.info,
      ),
    );
  });

  test(
    '🔴 상태 칩 — 실전 · 계산 자가 검사 사실을 못 읽음(기본값) → «판정 보류» WATCH(«통과»를 지어내지 않는다)',
    () {
      expect(
        settingsStatusChipOf(
          RunMode.live,
          OperatingMode.autoTrade,
          observing: false,
        ),
        const EngineStatusChip(
          label: '실전 · 자동 주문 중 · 계산 검사 판정 보류',
          level: UiLevel.watch,
        ),
      );
      expect(
        settingsStatusChipOf(RunMode.live, OperatingMode.advisory).label,
        '실전 · 투자 안내 · 계산 검사 판정 보류',
      );
    },
  );

  group('🔴 R468(미결 672 ⓐ) — 실전 칩의 꼬리 = S10 카드와 같은 검사 결과', () {
    GoldenCardFacts golden({
      bool? ok,
      String digest = 'now',
      bool running = false,
    }) => GoldenCardFacts(
      ready: true,
      currentDigest: 'now',
      last: ok == null
          ? null
          : GoldenRecordView(
              runAtUtc: _now,
              ok: ok,
              digest: digest,
              passed: ok ? 10 : 9,
              total: 10,
            ),
      running: running,
      canRun: true,
    );
    EngineStatusChip chip(
      GoldenCardFacts g, {
      OperatingMode op = OperatingMode.autoTrade,
      bool? observing = false,
      bool stopped = false,
    }) => settingsStatusChipOf(
      RunMode.live,
      op,
      observing: observing,
      golden: g,
      ordersStopped: stopped,
    );
    EngineStatusChip fixture(String name) => EngineStatusChip.fromJson(
      _row(name)['status_chip']! as Map<String, Object?>,
    );

    test('통과 = 표본 그대로(자동 주문 중 · 투자 안내 = OK · 관찰 중 = WATCH)', () {
      final GoldenCardFacts pass = golden(ok: true);
      expect(chip(pass), fixture('settings_home_no_review'));
      expect(
        chip(pass, op: OperatingMode.advisory, observing: null),
        fixture('operations_advisory'),
      );
      final EngineStatusChip observe = fixture('operations_live_observe');
      expect(
        settingsStatusChipOf(
          RunMode.live,
          OperatingMode.autoTrade,
          observing: true,
          promotionLabel: observe.promotionLabel,
          golden: pass,
        ),
        observe,
      );
    });

    test('결과마다 다른 말 · 색 = S10 카드 그대로(실패 = ACT — 판정 보류보다 무겁다)', () {
      for (final (GoldenCardFacts g, String tail, UiLevel level)
          in <(GoldenCardFacts, String, UiLevel)>[
            (golden(ok: false), '계산 자가 검사 불일치', UiLevel.act),
            (golden(), '계산 자가 검사: 아직 실행하지 않았습니다', UiLevel.watch),
            (
              golden(ok: true, digest: 'old'),
              '계산 자가 검사: 앱이 바뀌어 다시 돌려야 합니다',
              UiLevel.watch,
            ),
            (golden(ok: true, running: true), '계산 자가 검사 실행 중', UiLevel.info),
            (const GoldenCardFacts.pending(), '계산 검사 판정 보류', UiLevel.watch),
          ]) {
        expect((chip(g).label, chip(g).level), ('실전 · 자동 주문 중 · $tail', level));
        expect(goldenSelfTestCardOf(g).level, level, reason: tail);
      }
    });

    test('검사를 통과했어도 주문이 나가지 않는 때(관찰인지 모름 · 모두 막힘)는 초록이 아니다 · 실패는 그대로 ACT', () {
      final GoldenCardFacts pass = golden(ok: true);
      expect(chip(pass, observing: null).level, UiLevel.watch);
      expect(chip(pass, stopped: true).level, UiLevel.watch);
      expect(
        chip(golden(ok: true, running: true), stopped: true).level,
        UiLevel.watch,
      );
      expect(chip(golden(ok: false), stopped: true).level, UiLevel.act);
    });

    test('모의 칩은 검사 결과를 말하지 않는다 · 설정 홈이 사실을 칩에 넘긴다', () {
      expect(
        settingsStatusChipOf(
          RunMode.simInternal,
          OperatingMode.autoTrade,
          golden: golden(ok: false),
          ordersStopped: true,
        ),
        settingsStatusChipOf(RunMode.simInternal, OperatingMode.autoTrade),
      );
      EngineStatusChip home({bool stopped = false}) => settingsHomeVmOf(
        SettingsHomeFacts(
          runMode: RunMode.live,
          operatingMode: OperatingMode.autoTrade,
          credentials: null,
          opsConfigReady: true,
          observing: false,
          golden: golden(ok: true),
          ordersStopped: stopped,
          hasBody: _none,
        ),
        nowUtc: _now,
      ).statusChip;
      expect(home(), chip(golden(ok: true)));
      expect(home(stopped: true).level, UiLevel.watch);
    });
  });

  test('🔴 R423(미결 552) — 실전 관찰 중 = 칩 · 운용 관리 카드 «실전 · 관찰 중»(표본 `operations_live_observe` 와 같은 앞머리)', () {
    final String fixture =
        (_row('operations_live_observe')['status_chip']!
                as Map<String, Object?>)['label']!
            as String;
    for (final OperatingMode op in OperatingMode.values) {
      final EngineStatusChip chip = settingsStatusChipOf(
        RunMode.live,
        op,
        observing: true,
        promotionLabel: '정상 거래일 1/2',
      );
      expect(chip.label, '실전 · 관찰 중 · 계산 검사 판정 보류', reason: op.name);
      expect(fixture, startsWith('실전 · 관찰 중 · '));
      expect((chip.level, chip.promotionLabel), (UiLevel.watch, '정상 거래일 1/2'));
      expect(
        settingsOperationsLabelOf(RunMode.live, op, observing: true),
        '실전 · 관찰 중',
      );
    }
    final SettingsHomeVm vm = _vm(run: RunMode.live, observing: true);
    expect(vm.statusChip.label, '실전 · 관찰 중 · 계산 검사 판정 보류');
    expect(_card(vm, SettingsCardCodes.operations).statusLabel, '실전 · 관찰 중');
  });

  test(
    '🔴 R423 — 관찰인지 모름 = 운영 방식만 «자동 매매»(«자동 주문 중»으로 지어내지 않는다) · 모의 = 관찰이 없다',
    () {
      expect(
        settingsStatusChipOf(RunMode.live, OperatingMode.autoTrade).label,
        '실전 · 자동 매매 · 계산 검사 판정 보류',
      );
      expect(
        settingsOperationsLabelOf(RunMode.live, OperatingMode.autoTrade),
        '실전 · 자동 매매',
      );
      expect(
        settingsStatusChipOf(
          RunMode.simInternal,
          OperatingMode.autoTrade,
          observing: true,
        ),
        settingsStatusChipOf(RunMode.simInternal, OperatingMode.autoTrade),
      );
    },
  );

  test(
    '🔴 S02 만 등록 = 운영(키 · 운용 · 월 납입) + 규칙(전략) · 링크 = 키만 · 일반 묶음 = 빈 묶음이라 뺀다',
    () {
      final SettingsHomeVm vm = _vm();
      expect(
        vm.groups.map((SettingsGroup g) => (g.tier, g.label)).toList(),
        <(SettingTier, String)>[
          (SettingTier.operational, '운영'),
          (SettingTier.rule, '규칙 · 12월에만 변경'),
        ],
      );
      expect(_codes(vm), <String>[
        SettingsCardCodes.credentials,
        SettingsCardCodes.operations,
        SettingsCardCodes.contribution,
        SettingsCardCodes.allocation,
      ]);
      expect(
        _card(vm, SettingsCardCodes.credentials),
        const SettingsCard(
          code: 'SET_CREDENTIALS',
          title: '증권사 키',
          level: UiLevel.ok,
          statusLabel: '모의투자 정상',
          route: AppRoutes.settingsCredentials,
        ),
      );
      expect(
        _card(vm, SettingsCardCodes.operations),
        const SettingsCard(
          code: 'SET_OPERATIONS',
          title: '운용 관리',
          level: UiLevel.info,
          statusLabel: '모의 · 자동 매매',
        ),
      );
      expect(
        _card(vm, SettingsCardCodes.contribution),
        const SettingsCard(
          code: 'SET_CONTRIBUTION',
          title: '월 납입',
          level: UiLevel.info,
          statusLabel: '월 10만원',
        ),
      );
      expect(
        _card(vm, SettingsCardCodes.allocation),
        const SettingsCard(
          code: 'SET_ALLOCATION',
          title: '전략·배분',
          level: UiLevel.ok,
          statusLabel: 'balanced(P0S)',
        ),
      );
      // 12월 연간 리뷰 = S12 본문 · 창 판정 원천 전 → 부재.
      expect(vm.annualReviewLink, isNull);
    },
  );

  test('🔴 모든 본문이 있으면 카드 11장 = 표본 `settings_home` 의 차례 · 묶음 그대로(+ 묶음 끝: 🆕 R295 규칙 변경 · 🆕 R301 런북 목록 · 핸드북 · 기기 점검 · 월 납입 뒤: 🆕 R393 입출금 · 분배금 기록) · 원천 없는 카드 = 상태 줄 없음 INFO', () {
    final SettingsHomeVm vm = _vm(hasBody: _all);
    final SettingsHomeVm fx = SettingsHomeVm.fromJson(_row('settings_home'));
    expect(
      <List<String>>[
        for (final SettingsGroup g in vm.groups)
          <String>[for (final SettingsCard c in g.cards) c.code],
      ],
      <List<String>>[
        for (final (SettingsGroup g, List<String> more)
            in <(SettingsGroup, List<String>)>[
              (
                fx.groups[0],
                <String>[
                  SettingsCardCodes.runbooks,
                  SettingsCardCodes.handbook,
                ],
              ),
              (fx.groups[1], <String>[SettingsCardCodes.deviceRisk]),
              (fx.groups[2], <String>[SettingsCardCodes.ruleChange]),
            ])
          <String>[
            for (final SettingsCard c in g.cards) ...<String>[
              c.code,
              if (c.code == SettingsCardCodes.contribution)
                SettingsCardCodes.ledgerEvent,
            ],
            ...more,
          ],
      ],
    );
    expect(fx.groups.length, 3);
    expect(
      vm.groups.map((SettingsGroup g) => g.tier).toList(),
      fx.groups.map((SettingsGroup g) => g.tier).toList(),
    );
    for (final SettingsGroup g in fx.groups) {
      for (final SettingsCard c in g.cards) {
        final SettingsCard ours = _card(vm, c.code);
        expect(ours.title, c.title, reason: c.code);
        expect(ours.route, c.route, reason: c.code);
      }
    }
    for (final String bare in <String>[
      SettingsCardCodes.general,
      SettingsCardCodes.accounts,
      SettingsCardCodes.devices,
      SettingsCardCodes.connections,
      SettingsCardCodes.calendar,
      SettingsCardCodes.backup,
      SettingsCardCodes.diagnostics,
      SettingsCardCodes.runbooks,
      SettingsCardCodes.handbook,
      SettingsCardCodes.deviceRisk,
      SettingsCardCodes.ledgerEvent,
    ]) {
      final SettingsCard c = _card(vm, bare);
      expect(c.statusLabel, isNull, reason: bare);
      expect(c.attentionText, isNull, reason: bare);
      expect(c.level, UiLevel.info, reason: bare);
    }
    expect(vm.groups.first.label, '일반');
  });

  test('🔴 본문이 하나도 없으면 링크 0 · 원천 있는 카드만(키 · 운용 · 월 납입 · 전략)', () {
    final SettingsHomeVm vm = _vm(hasBody: _none);
    expect(_codes(vm), <String>[
      SettingsCardCodes.credentials,
      SettingsCardCodes.operations,
      SettingsCardCodes.contribution,
      SettingsCardCodes.allocation,
    ]);
    expect(
      vm.groups
          .expand((SettingsGroup g) => g.cards)
          .map((SettingsCard c) => c.route),
      everyElement(isNull),
    );
  });

  // ── 🆕 R295(미결 283) — M5-9 규칙 변경 게이트로 가는 길 ─────────────────────

  bool onlyGate(String r) => r == AppRoutes.m5RuleChangeGate;

  SettingsCard gateCard(RuleChangeGateVm? g) => _card(
    _vm(ruleChange: g, hasBody: onlyGate),
    SettingsCardCodes.ruleChange,
  );

  test(
    '🔴 R295 — 본문이 등록되면 «규칙» 묶음 끝에 «규칙 변경 게이트» 카드(목적지 = M5-9) · 본문 없으면 부재',
    () {
      final SettingsHomeVm vm = _vm(ruleChange: _gate(), hasBody: onlyGate);
      final SettingsGroup rule = vm.groups.singleWhere(
        (SettingsGroup g) => g.tier == SettingTier.rule,
      );
      expect(rule.cards.map((SettingsCard c) => c.code), <String>[
        SettingsCardCodes.allocation,
        SettingsCardCodes.ruleChange,
      ]);
      expect(
        rule.cards.last,
        const SettingsCard(
          code: 'SET_RULE_CHANGE',
          title: '규칙 변경 화면',
          level: UiLevel.act,
          statusLabel: RuleChangeGateTexts.headlineFirst,
          attentionText: '1',
          route: AppRoutes.m5RuleChangeGate,
        ),
      );
      expect(
        _codes(_vm(ruleChange: _gate(), hasBody: _none)),
        isNot(contains(SettingsCardCodes.ruleChange)),
      );
    },
  );

  test(
    '🔴 R295 — 상태 한 줄 · 색 = 게이트 머리 그대로(한 생산자) · 배지 = 사람이 할 일이 있을 때만(act)',
    () {
      for (final (String what, RuleChangeGateVm g, String? badge)
          in <(String, RuleChangeGateVm, String?)>[
            ('첫 승인 요청 차례', _gate(), '1'),
            ('대기 중', _gate(open: <RuleChangeGateItem>[_asked(_now)]), null),
            (
              '냉각 끝 = 승인 차례',
              _gate(
                open: <RuleChangeGateItem>[
                  _asked(_now.subtract(kRuleChangeCooling)),
                ],
              ),
              '1',
            ),
            ('등재된 설정 없음(모의 시작 전)', _gate(current: null), null),
            ('승인된 설정', _gate(approved: 'cfg_now'), null),
            ('승인된 것과 다름', _gate(approved: 'cfg_old'), null),
          ]) {
        final SettingsCard c = gateCard(g);
        expect((c.statusLabel, c.level), (g.headline, g.level), reason: what);
        expect(c.attentionText, badge, reason: what);
        expect(c.route, AppRoutes.m5RuleChangeGate, reason: what);
      }
    },
  );

  test('🔴 R295 — 게이트를 읽지 못함 = WATCH 한 줄이지만 길은 남는다(카드가 사라지지 않는다)', () {
    expect(
      gateCard(null),
      const SettingsCard(
        code: 'SET_RULE_CHANGE',
        title: '규칙 변경 화면',
        level: UiLevel.watch,
        statusLabel: '규칙 변경 상태를 읽지 못했습니다',
        route: AppRoutes.m5RuleChangeGate,
      ),
    );
  });

  // ── 🆕 R301(미결 290) — 문서 · 점검으로 가는 길 셋 ─────────────────────────

  test('🔴 R301 — 본문이 등록된 것만 하나씩 선다: 런북 목록 · 핸드북 = «일반»(자물쇠 없음) · 기기 점검 = «운영» · 카드 꼴 그대로', () {
    for (final (String route, SettingTier tier, String label, SettingsCard want)
        in <(String, SettingTier, String, SettingsCard)>[
          (
            AppRoutes.opsRunbooks,
            SettingTier.general,
            '일반',
            const SettingsCard(
              code: 'SET_RUNBOOKS',
              title: '대응 절차 목록',
              level: UiLevel.info,
              route: AppRoutes.opsRunbooks,
            ),
          ),
          (
            AppRoutes.handbookIndex,
            SettingTier.general,
            '일반',
            const SettingsCard(
              code: 'SET_HANDBOOK',
              title: '핸드북',
              level: UiLevel.info,
              route: AppRoutes.handbookIndex,
            ),
          ),
          (
            AppRoutes.opsDeviceRisk,
            SettingTier.operational,
            '운영',
            const SettingsCard(
              code: 'SET_DEVICE_RISK',
              title: '기기 점검',
              level: UiLevel.info,
              route: AppRoutes.opsDeviceRisk,
            ),
          ),
        ]) {
      final SettingsHomeVm vm = _vm(hasBody: (String r) => r == route);
      final SettingsGroup g = vm.groups.singleWhere(
        (SettingsGroup g) => g.tier == tier,
      );
      expect(g.label, label, reason: route);
      expect(g.cards.last, want, reason: route);
      // 나머지 둘은 없다(등록된 본문만).
      expect(
        _codes(vm).where(
          <String>{
            SettingsCardCodes.runbooks,
            SettingsCardCodes.handbook,
            SettingsCardCodes.deviceRisk,
          }.contains,
        ),
        <String>[want.code],
        reason: route,
      );
    }
  });

  // ── 🆕 R393(미결 495) — 입출금 · 분배금 기록으로 가는 길 ───────────────────

  test('🔴 R393 — 입출금 · 분배금 기록 = «운영» · 월 납입 바로 뒤 · 본문이 있을 때만', () {
    final SettingsHomeVm vm = _vm(
      hasBody: (String r) =>
          r == AppRoutes.settingsContribution || r == AppRoutes.ledgerEvent,
    );
    final SettingsGroup g = vm.groups.singleWhere(
      (SettingsGroup g) => g.tier == SettingTier.operational,
    );
    final List<String> codes = <String>[
      for (final SettingsCard c in g.cards) c.code,
    ];
    expect(
      codes.indexOf(SettingsCardCodes.ledgerEvent),
      codes.indexOf(SettingsCardCodes.contribution) + 1,
    );
    expect(
      g.cards.last,
      const SettingsCard(
        code: 'SET_LEDGER_EVENT',
        title: '입출금 · 분배금 기록',
        level: UiLevel.info,
        route: AppRoutes.ledgerEvent,
      ),
    );
    expect(
      _codes(_vm(hasBody: (String r) => r == AppRoutes.settingsContribution)),
      isNot(contains(SettingsCardCodes.ledgerEvent)),
    );
  });

  test('🔴 R301 — 문서 길은 첫 묶음이다(장애 때 더보기를 열면 맨 위 · 잠금 묶음 아래로 밀리지 않는다)', () {
    final SettingsHomeVm vm = _vm(
      hasBody: (String r) =>
          r == AppRoutes.opsRunbooks || r == AppRoutes.handbookIndex,
    );
    expect(vm.groups.first.tier, SettingTier.general);
    expect(vm.groups.first.cards.map((SettingsCard c) => c.title), <String>[
      '대응 절차 목록',
      '핸드북',
    ]);
  });

  test('🔴 R301 — 키 목록을 읽지 못함 = 키 카드 한 줄만 WATCH(«미등록» 0 · 배지 0 · 길은 남는다) · 나머지 카드는 그대로', () {
    final SettingsHomeVm broken = _vm(credsGiven: false, hasBody: _all);
    expect(
      _card(broken, SettingsCardCodes.credentials),
      const SettingsCard(
        code: 'SET_CREDENTIALS',
        title: '증권사 키',
        level: UiLevel.watch,
        statusLabel: '증권사 키 상태를 읽지 못했습니다',
        route: AppRoutes.settingsCredentials,
      ),
    );
    final SettingsHomeVm fine = _vm(hasBody: _all);
    expect(_codes(broken), _codes(fine));
    for (final String code in _codes(
      fine,
    ).where((String c) => c != SettingsCardCodes.credentials)) {
      expect(_card(broken, code), _card(fine, code), reason: code);
    }
    // 본문이 없어도 읽지 못했다는 줄은 남는다(링크만 없다).
    expect(
      settingsCredentialsCardOf(null, route: null),
      const SettingsCard(
        code: 'SET_CREDENTIALS',
        title: '증권사 키',
        level: UiLevel.watch,
        statusLabel: '증권사 키 상태를 읽지 못했습니다',
      ),
    );
  });

  test('🔴 월 납입 원천 없음 = 본문 없으면 카드 부재 · 본문 있으면 상태 줄 없는 카드', () {
    expect(
      _codes(_vm(contributionGiven: false)),
      isNot(contains(SettingsCardCodes.contribution)),
    );
    expect(
      _card(
        _vm(contributionGiven: false, hasBody: _all),
        SettingsCardCodes.contribution,
      ),
      const SettingsCard(
        code: 'SET_CONTRIBUTION',
        title: '월 납입',
        level: UiLevel.info,
        route: AppRoutes.settingsContribution,
      ),
    );
  });

  test('🔴 운영 설정을 못 읽음 = 전략 카드 WATCH «운영 설정을 읽지 못했습니다»(P0S 를 지어내지 않는다)', () {
    final SettingsCard c = _card(
      _vm(config: false),
      SettingsCardCodes.allocation,
    );
    expect(c.level, UiLevel.watch);
    expect(c.statusLabel, '운영 설정을 읽지 못했습니다');
  });

  test('🔴 키 카드 — 미등록(모의 = 필수) ACT · 배지 1 · 실패 ACT · 기록 없음 WATCH(배지 없음)', () {
    final SettingsCard missing = _card(
      _vm(creds: _creds(stored: false, last: null)),
      SettingsCardCodes.credentials,
    );
    expect(missing.statusLabel, '모의투자 미등록');
    expect(missing.level, UiLevel.act);
    expect(missing.attentionText, '1');
    final SettingsCard failed = _card(
      _vm(creds: _creds(last: StepState.failed)),
      SettingsCardCodes.credentials,
    );
    expect(failed.statusLabel, '모의투자 검증 실패');
    expect(failed.level, UiLevel.act);
    expect(failed.attentionText, '1');
    final SettingsCard unknown = _card(
      _vm(creds: _creds(last: null)),
      SettingsCardCodes.credentials,
    );
    expect(unknown.statusLabel, '모의투자 검증 기록 없음');
    expect(unknown.level, UiLevel.watch);
    expect(unknown.attentionText, isNull);
    // 실전 = 모의 키 «선택» → 미등록은 INFO(경고 아님).
    final SettingsCard optional = _card(
      _vm(
        run: RunMode.live,
        creds: _creds(stored: false, last: null, run: RunMode.live),
      ),
      SettingsCardCodes.credentials,
    );
    expect(optional.level, UiLevel.info);
    expect(optional.attentionText, isNull);
  });

  test('🔴 키 카드 — 여러 벌 = 확인 필요 수 · 색 = 가장 나쁜 카드(INFO < OK < WATCH < ACT < BLOCKED) · 0벌', () {
    final CredentialCardVm ok = _creds().cards.single;
    CredentialListVm list(List<UiLevel> levels) => _creds().copyWith(
      cards: <CredentialCardVm>[
        for (final UiLevel l in levels) ok.copyWith(level: l),
      ],
    );
    SettingsCard of(List<UiLevel> levels) =>
        settingsCredentialsCardOf(list(levels), route: null)!;
    expect(of(<UiLevel>[UiLevel.ok, UiLevel.act]).statusLabel, '2벌 중 1벌 확인 필요');
    expect(of(<UiLevel>[UiLevel.ok, UiLevel.act]).level, UiLevel.act);
    expect(of(<UiLevel>[UiLevel.ok, UiLevel.act]).attentionText, '1');
    expect(of(<UiLevel>[UiLevel.blocked, UiLevel.act]).level, UiLevel.blocked);
    expect(of(<UiLevel>[UiLevel.blocked, UiLevel.act]).attentionText, '2');
    expect(of(<UiLevel>[UiLevel.ok, UiLevel.info]).statusLabel, '2벌 모두 확인됨');
    expect(of(<UiLevel>[UiLevel.ok, UiLevel.info]).level, UiLevel.ok);
    expect(of(<UiLevel>[UiLevel.info, UiLevel.ok]).level, UiLevel.ok);
    expect(of(<UiLevel>[UiLevel.ok, UiLevel.watch]).level, UiLevel.watch);
    expect(of(<UiLevel>[UiLevel.ok, UiLevel.watch]).attentionText, isNull);
    expect(of(<UiLevel>[UiLevel.watch, UiLevel.ok]).level, UiLevel.watch);
    expect(of(<UiLevel>[UiLevel.act, UiLevel.watch]).level, UiLevel.act);
    expect(settingsCredentialsCardOf(list(<UiLevel>[]), route: null), isNull);
    expect(
      settingsCredentialsCardOf(
        list(<UiLevel>[]),
        route: AppRoutes.settingsCredentials,
      ),
      const SettingsCard(
        code: 'SET_CREDENTIALS',
        title: '증권사 키',
        level: UiLevel.info,
        route: AppRoutes.settingsCredentials,
      ),
    );
  });

  test('🔴 운용 관리 한 줄 = 모의/실전 · 운영 방식', () {
    expect(
      settingsOperationsLabelOf(RunMode.simBroker, OperatingMode.advisory),
      '모의 · 투자 안내',
    );
    expect(
      settingsOperationsLabelOf(
        RunMode.live,
        OperatingMode.autoTrade,
        observing: false,
      ),
      '실전 · 자동 주문 중',
    );
    expect(
      _card(
        _vm(run: RunMode.live, op: OperatingMode.advisory),
        SettingsCardCodes.operations,
      ).statusLabel,
      '실전 · 투자 안내',
    );
  });

  test('기준 시각 = 지금 · 26시간 · KST 글자', () {
    final AsOf a = _vm().asOf;
    expect(a.observedAt, _now);
    expect(a.tradeDate, const TradeDate('2026-08-31'));
    expect(a.source, AsOfSource.localSqlite);
    expect(a.staleAfter, const Duration(hours: 26));
    expect(a.label, '설정 기준 2026-08-31 09:00');
    expect(kSettingsHomeStaleAfter, const Duration(seconds: 93600));
  });

  test('표본과 같은 꼴 — VM · 묶음 · 카드 · 칩 JSON 키가 `settings_home` 과 같다(글자는 엔진)', () {
    final Map<String, Object?> fx = _row('settings_home');
    final Map<String, Object?> ours = jsonDecode(
      jsonEncode(_vm(hasBody: _all).toJson()),
    ) as Map<String, Object?>;
    expect(ours.keys.toSet(), fx.keys.toSet());
    Map<String, Object?> first(Map<String, Object?> m, String k) =>
        (m[k]! as List<Object?>).first! as Map<String, Object?>;
    expect(
      first(ours, 'groups').keys.toSet(),
      first(fx, 'groups').keys.toSet(),
    );
    expect(
      first(first(ours, 'groups'), 'cards').keys.toSet(),
      first(first(fx, 'groups'), 'cards').keys.toSet(),
    );
    expect(
      (ours['status_chip']! as Map<String, Object?>).keys.toSet(),
      (fx['status_chip']! as Map<String, Object?>).keys.toSet(),
    );
  });

  test('🆕 R196 — 키 카드 여러 벌: 확인 필요 0 이어도 미등록이 있으면 «n벌 중 k벌 미등록»(SIM 실전 · ISA = INFO · 색 = 가장 나쁜 카드)', () {
    final CredentialListVm list = credentialListVmOf(
      runMode: RunMode.simInternal,
      paper: PaperCredentialFacts(
        stored: true,
        lastState: StepState.verified,
        lastAtUtc: DateTime.utc(2026, 12, 21),
      ),
      nowUtc: DateTime.utc(2026, 12, 22),
      live: const <LiveCredentialFacts>[
        LiveCredentialFacts(kind: CredentialKindCodes.kisLive, stored: false),
        LiveCredentialFacts(kind: CredentialKindCodes.kisIsa, stored: false),
      ],
    );
    final SettingsCard? c = settingsCredentialsCardOf(
      list,
      route: AppRoutes.settingsCredentials,
    );
    expect(
      (c?.statusLabel, c?.level, c?.attentionText),
      ('3벌 중 2벌 미등록', UiLevel.ok, null),
    );
  });
}
