// 실전 장부 하나로 운영 앱의 읽기 창구를 모두 열어 보는 시험(설계 13 §8 R418).
//
// 왜: 미결 540 — 실전 장부에서 입금 등록 · 보유 · 배분 화면이 서지 않는 것을 우연히 찾았다. 나머지 창구를 훑은 적이 없었다.
//
// 장부 = 앱의 진짜 엔진으로 모의 개시(12-23)부터 실전 한 달 뒤(03-02)까지 돌린 것 하나(`live_reads_world.dart`) · 때마다 베껴 새 폰으로
// 연다 · 비교 = 확정하지 않고 모의로 남은 폰의 같은 때 장부. 바깥 망 0 · 진짜 키 0.
//
// 보는 것 다섯:
//  ① 계약에 읽기 함수가 생기면 이 목록에도 있어야 한다(없으면 빨강).
//  ② 창구마다 여섯 때의 결과 = 아래 표 그대로 · 🔴 모의에서는 서는데 실전에서만 안 서는 것 = 0.
//  ③ 실전 장부의 값에 남은 «모의» · «등록 전» 말 = 아래 목록 그대로(새로 생겨도 · 고쳐져도 빨강 → 목록을 고친다).
//  ④ 뷰어로 보내는 표 = 여섯 때 모두 전부 보냄.
//  ⑤ 자주 보는 화면 = 예외 0 · 로딩 끝 · «다시 시도»만 남는 화면은 아는 것뿐.

import 'dart:convert';
import 'dart:io';

import 'package:app_operator_android/app/operator_read_model_push.dart';
import 'package:app_operator_android/app/operator_shell.dart';
import 'package:app_operator_android/engine/operations_loader.dart';
import 'package:app_operator_android/main.dart' show AutoAlphaQuantOperatorApp;
import 'package:app_operator_android/platform/human_inputs_loader.dart';
import 'package:core_engine/core_engine.dart' show OperationsConfig;
import 'package:data_sync/data_sync.dart'
    show
        P0sHumanDecision,
        ReadModelPushOutcome,
        ReadModelPushReport,
        ReadModelPushResult,
        ReadModelPusher,
        ReadModelTablePush;
import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_analytics/planner.dart' show plannerWhatIfApiProvider;
import 'package:ui_analytics/ui_analytics.dart'
    show
        executionGapRepositoryProvider,
        performanceRepositoryProvider,
        rebalanceRepositoryProvider,
        safetyRepositoryProvider;
import 'package:ui_journal/journal_draft.dart'
    show journalLedgerEventRepositoryProvider;
import 'package:ui_journal/ui_journal.dart'
    show
        journalLedgerRepositoryProvider,
        journalLedgerTrustRepositoryProvider,
        journalTimelineRepositoryProvider;
import 'package:ui_safety/ui_safety.dart';
import 'package:ui_settings/ui_settings.dart'
    show settingsOpsStatusRepositoryProvider, settingsRepositoryProvider;
import 'package:ui_shell/ui_shell.dart';

import '../engine/support.dart';
import 'live_reads_world.dart';

const Timeout _long = Timeout(Duration(minutes: 10));
const Duration _wait = Duration(seconds: 20);

/// 운영 앱이 주입하지 않는 창구(여기서 열 수 없다) → 까닭.
const Map<String, String> _notInjected = <String, String>{
  'BreakerLadderRepository': '운영 앱 주입 없음 — 전략 차단 사다리 화면은 v1 밖',
  'CalendarRepository': '운영 앱 주입 없음 — 구글 캘린더는 꺼짐(calendarEnabled false)',
  'PairingRepository': '뷰어 앱의 창구(V-01)',
  'ResumeRepository': '운영 앱 주입 없음 — 화면은 ResumeGateRepository 를 쓴다',
};

