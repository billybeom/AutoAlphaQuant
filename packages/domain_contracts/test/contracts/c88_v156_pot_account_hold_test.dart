// C-88 계약 v1.56 — 실전 POT 계좌 확인 안 됨 = 주문 hold 표시 — 01 §64
// (🆕 계약 v1.56 · 발주자 위임 2026-11-14 — 권고대로 · 01 §8 미결 377 · 13 §8 R342 G9 · R378).
//
// 정의: 「실전에서 POT 계좌가 절세계좌로 확인되지 않으면(SAF-309) 주문 배치가 멈춘다 — 그 사실이 `SafetyState.holds` 의 코드 하나
//        `POT_ACCOUNT_UNCONFIRMED` 와 짝 문장으로 온다(화면 · 상시 알림 = 문장만 · 까닭 코드 `SAF309_*` 는 오지 않는다)」.
//   ① 판 · 표본(1.56.0 이상 · 420 이상 · 개정 1) ② 사전(3종 · 한 도메인 · 이웃 축과 다른 글자) ③ 표본 셋째 행 ④ 글자 규칙
//   ⑤ 원천 주석 · 판 이력.
// 🔴 이 판 = 계약 + core 한 PR — DTO 칸 · 창구 · 라우트 · 동작 id · DDL · `ui_*` · 뷰어 · read_model_client 0줄.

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

void main() {
  group('C-88 계약 v1.56 (01 §64)', () {
    // 🔵 v1.57(01 §65) — 판 글자 · 수 고정 = 최신 창 시험(C-89 ①)만.
    test(
      'C-88 ① 판 · 표본 — 1.56.0 이상 · 420 이상(개정 1 · 나머지 버전 줄만) · 봉투 판 = 계약 판',
      () {
        expect(contractVersion.compareTo('1.56.0'), greaterThanOrEqualTo(0));
        expect(FixturePaths.all.length, greaterThanOrEqualTo(420));
        expect(allFixtureFilesOnDisk(), hasLength(FixturePaths.all.length));
        for (final String path in FixturePaths.all) {
          final Map<String, Object?> meta =
              _env(path)['meta']! as Map<String, Object?>;
          expect(meta['contract_version'], contractVersion, reason: path);
        }
      },
    );

    test('C-88 ② 사전 — hold 3종 · 도메인 `safety_hold` 하나 · 거부 코드(`SAF309_*`) · 차단 플래그와 다른 글자', () {
      const String pot = SafetyHoldCodes.potAccountUnconfirmed;
      expect(pot, 'POT_ACCOUNT_UNCONFIRMED');
      expect(SafetyHoldCodes.values.toList(), <String>[
        SafetyHoldCodes.liveAwaitingKeys,
        SafetyHoldCodes.migrationInProgress,
        pot,
      ]);
      expect(
        <String>[
          for (final MapEntry<String, Set<String>> e
              in ContractCodes.byDomain.entries)
            if (e.value.contains(pot)) e.key,
        ],
        <String>['safety_hold'],
      );
      expect(Saf309Codes.values, isNot(contains(pot)));
    });

    test(
      'C-88 ③ 표본 — `safety_states_holds` 셋째 행 = 둘째 행에서 hold 짝만 · 실전 · 왕복',
      () {
        final List<Map<String, Object?>> rows = _rows(
          FixturePaths.safetyStatesHolds,
        );
        expect(rows, hasLength(3));
        expect(<String, Object?>{
          ...rows[2],
          'holds': rows[1]['holds'],
          'hold_labels': rows[1]['hold_labels'],
        }, rows[1]);
        final SafetyState s = SafetyState.fromJson(rows[2]);
        expect(s.mode, RunMode.live);
        expect(s.holds, <String>[SafetyHoldCodes.potAccountUnconfirmed]);
        expect(s.holdLabels, hasLength(1));
        expect(s.activeFlags, isEmpty, reason: 'hold ≠ 차단 플래그');
        expect(
          SafetyState.fromJson(
            jsonDecode(jsonEncode(s.toJson())) as Map<String, dynamic>,
          ),
          s,
        );
      },
    );

    test('C-88 ④ 글자 — 무엇이 멈췄나 + 할 일 · 합쇼체 끝 · 줄표 · 코드 0 · 두 까닭(과세 · 확인 안 됨)에 다 맞는 말', () {
      final String text = SafetyState.fromJson(
        _rows(FixturePaths.safetyStatesHolds)[2],
      ).holdLabels.single;
      expect(text, contains('POT 계좌가 절세계좌로 확인되지 않아'));
      expect(text, contains('새 주문을 멈췄습니다.'));
      expect(text, endsWith('필요합니다.'));
      expect(text, isNot(matches(RegExp('[A-Z]{2,}_|SAF|—'))));
      expect(text, isNot(contains('배치')), reason: '대사 · 판정 잡은 돈다');
    });

    test('C-88 ⑤ 원천 주석 · 판 이력 — 1.56.0 · 01 §64 · 코드 · 생성 도구 · 앞 판 그대로', () {
      expect(_lib('labels/flag_ids.dart'), contains('01 §64'));
      expect(_lib('dto/safety.dart'), contains('01 §64'));
      expect(_lib('fixtures/fixture_paths.dart'), contains('01 §64'));
      final String ver = _lib('contract_version.dart');
      expect(ver, contains("'1.56.0'"));
      expect(ver, contains('01 §64'));
      expect(ver, contains('POT_ACCOUNT_UNCONFIRMED'));
      expect(ver, contains('gen_v156_pot_account_hold_fixtures.py'));
      expect(ver, contains("'1.55.0'"));
    });
  });
}
