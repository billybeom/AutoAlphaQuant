// C-90 계약 v1.58 — 연금저축 전용 실전 앱키 — 01 §66
// (🆕 계약 v1.58 · 발주자 위임 2026-11-14 — 권고대로 · 13 §8 R387 · 고친 결정 = R196 W1).
//
// 정의: 「KIS 앱키는 종합계좌(앞 8자리) 단위다 — 연금저축(22)의 앞 8자리는 일반 위탁(01)과 다를 수 있으므로 연금저축은 제 키 세트
//        `KIS_PENSION` 과 제 입력 자리 `SECRET_KIS_PENSION` 을 가진다. 위탁 카드 이름은 연금저축을 말하지 않는다」.
//   ① 판 · 표본(1.58.0 · 421 · 신설 1 · 개정 5) ② 사전(세트 5 · 자리 5 · 한 도메인 · 짝) ③ 신설 표본 = 봉인 판 + 카드 한 장
//   ④ 카드 이름 — 어느 표본에도 «두 계좌가 키 하나» 가 없다 ⑤ 원천 주석 · 판 이력.
// 🔴 이 판 = 계약 + core · broker_gateway · data_sync · 운영 앱 한 PR — DTO 칸 · 창구 · 라우트 · 동작 id · DDL · `ui_*` lib · 뷰어 0줄.

import 'dart:convert';
import 'dart:io';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';

import 'c00_support.dart';

Map<String, Object?> _env(String path) =>
    jsonDecode(readFixture(path)) as Map<String, Object?>;

Map<String, Object?> _vm(String path) =>
    (_env(path)['rows']! as List<Object?>).single! as Map<String, Object?>;

List<Map<String, Object?>> _cards(String path) =>
    (_vm(path)['cards']! as List<Object?>).cast<Map<String, Object?>>();

String _lib(String rel) => File('${libDir.path}/src/$rel').readAsStringSync();

const List<String> _s02 = <String>[
  FixturePaths.m9Credentials,
  FixturePaths.m9CredentialsAdvisory,
  FixturePaths.m9CredentialsLocked,
  FixturePaths.m9CredentialsSimPension,
  FixturePaths.m9CredentialsSimSameAccount,
  FixturePaths.m9CredentialsSimSealed,
  FixturePaths.m9CredentialsSimUnregistered,
];

void main() {
  group('C-90 계약 v1.58 (01 §66)', () {
    // 🔵 v1.59(01 §67) — 판 글자 · 수 고정 = 최신 창 시험(C-91 ①)만.
    test('C-90 ① 판 · 표본 — 1.58.0 이상 · 421 이상(신설 1 · 개정 5 · 나머지 버전 줄만) · 봉투 판 = 계약 판', () {
      expect(contractVersion.compareTo('1.58.0'), greaterThanOrEqualTo(0));
      expect(FixturePaths.all.length, greaterThanOrEqualTo(421));
      expect(allFixtureFilesOnDisk(), hasLength(FixturePaths.all.length));
      for (final String path in FixturePaths.all) {
        final Map<String, Object?> meta =
            _env(path)['meta']! as Map<String, Object?>;
        expect(meta['contract_version'], contractVersion, reason: path);
      }
    });

    test('C-90 ② 사전 — 세트 · 자리 하나씩 · 한 도메인 · 자리 = «SECRET_» + 세트', () {
      const String kind = CredentialKindCodes.kisPension;
      const String slot = SettingsSlotIds.secretKisPension;
      expect(kind, 'KIS_PENSION');
      expect(slot, 'SECRET_$kind');
      List<String> domainsOf(String v) => <String>[
        for (final MapEntry<String, Set<String>> e
            in ContractCodes.byDomain.entries)
          if (e.value.contains(v)) e.key,
      ];
      expect(domainsOf(kind), <String>['credential_kind']);
      expect(domainsOf(slot), <String>['settings_slot']);
      expect(CredentialKindCodes.values.toList(), <String>[
        CredentialKindCodes.kisLive,
        CredentialKindCodes.kisIsa,
        kind,
        CredentialKindCodes.kisPaper,
        CredentialKindCodes.kisReconcile,
      ]);
    });

    test(
      'C-90 ③ 신설 표본 — 봉인 판 + 연금저축 카드 한 장(ISA 뒤 · 미등록 = 칸 + 조회 검증 · 봉인 표시 그대로)',
      () {
        final List<Map<String, Object?>> made = _cards(
          FixturePaths.m9CredentialsSimPension,
        );
        expect(
          <Object?>[for (final Map<String, Object?> c in made) c['kind']],
          <String>['KIS_LIVE', 'KIS_ISA', 'KIS_PENSION', 'KIS_PAPER'],
        );
        expect(
          <Map<String, Object?>>[...made]..removeAt(2),
          _cards(FixturePaths.m9CredentialsSimSealed),
        );
        final CredentialCardVm c = CredentialListVm.fromJson(
          _vm(FixturePaths.m9CredentialsSimPension),
        ).cards[2];
        expect(c.alias, 'kis_pension');
        expect(c.healthCode, 'NOT_REGISTERED');
        expect(c.credentialSlotId, SettingsSlotIds.secretKisPension);
        expect(c.verifyAction?.id, SettingsActionId.credentialVerify);
        expect(c.verifyAction?.args, <String, String>{'kind': 'KIS_PENSION'});
        expect(c.sealLabel, isNotNull);
        expect(c.rotateLink, isNull);
      },
    );

    test(
      'C-90 ④ 카드 이름 — 위탁 카드는 연금저축을 말하지 않는다 · 세트마다 이름이 다르다 · 상품코드가 이름에 있다',
      () {
        int live = 0;
        for (final String path in _s02) {
          final List<Map<String, Object?>> cards = _cards(path);
          expect(
            <Object?>{
              for (final Map<String, Object?> c in cards) c['kind_label'],
            },
            hasLength(cards.length),
            reason: path,
          );
          for (final Map<String, Object?> c in cards) {
            final String label = c['kind_label']! as String;
            if (c['kind'] == CredentialKindCodes.kisPension) {
              expect(label, contains('22'), reason: path);
              expect(label, contains('개인연금'), reason: '증권사 앱에 보이는 이름');
              continue;
            }
            expect(label, isNot(contains('연금')), reason: path);
            if (c['kind'] == CredentialKindCodes.kisLive) {
              live++;
              expect(label, contains('위탁 01'), reason: path);
            }
          }
        }
        expect(live, _s02.length);
      },
    );

    test('C-90 ⑤ 원천 주석 · 판 이력 — 1.58.0 · 01 §66 · 코드 · 생성 도구 · 앞 판 그대로', () {
      expect(_lib('labels/settings_codes.dart'), contains('01 §66'));
      expect(_lib('fixtures/fixture_paths.dart'), contains('01 §66'));
      final String ver = _lib('contract_version.dart');
      expect(ver, contains("'1.58.0'"));
      expect(ver, contains('01 §66'));
      expect(ver, contains('KIS_PENSION'));
      expect(ver, contains('gen_v158_pension_key_fixtures.py'));
      expect(ver, contains("'1.57.0'"));
    });
  });
}