/// 표에 없는 창구 = 여섯 때 모두 선다(실전 여섯 · 모의 일곱 = 개시 직후 더하기 같은 여섯 때).
///
/// `○` 선다 · `·` 서고 비어 있다(그때는 비어 있는 것이 맞다) · `×` 서지 않는다(오류).
const Map<String, (String live, String sim, String why)>
_exceptions = <String, (String, String, String)>{
  // 비어 있음이 맞다.
  'AlertRepository.watchInbox': ('○○○○○○', '····○○○', '모의는 2월에 첫 알림'),
  'AlertRepository.watchAlert': ('○○○○○○', '····○○○', '모의는 2월에 첫 알림'),
  'BlockBoardRepository.watchBoard': ('······', '·······', '걸린 차단 없음'),
  'HoldingsRepository.watchHoldingDetail': (
    '···○○○',
    '·○○○○○○',
    '첫 체결 전 = 종목 없음',
  ),
  'JournalRepository.watchTimeline': ('··○○○○', '·○○○○○○', '첫 주문 전'),
  'JournalRepository.watchTimelineBadges': (
    '······',
    '·······',
    '배지가 붙을 거래 없음',
  ),
  'JournalRepository.watchDecisionDetail': ('··○○○○', '·○○○○○○', '첫 주문 전'),
  'JournalRepository.watchDecisionJournal': ('··○○○○', '·○○○○○○', '첫 주문 전'),
  'JournalRepository.watchRebalanceScope': ('··○○○○', '·○○○○○○', '첫 회차 전'),
  'JournalRepository.watchBlindReviewQueue': (
    '······',
    '·······',
    '90일 지난 결정 없음',
  ),
  'JournalRepository.watchBlindReviewCard': (
    '······',
    '·······',
    '90일 지난 결정 없음',
  ),
  'JournalRepository.draftFormSpec': ('○○○○○○', '·○○○○○○', '저널 행 없음(개시 직후)'),
  'LedgerRepository.watchOpenDiffs': ('······', '·······', '어긋남 없음'),
  'LedgerRepository.watchExternalHoldings': ('······', '·······', '앱 밖 보유 없음'),
  'LedgerRepository.watchRepairs': ('······', '·······', '정정 없음'),
  'MigrationRepository.watchPlanWizard': ('······', '·······', '기기 이전 시작 전'),
  'OpsStatusRepository.watchWatchdog': ('·○○○○○', '·○○○○○○', '새 장부의 첫 작업 전'),
  'PerformanceRepository.monthlyReport': ('··○○○○', '·○○○○○○', '첫 월말 전'),
  'PerformanceRepository.goalPath': ('··○○○○', '·○○○○○○', '첫 월말 전'),
  'PerformanceRepository.reportArchive': ('○○○○○○', '·○○○○○○', '첫 월말 전'),
  'PostmortemRepository.watchPostmortems': ('······', '·······', '사후 검토 거리 없음'),
  'RebalanceRepository.watchEvents': ('··○○○○', '·○○○○○○', '첫 회차 전'),
  'RebalanceRepository.watchEvent': ('··○○○○', '·○○○○○○', '첫 회차 전'),
  'ResumeGateRepository.watchGate': ('······', '·······', '재개 없음'),
  'RuleChangeGateRepository.watchGate': ('······', '·······', '걸린 요청 없음'),
  // 첫 저녁 전(확정 · 개시 뒤 처음 시세를 받고 평가하기 전) — 모의도 같다.
  // 🆕 R425(미결 553) — 앞의 둘 = 읽기 실패가 아니라 «아직 값이 없음»(문장 = ⑤ · ⑥) · 뒤의 둘 = 계획이 서지 않아 물을 계획 id 가 없다.
  'PerformanceRepository.drawdownContext': (
    '×○○○○○',
    '×○○○○○○',
    '첫 마감 평가 전 = NotYetAvailable',
  ),
  'PerformanceRepository.contribution': (
    '×○○○○○',
    '×○○○○○○',
    '첫 마감 평가 전 = NotYetAvailable',
  ),
  'WhatIfApi.estimateCosts': ('×○○○○○', '×○○○○○○', '첫 국내 종가 전 = 계획 없음'),
  'WhatIfApi.findPlan': ('×○○○○○', '×○○○○○○', '첫 국내 종가 전 = 계획 없음'),
  // 모의 · 실전 양쪽 다 원천 없음(설계대로) — 부르는 화면이 없다.
  'AdviceRepository.watchInbox': ('××××××', '×××××××', '원천 없음: 투자 안내 방식(R133)'),
  'AdviceRepository.watchSummary': (
    '××××××',
    '×××××××',
    '원천 없음: 투자 안내 방식(R133)',
  ),
  'AdviceRepository.findById': ('××××××', '×××××××', '원천 없음: 투자 안내 방식(R133)'),
  'AdviceRepository.watchHistory': (
    '××××××',
    '×××××××',
    '원천 없음: 투자 안내 방식(R133)',
  ),
  'AdviceRepository.watchManualFillFormSpec': (
    '××××××',
    '×××××××',
    '원천 없음: 투자 안내 방식(R133)',
  ),
  'AdviceRepository.fillsOfAdvice': (
    '××××××',
    '×××××××',
    '원천 없음: 투자 안내 방식(R133)',
  ),
  'ExecutionGapRepository.watchRolling': (
    '××××××',
    '×××××××',
    '원천 없음: 롤링 창 정의 전(06 X7-4)',
  ),
  'HoldingsRepository.watchHoldings': (
    '××××××',
    '×××××××',
    '원천 없음: 옛 창구(R133 · 화면 = watchHoldingsOverview)',
  ),
  'JournalRepository.findByDecisionId': (
    '××××××',
    '×××××××',
    '원천 없음: 옛 창구(화면 = watchDecisionDetail)',
  ),
  'JournalRepository.chainOf': (
    '××××××',
    '×××××××',
    '원천 없음: 옛 창구(화면 = watchDecisionDetail)',
  ),
  'JournalRepository.fillChain': (
    '××××××',
    '×××××××',
    '원천 없음: 옛 창구(화면 = watchDecisionDetail)',
  ),
  'OnboardingRepository.watchSteps': (
    '××××××',
    '×××××××',
    '원천 없음: 옛 창구(미결 149 · 화면 = watchStepList)',
  ),
  'PerformanceRepository.afterTaxLadder': (
    '××××××',
    '×××××××',
    '원천 없음: 세후 사다리(R223)',
  ),
  'WhatIfApi.simulateWithdrawal': ('××××××', '×××××××', '원천 없음: 인출 규칙(미결 79)'),
};

/// 실전 장부의 값에 «모의 · 가상 · 등록 전 · 연결 안 됨 · 연결 전 · 자동 주문 중»이 남는 자리(창구 · 글자) → 까닭.
///
/// 🆕 R423 — «미결 551 · 552» 줄은 고쳐서 지웠다(남은 줄 = 맞는 말).
final Map<String, Map<String, String>> _leftovers =
    <String, Map<String, String>>{
      'SettingsRepository.watchAccountMapping': <String, String>{
        '모의투자': '모의 계좌 행',
        '모의 01': '모의 계좌 행',
        '모의 서버 잔고 확인 12-23 12:46': '모의 계좌 행',
      },
      'SettingsRepository.watchHome': <String, String>{
        // 🆕 R468(672 ⓐ) — 이 훑기는 실전 장부에서 자가 검사를 돌리지 않는다 → 꼬리 = «아직 실행하지 않았습니다»(보류가 아니다).
        '실전 · 자동 주문 중 · 계산 자가 검사: 아직 실행하지 않았습니다': '승격 뒤 = 맞는 말(관찰 중 = 아래 확인)',
        '실전 · 자동 주문 중': '승격 뒤 = 맞는 말(관찰 중 = 아래 확인)',
      },
      'SettingsRepository.watchOperations': <String, String>{
        '실전 · 자동 주문 중 · 계산 자가 검사: 아직 실행하지 않았습니다': '승격 뒤 = 맞는 말(관찰 중 = 아래 확인)',
      },
      'SettingsRepository.watchCredentials': <String, String>{
        '모의투자': '모의 키 카드',
        '모의 주문 · 시세': '모의 키 카드',
      },
      'SettingsRepository.watchDiagnosticsScreen': <String, String>{
        '아직 연결 전: 점검 안 함': '보관 기록 · 캘린더 대조(D-06)',
      },
      'OpsStatusRepository.watchDiagnostics': <String, String>{
        '아직 연결 전: 점검 안 함': '보관 기록 · 캘린더 대조(D-06)',
      },
      'PerformanceRepository.reportArchive': <String, String>{
        '모의투자': '2026년 12월 모의 리포트 행',
        '모의 기간의 리포트는 앱에서 열 수 없습니다.': '2026년 12월 모의 리포트 행',
        '2026년 · 모의투자': '2026년 12월 모의 리포트 행',
      },
    };

/// 온보딩 · 전환 위저드 · 문서 = 모의 체험을 말하는 글이라 «모의»가 있는 것이 맞다.
const Set<String> _proseRepos = <String>{
  'HandbookRepository',
  'HandoverRepository',
  'OnboardingRepository',
  'RunbookRepository',
};

final RegExp _leftoverWords = RegExp('모의|가상|등록 전|연결 안 됨|연결 전|자동 주문 중');

/// 자주 보는 화면 → 있어야 할 글(그 화면이 정말 열렸나).
const Map<String, String> _screens = <String, String>{
  AppRoutes.holdingsAllocation: '배분 기준',
  AppRoutes.performanceExplore: '수익률은 결과일 뿐 목표가 아닙니다.',
  AppRoutes.performanceDrawdown: '낙폭 기준',
  AppRoutes.performanceContribution: '기여 분해 기준',
  AppRoutes.reportArchive: '보관 기록 기준',
  AppRoutes.m5KillSwitch: '킬스위치 꺼짐',
  AppRoutes.m5BlockBoard: '막힌 것 없이 규칙대로 작동 중입니다',
  AppRoutes.settingsOperations: '운용 기준',
  AppRoutes.settingsHome: '설정 기준',
  AppRoutes.settingsAccounts: '계좌 기준',
  AppRoutes.settingsCredentials: '키 기준',
  AppRoutes.settingsDevices: '기기 기준',
};

