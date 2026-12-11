// C-81 킬스위치가 미체결을 다 취소하지 못했다는 경보 — 01 §57
// (🆕 계약 v1.49 · 발주자 위임 2026-11-14 — 권고대로 · K462~ · 01 §8 미결 310 · 13 §8 R325 · SPEC 04 §3-6 ⑤).
//
// 정의: 「실계좌 킬스위치의 취소 보고에 실패 · 결과 불명 · 의도 불명이라 취소하지 않음 · 후보를 못 읽음이 하나라도 있으면
//        `KILL_SWITCH_CANCEL_INCOMPLETE` 경보 한 건(잠정 P0 · 사다리 · 같은 한국 날 다시 = 새 행 0) · 다 접수 · 제출 중뿐 · 모의 = 0 ·
//        접수 성공은 알리지 않는다(건별 결과 = `M5-1` · 경보 피로) · 본문에 건수 · 종목 · 계좌 0 · 링크 = 킬스위치 화면」.
//   ① 판 · 표본(1.49.0 이상 · 410 이상 — 🆕 v1.50 에 풂) ② 글자 · 묶음 · 전량 ③ 한 도메인 · 확인 결과 코드와 다른 축 ④ 원천 주석(묶음 문서 · 판 이력).
//   🔵 등급 = C-47 ⑥ 표(P0) · 판정 · 글자 · 링크 = core `killCancelAlertCodes` · `kAlertTexts` 시험 · 저장 = data_sync 킬스위치 저장 시험.

import 'dart:convert';
import 'dart:io';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';

import 'c00_support.dart';

void main() {
  group('C-81 킬스위치 취소 못 끝냄 경보 (01 §57)', () {
    // 🔵 판 글자(1.49.0) 고정 = 판 올리기 커밋(R304 1.48.0 #409 병합 뒤 · 01 §57 K462).
    // 🆕 v1.50(01 §58 K472) — 다음 판이 올라갔다: «이상» 으로 푼다(고정 = C-82 ①).
    test('C-81 ① 판 · 표본 — 1.49.0 이상 · 410 이상 · 봉투 판 = 계약 판', () {
      expect(contractVersion.compareTo('1.49.0'), greaterThanOrEqualTo(0));
      expect(FixturePaths.all.length, greaterThanOrEqualTo(410));
      expect(allFixtureFilesOnDisk(), hasLength(FixturePaths.all.length));
      for (final String path in FixturePaths.all) {
        final Map<String, Object?> meta =
            (jsonDecode(readFixture(path)) as Map<String, Object?>)['meta']!
                as Map<String, Object?>;
        expect(meta['contract_version'], contractVersion, reason: path);
      }
    });

    test('C-81 ② 글자 · 묶음 · 전량 — 40종 · 킬스위치 묶음 2', () {
      expect(
        AlertCodes.killSwitchCancelIncomplete,
        'KILL_SWITCH_CANCEL_INCOMPLETE',
      );
      // 🔵 v1.51(01 §59) +2 월간 리포트 → 전량 고정 = 최신 창(C-83 ⑥ · 42).
      expect(AlertCodes.values.length, greaterThanOrEqualTo(40));
      expect(
        AlertCodes.values,
        contains(AlertCodes.killSwitchCancelIncomplete),
      );
      expect(AlertCodes.killSwitch, <String>{
        'KILL_SWITCH_ACK_MISMATCH',
        'KILL_SWITCH_CANCEL_INCOMPLETE',
      });
      expect(AlertCodes.values.containsAll(AlertCodes.killSwitch), isTrue);
    });

    test('C-81 ③ 한 도메인(alert_code)뿐 · 확인 결과 코드와 다른 축', () {
      final List<String> domains = <String>[
        for (final MapEntry<String, Set<String>> e
            in ContractCodes.byDomain.entries)
          if (e.value.contains(AlertCodes.killSwitchCancelIncomplete)) e.key,
      ];
      expect(domains, <String>['alert_code']);
      expect(
        KillSwitchResultCodes.values,
        isNot(contains(AlertCodes.killSwitchCancelIncomplete)),
      );
      expect(
        AlertCodes.killSwitchCancelIncomplete,
        isNot(AlertCodes.killSwitchAckMismatch),
      );
    });

    test('C-81 ④ 원천 주석 — 판 이력 · 묶음 문서에 01 §57 · 모의 0 · 본문 수치 0', () {
      final String ver = File('${libDir.path}/src/contract_version.dart')
          .readAsStringSync();
      expect(ver, contains("'1.49.0'"));
      expect(ver, contains('KILL_SWITCH_CANCEL_INCOMPLETE'));
      expect(ver, contains('01 §57'));
      final String src = File('${libDir.path}/src/labels/alert_codes.dart')
          .readAsStringSync();
      expect(src, contains('01 §57'));
      expect(src, contains('모의(가상 취소는 원장에 남지 않는다'));
      expect(src, contains('건수 · 종목 · 계좌 0'));
    });
  });
}
