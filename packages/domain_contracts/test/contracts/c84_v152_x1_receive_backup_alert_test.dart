// C-84 계약 v1.52 묶음 — X1 새 폰 받기 거부 등재 · 바깥 백업 올리기 거부 알림 · 뷰어 시각 까닭 글자 · 주석 정정 — 01 §60
// (🆕 계약 v1.52 · 발주자 위임 2026-11-14 — 권고대로 · K493~K499 · 01 §8 미결 376 · 409 · 402 · 372 꼬리 · 13 §8 R359).
//
// 정의: 「새 폰 받기 거부 셋 = 계약 사전 `X1PlanReceiveResultCodes`(엔진 core `X1ReceiveLocalCodes` · data_sync `X1PlanReceiveCodes` 가
//        이 상수를 가리킨다) + 결과 표본 `x1/x1_plan_receive_results`(글자 = core `X1ScreenTexts.rejected`) ·
//        매일 아카이브 돌기의 바깥 백업 올리기 거부 그 순간 알림 = `AlertCodes.backupUpload` 셋(크기 · 시크릿 · 충돌 — 할 일이 달라 셋) ·
//        뷰어가 신선도를 모두 «오래됨»으로 둔 까닭 · 기기 시계 차이 한 줄 = `ViewerClockText` 둘(그리는 조건 = 다음 뷰어 카드)」.
//   ① 판 · 표본(1.52.0 · 416 · 신설 1) ② 받기 사전 ③ 받기 결과 표본 ④ 올리기 거부 알림 셋 ⑤ 뷰어 시각 까닭 글자
//   ⑥ 원천 주석 · 정정(«엔진 예고» 걷음 · 판 이력).
// 🔴 이 판 = 계약 + core · data_sync 한 PR — 뷰어 · read_model_client · 운영 앱 셸 · `ui_*` 0줄.

import 'dart:convert';
import 'dart:io';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';

import 'c00_support.dart';

Map<String, Object?> _env(String path) =>
    jsonDecode(readFixture(path)) as Map<String, Object?>;

List<Map<String, Object?>> _rows(String path) =>
    (_env(path)['rows']! as List).cast<Map<String, Object?>>();

String _lib(String rel) => File('${libDir.path}/src/$rel').readAsStringSync();

List<String> _domainsOf(String code) => <String>[
  for (final MapEntry<String, Set<String>> e in ContractCodes.byDomain.entries)
    if (e.value.contains(code)) e.key,
];

/// 뷰어 사람 글자에 새면 안 되는 것 — 코드 · 숫자 · 주소 · 머리 이름 · «업데이트»(앱을 바꿔서 풀리지 않는다).
final List<RegExp> _leak = <RegExp>[
  RegExp('[A-Z]{2,}_[A-Z]'),
  RegExp('[0-9]'),
  RegExp('https?://|supabase|Date'),
  RegExp('업데이트|최신 판'),
];

