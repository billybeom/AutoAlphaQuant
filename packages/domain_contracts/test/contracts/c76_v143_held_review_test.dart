// C-76 보관 명령 확정의 조건 · M5-13 글자 — 01 §52
// (🆕 계약 v1.43 · 발주자 위임 2026-11-14 — 권고대로 · K380~ · 01 §8 미결 258 · 259 · 260 발주자 결정 · 13 §8 R286).
//
// 정의: 「보관 명령 일괄 확정은 묶음 전부를 다시 처리할 수 있을 때만 — 원문 = 기기 로컬 내구 큐 ⓐ(새 저장 0 · 원장은 지문만) · 아니면
//        `HELD_REVIEW_NOT_REPLAYABLE`(쓰기 0) · 생체는 맨 끝 · 다시 건넨 실사가 이미 있으면 `SELF_REPORT_ALREADY_AUDITED` · 자가 보고
//        차이는 다음 실사로만 닫힌다 · 🔴 이 판은 여는 것 0」.
//   ① 판 · 표본 ② 생체 목적 ③ 거부 사전 ④ 실사 중복 거부 ⑤ 막힘 표본 ⑥ 새 저장 0 ⑦ 자가 보고 행 글자 ⑧ 실사 링크 달 ⑨ 여는 것 0.

import 'dart:convert';
import 'dart:io';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';

import 'c00_support.dart';

Map<String, Object?> _env(String path) =>
    jsonDecode(readFixture(path)) as Map<String, Object?>;

List<Map<String, Object?>> _rows(String path) =>
    (_env(path)['rows']! as List).cast<Map<String, Object?>>();

SelfAuditResolveVm _vm(String path) =>
    SelfAuditResolveVm.fromJson(_rows(path).single);

/// 주석(`-- …` 줄 끝까지)을 뺀 DDL.
String _ddl(String name) =>
    File('${ddlDir.path}/$name')
        .readAsStringSync()
        .replaceAll(RegExp(r'--[^\n]*'), '');

/// 표본 어디에 있든 `pair` 가 자가 보고인 행(깊이 무관).
List<Map<String, Object?>> _selfReportRows(Object? node) => switch (node) {
  final Map<String, Object?> m => <Map<String, Object?>>[
    if (m['pair'] == 'CANON_SELF_REPORT' && m.containsKey('route_label')) m,
    for (final Object? v in m.values) ..._selfReportRows(v),
  ],
  final List<Object?> l => <Map<String, Object?>>[
    for (final Object? v in l) ..._selfReportRows(v),
  ],
  _ => const <Map<String, Object?>>[],
};

Iterable<File> _dartIn(String rel) =>
    Directory('${repoRoot.path}/$rel')
        .listSync(recursive: true)
        .whereType<File>()
        .where((File f) => f.path.endsWith('.dart'));

