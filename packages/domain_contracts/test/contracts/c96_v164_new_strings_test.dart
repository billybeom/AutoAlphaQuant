// C-96 계약 v1.64 — 1.60.0 뒤에 더해진 글자를 쉬운 말로 — 01 §72
// (🆕 계약 v1.64 · 발주자 요청 2026-12-27 · 세부 = 발주자 위임 2026-11-14 — 권고대로 · K564~ · 13 §8 R445).
//
// 정의: 「1.60.0 뒤에 들어온 글자도 C-92 의 말투를 따르고, 같은 것은 한 가지 말로 부른다. 글자를 고치는 판은 글자 밖을 바꾸지 않는다」.
//   ① 판 · 표본(1.64.0 · 427 · 신설 0) ② 걷은 말이 표본에 없다 ③ 고친 글이 제자리에 있다 ④ 원천 주석 · 판 이력.
// 🔴 글자 밖(키 · 수 · 코드 · 링크)이 그대로인지는 tool/gen_v164_new_strings_fixtures.py 가 기준 커밋과 견준다.
//    말투(«~십시오» 0 · 줄표로 이은 문장 0)는 C-92 ② 가 모든 표본에서 본다.

import 'dart:convert';
import 'dart:io';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';

import 'c00_support.dart';

Map<String, Object?> _env(String path) =>
    jsonDecode(readFixture(path)) as Map<String, Object?>;

String _lib(String rel) => File('${libDir.path}/src/$rel').readAsStringSync();

void main() {
  group('C-96 계약 v1.64 (01 §72)', () {
    // 🔵 v1.65(01 §73) — 판 글자 · 수 고정 = 최신 창 시험(C-97 ①)만.
    test('C-96 ① 판 · 표본 — 1.64.0 이상 · 427 이상(신설 0) · 봉투 판 = 계약 판', () {
      expect(contractVersion.compareTo('1.64.0'), greaterThanOrEqualTo(0));
      expect(FixturePaths.all.length, greaterThanOrEqualTo(427));
      expect(allFixtureFilesOnDisk(), hasLength(FixturePaths.all.length));
      for (final String path in FixturePaths.all) {
        final Map<String, Object?> meta =
            _env(path)['meta']! as Map<String, Object?>;
        expect(meta['contract_version'], contractVersion, reason: path);
      }
    });

    test('C-96 ② 걷은 말 — 표본 어디에도 없다', () {
      for (final String path in FixturePaths.all) {
        final String raw = readFixture(path);
        for (final String old in <String>[
          '공백 동안의 체결',
          '증권사 키 넣기 · 확인',
          '접근 토큰 만료',
          '넣도록 제안',
          '주문의 결과를 확인하지 못했거나',
        ]) {
          expect(raw, isNot(contains(old)), reason: path);
        }
      }
    });

    test('C-96 ③ 고친 글 — 새 폰 복구 · 연결 · 추가 입금 · 알림 둘', () {
      for (final (String path, String text) in <(String, String)>[
        (FixturePaths.x1RecoveryKeysMissing, '위의 «증권사 키 넣고 확인하기»를 마치면 여기서'),
        (FixturePaths.x1RecoveryGapViolation, '멈춘 동안의 체결 내역이 맞지 않습니다'),
        (FixturePaths.m9Connections, '토큰 만료일 2027-02-28'),
        (FixturePaths.m7DepositPlanLimitIsa, '이번 입금액은 ISA에 넣는 것을 제안합니다.'),
        (FixturePaths.m8AlertsStaleOrdersHeld, '확인되지 않은 계좌에는 주문을 내지'),
        (FixturePaths.m8AlertsSafetyResume, '아직 낼 주문이 있으면 다음 주문 시간에'),
      ]) {
        expect(readFixture(path), contains(text), reason: path);
      }
    });

    test('C-96 ④ 원천 주석 · 판 이력 — 1.64.0 · 01 §72 · 대조 도구 · 앞 판 그대로', () {
      final String ver = _lib('contract_version.dart');
      expect(ver, contains("'1.64.0'"));
      expect(ver, contains('01 §72'));
      expect(ver, contains('gen_v164_new_strings_fixtures.py'));
      expect(ver, contains("'1.63.0'"));
    });
  });
}
