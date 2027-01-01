// R503(01 §8 미결 741) — 앱의 글이 부르는 메뉴 이름은 «더보기»에 정말 있는 이름이다.
//
// 🔵 잡는 것: ① 한때 글에만 있던 이름(«키 관리» · «연결 설정» · «연결 관리»)이 화면에 나가는 글이나 계약 표본에 다시 들어옴
//    ② 글이 «더보기의 «…»»라고 부른 이름이 설정 홈의 카드 제목에 없음(메뉴 이름을 바꾸고 글을 안 바꾼 것도 여기서 떨어진다).
// 🔴 주석은 보지 않는다 — 개발자끼리 부르는 이름은 화면에 나가지 않는다.
import 'dart:convert';
import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';

final RegExp _gone = RegExp('키 관리|연결 설정|연결 관리');
final RegExp _inMore = RegExp('더보기의 «([^»]+)»');

/// 화면에 나갈 수 있는 글 — (자리, 줄) · 주석 줄과 줄 끝 주석은 뺀다.
List<(String, String)> _shownLines() {
  final List<(String, String)> out = <(String, String)>[];
  for (final String root in <String>['../../packages', '../../apps']) {
    for (final Directory p in Directory(
      root,
    ).listSync().whereType<Directory>()) {
      final Directory lib = Directory('${p.path}/lib');
      if (!lib.existsSync()) continue;
      for (final File f in lib.listSync(recursive: true).whereType<File>()) {
        if (!f.path.endsWith('.dart') ||
            f.path.endsWith('.g.dart') ||
            f.path.endsWith('.freezed.dart')) {
          continue;
        }
        final List<String> lines = f.readAsLinesSync();
        for (int i = 0; i < lines.length; i++) {
          final String code = lines[i].split(RegExp(r'(^|\s)//')).first;
          if (code.trim().isEmpty) continue;
          out.add(('${f.path}:${i + 1}', code));
        }
      }
    }
  }
  return out;
}

/// 설정 홈(더보기) 카드 제목 전부 — 모든 화면의 본문이 있는 빌드.
Set<String> _moreTitles() {
  final SettingsHomeVm vm = settingsHomeVmOf(
    SettingsHomeFacts(
      runMode: RunMode.live,
      operatingMode: OperatingMode.autoTrade,
      credentials: null,
      contribution: null,
      opsConfigReady: true,
      ruleChange: null,
      observing: false,
      hasBody: (String _) => true,
    ),
    nowUtc: DateTime.utc(2027, 1, 1),
  );
  return <String>{
    for (final SettingsGroup g in vm.groups)
      for (final SettingsCard c in g.cards) c.title,
  };
}

void main() {
  final List<(String, String)> shown = _shownLines();

  test('🔴 없는 메뉴 이름 = 화면에 나가는 글 0', () {
    expect(shown, hasLength(greaterThan(10000))); // 못 찾아 비어서 통과하는 일을 막는다.
    expect(<String>[
      for (final (String at, String line) in shown)
        if (_gone.hasMatch(line)) '$at ${line.trim()}',
    ], isEmpty);
  });

  test('🔴 없는 메뉴 이름 = 계약 표본 0', () {
    final List<File> files = Directory('../domain_contracts/fixtures')
        .listSync(recursive: true)
        .whereType<File>()
        .where((File f) => f.path.endsWith('.json'))
        .toList();
    expect(files, hasLength(greaterThan(200)));
    expect(<String>[
      for (final File f in files)
        for (final String line in const LineSplitter().convert(
          f.readAsStringSync(),
        ))
          if (_gone.hasMatch(line)) '${f.path} ${line.trim()}',
    ], isEmpty);
  });

  test('🔴 «더보기의 «…»» = 설정 홈에 있는 카드 제목', () {
    final Set<String> titles = _moreTitles();
    expect(titles, containsAll(<String>['증권사 키', '연결']));
    final Map<String, String> called = <String, String>{
      for (final (String at, String line) in shown)
        for (final RegExpMatch m in _inMore.allMatches(line)) m[1]!: at,
    };
    expect(called, isNotEmpty);
    for (final MapEntry<String, String> e in called.entries) {
      expect(titles, contains(e.key), reason: e.value);
    }
  });
}
