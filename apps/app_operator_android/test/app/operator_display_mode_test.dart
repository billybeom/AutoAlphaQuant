// 화면 모드 — 저장 · 첫 그림 전 읽기 · 앱 뿌리 · Android 창 알림(채널 = 흉내).

import 'dart:io';

import 'package:app_operator_android/app/operator_display_mode.dart';
import 'package:app_operator_android/main.dart';
import 'package:app_operator_android/platform/platform.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_shell/ui_shell.dart' show AaqTheme;

const MethodChannel _ch = MethodChannel(OperatorChannelNames.ops);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late List<String> told;
  late bool channelDown;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('aaq_display_');
    told = <String>[];
    channelDown = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_ch, (MethodCall c) async {
          if (channelDown) throw PlatformException(code: 'io');
          if (c.method == 'setNightMode') {
            told.add((c.arguments as Map<Object?, Object?>)['mode']! as String);
            return null;
          }
          return <String, String>{'files': dir.path, 'noBackup': dir.path};
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_ch, null);
    dir.deleteSync(recursive: true);
  });

  Future<OperatorDisplayMode> open() =>
      OperatorDisplayMode.open(platform: AndroidOps());
  File file() => File(OperatorDisplayMode.pathIn(dir.path));

  test('처음 = 기기 설정 · 고르면 바로 · 다시 열어도 그 모드 · Android 창에도 알린다', () async {
    final OperatorDisplayMode a = await open();
    expect(a.now.value, ThemeMode.system);

    final Future<bool> saving = a.choose(ThemeMode.dark);
    expect(a.now.value, ThemeMode.dark); // 저장을 기다리지 않는다
    expect(await saving, isTrue);
    expect((await open()).now.value, ThemeMode.dark);

    expect(await a.choose(ThemeMode.light), isTrue);
    expect((await open()).now.value, ThemeMode.light);
    expect(await a.choose(ThemeMode.system), isTrue);
    expect((await open()).now.value, ThemeMode.system);
    await pumpEventQueue();
    expect(told, <String>['dark', 'light', 'system']);
  });

  test('빠르게 여러 번 = 마지막에 고른 것이 남는다', () async {
    final OperatorDisplayMode a = await open();
    await Future.wait(<Future<bool>>[
      a.choose(ThemeMode.dark),
      a.choose(ThemeMode.light),
      a.choose(ThemeMode.dark),
      a.choose(ThemeMode.light),
    ]);
    expect(file().readAsStringSync(), 'light');
    expect(Directory('${dir.path}/settings').listSync(), hasLength(1));
  });

  test('모르는 글자 · 못 읽음 · 폴더를 못 얻음 = 기기 설정(던지지 않는다)', () async {
    file().createSync(recursive: true);
    file().writeAsStringSync('sepia');
    expect((await open()).now.value, ThemeMode.system);
    file().writeAsBytesSync(<int>[0xff, 0xfe, 0x00]);
    expect((await open()).now.value, ThemeMode.system);

    channelDown = true;
    final OperatorDisplayMode a = await open();
    expect(a.now.value, ThemeMode.system);
    expect(await a.choose(ThemeMode.dark), isFalse); // 화면은 바뀌고 저장만 못 함
    expect(a.now.value, ThemeMode.dark);
  });

  test('저장할 자리에 못 씀 = 거짓 · Android 창 알림 실패 = 저장은 참', () async {
    final OperatorDisplayMode a = await open();
    Directory('${file().path}.tmp').createSync(recursive: true);
    expect(await a.choose(ThemeMode.dark), isFalse);
    Directory('${file().path}.tmp').deleteSync();
    channelDown = true;
    expect(await a.choose(ThemeMode.dark), isTrue);
    await a.tellSystem();
  });

  testWidgets('앱 뿌리 — 고른 모드가 기기 설정을 이긴다 · «기기 설정»은 기기를 따른다', (
    WidgetTester tester,
  ) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final OperatorDisplayMode mode = OperatorDisplayMode();
    await tester.pumpWidget(AutoAlphaQuantOperatorApp(displayMode: mode));
    Color ground() =>
        Theme.of(tester.element(find.byType(Scaffold).first))
            .colorScheme
            .surface;
    final Color light = AaqTheme.light().colorScheme.surface;
    final Color dark = AaqTheme.dark().colorScheme.surface;

    expect(ground(), dark);
    await mode.choose(ThemeMode.light);
    await tester.pumpAndSettle();
    expect(ground(), light);
    await mode.choose(ThemeMode.dark);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await tester.pumpAndSettle();
    expect(ground(), dark);
    await mode.choose(ThemeMode.system);
    await tester.pumpAndSettle();
    expect(ground(), light);
  });

  test('시작 화면 색(Android 자원) = 테마의 바탕', () {
    String surfaceOf(String folder) => RegExp('#([0-9A-F]{6})')
        .firstMatch(
          File('android/app/src/main/res/$folder/colors.xml')
              .readAsStringSync(),
        )!
        .group(1)!;
    String hex(ThemeData t) => t.colorScheme.surface
        .toARGB32()
        .toRadixString(16)
        .substring(2)
        .toUpperCase();
    expect(surfaceOf('values'), hex(AaqTheme.light()));
    expect(surfaceOf('values-night'), hex(AaqTheme.dark()));
  });
}
