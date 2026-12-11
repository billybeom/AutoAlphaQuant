// C-82 계약 v1.50 묶음 — D9 올리기 사전 · X1 진행기 결과 · S06 QR 생체 · 뷰어 게이트 글자 · 거부 화면 X1 비상 링크 · 글자 정정 — 01 §58
// (🆕 계약 v1.50 · 발주자 위임 2026-11-14 — 권고대로 · K472~K483 · 01 §8 미결 354 · 372 · 341 · 312 · 343 · 289 · 296 · 328 · 13 §8 R343).
//
// 정의: 「바깥 올리기(D9)의 엔진 거부 글자 다섯 = `BackupUploadResultCodes`(`backup_upload_result` · 경보 등재 0) · X1 옛 폰 4~9단계
//        진행기 글자 넷 = `X1PlanStepResultCodes`(`x1_plan_step_result`) · S09 은 새 칸 없이 기존 칸에 올리기 상태를 묶는다(표본 VM 3 ·
//        결과 1) · S06 QR 발급 생체 목적 = `viewerPairing`(뒤에 더함) · 뷰어 게이트 앞 · 게이트 값 글자 = `ViewerGateText` 여섯 ·
//        거부 화면 X1 비상 링크 글자 = 그리는 조건이 열릴 때까지 쓰지 않는 한 줄 · 나머지 = 주석 · 시험 글자 정정(동작 0)」.
//   ① 판 · 표본(1.50.0 · 415 · 새 5) ② 올리기 사전 ③ X1 진행기 사전 ④ 생체 목적 ⑤ S09 VM 3 ⑥ S09 올리기 결과 ⑦ X1 진행기 결과
//   ⑧ 뷰어 게이트 글자 ⑨ 거부 화면 비상 링크 ⑩ 원천 주석 · 정정.
// 🔴 이 판 = 계약만(엔진 · data_sync · 운영 앱 · `ui_*` 무변경) — 엔진 상수 ↔ 계약 사전 대조 시험 = 01 §8 미결 381(그 카드 몫).

import 'dart:convert';
import 'dart:io';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';

import 'c00_support.dart';

Map<String, Object?> _env(String path) =>
    jsonDecode(readFixture(path)) as Map<String, Object?>;

List<Map<String, Object?>> _rows(String path) =>
    (_env(path)['rows']! as List).cast<Map<String, Object?>>();

Map<String, Object?> _vm(String path) => _rows(path).single;

/// 🆕 v1.50 신설 5(파일 이름 바이트 차례).
const List<String> _newFixtures = <String>[
  FixturePaths.m9BackupUploadActionResults,
  FixturePaths.m9BackupUploadFailed,
  FixturePaths.m9BackupUploadOff,
  FixturePaths.m9BackupUploaded,
  FixturePaths.x1X1PlanStepResults,
];

/// S09 올리기 VM 3.
const List<String> _uploadVms = <String>[
  FixturePaths.m9BackupUploaded,
  FixturePaths.m9BackupUploadFailed,
  FixturePaths.m9BackupUploadOff,
];

/// 새 폰에서 받을 수 있다는 약속 · 경로 · 크기 · 주소 글자(받기 = D9f 뒤 · 05 S09 «노출 금지»).
final List<RegExp> _badUploadText = <RegExp>[
  RegExp('새 폰에서|받을 수 있|복원할 수 있'),
  RegExp(r'\.sqlite|manifest|backup/'),
  RegExp('KB|MB|GB|바이트'),
  RegExp('https?://|github|@'),
];

List<String> _domainsOf(String code) => <String>[
  for (final MapEntry<String, Set<String>> e in ContractCodes.byDomain.entries)
    if (e.value.contains(code)) e.key,
];

