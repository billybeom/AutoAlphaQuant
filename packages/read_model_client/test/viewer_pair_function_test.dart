// 🆕 R311(설계 13 §8 R311 · 01 §8 미결 247 ⓐ) — Edge Function `viewer-pair` 원문 시험: 계약 · SQL 글자 대조(늘) · 함수 시험과 클라이언트 왕복(node 가
// 있을 때 — CI 우분투 러너 · 개발 PC). 배포 0 · 실 프로젝트 호출 0.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:read_model_client/read_model_client.dart';
import 'package:test/test.dart';

import 'support/fake_gotrue.dart';
import 'support/fake_viewer_pair.dart';

const String _root = '../../supabase';
const String _source = '$_root/functions/viewer-pair/index.ts';

String _read(String path) => File(path).readAsStringSync();

/// 줄 끝 · 머리 주석을 뗀 코드(글자 안의 `//` 는 이 원문에 없다 — 시험이 확인).
String _codeOf(String source) => <String>[
  for (final String line in source.split('\n'))
    line.replaceFirst(RegExp(r'(^|\s)//.*$'), ''),
].join('\n');

/// node 가 있나(개발 PC 에 없으면 왕복 · 함수 시험은 건너뛴다 — 글자 대조는 늘 돈다 · CI 우분투 러너에는 늘 있다).
final String? _noNode = () {
  if (Platform.environment['CI'] != null) return null; // CI 에서는 건너뛰지 않는다.
  try {
    return Process.runSync('node', const <String>['--version']).exitCode == 0
        ? null
        : 'node 가 돌지 않는다';
  } on ProcessException {
    return 'node 가 없다';
  }
}();

