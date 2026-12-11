// 🆕 D9f2c — X1 옛 폰 넘김 QR 칸 · QR 그림 칸(설계 13 §8 R355 · 01 §8 미결 374 ⓑ ⓕ · 342 ⓓ 같은 그림).
//
// 🔵 잡는 것: ① QR 그림 = 티켓 페이로드 그대로(독립 인코딩과 칸마다 같다 · 오류 정정 M · 조용한 띠 4 · 흰 바탕 검정) · 🔴 페이로드 ·
//    논스 = 글자 · 의미(semantics) 어디에도 0 · 읽어 주기 = «넘김 QR» · 너무 긴 글자 = 그림 0(던지지 않음)
//    ② 메모리 티켓 없음 = 사실 한 줄(앱 다시 열면 사라짐) · 만료 = 만료 줄 · 만료 시각에 그림을 내린다(한 번 타이머)
//    ③ 다시 받기 = 누르는 동안 잠금(겹쳐 누름 0) · 결과 줄 = 동작 글자 · 던지면 «끝나지 않음» · 티켓이 바뀌면 새 그림
//    ④ 서 있는 동안 캡처 막기(켬 → 끔).

import 'dart:async';

import 'package:app_operator_android/app/operator_x1_plan.dart';
import 'package:app_operator_android/app/secure_screen.dart';
import 'package:app_operator_android/safety/qr_code_view.dart';
import 'package:app_operator_android/safety/x1_ticket_qr_field.dart';
import 'package:core_engine/core_engine.dart'
    show TransferTicket, X1ScreenTexts;
import 'package:domain_contracts/domain_contracts.dart' show UiLevel;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr/qr.dart';

const String _nonce = 'NONCEnonce0123456789abcdefghijklmnopqrstuvw';

TransferTicket _ticket(DateTime exp, {String nonce = _nonce}) =>
    TransferTicket.parse(
      '{"id":"xt-run-1","sha256":"${'a' * 64}","chain":"${'b' * 64}",'
      '"date":"2027-01-13","nonce":"$nonce","exp":"${exp.toIso8601String()}"}',
    );

class _Rig {
  _Rig(this.at);
  DateTime at;
  final ValueNotifier<X1HeldTicket?> held = ValueNotifier<X1HeldTicket?>(null);
  final List<bool> sets = <bool>[];
  late final SecureScreen screen = SecureScreen(
    (bool on) async => sets.add(on),
  );
  int calls = 0;
  Future<X1TicketOutcome> Function() answer = () async =>
      (level: UiLevel.ok, text: X1ScreenTexts.ticketReissued);

  Widget widget() => MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        child: X1TicketQrField(
          held: held,
          reissue: () {
            calls++;
            return answer();
          },
          secure: screen,
          now: () => at,
        ),
      ),
    ),
  );
}

QrImage _drawn(WidgetTester t) {
  final CustomPaint p = t.widget<CustomPaint>(find.byKey(const Key('qr-code')));
  return (p.painter! as QrModulesPainter).image;
}

List<String> _texts(WidgetTester t) => <String>[
  for (final Text w in t.widgetList<Text>(find.byType(Text))) w.data ?? '',
];