/// «아직 값이 없습니다 — 언제 보인다»를 말하는 화면(미결 553 · R425) = 확정 직후의 이 둘뿐 · «다시 시도»가 남는 화면 = 0.
const Set<String> _notYetScreens = <String>{
  '1 확정 직후 ${AppRoutes.performanceDrawdown}',
  '1 확정 직후 ${AppRoutes.performanceContribution}',
};

/// 한 때의 장부.
typedef _Snap = ({String name, Directory dir, DateTime at});

late final OperationsConfig _ops;
late final P0sHumanDecision _human;

/// 실전 여섯 · 모의 일곱 — 처음 부를 때 한 번 만든다(뒤 시험은 같은 것을 베껴 쓴다).
final Future<({List<_Snap> live, List<_Snap> sim, List<_Snap> evening})>
_ledgers = _build();

Future<({List<_Snap> live, List<_Snap> sim, List<_Snap> evening})>
_build() async {
  _ops = await loadOperationsConfig(rootBundle);
  _human = await loadP0sHumanDecision(rootBundle);
  final List<_Snap> live = <_Snap>[];
  final List<_Snap> sim = <_Snap>[];
  // 🆕 R425 — 확정한 날 저녁 둘(첫 시세 · 첫 평가 바로 뒤) = 앱이 «그때 보인다»고 말한 시각.
  final List<_Snap> evening = <_Snap>[];
  final SweepPhone p = SweepPhone(_ops, _human, kst(2026, 12, 23, 12, 46));
  await p.registerPaperKey();
  p.recordPaperCheck();
  p.recordOutsideChecks();
  await p.open();
  sim.add((name: '0 개시 직후', dir: p.copyLedger(), at: p.clock.now));
  p.clock.now = kst(2026, 12, 23, 13, 0);
  await p.requestApproval();
  await p.alarmsUntil(kst(2026, 12, 23, 21, 0));
  await p.offUntil(kst(2026, 12, 26, 12, 0));
  await p.alarmsUntil(kst(2026, 12, 29, 16, 0));
  await p.killPractice(kst(2026, 12, 31, 17, 0));
  await p.alarmsUntil(kst(2027, 1, 22, 13, 5));
  await p.approve();
  p.recordKeyChecks();
  await p.registerLiveKeys();
  await p.alarmsUntil(kst(2027, 1, 26, 10, 30));
  // 비교용 폰 — 확정하지 않고 모의로 남는다.
  final SweepPhone s = SweepPhone(
    _ops,
    _human,
    p.clock.now,
    ledger: p.copyLedger(),
  );
  await s.registerPaperKey();
  await s.registerLiveKeys();
  await s.wake();
  final ActionResult h = await p.startHandover();
  expect(h.reasonCode, isNull, reason: h.headline);
  await p.alarmsUntil(kst(2027, 1, 27, 17, 0));
  final ActionResult r = await p.commitHandover();
  expect(r.reasonCode, isNull, reason: r.headline);
  await p.wake();
  Future<void> snap(String name, DateTime at) async {
    await p.alarmsUntil(at);
    await s.alarmsUntil(at);
    live.add((name: name, dir: p.copyLedger(), at: at));
    sim.add((name: name, dir: s.copyLedger(), at: at));
  }

  await snap('1 확정 직후', kst(2027, 1, 27, 17, 5));
  for (final (String name, DateTime at) in <(String, DateTime)>[
    ('첫 시세 뒤', kst(2027, 1, 27, 18, 35)),
    ('첫 평가 뒤', kst(2027, 1, 27, 20, 35)),
  ]) {
    await p.alarmsUntil(at);
    evening.add((name: name, dir: p.copyLedger(), at: at));
  }
  await snap('2 관찰 이틀째', kst(2027, 1, 29, 16, 0));
  final ActionResult up = await p.promote();
  expect(up.reasonCode, isNull, reason: up.headline);
  await snap('3 첫 주문 뒤 · 15:45 앞', kst(2027, 2, 1, 14, 0));
  await snap('4 첫 저녁 평가 뒤', kst(2027, 2, 1, 21, 0));
  await snap('5 대사 뒤', kst(2027, 2, 2, 21, 0));
  await snap('6 한 달 뒤', kst(2027, 3, 2, 21, 0));
  p.close();
  s.close();
  return (live: live, sim: sim, evening: evening);
}

/// 그때의 장부를 베껴 새 폰으로 켠 앱.
class _App {
  _App._(this.phone)
    : c = ProviderContainer(overrides: operatorShellOverrides(phone.rt));

  static Future<_App> open(
    _Snap s, {
    required bool live,
    ReadModelPusher? pusher,
  }) async {
    final SweepPhone p = SweepPhone(
      _ops,
      _human,
      s.at,
      ledger: copyLedgerDir(s.dir),
      pusher: pusher,
    );
    await p.registerPaperKey();
    await p.registerLiveKeys();
    await p.wake();
    if (live) p.claimLease();
    await p.archive();
    await p.storeOutside();
    expect(
      p.rt.view.value!.flags.runMode,
      live ? RunMode.live : RunMode.simInternal,
      reason: '${s.name}: 화면이 읽는 장부의 모드',
    );
    return _App._(p);
  }

  final SweepPhone phone;
  final ProviderContainer c;

  void close() {
    c.dispose();
    phone.close();
  }
}

Object? _json(Object? v) => switch (v) {
  null || String() || num() || bool() => v,
  Iterable<Object?>() => v.map(_json).toList(),
  Map<String, Object?>() => v,
  ListResult<Object?>() => <String, Object?>{
    'rows': v.rows.map(_json).toList(),
    'as_of': v.asOf.toJson(),
    'empty_kind': v.emptyKind.wire,
    'empty_label': v.emptyLabel,
  },
  _ => (v as dynamic).toJson(),
};

Future<T> _one<T>(Stream<T> s) => s.first.timeout(_wait);

typedef _Read = Future<Object?> Function(ProviderContainer c);

/// 여럿을 열되 하나가 실패하면 그 키를 말한다.
Future<Map<String, Object?>> _each<K>(
  Iterable<K> keys,
  Future<Object?> Function(K k) read,
) async {
  final Map<String, Object?> out = <String, Object?>{};
  final List<String> bad = <String>[];
  for (final K k in keys) {
    try {
      out['$k'] = _json(await read(k).timeout(_wait));
    } on Object catch (e) {
      bad.add('$k → $e');
    }
  }
  if (bad.isNotEmpty) throw StateError(bad.join('\n'));
  return out;
}

Future<List<TradeJournalEntry>> _entries(ProviderContainer c) async {
  final List<DateRange> presets = await _one(
    c.read(shellConfigRepositoryProvider).watchRangePresets(),
  );
  final Set<TradeJournalEntry> out = <TradeJournalEntry>{};
  for (final DateRange r in presets) {
    out.addAll(
      (await _one(
        c
            .read(journalTimelineRepositoryProvider)
            .watchTimeline(range: r, mode: _mode(c)),
      )).rows,
    );
  }
  return out.toList();
}

