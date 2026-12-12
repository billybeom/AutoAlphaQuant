// 🆕 미결 342 ⓒⓓ — S06 조회 기기 연결 QR 칸(설계 13 §8 R358) — 티켓 = 실 클라이언트(`SupabasePairingRpc`) + 가짜 HTTP.
//
// 🔵 잡는 것: ① QR 그림 = 티켓 한 벌(`PairingQrPayload.encode()`) 그대로(독립 인코딩과 칸마다 같다) · 🔴 실린 글자 · 논스 · 주소 · 키 =
//    글자 · 의미(semantics) 어디에도 0 · 읽어 주기 = «조회 기기 연결 QR»
//    ② 메모리 티켓 없음 · 만료(지금 ≥ 서버 만료) = 사실 한 줄 · 만료 시각에 그림을 내린다(한 번 타이머)
//    ③ 티켓이 바뀌면(새 발급 · 버림) 다시 그린다 ④ 서 있는 동안 캡처 막기(켬 → 끔).

import 'dart:convert';

import 'package:app_operator_android/app/secure_screen.dart';
import 'package:app_operator_android/safety/pairing_qr_field.dart';
import 'package:app_operator_android/safety/qr_code_view.dart';
import 'package:core_engine/core_engine.dart' show PairingTicketCardTexts;
import 'package:core_engine/testing.dart' show MemorySecretVault;
import 'package:data_sync/data_sync.dart'
    show PairingTicket, SupabaseAuth, SupabasePairingRpc;
import 'package:domain_contracts/domain_contracts.dart' show Clock;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:qr/qr.dart';

final String _ref = 'q' * 12 + '7' * 8;
final String _url = 'https://$_ref.supabase.co';
final String _pub = 'sb_${'publishable'}_${'Q' * 12}${'8' * 10}';

class _Clock implements Clock {
  @override
  DateTime nowUtc() => DateTime.utc(2026, 12, 12);
}

/// 서버가 [expIso] 만료로 답하는 발급 한 번(티켓 = 실 클라이언트가 지은 한 벌).
Future<PairingTicket> _issued(String expIso) async {
  final MemorySecretVault vault = MemorySecretVault(<String, String>{
    'supabase.project_url': _url,
    'supabase.publishable_key': _pub,
    'supabase.refresh_token': 'ref-${'R' * 12}',
  });
  final http.Client net = MockClient((http.Request r) async {
    if (r.url.path.startsWith('/auth/')) {
      return http.Response(
        jsonEncode(<String, Object?>{
          'access_token': 'acc-${'T' * 10}',
          'expires_in': 3600,
          'refresh_token': 'ref-${'R' * 12}-n',
          'user': <String, Object?>{'id': 'uid-1'},
        }),
        200,
      );
    }
    return http.Response(
      jsonEncode(<Object>[
        <String, Object?>{'code': null, 'epoch': 7, 'expires_at': expIso},
      ]),
      200,
    );
  });
  final SupabasePairingRpc rpc = SupabasePairingRpc(
    net,
    vault,
    SupabaseAuth(net, vault, clock: _Clock()),
  );
  final PairingTicket? t = (await rpc.issueTicket(
    deviceId: 'dev-op',
    epoch: 7,
    ttlMinutes: 15,
  )).ticket;
  return t!;
}

class _Rig {
  _Rig(this.at);
  DateTime at;
  final ValueNotifier<PairingTicket?> ticket = ValueNotifier<PairingTicket?>(
    null,
  );
  final List<bool> sets = <bool>[];
  late final SecureScreen screen = SecureScreen(
    (bool on) async => sets.add(on),
  );

  Widget widget() => MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        child: PairingQrField(ticket: ticket, secure: screen, now: () => at),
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
  // 서버 만료 09:15 KST = 00:15 UTC.
  final DateTime exp = DateTime.utc(2026, 12, 12, 0, 15);
  late PairingTicket a;
  late PairingTicket b;

  setUpAll(() async {
    a = await _issued('2026-12-12T00:15:00+00:00');
    b = await _issued('2026-12-12T00:30:00+00:00');
  });

