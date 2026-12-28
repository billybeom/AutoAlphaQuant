// C-94 계약 v1.62 — 빠진 주문 알림 — 01 §70
// (🆕 계약 v1.62 · 발주자 위임 2026-11-14 — 권고대로 · K552~ · 01 §8 미결 515 ⓐ · 535 ~ 538 · 13 §8 R417).
//
// 정의: 「계획한 주문이 끝내 나가지 못하면 말한다 — 코드 하나(할 일이 같다) · 주문이 나가지 않을 수 있는데 나간다고 말하지 않는다」.
//   ① 판 · 표본(1.62.0 · 426 · 신설 0) ② 알림 하나(묶음 · 전량 48 · 사전 `alert_code` 하나 · 이웃 묶음과 겹침 0)
//   ③ 표본 글자 둘(보류 · 재개 완료) ④ 원천 주석 · 판 이력.
// 🔴 이 판 = 계약 + core 등급 · 글자 + data_sync 발행 한 PR — DTO · 창구 · 라우트 · `ui_*` · 뷰어 · DDL 0줄.

import 'dart:convert';
import 'dart:io';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';

import 'c00_support.dart';

Map<String, Object?> _env(String path) =>
    jsonDecode(readFixture(path)) as Map<String, Object?>;

/// 표본 [path] 에서 코드가 [code] 인 행.
Map<String, Object?> _alert(String path, String code) =>
    (_env(path)['rows']! as List<Object?>)
        .cast<Map<String, Object?>>()
        .singleWhere((Map<String, Object?> r) => r['code'] == code);

String _lib(String rel) => File('${libDir.path}/src/$rel').readAsStringSync();

void main() {
  group('C-94 계약 v1.62 (01 §70)', () {
    // 🔵 v1.63(01 §71) — 판 글자 · 수 고정 = 최신 창 시험(C-95 ①)만.
    test('C-94 ① 판 · 표본 — 1.62.0 이상 · 426 이상(신설 0) · 봉투 판 = 계약 판', () {
      expect(contractVersion.compareTo('1.62.0'), greaterThanOrEqualTo(0));
      expect(FixturePaths.all.length, greaterThanOrEqualTo(426));
      expect(allFixtureFilesOnDisk(), hasLength(FixturePaths.all.length));
      for (final String path in FixturePaths.all) {
        final Map<String, Object?> meta =
            _env(path)['meta']! as Map<String, Object?>;
        expect(meta['contract_version'], contractVersion, reason: path);
      }
    });

    test('C-94 ② 빠진 주문 하나 — 묶음 `missedOrders` · 전량 48 이상 · 사전 `alert_code` 하나 · 보류와 다른 코드', () {
      expect(AlertCodes.plannedOrdersMissed, 'PLANNED_ORDERS_MISSED');
      expect(AlertCodes.missedOrders, <String>{AlertCodes.plannedOrdersMissed});
      // 🔵 v1.66(01 §74) — 전량 수 고정 = 최신 창 시험(C-98 ②)만.
      expect(AlertCodes.values.length, greaterThanOrEqualTo(48));
      expect(AlertCodes.values, containsAll(AlertCodes.missedOrders));
      expect(
        <String>[
          for (final MapEntry<String, Set<String>> e
              in ContractCodes.byDomain.entries)
            if (e.value.contains(AlertCodes.plannedOrdersMissed)) e.key,
        ],
        <String>['alert_code'],
      );
      // 미룸(다시 시도한다) ≠ 빠짐(다시 내지 않는다) — 할 일도 뜻도 다르다.
      expect(
        AlertCodes.missedOrders,
        isNot(contains(AlertCodes.staleOrdersHeld)),
      );
      final String src = _lib('labels/alert_codes.dart');
      expect(src, contains('01 §70'));
    });

    test('C-94 ③ 🔴 표본 글자 — 보류는 다시 시도함을 말하고 · 재개 완료는 주문이 나간다고 못 박지 않는다', () {
      final Map<String, Object?> held = _alert(
        FixturePaths.m8AlertsStaleOrdersHeld,
        AlertCodes.staleOrdersHeld,
      );
      expect(held['title'], contains('미뤘습니다'));
      expect(held['body_text'], contains('다시 시도합니다'));
      expect(held['level'], 'P1');
      final String resumed =
          _alert(
                FixturePaths.m8AlertsSafetyResume,
                AlertCodes.resumeCompleted,
              )['body_text']!
              as String;
      expect(resumed, contains('낼 주문이 있으면'));
      expect(resumed, isNot(contains('. 주문은')));
    });

    test('C-94 ④ 원천 주석 · 판 이력 — 1.62.0 · 01 §70 · 코드 · 생성 도구 · 앞 판 그대로', () {
      final String ver = _lib('contract_version.dart');
      expect(ver, contains("'1.62.0'"));
      expect(ver, contains('01 §70'));
      expect(ver, contains('PLANNED_ORDERS_MISSED'));
      expect(ver, contains('gen_v162_missed_orders_fixtures.py'));
      expect(ver, contains("'1.61.0'"));
    });
  });
}
