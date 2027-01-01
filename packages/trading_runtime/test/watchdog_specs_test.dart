// 🆕 E15f4b1 — 잡 표 → 감시 체크 생성 꼴(설계 13 §8 R105 AJ5).

import 'package:core_engine/core_engine.dart'
    show WatchdogCheckSpec, kAlertTexts;
import 'package:domain_contracts/domain_contracts.dart'
    show OperatingMode, RunMode;
import 'package:test/test.dart';
import 'package:trading_runtime/trading_runtime.dart';

void main() {
  test('8 잡 = 잡 표 순 · cron(KST 평일 · us_data 화~토) · 표의 유예 · 이름 = 한국어(R454) · 태그 = 두 축 · 월말 다음 세션 제외', () {
    final List<WatchdogCheckSpec> s = watchdogCheckSpecsFor(
      RunMode.live,
      OperatingMode.autoTrade,
    );
    expect(
      s.map(
        (WatchdogCheckSpec x) => '${x.slug}|${x.cron}|${x.grace.inMinutes}',
      ),
      <String>[
        'live-auto-daily_reconcile|0 7 * * 1-5|120',
        'live-auto-kr_order|10 9 * * 1-5|60',
        'live-auto-kr_order_close|45 15 * * 1-5|60',
        'live-auto-daily_data|30 18 * * 1-5|120',
        'live-auto-daily_signal|0 20 * * 1-5|60',
        'live-auto-equity_snapshot|30 20 * * 1-5|60',
        'live-auto-seasonal_a|0 8 * * 1-5|60',
        'live-auto-us_data|30 7 * * 2-6|120',
      ],
    );
    for (final WatchdogCheckSpec x in s) {
      expect(x.tz, 'Asia/Seoul');
      expect(x.timeout, isNull);
      expect(x.tags, <String>['live', 'auto']);
    }
    // 🆕 R454 — 텔레그램 · 메일에 나오는 이름 = 감시 보드와 같은 이름표.
    expect(s.map((WatchdogCheckSpec x) => x.name), <String>[
      '실전 · 잔고 대조',
      '실전 · 주문 내기',
      '실전 · 체결 확인',
      '실전 · 국내 시세 받기',
      '실전 · 시장 국면 계산',
      '실전 · 평가액 기록',
      '실전 · 계절 매매 판정',
      '실전 · 미국 시세 받기',
    ]);
    expect(kWatchdogSpecExcluded.keys, <String>['monthly_rebalance']);
    // 🆕 R503 — 그래서 «자동 작업이 늦어집니다» 알림이 월말 계획의 자리를 따로 말한다(이 표가 바뀌면 그 글도 고친다).
    expect(
      kAlertTexts['WATCHDOG_LATE']!.action,
      contains('월말 계획은 그 화면에 나오지 않으니'),
    );
    expect(
      s.any((WatchdogCheckSpec x) => x.slug.endsWith('monthly_rebalance')),
      isFalse,
    );
    expect(
      () => watchdogCronOf(jobSpecOf('monthly_rebalance')),
      throwsArgumentError,
    );
  });

  test('축 = 모드 · 운영 방식 · 유예 덮기는 그 잡만', () {
    final List<WatchdogCheckSpec> s = watchdogCheckSpecsFor(
      RunMode.simInternal,
      OperatingMode.advisory,
      graceOverride: const <String, Duration>{
        'kr_order': Duration(minutes: 30),
      },
    );
    expect(s.first.slug, 'sim-advisory-daily_reconcile');
    expect(s.first.tags, <String>['sim', 'advisory']);
    expect(s.first.name, '모의투자 · 투자 안내 · 잔고 대조');
    expect(
      s.firstWhere((WatchdogCheckSpec x) => x.slug.endsWith('-kr_order')).grace,
      const Duration(minutes: 30),
    );
    expect(s.first.grace, const Duration(hours: 2));
    // 이름 함수는 core 에서 온다(같은 값).
    expect(
      watchdogCheckName(RunMode.simInternal, OperatingMode.advisory, 'x'),
      'sim-advisory-x',
    );
  });

  group('🆕 R457(미결 663 ㉮) — 실전 확정 직후 첫 핑을 보낼 체크', () {
    test('실전 감시 스펙 여덟 그대로(잡 → 체크 이름 · 잡 표 순) · 축 = 접두만 바뀐다', () {
      final Map<String, String> live = firstPingChecksFor(
        RunMode.live,
        OperatingMode.autoTrade,
      );
      expect(live.values, <String>[
        'live-auto-daily_reconcile',
        'live-auto-kr_order',
        'live-auto-kr_order_close',
        'live-auto-daily_data',
        'live-auto-daily_signal',
        'live-auto-equity_snapshot',
        'live-auto-seasonal_a',
        'live-auto-us_data',
      ]);
      for (final MapEntry<String, String> e in live.entries) {
        expect(e.value, 'live-auto-${e.key}');
      }
      expect(
        firstPingChecksFor(RunMode.simBroker, OperatingMode.advisory),
        containsPair('daily_reconcile', 'sim-advisory-daily_reconcile'),
      );
    });

    test('🔴 감시 스펙에 잡이 늘면 여기서 멈춘다 — 첫 핑을 보낼지(예정마다 빠짐없이 핑이 가는 잡인가) 정한 뒤 목록에 넣거나 이 시험에 뺀 까닭을 적는다', () {
      final List<String> specs = <String>[
        for (final WatchdogCheckSpec s in watchdogCheckSpecsFor(
          RunMode.live,
          OperatingMode.autoTrade,
        ))
          s.slug,
      ];
      expect(
        firstPingChecksFor(RunMode.live, OperatingMode.autoTrade).values,
        specs,
      );
      // 예정마다 핑이 오지 않는 것 = 켜면 거짓 경보 — 월 1회 잡 · 핑 코드가 없는 엔진 생존 · 늘 멈춰 두는 시험 체크.
      for (final String never in <String>[
        'monthly_rebalance',
        'engine_alive',
        'onboarding_test',
      ]) {
        expect(kFirstPingJobs.contains(never), isFalse, reason: never);
      }
      // 목록의 잡은 모두 잡 표에 있고 cron 으로 쓸 수 있다(오타 · 월말 잡 = 여기서 던진다).
      for (final String job in kFirstPingJobs) {
        expect(() => watchdogCronOf(jobSpecOf(job)), returnsNormally);
      }
      expect(kFirstPingJobs, hasLength(8));
    });
  });
}
