// C-93 계약 v1.61 — X1 새 폰 복구의 «증권사 키» 링크 — 01 §69
// (🆕 계약 v1.61 · 발주자 2026-12-24 «고쳐 줘» · 세부 = 발주자 위임 2026-11-14 — 권고대로 · K550~ · 01 §8 미결 531 · 13 §8 R412).
//
// 정의: 「복원한 새 폰은 생체 인증 전까지 온보딩 밖으로 나가지 못한다 — 그동안 증권사 키 화면(S02)으로 가는 길은 이 VM 의
//        `keysLink` 하나다」.
//   ① 판 · 표본(1.61.0 · 426 · 신설 1 · 개정 8) ② 칸(9벌 전부 `keys_link` 키 · 왕복 · 없는 키 = null)
//   ③ 링크 ⇔ 복원 끝 ∧ 단계 5행 ∧ 생체 전 ∧ 잠김 · 끝 아님 · 링크 = settingsCredentials · `restartLink` 와 함께 오지 않는다
//   ④ 키가 없는 표본 — 막힌 행 · 어느 키인지 · 동작 0 · 코드 0 ⑤ 원천 주석 · 판 이력.
// 🔴 이 판 = 계약 + core + data_sync + 운영 앱 + `ui_safety` 한 PR — 뷰어 · 창구 · 라우트 · 동작 id · DDL · 수치 0.

import 'dart:convert';
import 'dart:io';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';

import 'c00_support.dart';

Map<String, Object?> _env(String path) =>
    jsonDecode(readFixture(path)) as Map<String, Object?>;

Map<String, Object?> _row(String path) =>
    (_env(path)['rows']! as List<Object?>).single! as Map<String, Object?>;

String _lib(String rel) => File('${libDir.path}/src/$rel').readAsStringSync();

const List<String> _recoveries = <String>[
  FixturePaths.x1RecoveryEmergencyFencing,
  FixturePaths.x1RecoveryEmergencyStart,
  FixturePaths.x1RecoveryFull,
  FixturePaths.x1RecoveryGapViolation,
  FixturePaths.x1RecoveryGateBiometric,
  FixturePaths.x1RecoveryGateObserving,
  FixturePaths.x1RecoveryKeysMissing,
  FixturePaths.x1RecoveryPlanScan,
  FixturePaths.x1RecoveryRestoreRejected,
];

void main() {
  group('C-93 계약 v1.61 (01 §69)', () {
    // 🔵 v1.62(01 §70) — 판 글자 · 수 고정 = 최신 창 시험(C-94 ①)만.
    test('C-93 ① 판 · 표본 — 1.61.0 이상 · 426 이상(신설 1) · 봉투 판 = 계약 판', () {
      expect(contractVersion.compareTo('1.61.0'), greaterThanOrEqualTo(0));
      expect(FixturePaths.all.length, greaterThanOrEqualTo(426));
      expect(allFixtureFilesOnDisk(), hasLength(FixturePaths.all.length));
      expect(FixturePaths.all, contains(FixturePaths.x1RecoveryKeysMissing));
      for (final String path in FixturePaths.all) {
        final Map<String, Object?> meta =
            _env(path)['meta']! as Map<String, Object?>;
        expect(meta['contract_version'], contractVersion, reason: path);
      }
    });

    test(
      'C-93 ② 칸 — 새 폰 9벌 전부 `keys_link` 키 · 왕복 = 같은 글자 · 없는 키(앞 판) = null',
      () {
        for (final String path in _recoveries) {
          final Map<String, Object?> raw = _row(path);
          expect(raw, contains('keys_link'), reason: path);
          final X1RecoveryVm vm = X1RecoveryVm.fromJson(raw);
          final Map<String, Object?> back =
              jsonDecode(jsonEncode(vm.toJson())) as Map<String, Object?>;
          expect(back['keys_link'], raw['keys_link'], reason: path);
          expect(X1RecoveryVm.fromJson(back), vm, reason: path);
        }
        expect(
          X1RecoveryVm.fromJson(
            <String, Object?>{..._row(FixturePaths.x1RecoveryKeysMissing)}
              ..remove('keys_link'),
          ).keysLink,
          isNull,
        );
      },
    );

    test(
      'C-93 ③ 🔴 링크 ⇔ 복원 끝 ∧ 5행 ∧ 생체 전 ∧ 잠김 · 끝 아님 · 링크 = settingsCredentials',
      () {
        int shown = 0;
        for (final String path in _recoveries) {
          final X1RecoveryVm vm = X1RecoveryVm.fromJson(_row(path));
          final bool want =
              vm.restore?.level == UiLevel.ok &&
              vm.steps.length == X1RecoveryStepCodes.ordered.length &&
              vm.steps.last.level != UiLevel.ok &&
              vm.lockedLabel == null &&
              vm.doneLabel == null;
          expect(vm.keysLink != null, want, reason: path);
          if (vm.keysLink == null) continue;
          shown++;
          expect(vm.keysLink!.deepLink, AppRoutes.settingsCredentials);
          expect(vm.keysLink!.label, contains('증권사 키'));
          expect(vm.restartLink, isNull, reason: path);
        }
        expect(shown, 4);
      },
    );

    test('C-93 ④ 키 없음 표본 — 2단계 막힘 · 없는 키 이름 줄 · 동작 0 · 막힘 코드 0', () {
      final X1RecoveryVm vm = X1RecoveryVm.fromJson(
        _row(FixturePaths.x1RecoveryKeysMissing),
      );
      expect(vm.level, UiLevel.blocked);
      expect(vm.reasonCode, X1OrderSealCodes.inProgress);
      final X1StepRow gap = vm.steps[1];
      expect(gap.code, X1RecoveryStepCodes.gapRebuilt);
      expect(gap.level, UiLevel.blocked);
      expect(gap.actions, isEmpty);
      expect(gap.blockCode, isNull);
      for (final String key in <String>['위탁', 'ISA', '연금저축']) {
        expect(gap.lines.join(), contains(key));
      }
    });

    test('C-93 ⑤ 원천 주석 · 판 이력 — 1.61.0 · 01 §69 · 표본 · 생성 도구 · 앞 판 그대로', () {
      final String dto = _lib('dto/migration.dart');
      expect(dto, contains('01 §69'));
      expect(dto, contains('LinkAction? keysLink'));
      final String ver = _lib('contract_version.dart');
      expect(ver, contains("'1.61.0'"));
      expect(ver, contains('01 §69'));
      expect(ver, contains('x1/recovery_keys_missing'));
      expect(ver, contains('gen_v161_x1_keys_link_fixtures.py'));
      expect(ver, contains("'1.60.0'"));
    });
  });
}
