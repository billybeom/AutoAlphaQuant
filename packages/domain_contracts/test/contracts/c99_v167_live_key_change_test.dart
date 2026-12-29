// C-99 계약 v1.67 — 모의에서 통과한 실전 키를 확정 전에 바꾸는 길 · 사실과 다르던 안내 글 셋 — 01 §75
// (🆕 계약 v1.67 · 발주자 위임 2026-11-14 — 권고대로 · K574~ · 01 §8 미결 691 · 13 §8 R464).
//
// 정의: 「모의 중 통과한 실전 카드에도 다른 키를 넣을 자리가 하나 있다 — 누르는 것은 미등록 카드와 같은 조회 검증이고 주문 봉인은 그대로다.
//        카드는 계좌 끝 4자리만 말하고, 두 카드가 한 계좌면 그 카드들이 말한다」.
//   ① 판 · 표본(1.67.0 · 432 · 신설 1) ② 바꾸는 자리(있는 카드 · 꼴 · 같은 동작 · 봉인 그대로 · 실전 모드 · 잠김 · 모의 카드 = 없음)
//   ③ 끝 4자리(꼴 · 계좌 화면과 같은 글자 · 전체 번호 0) ④ 같은 계좌(두 카드가 서로를 말한다 · 다르면 말하지 않는다)
//   ⑤ 앞 판 JSON = 세 칸 null ⑥ 안내 글(없는 길 · 틀린 범위 · 오지 않는 메일을 말하지 않는다) ⑦ 원천 주석 · 판 이력.
// 🔴 이 판 = 계약 + core · trading_runtime · `ui_settings` · 운영 앱 한 PR — 창구 · 라우트 · 동작 id · 코드 사전 · DDL · 뷰어 0줄.

import 'dart:convert';
import 'dart:io';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';

import 'c00_support.dart';

Map<String, Object?> _env(String path) =>
    jsonDecode(readFixture(path)) as Map<String, Object?>;

Map<String, Object?> _vm(String path) =>
    (_env(path)['rows']! as List<Object?>).single! as Map<String, Object?>;

CredentialListVm _list(String path) => CredentialListVm.fromJson(_vm(path));

String _lib(String rel) => File('${libDir.path}/src/$rel').readAsStringSync();

/// 모의(SIM) 판.
const List<String> _sim = <String>[
  FixturePaths.m9CredentialsSimPension,
  FixturePaths.m9CredentialsSimSameAccount,
  FixturePaths.m9CredentialsSimSealed,
  FixturePaths.m9CredentialsSimUnregistered,
];

/// 실전 모드 · 잠김 판.
const List<String> _live = <String>[
  FixturePaths.m9Credentials,
  FixturePaths.m9CredentialsAdvisory,
  FixturePaths.m9CredentialsLocked,
];

/// 표본 전체에서 [text] 가 든 파일.
List<String> _having(String text) => <String>[
  for (final String p in FixturePaths.all)
    if (readFixture(p).contains(text)) p,
];