/// 일지에 상세 링크가 있는 결정.
Future<Set<String>> _decisionIds(ProviderContainer c) async =>
    (await _entries(c))
        .map((TradeJournalEntry e) => e.detailDeepLink)
        .nonNulls
        .map(_id)
        .toSet();

RunMode _mode(ProviderContainer c) =>
    c.read(operatorRuntimeProvider).view.value!.flags.runMode;

String _id(String link) => link.split('/').last;

final Map<String, _Read> _reads = <String, _Read>{
  'AdviceRepository.watchInbox': (c) =>
      _one(c.read(shellAdviceRepositoryProvider).watchInbox()),
  'AdviceRepository.watchSummary': (c) =>
      _one(c.read(shellAdviceRepositoryProvider).watchSummary()),
  'AdviceRepository.findById': (c) =>
      c.read(shellAdviceRepositoryProvider).findById('x'),
  'AdviceRepository.watchHistory': (c) async => _one(
    c
        .read(shellAdviceRepositoryProvider)
        .watchHistory(
          range: (await _one(
            c.read(shellConfigRepositoryProvider).watchRangePresets(),
          )).first,
        ),
  ),
  'AdviceRepository.watchManualFillFormSpec': (c) =>
      _one(c.read(shellAdviceRepositoryProvider).watchManualFillFormSpec()),
  'AdviceRepository.fillsOfAdvice': (c) =>
      c.read(shellAdviceRepositoryProvider).fillsOfAdvice('x'),
  'AlertRepository.watchInbox': (c) =>
      _one(c.read(shellAlertRepositoryProvider).watchInbox()),
  'AlertRepository.watchCenter': (c) => _each(
    <bool>[true, false],
    (bool p0) =>
        _one(c.read(shellAlertRepositoryProvider).watchCenter(p0Only: p0)),
  ),
  'AlertRepository.watchAlert': (c) async => _each(
    (await _one(c.read(shellAlertRepositoryProvider).watchInbox()))
        .map((a) => a.alertId),
    (String id) => _one(c.read(shellAlertRepositoryProvider).watchAlert(id)),
  ),
  'BlockBoardRepository.watchBoard': (c) =>
      _one(c.read(safetyBlockBoardRepositoryProvider).watchBoard()),
  'ConfigRepository.watchFlags': (c) =>
      _one(c.read(shellConfigRepositoryProvider).watchFlags()),
  'ConfigRepository.watchSleeves': (c) =>
      _one(c.read(shellConfigRepositoryProvider).watchSleeves()),
  'ConfigRepository.watchRangePresets': (c) =>
      _one(c.read(shellConfigRepositoryProvider).watchRangePresets()),
  'ConfigRepository.watchContributionSetting': (c) =>
      _one(c.read(shellConfigRepositoryProvider).watchContributionSetting()),
  'ExecutionGapRepository.monthly': (c) => _each(<String?>[
    null,
    '2027-01',
    '2027-02',
  ], (String? m) => c.read(executionGapRepositoryProvider).monthly(yyyyMm: m)),
  'ExecutionGapRepository.watchRolling': (c) =>
      _one(c.read(executionGapRepositoryProvider).watchRolling()),
  'HandbookRepository.watchIndex': (c) =>
      _one(c.read(shellHandbookRepositoryProvider)!.watchIndex()),
  'HandbookRepository.watchPage': (c) async => _each(
    (await _one(c.read(shellHandbookRepositoryProvider)!.watchIndex())).entries
        .where((e) => e.deepLink != null)
        .map((e) => e.anchor),
    (String a) => _one(c.read(shellHandbookRepositoryProvider)!.watchPage(a)),
  ),
  'HandoverRepository.watchWizard': (c) =>
      _one(c.read(safetyHandoverRepositoryProvider).watchWizard()),
  'HoldingsRepository.watchHoldings': (c) =>
      _one(c.read(shellHoldingsRepositoryProvider).watchHoldings()),
  'HoldingsRepository.watchHoldingsOverview': (c) => _each(
    <bool>[false, true],
    (bool p) => _one(
      c
          .read(shellHoldingsRepositoryProvider)
          .watchHoldingsOverview(includePnl: p),
    ),
  ),
  'HoldingsRepository.watchHoldingDetail': (c) async {
    final HoldingsOverviewVm o = await _one(
      c.read(shellHoldingsRepositoryProvider).watchHoldingsOverview(),
    );
    return _each(
      <String>[
        for (final HoldingsSleeveCard k in o.cards)
          for (final HoldingRow r in k.rows) r.holdingId,
      ],
      (String id) => _one(
        c
            .read(shellHoldingsRepositoryProvider)
            .watchHoldingDetail(id, includePnl: true),
      ),
    );
  },
  'HoldingsRepository.watchAllocation': (c) =>
      _one(c.read(shellHoldingsRepositoryProvider).watchAllocation()),
  'IncidentRepository.watchIncident': (c) =>
      _one(c.read(shellIncidentRepositoryProvider)!.watchIncident()),
  'JournalRepository.watchTimeline': _entries,
  'JournalRepository.findByDecisionId': (c) =>
      c.read(journalTimelineRepositoryProvider).findByDecisionId('x'),
  'JournalRepository.chainOf': (c) =>
      c.read(journalTimelineRepositoryProvider).chainOf('x'),
  'JournalRepository.fillChain': (c) =>
      c.read(journalTimelineRepositoryProvider).fillChain('x'),
  'JournalRepository.watchFilterCatalog': (c) =>
      _one(c.read(journalTimelineRepositoryProvider).watchFilterCatalog()),
  'JournalRepository.watchTimelineBadges': (c) => _one(
    c
        .read(journalTimelineRepositoryProvider)
        .watchTimelineBadges(mode: _mode(c)),
  ),
  'JournalRepository.watchDecisionDetail': (c) async => _each(
    await _decisionIds(c),
    (String id) =>
        _one(c.read(journalTimelineRepositoryProvider).watchDecisionDetail(id)),
  ),
  'JournalRepository.draftFormSpec': (c) async => _each(
    c
        .read(operatorDbProvider)
        .select('SELECT journal_id FROM decision_journal')
        .map((r) => r['journal_id']! as String),
    (String id) => c.read(journalTimelineRepositoryProvider).draftFormSpec(id),
  ),
  'JournalRepository.watchUnknownBoard': (c) =>
      _one(c.read(journalTimelineRepositoryProvider).watchUnknownBoard()),
  'JournalRepository.watchDecisionJournal': (c) async => _each(
    await _decisionIds(c),
    (String id) => _one(
      c.read(journalTimelineRepositoryProvider).watchDecisionJournal(id),
    ),
  ),
  'JournalRepository.watchRebalanceScope': (c) async => _each(
    (await _one(c.read(rebalanceRepositoryProvider).watchEvents())).rows
        .map((e) => e.eventId),
    (String id) =>
        _one(c.read(journalTimelineRepositoryProvider).watchRebalanceScope(id)),
  ),
  'JournalRepository.watchBlindReviewQueue': (c) => _one(
    c
        .read(journalTimelineRepositoryProvider)
        .watchBlindReviewQueue(mode: _mode(c)),
  ),
  'JournalRepository.watchBlindReviewCard': (c) async => _each(
    (await _one(
      c
          .read(journalTimelineRepositoryProvider)
          .watchBlindReviewQueue(mode: _mode(c)),
    )).rows.map((e) => e.decisionId),
    (String id) => _one(
      c.read(journalTimelineRepositoryProvider).watchBlindReviewCard(id),
    ),
  ),
  'KillSwitchGateRepository.watchResumeGate': (c) =>
      _one(c.read(safetyKillSwitchGateRepositoryProvider).watchResumeGate()),
  'KillSwitchGateRepository.watchKillSwitch': (c) =>
      _one(c.read(safetyKillSwitchGateRepositoryProvider).watchKillSwitch()),
  'LedgerEventRepository.watchLedgerEventForm': (c) =>
      _one(c.read(journalLedgerEventRepositoryProvider).watchLedgerEventForm()),
  'LedgerRepository.watchOpenDiffs': (c) =>
      _one(c.read(journalLedgerRepositoryProvider).watchOpenDiffs()),
  'LedgerRepository.watchExternalHoldings': (c) =>
      _one(c.read(journalLedgerRepositoryProvider).watchExternalHoldings()),
  'LedgerRepository.watchRepairs': (c) =>
      _one(c.read(journalLedgerRepositoryProvider).watchRepairs()),
  'LedgerTrustRepository.watchGrade': (c) =>
      _one(c.read(journalLedgerTrustRepositoryProvider).watchGrade()),
  'LedgerTrustRepository.watchSelfReportSession': (c) => _each(
    <String>['general', 'pension', 'isa'],
    (String a) => _one(
      c
          .read(journalLedgerTrustRepositoryProvider)
          .watchSelfReportSession('2027-01', a),
    ),
  ),
  'MigrationRepository.watchPlanWizard': (c) =>
      _one(c.read(safetyMigrationRepositoryProvider).watchPlanWizard()),
  'MigrationRepository.watchPlanRecovery': (c) =>
      _one(c.read(safetyMigrationRepositoryProvider).watchPlanRecovery()),
  'MigrationRepository.watchEmergencyRecovery': (c) =>
      _one(c.read(safetyMigrationRepositoryProvider).watchEmergencyRecovery()),
  'OnboardingRepository.watchSteps': (c) => _each(
    OnboardingTrack.values,
    (OnboardingTrack t) =>
        _one(c.read(shellOnboardingRepositoryProvider).watchSteps(t)),
  ),
  'OnboardingRepository.watchStart': (c) =>
      _one(c.read(shellOnboardingRepositoryProvider).watchStart()),
  'OnboardingRepository.watchModeChoice': (c) =>
      _one(c.read(shellOnboardingRepositoryProvider).watchModeChoice()),
  'OnboardingRepository.watchStepList': (c) =>
      _one(c.read(shellOnboardingRepositoryProvider).watchStepList()),
  'OnboardingRepository.watchStep': (c) async => _each(
    (await _one(c.read(shellOnboardingRepositoryProvider).watchStepList())).rows
        .map((s) => s.stepId),
    (String id) =>
        _one(c.read(shellOnboardingRepositoryProvider).watchStep(id)),
  ),
  'OnboardingRepository.watchFinish': (c) =>
      _one(c.read(shellOnboardingRepositoryProvider).watchFinish()),
  'OnboardingRepository.watchRestart': (c) =>
      _one(c.read(shellOnboardingRepositoryProvider).watchRestart()),
  'OpsStatusRepository.watchWatchdog': (c) =>
      _one(c.read(shellOpsStatusRepositoryProvider).watchWatchdog()),
  'OpsStatusRepository.watchConnections': (c) =>
      _one(c.read(settingsOpsStatusRepositoryProvider).watchConnections()),
  'OpsStatusRepository.watchDeviceAccess': (c) =>
      _one(c.read(settingsOpsStatusRepositoryProvider).watchDeviceAccess()),
  'OpsStatusRepository.watchBackup': (c) =>
      _one(c.read(settingsOpsStatusRepositoryProvider).watchBackup()),
  'OpsStatusRepository.watchDiagnostics': (c) =>
      _one(c.read(shellOpsStatusRepositoryProvider).watchDiagnostics()),
  'OpsStatusRepository.watchAnnualReview': (c) =>
      _one(c.read(settingsOpsStatusRepositoryProvider).watchAnnualReview()),
  'OpsStatusRepository.watchDeviceRisk': (c) =>
      _one(c.read(shellOpsStatusRepositoryProvider).watchDeviceRisk()),
  'OpsSummaryRepository.watchToday': (c) =>
      _one(c.read(shellOpsSummaryRepositoryProvider).watchToday()),
  'OpsSummaryRepository.watchRhythm': (c) =>
      _one(c.read(shellOpsSummaryRepositoryProvider).watchRhythm()),
  'PerformanceRepository.series': (c) => _each(
    kReadModelSeriesCombos,
    ((PerfMetric, PerfGranularity, bool) k) => c
        .read(performanceRepositoryProvider)
        .series(metric: k.$1, granularity: k.$2, cumulative: k.$3),
  ),
  'PerformanceRepository.monthlyReport': (c) async => _each(
    (await c.read(performanceRepositoryProvider).reportArchive()).rows
        .where((r) => r.route != null)
        .map((r) => r.yyyyMm),
    (String m) => c.read(performanceRepositoryProvider).monthlyReport(m),
  ),
  'PerformanceRepository.afterTaxLadder': (c) =>
      c.read(performanceRepositoryProvider).afterTaxLadder(fiscalYear: '2027'),
  'PerformanceRepository.reportArchive': (c) =>
      c.read(performanceRepositoryProvider).reportArchive(),
  'PerformanceRepository.watchDisclosureGate': (c) =>
      _one(c.read(performanceRepositoryProvider).watchDisclosureGate()),
  'PerformanceRepository.drawdownContext': (c) =>
      c.read(performanceRepositoryProvider).drawdownContext(),
  'PerformanceRepository.contribution': (c) async => _each(
    await _one(c.read(shellConfigRepositoryProvider).watchRangePresets()),
    (DateRange r) =>
        c.read(performanceRepositoryProvider).contribution(range: r),
  ),
  'PerformanceRepository.annualReview': (c) =>
      c.read(performanceRepositoryProvider).annualReview(),
  'PerformanceRepository.goalPath': (c) async => _each(
    (await c.read(performanceRepositoryProvider).reportArchive()).rows
        .where((r) => r.route != null)
        .map((r) => r.yyyyMm),
    (String m) => c.read(performanceRepositoryProvider).goalPath(yyyyMm: m),
  ),
  'PledgeRepository.watchPledge': (c) =>
      _one(c.read(safetyPledgeRepositoryProvider).watchPledge()),
  'PostmortemRepository.watchPostmortems': (c) =>
      _one(c.read(safetyPostmortemRepositoryProvider).watchPostmortems()),
  'RebalanceRepository.watchEvents': (c) =>
      _one(c.read(rebalanceRepositoryProvider).watchEvents()),
  'RebalanceRepository.watchEvent': (c) async => _each(
    (await _one(c.read(rebalanceRepositoryProvider).watchEvents())).rows
        .map((e) => e.eventId),
    (String id) => _one(c.read(rebalanceRepositoryProvider).watchEvent(id)),
  ),
  'RebalanceRepository.watchNext': (c) =>
      _one(c.read(rebalanceRepositoryProvider).watchNext()),
  'RepairWizardRepository.watchRepair': (c) =>
      _one(c.read(safetyRepairWizardRepositoryProvider).watchRepair()),
  'ResumeGateRepository.watchGate': (c) =>
      _one(c.read(safetyResumeGateRepositoryProvider).watchGate()),
  'ResumeGateRepository.watchReport': (c) =>
      _one(c.read(safetyResumeGateRepositoryProvider).watchReport()),
  'RuleChangeGateRepository.watchGate': (c) =>
      _one(c.read(safetyRuleChangeGateRepositoryProvider).watchGate()),
  'RunbookRepository.watchRunbookIndex': (c) =>
      _one(c.read(shellRunbookRepositoryProvider).watchRunbookIndex()),
  'RunbookRepository.watchRunbook': (c) async => _each(
    (await _one(c.read(shellRunbookRepositoryProvider).watchRunbookIndex()))
        .rows
        .where((r) => !r.deepLink.contains('emergency'))
        .map((r) => _id(r.deepLink)),
    (String id) =>
        _one(c.read(shellRunbookRepositoryProvider).watchRunbook(id)),
  ),
  'RunbookRepository.watchEmergencyCard': (c) =>
      _one(c.read(shellRunbookRepositoryProvider).watchEmergencyCard()),
  'SafetyRepository.watchState': (c) =>
      _one(c.read(safetyRepositoryProvider).watchState()),
  'SelfAuditResolveRepository.watchResolve': (c) =>
      _one(c.read(safetySelfAuditResolveRepositoryProvider).watchResolve()),
  'SettingsRepository.watchHome': (c) =>
      _one(c.read(settingsRepositoryProvider).watchHome()),
  'SettingsRepository.watchOperations': (c) =>
      _one(c.read(settingsRepositoryProvider).watchOperations()),
  'SettingsRepository.watchCredentials': (c) =>
      _one(c.read(settingsRepositoryProvider).watchCredentials()),
  'SettingsRepository.watchAccountMapping': (c) =>
      _one(c.read(settingsRepositoryProvider).watchAccountMapping()),
  'SettingsRepository.watchContribution': (c) =>
      _one(c.read(settingsRepositoryProvider).watchContribution()),
  'SettingsRepository.watchDiagnosticsScreen': (c) =>
      _one(c.read(settingsRepositoryProvider).watchDiagnosticsScreen()),
  'SettingsRepository.watchAllocationEditor': (c) =>
      _one(c.read(settingsRepositoryProvider).watchAllocationEditor()),
  'WhatIfApi.simulateDeposit': (c) =>
      c.read(plannerWhatIfApiProvider).simulateDeposit(amountInput: '5000000'),
  'WhatIfApi.simulateWithdrawal': (c) => c
      .read(plannerWhatIfApiProvider)
      .simulateWithdrawal(amount: Decimal.fromInt(1000000)),
  'WhatIfApi.previewRebalance': (c) =>
      c.read(plannerWhatIfApiProvider).previewRebalance(),
  'WhatIfApi.estimateCosts': (c) async => c
      .read(plannerWhatIfApiProvider)
      .estimateCosts(
        (await c
                .read(plannerWhatIfApiProvider)
                .simulateDeposit(amountInput: '5000000'))
            .plan!
            .planId,
      ),
  'WhatIfApi.findPlan': (c) async => c
      .read(plannerWhatIfApiProvider)
      .findPlan(
        (await c
                .read(plannerWhatIfApiProvider)
                .simulateDeposit(amountInput: '5000000'))
            .plan!
            .planId,
      ),
};

