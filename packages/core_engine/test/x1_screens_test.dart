// 🆕 E16j-b — X1 기기 이전 화면 VM · 결과 글자(01 §42 K267~K273 · 미결 218 ⓐ · 표본 `x1/*`).
//
// 🔵 잡는 것: ① 옛 폰 차례(기기 id → 모의 → 안내 → 깨짐 → 시작 전 D-03 ⇔ 시작 동작 → 9행) ② 행 = `X1StepCodes.ordered` 차례 ·
//    행 동작 `step` = 행 코드 · 그만두기 = DEMOTED 앞만 ③ 🔴 열린 단계 = 1~3 · 4단계 행 = 막힘 문장 + 그만두기만(진행 동작 0)
//    ④ 미체결 막힘 = 줄 · 코드 · 그만두기만 ⑤ 잠김 = 동작 0 ⑥ 새 폰 = 복구 없음 막힘 문장 · 슬롯 · 시작 0 · RECOVERY_FULL = 링크
//    · 단계 5행 차례 · 게이트 카드 ⑦ 결과 글자 = 표본 문장(«(합성)» 뺀 것) ⑧ 숫자 칸 · 카운트다운 0(관찰 = n/m 글자).
import 'dart:convert';
import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';

final DateTime _now = DateTime.utc(2026, 11, 21, 3); // 한국 12:00
const String _run = 'mig-20261121-1';

Map<String, Object?> _fixtureRow(String name) {
  final Map<String, Object?> j = jsonDecode(
    File('../domain_contracts/fixtures/x1/$name.json').readAsStringSync(),
  ) as Map<String, Object?>;
  return (j['rows']! as List<Object?>).first! as Map<String, Object?>;
}

String _plain(Object? s) => (s! as String).replaceFirst('(합성) ', '');

PlanProgress _progress(List<(PlanStep, MigrationStepState)> rows) =>
    planProgressOf(_run, <MigrationStepRow>[
      for (final (PlanStep s, MigrationStepState st) in rows)
        MigrationStepRow(
          runId: _run,
          step: s.wire,
          state: st.wire,
          atUtc: _now,
        ),
    ]);

List<(PlanStep, MigrationStepState)> _doneThrough(PlanStep last) =>
    <(PlanStep, MigrationStepState)>[
      for (final PlanStep s in PlanStep.values.take(
        last.index + 1,
      )) ...<(PlanStep, MigrationStepState)>[
        (s, MigrationStepState.entered),
        (s, MigrationStepState.done),
      ],
    ];

const PlanStepFacts _clean = PlanStepFacts(
  openOrders: 0,
  unknownOrders: 0,
  reconMismatches: 0,
  currentChainHash: 'c',
);

X1PlanWizardFacts _plan({
  RunMode runMode = RunMode.live,
  OperatingMode op = OperatingMode.autoTrade,
  bool device = true,
  bool broken = false,
  PlanProgress? progress,
  PlanStepFacts facts = _clean,
  DateTime? window,
  String? locked,
  X1TicketFacts? ticket,
}) => X1PlanWizardFacts(
  runMode: runMode,
  operatingMode: op,
  deviceKnown: device,
  nowUtc: _now,
  journalBroken: broken,
  runId: progress == null ? null : _run,
  progress: progress,
  stepFacts: facts,
  windowOpenedAtUtc: window,
  lockedLabel: locked,
  ticket: ticket,
);

/// 🔴 C-67 ⑤ — 행 동작의 `step` = 그 행 코드 · `run_id` = 저널.
void _argsMatchRows(List<X1StepRow> rows) {
  for (final X1StepRow r in rows) {
    for (final SafetyActionCall a in r.actions) {
      expect(a.args['step'], r.code, reason: '${r.code} ${a.id}');
      expect(a.args['run_id'], _run);
    }
  }
}

List<SafetyActionCall> _allActions(X1PlanWizardVm vm) => <SafetyActionCall>[
  ?vm.startAction,
  for (final X1StepRow r in vm.rows) ...r.actions,
];

final BackupManifest _manifest = BackupManifest(
  sha256: 'a' * 64,
  chainHash: '3f9a1c07${'0' * 56}',
  authoredDate: '2026-08-31',
  schemaVersion: 7,
  hashFormatVersion: 2,
  operatorEpoch: 4,
  writerDeviceId: 'dev-old',
);

MigrationGateVerdict _gate(MigrationGateFacts f, {int days = 2}) =>
    migrationGateOf(
      f,
      kind: MigrationKind.plan,
      config: MigrationObservationConfig(
        planTradingDays: days,
        emergencyTradingDays: 5,
      ),
    );

MigrationGateFacts _gf({
  bool? golden = true,
  int observed = 0,
  bool checklist = false,
  bool bio = false,
}) => MigrationGateFacts(
  goldenPassed: golden,
  reconMismatches: 0,
  unknownOrders: 0,
  openOrders: 0,
  observedTradingDays: observed,
  checklistConfirmed: checklist,
  biometricConfirmed: bio,
);

