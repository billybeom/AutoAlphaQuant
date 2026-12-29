// C-98 계약 v1.66 — 운영 권한이 없어 주문을 못 내면 말한다 — 01 §74
// (🆕 계약 v1.66 · 발주자 위임 2026-11-14 — 권고대로 · K571~ · 01 §8 미결 644 ⓐ · 13 §8 R458).
//
// 정의: 「서버가 이 폰의 운영 권한을 거부해 주문을 낼 수 없으면 그날 한 번 말한다 — 까닭은 셋이지만 할 일이 같아 코드는 하나」.
//   ① 판 · 표본(1.66.0 이상 · 431 이상 · 신설 0) ② 알림 하나(묶음 · 전량 49 · 사전 `alert_code` 하나 · 이웃 묶음 · 서버 거부 코드와 글자 겹침 0)
//   ③ 원천 주석 · 판 이력.
// 🔴 이 판 = 계약 + core 등급 · 글자 + data_sync · 운영 앱 발행 한 PR — DTO · 창구 · 라우트 · `ui_*` · 뷰어 · DDL 0줄.

import 'dart:convert';
import 'dart:io';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';

import 'c00_support.dart';

Map<String, Object?> _env(String path) =>
    jsonDecode(readFixture(path)) as Map<String, Object?>;

String _lib(String rel) => File('${libDir.path}/src/$rel').readAsStringSync();

void main() {
  group('C-98 계약 v1.66 (01 §74)', () {
    // 🔵 v1.67(01 §75) — 판 글자 · 수 고정 = 최신 창 시험(C-99 ①)만.
    test('C-98 ① 판 · 표본 — 1.66.0 이상 · 431 이상(신설 0) · 봉투 판 = 계약 판', () {
      expect(contractVersion.compareTo('1.66.0'), greaterThanOrEqualTo(0));
      expect(FixturePaths.all.length, greaterThanOrEqualTo(431));
      expect(allFixtureFilesOnDisk(), hasLength(FixturePaths.all.length));
      for (final String path in FixturePaths.all) {
        final Map<String, Object?> meta =
            _env(path)['meta']! as Map<String, Object?>;
        expect(meta['contract_version'], contractVersion, reason: path);
      }
    });

    test('C-98 ② 운영 권한 없음 하나 — 묶음 `operatorLease` · 전량 49 · 사전 `alert_code` 하나 · 이웃과 겹침 0', () {
      expect(AlertCodes.operatorLeaseRefused, 'OPERATOR_LEASE_REFUSED');
      expect(AlertCodes.operatorLease, <String>{
        AlertCodes.operatorLeaseRefused,
      });
      expect(AlertCodes.values, hasLength(49));
      expect(AlertCodes.values, containsAll(AlertCodes.operatorLease));
      expect(
        <String>[
          for (final MapEntry<String, Set<String>> e
              in ContractCodes.byDomain.entries)
            if (e.value.contains(AlertCodes.operatorLeaseRefused)) e.key,
        ],
        <String>['alert_code'],
      );
      // 할 일이 다른 이웃(받지 못함 = 연결 · 로그인 / 빠진 주문 = 할 일 없음)과 다른 묶음 · 서버 거부 코드를 그대로 싣지 않는다.
      expect(
        AlertCodes.operatorLease.intersection(<String>{
          ...AlertCodes.viewerCommand,
          ...AlertCodes.missedOrders,
          ...LeaseRpcResultCodes.values,
        }),
        isEmpty,
      );
      final String src = _lib('labels/alert_codes.dart');
      expect(src, contains('49종'));
      expect(src, contains('01 §74'));
      // 가는 곳 = 등록된 라우트.
      expect(AppRoutes.all, contains(AppRoutes.settingsDevices));
    });

    test('C-98 ③ 원천 주석 · 판 이력 — 1.66.0 · 01 §74 · 코드 · 생성 도구 · 앞 판 그대로', () {
      final String ver = _lib('contract_version.dart');
      expect(ver, contains("'1.66.0'"));
      expect(ver, contains('01 §74'));
      expect(ver, contains('OPERATOR_LEASE_REFUSED'));
      expect(ver, contains('gen_v166_operator_lease_alert_fixtures.py'));
      expect(ver, contains("'1.65.0'"));
      expect(ver, contains("'1.64.0'"));
    });
  });
}
