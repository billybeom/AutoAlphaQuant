// E11p2 · P5 · P8 · P12 — 운영 채널 어댑터 계약(Kotlin `OpsChannel` 흉내).

import 'package:app_operator_android/platform/platform.dart';
import 'package:core_engine/core_engine.dart'
    show BiometricOutcome, DeviceRiskFacts;
import 'package:core_engine/testing.dart' show MemorySecretVault;
import 'package:data_sync/data_sync.dart' show SupabaseAuth, SupabaseLeaseRpc;
import 'package:domain_contracts/domain_contracts.dart'
    show BiometricPromptText, BiometricPurpose;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../engine/support.dart';

const MethodChannel _ch = MethodChannel(OperatorChannelNames.ops);

Future<void> _fromNative(String method, Object? args) =>
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
          OperatorChannelNames.ops,
          const StandardMethodCodec().encodeMethodCall(
            MethodCall(method, args),
          ),
          (_) {},
        );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final List<MethodCall> calls = <MethodCall>[];
  Object? reply;

  void install(Future<Object?> Function(MethodCall)? h) =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_ch, h);

  setUp(() {
    calls.clear();
    reply = null;
    install((MethodCall c) async {
      calls.add(c);
      return reply;
    });
  });
  tearDown(() => install(null));

  test('arm — 꼬리표 · UTC 밀리초 · 정확 여부를 돌려받는다(없으면 false)', () async {
    reply = true;
    final bool exact = await AndroidOps().arm(<AlarmItem>[
      AlarmItem(
        tag: 'kr_order@2026-11-16',
        atUtc: DateTime.utc(2026, 11, 16, 0, 5),
      ),
    ]);
    expect(exact, isTrue);
    expect(calls.single.method, 'arm');
    expect(calls.single.arguments, <String, Object?>{
      'items': <Map<String, Object?>>[
        <String, Object?>{
          'tag': 'kr_order@2026-11-16',
          'atMs': DateTime.utc(2026, 11, 16, 0, 5).millisecondsSinceEpoch,
        },
      ],
    });
    reply = null;
    expect(await AndroidOps().arm(const <AlarmItem>[]), isFalse);
  });

  test('🔴 H-03 기기 측정(R136) — 값 그대로 · 잰 시각 = 넘긴 시각(UTC) · 모르는 칸 · 꼴 틀림 · 음수 · 빈 글자 = null', () async {
    final DateTime at = DateTime.utc(2026, 11, 16, 23, 55);
    reply = <String, Object?>{
      'storageFreeBytes': 5123456789,
      'batteryHealth': 'GOOD',
      'batteryCycleCount': 312,
      'batteryTempTenthsC': 365,
      'securityPatch': '2026-10-05',
    };
    final DeviceRiskFacts f = await AndroidOps().deviceRisk(at);
    expect(calls.single.method, 'deviceRisk');
    expect(f.measuredAtUtc, at);
    expect(f.storageFreeBytes, 5123456789);
    expect(f.batteryHealth, 'GOOD');
    expect(f.batteryCycleCount, 312);
    expect(f.batteryTempTenthsC, 365);
    expect(f.securityPatch, '2026-10-05');
    final DeviceRiskFacts bad = deviceRiskFactsFromWire(<String, Object?>{
      'storageFreeBytes': -1,
      'batteryHealth': '  ',
      'batteryCycleCount': -1,
      'batteryTempTenthsC': '365',
      'securityPatch': 20261005,
    }, at);
    expect(bad.storageFreeBytes, isNull);
    expect(bad.batteryHealth, isNull);
    expect(bad.batteryCycleCount, isNull);
    expect(bad.batteryTempTenthsC, isNull);
    expect(bad.securityPatch, isNull);
    // 영하 온도는 음수라도 값이다.
    expect(
      deviceRiskFactsFromWire(<String, Object?>{
        'batteryTempTenthsC': -5,
      }, at).batteryTempTenthsC,
      -5,
    );
    final DeviceRiskFacts none = deviceRiskFactsFromWire(null, at);
    expect(<Object?>[
      none.storageFreeBytes,
      none.batteryHealth,
      none.batteryCycleCount,
      none.batteryTempTenthsC,
      none.securityPatch,
    ], everyElement(isNull));
    expect(
      deviceRiskFactsFromWire(
        null,
        DateTime(2026, 11, 17, 8, 55),
      ).measuredAtUtc.isUtc,
      isTrue,
    );
  });

  test(
    '🔴 기기 id(R142) — UUID v4 소문자만 · 꼴이 틀리면 던진다(새 id 를 만들거나 «없음»으로 넘기지 않는다)',
    () async {
      const String id = '3f2b8c1e-9a4d-4b6f-8e2a-1c5d7f9b0a3e';
      reply = id;
      expect(await AndroidOps().deviceId(), id);
      expect(calls.single.method, 'deviceId');
      for (final Object? bad in <Object?>[
        null,
        '',
        'abc',
        ' $id',
        id.toUpperCase(),
        '3F2B8C1E-9a4d-4b6f-8e2a-1c5d7f9b0a3e', // 앞 묶음만 대문자
        '3f2b8c1e-9a4d-1b6f-8e2a-1c5d7f9b0a3e', // v1
        '3f2b8c1e-9a4d-4b6f-7e2a-1c5d7f9b0a3e', // 변형 자리 틀림
        '3f2b8c1e9a4d4b6f8e2a1c5d7f9b0a3e',
        42,
      ]) {
        expect(
          () => deviceIdFromWire(bad),
          throwsA(isA<FormatException>()),
          reason: '$bad',
        );
      }
      reply = 'not-an-id';
      await expectLater(
        AndroidOps().deviceId(),
        throwsA(isA<FormatException>()),
      );
    },
  );

  test(
    '🔴 미결 237 — 앱 설치 판 = «이름+코드@설치 시각» · 칸 없음 · 꼴 틀림 = null(판을 지어내지 않는다)',
    () async {
      reply = <String, Object?>{
        'versionName': '0.1.0',
        'versionCode': 1,
        'updatedAt': 1732400000000,
      };
      expect(await AndroidOps().appBuild(), '0.1.0+1@1732400000000');
      expect(calls.single.method, 'appBuild');
      for (final Object? bad in <Object?>[
        null,
        'x',
        <String, Object?>{},
        <String, Object?>{'versionCode': 1, 'updatedAt': 1},
        <String, Object?>{'versionName': '', 'versionCode': 1, 'updatedAt': 1},
        <String, Object?>{'versionName': 'a', 'versionCode': 0, 'updatedAt': 1},
        <String, Object?>{'versionName': 'a', 'versionCode': 1, 'updatedAt': 0},
        <String, Object?>{
          'versionName': 'a',
          'versionCode': '1',
          'updatedAt': 1,
        },
        <String, Object?>{
          'versionName': 'a',
          'versionCode': 1,
          'updatedAt': 1.5,
        },
      ]) {
        expect(appBuildFromWire(bad), isNull, reason: '$bad');
      }
      // 같은 버전 · 코드라도 다시 설치(설치 시각 다름) = 다른 판.
      expect(
        appBuildFromWire(<String, Object?>{
          'versionName': '0.1.0',
          'versionCode': 1,
          'updatedAt': 1732400000001,
        }),
        isNot('0.1.0+1@1732400000000'),
      );
    },
  );

  test('🔴 생체 확인(R159 · 🆕 미결 243 ⓑ R276 · K350) — 대화상자 글자 = 계약 BiometricPromptText(목적마다 한 벌) · 결과 세 값 · '
      '모르는 값 = 던진다(성공을 지어내지 않는다)', () async {
    for (final BiometricPurpose p in BiometricPurpose.values) {
      for (final BiometricOutcome o in BiometricOutcome.values) {
        calls.clear();
        reply = o.wire;
        expect(await AndroidOps().biometricSign(p), o);
        expect(calls.single.method, 'biometricSign');
        expect(calls.single.arguments, <String, String>{
          'title': BiometricPromptText.of(p).title,
          'subtitle': BiometricPromptText.of(p).subtitle,
          'cancel': '취소',
        }, reason: p.wire);
      }
    }
    // 서약 글자 = 서약 목적에만 · 실주문을 켜는 동작 = «실제 주문»(리뷰 3차 A-3).
    Future<Map<Object?, Object?>> argsOf(BiometricPurpose p) async {
      calls.clear();
      reply = 'OK';
      await AndroidOps().biometricSign(p);
      return calls.single.arguments as Map<Object?, Object?>;
    }

    expect((await argsOf(BiometricPurpose.pledgeSign))['title'], '서약에 생체로 서명');
    final Map<Object?, Object?> live = await argsOf(
      BiometricPurpose.livePromotion,
    );
    expect(live['title'], '실제 주문 켜기');
    expect('${live['title']}${live['subtitle']}', isNot(contains('서약')));
    for (final Object? bad in <Object?>[null, 'ok', 'FAILED', 1]) {
      reply = bad;
      await expectLater(
        AndroidOps().biometricSign(BiometricPurpose.pledgeSign),
        throwsA(isA<FormatException>()),
        reason: '$bad',
      );
    }
  });

  test('🆕 D9f2c(R355) — stopService = 인자 0 · 그 이름 하나', () async {
    await AndroidOps().stopService();
    expect(calls.single.method, 'stopService');
    expect(calls.single.arguments, isNull);
  });

  test('🆕 D9f2c(R355) — X1 옛 폰 플랫폼 몫: 기기 id 없음 = null · 8단계 = 알람 비우기(빈 목록) 다음 서비스 내리기 · '
      '🔴 은퇴 = 서버 부름 0(만들 때)', () async {
    final List<http.Request> sent = <http.Request>[];
    final http.Client net = MockClient((http.Request r) async {
      sent.add(r);
      return http.Response('', 599);
    });
    final MemorySecretVault vault = MemorySecretVault(<String, String>{});
    final SupabaseLeaseRpc rpc = SupabaseLeaseRpc(
      net,
      vault,
      SupabaseAuth(net, vault, clock: FakeClock(kst(2027, 1, 14, 10, 0))),
    );
    expect(
      operatorX1PlanPlatform(rpc: rpc, ops: AndroidOps(), deviceId: null),
      isNull,
    );
    final p = operatorX1PlanPlatform(
      rpc: rpc,
      ops: AndroidOps(),
      deviceId: 'dev-a',
    )!;
    expect(calls, isEmpty);
    await p.stopService();
    expect(calls.map((MethodCall c) => c.method), <String>[
      'arm',
      'stopService',
    ]);
    expect(calls.first.arguments, <String, Object?>{
      'items': <Map<String, Object?>>[],
    });
    expect(sent, isEmpty);
  });

  test('🆕 D9f2b2b(R349) — 넘김 QR 읽기 = 인자 0 · 상태 세 값 · 읽음만 글자 · 🔴 모르는 꼴 = 던진다(읽은 것을 지어내지 않는다) · '
      'toString · 오류 글자에 읽은 글자 0', () async {
    reply = <String, Object?>{'status': 'OK', 'text': 'xt-NONCE-1'};
    final QrScanResult ok = await AndroidOps().scanQr();
    expect(calls.single.method, 'scanQr');
    expect(calls.single.arguments, isNull);
    expect(ok.status, QrScanStatus.ok);
    expect(ok.text, 'xt-NONCE-1');
    expect('$ok', isNot(contains('NONCE')));
    reply = <String, Object?>{'status': 'OK', 'text': ''};
    expect((await AndroidOps().scanQr()).text, '');
    for (final QrScanStatus s in <QrScanStatus>[
      QrScanStatus.canceled,
      QrScanStatus.unavailable,
    ]) {
      reply = <String, Object?>{'status': s.wire, 'text': 'xt-NONCE-2'};
      final QrScanResult r = await AndroidOps().scanQr();
      expect(r.status, s);
      expect(r.text, isNull, reason: '읽음이 아니면 글자를 버린다');
    }
    for (final Object? bad in <Object?>[
      null,
      'OK',
      <String, Object?>{'status': 'ok', 'text': 'xt-NONCE-3'},
      <String, Object?>{'status': 'OK'},
      <String, Object?>{'status': 'OK', 'text': 7},
      <String, Object?>{'status': 'FAILED'},
    ]) {
      reply = bad;
      await expectLater(
        AndroidOps().scanQr(),
        throwsA(
          isA<FormatException>().having(
            (FormatException e) => e.message,
            'message',
            isNot(contains('NONCE')),
          ),
        ),
        reason: '$bad',
      );
    }
  });

  test('🔴 자가진단 — 모르는 칸 · 꼴 틀림은 «좋음»으로 지어내지 않는다(false · 0)', () async {
    reply = <String, Object?>{
      'notificationsEnabled': true,
      'exactAlarm': 'yes',
      'batteryExempt': null,
      'fgsRunning': true,
      'fgsStartDenied': 3,
    };
    final SurvivalFacts f = await AndroidOps().diagnose();
    expect(f.notificationsEnabled, isTrue);
    expect(f.exactAlarm, isFalse);
    expect(f.batteryExempt, isFalse);
    expect(f.p0BypassDnd, isFalse);
    expect(f.fgsRunning, isTrue);
    expect(f.fgsStartDenied, 3);
    reply = 'garbage';
    final SurvivalFacts g = await AndroidOps().diagnose();
    expect(<bool>[
      g.notificationsEnabled,
      g.exactAlarm,
      g.batteryExempt,
      g.p0BypassDnd,
      g.fgsRunning,
    ], everyElement(isFalse));
  });

  test('listen — 받기를 먼저 걸고 그다음 ready(모아 둔 깨어남을 놓치지 않게)', () async {
    final List<WakeEvent> wakes = <WakeEvent>[];
    final List<String> links = <String>[];
    install((MethodCall c) async {
      calls.add(c);
      if (c.method == 'ready') {
        // Kotlin 이 ready 를 받자마자 모아 둔 것을 보낸다.
        await _fromNative('onWake', <String, Object?>{
          'reason': 'boot',
          'tag': null,
          'scheduledAtMs': null,
          'firedAtMs': 1000,
        });
        await _fromNative('onLink', 'aaq://alerts/detail/a1');
      }
      return null;
    });
    await AndroidOps().listen(onWake: wakes.add, onLink: links.add);
    expect(calls.single.method, 'ready');
    expect(wakes.single.reason, WakeReason.boot);
    expect(wakes.single.delay, isNull);
    expect(links, <String>['aaq://alerts/detail/a1']);
  });

  test('깨어남 와이어 — 지연 · 모르는 까닭 · 꼴 틀림은 버린다', () {
    final WakeEvent e = WakeEvent.fromWire(<String, Object?>{
      'reason': 'alarm',
      'tag': 'kr_order@2026-11-16',
      'scheduledAtMs': 1000,
      'firedAtMs': 61000,
    })!;
    expect(e.delay, const Duration(minutes: 1));
    expect(
      WakeEvent.fromWire(<String, Object?>{'reason': 'zzz', 'firedAtMs': 1})!
          .reason,
      WakeReason.unknown,
    );
    expect(WakeEvent.fromWire(<String, Object?>{'reason': 'alarm'}), isNull);
    expect(WakeEvent.fromWire('x'), isNull);
  });

  test('ensureChannels — 채널 이름 표 그대로 · id 는 FgsChannel 글자', () async {
    await AndroidOps().ensureChannels(kOpsChannelNames);
    expect(calls.single.arguments, <String, Object?>{
      'names': kOpsChannelNames,
      'lockedBoot': kLockedBootNotice,
    });
    expect(
      kOpsChannelNames.keys,
      unorderedEquals(<String>['ops_status', 'ops_p0']),
    );
  });

  test('paths — 엔진 원장 = noBackup/engine · 🔴 꼴이 아니면 지어내지 않고 던진다', () async {
    reply = <String, Object?>{'files': '/d/files', 'noBackup': '/d/no_backup'};
    final OperatorPaths p = await AndroidOps().paths();
    expect(calls.single.method, 'paths');
    expect(p.files, '/d/files');
    expect(p.engineDir, '/d/no_backup/engine');
    for (final Object? bad in <Object?>[
      null,
      'x',
      <String, Object?>{'files': '/d/files'},
      <String, Object?>{'files': '', 'noBackup': '/n'},
      <String, Object?>{'files': 1, 'noBackup': '/n'},
    ]) {
      reply = bad;
      await expectLater(
        AndroidOps().paths(),
        throwsA(isA<StateError>()),
        reason: '$bad',
      );
    }
  });
}