  testWidgets(
    '🔴 살아 있는 티켓 = 그림이 한 벌 글자 그대로(독립 인코딩과 칸마다 같다) · 글자 · 의미에 실린 글자 · 논스 · 키 0 · 읽어 주기 = 칸 이름',
    (WidgetTester t) async {
      final SemanticsHandle s = t.ensureSemantics();
      final _Rig r = _Rig(exp.subtract(const Duration(minutes: 10)))
        ..ticket.value = a;
      await t.pumpWidget(r.widget());
      expect(find.byKey(const Key('pairing-qr-code')), findsOneWidget);
      expect(find.byKey(const Key('pairing-qr-fact')), findsNothing);
      final String payload = a.payload.encode();
      final QrImage want = QrImage(
        QrCode(
          payload: QrPayload.fromString(payload),
          errorCorrectLevel: QrErrorCorrectLevel.medium,
        ),
      );
      final QrImage got = _drawn(t);
      expect(got.moduleCount, want.moduleCount);
      for (int y = 0; y < want.moduleCount; y++) {
        for (int x = 0; x < want.moduleCount; x++) {
          expect(got.isDark(y, x), want.isDark(y, x), reason: '($y,$x)');
        }
      }
      expect(find.bySemanticsLabel(PairingTicketCardTexts.qrLabel), findsOne);
      final String nonce = a.payload.ticketNonce;
      for (final String text in _texts(t)) {
        expect(text.contains(nonce), isFalse);
        expect(text.contains(_pub), isFalse);
        expect(text.contains(_ref), isFalse);
      }
      final String tree = t
          .getSemantics(find.byKey(const Key('pairing-qr')))
          .toStringDeep();
      expect(tree.contains(nonce), isFalse);
      expect(tree.contains(_pub), isFalse);
      expect(a.toString().contains(nonce), isFalse);
      s.dispose();
    },
  );

  testWidgets('🔴 티켓 없음 = 사실 한 줄(그림 0) · 지금 ≥ 만료 = 사실 한 줄(만료 순간 그 자체도)', (
    WidgetTester t,
  ) async {
    final _Rig none = _Rig(exp.subtract(const Duration(minutes: 1)));
    await t.pumpWidget(none.widget());
    expect(find.byKey(const Key('qr-code')), findsNothing);
    expect(find.text(PairingTicketCardTexts.qrGone), findsOneWidget);
    for (final DateTime now in <DateTime>[
      exp,
      exp.add(const Duration(minutes: 3)),
    ]) {
      final _Rig late = _Rig(now)..ticket.value = a;
      await t.pumpWidget(const SizedBox.shrink());
      await t.pumpWidget(late.widget());
      expect(find.byKey(const Key('qr-code')), findsNothing, reason: '$now');
      expect(find.text(PairingTicketCardTexts.qrGone), findsOneWidget);
    }
  });

  testWidgets('🔴 만료 시각에 그림을 내린다(한 번 타이머 — 처리기가 티켓을 버리지 않아도)', (
    WidgetTester t,
  ) async {
    final _Rig r = _Rig(exp.subtract(const Duration(seconds: 30)))
      ..ticket.value = a;
    await t.pumpWidget(r.widget());
    expect(find.byKey(const Key('pairing-qr-code')), findsOneWidget);
    await t.pump(const Duration(seconds: 29));
    expect(find.byKey(const Key('pairing-qr-code')), findsOneWidget);
    r.at = exp;
    await t.pump(const Duration(seconds: 1));
    expect(find.byKey(const Key('pairing-qr-code')), findsNothing);
    expect(find.text(PairingTicketCardTexts.qrGone), findsOneWidget);
  });

  testWidgets('티켓이 바뀌면 다시 그린다(새 발급 = 새 그림 · 버림 = 사실 줄)', (
    WidgetTester t,
  ) async {
    final _Rig r = _Rig(exp.subtract(const Duration(minutes: 5)))
      ..ticket.value = a;
    await t.pumpWidget(r.widget());
    final QrImage first = _drawn(t);
    r.ticket.value = b;
    await t.pump();
    final QrImage second = _drawn(t);
    bool same = first.moduleCount == second.moduleCount;
    for (int y = 0; same && y < first.moduleCount; y++) {
      for (int x = 0; same && x < first.moduleCount; x++) {
        if (first.isDark(y, x) != second.isDark(y, x)) same = false;
      }
    }
    expect(same, isFalse, reason: '논스가 다르면 그림도 다르다');
    r.ticket.value = null;
    await t.pump();
    expect(find.byKey(const Key('qr-code')), findsNothing);
    expect(find.text(PairingTicketCardTexts.qrGone), findsOneWidget);
  });

  testWidgets('🔴 서 있는 동안 캡처 막기(켬 → 끔)', (WidgetTester t) async {
    final _Rig r = _Rig(exp.subtract(const Duration(minutes: 5)))
      ..ticket.value = a;
    await t.pumpWidget(r.widget());
    await t.pump();
    expect(r.screen.depth, 1);
    expect(r.sets, <bool>[true]);
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump();
    expect(r.screen.depth, 0);
    expect(r.sets, <bool>[true, false]);
  });
}
