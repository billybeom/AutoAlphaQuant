// 🆕 R378(미결 377 · 계약 v1.56 01 §64) — 실전 SAF-309 주문 hold 가 사람 눈에 닿는 세 자리 — 실 SQLite · 실물 기동 · 실린 계좌 유형 목록.
//
// 🔵 잡는 것: 기동 판정 하나(`bootEngine`)에서 ① 안전 상태(H-01 배너 재료 `holdLabels`) ② S05 운용 관리(모드 카드 · 엔진 줄) ③ 상시
//    알림(FGS)이 **같은 문장**을 말한다 · 절세계좌로 고친 판이면 셋 다 사라진다 · 실키 대기와 겹치면 둘 다 · 모의 = 0.
// 🔴 까닭 코드(`SAF309_*`)는 화면 글자에 나오지 않는다.

import 'dart:io';

import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_safety.dart';
import 'package:app_operator_android/app/operator_settings_repository.dart';
import 'package:app_operator_android/app/operator_view.dart';
import 'package:app_operator_android/engine/engine_boot.dart';
import 'package:app_operator_android/engine/fgs_status_source.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:core_engine/core_engine.dart'
    show OperationsTexts, P0sHumanInputs, P0sOpsConfig, P0sStrategyIds;
import 'package:domain_contracts/domain_contracts.dart'
    show
        OperatingMode,
        OperationsVm,
        RunMode,
        SafetyHoldCodes,
        SafetyState,
        UiLevel;
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' show Database;
import 'package:trading_runtime/trading_runtime.dart'
    show FgsNotice, buildFgsNotice;

import '../engine/support.dart';

const String _potLine =
    'POT 계좌가 절세계좌로 확인되지 않아 새 주문을 멈췄습니다. 계좌 연결표를 고친 새 버전의 앱이 필요합니다.';
const String _keysLine =
    '실전 키를 확인하기 전이라 자동 작업을 멈췄습니다. «증권사 키»에서 확인하면 다시 작동합니다.';

P0sOpsConfig _cfg(String potAlias) => P0sOpsConfig.of(
  P0sHumanInputs(
    aSymbol: '999990',
    accountByStrategy: <String, String>{
      P0sStrategyIds.sleeveA: 'isa',
      P0sStrategyIds.sleeveB: 'pension',
      P0sStrategyIds.sleeveC: 'general',
      P0sStrategyIds.pot: potAlias,
    },
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDownAll(deleteTempDirs);
  final FakeClock clock = FakeClock(kst(2027, 2, 1, 9, 5));

  /// 기동 한 번 → 세 자리가 받는 것([potAlias] = null 이면 모의 원장만).
  Future<({SafetyState home, OperationsVm s05, FgsNotice fgs})> seen(
    String? potAlias, {
    bool keysVerified = true,
  }) async {
    final Directory dir = tempLedgerDir();
    final LedgerFiles f = openFiles(dir, clock);
    addTearDown(f.close);
    writeSimMode(f.sim, clock, committed: OperatingMode.autoTrade);
    if (potAlias != null) {
      final Database live = writeLiveMode(dir, clock);
      addTearDown(live.close);
      writeLiveOpening(live, clock, _cfg(potAlias));
    }
    final EngineReady ready = await bootEngine(
      f,
      clock: clock,
      inputs: BootInputs(
        approvedOf: (Database _, RunMode m) => 1,
        liveKeysVerified: (Database _) async => keysVerified,
      ),
    ) as EngineReady;
    final OperatorRuntime rt = OperatorRuntime(files: f, clock: clock)
      ..view.value = operatorViewOf(ready, f);
    return (
      home: OperatorSafetyRepository(rt).state(),
      s05: await OperatorSettingsRepository(rt).operations(),
      fgs: buildFgsNotice(
        fgsStatusForReady(ready, calendars: rt.calendars, clock: clock),
      ),
    );
  }

  test('🔴 POT 계좌가 과세 · 목록에 없음 = 홈 배너 · S05 · 상시 알림이 같은 문장 · 할 일(ACT) · 까닭 코드 글자 0', () async {
    for (final String alias in <String>['general', 'isa-2']) {
      final ({SafetyState home, OperationsVm s05, FgsNotice fgs}) v =
          await seen(alias);
      expect(v.home.mode, RunMode.live, reason: alias);
      expect(v.home.holds, <String>[SafetyHoldCodes.potAccountUnconfirmed]);
      expect(v.home.holdLabels, <String>[_potLine], reason: alias);
      expect(v.s05.mode.holdLabel, _potLine, reason: alias);
      expect(
        (v.s05.control.stateLabel, v.s05.control.level),
        (OperationsTexts.heldOrders, UiLevel.watch),
        reason: '대사 · 판정 잡은 돈다 — «배치를 돌리지 않습니다» 가 아니다',
      );
      expect(v.fgs.level, UiLevel.act, reason: alias);
      expect(v.fgs.text, startsWith(_potLine), reason: alias);
      for (final String text in <String>[
        ...v.home.holdLabels,
        v.s05.mode.holdLabel!,
        v.fgs.text,
      ]) {
        expect(text, isNot(contains('SAF309')));
        expect(text, isNot(contains('POT_ACCOUNT')));
      }
    }
  });

  test('절세계좌로 확인된 판 = 셋 다 없음(«정상») · 모의 = 표시 0', () async {
    for (final String? alias in <String?>['isa', null]) {
      final ({SafetyState home, OperationsVm s05, FgsNotice fgs}) v =
          await seen(alias);
      expect(v.home.mode, alias == null ? RunMode.simInternal : RunMode.live);
      expect(v.home.holds, isEmpty, reason: '$alias');
      expect(v.home.holdLabels, isEmpty, reason: '$alias');
      expect(v.s05.mode.holdLabel, isNull, reason: '$alias');
      expect(v.s05.control.level, UiLevel.ok, reason: '$alias');
      expect(v.fgs.level, UiLevel.ok, reason: '$alias');
      expect(v.fgs.text, contains('정상'), reason: '$alias');
    }
  });

  test(
    '실키 대기와 겹침 = 홈 두 줄(실키 먼저) · S05 두 문장 + 배치 멈춤 · 상시 알림 = 첫째 한 줄',
    () async {
      final ({SafetyState home, OperationsVm s05, FgsNotice fgs}) v =
          await seen('general', keysVerified: false);
      expect(v.home.holdLabels, <String>[_keysLine, _potLine]);
      expect(v.s05.mode.holdLabel, '$_keysLine $_potLine');
      expect(v.s05.control.stateLabel, OperationsTexts.heldBatches);
      expect(v.fgs.text, startsWith(_keysLine));
      expect(v.fgs.text, isNot(contains(_potLine)));
    },
  );
}
