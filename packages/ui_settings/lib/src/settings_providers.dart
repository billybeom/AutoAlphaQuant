// lib/src/settings_providers.dart
//
// 주입 프로바이더 3.

import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// ── Injection providers ────────────────────────────────────────────────────────

final Provider<SettingsRepository> settingsRepositoryProvider =
    Provider<SettingsRepository>(
      (Ref ref) => throw UnimplementedError(
        'settingsRepositoryProvider must be overridden',
      ),
    );

final Provider<Clock> settingsClockProvider = Provider<Clock>(
  (Ref ref) =>
      throw UnimplementedError('settingsClockProvider must be overridden'),
);

final Provider<AppLinkOpener> settingsLinkOpenerProvider =
    Provider<AppLinkOpener>(
      (Ref ref) => throw UnimplementedError(
        'settingsLinkOpenerProvider must be overridden',
      ),
    );

// ── R6b — M9 S07 injection providers ──────────────────────────────────────────

final Provider<OpsStatusRepository> settingsOpsStatusRepositoryProvider =
    Provider<OpsStatusRepository>(
      (Ref ref) => throw UnimplementedError(
        'settingsOpsStatusRepositoryProvider must be overridden',
      ),
    );

final Provider<SettingsActions?> settingsActionsProvider =
    Provider<SettingsActions?>((Ref ref) => null);

// ── R7a — M9 S02 injection providers ──────────────────────────────────────────

typedef SettingsSlotBuilder = Widget Function(String slotId);

final Provider<SettingsSlotBuilder?> settingsSlotBuilderProvider =
    Provider<SettingsSlotBuilder?>((Ref ref) => null);

// ── 화면 모드(기기 로컬 설정) ──────────────────────────────────────────────────

/// 화면 모드 창구 — 지금 값 · 고르기 · 미리보기에 쓸 두 테마.
///
/// 🔵 저장 자리는 조립 앱이 안다(이 패키지는 저장 패키지를 모른다 · C-3).
@immutable
class SettingsDisplayMode {
  /// 만든다.
  const SettingsDisplayMode({
    required this.now,
    required this.choose,
    required this.light,
    required this.dark,
  });

  /// 지금 모드(앱 뿌리가 같은 값을 듣는다).
  final ValueListenable<ThemeMode> now;

  /// 고른다 — 화면은 바로 바뀐다 · 끝값 = 저장했나(못 하면 다음 실행에 앞 모드로 돌아간다).
  final Future<bool> Function(ThemeMode mode) choose;

  /// 밝은 테마.
  final ThemeData light;

  /// 어두운 테마.
  final ThemeData dark;
}

/// 화면 모드 — 없음(null) = 설정 홈에 칸이 서지 않는다(기기 설정을 따른다).
final Provider<SettingsDisplayMode?> settingsDisplayModeProvider =
    Provider<SettingsDisplayMode?>((Ref ref) => null);
