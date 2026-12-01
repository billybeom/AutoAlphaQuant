// 🆕 R295(미결 283) — 본문을 등록했으면 **그 화면으로 가는 링크를 내는 곳이 코드에 있어야 한다**(설계 13 §8 R295).
//
// 🔴 왜: 화면 시험은 링크 열기를 직접 부르므로 «등록됐지만 아무도 그 링크를 내지 않는 화면»이 안 드러난다 — M5-9(SAF-405 첫 승인 요청)가
//    그랬다(본문 · 조립 · 시험이 다 있는데 폰에서 열 길이 0). 여기서는 소스를 훑는다: 등록부의 라우트마다 등록 줄 · 계약 상수 · 주석 말고
//    `AppRoutes.<이름>` 을 쓰는 줄이 하나는 있다(엔진이 링크를 짓는 곳 · 셸 탭 · 루트).
// 🔴 [_noEntry] = 지금 길이 없는 것으로 확인된 화면(미결 290) — 길이 생기면 여기서 뺀다(빼지 않으면 빨개진다).

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 길이 없는 것으로 확인된 화면(01 §8 미결 290 — 런북 목록 · 핸드북 목차 · 기기 리스크 보드).
const Set<String> _noEntry = <String>{
  'opsRunbooks',
  'handbookIndex',
  'opsDeviceRisk',
};

final RegExp _registered = RegExp(r'^\s*AppRoutes\.(\w+):', multiLine: true);
final RegExp _used = RegExp(r'AppRoutes\.(\w+)\b');

String _slash(String p) => p.replaceAll('\\', '/');

/// 훑는 소스 = 앱 lib + 패키지 lib(생성물 · 계약 상수 자리 빼고).
bool _isSource(String path) =>
    path.endsWith('.dart') &&
    (path.startsWith('lib/') || path.contains('/lib/')) &&
    !path.endsWith('.freezed.dart') &&
    !path.endsWith('.g.dart') &&
    !path.endsWith('/app_links.dart');

/// 링크를 내는 줄 = 주석이 아니고 · 등록부의 등록 줄이 아닌 줄.
bool _emits(String path, String line) =>
    !line.trimLeft().startsWith('//') &&
    !(path == 'lib/app/operator_shell.dart' && _registered.hasMatch(line));

void main() {
  test('🔴 등록된 본문마다 그 링크를 내는 곳이 있다(없는 것 = 미결 290 셋뿐)', () {
    final Set<String> bodies = _registered
        .allMatches(File('lib/app/operator_shell.dart').readAsStringSync())
        .map((RegExpMatch m) => m.group(1)!)
        .toSet();
    expect(bodies.length, greaterThan(60));
    expect(bodies, contains('m5RuleChangeGate'));

    final List<File> sources = <String>['lib', '../../packages']
        .expand(
          (String root) =>
              Directory(root)
                  .listSync(recursive: true, followLinks: false)
                  .whereType<File>(),
        )
        .where((File f) => _isSource(_slash(f.path)))
        .toList();
    expect(sources.length, greaterThan(300));

    final Set<String> emitted = sources
        .expand(
          (File f) => f.readAsLinesSync().where(
            (String line) => _emits(_slash(f.path), line),
          ),
        )
        .expand(_used.allMatches)
        .map((RegExpMatch m) => m.group(1)!)
        .toSet();
    expect(bodies.difference(emitted), _noEntry);
  });
}
