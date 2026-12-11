// C-83 계약 v1.51 묶음 — 운영 폰 «지금 실행 모드» · 뷰어 명령 막힘 문장 · 실행 모드 이름 · 월간 리포트 발행 알림 · o_08 머리 움직임 ·
// 라우트 조각 풀이 · 소비 규칙 문언 · 배치 D 리스 절 주석 — 01 §59
// (🆕 계약 v1.51 · 발주자 위임 2026-11-14 — 권고대로 · K484~K492 · 01 §8 미결 252 · 321 · 380 · 305 · 278 · 248 ⓒ · 13 §8 R350).
//
// 정의: 「운영 폰이 지금 어느 실행 모드로 도는지 = 배치 D 단일 행 `operator_run_mode`(모드 행 밖 · 리스 세대와 함께 · op_push 여섯째 표) ·
//        뷰어가 명령 버튼을 닫을 때 그릴 한 줄 = `ViewerCommandGateText` 다섯 · 실행 모드 이름 = `RunModeText`(엔진 · 뷰어 한 벌) ·
//        닫힌 달이 서는 날 알림 한 건 = `MONTHLY_REPORT_PUBLISHED`(S7-1) · `MONTHLY_REPORT_REVIEW_PENDING`(J-4 · 결과를 가린 리뷰가 남음) ·
//        o_08 머리가 두 번 연달아 움직임 = `GITHUB_HEAD_MOVING` · 라우트 조각 «풀 수 없음» = 퍼센트 꼴 틀림 ∪ UTF-8 아님 → 그대로」.
//   ① 판 · 표본(1.51.0 · 415 · 개정 1) ② 배치 D 표 · RLS ③ op_push 여섯째 표 · 열 ④ 명령 막힘 문장 ⑤ 실행 모드 이름
//   ⑥ 월간 리포트 알림 둘 ⑦ GitHub 머리 움직임 ⑧ 라우트 조각 풀이 ⑨ 원천 주석 · 정정(소비 규칙 · 리스 절 · 판 이력).
// 🔴 이 판 = 계약 + 엔진 · data_sync · 운영 앱 한 PR — 뷰어 조립(버튼 열기 · 실행 모드 읽기) = 다음 카드(R351 뷰어 lib 0줄).

import 'dart:convert';
import 'dart:io';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';

import 'c00_support.dart';

Map<String, Object?> _env(String path) =>
    jsonDecode(readFixture(path)) as Map<String, Object?>;

List<Map<String, Object?>> _rows(String path) =>
    (_env(path)['rows']! as List).cast<Map<String, Object?>>();

String _lib(String rel) => File('${libDir.path}/src/$rel').readAsStringSync();

String _batchD() =>
    File('${ddlDir.path}/batch_d_supabase.sql').readAsStringSync();

/// 사람 글자에 새면 안 되는 것 — 코드 · 표 · 열 이름 · 영문 모드 글자 · 숫자.
final List<RegExp> _leak = <RegExp>[
  RegExp('[A-Z]{2,}_[A-Z]'),
  RegExp('operator_run_mode|run_mode|lease_epoch|op_push'),
  RegExp('LIVE|SIM_INTERNAL|SIM_BROKER'),
  RegExp('[0-9]'),
];

