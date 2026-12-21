// 운영 설정 원천 — 자산 = SPEC 02 §4 `operations` 블록 그대로(설계 13 §8 R148 Z2 · Z4).
//
// 🔵 잡는 것: 자산이 SPEC 의 잠정 값을 그대로 싣는다(바꾸려면 SPEC 과 함께 — 발주자 확정) · 글자 → 읽기 · 꼴 틀림.

import 'dart:io';

import 'package:core_engine/core_engine.dart'
    show OperationsConfig, ResumeLadder;
import 'package:data_sync/data_sync.dart';
import 'package:test/test.dart';

void main() {
  test('🔴 자산 = SPEC 02 §4 operations 값(v2.45 · ✅ v2.48 확정)', () {
    final OperationsConfig c = operationsConfigFromText(
      File(kOperationsAssetPath).readAsStringSync(),
    );
    expect(c.liveDryRunObservationTradingDays, 2);
    expect(c.maintenanceOverdueHours, 72);
    expect(c.fencingMarginMinutes, 10);
    expect(c.brokerTokenResidualHours, isNull);
    expect(c.planObservationTradingDays, 2);
    expect(c.emergencyObservationTradingDays, 5);
    expect(c.ticketTtlMinutes, 15);
    expect(c.derivedResyncDailyCap, 3);
    // 🆕 R330 — D9 = 올린다(✅ 2026-12-03 발주자 · 13 §8 R328 · SPEC v2.48 02 §4 · 04 §3-1 v2.45 ⑧).
    expect(c.backupUpload, isTrue);
    // 🆕 미결 220 ⓑ — 정정 체인 상한 = 01 §10-3 B6 문서값(SPEC 02 §4 v2.45 정정 · 새 수치 0).
    expect(c.amendChainMax, 2);
    // 🆕 R278(미결 227 · §46 K323 ②) — 실사 현금 허용 오차 = 발주자 수치 대기(키는 있고 값 = null · 엔진 기본값 0).
    expect(c.raw.containsKey('self_report_cash_tolerance_krw'), isTrue);
    expect(c.selfReportCashToleranceKrw, isNull);
    expect(c.maintenanceOverdue, const Duration(hours: 72));
    // 🆕 미결 423(R363 · SPEC 02 §4 v2.49 잠정) — S06 조회 기기 목록 다시 읽기 간격.
    expect(c.viewerListRefreshSeconds, 60);
    expect(c.viewerListRefresh, const Duration(seconds: 60));
    // 🆕 미결 434 ⓐ(R366 · SPEC 02 §4 v2.50 잠정) — 운영 앱 앞 화면 명령 당김 간격(뒤 = 리스 갱신 T/3 core 상수).
    expect(c.commandPullForegroundSeconds, 120);
    expect(c.commandPullForeground, const Duration(minutes: 2));
    // 🆕 R150 — 재개 사다리 = SPEC 권고값(core 참조 값과 같다 · 동작 0 변경).
    expect(
      c.resumeLadder!.gapLadderTradingDays,
      ResumeLadder.defaults.gapLadderTradingDays,
    );
    expect(c.resumeLadder!.backupGapDays, ResumeLadder.defaults.backupGapDays);
    expect(
      c.raw.keys,
      containsAll(<String>[
        'contribution_day',
        'rule_change',
        'pledge',
        'intervention',
        'resume',
        'migration',
        'devices',
      ]),
    );
  });

  test('자산 키 = 패키지 자산 규약', () {
    expect(kOperationsAssetPath, 'assets/config/operations.json');
    expect(
      kOperationsAssetKey,
      'packages/data_sync/assets/config/operations.json',
    );
  });

  test('글자 꼴 틀림 = FormatException', () {
    expect(() => operationsConfigFromText('not json'), throwsFormatException);
    expect(() => operationsConfigFromText('[1]'), throwsFormatException);
  });
}
