// C-86 계약 v1.54 묶음 — X1 비상 복원 거부 등재 · S06 QR 연결 결과 머리 — 01 §62
// (🆕 계약 v1.54 · 발주자 위임 2026-11-14 — 권고대로 · K506~ · 01 §8 미결 427 · 438 ⓑ · 13 §8 R360 G5 · R364 DG2 · DG3 · R365 Q6 · R368).
//
// 정의: 「비상 복원 거부 다섯 = 계약 사전 `X1EmergencyRestoreResultCodes`(엔진 core `X1EmergencyRestoreCodes` 가 이 상수를 가리킨다)
//        + 결과 표본 `x1/x1_emergency_restore_results`(글자 = core `X1ScreenTexts.rejected`) ·
//        뷰어가 QR 로 연결한 뒤 S06 QR 카드의 머리 = 연결 결과 한 줄(DTO 칸 0 · 표본 `m9/device_access_claimed`)」.
//   ① 판 · 표본(1.54.0 이상 · 418 이상 · 신설 2) ② 비상 복원 사전 ③ 비상 복원 결과 표본 ④ S06 연결 결과 표본 ⑤ 원천 주석 · 판 이력.
// 🔴 이 판 = 계약 + core + 운영 앱 한 PR — 뷰어 · read_model_client · `ui_*` · DTO 칸 · 창구 · 라우트 0줄 · 비상 복원 문 닫힌 그대로.

import 'dart:convert';
import 'dart:io';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';

import 'c00_support.dart';

Map<String, Object?> _env(String path) =>
    jsonDecode(readFixture(path)) as Map<String, Object?>;

List<Map<String, Object?>> _rows(String path) =>
    (_env(path)['rows']! as List<Object?>).cast<Map<String, Object?>>();

String _lib(String rel) => File('${libDir.path}/src/$rel').readAsStringSync();

List<String> _domainsOf(String code) => <String>[
  for (final MapEntry<String, Set<String>> e in ContractCodes.byDomain.entries)
    if (e.value.contains(code)) e.key,
];