void main() {
  group('C-99 계약 v1.67 (01 §75)', () {
    test('C-99 ① 판 · 표본 — 1.67.0 · 432(신설 1) · 봉투 판 = 계약 판', () {
      expect(contractVersion, '1.67.0');
      expect(FixturePaths.all, hasLength(432));
      expect(allFixtureFilesOnDisk(), hasLength(432));
      expect(
        FixturePaths.all,
        contains(FixturePaths.m9CredentialsSimSameAccount),
      );
      for (final String path in FixturePaths.all) {
        final Map<String, Object?> meta =
            _env(path)['meta']! as Map<String, Object?>;
        expect(meta['contract_version'], contractVersion, reason: path);
      }
    });

    test(
      'C-99 ② 바꾸는 자리 — 모의 중 통과한 실전 카드만 · 자리 = 그 세트 · 동작 = 조회 검증 하나 · 봉인 글자 그대로',
      () {
        int made = 0;
        for (final String path in _sim) {
          for (final CredentialCardVm c in _list(path).cards) {
            final CredentialChangeVm? v = c.change;
            if (c.kind == CredentialKindCodes.kisPaper ||
                c.healthCode != 'OK') {
              expect(v, isNull, reason: '$path ${c.alias}');
              continue;
            }
            made++;
            expect(v, isNotNull, reason: '$path ${c.alias}');
            expect(v!.openLabel, isNotEmpty);
            expect(v.noticeText, isNotEmpty);
            expect(v.credentialSlotId, 'SECRET_${c.kind}');
            expect(SettingsSlotIds.values, contains(v.credentialSlotId));
            expect(v.verifyAction.id, SettingsActionId.credentialVerify);
            expect(v.verifyAction.args, <String, String>{'kind': c.kind});
            // 바로 보이는 동작 0 · 봉인 표시 그대로.
            expect((c.credentialSlotId, c.verifyAction), (null, null));
            expect(c.sealLabel, isNotNull, reason: '$path ${c.alias}');
            expect(c.rotateLink, isNull, reason: '$path ${c.alias}');
          }
        }
        expect(made, 7);
        for (final String path in _live) {
          for (final CredentialCardVm c in _list(path).cards) {
            expect(c.change, isNull, reason: '$path ${c.alias}');
          }
        }
      },
    );

    test('C-99 ③ 끝 4자리 — 꼴 하나 · 계좌 화면(S03)과 같은 글자 · 미등록 · 모의투자 카드 = 줄 없음', () {
      final Set<String> masked = <String>{
        for (final AccountRow a in AccountMappingVm.fromJson(
          _vm(FixturePaths.m9AccountMapping),
        ).accounts)
          a.maskedNumberText,
      };
      final RegExp shape = RegExp(r'^\S+ (\*{4}[0-9]{4})$');
      int shown = 0;
      for (final String path in <String>[..._sim, ..._live]) {
        for (final CredentialCardVm c in _list(path).cards) {
          final String? t = c.accountText;
          if (c.kind == CredentialKindCodes.kisPaper ||
              c.healthCode == 'NOT_REGISTERED') {
            expect(t, isNull, reason: '$path ${c.alias}');
            continue;
          }
          shown++;
          final RegExpMatch? m = shape.firstMatch(t ?? '');
          expect(m, isNotNull, reason: '$path ${c.alias} — $t');
          expect(masked, contains(m!.group(1)), reason: '$path ${c.alias}');
        }
      }
      expect(shown, 11);
    });

    test(
      'C-99 ④ 같은 계좌 — 두 카드가 서로를 말한다(WATCH) · 끝 4자리가 다르면 경고 0 · 저장 결과도 거절이 아니다',
      () {
        for (final String path in <String>[..._sim, ..._live]) {
          final List<CredentialCardVm> cards = _list(path).cards;
          for (final CredentialCardVm c in cards) {
            final List<CredentialCardVm> same = <CredentialCardVm>[
              for (final CredentialCardVm o in cards)
                if (o.kind != c.kind &&
                    c.accountText != null &&
                    o.accountText == c.accountText)
                  o,
            ];
            if (same.isEmpty) {
              expect(c.accountWarnText, isNull, reason: '$path ${c.alias}');
              continue;
            }
            expect(path, FixturePaths.m9CredentialsSimSameAccount);
            expect(c.accountWarnText, contains(same.single.kindLabel));
            expect(c.level, UiLevel.watch);
            expect(c.change, isNotNull);
          }
        }
        final ActionResult saved = ActionResult.fromJson(
          (_env(FixturePaths.m9CredentialActionResults)['rows']!
                      as List<Object?>)
                  .last!
              as Map<String, Object?>,
        );
        expect((saved.level, saved.reasonCode), (UiLevel.watch, null));
        final CredentialCardVm live = _list(
          FixturePaths.m9CredentialsSimSameAccount,
        ).cards.first;
        expect(saved.headline, endsWith(live.accountWarnText!));
      },
    );

    test('C-99 ⑤ 앞 판 JSON — 세 칸이 없으면 null', () {
      final Map<String, Object?> raw =
          <String, Object?>{
            ...((_vm(FixturePaths.m9CredentialsSimSealed)['cards']!
                        as List<Object?>)
                    .first!
                as Map<String, Object?>),
          }..removeWhere(
            (String k, _) => const <String>{
              'account_text',
              'account_warn_text',
              'change',
            }.contains(k),
          );
      final CredentialCardVm c = CredentialCardVm.fromJson(raw);
      expect((c.accountText, c.accountWarnText, c.change), (null, null, null));
    });

    test('C-99 ⑥ 안내 글 — v1 에 없는 길 · 틀린 범위 · 오지 않는 메일을 말하지 않는다', () {
      expect(_having('서버를 거쳐 막습니다'), isEmpty);
      expect(_having('새 매수만 막'), isEmpty);
      expect(_having('이때는 이메일로 받습니다'), isEmpty);
      expect(_having('조회 기기나 웹에서 킬스위치를 켤 수 없습니다'), hasLength(2));
      expect(_having('매수와 매도 주문을 모두 내지 않습니다'), hasLength(2));
      expect(_having('텔레그램과 이메일 경보가 모두 오지 않을 수 있습니다'), hasLength(4));
    });

    test('C-99 ⑦ 원천 주석 · 판 이력 — 1.67.0 · 01 §75 · 새 DTO · 생성 도구 · 앞 판 그대로', () {
      final String ver = _lib('contract_version.dart');
      expect(ver, contains("'1.67.0'"));
      expect(ver, contains('01 §75'));
      expect(ver, contains('CredentialChangeVm'));
      expect(ver, contains('gen_v167_live_key_change_fixtures.py'));
      expect(ver, contains("'1.66.0'"));
      expect(ver, contains("'1.65.0'"));
      expect(_lib('dto/settings.dart'), contains('01 §75 · K574'));
    });
  });
}
