// R502(설계 13 §8 R502) — «새로 깐 폰» 받침: 앱의 진짜 조립(`openOperatorRuntime` · `OperatorMount` 와 같은 주입 · 앱 루트)에
// 가짜 안드로이드 채널과 가짜 서버 넷(KIS 모의 · Supabase · GitHub · healthchecks)만 물린다 — 지인이 누르는 차례대로 화면을 따라간다.
//
// 🔴 실 서버 호출 0 — 모든 `http.Client()` 를 가짜로 바꾼다(`http.runWithClient`) · 모르는 주소 = 시험 실패 목록에 남긴다.
// 🔴 시험 값은 이어 붙여 만든다(저장소에 키 · 토큰 꼴 리터럴 0).

import 'dart:convert';
import 'dart:io';

import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_shell.dart';
import 'package:app_operator_android/app/operator_view.dart';
import 'package:app_operator_android/engine/engine_boot.dart';
import 'package:app_operator_android/engine/system_clock.dart';
import 'package:app_operator_android/main.dart';
import 'package:app_operator_android/platform/platform.dart';
import 'package:data_sync/data_sync.dart' show SqliteOnboardingProgressStore;
import 'package:domain_contracts/domain_contracts.dart' show StepState;
import 'package:flutter/material.dart' hide StepState;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

final String kHost = '${'q' * 12}${'7' * 8}.supabase.co';
final String kOtherHost = '${'w' * 12}${'3' * 8}.supabase.co';
final String kPub = 'sb_${'publishable'}_${'K' * 12}${'4' * 10}';
final String kOtherPub = 'sb_${'publishable'}_${'W' * 12}${'3' * 10}';
final String kServiceKey = 'sb_${'secret'}_${'S' * 12}${'9' * 10}';
final String kGhToken = 'github_pat_${'R' * 22}_${'3' * 59}';
final String kHcApi = 'ak${'R' * 15}${'3' * 15}';
final String kHcReadOnly = 'ro${'W' * 15}${'2' * 15}';
final String kHcPing = 'pk${'Q' * 10}${'7' * 10}';
final String kAppKey = 'PSPRACTICE${'A' * 26}';
final String kLiveAppKey = 'PSLIVEKEYX${'B' * 26}';
final String kAppSecret = 'PRACTICESECRET${'z' * 166}';

/// 가짜 바깥 세상(스위치로 실수를 넣는다).
class World {
  bool down = false;
  bool sqlDone = true;
  bool signupOpen = false;
  bool ghPrivate = true;
  bool ghExists = true;
  bool ghCanWrite = true;
  bool ghEmpty = false;
  int hcChannels = 1;
  bool notify = false;
  bool battery = false;
  bool grant = true;
  String biometric = 'OK';
  String password = 'pw-${'Z' * 12}';
  final Map<String, String> checks = <String, String>{};
  final List<String> devices = <String>[];
  final Map<String, String> vault = <String, String>{};
  final List<String> log = <String>[];
  final List<String> unknown = <String>[];

  /// 이 사람의 로그인 토큰이 다른 프로젝트로 나간 요청(있으면 안 된다).
  final List<String> strayTokens = <String>[];
  final List<String> opened = <String>[];
  String? clipboard;

  http.Response _j(Object o, [int code = 200, Map<String, String>? h]) =>
      http.Response.bytes(
        utf8.encode(jsonEncode(o)),
        code,
        headers: <String, String>{
          'content-type': 'application/json; charset=utf-8',
          ...?h,
        },
      );

  Future<http.Response> handle(http.Request r) async {
    final String host = r.url.host;
    log.add('${r.method} $host${r.url.path}');
    if (down) throw http.ClientException('망 끊김');
    if (host.startsWith('openapi')) return _kis(r);
    if (host.endsWith('.supabase.co')) return _supabase(r);
    if (host == 'api.github.com') return _github(r);
    if (host == 'hc-ping.com' || host == 'healthchecks.io') return _hc(r);
    unknown.add('${r.method} ${r.url}');
    return http.Response('', 404);
  }