void main() {
  group('C-76 보관 명령 확정의 조건 (01 §52)', () {
    // 🔵 v1.45(01 §53) — 판 글자 · 수 고정 = 최신 창 시험(C-77 ①)만 · 여기는 «1.43.0 이상 · 403 이상 · 봉투 판 = 계약 판».
    test('C-76 ① 판 · 표본 — 1.43.0 이상 · 403 이상(신설 1) · 봉투 판 = 계약 판', () {
      expect(contractVersion, isNot(anyOf('1.41.0', '1.42.0')));
      expect(FixturePaths.all.length, greaterThanOrEqualTo(403));
      expect(allFixtureFilesOnDisk().length, FixturePaths.all.length);
      expect(
        FixturePaths.all,
        contains(FixturePaths.m5SelfAuditResolveHeldNotReplayable),
      );
      for (final String path in FixturePaths.all) {
        final Map<String, Object?> meta =
            _env(path)['meta']! as Map<String, Object?>;
        expect(meta['contract_version'], contractVersion, reason: path);
      }
    });

    test(
      'C-76 ② 생체 목적 — 다섯째 = 보관 확정 · 글자 = 무엇을 확정하는지 · 주문 · 금액 · 수치 · 서약 글자 0',
      () {
        // 🆕 v1.50(01 §58 K474) — 여섯째 `viewerPairing` 이 뒤에 붙었다: «다섯째 = 보관 확정» 만 고정(뒤에 더함만).
        expect(BiometricPurpose.values.length, greaterThanOrEqualTo(5));
        expect(
          BiometricPurpose.values[4],
          BiometricPurpose.heldCommandsConfirm,
        );
        expect(
          BiometricPurpose.heldCommandsConfirm.wire,
          SafetyActionId.heldCommandsConfirm.wire,
        );
        final BiometricPrompt b = BiometricPromptText.of(
          BiometricPurpose.heldCommandsConfirm,
        );
        expect(b.title, '보관된 요청 확정');
        expect(b.subtitle, '장부를 점검하는 동안 보관해 둔 기록 요청을 확정해 다시 처리합니다.');
        expect(
          '${b.title}${b.subtitle}',
          isNot(matches(RegExp(r'\d|서약|계좌|원을|주문'))),
        );
      },
    );

    test(
      'C-76 ③ 거부 사전 — +1 · 결과 표본 = 사전 전량 · 다시 가능 = STALE 만 · 쓰지 않았다고 말한다',
      () {
        expect(HeldReviewResultCodes.values, hasLength(4));
        expect(
          HeldReviewResultCodes.notReplayable,
          'HELD_REVIEW_NOT_REPLAYABLE',
        );
        final SafetyActionResult r = _rows(FixturePaths.m5HeldReviewResults)
            .map(SafetyActionResult.fromJson)
            .singleWhere(
              (SafetyActionResult r) =>
                  r.reasonCode == HeldReviewResultCodes.notReplayable,
            );
        expect((r.level, r.retryable), (UiLevel.blocked, false));
        expect(r.headline, contains('확정하지 않았습니다'));
        expect(r.headline, contains('보관된 요청은 그대로 남습니다'));
      },
    );

    test('C-76 ④ 다시 건넨 실사의 중복 거부 — 사전 · 도메인 · 다른 코드와 겹침 0', () {
      expect(
        AdviceRejectCodes.selfReportAlreadyAudited,
        'SELF_REPORT_ALREADY_AUDITED',
      );
      expect(AdviceRejectCodes.values, hasLength(19));
      expect(
        ContractCodes.byDomain['advice_reject'],
        contains(AdviceRejectCodes.selfReportAlreadyAudited),
      );
      expect(
        AdviceRejectCodes.selfReportAlreadyAudited,
        isNot(AdviceRejectCodes.selfReportOutsideSession),
      );
    });

    test(
      'C-76 ⑤ 막힘 표본 — 확정 null · 막힘 문장 · 보관 2 · 원문 없는 행은 초안 · 처리를 지어내지 않는다',
      () {
        final SelfAuditResolveVm v = _vm(
          FixturePaths.m5SelfAuditResolveHeldNotReplayable,
        );
        expect(v.confirmHeld, isNull);
        expect(v.heldBlockedText, contains('다시 처리할 수 있는지 확인되지 않은 명령'));
        expect(v.heldBlockedText, contains('보관된 요청은 그대로 남습니다'));
        expect(v.heldBlockedText, isNot(contains('장부 점검')));
        expect(v.heldCommands, hasLength(2));
        expect(v.heldEmptyLabel, isNull);
        expect(v.headline, isNot(contains('장부 점검')));
        expect(
          v.heldCommands.last.summaryText,
          '요청의 원래 내용은 장부에 없고, 접수했다는 기록만 남아 있습니다',
        );
        for (final HeldCommandRow h in v.heldCommands) {
          expect(
            h.summaryText,
            isNot(matches(RegExp('초안|처리됩니다|처리합니다|잔고|계좌번호'))),
          );
        }
      },
    );

    test(
      'C-76 ⑥ 새 저장 0 — `command_inbox` = 지문만(원문 칸 0) · 큐 ⓐ 조문 = 코드 주석에 있다',
      () {
        final RegExpMatch? m = RegExp(
          r'CREATE TABLE IF NOT EXISTS command_inbox \(([\s\S]*?)\n\);',
        ).firstMatch(_ddl('batch_b_plan_command.sql'));
        expect(m, isNotNull);
        final Set<String> cols = <String>{
          for (final String line in m!.group(1)!.split('\n'))
            ?RegExp(r'^\s{4}([a-z_]+)\s+(TEXT|INTEGER|REAL|BLOB)')
                .firstMatch(line)
                ?.group(1),
        };
        expect(cols, contains('payload_digest'));
        expect(
          cols.where((String c) => c != 'payload_digest'),
          everyElement(isNot(matches(RegExp('payload|wire|body|raw')))),
        );
        final String src = File(
          '${libDir.path}/src/commands/safety_actions.dart',
        ).readAsStringSync();
        expect(src, contains('기기 로컬 내구 큐 ⓐ'));
        expect(src, contains('HELD_REVIEW_NOT_REPLAYABLE'));
        expect(src, contains('지문이 보관 행과 다르면 처리하지 않는다'));
      },
    );

    test('C-76 ⑦ 자가 보고 행 — 전 표본에서 «다음 실사로 해소» · 조치 = «실사 결과 보기» 또는 없음 · «다시 실사하기» 0', () {
      int rows = 0;
      for (final String path in FixturePaths.all) {
        for (final Map<String, Object?> r in _selfReportRows(_env(path))) {
          rows++;
          expect(r['route_label'], '다음 잔고 점검으로 해결', reason: path);
          final Object? link = r['action_link'];
          expect(
            link is Map<String, Object?> ? link['label'] : '잔고 점검 결과 보기',
            '잔고 점검 결과 보기',
            reason: path,
          );
        }
        expect(readFixture(path), isNot(contains('다시 실사하기')), reason: path);
        expect(readFixture(path), isNot(contains('다시 실사로')), reason: path);
      }
      expect(rows, 4);
    });

    test(
      'C-76 ⑧ 실사 링크 — 달 = 플래그가 선 달 이후 · 이미 마친 달(차이 행의 달)로 보내지 않는다 · 글자 = 별칭',
      () {
        final SelfAuditResolveVm v = _vm(FixturePaths.m5SelfAuditResolveOpen);
        expect(v.flagLine, contains('09-01'));
        expect(
          v.auditLinks.map((LinkAction l) => (l.label, l.deepLink)),
          <(String, String)>[
            ('일반 계좌 잔고 점검 하기', 'aaq://ledger/self-report/2026-09/일반'),
            ('연금저축 계좌 잔고 점검 하기', 'aaq://ledger/self-report/2026-09/연금저축'),
          ],
        );
        final Set<String> done = <String>{
          for (final LedgerDiffRow d in v.diffs) d.actionLink!.deepLink,
        };
        for (final LinkAction l in v.auditLinks) {
          expect(done, isNot(contains(l.deepLink)));
        }
        expect(v.counterLines.last, contains('일반 계좌'));
      },
    );

    // 🔴 확정을 여는 카드(01 §8 미결 267)가 이 시험을 고친다 — 큐 ⓐ 연결 · 다시 처리 판정 · 생체 배선이 다 선 뒤에만.
    test('C-76 ⑨ 여는 것 0 — 앱이 확정 트랜잭션을 부르지 않는다 · 상수 거짓 · 화면은 사전 · 목적을 모른다', () {
      bool flag = false;
      int files = 0;
      for (final File f in _dartIn('apps/app_operator_android/lib')) {
        files++;
        final String s = f.readAsStringSync();
        expect(s, isNot(contains('.confirmHeld(')), reason: f.path);
        expect(
          s,
          isNot(contains('BiometricPurpose.heldCommandsConfirm')),
          reason: f.path,
        );
        flag = flag || s.contains('const bool kHeldConfirmReady = false;');
      }
      expect(files, greaterThan(20));
      expect(flag, isTrue);
      int ui = 0;
      for (final File f in _dartIn('packages')) {
        final String path = f.path.replaceAll(r'\', '/');
        final bool screen = RegExp(r'/packages/ui_[a-z]+/lib/').hasMatch(path);
        if (!screen) continue;
        ui++;
        final String s = f.readAsStringSync();
        expect(s, isNot(contains('HeldReviewResultCodes')), reason: path);
        expect(s, isNot(contains('BiometricPurpose')), reason: path);
      }
      expect(ui, greaterThan(20));
    });
  });
}
