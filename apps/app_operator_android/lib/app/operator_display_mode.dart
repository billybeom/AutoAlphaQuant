// 화면 모드(기기 설정 · 라이트 · 다크) — 이 기기에만 두는 화면 설정.
//
// 🔴 원장 · 계약 · 매매 설정이 아니다 — 원장 밖 작은 파일 하나(`noBackup/settings/display_mode`)라 설정 지문 · 표 판이 그대로다.
// 🔵 앱 뿌리(`MaterialApp.themeMode`)와 설정 홈의 카드가 같은 [now] 를 듣는다.
// 🔵 첫 그림 전에 읽는다([open]) — 켤 때 다른 모드가 잠깐 비치지 않는다.
// 🔵 Android 창에도 알린다(12+) — 앱이 그려지기 전 시작 화면까지 같은 모드로 뜬다. 못 알려도 앱 화면은 맞다.
// 🔴 못 읽음 · 모르는 글자 = 기기 설정(화면 색 때문에 앱이 서지 못하는 일은 없다).

import 'dart:io' show File, Platform;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart' show ThemeMode, ValueNotifier;

import '../platform/platform.dart' show AndroidOps;

/// 화면 모드 한 벌(프로세스에 하나).
class OperatorDisplayMode {
  /// 만든다 — [path] = 저장 파일(null = 저장할 자리 없음) · [night] = Android 창에 알리기.
  OperatorDisplayMode({
    this.path,
    this._night,
    ThemeMode initial = ThemeMode.system,
  }) : _now = ValueNotifier<ThemeMode>(initial);

  /// 저장된 모드로 연다 — 🔴 던지지 않는다 · [platform] = 시험용 채널(넣으면 Android 로 본다).
  static Future<OperatorDisplayMode> open({AndroidOps? platform}) async {
    if (platform == null && !Platform.isAndroid) return OperatorDisplayMode();
    try {
      final AndroidOps ops = platform ?? AndroidOps();
      final String path = pathIn((await ops.paths()).noBackup);
      return OperatorDisplayMode(
        path: path,
        night: ops.setNightMode,
        initial: await _read(path),
      );
    } on Object {
      return OperatorDisplayMode();
    }
  }

  /// 저장 파일 자리(원장 폴더 밖).
  static String pathIn(String noBackup) => '$noBackup/settings/display_mode';

  /// 저장 파일.
  final String? path;

  final Future<void> Function(String mode)? _night;
  final ValueNotifier<ThemeMode> _now;

  // 저장은 한 줄로 — 빠르게 두 번 고르면 뒤에 고른 것이 파일에 남는다.
  Future<void> _tail = Future<void>.value();

  /// 지금 모드.
  ValueListenable<ThemeMode> get now => _now;

  /// 고른다 — 화면은 바로 바뀐다 · 끝값 = 저장했나.
  Future<bool> choose(ThemeMode mode) {
    _now.value = mode;
    final Future<bool> saved = _tail.then((_) => _write(mode));
    _tail = saved.then((_) => tellSystem());
    return saved;
  }

  /// Android 창에 지금 모드를 알린다(켤 때 한 번 · 고를 때마다) — 던지지 않는다.
  Future<void> tellSystem() async {
    try {
      await _night?.call(_now.value.name);
    } on Object {
      // 시작 화면의 색만 기기 설정을 따른다 — 앱 화면은 [now] 로 이미 맞다.
    }
  }

  Future<bool> _write(ThemeMode mode) async {
    final String? p = path;
    if (p == null) return false;
    try {
      await File(p).parent.create(recursive: true);
      final File tmp = File('$p.tmp');
      await tmp.writeAsString(mode.name, flush: true);
      await tmp.rename(p);
      return true;
    } on Object {
      return false;
    }
  }

  static Future<ThemeMode> _read(String path) async {
    final File f = File(path);
    if (!f.existsSync()) return ThemeMode.system;
    final String name = (await f.readAsString()).trim();
    return ThemeMode.values.asNameMap()[name] ?? ThemeMode.system;
  }
}