  http.Response _kis(http.Request r) {
    if (r.url.path == '/oauth2/tokenP') {
      final Map<String, Object?> b = jsonDecode(r.body) as Map<String, Object?>;
      if (b['appkey'] != kAppKey) {
        return _j(<String, Object?>{
          'error_description': '유효하지 않은 AppKey입니다.',
          'error_code': 'EGW00103',
        }, 403);
      }
      if (b['appsecret'] != kAppSecret) {
        return _j(<String, Object?>{
          'error_description': '유효하지 않은 AppSecret입니다.',
          'error_code': 'EGW00105',
        }, 403);
      }
      return _j(<String, Object?>{
        'access_token': 'PRACTICE-TOKEN',
        'token_type': 'Bearer',
        'expires_in': 86400,
      });
    }
    if (r.url.path.endsWith('inquire-balance')) {
      if (r.url.queryParameters['CANO'] != '50123456') {
        return _j(<String, Object?>{
          'rt_cd': '2',
          'msg_cd': 'OPSQ2000',
          'msg1': 'ERROR : INPUT INVALID_CHECK_ACNO',
        });
      }
      return _j(<String, Object?>{
        'rt_cd': '0',
        'msg_cd': '20310000',
        'msg1': '모의투자 조회가 완료되었습니다.',
        'output1': <Object>[],
        'output2': <Object>[
          <String, String>{'prvs_rcdl_excc_amt': '10000000'},
        ],
      });
    }
    return _j(<String, Object?>{'rt_cd': '1', 'msg_cd': 'X', 'msg1': '연습'});
  }

  http.Response _supabase(http.Request r) {
    final String want = r.url.host == kHost ? kPub : kOtherPub;
    final Map<String, String> date = <String, String>{
      'date': HttpDate.format(DateTime.now().toUtc()),
    };
    if (r.headers['apikey'] != want) {
      return _j(<String, Object?>{'message': 'Invalid API key'}, 401, date);
    }
    final String p = r.url.path;
    if (p == '/auth/v1/health') return _j(<String, Object?>{}, 200, date);
    if (p == '/auth/v1/settings') {
      return _j(<String, Object?>{'disable_signup': !signupOpen});
    }
    if (p == '/auth/v1/token') {
      // 다른 프로젝트에는 이 사람의 사용자도 세션도 없다.
      if (r.url.queryParameters['grant_type'] != 'password' &&
          r.url.host != kHost) {
        return _j(<String, Object?>{
          'code': 400,
          'error_code': 'refresh_token_not_found',
          'msg': 'Invalid Refresh Token',
        }, 400);
      }
      if (r.url.queryParameters['grant_type'] == 'password') {
        final Map<String, Object?> b =
            jsonDecode(r.body) as Map<String, Object?>;
        if (r.url.host != kHost || b['password'] != password) {
          return _j(<String, Object?>{
            'code': 400,
            'error_code': 'invalid_credentials',
            'msg': 'Invalid login credentials',
          }, 400);
        }
      }
      return _j(<String, Object?>{
        'access_token': 'acc-${'A' * 10}',
        'expires_in': 3600,
        'refresh_token': 'ref-${'R' * 10}',
        'user': <String, Object?>{'id': 'uid-1'},
      });
    }
    // 다른 프로젝트가 낸 토큰은 받지 않는다(진짜 서버 = 서명이 다르다) — 그 요청이 왔다는 것도 적는다.
    if (r.url.host != kHost && r.headers['Authorization'] != null) {
      strayTokens.add('${r.method} $p');
      return _j(<String, Object?>{
        'code': 'PGRST301',
        'message': 'No suitable key or wrong key type',
      }, 401);
    }
    if (p == '/auth/v1/logout') return http.Response('', 204);
    if (!sqlDone) {
      return _j(<String, Object?>{
        'code': 'PGRST205',
        'message': 'Could not find the table in the schema cache',
      }, 404);
    }
    if (p == '/rest/v1/app_device' && r.method == 'POST') {
      devices.add(
        (jsonDecode(r.body) as Map<String, Object?>)['device_id']! as String,
      );
      return http.Response('', 201);
    }
    if (p == '/rest/v1/app_device') {
      return _j(<Object?>[
        for (final String id in devices.toSet())
          <String, Object?>{
            'device_id': id,
            'label': '운영 폰',
            'status': 'PENDING',
            'platform': 'android',
            'last_seen_at': null,
          },
      ]);
    }
    if (p == '/rest/v1/operator_lease') return _j(<Object?>[]);
    if (p == '/rest/v1/rpc/lease_claim') {
      return _j(<Object?>[
        <String, Object?>{
          'code': null,
          'epoch': 1,
          'expires_at': DateTime.now()
              .toUtc()
              .add(const Duration(minutes: 30))
              .toIso8601String(),
        },
      ]);
    }
    unknown.add('${r.method} ${r.url}');
    return _j(<Object?>[]);
  }