void main() {
  group('C-83 계약 v1.51 묶음 (01 §59)', () {
    // 🔵 v1.52(01 §60) — 판 글자 · 수 고정 = 최신 창 시험(C-84 ①)만.
    test(
      'C-83 ① 판 · 표본 — 1.51.0 이상 · 415 이상(개정 1 · 나머지 버전 줄만) · 봉투 판 = 계약 판',
      () {
        expect(contractVersion.compareTo('1.51.0'), greaterThanOrEqualTo(0));
        expect(FixturePaths.all.length, greaterThanOrEqualTo(415));
        expect(allFixtureFilesOnDisk(), hasLength(FixturePaths.all.length));
        for (final String path in FixturePaths.all) {
          final Map<String, Object?> meta =
              _env(path)['meta']! as Map<String, Object?>;
          expect(meta['contract_version'], contractVersion, reason: path);
        }
      },
    );

    test('C-83 ② 배치 D `operator_run_mode` — 한 행(id = 1) · 실행 모드 3값 check · 리스 세대 필수 · RLS · 읽기 정책 = K311', () {
      final String ddl = _batchD();
      final RegExp table = RegExp(
        r'create table if not exists operator_run_mode \(([\s\S]*?)\n\);',
      );
      final Match? m = table.firstMatch(ddl);
      expect(m, isNotNull);
      final String body = m!.group(1)!;
      final List<String> cols = <String>[
        for (final String line in body.split('\n'))
          if (line.trim().isNotEmpty) line.trim().split(RegExp(r'\s+')).first,
      ];
      expect(cols, OperatorRunModeColumns.all);
      expect(body, contains('primary key default 1 check (id = 1)'));
      expect(
        body,
        contains("check (run_mode in ('LIVE','SIM_INTERNAL','SIM_BROKER'))"),
      );
      expect(<String>{
        'LIVE',
        'SIM_INTERNAL',
        'SIM_BROKER',
      }, RunMode.values.map((RunMode r) => r.wire).toSet());
      expect(body, contains('lease_epoch bigint not null'));
      expect(body, contains('updated_at  timestamptz not null default now()'));
      expect(
        ddl,
        contains('alter table operator_run_mode enable row level security;'),
      );
      expect(
        ddl,
        contains(
          'create policy operator_run_mode_select on operator_run_mode for select to authenticated\n'
          '  using (${ReadModelRls.selectUsing});',
        ),
      );
      // 클라이언트 쓰기 정책 0 — 쓰기 = op_push(security definer)만.
      expect(
        RegExp(
          r'create policy \w+ on operator_run_mode for (insert|update|delete|all)',
        ).hasMatch(ddl),
        isFalse,
      );
    });

    test('C-83 ③ op_push 여섯째 표 = `operator_run_mode`(덮음) · 엔진 push 행 = 실행 모드 한 칸 · 나머지 셋 = 서버', () {
      expect(OpsPushTables.operatorRunMode, 'operator_run_mode');
      expect(OpsPushTables.all, hasLength(6));
      expect(OpsPushTables.all.last, OpsPushTables.operatorRunMode);
      expect(OpsPushTables.all.toSet(), hasLength(6));
      expect(OperatorRunModeColumns.all, <String>[
        'id',
        'run_mode',
        'lease_epoch',
        'updated_at',
      ]);
      final String rpc = _lib('schema/supabase_rpc.dart');
      expect(rpc, contains('abstract final class OperatorRunModeColumns'));
      expect(rpc, contains('엔진 push 행의 유일한 키'));
    });

    test('C-83 ④ 명령 막힘 문장 `ViewerCommandGateText` 다섯 — 등급 · 글자 서로 다름 · 코드 · 표 이름 · 숫자 0', () {
      expect(ViewerCommandGateText.all, <ViewerGateNotice>[
        ViewerCommandGateText.runModeNotPushed,
        ViewerCommandGateText.runModeStale,
        ViewerCommandGateText.otherRunMode,
        ViewerCommandGateText.runModeUnreachable,
        ViewerCommandGateText.serverNotReady,
      ]);
      expect(
        ViewerCommandGateText.all.map((ViewerGateNotice n) => n.level).toList(),
        <UiLevel>[
          UiLevel.info,
          UiLevel.watch,
          UiLevel.watch,
          UiLevel.watch,
          UiLevel.act,
        ],
      );
      final Set<String> lines = ViewerCommandGateText.all
          .map((ViewerGateNotice n) => n.headline)
          .toSet();
      expect(lines, hasLength(5));
      // 게이트 글자(v1.50)와 겹치지 않는다 — 본문 막힘 ≠ 명령 막힘.
      for (final ViewerGateNotice g in ViewerGateText.all) {
        expect(lines, isNot(contains(g.headline)));
      }
      for (final String line in lines) {
        expect(line.trim(), line);
        expect(line, endsWith('.'));
        for (final RegExp bad in _leak) {
          expect(bad.hasMatch(line), isFalse, reason: '$line ~ $bad');
        }
      }
    });

    test('C-83 ⑤ 실행 모드 이름 `RunModeText` — 3값 하나씩 · 서로 다름 · 영문 모드 글자 0', () {
      final List<String> names = <String>[
        for (final RunMode m in RunMode.values) RunModeText.nameOf(m),
      ];
      expect(names.toSet(), hasLength(RunMode.values.length));
      expect(RunModeText.nameOf(RunMode.live), RunModeText.live);
      expect(RunModeText.nameOf(RunMode.simInternal), RunModeText.simInternal);
      expect(RunModeText.nameOf(RunMode.simBroker), RunModeText.simBroker);
      expect(RunModeText.live, '실전');
      for (final String n in <String>[
        ...names,
        RunModeText.operatorFieldLabel,
      ]) {
        expect(RegExp('LIVE|SIM_|_').hasMatch(n), isFalse, reason: n);
      }
      // 모의 둘은 «모의»로 시작 — 실전과 한눈에 갈린다.
      expect(RunModeText.simInternal, startsWith('모의'));
      expect(RunModeText.simBroker, startsWith('모의'));
    });

    test('C-83 ⑥ 월간 리포트 알림 둘 — 묶음 `monthlyReport` · 전량 42 · 사전 `alert_code` 에 든다 · 다른 축과 겹치지 않음', () {
      expect(AlertCodes.monthlyReportPublished, 'MONTHLY_REPORT_PUBLISHED');
      expect(
        AlertCodes.monthlyReportReviewPending,
        'MONTHLY_REPORT_REVIEW_PENDING',
      );
      expect(AlertCodes.monthlyReport, <String>{
        AlertCodes.monthlyReportPublished,
        AlertCodes.monthlyReportReviewPending,
      });
      // 🔵 v1.52(01 §60) — 전량 고정 = 최신 창 시험(C-84 ④ · 45).
      expect(AlertCodes.values.length, greaterThanOrEqualTo(42));
      expect(AlertCodes.values, containsAll(AlertCodes.monthlyReport));
      for (final String c in AlertCodes.monthlyReport) {
        expect(ContractCodes.byDomain['alert_code'], contains(c));
        expect(ContractCodes.domainsOf(c), <String>{'alert_code'}, reason: c);
      }
      final String src = _lib('labels/alert_codes.dart');
      expect(src, contains('01 §59'));
    });

    test(
      'C-83 ⑦ o_08 머리 움직임 `GITHUB_HEAD_MOVING` — 사전 10 · 표본 16째 줄(WATCH · 재시도)',
      () {
        expect(GithubArchiveResultCodes.headMoving, 'GITHUB_HEAD_MOVING');
        expect(GithubArchiveResultCodes.values, hasLength(10));
        expect(
          ContractCodes.byDomain['github_archive_result'],
          GithubArchiveResultCodes.values,
        );
        expect(
          ContractCodes.domainsOf(GithubArchiveResultCodes.headMoving),
          <String>{'github_archive_result'},
        );
        final List<Map<String, Object?>> rows = _rows(
          FixturePaths.m8OnboardingGithubResults,
        );
        expect(rows, hasLength(16));
        final Map<String, Object?> r = rows.last;
        expect(r['action_run_id'], 'ar_gh_16');
        expect(r['reason_code'], GithubArchiveResultCodes.headMoving);
        expect(r['level'], 'WATCH');
        expect(r['retryable'], isTrue);
        expect(r['handoff_route'], isNull);
        expect(r['headline'], isNot(contains('서버')));
        expect(
          rows.where(
            (Map<String, Object?> x) =>
                x['reason_code'] == GithubArchiveResultCodes.headMoving,
          ),
          hasLength(1),
        );
      },
    );

    test('C-83 ⑧ 라우트 조각 풀이 — 퍼센트 꼴 틀림 · UTF-8 아님 둘 다 원문 그대로(던지지 않는다)', () {
      for (final String raw in <String>[
        '%FF',
        '%E3%81',
        'D-%C3%28',
        '50%',
        '%',
      ]) {
        expect(routeParamKeyOf(raw), raw, reason: raw);
      }
      expect(routeParamKeyOf('%E3%81%82'), 'あ');
      expect(routeParamKeyOf('RB%2326'), 'RB#26');
      expect(routeParamKeyOf('R%2523'), 'R%23', reason: '한 번만 푼다');
      final String src = _lib('navigation/app_links.dart');
      expect(src, contains('on FormatException'));
    });

    test('C-83 ⑨ 원천 주석 · 정정 — 소비 규칙(248 ⓒ) · 배치 D 리스 절(380) · 판 이력', () {
      for (final String rel in <String>[
        'commands/command_context.dart',
        'labels/command_codes.dart',
      ]) {
        final String s = _lib(rel);
        expect(s, contains('01 §59'), reason: rel);
        expect(s, contains('뷰어 4종'), reason: rel);
        expect(s, contains('보류 0'), reason: rel);
        expect(s, contains('예외 없이 거부'), reason: rel);
        expect(s, contains('X7'), reason: rel);
      }
      // 옛 문언(«다르면 거부하지 않고 staleContext» 를 모든 명령에 거는 꼴)이 남지 않는다.
      expect(
        _lib('commands/command_context.dart'),
        isNot(contains('소비 시점 런타임과 다르면 **거부하지 않고')),
      );
      final String ddl = _batchD();
      expect(
        ddl,
        contains('claim/renew/revoke/device_retire 네 RPC 는 security definer'),
      );
      expect(ddl, contains('본문(SQL) = data_sync `sql/supabase_lease_rpc.sql`'));
      expect(
        ddl,
        isNot(contains('\n--    본문(SQL)은 E11k-e 부트스트랩 묶음이 이 자리에 넣는다')),
      );
      final String ver = _lib('contract_version.dart');
      expect(ver, contains("'1.51.0'"));
      expect(ver, contains('01 §59'));
      expect(ver, contains('operator_run_mode'));
      expect(ver, contains('MONTHLY_REPORT_PUBLISHED'));
      expect(ver, contains('GITHUB_HEAD_MOVING'));
    });
  });
}
