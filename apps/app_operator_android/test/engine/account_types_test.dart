// 🆕 R342 — 계좌 유형 원천 · 실전 기동의 SAF-309 주문 hold(설계 13 §8 R342 · 01 §8 미결 304) — 실 SQLite · 실물 자산.
//
// 🔵 잡는 것: ① 기본 원천 = 앱에 실린 사람 값 자산(POT 계좌가 절세계좌로 등록돼 있다) ② 못 읽음 = 빈 목록(던지지 않는다)
//    ③ 🔴 별칭 = 지금 설정(개시 결정이 가리키는 등재 판) — 자산의 «정한 값» 별칭이 아니다 ④ 거부 = 기동 거부가 아니라 주문 hold.

import 'dart:convert';
import 'dart:io';

import 'package:app_operator_android/engine/account_types.dart';
import 'package:app_operator_android/engine/engine_boot.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/platform/bootstrap.dart'
    show kOperatorBootInputs, operatorBootInputs;
import 'package:core_engine/core_engine.dart'
    show P0sHumanInputs, P0sOpsConfig, P0sStrategyIds, TaxAccountType;
import 'package:domain_contracts/domain_contracts.dart'
    show OperatingMode, RunMode, Saf309Codes, SafetyHoldCodes;
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' show Database;

import 'support.dart';

/// POT 계좌 별칭만 바꾼 설정.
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

  /// 모의 파일 + 실전 파일(커밋의 live 몫) — [potAlias] 없음 = 개시 결정 없음.
  (LedgerFiles, Database) liveLedger(String? potAlias) {
    final Directory dir = tempLedgerDir();
    final LedgerFiles f = openFiles(dir, clock);
    addTearDown(f.close);
    writeSimMode(f.sim, clock, committed: OperatingMode.autoTrade);
    final Database live = writeLiveMode(dir, clock);
    addTearDown(live.close);
    if (potAlias != null) writeLiveOpening(live, clock, _cfg(potAlias));
    return (f, live);
  }

  BootInputs inputs({AccountTypesSource types = registeredAccountTypes}) =>
      BootInputs(approvedOf: (Database _, RunMode m) => 1, accountTypes: types);

  test('🔴 기본 원천 = 실린 자산 그대로 — 발주자가 정한 POT 계좌가 절세계좌로 등록돼 있다', () async {
    final Map<String, Object?> raw = jsonDecode(
      File('../../packages/data_sync/assets/config/p0s_human.json')
          .readAsStringSync(),
    ) as Map<String, Object?>;
    final Map<String, Object?> wire =
        raw['account_types']! as Map<String, Object?>;
    final Map<String, TaxAccountType> types = await registeredAccountTypes();
    expect(types.keys.toSet(), wire.keys.toSet());
    for (final MapEntry<String, Object?> e in wire.entries) {
      expect(types[e.key], TaxAccountType.of(e.value! as String));
    }
    final String pot =
        (raw['accounts']! as Map<String, Object?>)[P0sStrategyIds.pot]!
            as String;
    expect(types[pot]!.taxAdvantaged, isTrue);
  });

  test('기본값 = 실물 원천(부르는 쪽이 잊어도 막이가 꺼지지 않는다) · 조립 앱 입력도 같다', () {
    for (final BootInputs i in <BootInputs>[
      const BootInputs(),
      kOperatorBootInputs,
      operatorBootInputs(deviceId: 'd'),
    ]) {
      expect(identical(i.accountTypes, registeredAccountTypes), isTrue);
    }
  });

  test('🔴 못 읽음(예외 · Error) = 빈 목록 — 던지지 않는다', () async {
    expect(
      await accountTypesOrNone(() async => throw const FormatException('x')),
      isEmpty,
    );
    expect(await accountTypesOrNone(() => throw StateError('x')), isEmpty);
    expect(
      await accountTypesOrNone(
        () async => const <String, TaxAccountType>{'isa': TaxAccountType.isa},
      ),
      const <String, TaxAccountType>{'isa': TaxAccountType.isa},
    );
  });

  test('🔴 별칭 = 지금 설정 — 그 원장 · 그 모드의 개시 판 · 개시 없음 = null', () {
    final (LedgerFiles f, Database live) = liveLedger('general');
    expect(currentPotAlias(live, RunMode.live), 'general');
    expect(currentPotAlias(live, RunMode.simInternal), isNull);
    expect(currentPotAlias(f.sim, RunMode.live), isNull);
    expect(currentPotAlias(liveLedger(null).$2, RunMode.live), isNull);
  });

  test('🔴 별칭 읽기가 던져도 null(닫힌 원장)', () {
    final (LedgerFiles _, Database live) = liveLedger('isa');
    live.close();
    expect(currentPotAlias(live, RunMode.live), isNull);
  });

  group('🔴 실전 기동(실물 자산)', () {
    Future<EngineReady> boot(String? alias, {BootInputs? i}) async {
      final EngineBoot b = await bootEngine(
        liveLedger(alias).$1,
        clock: clock,
        inputs: i ?? inputs(),
      );
      return b
          as EngineReady; // 거부(EngineRejected)면 여기서 깨진다 — 대사 · 판정 잡이 돌아야 한다.
    }

    test('정상 설정(POT = isa) = hold 0 · 나머지 결과 그대로', () async {
      final EngineReady r = await boot('isa');
      expect(r.orderHold, isNull);
      expect(r.holds, <String>{SafetyHoldCodes.liveAwaitingKeys});
      expect(r.runMode, RunMode.live);
    });

    test(
      '🔴 등재 판의 POT 계좌가 과세 계좌 = 기동은 하고 주문만 멈춘다(자산의 정한 값은 isa 그대로)',
      () async {
        final EngineReady r = await boot('general');
        expect(r.orderHold, Saf309Codes.denyTaxableAccount);
        // 🆕 R378 — 화면 · 상시 알림 칸 = 계약 코드.
        expect(r.holds, <String>{
          SafetyHoldCodes.liveAwaitingKeys,
          SafetyHoldCodes.potAccountUnconfirmed,
        });
      },
    );

    test('🔴 모름 = 막는다 — 목록에 없는 별칭 · 개시 판 없음 · 자산 읽기 실패', () async {
      for (final EngineReady r in <EngineReady>[
        await boot('isa-2'),
        await boot(null),
        await boot(
          'isa',
          i: inputs(types: () async => throw const FormatException('꼴 틀림')),
        ),
        await boot('isa', i: inputs(types: () => throw StateError('자산 없음'))),
      ]) {
        expect(r.orderHold, Saf309Codes.denyUnverifiedFailClosed);
        expect(r.holds, contains(SafetyHoldCodes.potAccountUnconfirmed));
      }
    });
  });

  test('모의 기동 = 막지 않는다(과세 · 못 읽음 어느 쪽도 hold 0)', () async {
    for (final AccountTypesSource types in <AccountTypesSource>[
      registeredAccountTypes,
      () async => throw const FormatException('x'),
    ]) {
      final LedgerFiles f = openFiles(tempLedgerDir(), clock);
      addTearDown(f.close);
      writeSimMode(f.sim, clock, committed: OperatingMode.autoTrade);
      final EngineReady r = await bootEngine(
        f,
        clock: clock,
        inputs: inputs(types: types),
      ) as EngineReady;
      expect(r.orderHold, isNull);
      expect(r.holds, isEmpty);
    }
  });
}
