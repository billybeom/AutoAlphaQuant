// E11p4a — 온보딩 단계 목록 · 상세 VM 짓기(설계 13 §8 R122) · 표본 = domain_contracts v1.16 픽스처.

import 'dart:convert';
import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';

Map<String, Object?> _row(String name) {
  final Map<String, Object?> env = jsonDecode(
    File('../domain_contracts/fixtures/m8/$name.json').readAsStringSync(),
  ) as Map<String, Object?>;
  return (env['rows']! as List<Object?>).first! as Map<String, Object?>;
}

OnboardingStepsVm _steps(String name) => OnboardingStepsVm.fromJson(_row(name));

/// 픽스처 행 → 사실(게이트 UNKNOWN = 원천 없음).
Map<String, OnboardingStepFact> _factsOf(OnboardingStepsVm vm) =>
    <String, OnboardingStepFact>{
      for (final OnboardingStep s in vm.rows)
        s.stepId: s.gate?.state == GateState.unknown
            ? const OnboardingStepFact.unknown()
            : OnboardingStepFact(
                state: s.state,
                verifiedUntil: s.verifiedUntil,
                failureReasonCode: s.failureReasonCode,
              ),
    };

final DateTime _now = DateTime.utc(2026, 11, 15, 1);

/// 🆕 R307(01 §56 K458) — o_09 = o_10 뒤. v1.16 표본 `_steps_fresh` · `_steps_advisory` 는 그 앞에 만든 것이라 o_09 게이트가 비어 있다
/// (o_02 · o_03 선례와 같다 — 표본 = 예시 · 차례 규칙 = 카탈로그).
const GateBadge _o09Order = GateBadge(
  code: 'STEP_ORDER',
  label: '앞 단계(healthchecks.io 연결)가 끝나야 열립니다',
  state: GateState.block,
);

