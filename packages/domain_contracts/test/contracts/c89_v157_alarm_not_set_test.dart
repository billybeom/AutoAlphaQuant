// C-89 계약 v1.57 — 다음 알람이 걸리지 않았을 때의 고정 글자 — 01 §65
// (🆕 계약 v1.57 · 발주자 위임 2026-11-14 — 권고대로 · 01 §8 미결 449 ⓐⓑ · 13 §8 R369 SW12 · R380).
//
// 정의: 「다음 알람이 걸리지 않으면(① 거는 일이 실패 · ② 다음 시각을 정하지 못한 작업이 있음) 상시 알림 머리와 감시 보드가 **같은 한 문장**을
//        말하고, 보드는 까닭마다 뜻과 할 일을 덧붙인다 — 할 일이 다르므로(앱 열기 ↔ 앱 새 판) 두 까닭의 할 일은 서로 다른 글자다」.
//   ① 판 · 표본(1.57.0 · 420 · 신설 0 · 개정 0) ② 글자 고정 ③ 글자 규칙(합쇼체 · 줄표 0 · 코드 0 · 다른 깨어남 글자와 다름)
//   ④ 할 일이 까닭을 가른다 ⑤ 원천 주석 · 판 이력.
// 🔴 이 판 = 계약 글자 + trading_runtime + 운영 앱 한 PR — DTO 칸 · 코드 사전 · 창구 · 라우트 · 동작 id · DDL · `ui_*` · 뷰어 0줄.
// 🔴 사본 0(다른 꾸러미 코드에 이 글자가 없다) · 숫자 · 영문 · 경로 0 = C-78 ⑧⑨ 가 이 글자도 함께 잰다.

import 'dart:convert';
import 'dart:io';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';

import 'c00_support.dart';

Map<String, Object?> _env(String path) =>
    jsonDecode(readFixture(path)) as Map<String, Object?>;

String _lib(String rel) => File('${libDir.path}/src/$rel').readAsStringSync();

/// 이 판이 더한 글자.
const List<String> _texts = <String>[
  EngineWakeText.alarmNotSet,
  EngineWakeText.alarmNotSetMeaning,
  EngineWakeText.alarmNotSetTodo,
  EngineWakeText.alarmUnplanned,
  EngineWakeText.alarmUnplannedTodo,
];

void main() {
  group('C-89 계약 v1.57 (01 §65)', () {
    // 🔵 v1.58(01 §66) — 판 글자 · 수 고정 = 최신 창 시험(C-90 ①)만.
    test(
      'C-89 ① 판 · 표본 — 1.57.0 이상 · 420 이상(신설 0 · 개정 0 · 버전 줄만) · 봉투 판 = 계약 판',
      () {
        expect(contractVersion.compareTo('1.57.0'), greaterThanOrEqualTo(0));
        expect(FixturePaths.all.length, greaterThanOrEqualTo(420));
        expect(allFixtureFilesOnDisk(), hasLength(FixturePaths.all.length));
        for (final String path in FixturePaths.all) {
          final Map<String, Object?> meta =
              _env(path)['meta']! as Map<String, Object?>;
          expect(meta['contract_version'], contractVersion, reason: path);
        }
      },
    );

    test('C-89 ② 글자 고정 — 머리 1 · 뜻과 할 일 4', () {
      expect(_texts, <String>[
        '다음 알람을 설정하지 못했습니다',
        '이대로면 정해진 시각에 작업이 시작되지 않습니다.',
        '운영 폰에서 앱을 열면 다시 설정합니다. 그래도 이 표시가 남으면 폰을 다시 켜 주세요.',
        '다음 시각을 정하지 못한 작업',
        '앱을 새 버전으로 올려 주세요.',
      ]);
    });

    test('C-89 ③ 글자 규칙 — 겹침 0 · 줄표 0 · 머리 = 마침표 없는 한 문장 · 문장은 마침표로 끝난다', () {
      expect(_texts.toSet(), hasLength(_texts.length));
      expect(_texts, isNot(contains(EngineWakeText.stale)));
      for (final String t in _texts) {
        expect(t, isNot(contains('—')), reason: t);
      }
      // 머리 = 알림 문장의 끝에 붙는 글(앞 머리 `stale` 과 같은 꼴).
      expect(EngineWakeText.alarmNotSet, endsWith('못했습니다'));
      // 작업 이름 앞에 오는 말 = 문장이 아니다.
      expect(EngineWakeText.alarmUnplanned, isNot(endsWith('.')));
      for (final String t in <String>[
        EngineWakeText.alarmNotSetMeaning,
        EngineWakeText.alarmNotSetTodo,
        EngineWakeText.alarmUnplannedTodo,
      ]) {
        expect(t, matches(RegExp(r'(니다|세요)\.$')), reason: t);
      }
    });

    test(
      'C-89 ④ 🔴 할 일이 까닭을 가른다 — 거는 일 실패 = 앱 열기 · 폰 다시 켜기 / 시각 없음 = 앱 새 판',
      () {
        expect(EngineWakeText.alarmNotSetTodo, contains('앱을 열면'));
        expect(EngineWakeText.alarmNotSetTodo, contains('폰을 다시 켜'));
        expect(EngineWakeText.alarmNotSetTodo, isNot(contains('새 버전')));
        expect(EngineWakeText.alarmUnplannedTodo, contains('새 버전'));
        expect(EngineWakeText.alarmUnplannedTodo, isNot(contains('다시 켜')));
      },
    );

    test('C-89 ⑤ 원천 주석 · 판 이력 — 1.57.0 · 01 §65 · 생성 도구 · 앞 판 그대로', () {
      expect(_lib('ledger_open_refusal_text.dart'), contains('01 §65'));
      final String ver = _lib('contract_version.dart');
      expect(ver, contains("'1.57.0'"));
      expect(ver, contains('01 §65'));
      expect(ver, contains('gen_v157_alarm_not_set_fixtures.py'));
      expect(ver, contains("'1.56.0'"));
    });
  });
}
