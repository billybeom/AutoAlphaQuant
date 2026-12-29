// 🆕 R465(L1-01) — 새 프로세스의 첫 깨어남: 실제 처리기(`hostWakeHandler`)가 화면 상태를 회차 끝이 아니라 기동 판정 직후에 세운다.
//
// 보는 자리 = 플랫폼 채널의 `postFgs`(회차 뒤 · 깨어남이 끝나기 앞) — 원장은 실 SQLite · 채널은 흉내.

import 'dart:io';

import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/engine/operator_engine.dart'
    show EngineWakeReport;
import 'package:app_operator_android/platform/platform.dart';
import 'package:core_engine/core_engine.dart' show AnchoredTrustedClock;
import 'package:core_engine/testing.dart' show MemorySecretVault;
import 'package:domain_contracts/domain_contracts.dart' show OperatingMode;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../engine/support.dart';

const MethodChannel _ch = MethodChannel(OperatorChannelNames.ops);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDownAll(deleteTempDirs);

  late Directory root;
  late LedgerFiles files;
  late OperatorRuntime rt;
  late int pushes;
  late List<EngineWakeReport?> reports;

  /// 채널 부름마다 (이름 · 화면 상태가 서 있나 · 올리기 · 보고 수).
  late List<(String, bool, int, int)> calls;

  void install(Future<Object?> Function(MethodCall)? h) =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_ch, h);

  setUp(() {
    final FakeClock clock = FakeClock(DateTime.now().toUtc());
    root = tempLedgerDir();
    files = openFiles(root, clock);
    final AnchoredTrustedClock offline = operatorTrustedClock(
      http: MockClient((_) async => http.Response('', 500)),
      vault: MemorySecretVault(),
    );
    rt = OperatorRuntime(files: files, clock: clock, trusted: offline);
    pushes = 0;
    rt.attachReadModelPush(() async => pushes++);
    reports = <EngineWakeReport?>[];
    calls = <(String, bool, int, int)>[];
    install((MethodCall c) async {
      calls.add((c.method, rt.view.value != null, pushes, reports.length));
      return null;
    });
    writeSimMode(files.sim, clock, committed: OperatingMode.autoTrade);
  });
  tearDown(() => install(null));

  WakeHandler handler() => hostWakeHandler(
    ops: AndroidOps(),
    calendars: calendars(),
    fgs: () => FgsPresenter(AndroidOps().postFgs),
    runtime: rt,
    onReport: reports.add,
  );

  WakeEvent alarm() => WakeEvent(
    reason: WakeReason.alarm,
    firedAtUtc: DateTime.fromMillisecondsSinceEpoch(1, isUtc: true),
  );

  test('🔴 깨어남이 끝나기 앞에 화면 상태가 서 있다 · 올리기와 보고는 끝에서 한 번', () async {
    await handler()(alarm());
    await pumpEventQueue();
    // 보고 1 = 처음의 «모름»(null)뿐 — 진짜 보고는 아직이다.
    expect(
      calls.where(((String, bool, int, int) c) => c.$1 == 'postFgs'),
      <(String, bool, int, int)>[('postFgs', true, 0, 1)],
    );
    expect(pushes, 1);
    expect(reports, hasLength(2));
    expect(reports.first, isNull);
    expect(reports.last, isNotNull);
  });

  test('🔴 첫 깨어남이 판정 뒤 단계에서 실패해도 화면 상태는 선다(킬스위치를 누를 수 있다)', () async {
    // 상태 만들기(FGS 재료)가 던지는 원장 — 시각이 깨진 알림 행.
    files.sim.execute(
      "INSERT INTO alert_event VALUES ('bad', '시각 아님', 'X', 'P2', 'x', 'bad')",
    );
    await expectLater(handler()(alarm()), throwsA(anything));
    await pumpEventQueue();
    expect(rt.view.value, isNotNull);
    expect(pushes, 0);
    expect(reports, <EngineWakeReport?>[null]);
  });
}
