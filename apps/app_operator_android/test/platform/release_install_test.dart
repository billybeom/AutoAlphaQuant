// R288 — 첫 실기기 설치 관문(설계 13 §8 R288): release 매니페스트 · 서명 · 앱 id · 설치 절차의 글자 대조.
//
// CI 는 Gradle 을 돌리지 않으므로 글자로 묶는다. 실제 APK 는 `tool/check_release_apk.sh` 가 본다(로컬).
// 🔴 까닭: debug 에서만 되는 것이 release 에서 죽어도 여기 말고는 잡는 곳이 없다(INTERNET 이 debug · profile 에만 있었다).

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const String _src = 'android/app/src';
const String _id = 'com.billybeom.autoalphaquant.operator';

String _read(String p) => File(p).readAsStringSync().replaceAll('\r\n', '\n');

/// XML 주석을 뺀 글자(주석 속 글자로 통과하지 않게).
String _xml(String p) => _read(p).replaceAll(RegExp(r'<!--[\s\S]*?-->'), '');

/// 줄 주석을 뺀 글자(Kotlin · 셸).
String _code(String p, String mark) =>
    _read(p)
        .split('\n')
        .where((String l) => !l.trimLeft().startsWith(mark))
        .join('\n');

List<String> _permissions(String manifest) => <String>[
  for (final RegExpMatch m in RegExp(
    r'<uses-permission\s+[^>]*?android:name="android\.permission\.([A-Z_]+)"',
  ).allMatches(manifest))
    m.group(1)!,
];

/// `name {` 블록의 몸통(중괄호 짝을 센다).
String _block(String src, String head) {
  final int at = src.indexOf(head);
  expect(at, greaterThanOrEqualTo(0), reason: '$head 블록이 없다');
  int depth = 0;
  for (int i = src.indexOf('{', at); i < src.length; i++) {
    if (src[i] == '{') depth++;
    if (src[i] == '}' && --depth == 0) return src.substring(at, i + 1);
  }
  fail('$head 블록이 닫히지 않는다');
}

