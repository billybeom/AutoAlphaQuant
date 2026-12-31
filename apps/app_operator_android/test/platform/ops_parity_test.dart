// E11p2 · P6 · P7 · P10 · P11 — Dart ↔ Kotlin · 매니페스트 글자 대조(CI 는 Gradle 을 돌리지 않는다).

import 'dart:io';

import 'package:app_operator_android/platform/platform.dart';
import 'package:core_engine/core_engine.dart' show BiometricOutcome;
import 'package:flutter_test/flutter_test.dart';
import 'package:trading_runtime/trading_runtime.dart'
    show FgsChannel, JobSpec, kJobTable;

const String _kt =
    'android/app/src/main/kotlin/com/billybeom/autoalphaquant/operator';

String _read(String p) => File(p).readAsStringSync().replaceAll(_crlf, '\n');

final RegExp _crlf = RegExp(r'\r\n');

/// Kotlin 코드만 — 주석 줄을 빼고 줄 앞뒤 빈칸을 없앤다(주석에 적힌 글자로 통과하지 않게).
String _code(String src) => src
    .split('\n')
    .map((String l) => l.trim())
    .where(
      (String l) =>
          l.isNotEmpty &&
          !l.startsWith('//') &&
          !l.startsWith('*') &&
          !l.startsWith('/*'),
    )
    .join('\n');

/// [from] 부터 그 뒤 첫 [to] 앞까지.
String _between(String src, String from, String to) {
  final int at = src.indexOf(from);
  expect(at, greaterThanOrEqualTo(0), reason: from);
  final int end = src.indexOf(to, at + from.length);
  expect(end, greaterThan(at), reason: '$from … $to');
  return src.substring(at, end);
}

String _ktConst(String src, String name) {
  final RegExpMatch? m = RegExp('const val $name = "([^"]*)"').firstMatch(src);
  expect(m, isNotNull, reason: 'Kotlin 상수 $name');
  return m!.group(1)!;
}