/// 창구 하나의 결과 — 값(와이어 꼴) 또는 오류.
typedef _Got = ({Object? value, Object? error});

String _mark(_Got g) {
  if (g.error != null) return '×';
  final Object? v = g.value;
  final bool empty =
      v == null ||
      v is List<Object?> && v.isEmpty ||
      v is Map<String, Object?> &&
          (v.isEmpty ||
              switch (v['rows']) {
                final List<Object?> r => r.isEmpty,
                _ => false,
              });
  return empty ? '·' : '○';
}

/// 창구 → 때마다의 결과(한 번 훑어 두 시험이 같이 쓴다).
final Future<({Map<String, List<_Got>> live, Map<String, List<_Got>> sim})>
_swept = _sweep();

Future<({Map<String, List<_Got>> live, Map<String, List<_Got>> sim})>
_sweep() async {
  final ({List<_Snap> live, List<_Snap> sim, List<_Snap> evening}) w =
      await _ledgers;
  Future<Map<String, List<_Got>>> all(
    List<_Snap> snaps, {
    required bool live,
  }) async {
    final Map<String, List<_Got>> out = <String, List<_Got>>{};
    for (final _Snap s in snaps) {
      final _App a = await _App.open(s, live: live);
      for (final MapEntry<String, _Read> r in _reads.entries) {
        _Got g;
        try {
          g = (value: _json(await r.value(a.c).timeout(_wait)), error: null);
        } on Object catch (e) {
          g = (value: null, error: e);
        }
        (out[r.key] ??= <_Got>[]).add(g);
      }
      a.close();
    }
    return out;
  }

  return (
    live: await all(w.live, live: true),
    sim: await all(w.sim, live: false),
  );
}