void main() {
  group('C-86 계약 v1.54 묶음 (01 §62)', () {
    // 🔵 v1.55(01 §63) — 판 글자 · 수 고정 = 최신 창 시험(C-87 ①)만.
    test('C-86 ① 판 · 표본 — 1.54.0 이상 · 418 이상(신설 2 · 나머지 버전 줄만) · 새 2 = 등재 · 봉투 판 = 계약 판', () {
      expect(contractVersion.compareTo('1.54.0'), greaterThanOrEqualTo(0));
      expect(FixturePaths.all.length, greaterThanOrEqualTo(418));
      expect(allFixtureFilesOnDisk(), hasLength(FixturePaths.all.length));
      expect(
        FixturePaths.all,
        containsAll(<String>[
          FixturePaths.x1X1EmergencyRestoreResults,
          FixturePaths.m9DeviceAccessClaimed,
        ]),
      );
      for (final String path in FixturePaths.all) {
        final Map<String, Object?> meta =
            _env(path)['meta']! as Map<String, Object?>;
        expect(meta['contract_version'], contractVersion, reason: path);
      }
    });

    test('C-86 ② 비상 복원 사전 — 다섯 · 한 도메인 · 이웃 X1 사전과 다른 축', () {
      expect(X1EmergencyRestoreResultCodes.values, <String>{
        'X1_EMERGENCY_RESTORE_CLOSED',
        'X1_REISSUE_INCOMPLETE',
        'X1_LIVE_REFUSED',
        'X1_RESTORE_DAY_STAMPED',
        'X1_REISSUE_NOT_IN_VAULT',
      });
      expect(
        ContractCodes.byDomain['x1_emergency_restore_result'],
        X1EmergencyRestoreResultCodes.values,
      );
      for (final String c in X1EmergencyRestoreResultCodes.values) {
        expect(_domainsOf(c), <String>[
          'x1_emergency_restore_result',
        ], reason: c);
      }
      // 이 폰 live 가 멀쩡함(덮지 않는다)은 복원 사전 그대로 — 손상 아닌 거부와 다른 글자.
      expect(
        X1RestoreResultCodes.liveExists,
        isNot(X1EmergencyRestoreResultCodes.liveRefused),
      );
    });

    test('C-86 ③ 비상 복원 결과 표본 — 5행 · X1_RECOVERY_STEP · BLOCKED · 코드 = 사전 다섯 · 넘김 0 · 다시 0 · 줄표 0', () {
      final List<SafetyActionResult> rows = _rows(
        FixturePaths.x1X1EmergencyRestoreResults,
      ).map(SafetyActionResult.fromJson).toList();
      expect(rows, hasLength(5));
      expect(
        rows.map((SafetyActionResult r) => r.reasonCode).toSet(),
        X1EmergencyRestoreResultCodes.values,
      );
      for (final SafetyActionResult r in rows) {
        expect(r.id, SafetyActionId.x1RecoveryStep, reason: r.actionRunId);
        expect(r.level, UiLevel.blocked, reason: r.actionRunId);
        expect(r.handoffRoute, isNull, reason: r.actionRunId);
        expect(r.retryable, isFalse, reason: r.actionRunId);
        expect(r.headline, startsWith('(합성) '), reason: r.actionRunId);
        expect(r.headline, isNot(contains('—')), reason: r.actionRunId);
        expect(r.actionRunId, startsWith('ar_x1e_'), reason: r.actionRunId);
      }
      expect(
        rows.map((SafetyActionResult r) => r.headline).toSet(),
        hasLength(5),
      );
      // 머리 = 기준 표본(x1_action_results)과 같은 봉투.
      for (final String k in <String>['as_of', 'meta']) {
        expect(
          _env(FixturePaths.x1X1EmergencyRestoreResults)[k],
          _env(FixturePaths.x1X1ActionResults)[k],
          reason: k,
        );
      }
    });

    test('C-86 ④ S06 연결 결과 — `device_access` 에서 `pairing.headline` 만 다름 · 발급 버튼 그대로 · QR 자리 · 만료 0', () {
      final Map<String, Object?> base = _rows(FixturePaths.m9DeviceAccess)
          .single;
      final Map<String, Object?> claimed = _rows(
        FixturePaths.m9DeviceAccessClaimed,
      ).single;
      final Map<String, Object?> was = base['pairing']! as Map<String, Object?>;
      final Map<String, Object?> now =
          claimed['pairing']! as Map<String, Object?>;
      expect(now['headline'], isNot(was['headline']));
      expect(<String, Object?>{
        ...claimed,
        'pairing': <String, Object?>{...now, 'headline': was['headline']},
      }, base);
      final PairingTicketCard card = DeviceAccessVm.fromJson(claimed).pairing!;
      expect(card.issueAction!.id, SettingsActionId.devicePairingTicketCreate);
      expect(card.qrSlotId, isNull);
      expect(card.expiresText, isNull);
      // 결과를 말하고(연결됐다) 다음 할 일(버튼 이름)을 말한다 · 시각 · 기기 이름 · 코드 0 · 줄표 0.
      expect(card.headline, contains('연결됐습니다'));
      expect(card.headline, contains('«${card.issueAction!.label}»'));
      expect(card.headline, isNot(matches(RegExp('[0-9A-Z]{3,}|—'))));
      // QR 을 보이는 동안의 머리와 다르다.
      expect(
        card.headline,
        isNot(
          DeviceAccessVm.fromJson(
            _rows(FixturePaths.m9DeviceAccessTicket).single,
          ).pairing!.headline,
        ),
      );
    });

    test('C-86 ⑤ 원천 주석 · 판 이력 — 1.54.0 · 01 §62 · 사전 · 표본 둘 · 생성 도구 · 뺀 것', () {
      final String mig = _lib('labels/migration_codes.dart');
      expect(mig, contains('01 §62'));
      expect(mig, contains('X1EmergencyRestoreCodes'));
      expect(_lib('dto/ops.dart'), contains('m9/device_access_claimed'));
      final String ver = _lib('contract_version.dart');
      expect(ver, contains("'1.54.0'"));
      expect(ver, contains('01 §62'));
      expect(ver, contains('X1EmergencyRestoreResultCodes'));
      expect(ver, contains('m9/device_access_claimed'));
      expect(ver, contains('gen_v154_x1_emergency_restore_fixtures.py'));
      // 앞 판 이력은 그대로 남는다.
      expect(ver, contains("'1.53.0'"));
    });
  });
}