void main() {
  final DateTime t0 = DateTime.utc(2027, 1, 14, 1);
  final DateTime exp = t0.add(const Duration(minutes: 45));

  group('QR 그림 칸', () {
    testWidgets(
      '🔴 그림 = 글자 그대로(독립 인코딩과 칸마다 같다 · M) · 글자 · 의미에 실린 글자 0 · 읽어 주기 = 칸 이름 · 흰 바탕 검정',
      (WidgetTester t) async {
        final SemanticsHandle s = t.ensureSemantics();
        final String payload = _ticket(exp).toPayload();
        await t.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(),
            home: Scaffold(
              body: Center(
                child: QrCodeView(
                  data: payload,
                  semanticLabel: X1ScreenTexts.ticketQrLabel,
                ),
              ),
            ),
          ),
        );
        final QrImage want = QrImage(
          QrCode(
            payload: QrPayload.fromString(payload),
            errorCorrectLevel: QrErrorCorrectLevel.medium,
          ),
        );
        final QrImage got = _drawn(t);
        expect(got.moduleCount, want.moduleCount);
        expect(got.errorCorrectLevel, QrErrorCorrectLevel.medium);
        for (int r = 0; r < want.moduleCount; r++) {
          for (int c = 0; c < want.moduleCount; c++) {
            expect(got.isDark(r, c), want.isDark(r, c), reason: '$r,$c');
          }
        }
        expect(
          t.getSize(find.byKey(const Key('qr-code'))),
          const Size(240, 240),
        );
        expect(find.textContaining(_nonce), findsNothing);
        expect(
          find.bySemanticsLabel(X1ScreenTexts.ticketQrLabel),
          findsOneWidget,
        );
        expect(find.bySemanticsLabel(RegExp(_nonce)), findsNothing);
        expect(find.bySemanticsLabel(RegExp('xt-run-1')), findsNothing);
        expect(kQrQuietModules, 4);
        // 그림 — 흰 바탕 한 장(칸 전체) + 검정 칸 · 첫 검정 = (0,0) 찾기 무늬 · 조용한 띠 4칸 안쪽(어두운 테마여도 뒤집지 않는다).
        final double cell = 240 / (want.moduleCount + 2 * kQrQuietModules);
        expect(
          find.byKey(const Key('qr-code')),
          paints
            ..rect(
              rect: const Rect.fromLTWH(0, 0, 240, 240),
              color: const Color(0xFFFFFFFF),
            )
            ..rect(
              rect: Rect.fromLTWH(4 * cell, 4 * cell, cell, cell),
              color: const Color(0xFF000000),
            ),
        );
        s.dispose();
      },
    );

    testWidgets('너무 긴 글자 = 그림 0 · 키 qr-code-too-long(던지지 않음)', (
      WidgetTester t,
    ) async {
      expect(qrImageOf('x' * 5000), isNull);
      expect(qrImageOf('짧음'), isNotNull);
      await t.pumpWidget(
        MaterialApp(
          home: QrCodeView(data: 'x' * 5000, semanticLabel: 'QR'),
        ),
      );
      expect(find.byKey(const Key('qr-code-too-long')), findsOneWidget);
      expect(find.byKey(const Key('qr-code')), findsNothing);
      expect(t.takeException(), isNull);
    });

    test('그림판 다시 그림 = 다른 칸일 때만', () {
      final QrImage a = qrImageOf('a')!;
      expect(QrModulesPainter(a).shouldRepaint(QrModulesPainter(a)), isFalse);
      expect(
        QrModulesPainter(a).shouldRepaint(QrModulesPainter(qrImageOf('a')!)),
        isTrue,
      );
    });
  });

  group('넘김 QR 칸', () {
    testWidgets('🔴 메모리 티켓 있음 · 만료 전 = 그 페이로드 그림 · 사실 줄 0 · 캡처 막기 켬 → 끔', (
      WidgetTester t,
    ) async {
      final _Rig r = _Rig(t0);
      final TransferTicket tk = _ticket(exp);
      r.held.value = (runId: 'run-1', ticket: tk);
      await t.pumpWidget(r.widget());
      await t.pump();
      expect(find.byKey(const Key('x1-ticket-qr-code')), findsOneWidget);
      final QrImage want = qrImageOf(tk.toPayload())!;
      final QrImage got = _drawn(t);
      for (int i = 0; i < want.moduleCount; i++) {
        expect(got.isDark(i, i), want.isDark(i, i));
      }
      expect(t.getSize(find.byKey(const Key('qr-code'))), const Size(260, 260));
      expect(find.byKey(const Key('x1-ticket-qr-fact')), findsNothing);
      expect(find.text(X1ScreenTexts.ticketReissueButton), findsOneWidget);
      expect(_texts(t).join('|'), isNot(contains(_nonce)));
      expect(r.sets, <bool>[true]);
      await t.pumpWidget(const SizedBox());
      await t.pump();
      expect(r.sets, <bool>[true, false]);
    });

    testWidgets('🔴 메모리 티켓 없음(앱을 다시 열었다) = 사실 한 줄 + 다시 받기 · 그림 0', (
      WidgetTester t,
    ) async {
      final _Rig r = _Rig(t0);
      await t.pumpWidget(r.widget());
      expect(find.byKey(const Key('qr-code')), findsNothing);
      expect(find.text(X1ScreenTexts.ticketNotHeld), findsOneWidget);
      expect(find.byKey(const Key('x1-ticket-qr-reissue')), findsOneWidget);
    });

    testWidgets('🔴 티켓이 생기면(9단계 · 재발급) 칸이 스스로 다시 그린다 · 비우면 사실 줄', (
      WidgetTester t,
    ) async {
      final _Rig r = _Rig(t0);
      await t.pumpWidget(r.widget());
      expect(find.byKey(const Key('qr-code')), findsNothing);
      r.held.value = (runId: 'run-1', ticket: _ticket(exp));
      await t.pump();
      expect(find.byKey(const Key('qr-code')), findsOneWidget);
      expect(find.byKey(const Key('x1-ticket-qr-fact')), findsNothing);
      r.held.value = null;
      await t.pump();
      expect(find.text(X1ScreenTexts.ticketNotHeld), findsOneWidget);
      expect(r.calls, 0);
    });

    testWidgets('🔴 만료 시각에 그림을 내린다(한 번 타이머) · 이미 지남 = 만료 줄', (
      WidgetTester t,
    ) async {
      final _Rig r = _Rig(t0);
      r.held.value = (runId: 'run-1', ticket: _ticket(exp));
      await t.pumpWidget(r.widget());
      expect(find.byKey(const Key('qr-code')), findsOneWidget);
      r.at = exp.subtract(const Duration(seconds: 1));
      await t.pump(const Duration(minutes: 44, seconds: 59));
      expect(find.byKey(const Key('qr-code')), findsOneWidget);
      r.at = exp;
      await t.pump(const Duration(seconds: 1));
      expect(find.byKey(const Key('qr-code')), findsNothing);
      expect(find.text(X1ScreenTexts.ticketExpired), findsOneWidget);

      // 처음부터 지난 티켓 = 그림 0 · 타이머 0.
      final _Rig past = _Rig(exp.add(const Duration(minutes: 1)));
      past.held.value = (runId: 'run-1', ticket: _ticket(exp));
      await t.pumpWidget(past.widget());
      expect(find.byKey(const Key('qr-code')), findsNothing);
      expect(find.text(X1ScreenTexts.ticketExpired), findsOneWidget);
    });

    testWidgets('🔴 다시 받기 = 누르는 동안 잠금 · 결과 줄 · 티켓이 바뀌면 새 그림(만료를 덮는다)', (
      WidgetTester t,
    ) async {
      final _Rig r = _Rig(t0);
      r.held.value = (runId: 'run-1', ticket: _ticket(exp));
      final Completer<X1TicketOutcome> gate = Completer<X1TicketOutcome>();
      r.answer = () => gate.future;
      await t.pumpWidget(r.widget());
      final QrImage before = _drawn(t);
      await t.tap(find.byKey(const Key('x1-ticket-qr-reissue')));
      await t.pump();
      expect(
        t
            .widget<OutlinedButton>(
              find.byKey(const Key('x1-ticket-qr-reissue')),
            )
            .onPressed,
        isNull,
      );
      await t.tap(find.byKey(const Key('x1-ticket-qr-reissue')));
      await t.pump();
      expect(r.calls, 1);
      final DateTime later = exp.add(const Duration(hours: 1));
      r.held.value = (runId: 'run-1', ticket: _ticket(later, nonce: 'n' * 43));
      gate.complete((level: UiLevel.ok, text: X1ScreenTexts.ticketReissued));
      await t.pump();
      expect(find.text(X1ScreenTexts.ticketReissued), findsOneWidget);
      expect(
        t
            .widget<OutlinedButton>(
              find.byKey(const Key('x1-ticket-qr-reissue')),
            )
            .onPressed,
        isNotNull,
      );
      final QrImage after = _drawn(t);
      expect(identical(before, after), isFalse);
      final QrImage want = qrImageOf(r.held.value!.ticket.toPayload())!;
      for (int i = 0; i < want.moduleCount; i++) {
        expect(after.isDark(i, 0), want.isDark(i, 0));
      }
      // 덮은 만료 = 새 타이머(옛 만료에 내리지 않는다).
      r.at = exp.add(const Duration(minutes: 1));
      await t.pump(const Duration(minutes: 46));
      expect(find.byKey(const Key('qr-code')), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('거부 = 그 글자 · 던지면 «끝나지 않음»(성공을 지어내지 않는다)', (
      WidgetTester t,
    ) async {
      final _Rig r = _Rig(t0);
      final String refused = X1ScreenTexts.rejected('X1_RETIRE_NOT_MIGRATED');
      r.answer = () async => (level: UiLevel.blocked, text: refused);
      await t.pumpWidget(r.widget());
      await t.tap(find.byKey(const Key('x1-ticket-qr-reissue')));
      await t.pump();
      expect(find.text(refused), findsOneWidget);
      r.answer = () async => throw StateError('망');
      await t.tap(find.byKey(const Key('x1-ticket-qr-reissue')));
      await t.pump();
      expect(find.text(X1ScreenTexts.ticketReissueUnfinished), findsOneWidget);
      expect(r.calls, 2);
    });
  });
}