void main() {
  group('🔴 release 매니페스트(main 소스 세트)', () {
    final String main = _xml('$_src/main/AndroidManifest.xml');

    test(
      '권한 목록 = 이 열 가지뿐 — INTERNET 이 빠지면 release 는 KIS · Supabase 에 닿지 못한다',
      () {
        expect(
          _permissions(main),
          unorderedEquals(<String>[
            'INTERNET',
            'FOREGROUND_SERVICE',
            'FOREGROUND_SERVICE_SPECIAL_USE',
            'POST_NOTIFICATIONS',
            'RECEIVE_BOOT_COMPLETED',
            'USE_EXACT_ALARM',
            'SCHEDULE_EXACT_ALARM',
            'WAKE_LOCK',
            'USE_BIOMETRIC',
            'REQUEST_IGNORE_BATTERY_OPTIMIZATIONS',
          ]),
        );
        expect(main, isNot(contains('tools:node="remove"')));
      },
    );

    test('debug · profile 매니페스트의 권한은 전부 main 에도 있다(debug 에서만 되는 것 0)', () {
      for (final String set in <String>['debug', 'profile']) {
        expect(
          _permissions(main),
          containsAll(_permissions(_xml('$_src/$set/AndroidManifest.xml'))),
          reason: set,
        );
      }
    });

    test('release 소스 세트가 main 을 덮지 않는다 · 평문 HTTP 0 · debuggable 글자 0', () {
      expect(Directory('$_src/release').existsSync(), isFalse);
      expect(main, isNot(contains('usesCleartextTraffic="true"')));
      expect(main, isNot(contains('networkSecurityConfig')));
      expect(main, isNot(contains('android:debuggable')));
    });

    test('앱 이름 = 빌드 종류가 정한다(폰에 둘이 있어도 구분된다)', () {
      expect(main, contains(r'android:label="${aaqLabel}"'));
    });
  });

  group('🔴 서명 · 앱 id(build.gradle.kts)', () {
    final String g = _code('android/app/build.gradle.kts', '//');
    String types() => _block(g, 'buildTypes {');

    test('release 의 debug 키 = 검증 빌드(relcheck) 갈래에서만', () {
      final String release = _block(types(), 'release {');
      final String check = _block(release, 'if (releaseCheck) {');
      final String rest = release.replaceFirst(check, '');
      expect(check, contains('signingConfigs.getByName("debug")'));
      expect(check, contains('applicationIdSuffix = ".relcheck"'));
      expect(rest, isNot(contains('"debug"')));
      expect(rest, isNot(contains('applicationIdSuffix')));
      expect(rest, contains('signingConfigs.findByName("operator")'));
    });

    test('서명할 수 없으면 release 를 만들지 않는다(조용한 debug 서명 0)', () {
      final String gate = _block(g, 'if (name == "preReleaseBuild") {');
      expect(gate, contains('signingProblem?.let {'));
      expect(gate, contains('throw GradleException('));
      final String problem = _block(g, 'val signingProblem: String? =');
      expect(problem, contains('releaseCheck -> null'));
      expect(problem, contains('!signingFile.isFile ->'));
      expect(problem, contains('blank != null ->'));
      expect(problem, contains('!signingStore.isFile ->'));
      expect(
        problem,
        contains('equals("androiddebugkey", ignoreCase = true) ->'),
      );
      expect(
        g,
        contains(
          'providers.gradleProperty("aaq.releaseCheck").orNull == "true"',
        ),
      );
    });

    test('서명 파일 = 저장소 밖(사용자 폴더) · 값은 코드에 없다 · android/ 에 키 파일 0', () {
      expect(
        g,
        contains(
          r'"${System.getProperty("user.home")}/aaq-secrets/aaq_operator_signing.properties"',
        ),
      );
      expect(
        RegExp(r'(storePassword|keyPassword)\s*=\s*"').hasMatch(g),
        isFalse,
      );
      const List<String> banned = <String>[
        '.jks',
        '.keystore',
        'key.properties',
        'signing.properties',
      ];
      final List<String> keys = Directory('android')
          .listSync(recursive: true)
          .whereType<File>()
          .map((File f) => f.path)
          .where((String p) => banned.any(p.endsWith))
          .toList();
      expect(keys, isEmpty);
    });

    test('🆕 R332 판 번호 = 커밋 수 · 못 읽으면 release 를 만들지 않는다', () {
      expect(
        g,
        contains(
          'val gitCommitCount: Int? = gitLine("rev-list", "--count", "HEAD")?.toIntOrNull()?.takeIf { it > 1 }',
        ),
      );
      expect(
        _block(g, 'defaultConfig {'),
        contains('versionCode = gitCommitCount ?: flutter.versionCode\n'),
      );
      expect(
        _block(g, 'defaultConfig {'),
        contains(
          'versionName = flutter.versionName + (gitShortSha?.let { "+\$it" } ?: "")',
        ),
      );
      final String gate = _block(g, 'if (name == "preReleaseBuild") {');
      expect(gate, contains('versionProblem?.let {'));
      expect(gate, contains('throw GradleException("AAQ_RELEASE_VERSION:'));
      expect(
        g,
        contains(
          'if (gitCommitCount == null || gitShortSha == null) "version code from git commit count unavailable" else null',
        ),
      );
    });

    test('debug · profile = 다른 앱 id — 시험 설치가 운영 앱을 지우지 못한다', () {
      expect(
        _block(types(), 'debug {'),
        contains('applicationIdSuffix = ".debug"'),
      );
      expect(
        _block(types(), 'getByName("profile") {'),
        contains('applicationIdSuffix = ".profile"'),
      );
      expect(
        _block(g, 'defaultConfig {'),
        contains('applicationId = "$_id"\n'),
      );
    });
  });

  group('🔴 기기를 건드리는 도구 · 문서', () {
    test('실측 스크립트 · Keystore · 알람 시험 = debug 앱 id 만 쓴다', () {
      final String sh = _code('tool/measure_survival.sh', '#');
      expect(sh, contains('APP=$_id\n'));
      expect(sh, contains(r'PKG="$APP.debug"'));
      expect(sh, contains(r'"$PKG/$APP.MainActivity"'));
      expect(sh, contains(r'"$PKG/$APP.ops.ProbeReceiver"'));
      for (final String f in <String>['keystore_test', 'ops_test']) {
        final String t = _read('integration_test/$f.dart');
        expect(t, contains('/data/user/0/$_id.debug/'), reason: f);
        expect(t, isNot(contains('/data/user/0/$_id/')), reason: f);
      }
    });

    test('설치 점검 스크립트 = 앱 id · 망 권한 · debuggable · debug 키 · 같은 서명', () {
      final String sh = _code('tool/check_release_apk.sh', '#');
      expect(sh, contains('ID=$_id\n'));
      expect(sh, contains(r'if [ "$got" = "$ID" ]'));
      expect(sh, contains('android.permission.INTERNET'));
      expect(sh, contains('application-debuggable'));
      expect(sh, contains('CN=Android Debug'));
      expect(sh, contains('verify --print-certs'));
      expect(sh, contains(r'if [ "$shas" = "$WANT" ]'));
      expect(sh, contains(r'if [ -n "$vc" ] && [ "$vc" -gt 1 ]; then'));
      expect(sh, contains(r'exit "$bad"'));
    });

    test('절차서 = adb install -r 만 · 앱을 지우는 명령 셋을 금지로 적는다', () {
      final String doc = _read('../../docs/SETUP.md');
      final int at = doc.indexOf('## §8.');
      expect(at, greaterThan(0));
      final String s8 = doc.substring(at);
      expect(
        s8,
        contains(
          'adb.exe" install -r build/app/outputs/flutter-apk/app-release.apk',
        ),
      );
      for (final String c in <String>[
        'flutter install',
        'flutter run',
        'flutter test integration_test',
      ]) {
        expect(s8, contains(c), reason: c);
      }
      expect(
        s8,
        contains('`INSTALL_FAILED_VERSION_DOWNGRADE` = 깔린 것보다 낮은 판입니다.'),
      );
      expect(s8, contains('운영 폰에 깔 APK 는 **main 의 커밋**에서 빌드합니다.'));
    });

    test('절차서 = 시험 설치는 debug 앱 · 서버에 남는 셋(첫 클레임 · o_07 · 실키)을 하지 않는다', () {
      final String doc = _read('../../docs/SETUP.md');
      final int at = doc.indexOf('### 8-6.');
      expect(at, greaterThan(0));
      final String s = doc.substring(at);
      expect(
        s,
        contains(
          'adb.exe" install -r build/app/outputs/flutter-apk/app-debug.apk',
        ),
      );
      expect(s, isNot(contains('app-release.apk')));
      for (final String row in <String>[
        '| **O-04 ⑤ 복구 카드 확인(첫 클레임)** |',
        '| **o_07 Supabase 연결** |',
        '| **실전 · ISA 앱키와 토큰 넣기** |',
      ]) {
        expect(s, contains(row), reason: row);
      }
      expect(s, contains('LEASE_HELD_BY_OTHER'));
    });
  });
}
