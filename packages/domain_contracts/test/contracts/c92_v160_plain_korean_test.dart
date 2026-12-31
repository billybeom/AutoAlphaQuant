// C-92 계약 v1.60 — 화면 · 알림 글자를 쉬운 말로 — 01 §68
// (🆕 계약 v1.60 · 발주자 요청 2026-12-23 · 세부 = 발주자 위임 2026-11-14 — 권고대로 · 13 §8 R399 · 01 §8 미결 420 · 453).
//
// 정의: 「사람에게 보이는 글자는 «~세요 · ~습니다»로 말하고, 두 문장을 줄표로 잇지 않는다. 글자를 고치는 판은 글자 밖을 바꾸지 않는다」.
//   ① 판 · 표본(1.60.0 이상 · 425 이상 · 신설 0) ② 표본 글자 — «~십시오» 0 · 줄표로 이은 문장 0 ③ 453 — 운영 방식 고르는 화면의 설명 셋
//   ④ 원천 주석 · 판 이력.
// 🔴 글자 밖(키 · 수 · 코드 · 링크)이 그대로인지는 tool/gen_v160_plain_korean_fixtures.py 가 기준 커밋과 견준다.

import 'dart:convert';
import 'dart:io';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';

import 'c00_support.dart';

Map<String, Object?> _env(String path) =>
    jsonDecode(readFixture(path)) as Map<String, Object?>;

String _lib(String rel) => File('${libDir.path}/src/$rel').readAsStringSync();

final RegExp _hangul = RegExp('[가-힣]');

/// 표본에 든 한글 글자 값 전부((자리, 글자)).
Iterable<(String, String)> _texts(Object? v, String where) sync* {
  if (v is Map<String, Object?>) {
    for (final MapEntry<String, Object?> e in v.entries) {
      yield* _texts(e.value, '$where.${e.key}');
    }
  } else if (v is List<Object?>) {
    for (int i = 0; i < v.length; i++) {
      yield* _texts(v[i], '$where[$i]');
    }
  } else if (v is String && _hangul.hasMatch(v)) {
    yield (where, v);
  }
}

void main() {
  group('C-92 계약 v1.60 (01 §68)', () {
    // 🔵 v1.61(01 §69) — 판 글자 · 수 고정 = 최신 창 시험(C-93 ①)만.
    test('C-92 ① 판 · 표본 — 1.60.0 이상 · 425 이상(신설 0) · 봉투 판 = 계약 판', () {
      expect(contractVersion.compareTo('1.60.0'), greaterThanOrEqualTo(0));
      expect(FixturePaths.all.length, greaterThanOrEqualTo(425));
      expect(allFixtureFilesOnDisk(), hasLength(FixturePaths.all.length));
      for (final String path in FixturePaths.all) {
        final Map<String, Object?> meta =
            _env(path)['meta']! as Map<String, Object?>;
        expect(meta['contract_version'], contractVersion, reason: path);
      }
    });

    test('C-92 ② 표본 글자 — «~십시오» 0 · 줄표로 이은 문장 0(합성 서약만 예외)', () {
      int seen = 0;
      for (final String path in FixturePaths.all) {
        for (final (String where, String text) in _texts(
          _env(path)['rows'],
          path,
        )) {
          seen++;
          expect(text, isNot(contains('십시오')), reason: where);
          if (text.startsWith('합성 서약')) continue;
          expect(text, isNot(contains(' — ')), reason: where);
        }
      }
      expect(seen, greaterThan(1000));
    });

    test('C-92 ③ 453 — 고르는 화면의 설명 셋(읽기 권한 · 비교 기준 · 투자 안내의 모의투자)', () {
      final OnboardingModeChoiceVm vm = OnboardingModeChoiceVm.fromJson(
        (_env(FixturePaths.m8OnboardingModeUnselected)['rows']!
                    as List<Object?>)
                .single!
            as Map<String, Object?>,
      );
      final OperatingModeOption advisory = vm.options.singleWhere(
        (OperatingModeOption o) => o.mode == OperatingMode.advisory,
      );
      expect(advisory.prepLine, isNot(contains('잔고 읽기')));
      // 🆕 R493 — 투자 안내로도 모의투자를 시작한다: 못 한다는 끝 문장이 없다.
      expect(vm.recordGapNotice, isNot(contains('시작할 수 없습니다')));
      // 두 수의 차이(2.75%p)는 같은 기준(백테스트 · 세금 전)의 두 수 옆에 선다.
      for (final String n in <String>['11.13%', '8.38%', '2.75%p', '세금 전']) {
        expect(vm.honestyText, contains(n));
      }
    });

    test('C-92 ④ 원천 주석 · 판 이력 — 1.60.0 · 01 §68 · 대조 도구 · 앞 판 그대로', () {
      final String ver = _lib('contract_version.dart');
      expect(ver, contains("'1.60.0'"));
      expect(ver, contains('01 §68'));
      expect(ver, contains('gen_v160_plain_korean_fixtures.py'));
      expect(ver, contains("'1.59.0'"));
    });
  });
}
