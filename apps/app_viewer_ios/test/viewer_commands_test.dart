// 🆕 R354(01 §8 미결 400 ⓑ · 394 ⓐ) — 명령 화면 자리: 판정 «안다» 일 때만 J-4 본문 · 닫힘 = 계약 한 줄 · 첫 값 전 = 도는 표시.

import 'package:app_viewer_ios/viewer_assembly.dart';
import 'package:app_viewer_ios/viewer_commands.dart';
import 'package:app_viewer_ios/viewer_shell.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:read_model_client/read_model_client.dart';
import 'package:ui_journal/ui_journal.dart'
    show JournalBlindReview, journalBlindReviewCommandApiProvider;

import 'support/viewer_clocks.dart';
import 'support/viewer_commands.dart';
import 'support/viewer_sources.dart';

const ViewerCommandOpen _open = ViewerCommandOpen(RunMode.live);

/// J-4 자리를 뷰어 칸 전부로 세운다 — 판정은 [feed] 로 흘린다.
Future<GateFeed> _pumpJ4(WidgetTester tester, {ReadModelSource? source}) async {
  final GateFeed feed = GateFeed();
  addTearDown(feed.close);
  await tester.pumpWidget(
    ProviderScope(
      overrides: viewerAppOverrides(
        ViewerReadModels(
          source: source ?? StallSource(),
          mode: viewerScreenModeBeforeKnown,
        ),
        serverClock: anchoredClock(),
        commands: feed.commands,
      ),
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (BuildContext _) =>
                viewerRouteBodies.byPattern[AppRoutes.journalBlindReview]!(
                  <String, String>{},
                ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return feed;
}

void main() {
  group('지금 판정(viewerCommandGateNow)', () {
    test('첫 값 전 = null · 값 = 그 값', () {
      expect(
        viewerCommandGateNow(const AsyncLoading<ViewerCommandGate>()),
        isNull,
      );
      expect(
        viewerCommandGateNow(const AsyncData<ViewerCommandGate>(_open)),
        _open,
      );
    });

    test('오류 = 닫힘(schema = 서버 칸 없음 · 그 밖 = 못 읽음) · 앞 열림 값보다 먼저', () {
      final AsyncValue<ViewerCommandGate> afterOpen =
          const AsyncError<ViewerCommandGate>(
            ReadModelSourceFailure(ReadModelSourceFailureKind.network),
            StackTrace.empty,
          ).copyWithPrevious(const AsyncData<ViewerCommandGate>(_open));
      expect(afterOpen.valueOrNull, _open, reason: '앞 값이 남는 꼴 그대로');
      expect(
        viewerCommandGateNow(afterOpen),
        const ViewerCommandClosed(ViewerCommandClosedReason.runModeUnreachable),
      );
      expect(
        viewerCommandGateNow(
          const AsyncError<ViewerCommandGate>(
            ReadModelSourceFailure(ReadModelSourceFailureKind.schema),
            StackTrace.empty,
          ),
        ),
        const ViewerCommandClosed(ViewerCommandClosedReason.serverNotReady),
      );
    });

    test('열린 표지 글자 = 계약 두 조각 + 가운데 점(모드 셋 다)', () {
      for (final RunMode m in RunMode.values) {
        expect(
          viewerRunModeMarkerOf(m),
          '${RunModeText.operatorFieldLabel} · ${RunModeText.nameOf(m)}',
        );
      }
    });
  });

  group('J-4 자리(394 ⓐ)', () {
    test('등록 본문 = 판정 자리 안의 J-4', () {
      final Widget w = viewerRouteBodies
          .byPattern[AppRoutes.journalBlindReview]!(<String, String>{});
      expect(
        w,
        isA<ViewerCommandRoute>().having(
          (ViewerCommandRoute r) => r.child,
          'child',
          isA<JournalBlindReview>(),
        ),
      );
    });

    testWidgets('첫 값 전 = 도는 표시 · J-4 0(명령 0)', (WidgetTester tester) async {
      await _pumpJ4(tester);
      expect(find.byKey(const Key('v02-cmd-loading')), findsOneWidget);
      expect(find.byType(JournalBlindReview), findsNothing);
      expect(find.byKey(const Key('v02-cmd-closed')), findsNothing);
    });

    testWidgets('열림 = J-4 본문(읽기 원천 그대로 · 불러오는 중)', (WidgetTester tester) async {
      final GateFeed feed = await _pumpJ4(tester);
      feed.add(_open);
      await tester.pump();
      expect(find.byType(JournalBlindReview), findsOneWidget);
      expect(find.byKey(const Key('j4-loading')), findsOneWidget);
      expect(find.byKey(const Key('v02-cmd-loading')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('열림 + 읽기 실패 = J-4 공용 오류(명령 칸 = 주입된 창구)', (
      WidgetTester tester,
    ) async {
      final GateFeed feed = await _pumpJ4(tester, source: FailSource());
      feed.add(_open);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));
      expect(find.byKey(const Key('j4-fail')), findsOneWidget);
      final ProviderContainer c = ProviderScope.containerOf(
        tester.element(find.byType(JournalBlindReview)),
      );
      expect(c.read(journalBlindReviewCommandApiProvider), same(feed.api));
      expect((feed.api as RecordingCommandApi).calls, isEmpty);
    });

    testWidgets('닫힘 = 계약 한 줄(다섯 다) · J-4 0 · 버튼 0', (
      WidgetTester tester,
    ) async {
      final GateFeed feed = await _pumpJ4(tester);
      for (final ViewerCommandClosedReason r
          in ViewerCommandClosedReason.values) {
        feed.add(ViewerCommandClosed(r));
        await tester.pump();
        expect(find.byKey(const Key('v02-cmd-closed')), findsOneWidget);
        expect(
          tester
              .widget<Text>(find.byKey(const Key('v02-cmd-closed-headline')))
              .data,
          r.notice.headline,
          reason: r.name,
        );
        expect(find.byType(JournalBlindReview), findsNothing);
        expect(find.byType(ButtonStyleButton), findsNothing);
      }
    });

    testWidgets('열림 → 닫힘 = 본문을 치운다(채점 중이어도) → 다시 열림', (
      WidgetTester tester,
    ) async {
      final GateFeed feed = await _pumpJ4(tester);
      feed.add(_open);
      await tester.pump();
      expect(find.byType(JournalBlindReview), findsOneWidget);
      feed.add(
        const ViewerCommandClosed(ViewerCommandClosedReason.otherRunMode),
      );
      await tester.pump();
      expect(find.byType(JournalBlindReview), findsNothing);
      expect(
        find.text(ViewerCommandGateText.otherRunMode.headline),
        findsOneWidget,
      );
      feed.add(_open);
      await tester.pump();
      expect(find.byType(JournalBlindReview), findsOneWidget);
    });

    testWidgets('판정 스트림 오류 = 닫힘(앞 열림을 쓰지 않는다 · schema = 서버 칸 없음)', (
      WidgetTester tester,
    ) async {
      final GateFeed feed = await _pumpJ4(tester);
      feed.add(_open);
      await tester.pump();
      feed.addError(StateError('x'));
      await tester.pump();
      expect(find.byType(JournalBlindReview), findsNothing);
      expect(
        find.text(ViewerCommandGateText.runModeUnreachable.headline),
        findsOneWidget,
      );
      feed.addError(
        const ReadModelSourceFailure(ReadModelSourceFailureKind.schema),
      );
      await tester.pump();
      expect(
        find.text(ViewerCommandGateText.serverNotReady.headline),
        findsOneWidget,
      );
    });
  });
}