void main() {
  final String source = _read(_source);
  final String code = _codeOf(source);

  group('계약 · SQL 글자와 같다', () {
    test('거절 글자 = 계약 사전 전부 · 그 밖의 코드 글자 0', () {
      final Set<String> found = RegExp(
        r"'((?:PAIRING|LEASE|OPS|ONBOARDING)_[A-Z_]+)'",
      ).allMatches(code).map((RegExpMatch m) => m.group(1)!).toSet();
      expect(found, PairingRpcResultCodes.values);
    });

    test('클레임 = 계약 이름 · SQL 원문의 인자 넷', () {
      final String sql = _read(
        '../data_sync/sql/supabase_command_pairing_rpc.sql',
      );
      final RegExpMatch m =
          RegExp(r'create or replace function public\.([a-z_]+)\(([^)]*)\)')
              .allMatches(sql)
              .singleWhere(
                (RegExpMatch m) => m.group(1) == PairingRpcNames.claim,
              );
      final Set<String> args = <String>{
        for (final String a in m.group(2)!.split(','))
          a.trim().split(' ').first,
      };
      expect(args, <String>{
        PairingRpcParams.ticketNonce,
        PairingRpcParams.deviceId,
        PairingRpcParams.label,
        PairingRpcParams.platform,
      });
      expect(code, contains("'/rest/v1/rpc/${PairingRpcNames.claim}'"));
      final Set<String> used = RegExp(r'\bp_[a-z_]+\b')
          .allMatches(code)
          .map((RegExpMatch m) => m.group(0)!)
          .toSet();
      expect(used, args);
    });

    test('읽는 표 · 열 = 배치 D 원문', () {
      final String ddl = _read('../domain_contracts/ddl/batch_d_supabase.sql');
      final Map<String, Set<String>> want = <String, Set<String>>{
        'pairing_ticket': <String>{'expires_at', 'ticket_hash'},
        'app_device': <String>{'device_id'},
      };
      final Map<String, Set<String>> found = <String, Set<String>>{};
      for (final RegExpMatch m in RegExp(
        r'/rest/v1/([a-z_]+)\?select=([a-z_]+)(?:&([a-z_]+)=eq\.)?',
      ).allMatches(code)) {
        (found[m.group(1)!] ??= <String>{}).addAll(<String>{
          m.group(2)!,
          ?m.group(3),
        });
      }
      expect(found, want);
      want.forEach((String table, Set<String> columns) {
        final String body = RegExp(
          'create table if not exists $table \\(([\\s\\S]*?)\\n\\);',
        ).firstMatch(ddl)!.group(1)!;
        for (final String c in columns) {
          expect(body, matches(RegExp('\\n  $c\\s')), reason: '$table.$c');
        }
      });
      expect(
        ddl,
        contains("ticket_hash ~ '^[0-9a-f]{64}\$'"),
        reason: '해시 = sha256 16진 소문자',
      );
    });

    test('🔴 되읽기가 기대는 것 — 외래 키 · 자기 기기 행 정책', () {
      final String ddl = _read('../domain_contracts/ddl/batch_d_supabase.sql');
      expect(
        ddl,
        matches(
          RegExp(r'auth_uid\s+uuid not null references auth\.users\(id\)\n'),
        ),
        reason: '지우기가 막히는 까닭(on delete 절이 생기면 심판이 사라진다)',
      );
      expect(
        ddl,
        matches(
          RegExp(
            r'create policy device_select_own on app_device for select to authenticated\s+using \(owner_uid = auth\.uid\(\) or auth_uid = auth\.uid\(\)\);',
          ),
        ),
      );
    });

    test('응답의 code = 계약 반환 칸', () {
      expect(PairingRpcColumns.code, 'code');
      expect(code, contains('{ code: null, refresh_token:'));
    });
  });

  group('원문이 지킬 것', () {
    test('사용자를 만드는 부름은 티켓 판정 뒤에만 있다', () {
      final int ticket = code.indexOf('ticketRefusalOf(ticket');
      final int refuse = code.indexOf("{ step: 'ticket' }");
      final int create = code.indexOf("'/auth/v1/admin/users',");
      final int login = code.indexOf('grant_type=password');
      final int claim = code.indexOf('rpc/pairing_claim');
      expect(<int>[
        ticket,
        refuse,
        create,
        login,
        claim,
      ], everyElement(greaterThan(0)));
      final List<int> order = <int>[ticket, refuse, create, login, claim];
      expect(<int>[...order]..sort(), order);
      expect("'/auth/v1/admin/users'".allMatches(code), hasLength(1));
    });

    test('기록하는 줄 0 · 바깥 모듈 0 · 주소 0', () {
      for (final String word in <String>[
        'console', 'import ', 'import(', 'require', 'writeText', 'http:', //
        r'${ask.', //
        'https:', 'npm:', 'jsr:', 'esm.sh', 'eval', 'stdout', 'stderr',
      ]) {
        expect(code, isNot(contains(word)), reason: word);
      }
    });

    test('비밀 · 실제 값 0(키 · 토큰 · 프로젝트 주소 꼴)', () {
      for (final String text in <String>[
        source,
        _read('$_root/functions/tests/fake_supabase.mjs'),
        _read('$_root/functions/tests/viewer_pair_test.mjs'),
        _read('$_root/functions/tests/bridge.mjs'),
      ]) {
        expect(text, isNot(matches(RegExp(r'[a-z0-9]{20}\.supabase\.co'))));
        expect(text, isNot(matches(RegExp(r'eyJ[A-Za-z0-9_-]{16,}'))));
        expect(
          text,
          isNot(matches(RegExp(r'sb_(secret|publishable)_[A-Za-z0-9_-]{20,}'))),
        );
      }
    });

    test(
      '🔴 supabase/config.toml 을 두지 않는다(config push 가 공개 가입을 다시 켤 수 있다)',
      () {
        expect(File('$_root/config.toml').existsSync(), isFalse);
        expect(
          <String>[
            for (final FileSystemEntity e in Directory(_root).listSync())
              e.uri.pathSegments.lastWhere((String s) => s.isNotEmpty),
          ],
          <String>['functions'],
        );
      },
    );

    test('가장 오래 걸리는 길 < 뷰어가 기다리는 시간', () {
      int ms(String name) => int.parse(
        RegExp('const $name = ([0-9_]+);')
            .firstMatch(code)!
            .group(1)!
            .replaceAll('_', ''),
      );
      final int limit = ms('LIMIT_MS');
      final int delete = ms('DELETE_MS');
      final int budget = ms('BUDGET_MS');
      expect(limit, 10000, reason: '운영 폰 인증 상한과 같은 값');
      expect(budget, 15000);
      // 시작 시간 + 클레임 + 되읽기 + 지우기 + 되읽기 + 지우기(함수 시험이 실제로 이만큼 걸리는 길을 돈다).
      final Duration worst = Duration(
        milliseconds: budget + limit + 2 * (limit + delete),
      );
      expect(worst, const Duration(seconds: 55));
      final ViewerPairingClient client = ViewerPairingClient(
        http.Client(),
        ViewerAuthSession(http.Client(), FakeVault()),
      );
      expect(worst, lessThan(client.timeout));
    });

    test('형 표기가 없는 TypeScript 다(시험이 글자 그대로 올린다)', () {
      expect(source, startsWith('// @ts-nocheck'));
    });
  });

  group('함수 시험(node)', () {
    test('supabase/functions/tests/viewer_pair_test.mjs', () async {
      final ProcessResult r = await Process.run(
        'node',
        const <String>['--test', '$_root/functions/tests/viewer_pair_test.mjs'],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      final String out = '${r.stdout}${r.stderr}';
      expect(r.exitCode, 0, reason: out);
      final String? passed = RegExp(
        r'^(?:#|ℹ) pass (\d+)$',
        multiLine: true,
      ).firstMatch(out)?.group(1);
      expect(int.parse(passed ?? '0'), greaterThan(300), reason: out);
      expect(out, matches(RegExp(r'^(?:#|ℹ) fail 0$', multiLine: true)));
      expect(out, matches(RegExp(r'^(?:#|ℹ) skipped 0$', multiLine: true)));
    }, timeout: const Timeout(Duration(minutes: 5)));
  }, skip: _noNode);

  group('클라이언트 ↔ 함수 왕복(글자 그대로)', () {
    Map<String, Object?> last = <String, Object?>{};

    Future<(ViewerPairingResult, ViewerAuthSession)> pair(
      String scenario, {
      String? platform = 'ios',
    }) async {
      final http.Client client = MockClient((http.Request r) async {
        final Process p = await Process.start('node', const <String>[
          '$_root/functions/tests/bridge.mjs',
        ]);
        p.stdin.add(
          utf8.encode(
            jsonEncode(<String, Object?>{
              'scenario': scenario,
              'nonce': fakeTicket,
              'url': '${r.url}',
              'method': r.method,
              'headers': r.headers,
              'body': r.body,
            }),
          ),
        );
        await p.stdin.close();
        final Future<String> err = p.stderr.transform(utf8.decoder).join();
        final String out = await p.stdout.transform(utf8.decoder).join();
        expect(await p.exitCode, 0, reason: await err);
        last = jsonDecode(out) as Map<String, Object?>;
        return http.Response.bytes(
          utf8.encode(last['body']! as String),
          last['status']! as int,
          headers: (last['headers']! as Map<String, Object?>)
              .cast<String, String>(),
        );
      });
      final ViewerAuthSession session = ViewerAuthSession(client, FakeVault());
      return (
        await ViewerPairingClient(client, session).pair(
          projectUrl: fakeProjectUrl,
          publishableKey: fakePublicKey,
          ticketNonce: fakeTicket,
          label: '조회 아이폰',
          platform: platform,
        ),
        session,
      );
    }

    for (final String scenario in <String>['ok', 'lostClaim']) {
      test('$scenario = 페어링됨 · 서버의 기기 행 = 세션의 기기 id', () async {
        final (ViewerPairingResult r, ViewerAuthSession s) = await pair(
          scenario,
        );
        expect(r.outcome, ViewerPairingOutcome.paired);
        expect(last['devices'], <Object?>[
          <String, Object?>{
            'id': await s.deviceId(),
            'label': '조회 아이폰',
            'platform': 'ios',
          },
        ]);
        expect(last['users'], 1);
      });
    }

    test('플랫폼 없이도', () async {
      final (ViewerPairingResult r, _) = await pair('ok', platform: null);
      expect(r.outcome, ViewerPairingOutcome.paired);
    });

    const Map<String, (ViewerPairingOutcome, String)> refused =
        <String, (ViewerPairingOutcome, String)>{
          'used': (
            ViewerPairingOutcome.ticketInvalid,
            PairingRpcResultCodes.ticketInvalid,
          ),
          'expired': (
            ViewerPairingOutcome.ticketExpired,
            PairingRpcResultCodes.ticketExpired,
          ),
          'exists': (
            ViewerPairingOutcome.deviceNotEligible,
            PairingRpcResultCodes.deviceNotEligible,
          ),
        };
    refused.forEach((String scenario, (ViewerPairingOutcome, String) want) {
      test('$scenario = ${want.$2}', () async {
        final (ViewerPairingResult r, ViewerAuthSession s) = await pair(
          scenario,
        );
        expect(r.outcome, want.$1);
        expect(r.reasonCode, want.$2);
        expect(await s.endpoint(), isNull);
        expect(last['users'], 0);
      });
    });

    const Map<String, int> unjudged = <String, int>{
      'noGrant': 502,
      'noKeys': 500,
      'otherKey': 401,
    };
    unjudged.forEach((String scenario, int status) {
      test('$scenario = server · $status', () async {
        final (ViewerPairingResult r, _) = await pair(scenario);
        expect(r.outcome, ViewerPairingOutcome.server);
        expect(r.statusCode, status);
        expect(last['users'], 0);
      });
    });
  }, skip: _noNode);
}
