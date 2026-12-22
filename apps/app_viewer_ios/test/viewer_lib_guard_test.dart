// 🆕 R347 — 이 앱 `lib/` 의 기계 경계(규칙 → 시험): 빼기로 한 화면 라이브러리 · 엔진 import 0 · 사용자 글자 리터럴 0.
//
// 🔵 tool/check_boundaries.sh [6](J-3 폼 import 0 · 🆕 R351 구현) · [7](플래너) · [8](전이 의존)과 겹쳐도 둔다 — 경계 잡은 SDK 없이
//    먼저 거르고, 이 시험은 앱 시험 안에서 한 번 더(`ui_safety` 화면 · 엔진 · 사용자 글자 리터럴은 이 시험만 · 01 §8 미결 393).

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// lib 의 Dart 파일 — (경로, 줄들).
List<(String, List<String>)> _libFiles() =>
    Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((File f) => f.path.endsWith('.dart'))
        .map((File f) => (f.path.replaceAll(r'\', '/'), f.readAsLinesSync()))
        .toList();

/// lib 의 줄마다 — (`경로:줄`, 줄).
Iterable<(String, String)> _libLines() => _libFiles().expand(
  ((String, List<String>) f) =>
      f.$2.indexed.map(((int, String) l) => ('${f.$1}:${l.$1 + 1}', l.$2)),
);

void main() {
  test('lib 파일이 있다(시험 자리 확인)', () {
    final List<String> names = <String>[
      for (final (String p, _) in _libFiles()) p.split('/').last,
    ];
    expect(
      names,
      containsAll(<String>[
        'main.dart',
        'viewer_app.dart',
        'viewer_assembly.dart',
        'viewer_clock.dart',
        'viewer_read_models.dart',
        'viewer_run_mode.dart',
        'viewer_shell.dart',
      ]),
    );
  });

  test('빼기로 한 라이브러리 · 엔진 import 0', () {
    const Map<String, String> banned = <String, String>{
      'package:ui_journal/journal_draft.dart': 'T-3 사전 저널 폼',
      'package:ui_analytics/planner.dart': 'T-4 입금 플래너',
      'package:ui_safety/': 'T-1 해제 화면(발동 = 252 뒤)',
      'package:core_engine': '엔진',
      'package:data_sync': '원장',
      'package:broker_gateway': '주문',
      'package:trading_runtime': '실행',
      'package:sqlite3': '원장',
    };
    final List<String> hits = _libLines()
        .where(((String, String) l) => l.$2.trimLeft().startsWith('import '))
        .expand(
          ((String, String) l) => banned.entries
              .where((MapEntry<String, String> b) => l.$2.contains(b.key))
              .map((MapEntry<String, String> b) => '${l.$1} ${b.value}'),
        )
        .toList();
    expect(hits, isEmpty);
  });

  test('사용자 글자 리터럴 0(금지 2항 — 글자 = 계약 · 화면 패키지)', () {
    final RegExp korean = RegExp(r'''['"][^'"]*[가-힣][^'"]*['"]''');
    final List<String> hits = _libLines()
        .where(
          ((String, String) l) =>
              !l.$2.trimLeft().startsWith('//') &&
              korean.hasMatch(l.$2.split('//').first),
        )
        .map(((String, String) l) => l.$1)
        .toList();
    expect(hits, isEmpty);
  });
}