  http.Response _github(http.Request r) {
    if (r.headers['Authorization'] != 'Bearer $kGhToken') {
      return _j(<String, Object?>{'message': 'Bad credentials'}, 401);
    }
    if (!ghExists) return _j(<String, Object?>{'message': 'Not Found'}, 404);
    final String p = r.url.pathSegments.skip(3).join('/');
    if (r.method == 'GET' && p == '') {
      return _j(
        <String, Object?>{'private': ghPrivate, 'default_branch': 'main'},
        200,
        <String, String>{
          'github-authentication-token-expiration': '2028-01-01 03:00:00 UTC',
        },
      );
    }
    if (ghEmpty) {
      return _j(<String, Object?>{'message': 'Git Repository is empty.'}, 409);
    }
    if (r.method == 'GET' && p == 'git/ref/heads/main') {
      return _j(<String, Object?>{
        'object': <String, Object?>{'sha': 'c0'},
      });
    }
    if (r.method != 'GET' && !ghCanWrite) {
      return _j(<String, Object?>{
        'message': 'Resource not accessible by personal access token',
      }, 403);
    }
    if (r.method == 'POST' && p == 'git/commits') {
      return _j(<String, Object?>{'sha': 'c1'}, 201);
    }
    if (r.method == 'PATCH') return _j(<String, Object?>{});
    return _j(<String, Object?>{
      'tree': <String, Object?>{'sha': 'tree-c0'},
    });
  }

  String _uuid(String s) =>
      '${(s.hashCode & 0xffffffff).toRadixString(16).padLeft(8, '0')}-'
      '${'b' * 4}-4${'c' * 3}-8${'d' * 3}-${'e' * 12}';

  http.Response _hc(http.Request r) {
    final List<String> seg = r.url.pathSegments
        .where((String s) => s.isNotEmpty)
        .toList();
    if (r.url.host == 'hc-ping.com') {
      if (seg[0] != kHcPing || !checks.containsKey(seg[1])) {
        return http.Response('not found', 404);
      }
      checks[seg[1]] = seg.length > 2 && seg[2] == 'fail' ? 'down' : 'up';
      return http.Response('OK', 200);
    }
    final String? key = r.headers['X-Api-Key'];
    if (key == kHcReadOnly && r.method == 'GET') {
      // 읽기 전용 키도 읽기는 된다.
    } else if (key != kHcApi) {
      return _j(<String, Object?>{'error': 'wrong api key'}, 401);
    }
    Map<String, Object?> one(String slug) => <String, Object?>{
      'name': slug,
      'slug': slug,
      'status': checks[slug],
      'uuid': _uuid(slug),
    };
    if (seg.last == 'channels') {
      return _j(<String, Object?>{
        'channels': <Object?>[
          for (int i = 0; i < hcChannels; i++)
            <String, Object?>{'kind': 'email'},
        ],
      });
    }
    if (seg.last == 'pause') {
      final String slug = checks.keys.singleWhere(
        (String s) => _uuid(s) == seg[seg.length - 2],
      );
      checks[slug] = 'paused';
      return _j(one(slug));
    }
    if (r.method == 'POST') {
      final String slug =
          (jsonDecode(r.body) as Map<String, Object?>)['slug']! as String;
      final bool had = checks.containsKey(slug);
      checks.putIfAbsent(slug, () => 'new');
      return _j(one(slug), had ? 200 : 201);
    }
    final String? only = r.url.queryParameters['slug'];
    return _j(<String, Object?>{
      'checks': <Object?>[
        for (final String s in checks.keys.where(
          (String s) => only == null || only == s,
        ))
          one(s),
      ],
    });
  }
}

