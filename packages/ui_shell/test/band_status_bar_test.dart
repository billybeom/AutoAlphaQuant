// test/band_status_bar_test.dart - R395 clock and battery colour over the run
// mode band. Android closes only the window (the foreground service keeps the
// engine), so a new window must be told the icon colour again.
// ASCII only.

import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_shell/ui_shell.dart';

import 'shell_fakes.dart';

/// The lifecycle message Android sends. The engine forgets the last colour only
/// on this path (detached), not on a direct binding call.
Future<void> _life(WidgetTester tester, AppLifecycleState to) =>
    tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      SystemChannels.lifecycle.name,
      const StringCodec().encodeMessage(to.toString()),
      (ByteData? _) {},
    );

void main() {
  for (final (Brightness screen, Brightness icons)
      in <(Brightness, Brightness)>[
        (Brightness.light, Brightness.dark),
        (Brightness.dark, Brightness.light),
      ]) {
    testWidgets('a reopened window gets $icons icons on a $screen band', (
      WidgetTester tester,
    ) async {
      final List<Object?> sent = <Object?>[];
      final TestDefaultBinaryMessenger m =
          tester.binding.defaultBinaryMessenger;
      m.setMockMethodCallHandler(SystemChannels.platform, (MethodCall c) async {
        if (c.method == 'SystemChrome.setSystemUIOverlayStyle') {
          final Map<Object?, Object?> style =
              c.arguments as Map<Object?, Object?>;
          sent.add(style['statusBarIconBrightness']);
        }
        return null;
      });
      addTearDown(
        () => m.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      addTearDown(() => _life(tester, AppLifecycleState.resumed));
      await _life(tester, AppLifecycleState.resumed);

      await tester.pumpWidget(
        ProviderScope(
          overrides: shellOverrides(
            platform: ShellPlatform.androidOperator,
            config: flagsOf(kFlagsSimAuto),
            alerts: alertsOf(const <AlertItem>[]),
            bodies: dummyBodies(AppRoutes.all, <String>[]),
          ),
          child: MaterialApp(
            theme: ThemeData(brightness: screen),
            builder: (BuildContext context, Widget? child) =>
                ShellBandOverlay(child: child!),
            home: const SizedBox.expand(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key('s01-band')), findsOneWidget);

      await _life(tester, AppLifecycleState.detached);
      sent.clear();
      await _life(tester, AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump();
      expect(sent, <Object?>[icons.toString()]);
    });
  }
}
