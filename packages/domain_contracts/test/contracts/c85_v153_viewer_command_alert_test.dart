// C-85 계약 v1.53 묶음 — 뷰어 명령 소비 알림 둘 — 01 §61
// (🆕 계약 v1.53 · 발주자 위임 2026-11-14 — 권고대로 · K500~ · 01 §8 미결 433 · 13 §8 R362 CP9 · CP10 · R366).
//
// 정의: 「운영 앱 명령 소비(엔진 깨어남 · 명령만 당기는 주기 R362)의 보고 그 순간 알림 = `AlertCodes.viewerCommand` 둘
//        (받지 못함 = 리스를 쥐었는데 명령 표를 구조적으로 못 읽음 / 처리 못 함 = 받은 명령 처리기가 던짐 — 할 일이 달라 둘)」.
//   ① 판 · 표본(1.53.0 이상 · 416 이상 · 버전 줄만) ② 알림 둘(묶음 · 전량 47 이상 · 사전 `alert_code` 하나 · 다른 묶음과 겹침 0)
//   ③ 원천 주석 · 판 이력.
// 🔴 이 판 = 계약 + core 등급 · 글자 + 운영 앱 발행 한 PR — 뷰어 · read_model_client · `ui_*` · DTO · 창구 · 라우트 0줄.

import 'dart:convert';
import 'dart:io';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';

import 'c00_support.dart';

Map<String, Object?> _env(String path) =>
    jsonDecode(readFixture(path)) as Map<String, Object?>;

String _lib(String rel) => File('${libDir.path}/src/$rel').readAsStringSync();

List<String> _domainsOf(String code) => <String>[
  for (final MapEntry<String, Set<String>> e in ContractCodes.byDomain.entries)
    if (e.value.contains(code)) e.key,
];

void main() {
  group('C-85 계약 v1.53 묶음 (01 §61)', () {
    // 🔵 v1.54(01 §62) — 판 글자 · 수 고정 = 최신 창 시험(C-86 ①)만.
    test('C-85 ① 판 · 표본 — 1.53.0 이상 · 416 이상(신설 0 · 버전 줄만) · 봉투 판 = 계약 판', () {
      expect(contractVersion.compareTo('1.53.0'), greaterThanOrEqualTo(0));
      expect(FixturePaths.all.length, greaterThanOrEqualTo(416));
      expect(allFixtureFilesOnDisk(), hasLength(FixturePaths.all.length));
      for (final String path in FixturePaths.all) {
        final Map<String, Object?> meta =
            _env(path)['meta']! as Map<String, Object?>;
        expect(meta['contract_version'], contractVersion, reason: path);
      }
    });

    test('C-85 ② 명령 소비 알림 둘 — 묶음 `viewerCommand` · 전량 47 이상 · 사전 `alert_code` 하나 · 다른 묶음과 겹치지 않음', () {
      expect(
        AlertCodes.viewerCommandPullBlocked,
        'VIEWER_COMMAND_PULL_BLOCKED',
      );
      expect(
        AlertCodes.viewerCommandHandlerFailed,
        'VIEWER_COMMAND_HANDLER_FAILED',
      );
      expect(AlertCodes.viewerCommand, <String>{
        AlertCodes.viewerCommandPullBlocked,
        AlertCodes.viewerCommandHandlerFailed,
      });
      // 🔵 v1.62(01 §70) — 전량 수 고정 = 최신 창 시험(C-94 ②)만.
      expect(AlertCodes.values.length, greaterThanOrEqualTo(47));
      expect(AlertCodes.values, containsAll(AlertCodes.viewerCommand));
      for (final String c in AlertCodes.viewerCommand) {
        // 알림 사전 하나에만 — 명령 거부(`CommandContextRejectCodes`) · 결과 줄 축과 글자가 다르다(C-82 ②).
        expect(_domainsOf(c), <String>['alert_code'], reason: c);
        expect(CommandContextRejectCodes.values, isNot(contains(c)));
      }
      // 조치가 다른 이웃 묶음과 겹치지 않는다 — K344 «주문은 막지 않습니다» · 킬스위치 · 바깥 백업.
      expect(
        AlertCodes.viewerCommand.intersection(<String>{
          ...AlertCodes.readModelPush,
          ...AlertCodes.killSwitch,
          ...AlertCodes.backupUpload,
        }),
        isEmpty,
      );
      final String src = _lib('labels/alert_codes.dart');
      expect(src, contains('01 §61'));
      expect(src, contains('낸 곳 · 코드 · 한국 날 하나'));
    });

    test('C-85 ③ 원천 주석 · 판 이력 — 1.53.0 · 01 §61 · 코드 둘 · 생성 도구', () {
      final String ver = _lib('contract_version.dart');
      expect(ver, contains("'1.53.0'"));
      expect(ver, contains('01 §61'));
      expect(ver, contains('VIEWER_COMMAND_PULL_BLOCKED'));
      expect(ver, contains('VIEWER_COMMAND_HANDLER_FAILED'));
      expect(ver, contains('gen_v153_viewer_command_alert_fixtures.py'));
      // 앞 판 이력은 그대로 남는다.
      expect(ver, contains("'1.52.0'"));
    });
  });
}