/// 폰 하나(지인의 손) — [boot] 로 앱을 켜고 · [restart] 로 껐다 켠다.
class FriendPhone {
  FriendPhone(this.tester, this.world)
    : root = Directory.systemTemp.createTempSync('aaq_friend_');

  final WidgetTester tester;
  final World world;
  final Directory root;
  static const String deviceId = '0f8fad5b-d9cb-469f-a165-70867728950e';
  OperatorRuntime? rt;
  ProviderContainer? container;

  void _channels() {
    final TestDefaultBinaryMessenger m =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    m.setMockMethodCallHandler(
      const MethodChannel(OperatorChannelNames.ops),
      (MethodCall c) async => switch (c.method) {
        'paths' => <String, Object?>{
          'files': '${root.path}/files',
          'noBackup': '${root.path}/no_backup',
        },
        'deviceId' => deviceId,
        'diagnose' => <String, Object?>{
          'notificationsEnabled': world.notify,
          'exactAlarm': true,
          'batteryExempt': world.battery,
          'p0BypassDnd': false,
          'fgsRunning': true,
          'fgsStartDenied': 0,
        },
        'requestPermission' => () {
          final Object? what =
              (c.arguments as Map<Object?, Object?>).values.first;
          world.log.add('ASK $what');
          if (world.grant) {
            if (what == 'notifications') world.notify = true;
            if (what == 'batteryExemption') world.battery = true;
          }
          return 'REQUESTED';
        }(),
        'biometricSign' => world.biometric,
        'appBuild' => <String, Object?>{
          'versionName': '1.0.0',
          'versionCode': 749,
          'updatedAt': 1,
        },
        'openUrl' => () {
          world.opened.add('${c.arguments}');
          return true;
        }(),
        'deviceRisk' => <String, Object?>{},
        _ => null,
      },
    );
    m.setMockMethodCallHandler(
      const MethodChannel(OperatorChannelNames.vault),
      (MethodCall c) async {
        final Map<Object?, Object?> a =
            c.arguments as Map<Object?, Object?>? ?? const <Object?, Object?>{};
        switch (c.method) {
          case 'read':
            return world.vault[a['id']];
          case 'write':
            world.vault[a['id']! as String] = a['value']! as String;
          case 'delete':
            world.vault.remove(a['id']);
          case 'ids':
            return world.vault.keys.toList();
        }
        return null;
      },
    );
    m.setMockMethodCallHandler(SystemChannels.platform, (MethodCall c) async {
      switch (c.method) {
        case 'Clipboard.getData':
          return world.clipboard == null
              ? null
              : <String, Object?>{'text': world.clipboard};
        case 'Clipboard.setData':
          world.clipboard =
              (c.arguments as Map<Object?, Object?>)['text'] as String?;
        case 'Clipboard.hasStrings':
          return <String, Object?>{'value': world.clipboard != null};
      }
      return null;
    });
  }