void main() {
  test('운영 채널 이름 · FGS 채널 id 가 Kotlin 과 같다', () {
    expect(
      _ktConst(_read('$_kt/ops/OpsChannel.kt'), 'OPS'),
      OperatorChannelNames.ops,
    );
    final String n = _read('$_kt/ops/OpsNotifications.kt');
    expect(_ktConst(n, 'STATUS'), FgsChannel.opsStatus.id);
    expect(_ktConst(n, 'P0'), FgsChannel.opsP0.id);
    expect(
      kOpsChannelNames.keys,
      unorderedEquals(FgsChannel.values.map((FgsChannel c) => c.id)),
    );
  });

  test('깨어남 까닭 글자가 Kotlin 과 같다', () {
    final String r = _read('$_kt/ops/Receivers.kt');
    final Map<String, WakeReason> want = <String, WakeReason>{
      'ALARM': WakeReason.alarm,
      'BOOT': WakeReason.boot,
      'PACKAGE_REPLACED': WakeReason.packageReplaced,
      'TIME_SET': WakeReason.timeSet,
      'TIMEZONE': WakeReason.timezone,
      'START': WakeReason.start,
      'REVIVED': WakeReason.revived,
    };
    // 🔵 나머지 둘은 Kotlin 이 보내지 않는다(app = 화면 뒤 깨어남 · unknown = 모르는 글자).
    expect(
      want.values,
      unorderedEquals(
        WakeReason.values.where(
          (WakeReason r) => r != WakeReason.app && r != WakeReason.unknown,
        ),
      ),
    );
    for (final MapEntry<String, WakeReason> e in want.entries) {
      expect(_ktConst(r, e.key), e.value.wire, reason: e.key);
    }
  });

  test('Kotlin 이 받는 메서드 이름 = Dart 가 부르는 이름', () {
    final String c = _read('$_kt/ops/OpsChannel.kt');
    for (final String m in <String>[
      'ensureChannels',
      'postFgs',
      'startService',
      'arm',
      'diagnose',
      'ready',
      'idle',
      'paths',
      'takeLaunchLink',
      'deviceRisk',
      'deviceId',
      'appBuild',
      'biometricSign',
      'clearFgs',
      'lastFgs',
      'scanQr',
      'stopService',
    ]) {
      expect(c, contains('"$m" ->'), reason: m);
    }
    for (final String m in <String>['onWake', 'onLink']) {
      expect(c, contains('invokeMethod("$m"'), reason: m);
    }
  });

  test('🔴 미결 275(R299) — clearFgs = 기억한 알림 다섯 칸(🆕 R476 울리는 까닭까지)을 다 지운다(채널 이름은 남긴다) · 지운 것이 있을 때만 앱 이름으로', () {
    final String n = _read('$_kt/ops/OpsNotifications.kt');
    final RegExp put = RegExp(r'putString(?:Set)?\("(fgs_\w+)"');
    final RegExp gone = RegExp(r'\.remove\("(\w+)"\)');
    final Set<String> remembered = <String>{
      for (final RegExpMatch m in put.allMatches(n)) m.group(1)!,
    };
    expect(remembered, hasLength(5));
    expect(<String>{
      for (final RegExpMatch m in gone.allMatches(n)) m.group(1)!,
    }, remembered);
    final int at = n.indexOf('fun forget(');
    final String forget = n.substring(at, n.indexOf('\n    }', at));
    expect(forget, contains('if (last(ctx) == null) return false'));
    expect(forget, contains('.apply()'));
    // 🔴 통째로 비우지 않는다 — 같은 칸에 채널 이름 · 시작 거부 횟수 · 알람 수가 산다.
    expect(forget, isNot(contains('.clear()')));
    final String c = _read('$_kt/ops/OpsChannel.kt');
    expect(
      c,
      contains('if (OpsNotifications.forget(ctx) && EngineService.running) {'),
    );
    expect(
      c,
      contains(
        '.notify(OpsNotifications.FGS_ID, OpsNotifications.build(ctx, null))',
      ),
    );
  });

  test('🔴 미결 294 ⓐ(R369) — lastFgs 응답 키 = Dart 가 읽는 키(기억한 네 칸 그대로)', () {
    final String c = _read('$_kt/ops/OpsChannel.kt');
    final int at = c.indexOf('"lastFgs" ->');
    final String body = c.substring(at, c.indexOf('"startService" ->', at));
    expect(body, contains('OpsNotifications.last(ctx)?.let'));
    for (final String k in <String>['channel', 'text', 'level', 'link']) {
      expect(body, contains('"$k" to it.$k'), reason: k);
    }
  });

  test('🔴 미결 294 ⓑ(R369) — 되살림(START_STICKY · 빈 인텐트) = 앞에 세운 뒤 실측 기록 → 깨어남(CPU 붙잡기) · 깨어남 인텐트 갈래와 '
      '겹치지 않는다', () {
    final String s = _read('$_kt/ops/EngineService.kt');
    final int at = s.indexOf('override fun onStartCommand(');
    final String body = s.substring(at, s.indexOf('return START_STICKY', at));
    final int fg = body.indexOf('goForeground()');
    final int none = body.indexOf('if (intent == null) {');
    final int act = body.indexOf('} else if (intent.action == ACTION_WAKE) {');
    expect(fg, greaterThan(0));
    expect(none, greaterThan(fg));
    expect(act, greaterThan(none));
    final String revived = body.substring(none, act);
    expect(revived, contains('Wake(Wake.REVIVED, null, null, '));
    final int log = revived.indexOf('WakeLog.append(this, w)');
    expect(log, greaterThan(0));
    expect(
      revived.indexOf('OpsChannel.deliverWake(this, w)'),
      greaterThan(log),
    );
    final String c = _read('$_kt/ops/OpsChannel.kt');
    final int d = c.indexOf('fun deliverWake(');
    expect(
      c.substring(d, c.indexOf('\n    }', d)),
      contains('WakeHold.begin(ctx)'),
    );
  });

  group('🔴 R438(리뷰 4차 F3) CPU 붙잡기 — 건네받은 깨어남이 모두 끝날 때 놓는다', () {
    final String h = _code(_read('$_kt/ops/WakeHold.kt'));
    final String c = _code(_read('$_kt/ops/OpsChannel.kt'));
    final String s = _code(_read('$_kt/ops/EngineService.kt'));

    test(
      '셈 — 받을 때 하나 더하고 붙잡는다 · 끝날 때 하나 빼고 남으면 새로 붙잡고 없으면 놓는다 · 0 아래로 내려가지 않는다',
      () {
        expect(
          _between(h, 'fun begin(', '\n}'),
          'fun begin(ctx: Context) {\nopen++\nhold(ctx)',
        );
        expect(
          _between(h, 'fun end(', '\n}'),
          'fun end(ctx: Context) {\n'
          'if (open > 0) open--\n'
          'if (open > 0) hold(ctx) else drop(work)',
        );
        expect(
          _between(h, 'fun restart(', '\n}'),
          'fun restart(waiting: Int) {\nopen = waiting',
        );
      },
    );

    test(
      '끝 — 붙잡는 자리는 모두 같은 10분 끝을 준다(끝 없는 붙잡기 0) · 부를 때마다 새로 선다(겹쳐 세지 않는 잠금)',
      () {
        expect(h, contains('private const val LIMIT_MS = 10 * 60 * 1000L'));
        expect(
          RegExp(r'\.acquire\(([^)]*)\)')
              .allMatches(h)
              .map((RegExpMatch m) => m.group(1)),
          <String>['LIMIT_MS', 'LIMIT_MS'],
        );
        expect(h, contains('.also { it.setReferenceCounted(false) }'));
        expect(h, contains('PowerManager.PARTIAL_WAKE_LOCK'));
        // 잠금은 여기 한 곳에서만 만든다.
        expect(
          Directory('$_kt/ops')
              .listSync()
              .whereType<File>()
              .where((File f) => _code(_read(f.path)).contains('newWakeLock'))
              .map((File f) => f.uri.pathSegments.last),
          <String>['WakeHold.kt'],
        );
      },
    );

    test('배선 — 건네기 앞에 하나 · idle 하나에 하나 · 엔진이 새로 붙으면 아직 안 건넨 것만 센다', () {
      final String deliver = _between(c, 'fun deliverWake(', '\n}');
      expect(
        deliver.indexOf('WakeHold.begin(ctx)'),
        inInclusiveRange(0, deliver.indexOf('invokeMethod("onWake"')),
      );
      expect(
        _between(c, '"idle" ->', '\n}'),
        '"idle" -> {\nWakeHold.end(ctx)\nEngineService.settle()\n'
        'r.success(null)',
      );
      expect(
        _between(c, 'fun register(', '\nfun '),
        contains('WakeHold.restart(pendingWakes.size)'),
      );
      expect(c, contains('"wakeHeld" to WakeHold.held,'));
      for (final String once in <String>[
        'WakeHold.begin(',
        'WakeHold.end(',
        'WakeHold.restart(',
      ]) {
        expect(once.allMatches(c), hasLength(1), reason: once);
        expect(s, isNot(contains(once)), reason: once);
      }
    });

    test('서비스가 받기까지의 틈 — 시작 앞에서 붙잡고 · 받은 깨어남을 건넨 뒤(또는 시작이 막히면) 놓는다', () {
      final String wake = _between(s, 'internal fun wake(', 'internal fun d');
      final int hold = wake.indexOf('WakeHold.starting(ctx)');
      expect(hold, greaterThan(0));
      expect(hold, lessThan(wake.indexOf('ctx.startForegroundService(i)')));
      expect(
        wake.indexOf('WakeHold.started()'),
        greaterThan(wake.indexOf('catch (e: IllegalStateException)')),
      );
      final String got = _between(s, 'fun onStartCommand(', 'return START_');
      expect(got.trimRight(), endsWith('WakeHold.started()'));
      expect(
        got.indexOf('WakeHold.started()'),
        greaterThan(got.lastIndexOf('OpsChannel.deliverWake(')),
      );
    });
  });

  group('🔴 R476(미결 664 ⓐ) 긴급은 새로 생겼거나 내용이 바뀌었을 때만 울린다 — 울림 수는 기기에서(`tool/measure_p0_ring.sh`)', () {
    final String n = _code(_read('$_kt/ops/OpsNotifications.kt'));
    final String c = _code(_read('$_kt/ops/OpsChannel.kt'));
    final String s = _code(_read('$_kt/ops/EngineService.kt'));

    test(
      '조용한 것 = 상시 채널 · 떠 있는 알림이 울릴 까닭을 모두 담은 긴급 — 까닭을 모르거나 떠 있는 것을 못 읽으면 울린다',
      () {
        expect('setOnlyAlertOnce('.allMatches(n), hasLength(1));
        expect(
          n,
          contains(
            '.setOnlyAlertOnce(channel == STATUS || '
            'alreadyUp(ctx, rings))',
          ),
        );
        final String up = _between(n, 'private fun alreadyUp(', '\nfun build(');
        expect(up, contains('if (rings.isEmpty()) return false'));
        expect(
          up,
          contains('.activeNotifications.firstOrNull { it.id == FGS_ID }'),
        );
        expect(up, contains('catch (_: RuntimeException) {\nnull'));
        expect(
          up,
          contains(
            'getStringArray(X_RINGS)?.toSet()?.containsAll(rings) == true',
          ),
        );
        expect(n, contains('putStringArray(X_RINGS, rings.toTypedArray())'));
      },
    );

    test('🔴 R476b(미결 711) 확인하지 않은 긴급은 하루 한 번 다시 울린다 — 날은 그날 가장 이른 알람 시각(KST)에 넘어간다(밤 깨어남은 앞날)', () {
      int ms(String name) {
        final RegExpMatch? m = RegExp('const val $name = ([0-9_]+)L')
            .firstMatch(n);
        expect(m, isNotNull, reason: 'Kotlin 상수 $name');
        return int.parse(m!.group(1)!.replaceAll('_', ''));
      }

      final int dayMs = ms('DAY_MS');
      final int shift = ms('RING_DAY_SHIFT_MS');
      int day(DateTime utc) => (utc.millisecondsSinceEpoch + shift) ~/ dayMs;
      final Duration first = kJobTable
          .map((JobSpec j) => j.kstTime)
          .reduce((Duration a, Duration b) => a < b ? a : b);
      final DateTime turn = DateTime.utc(
        2027,
        1,
        25,
      ).add(first - const Duration(hours: 9));

      const Duration tick = Duration(milliseconds: 1);
      expect(day(turn), day(turn.subtract(tick)) + 1);
      // 하루 안에서는 넘어가지 않는다(자정 포함) · 다음 날 같은 시각에 하나.
      expect(day(turn.add(const Duration(days: 1)).subtract(tick)), day(turn));
      expect(day(turn.add(const Duration(days: 1))), day(turn) + 1);
    });

    test(
      '🔴 R476b — 날은 긴급에만 · 올리는 그 순간에 한 번 읽어 견주기와 싣기에 같이 쓴다 · 기억에는 넣지 않는다',
      () {
        expect(
          _between(n, 'private fun ringsNow(', '\nprivate fun alreadyUp('),
          'private fun ringsNow(n: Notice): Set<String> =\n'
          'if (n.rings.isEmpty()) n.rings else n.rings + '
          '"day \${(System.currentTimeMillis() + RING_DAY_SHIFT_MS) / DAY_MS}"',
        );
        expect('ringsNow('.allMatches(n), hasLength(2));
        expect(
          _between(n, 'fun build(', 'setSmallIcon('),
          contains('val rings = n?.let { ringsNow(it) } ?: emptySet()'),
        );
        expect(
          _between(n, 'fun remember(', '.apply()'),
          contains('.putStringSet("fgs_rings", n.rings)'),
        );
      },
    );

    test(
      '까닭은 Dart 가 준 그대로 싣고 기억한다 — 서비스가 다시 올리는 것과 Dart 가 올리는 것이 같은 규칙을 쓴다',
      () {
        expect(
          c,
          contains(
            'rings = call.argument<List<String>>("rings")?.toSet() '
            '?: emptySet(),',
          ),
        );
        expect(n, contains('.putStringSet("fgs_rings", n.rings)'));
        expect(n, contains('p.getStringSet("fgs_rings", null)?.toSet()'));
        expect(
          s,
          contains('OpsNotifications.build(this, OpsNotifications.last(this))'),
        );
        expect(c, contains('OpsNotifications.build(ctx, n)'));
      },
    );

    test('🔴 postFgs — 서비스가 없고 시작도 막히면 서비스 없이 올린다(새 긴급이 묻히지 않게)', () {
      final String post = _between(c, '"postFgs" ->', '"clearFgs" ->');
      expect(
        post,
        contains(
          'if (EngineService.running || !EngineService.wake(ctx, '
          'Wake(Wake.START, null, null, System.currentTimeMillis()))) {\n'
          'ctx.getSystemService(NotificationManager::class.java)\n'
          '.notify(OpsNotifications.FGS_ID, OpsNotifications.build(ctx, n))',
        ),
      );
    });
  });

  group('🔴 R476(미결 676 I1-N1) 앞에 세우기가 막혀도 프로세스가 죽지 않고 깨어남은 돈다', () {
    final String s = _code(_read('$_kt/ops/EngineService.kt'));

    test('잡고 · 한 서비스에 한 번 세고 · 알림은 서비스 없이 올린다 · 앞에 서면 풀린다', () {
      final String fg = _between(s, 'private fun goForeground()', 'companion');
      final int stop = fg.indexOf('} catch (e: IllegalStateException) {');
      expect(stop, greaterThan(fg.lastIndexOf('startForeground(')));
      expect(fg.indexOf('behind = null'), lessThan(stop));
      final String caught = fg.substring(stop);
      expect(
        caught,
        contains('if (behind == null) countDenied(this)\nbehind = this'),
      );
      expect(caught, contains('.notify(OpsNotifications.FGS_ID, n)'));
      // 🔴 여기서 내리지 않는다 — 깨어남을 건네기 전에 내리면 그날 회차가 빠질 수 있다.
      expect(fg, isNot(contains('stopSelf')));
    });

    test('🔴 깨어남은 막혔든 아니든 건넨다(onStartCommand 에 되돌아가는 갈래 0) · 내리는 것은 모두 끝난 뒤 · 마지막 시작 번호로만', () {
      final String start = _between(s, 'fun onStartCommand(', 'return START_');
      expect(start, contains('lastStart = startId\ngoForeground()'));
      expect(start, isNot(contains('behind')));
      expect(start, isNot(contains('return')));
      expect(
        _between(s, 'internal fun settle()', '\n}'),
        'internal fun settle() {\n'
        'val s = behind ?: return\n'
        'if (!WakeHold.held) s.stopSelf(s.lastStart)',
      );
      expect('stopSelf('.allMatches(s), hasLength(1));
      expect(
        _between(s, 'override fun onDestroy()', '\n}'),
        contains('behind = null'),
      );
      expect(s, contains('if (!running || behind != null) wake('));
    });
  });

  group('🔴 R438(리뷰 4차 F4) 다시 켜진 폰이 잠겨 있을 때의 알림', () {
    final String b = _code(_read('$_kt/ops/LockedBoot.kt'));
    final String c = _code(_read('$_kt/ops/OpsChannel.kt'));
    final String m = _read('android/app/src/main/AndroidManifest.xml');

    test('잠금 전에 도는 부품 = 이 수신기 하나 · 내보내지 않음 · 엔진과 다른 프로세스 · 듣는 것 하나', () {
      expect('directBootAware="true"'.allMatches(m), hasLength(1));
      expect('android:process='.allMatches(m), hasLength(1));
      final int at = m.indexOf('android:name=".ops.LockedBootReceiver"');
      expect(at, greaterThan(0));
      final String r = m.substring(at, m.indexOf('</receiver>', at));
      expect(r, contains('android:directBootAware="true"'));
      expect(r, contains('android:exported="false"'));
      expect(r, contains('android:process=":locked_boot"'));
      expect(
        RegExp('<action android:name="([^"]*)"')
            .allMatches(r)
            .map((RegExpMatch x) => x.group(1)),
        <String>['android.intent.action.LOCKED_BOOT_COMPLETED'],
      );
      expect(
        b,
        contains(
          'if (intent.action == Intent.ACTION_LOCKED_BOOT_COMPLETED) '
          'LockedBoot.tell(context)',
        ),
      );
    });

    test('여는 것 = 기기 보호 저장소 한 장 · 엔진 · 원장 · 금고 · 기기 id · 보통 저장소 0', () {
      expect(
        b,
        contains(
          'ctx.createDeviceProtectedStorageContext()'
          '.getSharedPreferences(FILE, Context.MODE_PRIVATE)',
        ),
      );
      expect('getSharedPreferences('.allMatches(b), hasLength(1));
      for (final String no in <String>[
        'EngineHost',
        'EngineService',
        'OpsChannel',
        'DeviceId',
        'WakeLog',
        'AlarmPlanner',
        'Keystore',
        'filesDir',
        'noBackupFilesDir',
        'getDatabasePath',
        'startForegroundService',
        'startService',
        'startActivity',
        'moveSharedPreferencesFrom',
        'OpsNotifications.last',
        'OpsNotifications.ensure',
        'createNotificationChannel',
      ]) {
        expect(b, isNot(contains(no)), reason: no);
      }
    });

    test('말하는 때 — 아직 잠겨 있고 · 표시가 켜져 있고 · 문구와 채널이 있을 때만(넷 다 말하기 앞에서 막는다)', () {
      final String tell = _between(b, 'fun tell(', '\n}\nfun clear');
      final int say = tell.indexOf('nm.notify(');
      expect(say, greaterThan(0));
      for (final String stop in <String>[
        'if (ctx.getSystemService(UserManager::class.java).isUserUnlocked) '
            'return',
        'if (!p.getBoolean(ON, false)) return',
        'p.getString(TEXT, null) ?: return',
        'if (nm.getNotificationChannel(OpsNotifications.P0) == null) '
            'return',
      ]) {
        final int at = tell.indexOf(stop);
        expect(at, greaterThanOrEqualTo(0), reason: stop);
        expect(at, lessThan(say), reason: stop);
      }
      expect(tell, contains('.setContentText(text)'));
      // 상시 채널이면 잠금 화면에서 숨는다 → 긴급 채널 · 이 알림만 소리 · 진동 0.
      expect(tell, contains('Notification.Builder(ctx, OpsNotifications.P0)'));
      expect(b, isNot(contains('OpsNotifications.STATUS')));
      expect(
        tell,
        contains(
          '.setGroup(QUIET)\n'
          '.setGroupAlertBehavior(Notification.GROUP_ALERT_SUMMARY)',
        ),
      );
      expect(tell, isNot(contains('setGroupSummary')));
      expect(b, contains('private const val NOTICE_ID = 2'));
    });

    test('표시 — 상시 알림을 띄우면 켬 · 온보딩 미완과 은퇴는 끔(앞 조건 없이) · 서비스를 깨우면 걷는다', () {
      expect(
        _between(c, '"postFgs" ->', '"clearFgs" ->'),
        contains('LockedBoot.mark(ctx, true)'),
      );
      expect(c, contains('"clearFgs" -> {\nLockedBoot.mark(ctx, false)\n'));
      expect(c, contains('"stopService" -> {\nLockedBoot.mark(ctx, false)\n'));
      expect('LockedBoot.mark('.allMatches(c), hasLength(3));
      expect(
        _code(_read('$_kt/ops/EngineService.kt')),
        contains(
          'internal fun wake(ctx: Context, w: Wake): Boolean {\n'
          'LockedBoot.clear(ctx)\n',
        ),
      );
    });

    test('문구 — Dart 가 준 고정 글자 그대로 · 숫자(금액 · 계좌) 0', () {
      expect(
        c,
        contains(
          'call.argument<String>("lockedBoot")'
          '?.let { LockedBoot.remember(ctx, it) }',
        ),
      );
      expect(kLockedBootNotice, startsWith('잠금을 한 번 풀어 주세요.'));
      expect(kLockedBootNotice, isNot(matches(RegExp('[0-9]'))));
    });
  });

  test('🔴 미결 237 — appBuild 응답 키 = Dart 가 읽는 키(버전 이름 · 코드 · 마지막 설치 시각)', () {
    final String c = _read('$_kt/ops/OpsChannel.kt');
    expect(c, contains('"versionName" to info.versionName'));
    expect(c, contains('"versionCode" to code'));
    expect(c, contains('"updatedAt" to info.lastUpdateTime'));
    expect(c, contains('r.success(appBuild(ctx))'));
  });

  test('🔴 기기 id(R142) = noBackupFilesDir · 있는 파일은 덮어쓰지 않는다 · 첫 생성 잠금', () {
    final String d = _read('$_kt/ops/DeviceId.kt');
    expect(_ktConst(d, 'FILE'), 'aaq_device_id');
    expect(d, contains('val dir = ctx.noBackupFilesDir'));
    expect(d, isNot(contains('filesDir.')));
    expect(d, contains('if (f.exists()) return f.readText().trim()'));
    // 잠금 = 만드는 함수 자체에(주석 글자가 아니라).
    expect(d, contains('@Synchronized\n    fun get(ctx: Context): String'));
    expect(d, contains('UUID.randomUUID().toString()'));
    expect(_read('$_kt/ops/OpsChannel.kt'), contains('DeviceId.get(ctx)'));
  });

  test('paths 응답 키 = Dart 가 읽는 키 · 엔진 원장은 noBackupFilesDir(백업 차단 이중)', () {
    final String c = _read('$_kt/ops/OpsChannel.kt');
    expect(c, contains('"files" to ctx.filesDir.absolutePath'));
    expect(c, contains('"noBackup" to ctx.noBackupFilesDir.absolutePath'));
  });

  test(
    '🔴 FGS 를 올리기 전에 채널부터(에뮬레이터 실측 결함 · Bad notification for startForeground)',
    () {
      final String svc = _read('$_kt/ops/EngineService.kt');
      final int ensure = svc.indexOf('OpsNotifications.ensureExisting(this)');
      final int start = svc.indexOf('startForeground(');
      expect(ensure, greaterThan(0));
      expect(ensure, lessThan(start));
      expect(
        _read('$_kt/ops/OpsChannel.kt'),
        contains('OpsNotifications.ensureExisting(ctx)'),
      );
    },
  );

  group('🔴 매니페스트', () {
    final String m = _read('android/app/src/main/AndroidManifest.xml');

    test('FGS = specialUse(+ 설명) · 내보내지 않음', () {
      expect(m, contains('android:name=".ops.EngineService"'));
      expect(m, contains('android:foregroundServiceType="specialUse"'));
      expect(m, contains('android.app.PROPERTY_SPECIAL_USE_FGS_SUBTYPE'));
      expect(m, isNot(contains('foregroundServiceType="dataSync"')));
    });

    test(
      '권한 — FGS · specialUse · 알림 · 부팅 · 정확 알람(USE + SCHEDULE≤32) · wakelock',
      () {
        for (final String p in <String>[
          'android.permission.FOREGROUND_SERVICE"',
          'android.permission.FOREGROUND_SERVICE_SPECIAL_USE"',
          'android.permission.POST_NOTIFICATIONS"',
          'android.permission.RECEIVE_BOOT_COMPLETED"',
          'android.permission.USE_EXACT_ALARM"',
          'android.permission.WAKE_LOCK"',
          'android.permission.USE_BIOMETRIC"',
        ]) {
          expect(m, contains(p), reason: p);
        }
        expect(
          m,
          contains(
            'android.permission.SCHEDULE_EXACT_ALARM"\n        android:maxSdkVersion="32"',
          ),
        );
      },
    );

    test('수신기 — 알람 = 내보내지 않음 · 부팅 = 4 action · 웹에서 여는 BROWSABLE 0', () {
      expect(
        m,
        contains(
          'android:name=".ops.AlarmReceiver"\n            android:exported="false"',
        ),
      );
      for (final String a in <String>[
        'android.intent.action.BOOT_COMPLETED',
        'android.intent.action.MY_PACKAGE_REPLACED',
        'android.intent.action.TIME_SET',
        'android.intent.action.TIMEZONE_CHANGED',
      ]) {
        expect(m, contains(a), reason: a);
      }
      expect(m, isNot(contains('BROWSABLE')));
    });
  });

  test('🔴 생체 서명(R159) — 결과 세 값 = Dart 가 읽는 값 · 강한 생체만 · 기기 암호 대체 0 · 글자 = Dart 가 넘긴다', () {
    final String g = _read('$_kt/ops/BiometricGate.kt');
    expect(_ktConst(g, 'OK'), BiometricOutcome.ok.wire);
    expect(_ktConst(g, 'CANCELED'), BiometricOutcome.canceled.wire);
    expect(_ktConst(g, 'UNAVAILABLE'), BiometricOutcome.unavailable.wire);
    expect(g, contains('BiometricManager.Authenticators.BIOMETRIC_STRONG'));
    expect(g, isNot(contains('DEVICE_CREDENTIAL')));
    expect(g, isNot(contains('setDeviceCredentialAllowed')));
    final String c = _read('$_kt/ops/OpsChannel.kt');
    for (final String k in <String>['title', 'subtitle', 'cancel']) {
      expect(c, contains('call.argument<String>("$k")'), reason: k);
    }
  });

  test('🆕 D9f2c(R355 · 374 ⓐ) stopService = 엔진 서비스만 내린다(엔진 · 알람 손대지 않음 — 알람 = Dart 가 먼저 arm 빈 목록) · '
      'EngineService 가 엔진을 부수지 않는다(화면이 8단계를 끝까지 적는다)', () {
    final String c = _read('$_kt/ops/OpsChannel.kt');
    final int at = c.indexOf('"stopService" ->');
    final String body = c.substring(at, c.indexOf('\n            }', at));
    expect(
      body,
      contains('ctx.stopService(Intent(ctx, EngineService::class.java))'),
    );
    expect(body, contains('r.success(null)'));
    expect(body, isNot(contains('AlarmPlanner')));
    expect(body, isNot(contains('EngineHost')));
    final String svc = _read('$_kt/ops/EngineService.kt');
    final int d = svc.indexOf('override fun onDestroy()');
    final String destroy = svc.substring(d, svc.indexOf('\n    }', d));
    expect(destroy, isNot(contains('destroy(')));
    expect(destroy, isNot(contains('EngineHost')));
  });

  test('🔴 D9f2b2b(R349) 넘김 QR 읽기 — 상태 세 값 = Dart 가 읽는 값 · 응답 키 · QR 만 · Google 코드 스캐너(판 고정) · '
      '카메라 권한 0 · 읽은 글자 로그 0', () {
    final String q = _read('$_kt/ops/QrScanner.kt');
    expect(_ktConst(q, 'OK'), QrScanStatus.ok.wire);
    expect(_ktConst(q, 'CANCELED'), QrScanStatus.canceled.wire);
    expect(_ktConst(q, 'UNAVAILABLE'), QrScanStatus.unavailable.wire);
    expect(q, contains('"status" to'));
    expect(q, contains('"text" to'));
    expect(q, contains('setBarcodeFormats(Barcode.FORMAT_QR_CODE)'));
    expect(q, contains('GmsBarcodeScanning.getClient('));
    expect(q, isNot(contains('Log.')));
    expect(q, isNot(contains('println')));
    expect(
      _read('$_kt/ops/OpsChannel.kt'),
      contains('"scanQr" -> QrScanner.scan(activityRef?.get())'),
    );
    final String g = _read('android/app/build.gradle.kts');
    expect(
      g,
      contains(
        'implementation("com.google.android.gms:play-services-code-scanner:16.1.0")',
      ),
    );
    // 🔴 판 고정(범위 · + · latest 0) · Flutter 카메라 플러그인 0.
    expect(g, isNot(contains('code-scanner:+')));
    expect(_read('pubspec.yaml'), isNot(contains('camera')));
    expect(_read('pubspec.yaml'), isNot(contains('scanner')));
    final String m = _read('android/app/src/main/AndroidManifest.xml');
    expect(m, isNot(contains('android.permission.CAMERA')));
    expect(m, isNot(contains('android.hardware.camera')));
  });

  test('🔴 Kotlin 은 상태 문장을 짓지 않는다(한글 문자열 리터럴 0)', () {
    final RegExp hangulLiteral = RegExp(r'"[^"\n]*[가-힣][^"\n]*"');
    for (final FileSystemEntity f in Directory('$_kt/ops').listSync()) {
      if (f is! File || !f.path.endsWith('.kt')) continue;
      final String body = f
          .readAsLinesSync()
          .where(
            (String l) =>
                !l.trimLeft().startsWith('//') &&
                !l.trimLeft().startsWith('*') &&
                !l.trimLeft().startsWith('/**'),
          )
          .join('\n');
      expect(hangulLiteral.hasMatch(body), isFalse, reason: f.path);
    }
  });
}