void main() {
  group('C-82 계약 v1.50 묶음 (01 §58)', () {
    // 🔵 판 글자(1.50.0) 고정 = 판 올리기 커밋(R325 1.49.0 #402 병합 뒤 · 01 §58 K472).
    // 🔵 v1.51(01 §59) — 판 글자 · 수 고정 = 최신 창 시험(C-83 ①)만.
    test(
      'C-82 ① 판 · 표본 — 1.50.0 이상 · 415 이상(신설 5) · 새 5 = 등재 · 봉투 판 = 계약 판',
      () {
        expect(contractVersion.compareTo('1.50.0'), greaterThanOrEqualTo(0));
        expect(FixturePaths.all.length, greaterThanOrEqualTo(415));
        expect(allFixtureFilesOnDisk(), hasLength(FixturePaths.all.length));
        for (final String path in FixturePaths.all) {
          final Map<String, Object?> meta =
              _env(path)['meta']! as Map<String, Object?>;
          expect(meta['contract_version'], contractVersion, reason: path);
        }
        for (final String path in _newFixtures) {
          expect(FixturePaths.all, contains(path));
        }
      },
    );

    test('C-82 ② 올리기 사전 — 다섯 글자 · 한 도메인 · 확인 결과 · 경보와 다른 축(등재 0)', () {
      expect(BackupUploadResultCodes.values, <String>{
        'BACKUP_UPLOAD_OFF',
        'BACKUP_TOO_LARGE',
        'BACKUP_SECRET_BLOCKED',
        'BACKUP_REMOTE_CONFLICT',
        'BACKUP_REMOTE_MISSING',
      });
      expect(
        ContractCodes.byDomain['backup_upload_result'],
        BackupUploadResultCodes.values,
      );
      for (final String c in BackupUploadResultCodes.values) {
        expect(_domainsOf(c), <String>['backup_upload_result'], reason: c);
        expect(BackupResultCodes.values, isNot(contains(c)), reason: c);
        expect(AlertCodes.values, isNot(contains(c)), reason: c);
      }
    });

    test('C-82 ③ X1 진행기 사전 — 넷 · 한 도메인 · 4단계 막음 · 저널 · 진행 단계와 다른 축', () {
      expect(X1PlanStepResultCodes.values, <String>{
        'X1_BACKUP_PUSH_FAILED',
        'X1_BACKUP_NOT_UPLOADED',
        'X1_BACKUP_NOT_CONFIRMED',
        'X1_RETIRE_NOT_MIGRATED',
      });
      expect(
        ContractCodes.byDomain['x1_plan_step_result'],
        X1PlanStepResultCodes.values,
      );
      for (final String c in X1PlanStepResultCodes.values) {
        expect(_domainsOf(c), <String>['x1_plan_step_result'], reason: c);
        expect(X1StepBlockCodes.values, isNot(contains(c)), reason: c);
        expect(X1JournalResultCodes.values, isNot(contains(c)), reason: c);
      }
    });

    test(
      'C-82 ④ 생체 목적 — 여섯째 = S06 QR 발급 · 뒤에 더함 · 글자 = 무엇을 하는지 · 수치 · 서약 0',
      () {
        expect(BiometricPurpose.values, hasLength(6));
        expect(BiometricPurpose.values.last, BiometricPurpose.viewerPairing);
        expect(BiometricPurpose.viewerPairing.wire, 'VIEWER_PAIRING');
        final BiometricPrompt b = BiometricPromptText.of(
          BiometricPurpose.viewerPairing,
        );
        expect(b, same(BiometricPromptText.viewerPairing));
        expect(b.title, contains('QR'));
        expect(b.subtitle, contains('볼 수 있게'));
        expect('${b.title}${b.subtitle}', isNot(matches(RegExp(r'\d'))));
        expect('${b.title}${b.subtitle}', isNot(contains('서약')));
        expect('${b.title}${b.subtitle}', isNot(contains('주문')));
      },
    );

    test('C-82 ⑤ S09 VM 3 — 기준 `backup` 과 세 칸(지난 백업 · 등급 · 고지)만 다르다 · 새 칸 0 · 약속 · 경로 글자 0', () {
      final Map<String, Object?> base = _vm(FixturePaths.m9Backup);
      final Map<String, UiLevel> level = <String, UiLevel>{
        FixturePaths.m9BackupUploaded: UiLevel.ok,
        FixturePaths.m9BackupUploadFailed: UiLevel.watch,
        FixturePaths.m9BackupUploadOff: UiLevel.info,
      };
      const Set<String> changed = <String>{
        'last_backup_text',
        'level',
        'notice_text',
      };
      for (final String path in _uploadVms) {
        final Map<String, Object?> row = _vm(path);
        expect(row.keys.toList(), base.keys.toList(), reason: path);
        for (final String k in base.keys) {
          if (changed.contains(k)) continue;
          expect(jsonEncode(row[k]), jsonEncode(base[k]), reason: '$path $k');
        }
        final BackupVm vm = BackupVm.fromJson(row);
        expect(vm.level, level[path], reason: path);
        expect(vm.noticeText, isNotNull, reason: path);
        expect(vm.noticeText, isNot(base['notice_text']), reason: path);
        expect(vm.runAction?.id, SettingsActionId.backupRunNow, reason: path);
        for (final String s in <String>[vm.lastBackupText, vm.noticeText!]) {
          for (final RegExp rx in _badUploadText) {
            expect(
              rx.hasMatch(s),
              isFalse,
              reason: '$path «$s» ~ ${rx.pattern}',
            );
          }
        }
        expect(
          jsonEncode(_env(path)['as_of']),
          jsonEncode(_env(FixturePaths.m9Backup)['as_of']),
          reason: '$path 봉투',
        );
      }
      expect(
        BackupVm.fromJson(_vm(FixturePaths.m9BackupUploaded)).lastBackupText,
        contains('바깥 저장소에 올림'),
      );
      expect(
        BackupVm.fromJson(_vm(FixturePaths.m9BackupUploadFailed)).noticeText,
        contains('다시 눌러'),
      );
      expect(
        BackupVm.fromJson(_vm(FixturePaths.m9BackupUploadOff)).noticeText,
        contains('바깥 올리기가 꺼져'),
      );
    });

    test('C-82 ⑥ S09 올리기 결과 — 7행 · id 하나 · 코드 = 사전 − 받기 + 접수 · 레벨 5값 · 넘김 · 재시도 0 · «(합성)»', () {
      final List<ActionResult> rows = _rows(
        FixturePaths.m9BackupUploadActionResults,
      ).map(ActionResult.fromJson).toList();
      expect(rows, hasLength(7));
      expect(rows.map((ActionResult r) => r.id).toSet(), <SettingsActionId>{
        SettingsActionId.backupRunNow,
      });
      expect(rows.map((ActionResult r) => r.reasonCode).toSet(), <String?>{
        ...BackupUploadResultCodes.values.difference(<String>{
          BackupUploadResultCodes.remoteMissing,
        }),
        null,
      });
      expect(
        rows.map((ActionResult r) => r.level).toSet(),
        UiLevel.values.toSet(),
      );
      expect(
        rows.map((ActionResult r) => r.actionRunId).toSet(),
        hasLength(rows.length),
      );
      for (final ActionResult r in rows) {
        expect(r.handoffRoute, isNull, reason: r.actionRunId);
        expect(r.retryable, isFalse, reason: r.actionRunId);
        expect(r.headline, startsWith('(합성) '), reason: r.actionRunId);
        for (final RegExp rx in _badUploadText) {
          expect(rx.hasMatch(r.headline), isFalse, reason: r.actionRunId);
        }
      }
      // 🔴 올리지 못한 갈래는 «지점은 이 폰에 남아 있습니다» 를 말한다(지우지 않았다).
      for (final ActionResult r in rows) {
        if (r.level == UiLevel.ok || r.level == UiLevel.info) continue;
        expect(r.headline, contains('이 폰에 남아'), reason: r.actionRunId);
      }
    });

    test('C-82 ⑦ X1 진행기 결과 — 4행 · X1_PLAN_STEP · BLOCKED · 코드 = 사전 넷 · 넘김 0 · 다시 = 전송 실패 · 미올림 둘', () {
      final List<SafetyActionResult> rows = _rows(
        FixturePaths.x1X1PlanStepResults,
      ).map(SafetyActionResult.fromJson).toList();
      expect(rows, hasLength(4));
      expect(
        rows.map((SafetyActionResult r) => r.reasonCode).toSet(),
        X1PlanStepResultCodes.values,
      );
      for (final SafetyActionResult r in rows) {
        expect(r.id, SafetyActionId.x1PlanStep, reason: r.actionRunId);
        expect(r.level, UiLevel.blocked, reason: r.actionRunId);
        expect(r.handoffRoute, isNull, reason: r.actionRunId);
        expect(r.headline, startsWith('(합성) '), reason: r.actionRunId);
        expect(
          r.retryable,
          r.reasonCode == X1PlanStepResultCodes.backupPushFailed ||
              r.reasonCode == X1PlanStepResultCodes.backupNotUploaded,
          reason: r.actionRunId,
        );
      }
      expect(
        _env(FixturePaths.x1X1PlanStepResults)['as_of'],
        _env(FixturePaths.x1X1ActionResults)['as_of'],
      );
    });

    test('C-82 ⑧ 뷰어 게이트 글자 — 여섯 · 등급 · 글자 유일 · «업데이트 · 최신 판» = 게이트 값 둘뿐 · 다시 연결 = QR', () {
      expect(ViewerGateText.all, <ViewerGateNotice>[
        ViewerGateText.notPushed,
        ViewerGateText.unreachable,
        ViewerGateText.signedOut,
        ViewerGateText.revoked,
        ViewerGateText.degraded,
        ViewerGateText.incompatible,
      ]);
      expect(
        ViewerGateText.all.map((ViewerGateNotice n) => n.level).toList(),
        <UiLevel>[
          UiLevel.info,
          UiLevel.watch,
          UiLevel.act,
          UiLevel.act,
          UiLevel.watch,
          UiLevel.blocked,
        ],
      );
      expect(
        ViewerGateText.all.map((ViewerGateNotice n) => n.headline).toSet(),
        hasLength(6),
      );
      final RegExp update = RegExp('업데이트|최신 판');
      for (final ViewerGateNotice n in ViewerGateText.all) {
        expect(n.headline, isNotEmpty);
        expect(n.headline, isNot(matches(RegExp(r'\d'))), reason: n.headline);
        expect(
          update.hasMatch(n.headline),
          identical(n, ViewerGateText.degraded) ||
              identical(n, ViewerGateText.incompatible),
          reason: n.headline,
        );
      }
      expect(ViewerGateText.signedOut.headline, contains('QR'));
      expect(ViewerGateText.revoked.headline, contains('QR'));
      final String src = File('${libDir.path}/src/viewer_gate_text.dart')
          .readAsStringSync();
      expect(src, contains('01 §58'));
      expect(src, contains('코드 → 문구 매핑 금지'));
    });

    test(
      'C-82 ⑨ 거부 화면 비상 링크 — 한 줄 · 목적지 라우트 등록 · 할 일 넷이 고르지 않음 · 손상 글자 그대로',
      () {
        expect(LedgerOpenRefusalText.x1EmergencyLink, contains('기기 이전(비상)'));
        expect(AppRoutes.all, contains(AppRoutes.x1MigrationEmergency));
        final List<LedgerOpenGuide> picked = <LedgerOpenGuide>[
          for (final String code in <String>[
            ...LedgerOpenRefusalCodes.values,
            LedgerBoundaryReasonCodes.dbOpenFailed,
          ])
            for (final LedgerFile f in <LedgerFile>[
              LedgerFile.live,
              LedgerFile.sim,
            ])
              for (final bool d in <bool>[true, false])
                LedgerOpenRefusalText.of(code, file: f, damaged: d),
        ];
        for (final LedgerOpenGuide g in picked) {
          expect(g.headline, isNot(LedgerOpenRefusalText.x1EmergencyLink));
          expect(g.todo, isNot(contains('기기 이전(비상)')));
        }
        expect(
          LedgerOpenRefusalText.damagedLedger.todo,
          contains('혼자 시작하지 마세요'),
        );
        final String src = File(
          '${libDir.path}/src/ledger_open_refusal_text.dart',
        ).readAsStringSync();
        expect(src, contains('비상 복원(D9g)이 열린 판'));
      },
    );

    test('C-82 ⑩ 원천 주석 · 정정 — 판 이력 · 엔진 예고 걷음 · fill-origin 태그 1 · 카드 링크 · 표본 표지 · G-36', () {
      final String ver = File('${libDir.path}/src/contract_version.dart')
          .readAsStringSync();
      expect(ver, contains("'1.50.0'"));
      expect(ver, contains('01 §58'));
      expect(ver, contains('ViewerGateText'));
      final String rpc = File('${libDir.path}/src/schema/supabase_rpc.dart')
          .readAsStringSync();
      expect(rpc, isNot(contains('**엔진 예고** — SQL 본문')));
      expect(rpc, contains('sql/supabase_lease_rpc.sql'));
      final String ledger = File('${libDir.path}/src/schema/ledger_file.dart')
          .readAsStringSync();
      expect(ledger, isNot(contains('두 상태 허용')));
      expect(ledger, contains('C-56 ⑮ = 태그 1 하나만'));
      final String settings = File('${libDir.path}/src/dto/settings.dart')
          .readAsStringSync();
      expect(settings, contains('규칙 변경 게이트 = M5-9'));
      final String paths = File(
        '${libDir.path}/src/fixtures/fixture_paths.dart',
      ).readAsStringSync();
      expect(paths, contains('가능한 글자 · 엔진이 내지 않음'));
      expect(
        SettingsResultCodes.deviceAlreadyRevoked,
        'DEVICE_ALREADY_REVOKED',
      );
      final String codes = File('${libDir.path}/src/labels/settings_codes.dart')
          .readAsStringSync();
      expect(codes, contains('01 §8 미결 343'));
      final String ops = File('${libDir.path}/src/dto/ops.dart')
          .readAsStringSync();
      expect(ops, contains('K475'));
    });
  });
}