  /// 앱을 켠다(진짜 조립).
  Future<void> boot() async {
    _channels();
    // 세로로 아주 긴 화면 — 목록이 게을러도 글이 모두 선다.
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 7000);
    await tester.binding.setSurfaceSize(const Size(420, 7000));
    final OperatorRuntime? r = await openOperatorRuntime(
      platform: AndroidOps(),
    );
    expect(r, isNotNull, reason: '실행 묶음이 서지 않았다');
    rt = r;
    r!.attachWake(() async {
      const SystemClock clock = SystemClock();
      final EngineBoot b = await bootEngine(r.files, clock: clock);
      r.view.value = operatorViewOf(b, r.files);
    });
    container = ProviderContainer(overrides: operatorShellOverrides(r));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container!,
        child: const AutoAlphaQuantOperatorApp(shell: true),
      ),
    );
    await settle();
  }

  /// 앱을 껐다 켠다(원장 · 금고는 그대로).
  Future<void> restart() async {
    await stop();
    await boot();
  }

  Future<void> stop() async {
    await tester.pumpWidget(const SizedBox.shrink());
    container?.dispose();
    container = null;
    rt?.files.close();
    rt = null;
    await tester.pump(const Duration(milliseconds: 50));
  }

  /// 실제 시간을 조금 흘린다.
  Future<void> settle([int ms = 500]) async {
    for (int t = 0; t < ms; t += 50) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> until(
    bool Function() ok, {
    String why = '',
    int ms = 15000,
  }) async {
    for (int t = 0; t < ms; t += 50) {
      if (ok()) return;
      await tester.pump(const Duration(milliseconds: 50));
    }
    fail('기다리다 끝남: $why\n${screen().join('\n')}');
  }

  Finder k(String key) => find.byWidgetPredicate((Widget w) {
    final Key? q = w.key;
    return q is ValueKey<String> && q.value == key;
  });

  Future<void> tapKey(String key) async {
    await until(() => k(key).evaluate().isNotEmpty, why: '단추 $key');
    await tester.ensureVisible(k(key).last);
    await tester.pump();
    await tester.tap(k(key).last, warnIfMissed: false);
    await settle(300);
  }

  Future<void> tapText(String text) async {
    await until(() => find.text(text).evaluate().isNotEmpty, why: '글 $text');
    await tester.tap(find.text(text).last, warnIfMissed: false);
    await settle(300);
  }

  Future<void> paste(String field, String value) async {
    world.clipboard = value;
    await tapKey('$field-paste');
  }

  Future<void> back() async {
    await tester.binding.handlePopRoute();
    await settle(400);
  }

  /// 처음 화면 → 방식 → 단계 목록.
  Future<void> toSteps(int card) async {
    await tapKey('o00-track-0');
    await tapKey('o00b-card-$card');
    await tapKey('o00b-next');
    await until(() => k('o01-progress').evaluate().isNotEmpty, why: '단계 목록');
  }

  /// 단계 제목으로 상세를 연다.
  Future<void> open(String title) async {
    await tapText(title);
    await until(() => k('o02-head').evaluate().isNotEmpty, why: '상세 $title');
    await settle(300);
  }

  /// 상세의 동작 단추 → 결과까지.
  Future<void> run([String label = '']) async {
    await tapKey('o03-run');
    await settle(900);
    if (label.isNotEmpty) dump(label);
  }

  /// 실수 없이 빠르게 모의 시작까지(글을 남기지 않는다).
  Future<void> quickStart(int card, {String cash = '20000000'}) async {
    await open(card == 0 ? 'KIS 모의 앱키 등록' : 'KIS 모의 앱키(시세)');
    await paste('m4-secret-appKey', kAppKey);
    await paste('m4-secret-appSecret', kAppSecret);
    await paste('m4-secret-account', '50123456-01');
    await run();
    await back();
    await open('Supabase 연결');
    await paste('m4-supabase-url', 'https://$kHost');
    await paste('m4-supabase-key', kPub);
    await run();
    world.sqlDone = true;
    await paste('m4-supabase-login-email', 'friend@example.com');
    await paste('m4-supabase-login-password', world.password);
    await run();
    await until(
      () => state('o_07') == StepState.verified,
      why: '왕복',
      ms: 70000,
    );
    await back();
    await open('GitHub 데이터 저장소');
    await paste('m4-github-repo', 'friend/aaq-archive');
    await paste('m4-github-token', kGhToken);
    await run();
    await until(() => state('o_08') == StepState.verified, why: '깃', ms: 20000);
    await back();
    await open('healthchecks.io 연결');
    await paste('m4-healthchecks-apiKey', kHcApi);
    await paste('m4-healthchecks-pingKey', kHcPing);
    await run();
    await until(
      () => state('o_10') == StepState.verified,
      why: '헬스',
      ms: 30000,
    );
    await back();
    await open('알림 채널 · 외부 감시 채널');
    await run();
    await run();
    await back();
    passSurvival();
    await settle(600);
    await tapKey('o01-finish');
    await until(
      () => k('m5-8-save').evaluate().isNotEmpty,
      why: '마무리',
      ms: 20000,
    );
    for (int i = 0; i < 3; i++) {
      await tester.enterText(k('m5-8-input-$i'), '규칙대로 한다 $i');
    }
    await tapKey('m5-8-save');
    await settle(600);
    await tapKey('m5-bio-sign');
    await until(() => k('m4-golden-run').evaluate().isNotEmpty, why: '자가 검사 칸');
    await tapKey('m4-golden-run');
    await until(
      () => k('m4-rc').evaluate().isNotEmpty,
      why: '복구 카드',
      ms: 90000,
    );
    final String code = screen()
        .firstWhere((String s) => s.startsWith('복구 코드: '))
        .substring('복구 코드: '.length);
    await tester.enterText(k('m4-rc-input'), code);
    await tapKey('m4-rc-confirm');
    await until(() => has('가상 초기금 넣기'), why: '초기금 줄', ms: 20000);
    await tapText('가상 초기금 넣기');
    await until(() => k('m5-14-cash').evaluate().isNotEmpty, why: '초기금');
    await tester.enterText(k('m5-14-cash'), cash);
    await tapKey('m5-14-submit');
    await settle(700);
    if (k('m5-14').evaluate().isNotEmpty) await back();
    final Finder start = find.widgetWithText(FilledButton, '모의 운영 시작');
    await until(() => start.evaluate().isNotEmpty, why: '시작 단추');
    await tester.tap(start.last);
    await settle(3000);
  }

  StepState? state(String id) => SqliteOnboardingProgressStore(
    rt!.files.sim,
    clock: const SystemClock(),
  ).facts()[id]?.state;

  /// 시험 몫 — 호스트(알람 · 상시 알림)가 있어야 재는 o_11 을 통과로 적는다.
  void passSurvival() => SqliteOnboardingProgressStore(
    rt!.files.sim,
    clock: const SystemClock(),
  ).record('o_11', StepState.verified);

  bool has(String part) => screen().any((String s) => s.contains(part));

  /// 지금 화면의 글(위에서 아래로 · 가려진 화면 뺌).
  List<String> screen() {
    final List<(double, double, String)> out = <(double, double, String)>[];
    for (final Element e in find.byType(RichText).evaluate()) {
      final String s = (e.widget as RichText).text.toPlainText().trim();
      if (s.isEmpty || (s.runes.length == 1 && s.runes.first > 0xE000)) {
        continue;
      }
      final RenderBox? b = e.renderObject as RenderBox?;
      if (b == null || !b.attached || !b.hasSize) continue;
      final Offset o = b.localToGlobal(Offset.zero);
      out.add((o.dy, o.dx, s));
    }
    out.sort(
      ((double, double, String) a, (double, double, String) b) =>
          a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2),
    );
    return <String>[for (final (double, double, String) t in out) t.$3];
  }

  void dump(String label) {
    final File? f = _out;
    final String text =
        '\n===== $label =====\n${screen().map((String s) => '  $s').join('\n')}\n';
    if (f == null) {
      // ignore: avoid_print
      print(text);
    } else {
      f.writeAsStringSync(text, mode: FileMode.append);
    }
  }

  static File? get _out {
    final String? p = Platform.environment['AAQ_FRIEND_OUT'];
    return p == null ? null : File(p);
  }
}

/// 시험 하나 — 모든 `http.Client()` 를 [world] 로 돌린다.
void friendTest(
  String name,
  Future<void> Function(FriendPhone p, World w) body,
) => testWidgets(name, (WidgetTester tester) async {
  final World w = World();
  final FriendPhone p = FriendPhone(tester, w);
  await http.runWithClient(() async {
    try {
      await body(p, w);
    } finally {
      await p.stop();
      tester.view.reset();
      await tester.binding.setSurfaceSize(null);
    }
  }, () => MockClient(w.handle));
  try {
    p.root.deleteSync(recursive: true);
  } on FileSystemException {
    // Windows 가 잠깐 쥐고 있을 수 있다.
  }
  expect(w.unknown, isEmpty, reason: '모르는 주소로 나갔다');
  expect(w.strayTokens, isEmpty, reason: '옛 로그인을 다른 프로젝트로 보냈다');
}, timeout: const Timeout(Duration(minutes: 4)));