/// 값 안의 글자 전부.
Iterable<String> _strings(Object? v) sync* {
  if (v is String) yield v;
  if (v is List<Object?>) yield* v.expand(_strings);
  if (v is Map<String, Object?>) yield* v.values.expand(_strings);
}

class _Pusher implements ReadModelPusher {
  final Map<String, int> sent = <String, int>{};
  @override
  Future<ReadModelPushResult> push({
    required String deviceId,
    required int epoch,
    required ReadModelTable table,
    required List<Map<String, Object?>> rows,
  }) async {
    jsonEncode(rows); // 실물 전송기가 하는 직렬화 — 못 하면 여기서 던진다.
    sent[table.name] = (sent[table.name] ?? 0) + rows.length;
    return ReadModelPushResult.answered(
      code: null,
      epoch: epoch,
      accepted: rows.length,
      skipped: 0,
    );
  }
}

/// 계약의 읽기 함수 전부(`저장소.함수`) — 소스에서 뽑는다.
Set<String> _contractReads() {
  final Set<String> out = <String>{};
  final Directory dir = Directory(
    '../../packages/domain_contracts/lib/src/repositories',
  );
  for (final File f in dir.listSync().whereType<File>().where(
    (File f) => f.path.endsWith('.dart'),
  )) {
    final String src = f.readAsStringSync().replaceAll(RegExp('//[^\\n]*'), '');
    int n = 0;
    for (final RegExpMatch c in RegExp(
      r'abstract (?:interface |base )?class (\w+)[^{]*\{([\s\S]*?)\n\}',
    ).allMatches(src)) {
      for (final RegExpMatch m in RegExp(
        r'(?:Stream|Future)<[\s\S]*?>\s+(\w+)\(',
      ).allMatches(c[2]!)) {
        out.add('${c[1]}.${m[1]}');
        n++;
      }
    }
    expect(n, greaterThan(0), reason: '${f.path}: 읽기 함수를 뽑지 못했다');
  }
  return out;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDownAll(deleteTempDirs);

  test('① 계약의 읽기 함수 = 이 시험의 목록(새 함수 = 여기에도)', () {
    final Set<String> contract = _contractReads();
    final Set<String> repos = <String>{
      for (final String m in contract) m.split('.').first,
    };
    expect(repos, containsAll(_notInjected.keys), reason: '안 여는 창구 목록이 낡았다');
    expect(
      contract
          .where((String m) => !_notInjected.containsKey(m.split('.').first))
          .toSet(),
      _reads.keys.toSet(),
    );
    expect(_reads.keys, containsAll(_exceptions.keys));
    expect(_reads.keys, containsAll(_leftovers.keys));
  });

  test('② 창구마다 여섯 때의 결과 = 표 · 🔴 실전에서만 안 서는 것 0', () async {
    final ({Map<String, List<_Got>> live, Map<String, List<_Got>> sim}) w =
        await _swept;
    String marks(List<_Got> g) => g.map(_mark).join();
    (String, String) got(String m) => (marks(w.live[m]!), marks(w.sim[m]!));
    (String, String) want(String m) => switch (_exceptions[m]) {
      (final String live, final String sim, _) => (live, sim),
      null => ('○○○○○○', '○○○○○○○'),
    };
    Object? error(String m) => <_Got>[
      ...w.live[m]!,
      ...w.sim[m]!,
    ].map((_Got g) => g.error).nonNulls.firstOrNull;
    final List<String> diff = _reads.keys
        .where((String m) => got(m) != want(m))
        .map((String m) => '$m 실전·모의 ${got(m)} ← 표 ${want(m)} · ${error(m)}')
        .toList();
    // 같은 때끼리 맞댄다 — 확정 직후의 짝 = 개시 직후(둘 다 갓 연 장부) · 나머지는 모의의 같은 때(한 칸 뒤).
    final List<String> liveOnly =
        <(String, int)>[
              for (final String m in _reads.keys)
                for (int i = 0; i < 6; i++) (m, i),
            ]
            .where(((String, int) k) {
              final (String live, String sim) = got(k.$1);
              return live[k.$2] == '×' && sim[k.$2 == 0 ? 0 : k.$2 + 1] != '×';
            })
            .map(((String, int) k) => '${k.$1} ${k.$2 + 1}번째 때')
            .toList();
    expect(liveOnly, isEmpty, reason: '모의에서는 서는데 실전에서만 안 선다');
    expect(diff, isEmpty, reason: diff.join('\n'));
    // 🆕 R425 — 첫 평가 전의 «×» = 읽기 실패가 아니라 «아직 값이 없음» · 언제 보이는지까지 말한다(실전 · 모의 같음).
    for (final (String read, List<_Got> got) in <(String, List<_Got>)>[
      for (final String m in <String>['drawdownContext', 'contribution']) ...[
        ('$m 실전', w.live['PerformanceRepository.$m']!),
        ('$m 모의', w.sim['PerformanceRepository.$m']!),
      ],
    ]) {
      expect('${got.first.error}', contains('계좌 가치를 처음 계산합니다'), reason: read);
    }
  }, timeout: _long);

  test('③ 실전 장부에 남은 «모의» · «등록 전» 말 = 아는 것뿐', () async {
    final Map<String, List<_Got>> live = (await _swept).live;
    final Map<String, Set<String>> got =
        <String, Set<String>>{
          for (final MapEntry<String, List<_Got>> e in live.entries)
            e.key: e.value
                .expand((_Got g) => _strings(g.value))
                .where(_leftoverWords.hasMatch)
                .toSet(),
        }..removeWhere(
          (String m, Set<String> hit) =>
              hit.isEmpty || _proseRepos.contains(m.split('.').first),
        );
    expect(got, <String, Set<String>>{
      for (final MapEntry<String, Map<String, String>> e in _leftovers.entries)
        e.key: e.value.keys.toSet(),
    });
    // 🔴 미결 552(R423) — 관찰 중(첫 · 둘째 때 — 주문을 내지 않는다) = 칩 · 모드 칸 · 설정 카드 모두 «관찰 중» · 승격 뒤 = «자동 주문 중».
    for (final String m in <String>['watchHome', 'watchOperations']) {
      final List<_Got> g = live['SettingsRepository.$m']!;
      for (int i = 0; i < g.length; i++) {
        final Set<String> said = _strings(g[i].value).toSet();
        expect(
          (
            said.contains('실전 · 관찰 중 · 계산 자가 검사: 아직 실행하지 않았습니다'),
            said.contains('실전 · 관찰 중'),
            said.any((String s) => s.contains('자동 주문 중')),
          ),
          i < 2 ? (true, true, false) : (false, false, true),
          reason: '$m ${i + 1}번째 때',
        );
      }
    }
    // 🔴 미결 551(R423) — 여섯 때 모두: 실전 계좌 셋 = 가린 번호 + 확인 시각 · 연결 세 줄 = 정상 · 연결됨 · 연결됨.
    for (final _Got g in live['SettingsRepository.watchAccountMapping']!) {
      final AccountMappingVm vm = AccountMappingVm.fromJson(
        g.value! as Map<String, Object?>,
      );
      final List<AccountRow> real = vm.accounts
          .where((AccountRow a) => a.kindLabel != '모의 01')
          .toList();
      expect(real, hasLength(3));
      for (final AccountRow a in real) {
        expect(a.maskedNumberText, startsWith('****'));
        expect(a.checkText, startsWith('실전 서버 잔고 확인 01-22 '));
      }
    }
    for (final _Got g in live['OpsStatusRepository.watchConnections']!) {
      final ConnectionsVm vm = ConnectionsVm.fromJson(
        g.value! as Map<String, Object?>,
      );
      expect(
        vm.rows
            .take(3)
            .map((ConnectionRow r) => (r.label, r.statusLabel))
            .toList(),
        <(String, String)>[
          ('증권사 연결(실전)', '정상'),
          ('원격 사본(Supabase)', '연결됨'),
          ('기록 저장소(GitHub)', '연결됨'),
        ],
      );
    }
  }, timeout: _long);

  test('④ 뷰어로 보내기 — 여섯 때 모두 모든 표가 나간다', () async {
    for (final _Snap s in (await _ledgers).live) {
      final _Pusher push = _Pusher();
      final _App a = await _App.open(s, live: true, pusher: push);
      final ReadModelPushReport r = (await runOperatorReadModelPush(
        rt: a.phone.rt,
        repos: operatorReadModelReposOf(a.c),
      ))!;
      expect(r.noLease, isFalse, reason: s.name);
      expect(
        r.tables.where(
          (ReadModelTablePush t) => t.outcome != ReadModelPushOutcome.ok,
        ),
        isEmpty,
        reason: '${s.name}: ${r.tables}',
      );
      expect(r.tables, hasLength(18), reason: '보내는 표 17 + 봉투');
      // 하나뿐인 판은 늘 한 행 — 빈 채로 «보냄»이 되지 않는다.
      for (final String t in <String>[
        'rm_safety_state',
        'rm_config_view',
        'rm_sleeve_allocation',
        'rm_ops_summary',
        'rm_ledger_trust',
      ]) {
        expect(push.sent[t], 1, reason: '${s.name} $t');
      }
      a.close();
    }
  }, timeout: _long);

  testWidgets('⑤ 자주 보는 화면 — 예외 0 · 로딩 끝 · 정말 열렸다', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 9000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final List<_Snap> live = (await tester.runAsync(() => _ledgers))!.live;
    final List<String> bad = <String>[];
    final Set<String> retry = <String>{};
    final Set<String> notYet = <String>{};
    for (final _Snap s in live) {
      final _App a = (await tester.runAsync(() => _App.open(s, live: true)))!;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: a.c,
          child: const AutoAlphaQuantOperatorApp(shell: true),
        ),
      );
      // 있어야 할 글([must])이나 «다시 시도»가 뜨고 로딩이 끝날 때까지.
      Future<void> settle(Finder must) async {
        int left = 80;
        do {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 5)),
          );
          await tester.pump(const Duration(milliseconds: 50));
        } while (--left > 0 &&
            (_loading(tester).isNotEmpty ||
                must.evaluate().isEmpty &&
                    _retry.evaluate().isEmpty &&
                    _notYet.evaluate().isEmpty));
      }

      Future<void> look(String screen, String must) async {
        final Finder has = find.textContaining(must);
        await settle(has);
        final String at = '${s.name} $screen';
        final Object? e = tester.takeException();
        final List<String> spin = _loading(tester);
        final bool opened = has.evaluate().isNotEmpty;
        bad.addAll(
          <String?>[
            e == null ? null : '$at: 예외 $e',
            spin.isEmpty ? null : '$at: 로딩이 끝나지 않는다 $spin',
            opened || _notYetScreens.contains(at) ? null : '$at: «$must» 없음',
          ].nonNulls,
        );
        retry.addAll(_retry.evaluate().map((_) => at));
        notYet.addAll(_notYet.evaluate().map((_) => at));
      }

      // 앱 껍데기가 뜬 뒤에 탭을 누른다.
      await settle(find.byKey(const Key('s01-tabs')));
      for (final (String tab, String must) in <(String, String)>[
        (ShellLabels.tabHome, '운영 홈 기준'),
        (ShellLabels.tabJournal, '일지 기준'),
        (ShellLabels.tabHoldings, '잔고 기준'),
        (ShellLabels.tabPlan, '투자금 플래너'),
        (ShellLabels.tabMore, '설정 기준'),
      ]) {
        await tester.tap(
          find.descendant(
            of: find.byKey(const Key('s01-tabs')),
            matching: find.text(tab),
          ),
        );
        await tester.pump(const Duration(milliseconds: 400));
        await look(tab, must);
      }
      for (final MapEntry<String, String> l in _screens.entries) {
        a.c.read(shellLinkOpenerProvider).open(l.key);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await look(l.key, l.value);
        a.c
            .read(shellNavigatorKeyProvider)
            .currentState!
            .popUntil((Route<dynamic> r) => r.isFirst);
        await tester.pump(); // 닫히는 움직임을 끝낸다 — 앞 화면의 글이 다음 화면에 섞이지 않게.
        await tester.pump(const Duration(milliseconds: 400));
      }
      await tester.pumpWidget(const SizedBox.shrink());
      a.close();
      await tester.pump(const Duration(seconds: 1));
    }
    expect(bad, isEmpty, reason: bad.join('\n'));
    expect(retry, isEmpty, reason: '까닭 없이 «다시 시도»만 남은 화면');
    expect(notYet, _notYetScreens);
  }, timeout: _long);

  test('⑥ 말한 시각에 정말 보인다 — 첫 시세(18:30) 뒤 입금 미리보기 · 첫 평가(20:30) 뒤 낙폭', () async {
    final ({List<_Snap> live, List<_Snap> sim, List<_Snap> evening}) w =
        await _ledgers;
    Future<(String?, String?, String?)> at(_Snap s) async {
      final _App a = await _App.open(s, live: true);
      final WhatIfApi plan = a.c.read(plannerWhatIfApiProvider);
      final DepositPreviewResult deposit = await plan.simulateDeposit(
        amountInput: '5000000',
      );
      final RebalancePreviewResult preview = await plan.previewRebalance();
      String? wait;
      try {
        await a.c.read(performanceRepositoryProvider).drawdownContext();
      } on NotYetAvailable catch (e) {
        wait = e.text;
      }
      a.close();
      return (deposit.blockedText, preview.blockedText, wait);
    }

    const String price =
        '아직 시세가 없어 계산할 수 없습니다. 오늘 18:30에 첫 시세를 받으면 다시 계산해 주세요.';
    const String equity =
        '아직 값이 없습니다. 오늘 20:30에 계좌 가치를 처음 계산합니다. 그 뒤에 이 화면을 다시 열면 볼 수 있습니다.';
    expect(await at(w.live.first), (price, price, equity));
    expect(await at(w.evening.first), (null, null, equity));
    expect(await at(w.evening.last), (null, null, null));
  }, timeout: _long);
}

final Finder _retry = find.text('다시 시도');
// 첫 문장은 제목 · 나머지는 설명으로 나뉘어 그려진다 — 설명 쪽으로 찾는다.
final Finder _notYet = find.textContaining('계좌 가치를 처음 계산합니다');

List<String> _loading(WidgetTester t) => t.allWidgets
    .where(
      (Widget w) =>
          w is ProgressIndicator && w.value == null ||
          '${w.runtimeType}'.endsWith('Skeleton'),
    )
    .map((Widget w) => '${w.runtimeType} ${w.key ?? ''}')
    .toList();