void main() {
  test('🆕 R367 — 재발급 칸 글자 = 항목마다 다른 안내 · 버튼 이름을 그대로 가리킨다 · 하십시오체 · 줄표 0', () {
    final List<ReissueItem> secret = ReissueItem.values
        .where((ReissueItem i) => i.hasSecret)
        .toList();
    final List<String> guides = <String>[
      for (final ReissueItem i in secret) X1ScreenTexts.reissueStoreGuide(i),
    ];
    expect(guides.toSet(), hasLength(secret.length));
    for (final String g in guides) {
      expect(g, contains('«${X1ScreenTexts.reissueStoreButton}»'));
    }
    expect(
      X1ScreenTexts.reissueStored,
      contains('«${X1ScreenTexts.reissueRecord}»'),
    );
    for (final String s in <String>[
      ...guides,
      X1ScreenTexts.reissueStored,
      X1ScreenTexts.reissueIncomplete,
      X1ScreenTexts.reissueUnfinished,
    ]) {
      expect(s, endsWith('.'));
      expect(s, isNot(contains('—')));
      expect(RegExp(r'(니다|세요)\.$').hasMatch(s), isTrue, reason: s);
    }
  });

  group('옛 폰 — 차례 · 시작 전', () {
    test('기기 id 없음 → 모의 → 안내 → 깨짐 = 행 0 · 동작 0 · 코드', () {
      final List<(X1PlanWizardFacts, String?, UiLevel)> cases =
          <(X1PlanWizardFacts, String?, UiLevel)>[
            (
              _plan(device: false, runMode: RunMode.simInternal),
              null,
              UiLevel.blocked,
            ),
            (
              _plan(runMode: RunMode.simInternal),
              X1StartResultCodes.liveOnly,
              UiLevel.info,
            ),
            (
              _plan(op: OperatingMode.advisory),
              X1StartResultCodes.advisoryPending,
              UiLevel.info,
            ),
            (
              _plan(broken: true),
              X1BootRefusalCodes.journalBroken,
              UiLevel.blocked,
            ),
          ];
      for (final (X1PlanWizardFacts f, String? code, UiLevel level) in cases) {
        final X1PlanWizardVm vm = x1PlanWizardVmOf(f);
        expect(vm.reasonCode, code);
        expect(vm.level, level);
        expect(vm.rows, isEmpty);
        expect(vm.d03Card, isNull);
        expect(_allActions(vm), isEmpty);
      }
      expect(
        x1PlanWizardVmOf(_plan(runMode: RunMode.simInternal)).headline,
        _plain(_fixtureRow('plan_wizard_live_only')['headline']),
      );
    });

    test('🔴 시작 전 = D-03 한 장 ⇔ 시작 동작 `{}` · 행 0 · 표본 글자 · 중단된 이전도 같다', () {
      for (final PlanProgress? p in <PlanProgress?>[
        null,
        _progress(<(PlanStep, MigrationStepState)>[
          (PlanStep.freeze, MigrationStepState.entered),
          (PlanStep.freeze, MigrationStepState.failed),
        ]),
      ]) {
        final X1PlanWizardVm vm = x1PlanWizardVmOf(_plan(progress: p));
        final Map<String, Object?> fx = _fixtureRow('plan_wizard_d03');
        expect(vm.headline, _plain(fx['headline']));
        expect(vm.d03Card, kX1D03Card);
        expect(
          vm.d03Card!.toJson(),
          EmergencyCardVm.fromJson(fx['d03_card']! as Map<String, Object?>)
              .toJson(),
        );
        expect(vm.startAction?.id, SafetyActionId.x1PlanStart);
        expect(vm.startAction?.args, isEmpty);
        expect(
          vm.startAction?.label,
          _plain((fx['start_action']! as Map<String, Object?>)['label']),
        );
        expect(vm.rows, isEmpty);
      }
    });

    test('잠김 = 시작 동작 0 · 카드 그대로', () {
      final X1PlanWizardVm vm = x1PlanWizardVmOf(_plan(locked: '잠김'));
      expect(vm.d03Card, isNotNull);
      expect(vm.startAction, isNull);
      expect(vm.lockedLabel, '잠김');
    });
  });

  group('옛 폰 — 단계 9행', () {
    test('🔴 FREEZE 들어감 = 9행 차례 · 지금 = 진행 + 그만두기(step = 행 코드) · 나머지 대기', () {
      final X1PlanWizardVm vm = x1PlanWizardVmOf(
        _plan(
          progress: _progress(<(PlanStep, MigrationStepState)>[
            (PlanStep.freeze, MigrationStepState.entered),
          ]),
        ),
      );
      expect(<String>[
        for (final X1StepRow r in vm.rows) r.code,
      ], X1StepCodes.ordered);
      expect(vm.headline, X1ScreenTexts.inProgress);
      _argsMatchRows(vm.rows);
      final X1StepRow f = vm.rows.first;
      expect(f.stateLabel, X1ScreenTexts.stateTurn);
      expect(
        <SafetyActionId>[for (final SafetyActionCall a in f.actions) a.id],
        <SafetyActionId>[SafetyActionId.x1PlanStep, SafetyActionId.x1PlanAbort],
      );
      for (final SafetyActionCall a in f.actions) {
        expect(a.args, <String, String>{'run_id': _run, 'step': 'FREEZE'});
      }
      for (final X1StepRow r in vm.rows.skip(1)) {
        expect(r.stateLabel, X1ScreenTexts.stateWaiting);
        expect(r.actions, isEmpty);
      }
      expect(vm.rows.first.title, '1 주문 멈춤');
      expect(vm.rows.last.title, '9 이전 QR 발급');
    });

    test('🔴 미체결 막힘 = 머리 · 줄 · 코드 = 표본(plan_wizard_blocked) · 동작 = 그만두기만', () {
      final X1PlanWizardVm vm = x1PlanWizardVmOf(
        _plan(
          progress: _progress(_doneThrough(PlanStep.freeze)),
          facts: const PlanStepFacts(
            openOrders: 1,
            unknownOrders: 0,
            reconMismatches: 0,
            currentChainHash: 'c',
          ),
          window: DateTime.utc(2026, 8, 31, 9),
        ),
      );
      final Map<String, Object?> fx = _fixtureRow('plan_wizard_blocked');
      expect(vm.headline, _plain(fx['headline']));
      expect(vm.reasonCode, X1StepBlockCodes.openOrders);
      expect(vm.level, UiLevel.blocked);
      expect(vm.windowText, _plain(fx['window_text']));
      final X1StepRow row = vm.rows[1];
      final Map<String, Object?> fr =
          (fx['rows']! as List<Object?>)[1]! as Map<String, Object?>;
      expect(row.title, _plain(fr['title']));
      expect(row.stateLabel, _plain(fr['state_label']));
      expect(row.lines, <String>[
        _plain((fr['lines']! as List<Object?>).single),
      ]);
      expect(row.blockCode, X1StepBlockCodes.openOrders);
      _argsMatchRows(vm.rows);
      expect(row.actions.single.id, SafetyActionId.x1PlanAbort);
      expect(
        row.actions.single.label,
        _plain(
          ((fr['actions']! as List<Object?>).single!
              as Map<String, Object?>)['label'],
        ),
      );
      expect(
        vm.rows[0].stateLabel,
        _plain(
          ((fx['rows']! as List<Object?>).first!
              as Map<String, Object?>)['state_label'],
        ),
      );
    });

    test('UNKNOWN · 대사 막힘 = 각자 코드 · 줄', () {
      final PlanProgress p = _progress(_doneThrough(PlanStep.freeze));
      final X1PlanWizardVm u = x1PlanWizardVmOf(
        _plan(
          progress: p,
          facts: const PlanStepFacts(
            openOrders: 0,
            unknownOrders: 2,
            reconMismatches: 0,
            currentChainHash: 'c',
          ),
        ),
      );
      expect(u.reasonCode, X1StepBlockCodes.unknownOrders);
      expect(u.rows[1].lines, <String>[X1ScreenTexts.unknownOrdersLine(2)]);
      final X1PlanWizardVm r = x1PlanWizardVmOf(
        _plan(
          progress: _progress(_doneThrough(PlanStep.ordersCleared)),
          facts: const PlanStepFacts(
            openOrders: 0,
            unknownOrders: 0,
            reconMismatches: 1,
            currentChainHash: 'c',
          ),
        ),
      );
      expect(r.reasonCode, X1StepBlockCodes.reconNotZero);
      expect(r.rows[2].blockCode, X1StepBlockCodes.reconNotZero);
    });

    test('🔴 1~3 끝 = 4단계 행 막힘 문장 + 그만두기만(진행 0) · 머리 = 닫힘 · 백업 없음은 막음 아님', () {
      expect(kX1PlanOpenThrough, PlanStep.reconZero);
      expect(x1PlanStepOpen(PlanStep.reconZero), isTrue);
      expect(x1PlanStepOpen(PlanStep.backupChecksum), isFalse);
      final X1PlanWizardVm vm = x1PlanWizardVmOf(
        _plan(progress: _progress(_doneThrough(PlanStep.reconZero))),
      );
      _argsMatchRows(vm.rows);
      expect(vm.headline, X1ScreenTexts.closedHeadline);
      expect(vm.level, UiLevel.blocked);
      expect(vm.reasonCode, isNull);
      final X1StepRow b = vm.rows[3];
      expect(b.code, X1StepCodes.backupChecksum);
      expect(b.stateLabel, X1ScreenTexts.stateBlocked);
      expect(b.lines, <String>[X1ScreenTexts.closedLine]);
      expect(b.blockCode, isNull);
      expect(
        <SafetyActionId>[for (final SafetyActionCall a in b.actions) a.id],
        <SafetyActionId>[SafetyActionId.x1PlanAbort],
      );
      for (final X1StepRow r in vm.rows.take(3)) {
        expect(r.stateLabel, X1ScreenTexts.stateDone);
        expect(r.actions, isEmpty);
      }
    });

    test(
      '🔴 DEMOTED 뒤(다른 길로 넘은 저널) = 되돌리기 0 · DEMOTED 줄 · 유예 경고 · 닫힌 단계 = 동작 0',
      () {
        final X1PlanWizardVm vm = x1PlanWizardVmOf(
          _plan(progress: _progress(_doneThrough(PlanStep.demoted))),
        );
        final Map<String, Object?> fx = _fixtureRow('plan_wizard_demoted');
        expect(vm.headline, _plain(fx['headline']));
        expect(vm.rows[4].lines, <String>[X1ScreenTexts.noReturn]);
        expect(
          vm.rows[4].lines.single,
          _plain(
            (((fx['rows']! as List<Object?>)[4]!
                        as Map<String, Object?>)['lines']!
                    as List<Object?>)
                .single,
          ),
        );
        expect(vm.warningLines, <String>[X1ScreenTexts.graceLine]);
        expect(
          _allActions(
            vm,
          ).where((SafetyActionCall a) => a.id == SafetyActionId.x1PlanAbort),
          isEmpty,
        );
        expect(vm.rows[5].actions, isEmpty, reason: '키 삭제 = 아직 닫힘');
      },
    );

    test('잠김 = 행 동작 0', () {
      final X1PlanWizardVm vm = x1PlanWizardVmOf(
        _plan(progress: _progress(_doneThrough(PlanStep.freeze)), locked: '잠김'),
      );
      expect(_allActions(vm), isEmpty);
    });

    test('끝 = 티켓 카드(만료 절대 시각 · 체인 8자 · 페이로드 0) · 동작 0', () {
      final X1PlanWizardVm vm = x1PlanWizardVmOf(
        _plan(
          progress: _progress(_doneThrough(PlanStep.ticketIssued)),
          ticket: X1TicketFacts(
            expiresAtUtc: DateTime.utc(2026, 8, 31, 9, 45),
            backupAuthoredDate: '08-31 18:00',
            chainHash: '3f9a1c07${'e' * 56}',
          ),
        ),
      );
      final Map<String, Object?> fx = _fixtureRow('plan_wizard_ticket');
      final Map<String, Object?> ft = fx['ticket']! as Map<String, Object?>;
      expect(vm.headline, _plain(fx['headline']));
      expect(vm.ticket?.headline, _plain(ft['headline']));
      expect(vm.ticket?.ticketSlotId, X1SlotIds.ticketQrDisplay);
      expect(vm.ticket?.expiresText, _plain(ft['expires_text']));
      expect(vm.ticket?.lines, <String>[
        _plain((ft['lines']! as List<Object?>).single),
      ]);
      expect(_allActions(vm), isEmpty);
    });
  });

  group('🆕 D9f2a 새 폰 받기 준비', () {
    test('🔴 받기 조립 있음 · 복구 없음 · live 없음 = 스캔 칸 · 시작 동작 0 · 고지', () {
      final X1RecoveryVm vm = x1RecoveryVmOf(
        X1RecoveryFacts(
          routeKind: MigrationKind.plan,
          nowUtc: _now,
          planReceiveRunnable: true,
        ),
      );
      expect(vm.headline, X1ScreenTexts.planReceive);
      expect(vm.level, UiLevel.act);
      expect(vm.reasonCode, isNull);
      expect(vm.kindLabel, X1ScreenTexts.planKind);
      expect(vm.scanSlotId, X1SlotIds.ticketQrScan);
      expect(vm.startAction, isNull);
      expect(vm.recoveryCodeSlotId, isNull);
      expect(vm.reissue, isEmpty);
      expect(vm.steps, isEmpty);
      expect(vm.restore, isNull);
      expect(vm.noticeText, X1ScreenTexts.planReceiveNotice);
    });

    test('🔴 받기 거부 글자 = 일반 문장 아님 · 전송 실패만 다시 가능 · 지역 코드 셋', () {
      expect(X1ReceiveLocalCodes.values, <String>{
        'X1_TICKET_UNREADABLE',
        'X1_TICKET_BACKUP_MISMATCH',
        'X1_BACKUP_FETCH_FAILED',
      });
      final String plain = X1ScreenTexts.rejected('NOT_A_CODE');
      for (final String c in <String>{
        ...X1ReceiveLocalCodes.values,
        ...LeaseHandoverResultCodes.values,
        X1RestoreResultCodes.shaMismatch,
        X1RestoreResultCodes.manifestMismatch,
        BackupResultCodes.unreadable,
        BackupResultCodes.sqliteIntegrity,
        BackupResultCodes.chainInvalid,
        BackupResultCodes.schemaSkew,
      }) {
        final SafetyActionResult r = x1ActionResultOf(
          id: SafetyActionId.x1RecoveryStep,
          actionRunId: 'x1-receive',
          code: c,
        );
        expect(r.headline, isNot(plain), reason: c);
        expect(r.level, UiLevel.blocked, reason: c);
        expect(
          r.retryable,
          c == X1ReceiveLocalCodes.backupFetchFailed,
          reason: c,
        );
      }
      expect(
        X1ScreenTexts.rejected(LeaseHandoverResultCodes.ticketExpired),
        isNot(X1ScreenTexts.rejected(LeaseHandoverResultCodes.ticketInvalid)),
      );
      expect(
        X1ScreenTexts.rejected(LeaseHandoverResultCodes.ticketRequired),
        X1ScreenTexts.rejected(LeaseHandoverResultCodes.ticketInvalid),
      );
    });

    test('🔴 잠김 = 스캔 칸 0(머리 그대로)', () {
      final X1RecoveryVm vm = x1RecoveryVmOf(
        X1RecoveryFacts(
          routeKind: MigrationKind.plan,
          nowUtc: _now,
          planReceiveRunnable: true,
          lockedLabel: '잠김',
        ),
      );
      expect(vm.headline, X1ScreenTexts.planReceive);
      expect(vm.scanSlotId, isNull);
      expect(vm.lockedLabel, '잠김');
    });

    test('🔴 이 폰에 live 원장이 이미 있음 = X1_LIVE_EXISTS · 칸 0', () {
      final X1RecoveryVm vm = x1RecoveryVmOf(
        X1RecoveryFacts(
          routeKind: MigrationKind.plan,
          nowUtc: _now,
          planReceiveRunnable: true,
          liveExists: true,
        ),
      );
      expect(vm.reasonCode, X1RestoreResultCodes.liveExists);
      expect(vm.level, UiLevel.blocked);
      expect(
        vm.headline,
        X1ScreenTexts.rejected(X1RestoreResultCodes.liveExists),
      );
      expect(vm.scanSlotId, isNull);
      expect(vm.noticeText, isNull);
    });

    test('받기 조립 없음 = 막힘 문장 그대로 · 비상 갈래 · 복구 있음 = 받기 준비 아님', () {
      expect(
        x1RecoveryVmOf(
          X1RecoveryFacts(
            routeKind: MigrationKind.plan,
            nowUtc: _now,
            liveExists: true,
          ),
        ).headline,
        X1ScreenTexts.planBlocked,
      );
      final X1RecoveryVm e = x1RecoveryVmOf(
        X1RecoveryFacts(
          routeKind: MigrationKind.emergency,
          nowUtc: _now,
          planReceiveRunnable: true,
        ),
      );
      expect(e.headline, X1ScreenTexts.emergencyBlocked);
      expect(e.scanSlotId, isNull);
      final X1RecoveryVm withRun = x1RecoveryVmOf(
        X1RecoveryFacts(
          routeKind: MigrationKind.plan,
          nowUtc: _now,
          planReceiveRunnable: true,
          liveExists: true,
          run: X1RecoveryRunFacts(
            runId: _run,
            kind: MigrationKind.plan,
            manifest: _manifest,
            gapRebuilt: false,
          ),
        ),
      );
      expect(withRun.headline, isNot(X1ScreenTexts.planReceive));
      expect(withRun.scanSlotId, isNull);
      expect(withRun.restore, isNotNull);
    });

    // 🆕 D9f2b2b(R349 · 01 §8 미결 374 ⓒ · 307) — 받기 스캔 칸 글자(운영 앱 플랫폼 칸 · 사실 문장).
    test('🔴 스캔 칸 글자 — 표식 못 씀 = 서버 · 원장 바뀐 것 없음 · 끝나지 않음 = 같은 QR 다시 · 307 = 연결 확인 · 그만둠 = 받은 것 0', () {
      expect(X1ScreenTexts.receiveMarkerFailed, contains('서버와 장부는 바뀌지 않았습니다'));
      expect(X1ScreenTexts.receiveMarkerFailed, contains('받지 않았습니다'));
      // 클레임 뒤일 수 있다 — «바뀐 것 없음» 을 말하지 않고 같은 QR 로 잇는다(서버 «같은 기기» 갈래).
      expect(X1ScreenTexts.receiveUnfinished, contains('같은 QR'));
      expect(X1ScreenTexts.receiveUnfinished, isNot(contains('바뀐 것')));
      expect(X1ScreenTexts.receiveNoGithub, contains('받지 않았습니다'));
      expect(X1ScreenTexts.receiveGithubConnectButton, '연결 확인');
      expect(
        X1ScreenTexts.receiveGithubFirst,
        contains('«${X1ScreenTexts.receiveGithubConnectButton}»'),
      );
      expect(X1ScreenTexts.receiveGithubFirst, contains('Fine-grained'));
      expect(X1ScreenTexts.scanCanceled, contains('바뀐 내용은 없습니다'));
      expect(X1ScreenTexts.scanUnavailable, contains('다시 누르세요'));
      expect(X1ScreenTexts.scanButton, contains('QR'));
    });

    // 🆕 D9f2b2a(R348 · 01 §8 미결 374 ⓔ) — 받다 꺼짐 = 이 폰 받기가 클레임 앞까지 갔고(표식) 놓은 live 는 있는데 복구 행 0.
    test('🔴 live 있음 ∧ 받기 표식 = 받다 꺼짐 머리 · 비상 이전 안내 고지 · 같은 코드 · 칸 0(놓은 원장을 지우는 길 0)', () {
      final X1RecoveryVm vm = x1RecoveryVmOf(
        X1RecoveryFacts(
          routeKind: MigrationKind.plan,
          nowUtc: _now,
          planReceiveRunnable: true,
          liveExists: true,
          planReceiveClaimed: true,
        ),
      );
      expect(vm.headline, X1ScreenTexts.planReceiveInterrupted);
      expect(vm.noticeText, X1ScreenTexts.planReceiveInterruptedNotice);
      expect(vm.reasonCode, X1RestoreResultCodes.liveExists);
      expect(vm.level, UiLevel.blocked);
      expect(vm.scanSlotId, isNull);
      expect(vm.startAction, isNull);
      expect(vm.recoveryCodeSlotId, isNull);
      expect(vm.steps, isEmpty);
      expect(vm.restore, isNull);
      // 🔴 «같은 QR 다시»는 안내하지 않는다(앱 데이터를 지우면 기기 id 가 바뀐다) — 비상 이전으로.
      expect(X1ScreenTexts.planReceiveInterruptedNotice, contains('비상 이전'));
      expect(X1ScreenTexts.planReceiveInterruptedNotice, isNot(contains('QR')));
    });

    test(
      '받기 표식이 있어도 live 없음 = 스캔 칸 그대로 · 복구 있음 · 조립 없음 · 비상 갈래 = 표식을 보지 않는다',
      () {
        final X1RecoveryVm scan = x1RecoveryVmOf(
          X1RecoveryFacts(
            routeKind: MigrationKind.plan,
            nowUtc: _now,
            planReceiveRunnable: true,
            planReceiveClaimed: true,
          ),
        );
        expect(scan.headline, X1ScreenTexts.planReceive);
        expect(scan.scanSlotId, X1SlotIds.ticketQrScan);
        expect(scan.noticeText, X1ScreenTexts.planReceiveNotice);
        X1RecoveryVm without(X1RecoveryFacts Function(bool) f) {
          final X1RecoveryVm a = x1RecoveryVmOf(f(false));
          final X1RecoveryVm b = x1RecoveryVmOf(f(true));
          expect(b, a);
          return b;
        }

        final X1RecoveryVm run = without(
          (bool c) => X1RecoveryFacts(
            routeKind: MigrationKind.plan,
            nowUtc: _now,
            planReceiveRunnable: true,
            liveExists: true,
            planReceiveClaimed: c,
            run: X1RecoveryRunFacts(
              runId: _run,
              kind: MigrationKind.plan,
              manifest: _manifest,
              gapRebuilt: false,
            ),
          ),
        );
        expect(run.restore, isNotNull);
        expect(
          without(
            (bool c) => X1RecoveryFacts(
              routeKind: MigrationKind.plan,
              nowUtc: _now,
              liveExists: true,
              planReceiveClaimed: c,
            ),
          ).headline,
          X1ScreenTexts.planBlocked,
        );
        expect(
          without(
            (bool c) => X1RecoveryFacts(
              routeKind: MigrationKind.emergency,
              nowUtc: _now,
              emergencyRunnable: true,
              planReceiveRunnable: true,
              liveExists: true,
              planReceiveClaimed: c,
            ),
          ).reasonCode,
          X1RestoreResultCodes.liveExists,
        );
      },
    );
  });

  group('새 폰', () {
    test('🔴 받기 · 복구 없음 = 막힘 문장 · 시작 · 슬롯 · 행 0(D9) · 🆕 비상 = 시작 전 VM', () {
      final X1RecoveryVm vm = x1RecoveryVmOf(
        X1RecoveryFacts(routeKind: MigrationKind.plan, nowUtc: _now),
      );
      expect(vm.level, UiLevel.blocked);
      expect(vm.headline, X1ScreenTexts.planBlocked);
      expect(vm.startAction, isNull);
      expect(vm.recoveryCodeSlotId, isNull);
      expect(vm.scanSlotId, isNull);
      expect(vm.reissue, isEmpty);
      expect(vm.steps, isEmpty);
      expect(vm.noticeText, X1ScreenTexts.planBlockedNotice);
      expect(vm.kindLabel, X1ScreenTexts.planKind);
      final X1RecoveryVm e = x1RecoveryVmOf(
        X1RecoveryFacts(
          routeKind: MigrationKind.emergency,
          nowUtc: _now,
          emergencyRunnable: true,
        ),
      );
      expect(e.kindLabel, X1ScreenTexts.emergencyKind);
      expect(e.startAction?.id, SafetyActionId.x1EmergencyStart);
      // 조립 없음(기기 id · Supabase) = 막힘 문장 · 시작 · 자리 0.
      final X1RecoveryVm none = x1RecoveryVmOf(
        X1RecoveryFacts(routeKind: MigrationKind.emergency, nowUtc: _now),
      );
      expect(none.headline, X1ScreenTexts.emergencyBlocked);
      expect(none.noticeText, X1ScreenTexts.emergencyBlockedNotice);
      expect(none.level, UiLevel.blocked);
      expect(none.startAction, isNull);
      expect(none.recoveryCodeSlotId, isNull);
      expect(
        X1ScreenTexts.planKind,
        _plain(_fixtureRow('recovery_plan_scan')['kind_label']),
      );
      expect(
        X1ScreenTexts.emergencyKind,
        _plain(_fixtureRow('recovery_emergency_start')['kind_label']),
      );
    });

    test('복구 저널 깨짐 = 코드 · 동작 0', () {
      final X1RecoveryVm vm = x1RecoveryVmOf(
        X1RecoveryFacts(
          routeKind: MigrationKind.plan,
          nowUtc: _now,
          journalBroken: true,
        ),
      );
      expect(vm.reasonCode, X1BootRefusalCodes.journalBroken);
      expect(vm.steps, isEmpty);
    });

    X1RecoveryRunFacts run({
      bool rebuilt = true,
      MigrationKind kind = MigrationKind.plan,
    }) => X1RecoveryRunFacts(
      runId: _run,
      kind: kind,
      manifest: _manifest,
      gapRebuilt: rebuilt,
    );

    test('🔴 RECOVERY_FULL = 표본 머리 · 링크 = onboardingRestart · 행 0 · 복원 카드', () {
      final X1RecoveryVm vm = x1RecoveryVmOf(
        X1RecoveryFacts(
          routeKind: MigrationKind.plan,
          nowUtc: _now,
          run: run(kind: MigrationKind.emergency),
          recoveryFull: true,
        ),
      );
      final Map<String, Object?> fx = _fixtureRow('recovery_full');
      expect(vm.headline, _plain(fx['headline']));
      expect(vm.reasonCode, X1OrderSealCodes.full);
      expect(
        vm.kindLabel,
        X1ScreenTexts.emergencyKind,
        reason: '복구 갈래가 라우트를 이긴다',
      );
      expect(vm.restartLink?.deepLink, AppRoutes.onboardingRestart);
      expect(
        vm.restartLink?.label,
        _plain((fx['restart_link']! as Map<String, Object?>)['label']),
      );
      expect(vm.steps, isEmpty);
      final Map<String, Object?> fr = fx['restore']! as Map<String, Object?>;
      expect(vm.restore?.headline, _plain(fr['headline']));
      expect(vm.restore?.chainHashText, fr['chain_hash_text']);
      expect(
        vm.restore?.lines.single,
        '백업 2026-08-31 · 장부 버전 7 · 확인값 버전 2 · 운영 번호 4',
      );
    });

    test('갭 재구성 전 = 막힘 행 · 봉인 코드 · 게이트 0 · 동작 0', () {
      final X1RecoveryVm vm = x1RecoveryVmOf(
        X1RecoveryFacts(
          routeKind: MigrationKind.plan,
          nowUtc: _now,
          run: run(rebuilt: false),
          goldenRunnable: true,
        ),
      );
      expect(vm.reasonCode, X1OrderSealCodes.inProgress);
      expect(<String>[
        for (final X1StepRow r in vm.steps) r.code,
      ], X1RecoveryStepCodes.ordered);
      expect(vm.steps[1].stateLabel, X1ScreenTexts.stateBlocked);
      expect(vm.steps[1].lines, <String>[X1ScreenTexts.gapBlockedLine]);
      expect(vm.gate, isNull);
      expect(<SafetyActionCall>[
        for (final X1StepRow r in vm.steps) ...r.actions,
      ], isEmpty);
    });

    test('🆕 375 ⓐ — 갭 재구성 실행기 있음 = 지금 차례 · 진행 동작 · 봉인 코드 그대로 · 잠김 = 동작 0', () {
      X1RecoveryVm vmOf({String? locked}) => x1RecoveryVmOf(
        X1RecoveryFacts(
          routeKind: MigrationKind.plan,
          nowUtc: _now,
          run: run(rebuilt: false),
          gapRunnable: true,
          lockedLabel: locked,
        ),
      );
      final X1RecoveryVm vm = vmOf();
      expect(vm.headline, X1ScreenTexts.gapTurnHeadline);
      expect(vm.level, UiLevel.act);
      expect(vm.reasonCode, X1OrderSealCodes.inProgress);
      expect(vm.steps[1].stateLabel, X1ScreenTexts.stateTurn);
      expect(vm.steps[1].lines, <String>[X1ScreenTexts.gapTurnLine]);
      expect(vm.steps[1].actions.single.args, <String, String>{
        'run_id': _run,
        'step': 'GAP_REBUILT',
      });
      _argsMatchRows(vm.steps);
      expect(vm.gate, isNull);
      expect(vmOf(locked: '잠김').steps[1].actions, isEmpty);
    });

    test(
      '🔴 531 — 복원 뒤 · 생체 전에는 늘 «증권사 키» 링크(온보딩 밖 S02 로 가는 하나뿐인 길) · 그 밖 = 0',
      () {
        X1RecoveryVm vmOf({
          bool rebuilt = false,
          bool full = false,
          bool broken = false,
          String? locked,
          MigrationGateVerdict? gate,
          Set<String> golden = const <String>{},
        }) => x1RecoveryVmOf(
          X1RecoveryFacts(
            routeKind: MigrationKind.plan,
            nowUtc: _now,
            run: run(rebuilt: rebuilt),
            recoveryFull: full,
            journalBroken: broken,
            gapRunnable: true,
            goldenStates: golden,
            gate: gate,
            lockedLabel: locked,
          ),
        );
        final Map<String, Object?> fx =
            _fixtureRow('recovery_keys_missing')['keys_link']!
                as Map<String, Object?>;
        for (final X1RecoveryVm vm in <X1RecoveryVm>[
          vmOf(),
          vmOf(rebuilt: true, gate: _gate(_gf(golden: null))),
          vmOf(
            rebuilt: true,
            golden: const <String>{'DONE'},
            gate: _gate(_gf(observed: 2), days: 5),
          ),
          vmOf(
            rebuilt: true,
            golden: const <String>{'DONE'},
            gate: _gate(_gf(observed: 5, checklist: true), days: 5),
          ),
        ]) {
          expect(vm.keysLink?.deepLink, AppRoutes.settingsCredentials);
          expect(vm.keysLink?.label, _plain(fx['label']));
        }
        for (final X1RecoveryVm vm in <X1RecoveryVm>[
          vmOf(locked: '잠김'),
          vmOf(full: true),
          vmOf(broken: true),
          vmOf(
            rebuilt: true,
            golden: const <String>{'DONE'},
            gate: _gate(_gf(observed: 2, checklist: true, bio: true)),
          ),
          x1RecoveryVmOf(
            X1RecoveryFacts(routeKind: MigrationKind.plan, nowUtc: _now),
          ),
          x1RecoveryVmOf(
            X1RecoveryFacts(
              routeKind: MigrationKind.emergency,
              nowUtc: _now,
              emergencyRunnable: true,
            ),
          ),
        ]) {
          expect(vm.keysLink, isNull, reason: vm.headline);
        }
      },
    );

    test('🔴 531 — 없는 증권사 키 = 표본(recovery_keys_missing) 머리 · 줄 · 동작 0 · 다시 계산한 뒤에는 보지 않는다', () {
      X1RecoveryVm vmOf(
        Set<String> missing, {
        bool rebuilt = false,
        bool runnable = true,
        List<GapViolation> violations = const <GapViolation>[],
      }) => x1RecoveryVmOf(
        X1RecoveryFacts(
          routeKind: MigrationKind.plan,
          nowUtc: _now,
          run: run(rebuilt: rebuilt),
          gapRunnable: runnable,
          gapViolations: violations,
          gapKeysMissing: missing,
          gate: rebuilt ? _gate(_gf(golden: null)) : null,
        ),
      );
      final X1RecoveryVm vm = vmOf(const <String>{
        CredentialKindCodes.kisPension,
        CredentialKindCodes.kisLive,
        CredentialKindCodes.kisIsa,
      });
      final Map<String, Object?> fx = _fixtureRow('recovery_keys_missing');
      final Map<String, Object?> fxRow =
          (fx['steps']! as List<Object?>)[1]! as Map<String, Object?>;
      expect(vm.headline, _plain(fx['headline']));
      expect(vm.level.wire, fx['level']);
      expect(vm.reasonCode, fx['reason_code']);
      expect(vm.steps[1].stateLabel, _plain(fxRow['state_label']));
      expect(vm.steps[1].level.wire, fxRow['level']);
      expect(vm.steps[1].lines, <String>[
        for (final Object? l in fxRow['lines']! as List<Object?>) _plain(l),
      ]);
      expect(vm.steps[1].blockCode, isNull);
      expect(vm.steps[1].actions, isEmpty);
      // 하나만 없으면 그 이름만 말한다.
      final String one = vmOf(const <String>{CredentialKindCodes.kisIsa})
          .steps[1]
          .lines
          .first;
      expect(one, contains('ISA'));
      expect(one, isNot(contains('위탁')));
      expect(one, isNot(contains('연금저축')));
      // 앞선 어긋남이 있어도 키가 먼저다(키 없이는 다시 셀 수 없다).
      final X1RecoveryVm both = vmOf(
        const <String>{CredentialKindCodes.kisIsa},
        violations: const <GapViolation>[
          GapViolation(GapViolationKind.unmapped, '411060'),
        ],
      );
      expect(both.headline, vm.headline);
      expect(both.steps[1].blockCode, isNull);
      expect(both.steps[1].actions, isEmpty);
      // 다 있음 · 다시 계산을 끝냄 · 실행기 없음 = 앞 글자 그대로.
      expect(vmOf(const <String>{}).headline, X1ScreenTexts.gapTurnHeadline);
      expect(
        vmOf(const <String>{
          CredentialKindCodes.kisIsa,
        }, rebuilt: true).headline,
        X1ScreenTexts.goldenNotRunHeadline,
      );
      expect(
        vmOf(const <String>{
          CredentialKindCodes.kisIsa,
        }, runnable: false).headline,
        X1ScreenTexts.gapBlocked,
      );
      // 🔴 실행기가 없으면 화면 전체가 키를 모르던 때와 같다.
      expect(
        vmOf(const <String>{CredentialKindCodes.kisIsa}, runnable: false),
        vmOf(const <String>{}, runnable: false),
      );
    });

    test('🆕 375 ⓐ — 체결이 맞지 않음 = 표본 머리 · 종목 줄 · 위반 코드 · 다시 할 수 있다', () {
      final X1RecoveryVm vm = x1RecoveryVmOf(
        X1RecoveryFacts(
          routeKind: MigrationKind.plan,
          nowUtc: _now,
          run: run(rebuilt: false),
          gapRunnable: true,
          gapViolations: const <GapViolation>[
            GapViolation(
              GapViolationKind.oversold,
              '069500',
              ledgerAfter: -1,
              broker: 0,
            ),
            GapViolation(
              GapViolationKind.mismatch,
              '133690',
              ledgerAfter: 3,
              broker: 5,
            ),
            GapViolation(GapViolationKind.unmapped, '411060'),
          ],
        ),
      );
      final Map<String, Object?> fx = _fixtureRow('recovery_gap_violation');
      final Map<String, Object?> fxRow =
          (fx['steps']! as List<Object?>)[1]! as Map<String, Object?>;
      expect(vm.headline, _plain(fx['headline']));
      expect(vm.level, UiLevel.blocked);
      expect(vm.reasonCode, fx['reason_code']);
      expect(vm.steps[1].stateLabel, _plain(fxRow['state_label']));
      expect(vm.steps[1].blockCode, fxRow['block_code']);
      expect(vm.steps[1].lines, <String>[
        _plain((fxRow['lines']! as List<Object?>).single),
        '133690: 다시 계산하면 3주인데 증권사에는 5주가 있습니다',
        '411060: 어느 전략의 종목인지 알 수 없습니다',
      ]);
      expect(vm.steps[1].actions.single.args['step'], 'GAP_REBUILT');
      for (final GapViolationKind k in GapViolationKind.values) {
        final SafetyActionResult r = x1ActionResultOf(
          id: SafetyActionId.x1RecoveryStep,
          actionRunId: 'a',
          code: k.wire,
        );
        expect(r.headline, X1ScreenTexts.gapViolationHeadline);
        expect((r.level, r.retryable), (UiLevel.blocked, true));
      }
    });

    test('🔴 골든 아직 = 진행 동작(실행기 있을 때만) · 실패 = 실패 줄 · 코드 · 다시', () {
      X1RecoveryVm vmOf(Set<String> golden, bool runnable, bool? passed) =>
          x1RecoveryVmOf(
            X1RecoveryFacts(
              routeKind: MigrationKind.plan,
              nowUtc: _now,
              run: run(),
              goldenStates: golden,
              gate: _gate(_gf(golden: passed)),
              goldenRunnable: runnable,
            ),
          );
      final X1RecoveryVm notRun = vmOf(const <String>{}, true, null);
      expect(notRun.reasonCode, X1GateReasonCodes.goldenNotRun);
      _argsMatchRows(notRun.steps);
      expect(notRun.steps[2].actions.single.args, <String, String>{
        'run_id': _run,
        'step': 'GOLDEN_SELF_TEST',
      });
      expect(vmOf(const <String>{}, false, null).steps[2].actions, isEmpty);
      expect(vmOf(const <String>{}, false, null).steps[2].lines, <String>[
        X1ScreenTexts.goldenAbsentLine,
      ]);
      final X1RecoveryVm failed = vmOf(const <String>{'FAILED'}, true, false);
      expect(failed.steps[2].stateLabel, X1ScreenTexts.stateFailed);
      expect(failed.steps[2].blockCode, X1GateReasonCodes.goldenFailed);
      expect(failed.steps[2].actions, hasLength(1));
      expect(failed.headline, X1ScreenTexts.goldenFailedHeadline);
    });

    test('🔴 관찰 = 표본(recovery_gate_observing) 글자 · n/m · 확인 목록 차례(동작 0)', () {
      final X1RecoveryVm vm = x1RecoveryVmOf(
        X1RecoveryFacts(
          routeKind: MigrationKind.plan,
          nowUtc: _now,
          run: run(),
          goldenStates: const <String>{'DONE'},
          gate: _gate(_gf(observed: 2), days: 5),
        ),
      );
      final Map<String, Object?> fx = _fixtureRow('recovery_gate_observing');
      final Map<String, Object?> fg = fx['gate']! as Map<String, Object?>;
      expect(vm.headline, _plain(fx['headline']));
      expect(vm.reasonCode, X1GateReasonCodes.observing);
      expect(vm.gate?.stateLabel, _plain(fg['state_label']));
      expect(vm.gate?.observeText, _plain(fg['observe_text']));
      expect(vm.gate?.whyLine, _plain(fg['why_line']));
      expect(vm.gate?.actionLine, isNull);
      expect(vm.gate?.gateStateCode, X1GateStateCodes.observing);
      expect(vm.steps[3].stateLabel, X1ScreenTexts.stateTurn);
      expect(vm.steps[3].actions, isEmpty);
    });

    test('🔴 확인 목록 차례 = 동작 · 생체 차례 = 표본(recovery_gate_biometric) · 생체 동작(띄울 수 있을 때만)', () {
      final X1RecoveryVm cl = x1RecoveryVmOf(
        X1RecoveryFacts(
          routeKind: MigrationKind.plan,
          nowUtc: _now,
          run: run(),
          goldenStates: const <String>{'DONE'},
          gate: _gate(_gf(observed: 2)),
        ),
      );
      expect(cl.reasonCode, X1GateReasonCodes.checklistPending);
      _argsMatchRows(cl.steps);
      expect(cl.steps[3].actions.single.args['step'], 'CHECKLIST_CONFIRMED');
      expect(cl.gate?.checklistLines, X1ScreenTexts.checklistLines);

      X1RecoveryVm bio(bool runnable) => x1RecoveryVmOf(
        X1RecoveryFacts(
          routeKind: MigrationKind.plan,
          nowUtc: _now,
          run: run(),
          goldenStates: const <String>{'DONE'},
          gate: _gate(_gf(observed: 5, checklist: true), days: 5),
          biometricRunnable: runnable,
        ),
      );
      final X1RecoveryVm vm = bio(true);
      final Map<String, Object?> fx = _fixtureRow('recovery_gate_biometric');
      final Map<String, Object?> fg = fx['gate']! as Map<String, Object?>;
      expect(vm.headline, _plain(fx['headline']));
      expect(vm.gate?.stateLabel, _plain(fg['state_label']));
      expect(vm.gate?.observeText, _plain(fg['observe_text']));
      expect(vm.gate?.whyLine, _plain(fg['why_line']));
      expect(vm.gate?.actionLine, _plain(fg['action_line']));
      expect(vm.gate?.checklistLines, <String>[
        for (final Object? l in fg['checklist_lines']! as List<Object?>)
          _plain(l),
      ]);
      expect(vm.steps[3].stateLabel, X1ScreenTexts.stateDone);
      expect(vm.steps[4].actions.single.args, <String, String>{
        'run_id': _run,
        'step': 'BIOMETRIC_CONFIRMED',
      });
      expect(bio(false).steps[4].actions, isEmpty);
    });

    test('통과 = 5행 끝 · 동작 0 · 잠김 = 동작 0', () {
      final X1RecoveryVm vm = x1RecoveryVmOf(
        X1RecoveryFacts(
          routeKind: MigrationKind.plan,
          nowUtc: _now,
          run: run(),
          goldenStates: const <String>{'DONE'},
          gate: _gate(_gf(observed: 2, checklist: true, bio: true)),
        ),
      );
      expect(vm.headline, X1ScreenTexts.passedHeadline);
      for (final X1StepRow r in vm.steps) {
        expect(r.stateLabel, X1ScreenTexts.stateDone);
        expect(r.actions, isEmpty);
      }
      final X1RecoveryVm locked = x1RecoveryVmOf(
        X1RecoveryFacts(
          routeKind: MigrationKind.plan,
          nowUtc: _now,
          run: run(),
          gate: _gate(_gf(golden: null)),
          goldenRunnable: true,
          lockedLabel: '잠김',
        ),
      );
      expect(<SafetyActionCall>[
        for (final X1StepRow r in locked.steps) ...r.actions,
      ], isEmpty);
    });
  });

  group('🆕 E16t3c 새 폰 비상 앞쪽', () {
    final DateTime revoked = DateTime.utc(2026, 11, 21, 3); // 한국 12:00
    final FencingConfig cfg = FencingConfig(
      margin: const Duration(minutes: 10),
    ); // 잔존 모름 = 24h 가정 → 끝 = 11-22 12:00(한국)
    const String rec = 'rec-2026-11-21-1';

    X1EmergencyFacts emergency(List<X1ReissueRecord> done) => X1EmergencyFacts(
      runId: rec,
      operatorEpoch: 4,
      revokedAtUtc: revoked,
      checklist: reissueChecklistOf(done),
    );

    X1ReissueRecord got(ReissueItem i) => X1ReissueRecord(
      item: i,
      fingerprint: i.hasSecret ? 'abcdef0${i.index}' : null,
      atUtc: revoked,
    );

    X1RecoveryVm vmOf({
      X1EmergencyFacts? e,
      DateTime? trusted,
      FencingConfig? fencing,
      bool live = false,
      String? locked,
    }) => x1RecoveryVmOf(
      X1RecoveryFacts(
        routeKind: MigrationKind.emergency,
        nowUtc: _now,
        emergency: e,
        emergencyRunnable: true,
        liveExists: live,
        fencing: fencing,
        trustedNowUtc: trusted,
        lockedLabel: locked,
      ),
    );

    test(
      '🔴 시작 전 = 표본(recovery_emergency_start) 글자 · 복구 코드 자리 · 시작 `{}` · 행 0',
      () {
        final Map<String, Object?> fx = _fixtureRow('recovery_emergency_start');
        final X1RecoveryVm vm = vmOf();
        expect(vm.headline, _plain(fx['headline']));
        expect(vm.level, UiLevel.act);
        expect(vm.noticeText, _plain(fx['notice_text']));
        expect(vm.recoveryCodeSlotId, X1SlotIds.recoveryCode);
        final Map<String, Object?> sa =
            fx['start_action']! as Map<String, Object?>;
        expect(vm.startAction!.id.wire, sa['id']);
        expect(vm.startAction!.args, isEmpty);
        expect(vm.startAction!.label, _plain(sa['label']));
        expect(vm.fencing, isNull);
        expect(vm.reissue, isEmpty);
        expect(vm.steps, isEmpty);
        expect(vm.restore, isNull);
        expect(vm.scanSlotId, isNull);
      },
    );

    test('잠김 = 시작 · 자리 0 · 🔴 live 있음 = 시작 0 · X1_LIVE_EXISTS', () {
      final X1RecoveryVm l = vmOf(locked: '잠김');
      expect(l.startAction, isNull);
      expect(l.recoveryCodeSlotId, isNull);
      final X1RecoveryVm live = vmOf(live: true);
      expect(live.level, UiLevel.blocked);
      expect(live.reasonCode, X1RestoreResultCodes.liveExists);
      expect(live.startAction, isNull);
      expect(live.recoveryCodeSlotId, isNull);
      expect(live.headline, '이 폰에 이미 실전 기록이 있습니다');
    });

    test('🔴 펜싱 대기 = 표본(recovery_emergency_fencing) 글자 · 끝 절대 시각 · 재발급 6행(차례 · 기록 args)', () {
      final Map<String, Object?> fx = _fixtureRow('recovery_emergency_fencing');
      final X1RecoveryVm vm = vmOf(
        e: emergency(<X1ReissueRecord>[got(ReissueItem.kisAppKey)]),
        trusted: _now,
        fencing: cfg,
      );
      expect(vm.headline, _plain(fx['headline']));
      expect(vm.level, UiLevel.watch);
      expect(vm.reasonCode, X1FencingResultCodes.waiting);
      expect(vm.startAction, isNull);
      expect(vm.recoveryCodeSlotId, isNull);
      expect(vm.noticeText, isNull);
      final Map<String, Object?> ff = fx['fencing']! as Map<String, Object?>;
      expect(vm.fencing!.headline, _plain(ff['headline']));
      expect(vm.fencing!.level, UiLevel.watch);
      expect(vm.fencing!.code, X1FencingResultCodes.waiting);
      expect(vm.fencing!.lines, <String>[
        _plain((ff['lines']! as List<Object?>).single),
      ]);
      expect(vm.fencing!.endsAtText, '11-22 12:00부터');
      // 표본 끝 글자와 같은 꼴(숫자만 다르다).
      expect(
        vm.fencing!.endsAtText!.replaceAll(RegExp(r'\d'), '0'),
        _plain(ff['ends_at_text']).replaceAll(RegExp(r'\d'), '0'),
      );
      expect(
        vm.reissue.map((X1ReissueRow r) => r.code).toList(),
        X1ReissueItemCodes.ordered,
      );
      final List<Object?> fr = fx['reissue']! as List<Object?>;
      for (int i = 0; i < 6; i++) {
        final Map<String, Object?> f = fr[i]! as Map<String, Object?>;
        expect(
          vm.reissue[i].label,
          _plain(f['label']),
          reason: f['code']! as String,
        );
      }
      expect(
        <String>{
          for (final Object? f in fr)
            _plain((f! as Map<String, Object?>)['state_label']),
        },
        <String>{
          X1ScreenTexts.reissueDone,
          X1ScreenTexts.reissueRemaining,
          X1ScreenTexts.reissueNotApplicable,
        },
      );
      final Map<String, Object?> recordFx =
          (fr[2]! as Map<String, Object?>)['record_action']!
              as Map<String, Object?>;
      expect(X1ScreenTexts.reissueRecord, _plain(recordFx['label']));
      for (final X1ReissueRow r in vm.reissue) {
        final SafetyActionCall? c = r.recordAction;
        if (c == null) continue;
        expect(c.id, SafetyActionId.x1ReissueRecord);
        expect(c.args, <String, String>{'run_id': rec, 'item': r.code});
      }
      final Map<String, X1ReissueRow> by = <String, X1ReissueRow>{
        for (final X1ReissueRow r in vm.reissue) r.code: r,
      };
      final X1ReissueRow kis = by[X1ReissueItemCodes.kisAppKey]!;
      expect(kis.stateLabel, X1ScreenTexts.reissueDone);
      expect(kis.level, UiLevel.ok);
      expect(kis.recordAction, isNull);
      expect(kis.reissueSlotId, isNull);
      for (final String na in <String>[
        X1ReissueItemCodes.messengerToken,
        X1ReissueItemCodes.googleAccess,
      ]) {
        expect(by[na]!.stateLabel, X1ScreenTexts.reissueNotApplicable);
        expect(by[na]!.level, UiLevel.info);
        expect(by[na]!.recordAction, isNull);
        expect(by[na]!.reissueSlotId, isNull);
      }
      final X1ReissueRow w = by[X1ReissueItemCodes.watchdogPingKey]!;
      expect(w.reissueSlotId, X1SlotIds.reissueSecret);
      expect(w.recordAction, isNotNull);
      expect(w.level, UiLevel.act);
      // 🆕 D9g2(R361 GH1 · 미결 306) — GitHub 토큰 = 적용 항목 «남음»(시크릿 차례는 감시 핑 키 다음 · 지금은 동작 · 자리 0).
      final X1ReissueRow gh = by[X1ReissueItemCodes.githubPat]!;
      expect(gh.stateLabel, X1ScreenTexts.reissueRemaining);
      expect(gh.level, UiLevel.info);
      expect(gh.recordAction, isNull);
      expect(gh.reissueSlotId, isNull);
      final X1ReissueRow sb = by[X1ReissueItemCodes.supabaseSession]!;
      expect(sb.reissueSlotId, isNull);
      expect(sb.recordAction, isNotNull);
      expect(sb.level, UiLevel.act);
    });

    test('🔴 시크릿 자리 = 남은 시크릿 항목 첫 하나만(같은 슬롯 이름) · 다음 시크릿 = 남음 · 동작 0', () {
      final X1RecoveryVm vm = vmOf(
        e: emergency(const <X1ReissueRecord>[]),
        trusted: _now,
        fencing: cfg,
      );
      final List<X1ReissueRow> slots = vm.reissue
          .where((X1ReissueRow r) => r.reissueSlotId != null)
          .toList();
      expect(slots.single.code, X1ReissueItemCodes.kisAppKey);
      final X1ReissueRow w = vm.reissue.firstWhere(
        (X1ReissueRow r) => r.code == X1ReissueItemCodes.watchdogPingKey,
      );
      expect(w.stateLabel, X1ScreenTexts.reissueRemaining);
      expect(w.level, UiLevel.info);
      expect(w.recordAction, isNull);
      expect(w.reissueSlotId, isNull);
      // 🆕 D9g2(R361 GH1) — KIS · 감시 핑 키를 받으면 시크릿 차례 = GitHub 토큰(값 자리 + 기록 동작).
      final X1RecoveryVm next = vmOf(
        e: emergency(<X1ReissueRecord>[
          got(ReissueItem.kisAppKey),
          got(ReissueItem.watchdogPingKey),
        ]),
        trusted: _now,
        fencing: cfg,
      );
      final X1ReissueRow gh = next.reissue
          .where((X1ReissueRow r) => r.reissueSlotId != null)
          .single;
      expect(gh.code, X1ReissueItemCodes.githubPat);
      expect(gh.recordAction?.args['item'], X1ReissueItemCodes.githubPat);
      expect(gh.level, UiLevel.act);
    });

    test('🆕 R377(미결 446) — 다시 열린 항목 = «금고 값이 바뀜» · 자리 + 기록 · 다음 항목 = 글자만 · 복원 차례 닫힘', () {
      final X1EmergencyFacts done = emergency(<X1ReissueRecord>[
        got(ReissueItem.kisAppKey),
        got(ReissueItem.watchdogPingKey),
        got(ReissueItem.githubPat),
        got(ReissueItem.supabaseSession),
      ]);
      expect(done.checklist.complete, isTrue);
      final X1RecoveryVm vm = vmOf(
        e: X1EmergencyFacts(
          runId: done.runId,
          operatorEpoch: done.operatorEpoch,
          revokedAtUtc: done.revokedAtUtc,
          checklist: done.checklist.reopen(<ReissueItem>{
            ReissueItem.watchdogPingKey,
            ReissueItem.githubPat,
          }),
        ),
        trusted: _now.add(const Duration(days: 3)),
        fencing: cfg,
      );
      expect(vm.headline, X1ScreenTexts.emergencyReissue);
      final Map<String, X1ReissueRow> by = <String, X1ReissueRow>{
        for (final X1ReissueRow r in vm.reissue) r.code: r,
      };
      final X1ReissueRow w = by[X1ReissueItemCodes.watchdogPingKey]!;
      expect(w.stateLabel, X1ScreenTexts.reissueChanged);
      expect(w.level, UiLevel.act);
      expect(w.reissueSlotId, X1SlotIds.reissueSecret);
      expect(w.recordAction?.args['item'], X1ReissueItemCodes.watchdogPingKey);
      final X1ReissueRow g = by[X1ReissueItemCodes.githubPat]!;
      expect(g.stateLabel, X1ScreenTexts.reissueChanged);
      expect(g.level, UiLevel.info);
      expect(g.reissueSlotId, isNull);
      expect(g.recordAction, isNull);
      for (final String i in <String>[
        X1ReissueItemCodes.kisAppKey,
        X1ReissueItemCodes.supabaseSession,
      ]) {
        expect(by[i]!.stateLabel, X1ScreenTexts.reissueDone, reason: i);
        expect(by[i]!.recordAction, isNull, reason: i);
      }
    });

    test('신뢰 시각 모름 = 대기 · 줄 · 코드 · 🔴 펜싱 설정 없음 = 끝 시각 0 · 막힘 줄', () {
      final X1RecoveryVm u = vmOf(
        e: emergency(const <X1ReissueRecord>[]),
        fencing: cfg,
      );
      expect(u.reasonCode, SafetyCommonResultCodes.trustedTimeUnknown);
      expect(u.fencing!.code, SafetyCommonResultCodes.trustedTimeUnknown);
      expect(u.fencing!.lines, <String>[X1ScreenTexts.trustedUnknownLine]);
      expect(u.fencing!.endsAtText, '11-22 12:00부터');
      final X1RecoveryVm n = vmOf(
        e: emergency(const <X1ReissueRecord>[]),
        trusted: _now.add(const Duration(days: 3)),
      );
      expect(n.reasonCode, X1FencingResultCodes.waiting);
      expect(n.level, UiLevel.watch);
      expect(n.fencing!.level, UiLevel.blocked);
      expect(n.fencing!.endsAtText, isNull);
      expect(n.fencing!.lines, <String>[X1ScreenTexts.fencingConfigMissing]);
    });

    test('🔴 머리 = 펜싱 × 재발급 · 통과 ∧ 끝 = 복원 막힘(D9 사실) · 동작 0', () {
      // 🆕 D9g2(R361 GH1) — 끝 = GitHub 토큰까지 넷.
      final List<X1ReissueRecord> all = <X1ReissueRecord>[
        got(ReissueItem.kisAppKey),
        got(ReissueItem.watchdogPingKey),
        got(ReissueItem.githubPat),
        got(ReissueItem.supabaseSession),
      ];
      final DateTime after = revoked.add(const Duration(hours: 24));
      final X1RecoveryVm onlyWait = vmOf(
        e: emergency(all),
        trusted: _now,
        fencing: cfg,
      );
      expect(onlyWait.headline, X1ScreenTexts.emergencyFencingOnly);
      expect(onlyWait.level, UiLevel.watch);
      final X1RecoveryVm reissue = vmOf(
        e: emergency(<X1ReissueRecord>[got(ReissueItem.kisAppKey)]),
        trusted: after,
        fencing: cfg,
      );
      expect(reissue.headline, X1ScreenTexts.emergencyReissue);
      expect(reissue.level, UiLevel.act);
      expect(reissue.reasonCode, isNull);
      expect(reissue.fencing!.headline, X1ScreenTexts.fencingPassedHeadline);
      expect(reissue.fencing!.level, UiLevel.ok);
      expect(reissue.fencing!.code, isNull);
      expect(reissue.fencing!.lines, isEmpty);
      final X1RecoveryVm done = vmOf(
        e: emergency(all),
        trusted: after,
        fencing: cfg,
      );
      expect(done.headline, X1ScreenTexts.emergencyRestoreBlocked);
      expect(done.level, UiLevel.blocked);
      expect(done.noticeText, X1ScreenTexts.planBlockedNotice);
      expect(
        done.reissue.every(
          (X1ReissueRow r) => r.recordAction == null && r.reissueSlotId == null,
        ),
        isTrue,
      );
      expect(done.steps, isEmpty);
      expect(done.restore, isNull);
    });

    test('잠김 = 재발급 자리 · 동작 0(C-67 잠김 규칙)', () {
      final X1RecoveryVm vm = vmOf(
        e: emergency(const <X1ReissueRecord>[]),
        trusted: _now,
        fencing: cfg,
        locked: '잠김',
      );
      expect(
        vm.reissue.every(
          (X1ReissueRow r) => r.recordAction == null && r.reissueSlotId == null,
        ),
        isTrue,
      );
    });

    group('🆕 D9g3(R364 DG4 · DG5) 비상 복원 차례 · 손상 · 거부', () {
      final List<X1ReissueRecord> all = <X1ReissueRecord>[
        got(ReissueItem.kisAppKey),
        got(ReissueItem.watchdogPingKey),
        got(ReissueItem.githubPat),
        got(ReissueItem.supabaseSession),
      ];
      final DateTime after = revoked.add(const Duration(hours: 24));

      X1RecoveryVm restoreVm({
        X1EmergencyFacts? e,
        DateTime? trusted,
        bool open = true,
        bool runnable = true,
        bool damaged = false,
        bool refused = false,
        bool live = false,
        String? locked,
        bool emergencyRunnable = true,
      }) => x1RecoveryVmOf(
        X1RecoveryFacts(
          routeKind: MigrationKind.emergency,
          nowUtc: _now,
          emergency: e,
          emergencyRunnable: emergencyRunnable,
          liveExists: live,
          fencing: cfg,
          trustedNowUtc: trusted,
          lockedLabel: locked,
          emergencyRestoreOpen: open,
          emergencyRestoreRunnable: runnable,
          liveDamaged: damaged,
          liveRefused: refused,
        ),
      );

      test('🔴 문 = core 상수 닫힘 · 사실 칸 기본 = 문 상수 · 조립 0 · 손상 0 · 거부 0', () {
        expect(kX1EmergencyRestoreOpen, isFalse);
        final X1RecoveryFacts f = X1RecoveryFacts(
          routeKind: MigrationKind.emergency,
          nowUtc: _now,
        );
        expect(f.emergencyRestoreOpen, kX1EmergencyRestoreOpen);
        expect(
          (f.emergencyRestoreRunnable, f.liveDamaged, f.liveRefused),
          (false, false, false),
        );
        // 기본 사실(문 닫힘) = 조립이 있어도 오늘 막힘 그대로.
        final X1RecoveryVm closed = x1RecoveryVmOf(
          X1RecoveryFacts(
            routeKind: MigrationKind.emergency,
            nowUtc: _now,
            emergency: emergency(all),
            emergencyRunnable: true,
            fencing: cfg,
            trustedNowUtc: after,
            emergencyRestoreRunnable: true,
          ),
        );
        expect(closed.headline, X1ScreenTexts.emergencyRestoreBlocked);
        expect(closed.level, UiLevel.blocked);
        expect(closed.noticeText, X1ScreenTexts.planBlockedNotice);
        expect(closed.steps, isEmpty);
      });

      test('🔴 복원 차례 = 펜싱 통과 ∧ 재발급 끝 ∧ 문 열림 ∧ 조립 · 단계 행 하나(RESTORED · 동작 = 비상 회수 판)', () {
        final X1RecoveryVm vm = restoreVm(e: emergency(all), trusted: after);
        expect(vm.headline, X1ScreenTexts.emergencyRestoreTurn);
        expect(vm.level, UiLevel.act);
        expect(vm.reasonCode, isNull);
        expect(vm.noticeText, X1ScreenTexts.emergencyRestoreNotice);
        final X1StepRow row = vm.steps.single;
        expect(row.code, RecoveryStep.restored.wire);
        expect(row.stateLabel, X1ScreenTexts.stateTurn);
        expect(row.level, UiLevel.act);
        expect(row.actions.single.id, SafetyActionId.x1RecoveryStep);
        expect(row.actions.single.args, <String, String>{
          'run_id': rec,
          'step': RecoveryStep.restored.wire,
        });
        expect(row.actions.single.label, X1ScreenTexts.stepRun);
        expect(vm.restore, isNull);
        expect(vm.startAction, isNull);
        // 손상 live 도 복원 차례(복원기가 옮겨 둔다).
        expect(
          restoreVm(e: emergency(all), trusted: after, damaged: true).steps,
          hasLength(1),
        );
        // 잠김 = 행은 보이되 동작 0.
        final X1RecoveryVm locked = restoreVm(
          e: emergency(all),
          trusted: after,
          locked: '잠김',
        );
        expect(locked.steps.single.actions, isEmpty);
      });

      test('🔴 차례가 아니면 행 0 — 펜싱 대기 · 재발급 남음 · 조립 없음(저장소 연결 문장) · 손상 아닌 거부', () {
        expect(
          restoreVm(e: emergency(all), trusted: _now).headline,
          X1ScreenTexts.emergencyFencingOnly,
        );
        expect(restoreVm(e: emergency(all), trusted: _now).steps, isEmpty);
        final X1RecoveryVm left = restoreVm(
          e: emergency(<X1ReissueRecord>[got(ReissueItem.kisAppKey)]),
          trusted: after,
        );
        expect(left.headline, X1ScreenTexts.emergencyReissue);
        expect(left.steps, isEmpty);
        final X1RecoveryVm bare = restoreVm(
          e: emergency(all),
          trusted: after,
          runnable: false,
        );
        expect(bare.headline, X1ScreenTexts.emergencyRestoreUnassembled);
        expect(bare.level, UiLevel.blocked);
        expect(bare.reasonCode, isNull);
        expect(bare.steps, isEmpty);
        expect(bare.noticeText, X1ScreenTexts.planBlockedNotice);
        final X1RecoveryVm refused = restoreVm(
          e: emergency(all),
          trusted: after,
          refused: true,
        );
        expect(refused.level, UiLevel.blocked);
        expect(refused.reasonCode, X1EmergencyRestoreCodes.liveRefused);
        expect(
          refused.headline,
          X1ScreenTexts.rejected(X1EmergencyRestoreCodes.liveRefused),
        );
        expect(refused.steps, isEmpty);
      });

      test('🔴 시작 전 · 손상 = 문 닫힘이면 막힘(X1_EMERGENCY_RESTORE_CLOSED · 시작 0) · 문 열림 = 시작 · 손상 아닌 거부 = 늘 막힘', () {
        final X1RecoveryVm closed = restoreVm(open: false, damaged: true);
        expect(closed.level, UiLevel.blocked);
        expect(closed.reasonCode, X1EmergencyRestoreCodes.closed);
        expect(closed.headline, X1ScreenTexts.emergencyRestoreBlocked);
        expect(closed.startAction, isNull);
        expect(closed.recoveryCodeSlotId, isNull);
        final X1RecoveryVm open = restoreVm(damaged: true);
        expect(open.startAction?.id, SafetyActionId.x1EmergencyStart);
        expect(open.recoveryCodeSlotId, X1SlotIds.recoveryCode);
        for (final bool o in <bool>[true, false]) {
          final X1RecoveryVm r = restoreVm(open: o, refused: true);
          expect(
            r.reasonCode,
            X1EmergencyRestoreCodes.liveRefused,
            reason: '$o',
          );
          expect(r.startAction, isNull);
        }
        // 멀쩡한 live = 그대로 X1_LIVE_EXISTS(손상 · 거부 사실보다 먼저).
        expect(
          restoreVm(live: true, damaged: true).reasonCode,
          X1RestoreResultCodes.liveExists,
        );
        // 손상 아님 · 거부 아님 = 오늘 시작 그대로.
        expect(
          restoreVm(open: false).startAction?.id,
          SafetyActionId.x1EmergencyStart,
        );
      });

      test('🔴 새 폰 받기 = 열리지 않은 live 도 «live 있음»(손상 · 거부 = 스캔 칸 0)', () {
        for (final (bool d, bool r) in <(bool, bool)>[
          (true, false),
          (false, true),
        ]) {
          final X1RecoveryVm vm = x1RecoveryVmOf(
            X1RecoveryFacts(
              routeKind: MigrationKind.plan,
              nowUtc: _now,
              planReceiveRunnable: true,
              liveDamaged: d,
              liveRefused: r,
            ),
          );
          expect(
            vm.reasonCode,
            X1RestoreResultCodes.liveExists,
            reason: '$d $r',
          );
          expect(vm.scanSlotId, isNull);
        }
      });

      test('🔴 거부 글자 다섯 = 하십시오체 · 줄표 0 · 일반 문장 아님', () {
        expect(X1EmergencyRestoreCodes.values, hasLength(5));
        expect(
          X1EmergencyRestoreCodes.values,
          contains(X1EmergencyRestoreCodes.reissueNotInVault),
        );
        final String generic = X1ScreenTexts.rejected('NOPE_R364');
        for (final String c in X1EmergencyRestoreCodes.values) {
          final String t = X1ScreenTexts.rejected(c);
          expect(t, isNot(generic), reason: c);
          expect(t.contains('—'), isFalse, reason: c);
          expect(RegExp(r'(니다|세요)\.?$').hasMatch(t), isTrue, reason: c);
        }
        for (final String t in <String>[
          X1ScreenTexts.emergencyRestoreTurn,
          X1ScreenTexts.emergencyRestoreNotice,
          X1ScreenTexts.emergencyRestoreUnassembled,
        ]) {
          expect(t.contains('—'), isFalse, reason: t);
          expect(RegExp(r'니다\.?$').hasMatch(t), isTrue, reason: t);
        }
      });
    });

    test('복구 기록이 있으면 복구 갈래가 이긴다(비상 기록 무시)', () {
      final X1RecoveryVm vm = x1RecoveryVmOf(
        X1RecoveryFacts(
          routeKind: MigrationKind.emergency,
          nowUtc: _now,
          run: X1RecoveryRunFacts(
            runId: _run,
            kind: MigrationKind.emergency,
            manifest: _manifest,
            gapRebuilt: false,
          ),
          emergency: emergency(const <X1ReissueRecord>[]),
          fencing: cfg,
          trustedNowUtc: _now,
        ),
      );
      expect(vm.reissue, isEmpty);
      expect(vm.fencing, isNull);
      expect(vm.restore, isNotNull);
    });

    test('🔴 비상 시작 거부 글자 · 다시 가능 = 경합 · 전송만', () {
      SafetyActionResult res(String? code) => x1ActionResultOf(
        id: SafetyActionId.x1EmergencyStart,
        actionRunId: 'c',
        code: code,
      );
      expect(
        res(LeaseRpcResultCodes.recoveryCodeInvalid).headline,
        '복구 코드가 맞지 않습니다',
      );
      expect(res(LeaseRpcResultCodes.recoveryCodeInvalid).retryable, isFalse);
      expect(res(LeaseRpcResultCodes.recoveryCodeRequired).retryable, isFalse);
      expect(res(LeaseRpcResultCodes.deviceNotEligible).retryable, isFalse);
      expect(res(LeaseRpcResultCodes.heldByOther).retryable, isTrue);
      for (final String c in <String>[
        SupabaseTimeResultCodes.network,
        SupabaseTimeResultCodes.server,
        SupabaseTimeResultCodes.badResponse,
        SupabaseTimeResultCodes.unauthorized,
      ]) {
        expect(res(c).retryable, isTrue, reason: c);
        expect(res(c).headline, '서버에 연결하지 못했습니다. 다시 하세요.');
      }
      for (final String c in <String>[
        SupabaseAuthResultCodes.notSignedIn,
        SupabaseTimeResultCodes.notConfigured,
        SupabaseTimeResultCodes.badConfig,
      ]) {
        expect(res(c).headline, 'Supabase 연결과 로그인을 먼저 마치세요');
        expect(res(c).retryable, isFalse);
      }
      expect(res(null).headline, '비상 복구를 시작했습니다');
    });
  });

  group('결과 글자', () {
    test('🔴 표본(x1_action_results) 머리 = 엔진 글자 · 등급 · 다시 가능', () {
      final Map<String, Object?> j = jsonDecode(
        File('../domain_contracts/fixtures/x1/x1_action_results.json')
            .readAsStringSync(),
      ) as Map<String, Object?>;
      for (final Object? o in j['rows']! as List<Object?>) {
        final SafetyActionResult want = SafetyActionResult.fromJson(
          o! as Map<String, Object?>,
        );
        final SafetyActionResult got = x1ActionResultOf(
          id: want.id,
          actionRunId: want.actionRunId,
          code: want.reasonCode,
        );
        expect(
          got.headline,
          _plain(want.headline),
          reason: '${want.id} ${want.reasonCode}',
        );
        expect(got.level, want.level, reason: '${want.id} ${want.reasonCode}');
        expect(
          got.retryable,
          want.retryable,
          reason: '${want.id} ${want.reasonCode}',
        );
        expect(got.reasonCode, want.reasonCode);
      }
    });

    test('🆕 381 ⓑ(R355) 표본(x1_plan_step_results) 넷 = 엔진 글자 · 등급 · 다시 가능 · 코드 = 계약 전량', () {
      final Map<String, Object?> j = jsonDecode(
        File('../domain_contracts/fixtures/x1/x1_plan_step_results.json')
            .readAsStringSync(),
      ) as Map<String, Object?>;
      final Set<String> seen = <String>{};
      for (final Object? o in j['rows']! as List<Object?>) {
        final SafetyActionResult want = SafetyActionResult.fromJson(
          o! as Map<String, Object?>,
        );
        final SafetyActionResult got = x1ActionResultOf(
          id: want.id,
          actionRunId: want.actionRunId,
          code: want.reasonCode,
        );
        expect(got.headline, _plain(want.headline), reason: want.reasonCode);
        expect(got.headline, isNot('진행하지 않았습니다'));
        expect(got.level, want.level, reason: want.reasonCode);
        expect(got.retryable, want.retryable, reason: want.reasonCode);
        seen.add(want.reasonCode!);
      }
      expect(seen, X1PlanStepResultCodes.values);
    });

    test('🆕 376(계약 v1.52 · R359) 표본(x1_plan_receive_results) 셋 = 엔진 받기 글자 · 등급 · 다시 가능 · 코드 = 계약 전량 = 엔진 셋', () {
      // 엔진 받기 코드 = 계약 사전(지역 글자 0 — 같은 상수).
      expect(X1ReceiveLocalCodes.values, X1PlanReceiveResultCodes.values);
      expect(
        X1ReceiveLocalCodes.ticketUnreadable,
        same(X1PlanReceiveResultCodes.ticketUnreadable),
      );
      final Map<String, Object?> j = jsonDecode(
        File('../domain_contracts/fixtures/x1/x1_plan_receive_results.json')
            .readAsStringSync(),
      ) as Map<String, Object?>;
      final Set<String> seen = <String>{};
      for (final Object? o in j['rows']! as List<Object?>) {
        final SafetyActionResult want = SafetyActionResult.fromJson(
          o! as Map<String, Object?>,
        );
        expect(want.id, SafetyActionId.x1RecoveryStep);
        final SafetyActionResult got = x1ActionResultOf(
          id: want.id,
          actionRunId: want.actionRunId,
          code: want.reasonCode,
        );
        expect(got.headline, _plain(want.headline), reason: want.reasonCode);
        expect(
          got.headline,
          isNot(X1ScreenTexts.rejected('NOT_A_CODE')),
          reason: want.reasonCode,
        );
        expect(got.level, want.level, reason: want.reasonCode);
        expect(got.retryable, want.retryable, reason: want.reasonCode);
        seen.add(want.reasonCode!);
      }
      expect(seen, X1PlanReceiveResultCodes.values);
    });

    test('🆕 427(계약 v1.54 · R368) 표본(x1_emergency_restore_results) 다섯 = 엔진 비상 복원 글자 · 등급 · 다시 가능 · 코드 = 계약 전량 = 엔진 다섯', () {
      // 엔진 비상 복원 코드 = 계약 사전(지역 글자 0 — 같은 상수).
      expect(
        X1EmergencyRestoreCodes.values,
        X1EmergencyRestoreResultCodes.values,
      );
      for (final (String engine, String contract) in <(String, String)>[
        (X1EmergencyRestoreCodes.closed, X1EmergencyRestoreResultCodes.closed),
        (
          X1EmergencyRestoreCodes.reissueIncomplete,
          X1EmergencyRestoreResultCodes.reissueIncomplete,
        ),
        (
          X1EmergencyRestoreCodes.liveRefused,
          X1EmergencyRestoreResultCodes.liveRefused,
        ),
        (
          X1EmergencyRestoreCodes.dayStamped,
          X1EmergencyRestoreResultCodes.dayStamped,
        ),
        (
          X1EmergencyRestoreCodes.reissueNotInVault,
          X1EmergencyRestoreResultCodes.reissueNotInVault,
        ),
      ]) {
        expect(engine, same(contract));
      }
      final Map<String, Object?> j = jsonDecode(
        File(
          '../domain_contracts/fixtures/x1/x1_emergency_restore_results.json',
        ).readAsStringSync(),
      ) as Map<String, Object?>;
      final Set<String> seen = <String>{};
      for (final Object? o in j['rows']! as List<Object?>) {
        final SafetyActionResult want = SafetyActionResult.fromJson(
          o! as Map<String, Object?>,
        );
        final SafetyActionResult got = x1ActionResultOf(
          id: want.id,
          actionRunId: want.actionRunId,
          code: want.reasonCode,
        );
        expect(got.headline, _plain(want.headline), reason: want.reasonCode);
        expect(
          got.headline,
          isNot(X1ScreenTexts.rejected('NOT_A_CODE')),
          reason: want.reasonCode,
        );
        expect(got.level, want.level, reason: want.reasonCode);
        expect(got.retryable, want.retryable, reason: want.reasonCode);
        seen.add(want.reasonCode!);
      }
      expect(seen, X1EmergencyRestoreResultCodes.values);
    });

    test('🆕 D9f2c 넘김 QR 칸 글자 = 사실 문장(코드 · 숫자 0)', () {
      for (final String t in <String>[
        X1ScreenTexts.ticketQrLabel,
        X1ScreenTexts.ticketReissueButton,
        X1ScreenTexts.ticketNotHeld,
        X1ScreenTexts.ticketExpired,
        X1ScreenTexts.ticketReissued,
        X1ScreenTexts.ticketReissueUnfinished,
      ]) {
        expect(t, isNotEmpty);
        expect(t, isNot(contains('X1_')));
        expect(t, isNot(matches(RegExp(r'\d'))));
      }
    });

    test('X1 밖 동작 = ArgumentError · 모르는 코드 = 일반 문장', () {
      expect(
        () => x1ActionResultOf(
          id: SafetyActionId.reconClear,
          actionRunId: 'a',
          code: null,
        ),
        throwsArgumentError,
      );
      expect(
        x1ActionResultOf(
          id: SafetyActionId.x1PlanStep,
          actionRunId: 'a',
          code: 'ZZZ',
        ).headline,
        '진행하지 않았습니다',
      );
    });
  });
}
