// R476(설계 01 §8 미결 664 ⓐ) — 긴급(P0) 알림이 몇 번 울리나를 재는 작은 앱(실제 호스트 · 실제 FGS · 실제 알람 · 실제 채널).
//
// 🔴 로컬 실측용(CI 밖 — 기기가 있어야 돈다) · 키 · 계좌 · 원장 · 바깥 망 0(상태 = 바깥에서 준 연습 글자뿐 · 잡 알람 0).
// 🔴 운영 앱의 `main()` 대신 돈다 — 앱을 debug 로 지을 때 `-t integration_test/p0_ring_probe.dart` 를 준다. 부르는 곳과 읽는 법 =
//    `tool/measure_p0_ring.sh`(울림 = Android 이벤트 로그의 `notification_alert`).
//
//   aaq://probe/say?ids=A,B&head=문구&recon=HHmm   상태를 바꾸고 깨어남 한 번(ids 없음 = 긴급 없음 · 첫째 = 뜨는 긴급)
//   aaq://probe/off                                서비스만 내린다(프로세스 · Dart 는 산다)
//
// 상태는 파일에 남는다 — 프로세스가 죽었다 떠도 다음 깨어남이 같은 상태를 말한다(운영 앱에서 원장이 하는 일).

import 'dart:convert';
import 'dart:io';

import 'package:app_operator_android/platform/platform.dart';
import 'package:core_engine/core_engine.dart'
    show Market, frozenExchangeCalendar;
import 'package:domain_contracts/domain_contracts.dart'
    show OperatingMode, RunMode, UiLevel;
import 'package:flutter/widgets.dart';
import 'package:trading_runtime/trading_runtime.dart'
    show FgsStatus, JobCalendars, JobSpec;

FgsStatus _statusOf(Map<String, Object?> s) {
  final List<String> ids = <String>[
    for (final Object? i in s['ids']! as List<Object?>) i! as String,
  ];
  final String recon = s['recon']! as String;
  return FgsStatus(
    level: ids.isEmpty ? UiLevel.ok : UiLevel.act,
    runMode: RunMode.simInternal,
    operatingMode: OperatingMode.autoTrade,
    headline: ids.isEmpty ? null : s['head']! as String,
    lastReconAtUtc: DateTime.utc(
      2026,
      12,
      30,
      int.parse(recon.substring(0, 2)),
      int.parse(recon.substring(2)),
    ).subtract(const Duration(hours: 9)),
    nextRebalanceInSessions: 3,
    p0AlertId: ids.isEmpty ? null : ids.first,
    openP0Ids: ids,
  );
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SizedBox.shrink());
  final AndroidOps ops = AndroidOps();
  final File file = File('${(await ops.paths()).files}/p0_ring_probe.json');
  late final OperatorEngineHost host;
  host = OperatorEngineHost(
    ops: ops,
    calendars: JobCalendars(
      kr: frozenExchangeCalendar(Market.kr),
      us: frozenExchangeCalendar(Market.us),
    ),
    channelNames: kOpsChannelNames,
    specs: const <JobSpec>[],
    onWake: (WakeEvent e) async {
      if (!file.existsSync()) return;
      final bool posted = await host.fgs.show(
        _statusOf(jsonDecode(file.readAsStringSync()) as Map<String, Object?>),
      );
      // ignore: avoid_print
      print('P0RING wake=${e.reason.wire} posted=$posted');
    },
    onLink: (String l) async {
      final Uri u = Uri.parse(l);
      if (u.path == '/off') return ops.stopService();
      final Map<String, String> q = u.queryParameters;
      file.writeAsStringSync(
        jsonEncode(<String, Object?>{
          'ids': <String>[
            for (final String i in (q['ids'] ?? '').split(','))
              if (i.isNotEmpty) i,
          ],
          'head': q['head'] ?? '연습 긴급',
          'recon': q['recon'] ?? '0912',
        }),
        flush: true,
      );
      await host.wakeNow();
    },
  );
  await host.start();
}