void main() {
  group('C-84 계약 v1.52 묶음 (01 §60)', () {
    // 🔵 v1.53(01 §61) — 판 글자 · 수 고정 = 최신 창 시험(C-85 ①)만.
    test('C-84 ① 판 · 표본 — 1.52.0 이상 · 416 이상(신설 1 · 나머지 버전 줄만) · 새 1 = 등재 · 봉투 판 = 계약 판', () {
      expect(contractVersion.compareTo('1.52.0'), greaterThanOrEqualTo(0));
      expect(FixturePaths.all.length, greaterThanOrEqualTo(416));
      expect(allFixtureFilesOnDisk(), hasLength(FixturePaths.all.length));
      expect(FixturePaths.all, contains(FixturePaths.x1X1PlanReceiveResults));
      for (final String path in FixturePaths.all) {
        final Map<String, Object?> meta =
            _env(path)['meta']! as Map<String, Object?>;
        expect(meta['contract_version'], contractVersion, reason: path);
      }
    });

    test('C-84 ② 받기 사전 — 셋 · 한 도메인 · 진행기 · 복원 · 리스 넘김 사전과 다른 축', () {
      expect(X1PlanReceiveResultCodes.values, <String>{
        'X1_TICKET_UNREADABLE',
        'X1_TICKET_BACKUP_MISMATCH',
        'X1_BACKUP_FETCH_FAILED',
      });
      expect(
        ContractCodes.byDomain['x1_plan_receive_result'],
        X1PlanReceiveResultCodes.values,
      );
      for (final String c in X1PlanReceiveResultCodes.values) {
        expect(_domainsOf(c), <String>['x1_plan_receive_result'], reason: c);
        expect(X1PlanStepResultCodes.values, isNot(contains(c)), reason: c);
        expect(X1RestoreResultCodes.values, isNot(contains(c)), reason: c);
        expect(LeaseHandoverResultCodes.values, isNot(contains(c)), reason: c);
        expect(BackupUploadResultCodes.values, isNot(contains(c)), reason: c);
      }
    });

    test('C-84 ③ 받기 결과 표본 — 3행 · X1_RECOVERY_STEP · BLOCKED · 코드 = 사전 셋 · 넘김 0 · 다시 = 받기 실패 하나', () {
      final List<SafetyActionResult> rows = _rows(
        FixturePaths.x1X1PlanReceiveResults,
      ).map(SafetyActionResult.fromJson).toList();
      expect(rows, hasLength(3));
      expect(
        rows.map((SafetyActionResult r) => r.reasonCode).toSet(),
        X1PlanReceiveResultCodes.values,
      );
      for (final SafetyActionResult r in rows) {
        expect(r.id, SafetyActionId.x1RecoveryStep, reason: r.actionRunId);
        expect(r.level, UiLevel.blocked, reason: r.actionRunId);
        expect(r.handoffRoute, isNull, reason: r.actionRunId);
        expect(r.headline, startsWith('(합성) '), reason: r.actionRunId);
        expect(r.actionRunId, startsWith('ar_x1r_'), reason: r.actionRunId);
        expect(
          r.retryable,
          r.reasonCode == X1PlanReceiveResultCodes.backupFetchFailed,
          reason: r.actionRunId,
        );
      }
      expect(
        rows.map((SafetyActionResult r) => r.headline).toSet(),
        hasLength(3),
      );
      // 머리 = 기준 표본(x1_action_results)과 같은 봉투.
      expect(
        _env(FixturePaths.x1X1PlanReceiveResults)['as_of'],
        _env(FixturePaths.x1X1ActionResults)['as_of'],
      );
      expect(
        _env(FixturePaths.x1X1PlanReceiveResults)['meta'],
        _env(FixturePaths.x1X1ActionResults)['meta'],
      );
    });

    test('C-84 ④ 올리기 거부 알림 셋 — 묶음 `backupUpload` · 전량 45 · 사전 `alert_code` 하나 · 결과 줄 축과 겹치지 않음', () {
      expect(AlertCodes.backupUploadTooLarge, 'BACKUP_UPLOAD_TOO_LARGE');
      expect(
        AlertCodes.backupUploadSecretBlocked,
        'BACKUP_UPLOAD_SECRET_BLOCKED',
      );
      expect(AlertCodes.backupUploadConflict, 'BACKUP_UPLOAD_CONFLICT');
      expect(AlertCodes.backupUpload, <String>{
        AlertCodes.backupUploadTooLarge,
        AlertCodes.backupUploadSecretBlocked,
        AlertCodes.backupUploadConflict,
      });
      // 🔵 v1.53(01 §61) — 전량 고정 = 최신 창 시험(C-85 ② · 47).
      expect(AlertCodes.values.length, greaterThanOrEqualTo(45));
      expect(AlertCodes.values, containsAll(AlertCodes.backupUpload));
      for (final String c in AlertCodes.backupUpload) {
        expect(_domainsOf(c), <String>['alert_code'], reason: c);
        // 결과 줄 축(`backup_upload_result`)과 글자가 다르다 — 화면 결과 ≠ 알림(C-82 ② 거꾸로).
        expect(BackupUploadResultCodes.values, isNot(contains(c)), reason: c);
      }
      // 다른 묶음과 겹치지 않는다(백업 나이 26h `BACKUP_STALE` = 자동 매매 묶음 그대로).
      expect(AlertCodes.autoTrade, contains(AlertCodes.backupStale));
      expect(
        AlertCodes.backupUpload.intersection(<String>{
          ...AlertCodes.autoTrade,
          ...AlertCodes.derivedSync,
          ...AlertCodes.readModelPush,
        }),
        isEmpty,
      );
      final String src = _lib('labels/alert_codes.dart');
      expect(src, contains('01 §60'));
      expect(src, contains('바깥 지점이 새로 생길 때까지 한 번'));
    });

    test('C-84 ⑤ 뷰어 시각 까닭 글자 `ViewerClockText` 둘 — INFO · 글자 서로 다름 · 게이트 · 명령 막힘 글자와 겹치지 않음 · 새는 것 0', () {
      expect(ViewerClockText.all, <ViewerGateNotice>[
        ViewerClockText.serverTimeUnknown,
        ViewerClockText.deviceClockOff,
      ]);
      for (final ViewerGateNotice n in ViewerClockText.all) {
        expect(n.level, UiLevel.info, reason: n.headline);
      }
      final Set<String> lines = ViewerClockText.all
          .map((ViewerGateNotice n) => n.headline)
          .toSet();
      expect(lines, hasLength(2));
      for (final ViewerGateNotice g in <ViewerGateNotice>[
        ...ViewerGateText.all,
        ...ViewerCommandGateText.all,
      ]) {
        expect(lines, isNot(contains(g.headline)));
      }
      for (final String line in lines) {
        expect(line.trim(), line);
        expect(line, endsWith('.'));
        expect(line, isNot(contains(' — ')));
        for (final RegExp bad in _leak) {
          expect(bad.hasMatch(line), isFalse, reason: '$line ~ $bad');
        }
      }
      // 모름 = 닫힌 쪽(«오래된 데이터»)을 말한다 · 기기 시계 = 서버 시각으로 판단한다.
      expect(ViewerClockText.serverTimeUnknown.headline, contains('오래된 데이터'));
      expect(ViewerClockText.deviceClockOff.headline, contains('서버 시각'));
      final String src = _lib('viewer_gate_text.dart');
      expect(src, contains('01 §60'));
      expect(src, contains('kViewerTimeMaxAge'));
    });

    test('C-84 ⑥ 원천 주석 · 정정 — «엔진 예고» 걷음(리스 넘김 · RECON 해제 · 보관 확정) · 판 이력', () {
      final String supa = _lib('labels/supabase_codes.dart');
      final String safety = _lib('labels/safety_codes.dart');
      for (final String src in <String>[supa, safety]) {
        expect(src, isNot(contains('🔵 **엔진 예고**')));
      }
      expect(supa, contains('SupabaseLeaseRpc'));
      expect(safety, contains('reconClearRejectCode'));
      expect(safety, contains('heldReviewRejectOf'));
      final String upload = _lib('labels/settings_codes.dart');
      expect(upload, contains('AlertCodes.backupUpload'));
      expect(upload, isNot(contains('🔴 알림 코드 등재 0')));
      final String ver = _lib('contract_version.dart');
      expect(ver, contains("'1.52.0'"));
      expect(ver, contains('01 §60'));
      expect(ver, contains('X1PlanReceiveResultCodes'));
      expect(ver, contains('BACKUP_UPLOAD_TOO_LARGE'));
      expect(ver, contains('ViewerClockText'));
      expect(ver, contains('gen_v152_x1_receive_fixtures.py'));
    });
  });
}