void main() {
  test(
    '🔴 자동 매매 = 표본 `_steps_fresh` 그대로(글자 · 차례 · 필수도 · 경고 · 기한 · 실패 · 게이트 · 링크)',
    () {
      final OnboardingStepsVm want = _steps('onboarding_steps_fresh');
      final OnboardingStepsVm got = onboardingStepsVmOf(
        mode: OperatingMode.autoTrade,
        facts: _factsOf(want),
        nowUtc: _now,
      );
      // 🔵 o_02 의 «열렸습니다» 게이트는 표본의 예시다 — 기기 원장(o_01)의 원천이 없어 앞 단계 조건을 두지 않는다(R122 O4).
      final OnboardingStepsVm adj = want.copyWith(
        rows: <OnboardingStep>[
          for (final OnboardingStep s in want.rows)
            if (s.stepId == 'o_02')
              s.copyWith(gate: null)
            else if (s.stepId == 'o_09')
              s.copyWith(gate: _o09Order)
            else
              s,
        ],
      );
      expect(got.rows.length, adj.rows.length);
      for (int i = 0; i < got.rows.length; i++) {
        expect(got.rows[i], adj.rows[i], reason: adj.rows[i].stepId);
      }
      expect(got, adj);
    },
  );

  test('🔴 투자 안내 = 표본 `_steps_advisory`(o_12 넷째 · 권장 · o_06 · o_13 없음 · 제목 · 이유 바뀜)', () {
    final OnboardingStepsVm want = _steps('onboarding_steps_advisory');
    final OnboardingStepsVm got = onboardingStepsVmOf(
      mode: OperatingMode.advisory,
      facts: _factsOf(want),
      nowUtc: _now,
    );
    // 🔵 표본은 o_03 게이트를 비워 두었다 — 앞 단계(모의 앱키)가 끝나기 전 = 막힘(R122 O4 · `_steps_fresh` 와 같은 규칙).
    final List<OnboardingStep> adj = <OnboardingStep>[
      for (final OnboardingStep s in want.rows)
        s.stepId == 'o_03'
            ? s.copyWith(
                gate: const GateBadge(
                  code: 'STEP_ORDER',
                  label: '앞 단계(모의 앱키)가 끝나야 열립니다',
                  state: GateState.block,
                ),
              )
            : s.stepId == 'o_09'
            ? s.copyWith(gate: _o09Order)
            : s,
    ];
    expect(got.rows, adj);
    expect(got.progressText, want.progressText);
    expect(got.finishDeepLink, isNull);
  });

  test('🔴 고르기 전 = 표본 `_steps_empty`(행 0 · 빈 문장)', () {
    expect(
      onboardingStepsVmOf(mode: null, facts: const {}, nowUtc: _now),
      _steps('onboarding_steps_empty'),
    );
  });

  group('🔴 마무리 링크(K17)', () {
    Map<String, OnboardingStepFact> all(StepState s) =>
        <String, OnboardingStepFact>{
          for (final String id in onboardingStepIds)
            id: OnboardingStepFact(state: s),
        };

    test('필수 전부 VERIFIED ∧ 게이트 열림 = 링크 · 권장 남음 = 그래도 링크(경고만)', () {
      final Map<String, OnboardingStepFact> f = all(StepState.verified)
        ..['o_05'] = const OnboardingStepFact(state: StepState.notStarted);
      final OnboardingStepsVm vm = onboardingStepsVmOf(
        mode: OperatingMode.autoTrade,
        facts: f,
        nowUtc: _now,
      );
      expect(vm.finishDeepLink, AppRoutes.onboardingFinish);
      expect(
        vm.rows
            .singleWhere((OnboardingStep s) => s.stepId == 'o_05')
            .warningLabel,
        kOnboardingRecommendedWarning,
      );
      expect(vm.progressText, '11/12 완료');
      // 권장이라도 VERIFIED = 경고 없음.
      expect(
        vm.rows
            .singleWhere((OnboardingStep s) => s.stepId == 'o_06')
            .warningLabel,
        isNull,
      );
    });

    test('권장 단계는 원천이 없어도 게이트를 달지 않는다(투자 안내 o_11 = 권장)', () {
      final OnboardingStepsVm vm = onboardingStepsVmOf(
        mode: OperatingMode.advisory,
        facts: const <String, OnboardingStepFact>{},
        nowUtc: _now,
      );
      final OnboardingStep o11 = vm.rows.singleWhere(
        (OnboardingStep s) => s.stepId == 'o_11',
      );
      expect(o11.requirement, StepRequirement.recommended);
      expect(o11.gate, isNull);
      // 같은 단계가 자동 매매(필수)면 원천 없음 = UNKNOWN.
      expect(
        onboardingStepsVmOf(
              mode: OperatingMode.autoTrade,
              facts: const <String, OnboardingStepFact>{},
              nowUtc: _now,
            ).rows
            .singleWhere((OnboardingStep s) => s.stepId == 'o_11')
            .gate
            ?.state,
        GateState.unknown,
      );
    });

    test('필수 하나 원천 없음 = 게이트 UNKNOWN · 링크 없음 · 권장 · 선택 원천 없음 = 게이트 없음', () {
      final Map<String, OnboardingStepFact> f = all(StepState.verified)
        ..['o_07'] = const OnboardingStepFact.unknown()
        ..['o_05'] = const OnboardingStepFact.unknown()
        ..['o_13'] = const OnboardingStepFact.unknown();
      final OnboardingStepsVm vm = onboardingStepsVmOf(
        mode: OperatingMode.autoTrade,
        facts: f,
        nowUtc: _now,
      );
      OnboardingStep row(String id) =>
          vm.rows.singleWhere((OnboardingStep s) => s.stepId == id);
      expect(row('o_07').gate?.state, GateState.unknown);
      expect(row('o_07').state, StepState.notStarted);
      expect(row('o_05').gate, isNull);
      expect(row('o_13').gate, isNull);
      expect(vm.finishDeepLink, isNull);
    });

    test('필수 하나 진행 중(게이트 없음) = 링크 없음 — 게이트가 아니라 필수 완료가 막는다', () {
      // 🆕 R307 — o_09 는 이제 o_10 뒤(게이트 있음)라 앞 단계 없는 필수 o_08 로 본다.
      final Map<String, OnboardingStepFact> f = all(StepState.verified)
        ..['o_08'] = const OnboardingStepFact(state: StepState.inProgress);
      final OnboardingStepsVm vm = onboardingStepsVmOf(
        mode: OperatingMode.autoTrade,
        facts: f,
        nowUtc: _now,
      );
      expect(
        vm.rows.singleWhere((OnboardingStep s) => s.stepId == 'o_08').gate,
        isNull,
      );
      expect(vm.finishDeepLink, isNull);
    });

    test('🆕 R307 o_09 진행 중 ∧ o_10 VERIFIED = 게이트 열림 · 링크 없음(필수 완료가 막는다)', () {
      final Map<String, OnboardingStepFact> f = all(StepState.verified)
        ..['o_09'] = const OnboardingStepFact(state: StepState.inProgress);
      final OnboardingStepsVm vm = onboardingStepsVmOf(
        mode: OperatingMode.autoTrade,
        facts: f,
        nowUtc: _now,
      );
      expect(
        vm.rows
            .singleWhere((OnboardingStep s) => s.stepId == 'o_09')
            .gate
            ?.code,
        'STEP_OPEN',
      );
      expect(vm.finishDeepLink, isNull);
    });

    test('필수 하나 VERIFIED 아님 = 링크 없음 · 앞 단계 막힘은 원천 없음보다 먼저', () {
      final Map<String, OnboardingStepFact> f = all(StepState.verified)
        ..['o_02'] = const OnboardingStepFact(state: StepState.failed)
        ..['o_03'] = const OnboardingStepFact.unknown();
      final OnboardingStepsVm vm = onboardingStepsVmOf(
        mode: OperatingMode.autoTrade,
        facts: f,
        nowUtc: _now,
      );
      final OnboardingStep o3 = vm.rows.singleWhere(
        (OnboardingStep s) => s.stepId == 'o_03',
      );
      expect(o3.gate?.code, 'STEP_ORDER');
      expect(o3.gate?.state, GateState.block);
      expect(vm.finishDeepLink, isNull);
    });
  });

  test('🔴 기한 글자 = KST 날짜 · 지났거나 EXPIRED = «에 만료됨» · 남음 = «까지»', () {
    OnboardingStep o1(OnboardingStepFact f) => onboardingStepsVmOf(
      mode: OperatingMode.autoTrade,
      facts: <String, OnboardingStepFact>{'o_01': f},
      nowUtc: _now,
    ).rows.first;
    // 2026-11-29T15:00Z = KST 11-30 00:00.
    expect(
      o1(
        OnboardingStepFact(
          state: StepState.verified,
          verifiedUntil: DateTime.utc(2026, 11, 29, 15),
        ),
      ).verifiedUntilText,
      '2026-11-30까지',
    );
    expect(
      o1(
        OnboardingStepFact(
          state: StepState.verified,
          verifiedUntil: DateTime.utc(2026, 11, 14),
        ),
      ).verifiedUntilText,
      '2026-11-14에 만료됨',
    );
    expect(
      o1(
        OnboardingStepFact(
          state: StepState.expired,
          verifiedUntil: DateTime.utc(2026, 12, 1),
        ),
      ).verifiedUntilText,
      '2026-12-01에 만료됨',
    );
    expect(
      o1(const OnboardingStepFact(state: StepState.verified)).verifiedUntilText,
      isNull,
    );
  });

  test('🔴 실패 = 문장 필수 — 사전에 없는 코드 · 코드 없는 FAILED = 되돌림 문장', () {
    OnboardingStep o5(OnboardingStepFact f) => onboardingStepsVmOf(
      mode: OperatingMode.autoTrade,
      facts: <String, OnboardingStepFact>{'o_05': f},
      nowUtc: _now,
    ).rows.singleWhere((OnboardingStep s) => s.stepId == 'o_05');
    expect(
      o5(
        const OnboardingStepFact(
          state: StepState.failed,
          failureReasonCode: 'SOMETHING_NEW',
        ),
      ).failureText,
      kOnboardingFailureFallback,
    );
    expect(
      o5(const OnboardingStepFact(state: StepState.failed)).failureText,
      kOnboardingFailureFallback,
    );
    expect(
      o5(const OnboardingStepFact(state: StepState.verified)).failureText,
      isNull,
    );
  });

  test('🆕 R501(미결 769) o_05 — 꺼져 있으면 단계 화면이 그 글을 말한다 · 켜짐 · 묻기 전 = 없음 · 다른 단계는 그대로', () {
    OnboardingStepDetailVm at(String id, OnboardingStepFact f) =>
        onboardingStepDetailVmOf(
          stepId: id,
          mode: OperatingMode.advisory,
          facts: <String, OnboardingStepFact>{id: f},
          nowUtc: _now,
        );
    final OnboardingStepDetailVm denied = at(
      'o_05',
      const OnboardingStepFact(
        state: StepState.failed,
        failureReasonCode: 'PERMISSION_DENIED',
      ),
    );
    expect(denied.howText, '알림 권한이 꺼져 있습니다. 휴대폰 설정에서 켠 뒤 다시 확인하세요.');
    expect(denied.howText, denied.step!.failureText);
    for (final StepState s in <StepState>[
      StepState.notStarted,
      StepState.verified,
    ]) {
      expect(at('o_05', OnboardingStepFact(state: s)).howText, isNull);
    }
    expect(
      at(
        'o_11',
        const OnboardingStepFact(
          state: StepState.failed,
          failureReasonCode: SurvivalProbeCodes.fgsStopped,
        ),
      ).howText,
      at('o_11', const OnboardingStepFact(state: StepState.notStarted)).howText,
    );
  });

  group('🆕 R305 · R306 — o_03 · o_11 글자', () {
    OnboardingStep at(String id, OnboardingStepFact f) => onboardingStepsVmOf(
      mode: OperatingMode.autoTrade,
      facts: <String, OnboardingStepFact>{
        'o_02': const OnboardingStepFact(state: StepState.verified),
        id: f,
      },
      nowUtc: _now,
    ).rows.singleWhere((OnboardingStep s) => s.stepId == id);

    test('o_03 — 통과 글자 · SAF-309 거부 둘 = 문장(되돌림 문장 아님)', () {
      expect(
        at(
          'o_03',
          const OnboardingStepFact(state: StepState.verified),
        ).verificationLabel,
        '절세계좌 판정 1회 통과',
      );
      for (final String code in <String>[
        Saf309Codes.denyTaxableAccount,
        Saf309Codes.denyUnverifiedFailClosed,
      ]) {
        final OnboardingStep s = at(
          'o_03',
          OnboardingStepFact(state: StepState.failed, failureReasonCode: code),
        );
        expect(s.failureText, isNot(kOnboardingFailureFallback), reason: code);
        expect(s.failureText, isNot(contains('SAF')), reason: code);
      }
    });

    test('o_11 — 진행 중 · 통과 글자 · 🔴 실측 코드 전부에 문장이 있다', () {
      expect(
        at(
          'o_11',
          const OnboardingStepFact(state: StepState.inProgress),
        ).verificationLabel,
        '5분 확인 중입니다. 앱을 강제 종료하지 말고 5분 뒤 다시 보세요.',
      );
      expect(
        at(
          'o_11',
          const OnboardingStepFact(state: StepState.verified),
        ).verificationLabel,
        '상시 알림 5분 유지 · 정확한 알람 1회',
      );
      final Set<String> texts = <String>{};
      for (final String code in SurvivalProbeCodes.values) {
        final OnboardingStep s = at(
          'o_11',
          OnboardingStepFact(state: StepState.failed, failureReasonCode: code),
        );
        expect(s.failureText, isNot(kOnboardingFailureFallback), reason: code);
        texts.add(s.failureText!);
      }
      // 조치가 다르면 문장도 다르다.
      expect(texts, hasLength(SurvivalProbeCodes.values.length));
    });

    test('상세 — o_03 · o_11 = 동작 0 · 슬롯 0 · 어떻게 확인하나만(사람이 누르는 것이 없다)', () {
      for (final String id in <String>['o_03', 'o_11']) {
        final OnboardingStepDetailVm d = onboardingStepDetailVmOf(
          stepId: id,
          mode: OperatingMode.autoTrade,
          facts: const <String, OnboardingStepFact>{
            'o_02': OnboardingStepFact(state: StepState.verified),
          },
          nowUtc: _now,
        );
        expect(d.verify, isNull, reason: id);
        expect(d.secretSlotId, isNull, reason: id);
        expect(d.howText, isNotNull, reason: id);
      }
      final OnboardingStepDetailVm o11 = onboardingStepDetailVmOf(
        stepId: 'o_11',
        mode: OperatingMode.autoTrade,
        facts: const <String, OnboardingStepFact>{},
        nowUtc: _now,
      );
      expect(o11.whereText, contains('알람 및 리마인더'));
      expect(o11.howText, contains('이 화면을 열면 5분 확인을 시작합니다'));
    });
  });

  group('🔴 단계 상세(K18)', () {
    final Map<String, OnboardingStepFact> facts = _factsOf(
      _steps('onboarding_steps_fresh'),
    );
    OnboardingStepDetailVm detail(String id) => onboardingStepDetailVmOf(
      stepId: id,
      mode: OperatingMode.autoTrade,
      facts: facts,
      nowUtc: _now,
    );

    test(
      'o_02 = 표본 `_step_detail_kis_mock` 의 글자 · 검증 동작 · 슬롯 · 단계 = 목록과 같은 객체',
      () {
        final OnboardingStepDetailVm want = OnboardingStepDetailVm.fromJson(
          _row('onboarding_step_detail_kis_mock'),
        );
        final OnboardingStepDetailVm got = detail('o_02');
        expect(got.whereText, want.whereText);
        expect(got.howText, want.howText);
        expect(got.verify, want.verify);
        expect(got.secretSlotId, want.secretSlotId);
        expect(got.missingLabel, isNull);
        expect(
          got.step,
          onboardingStepsVmOf(
            mode: OperatingMode.autoTrade,
            facts: facts,
            nowUtc: _now,
          ).rows.singleWhere((OnboardingStep s) => s.stepId == 'o_02'),
        );
      },
    );

    test('🆕 E11k-c(R206) · d2(R216) o_07 ② 전 = 표본 `_step_detail_supabase` 의 글자 · 연결 확인 동작 · 연결 슬롯', () {
      final OnboardingStepDetailVm want = OnboardingStepDetailVm.fromJson(
        _row('onboarding_step_detail_supabase'),
      );
      final OnboardingStepDetailVm got = onboardingStepDetailVmOf(
        stepId: 'o_07',
        mode: OperatingMode.autoTrade,
        facts: <String, OnboardingStepFact>{
          ...facts,
          'o_07': const OnboardingStepFact(state: StepState.notStarted),
        },
        nowUtc: _now,
      );
      expect(got.whereText, want.whereText);
      expect(got.howText, want.howText);
      expect(got.verify, want.verify);
      expect(got.secretSlotId, want.secretSlotId);
      expect(got.secretSlotId, OnboardingSlotIds.supabaseConnect);
      expect(got.step!.title, want.step!.title);
      expect(got.step!.whyLine, want.step!.whyLine);
    });

    // 🆕 R491(미결 743) — «연결»에서 연 o_07(처음 설정이 끝난 폰): 전에는 VERIFIED 로 굳어 로그인 칸이 나올 수 없었다.
    group('🔴 R491 처음 설정이 끝난 뒤의 o_07 = 다시 로그인하는 화면', () {
      OnboardingStepDetailVm of(StepState? st, {bool settled = true}) =>
          onboardingStepDetailVmOf(
            stepId: 'o_07',
            mode: OperatingMode.autoTrade,
            facts: <String, OnboardingStepFact>{
              ...facts,
              if (st != null) 'o_07': OnboardingStepFact(state: st),
            },
            nowUtc: _now,
            settled: settled,
          );

      for (final StepState st in StepState.values) {
        final bool broken = st == StepState.failed;
        test(
          '${st.name} = ${broken ? '주소 · 공개 키 칸(서버가 연결 값을 거절했다)' : '로그인 칸'}',
          () {
            final OnboardingStepDetailVm got = of(st);
            expect(
              (got.secretSlotId, got.verify!.id),
              broken
                  ? (
                      OnboardingSlotIds.supabaseConnect,
                      SettingsActionId.connectionTest,
                    )
                  : (
                      OnboardingSlotIds.supabaseLogin,
                      SettingsActionId.supabaseSignIn,
                    ),
            );
            expect(got.missingLabel, isNull);
            // 이미 끝난 SQL 을 «남았다»고 하지 않는다.
            expect(got.howText, isNot(contains('SQL')));
            expect(got.howText, isNotEmpty);
            // 값을 어디서 받는지는 처음 설정과 같은 글이다.
            expect(
              got.whereText,
              of(
                broken ? StepState.notStarted : StepState.inProgress,
                settled: false,
              ).whereText,
            );
          },
        );
      }

      test('다른 단계 = 무관', () {
        OnboardingStepDetailVm github({required bool settled}) =>
            onboardingStepDetailVmOf(
              stepId: 'o_08',
              mode: OperatingMode.autoTrade,
              facts: const <String, OnboardingStepFact>{
                'o_08': OnboardingStepFact(state: StepState.verified),
              },
              nowUtc: _now,
              settled: settled,
            );
        expect(github(settled: true), github(settled: false));
        expect(
          github(settled: true).secretSlotId,
          OnboardingSlotIds.githubArchive,
        );
      });
    });

    // 🆕 R505(미결 781) — 처음 설정 중의 o_07: 끝났으면 끝났다고 말하고, 주소 · 키를 다시 넣을 길이 늘 있다.
    group('🔴 R505 처음 설정 중의 o_07 = 막다른 길 없음', () {
      OnboardingStepDetailVm of(
        StepState st, {
        String stepId = 'o_07',
        bool settled = false,
        bool reconnect = false,
      }) => onboardingStepDetailVmOf(
        stepId: stepId,
        mode: OperatingMode.autoTrade,
        facts: <String, OnboardingStepFact>{
          ...facts,
          stepId: OnboardingStepFact(state: st),
        },
        nowUtc: _now,
        settled: settled,
        reconnect: reconnect,
      );

      test('끝난 단계 = 끝났다는 말 · 누를 동작 0 · 빈 주소 칸으로 돌아가지 않는다', () {
        final OnboardingStepDetailVm got = of(StepState.verified);
        expect(got.howText, startsWith('Supabase 연결을 마쳤습니다.'));
        expect(got.whereText, isNull);
        expect(got.verify, isNull);
        expect(got.secretSlotId, OnboardingSlotIds.supabaseLogin);
      });

      for (final StepState st in <StepState>[
        StepState.inProgress,
        StepState.verified,
      ]) {
        test('${st.name}에서 «다시 넣기» = 주소 · 공개 키 칸과 연결 확인', () {
          final OnboardingStepDetailVm got = of(st, reconnect: true);
          final OnboardingStepDetailVm first = of(StepState.notStarted);
          expect(got.secretSlotId, OnboardingSlotIds.supabaseConnect);
          expect(got.verify, first.verify);
          expect(got.whereText, first.whereText);
          expect(got.howText, first.howText);
        });
      }

      test('끝난 폰(settled) · 다른 단계 = «다시 넣기»를 보지 않는다', () {
        expect(
          of(StepState.verified, settled: true, reconnect: true),
          of(StepState.verified, settled: true),
        );
        expect(
          of(StepState.verified, stepId: 'o_08', reconnect: true),
          of(StepState.verified, stepId: 'o_08'),
        );
      });
    });

    // 🆕 R496(미결 746) — 감시 보드에서 연 o_10(처음 설정이 끝난 폰).
    group('🔴 R496 처음 설정이 끝난 뒤의 o_10 = 키 바꾸기', () {
      OnboardingStepDetailVm of(StepState? st, {bool settled = true}) =>
          onboardingStepDetailVmOf(
            stepId: 'o_10',
            mode: OperatingMode.autoTrade,
            facts: <String, OnboardingStepFact>{
              if (st != null) 'o_10': OnboardingStepFact(state: st),
            },
            nowUtc: _now,
            settled: settled,
          );

      for (final StepState? st in <StepState?>[null, ...StepState.values]) {
        test(
          '${st?.name ?? '이 폰의 기록 없음'} = 같은 키 칸 · 같은 동작 · 다른 프로젝트로 옮길 때 할 일',
          () {
            final OnboardingStepDetailVm got = of(st);
            final OnboardingStepDetailVm first = of(st, settled: false);
            expect(got.missingLabel, isNull);
            expect(got.secretSlotId, OnboardingSlotIds.healthchecksConnect);
            expect(got.verify, first.verify);
            expect(got.verify!.args, <String, String>{
              'target': 'HEALTHCHECKS',
            });
            expect(got.whereText, first.whereText);
            expect(got.howText, isNot(first.howText));
            // 예전 프로젝트의 체크를 그대로 두면 거기서 «멈춤» 알림이 온다.
            expect(got.howText, contains('예전 프로젝트'));
            expect(got.howText, contains('멈추거나 지우세요'));
          },
        );
      }

      test('처음 설정 중 = 예전 글 그대로', () {
        expect(
          of(StepState.verified, settled: false).howText,
          contains('운영 방식에 맞는 감시 체크를 만든 뒤'),
        );
      });
    });

    test('R216 o_07 원천 없음 · 실패 = 연결 칸 그대로(진행 중만 로그인 칸)', () {
      OnboardingStepDetailVm of(Map<String, OnboardingStepFact> f) =>
          onboardingStepDetailVmOf(
            stepId: 'o_07',
            mode: OperatingMode.autoTrade,
            facts: f,
            nowUtc: _now,
          );
      final OnboardingStepDetailVm none = of(
        const <String, OnboardingStepFact>{},
      );
      expect(none.secretSlotId, OnboardingSlotIds.supabaseConnect);
      expect(none.verify!.id, SettingsActionId.connectionTest);
      final OnboardingStepDetailVm failed = of(
        const <String, OnboardingStepFact>{
          'o_07': OnboardingStepFact(state: StepState.failed),
        },
      );
      expect(failed.secretSlotId, OnboardingSlotIds.supabaseConnect);
      expect(failed.verify!.id, SettingsActionId.connectionTest);
    });

    test('🆕 E11k-d2(R216) o_07 진행 중(② 통과) = 표본 `_step_detail_supabase_login` 의 글자 · 로그인 동작 · 로그인 슬롯 · 확인 글자', () {
      final OnboardingStepDetailVm want = OnboardingStepDetailVm.fromJson(
        _row('onboarding_step_detail_supabase_login'),
      );
      final OnboardingStepDetailVm got = onboardingStepDetailVmOf(
        stepId: 'o_07',
        mode: OperatingMode.autoTrade,
        facts: <String, OnboardingStepFact>{
          ...facts,
          'o_07': const OnboardingStepFact(state: StepState.inProgress),
        },
        nowUtc: _now,
      );
      expect(got.whereText, want.whereText);
      expect(got.howText, want.howText);
      expect(got.verify, want.verify);
      expect(got.secretSlotId, want.secretSlotId);
      expect(got.secretSlotId, OnboardingSlotIds.supabaseLogin);
      expect(got.step!.state, StepState.inProgress);
      expect(got.step!.verificationLabel, want.step!.verificationLabel);
    });

    test('🆕 R216 로그인됨(사실 stage SIGNED_IN) = 확인 글자만 바뀜 · 상태 · 슬롯 · 동작 그대로', () {
      final OnboardingStepDetailVm got = onboardingStepDetailVmOf(
        stepId: 'o_07',
        mode: OperatingMode.autoTrade,
        facts: <String, OnboardingStepFact>{
          ...facts,
          'o_07': const OnboardingStepFact(
            state: StepState.inProgress,
            stage: kOnboardingStageSignedIn,
          ),
        },
        nowUtc: _now,
      );
      expect(got.step!.state, StepState.inProgress);
      expect(got.step!.verificationLabel, '로그인됨: SQL 단계가 남았습니다');
      expect(got.secretSlotId, OnboardingSlotIds.supabaseLogin);
      expect(got.verify!.id, SettingsActionId.supabaseSignIn);
      String? label(String id, OnboardingStepFact f) =>
          onboardingStepsVmOf(
                mode: OperatingMode.autoTrade,
                facts: <String, OnboardingStepFact>{id: f},
                nowUtc: _now,
              ).rows
              .singleWhere((OnboardingStep s) => s.stepId == id)
              .verificationLabel;
      // 모르는 stage = 기본 진행 중 글자.
      expect(
        label(
          'o_07',
          const OnboardingStepFact(state: StepState.inProgress, stage: 'X'),
        ),
        '서버 시각 확인됨: 로그인과 SQL 단계가 남았습니다',
      );
      // 진행 중이 아니면 stage 를 보지 않는다.
      expect(
        label(
          'o_07',
          const OnboardingStepFact(
            state: StepState.failed,
            stage: kOnboardingStageSignedIn,
          ),
        ),
        '기기 정보 저장하고 다시 읽기 1회',
      );
      // 다른 단계에 stage 를 붙여도 그 단계 글자 그대로(o_02).
      expect(
        label(
          'o_02',
          const OnboardingStepFact(
            state: StepState.inProgress,
            stage: kOnboardingStageSignedIn,
          ),
        ),
        '토큰 발급 + 모의 잔고 조회 1회',
      );
    });

    test('🆕 R287 o_07 왕복이 통과하지 못한 까닭 = 확인 글자만(상태 · 슬롯 · 동작 무변경)', () {
      final Map<String, String> want = <String, String>{
        kOnboardingStageSignedIn: 'SQL 단계가 남았습니다',
        kOnboardingStageSignupOpen: '새 사용자 가입이 열려 있습니다',
        kOnboardingStageDeviceBlocked: '은퇴했거나 회수된 기기입니다',
        kOnboardingStageUnreachable: '서버에 연결하지 못해',
        kOnboardingStageRejected: '서버가 확인을 받아 주지 않았습니다',
      };
      final Set<String> seen = <String>{};
      for (final MapEntry<String, String> e in want.entries) {
        final OnboardingStepDetailVm vm = onboardingStepDetailVmOf(
          stepId: 'o_07',
          mode: OperatingMode.autoTrade,
          facts: <String, OnboardingStepFact>{
            'o_07': OnboardingStepFact(
              state: StepState.inProgress,
              stage: e.key,
            ),
          },
          nowUtc: _now,
        );
        final String label = vm.step!.verificationLabel!;
        expect(label, startsWith('로그인됨: '));
        expect(label, contains(e.value));
        seen.add(label);
        expect(vm.step!.state, StepState.inProgress);
        expect(vm.secretSlotId, OnboardingSlotIds.supabaseLogin);
        expect(vm.verify!.id, SettingsActionId.supabaseSignIn);
      }
      expect(seen, hasLength(want.length));
    });

    test('🆕 R287 o_01 = 등록 동작 0 · 어떻게 확인하나 = 연결 단계에서 함께', () {
      final OnboardingStepDetailVm vm = onboardingStepDetailVmOf(
        stepId: 'o_01',
        mode: OperatingMode.autoTrade,
        facts: const <String, OnboardingStepFact>{},
        nowUtc: _now,
      );
      expect(vm.howText, contains('Supabase 연결 단계'));
      expect(vm.verify, isNull);
      expect(vm.secretSlotId, isNull);
    });

    test(
      '🆕 R206 o_07 확인 글자 = 진행 중만 · 시작 전 = 없음 · 그 밖 상태 = 카탈로그 기본(🆕 R287 왕복)',
      () {
        String? label(StepState? st) =>
            onboardingStepsVmOf(
                  mode: OperatingMode.autoTrade,
                  facts: <String, OnboardingStepFact>{
                    'o_07': st == null
                        ? const OnboardingStepFact.unknown()
                        : OnboardingStepFact(state: st),
                  },
                  nowUtc: _now,
                ).rows
                .singleWhere((OnboardingStep s) => s.stepId == 'o_07')
                .verificationLabel;
        expect(label(StepState.inProgress), '서버 시각 확인됨: 로그인과 SQL 단계가 남았습니다');
        expect(label(StepState.notStarted), isNull);
        expect(label(null), isNull);
        expect(label(StepState.verified), '기기 정보 저장하고 다시 읽기 1회');
        expect(label(StepState.failed), '기기 정보 저장하고 다시 읽기 1회');
        // 다른 단계의 진행 중 = 그 단계의 기본 확인 글자 그대로(o_02).
        expect(
          onboardingStepsVmOf(
                mode: OperatingMode.autoTrade,
                facts: const <String, OnboardingStepFact>{
                  'o_02': OnboardingStepFact(state: StepState.inProgress),
                },
                nowUtc: _now,
              ).rows
              .singleWhere((OnboardingStep s) => s.stepId == 'o_02')
              .verificationLabel,
          '토큰 발급 + 모의 잔고 조회 1회',
        );
      },
    );

    group('🆕 R307 o_10 · o_09(계약 v1.48 01 §56)', () {
      OnboardingStepDetailVm of(
        String id,
        Map<String, OnboardingStepFact> f, {
        OperatingMode mode = OperatingMode.autoTrade,
      }) => onboardingStepDetailVmOf(
        stepId: id,
        mode: mode,
        facts: f,
        nowUtc: _now,
      );
      OnboardingStepDetailVm want(String name) =>
          OnboardingStepDetailVm.fromJson(_row(name));
      const OnboardingStepFact verified = OnboardingStepFact(
        state: StepState.verified,
      );
      const OnboardingStepFact notStarted = OnboardingStepFact(
        state: StepState.notStarted,
      );
      const OnboardingStepFact inProgress = OnboardingStepFact(
        state: StepState.inProgress,
      );

      test(
        'o_10 = 표본 `_step_detail_healthchecks` 통째(글자 · 연결 확인 · 두 키 슬롯 · 게이트 0)',
        () {
          final OnboardingStepDetailVm got = of(
            'o_10',
            <String, OnboardingStepFact>{'o_10': notStarted},
          );
          expect(got, want('onboarding_step_detail_healthchecks'));
          expect(got.secretSlotId, OnboardingSlotIds.healthchecksConnect);
          expect(got.verify!.args, <String, String>{
            'target': ConnectionTargetCodes.healthchecks,
          });
        },
      );

      test(
        'o_09 보내기 전(o_10 VERIFIED) = 표본 `_notify_send` 통째(게이트 열림 · 슬롯 0)',
        () {
          final OnboardingStepDetailVm got = of(
            'o_09',
            <String, OnboardingStepFact>{'o_10': verified, 'o_09': notStarted},
          );
          expect(got, want('onboarding_step_detail_notify_send'));
          expect(got.verify!.id, SettingsActionId.connectionTest);
          expect(got.secretSlotId, isNull);
        },
      );

      test(
        '🔴 o_09 진행 중 = 표본 `_notify_confirm` 통째 — 받음 확인 = 다른 동작(K452) · 조립 칸',
        () {
          final OnboardingStepDetailVm got = of(
            'o_09',
            <String, OnboardingStepFact>{'o_10': verified, 'o_09': inProgress},
          );
          expect(got, want('onboarding_step_detail_notify_confirm'));
          expect(got.verify!.id, SettingsActionId.notifyTestConfirm);
          expect(got.verify!.args, isEmpty);
          expect(got.secretSlotId, OnboardingSlotIds.notifyTest);
        },
      );

      test('o_09 실패 · 원천 없음 · 확인됨 = 보내기 단계(진행 중만 받음 확인)', () {
        for (final OnboardingStepFact f in <OnboardingStepFact>[
          const OnboardingStepFact(state: StepState.failed),
          const OnboardingStepFact.unknown(),
          verified,
        ]) {
          final OnboardingStepDetailVm got = of(
            'o_09',
            <String, OnboardingStepFact>{'o_10': verified, 'o_09': f},
          );
          expect(got.verify!.id, SettingsActionId.connectionTest, reason: '$f');
          expect(got.secretSlotId, isNull, reason: '$f');
        }
      });

      test('🔴 o_09 = o_10 뒤(K458) — o_10 VERIFIED 아님 = 막힘 · 두 방식 같다', () {
        for (final OperatingMode m in OperatingMode.values) {
          for (final OnboardingStepFact? o10 in <OnboardingStepFact?>[
            null,
            notStarted,
            inProgress,
            const OnboardingStepFact(state: StepState.failed),
          ]) {
            final GateBadge? g = of('o_09', <String, OnboardingStepFact>{
              'o_10': ?o10,
            }, mode: m).step!.gate;
            expect(g, _o09Order, reason: '$m $o10');
          }
          expect(
            of('o_09', const <String, OnboardingStepFact>{
              'o_10': verified,
              'o_09': notStarted,
            }, mode: m).step!.gate?.code,
            'STEP_OPEN',
          );
          // 앞 단계가 열렸어도 o_09 원천이 없으면 = 연결 상태 게이트(앞 단계 막힘이 먼저 · 그다음 원천 없음).
          expect(
            of('o_09', const <String, OnboardingStepFact>{
              'o_10': verified,
            }, mode: m).step!.gate?.code,
            'CONNECTION_STATE',
          );
          expect(
            of('o_10', const <String, OnboardingStepFact>{
              'o_10': notStarted,
            }, mode: m).step!.gate,
            isNull,
          );
        }
      });

      test(
        '🔴 실패 문장 = 결과 표본 BLOCKED 글자 그대로(사람이 고칠 것만 · 망 · 서버 = 실패로 적지 않는다)',
        () {
          List<Map<String, Object?>> rows(String name) {
            final Map<String, Object?> env = jsonDecode(
              File('../domain_contracts/fixtures/m8/$name.json')
                  .readAsStringSync(),
            ) as Map<String, Object?>;
            return (env['rows']! as List<Object?>).cast<Map<String, Object?>>();
          }

          String? failure(
            String id,
            String code,
            Map<String, OnboardingStepFact> f,
          ) => onboardingStepsVmOf(
            mode: OperatingMode.autoTrade,
            facts: <String, OnboardingStepFact>{
              ...f,
              id: OnboardingStepFact(
                state: StepState.failed,
                failureReasonCode: code,
              ),
            },
            nowUtc: _now,
          ).rows.singleWhere((OnboardingStep s) => s.stepId == id).failureText;
          final Set<String> o10 = <String>{
            HealthchecksResultCodes.unauthorized,
            HealthchecksResultCodes.readOnlyKey,
            HealthchecksResultCodes.checkLimit,
          };
          int n = 0;
          for (final Map<String, Object?> r in rows(
            'onboarding_healthchecks_results',
          )) {
            final String? code = r['reason_code'] as String?;
            if (code == null || !o10.contains(code)) continue;
            expect(r['level'], 'BLOCKED', reason: code);
            expect(
              failure('o_10', code, const {}),
              r['headline'],
              reason: code,
            );
            n++;
          }
          expect(n, o10.length);
          final Set<String> o09 = <String>{
            NotifyTestResultCodes.channelNone,
            HealthchecksResultCodes.unauthorized,
          };
          n = 0;
          for (final Map<String, Object?> r in rows(
            'onboarding_notify_results',
          )) {
            final String? code = r['reason_code'] as String?;
            if (code == null ||
                !o09.contains(code) ||
                r['id'] != 'CONNECTION_TEST') {
              continue;
            }
            expect(
              failure('o_09', code, const <String, OnboardingStepFact>{
                'o_10': verified,
              }),
              r['headline'],
              reason: code,
            );
            n++;
          }
          expect(n, o09.length);
        },
      );
    });

    group('🆕 R308 o_08 GitHub 데이터 저장소(계약 v1.48 01 §56 K451 · K455)', () {
      test('o_08 = 표본 `_step_detail_github` 통째(글자 · 연결 확인 · 두 칸 슬롯 · 게이트 0) · 두 방식 같다', () {
        for (final OperatingMode m in OperatingMode.values) {
          final OnboardingStepDetailVm got = onboardingStepDetailVmOf(
            stepId: 'o_08',
            mode: m,
            facts: const <String, OnboardingStepFact>{
              'o_08': OnboardingStepFact(state: StepState.notStarted),
            },
            nowUtc: _now,
          );
          expect(
            got,
            OnboardingStepDetailVm.fromJson(
              _row('onboarding_step_detail_github'),
            ),
            reason: '$m',
          );
          expect(got.secretSlotId, OnboardingSlotIds.githubArchive);
          expect(got.verify!.id, SettingsActionId.connectionTest);
          expect(got.verify!.args, <String, String>{
            'target': ConnectionTargetCodes.githubArchive,
          });
          expect(got.step!.gate, isNull, reason: '$m');
        }
      });

      test(
        'o_08 원천 없음 = 연결 상태 게이트(막힘) · 진척이 있으면 게이트 0(앞 단계 0 — K458 «따로»)',
        () {
          GateBadge? gate(Map<String, OnboardingStepFact> f) =>
              onboardingStepDetailVmOf(
                stepId: 'o_08',
                mode: OperatingMode.autoTrade,
                facts: f,
                nowUtc: _now,
              ).step!.gate;
          expect(
            gate(const <String, OnboardingStepFact>{})?.code,
            'CONNECTION_STATE',
          );
          for (final StepState s in <StepState>[
            StepState.notStarted,
            StepState.failed,
            StepState.verified,
          ]) {
            expect(
              gate(<String, OnboardingStepFact>{
                'o_08': OnboardingStepFact(state: s),
              }),
              isNull,
              reason: '$s',
            );
          }
        },
      );

      test('VERIFIED + 기한(토큰 만료일) = 기한 글자 · 지난 기한 = «만료됨»(K455 · 진척 기한)', () {
        String? until(DateTime at) =>
            onboardingStepsVmOf(
                  mode: OperatingMode.autoTrade,
                  facts: <String, OnboardingStepFact>{
                    'o_08': OnboardingStepFact(
                      state: StepState.verified,
                      verifiedUntil: at,
                    ),
                  },
                  nowUtc: _now,
                ).rows
                .singleWhere((OnboardingStep s) => s.stepId == 'o_08')
                .verifiedUntilText;
        expect(until(DateTime.utc(2027, 3, 1, 3)), '2027-03-01까지');
        expect(until(DateTime.utc(2026, 11, 1)), '2026-11-01에 만료됨');
      });

      test('🔴 실패 문장 = 결과 표본 `_github_results` BLOCKED 사람 몫 다섯 그대로(입력 · 망 · 서버 · 과속 · 응답 꼴 = 적지 않는다)', () {
        final Map<String, Object?> env = jsonDecode(
          File('../domain_contracts/fixtures/m8/onboarding_github_results.json')
              .readAsStringSync(),
        ) as Map<String, Object?>;
        final Set<String> person = <String>{
          GithubArchiveResultCodes.unauthorized,
          GithubArchiveResultCodes.repoNotFound,
          GithubArchiveResultCodes.repoPublic,
          GithubArchiveResultCodes.repoEmpty,
          GithubArchiveResultCodes.noWriteAccess,
        };
        String? failure(String code) =>
            onboardingStepsVmOf(
                  mode: OperatingMode.autoTrade,
                  facts: <String, OnboardingStepFact>{
                    'o_08': OnboardingStepFact(
                      state: StepState.failed,
                      failureReasonCode: code,
                    ),
                  },
                  nowUtc: _now,
                ).rows
                .singleWhere((OnboardingStep s) => s.stepId == 'o_08')
                .failureText;
        int n = 0;
        for (final Object? o in env['rows']! as List<Object?>) {
          final Map<String, Object?> r = o! as Map<String, Object?>;
          final String? code = r['reason_code'] as String?;
          if (code == null) continue;
          if (person.contains(code)) {
            expect(r['level'], 'BLOCKED', reason: code);
            expect(failure(code), r['headline'], reason: code);
            n++;
          } else {
            // 사람 몫이 아닌 코드 = 카탈로그 문장 0(적힌다면 대체 문장).
            expect(failure(code), kOnboardingFailureFallback, reason: code);
          }
        }
        expect(n, person.length);
        expect(failure('TOKEN_EXPIRED'), '저장소 토큰이 만료되었습니다. 새로 발급해 다시 검증하세요.');
      });
    });

    test('o_06 = 표본 `_step_detail_no_verify`(글자 · 동작 0 · 슬롯 0)', () {
      final OnboardingStepDetailVm want = OnboardingStepDetailVm.fromJson(
        _row('onboarding_step_detail_no_verify'),
      );
      final OnboardingStepDetailVm got = detail('o_06');
      expect(
        (got.whereText, got.howText, got.verify, got.secretSlotId),
        (want.whereText, want.howText, null, null),
      );
    });

    test(
      '모르는 id · 상세 없는 단계(o_13) · 그 방식에 없는 단계 = 표본 `_step_detail_missing`',
      () {
        final OnboardingStepDetailVm missing = OnboardingStepDetailVm.fromJson(
          _row('onboarding_step_detail_missing'),
        );
        expect(detail('o_99'), missing);
        expect(detail('o_13'), missing);
        expect(
          onboardingStepDetailVmOf(
            stepId: 'o_06',
            mode: OperatingMode.advisory,
            facts: facts,
            nowUtc: _now,
          ),
          missing,
        );
        expect(
          onboardingStepDetailVmOf(
            stepId: 'o_02',
            mode: null,
            facts: facts,
            nowUtc: _now,
          ),
          missing,
        );
      },
    );

    test('막힌 단계 = 검증 동작 · 슬롯 없음(앞 단계가 먼저)', () {
      final OnboardingStepDetailVm d = detail('o_03');
      expect(d.step?.gate?.state, GateState.block);
      expect(d.verify, isNull);
      expect(d.secretSlotId, isNull);
    });
  });

  test('🔴 카탈로그 = id 꼴 · 겹침 0 · o_00 · o_04 없음 · 차례 1..n · 상세 링크 = 그 id', () {
    final RegExp shape = RegExp(r'^[orv]_[0-9]{2}[a-z]?$');
    expect(onboardingStepIds.toSet().length, onboardingStepIds.length);
    for (final String id in onboardingStepIds) {
      expect(shape.hasMatch(id), true, reason: id);
    }
    expect(onboardingStepIds, isNot(contains('o_00')));
    expect(onboardingStepIds, isNot(contains('o_04')));
    for (final OperatingMode m in OperatingMode.values) {
      final OnboardingStepsVm vm = onboardingStepsVmOf(
        mode: m,
        facts: const {},
        nowUtc: _now,
      );
      expect(
        vm.rows.map((OnboardingStep s) => s.order),
        List<int>.generate(vm.rows.length, (int i) => i + 1),
      );
      for (final OnboardingStep s in vm.rows) {
        if (s.detailDeepLink != null) {
          expect(s.detailDeepLink, 'aaq://onboarding/${s.stepId}');
        }
        expect(<String>{'필수', '권장', '선택'}, contains(s.requirementLabel));
        expect(s.title.contains('해외'), false);
      }
    }
  });
}
