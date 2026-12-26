// C-95 계약 v1.63 — 실제와 다르게 말하던 화면 글 — 01 §71
// (🆕 계약 v1.63 · 발주자 위임 2026-11-14 — 권고대로 · K556~ · 01 §8 미결 505 · 509 · 541 ⓐ · 553 · 557 · 13 §8 R425).
//
// 정의: 「화면은 앱이 실제로 하는 일만 말한다 — 지우지 않은 것을 지웠다고, 내보내지 않은 것을 보관했다고, 아직 없는 값을 읽기 실패라고 하지 않는다」.
//   ① 판 · 표본(1.63.0 이상 · 427 이상 · 신설 1) ② 5단계 표본 글(옛 글 0 · 저장값 그대로) ③ «아직 값이 없음» 예외(글을 그대로 든다)
//   ④ 계획의 계좌 줄 = 별칭 + 표시 이름(없어도 읽힌다) · A 몫 = ISA · 제안 글 둘 ⑤ 원천 주석 · 판 이력.
// 🔴 이 판 = 계약 + core · data_sync 글 + ui_analytics · 운영 앱 한 PR — 창구 · 라우트 · 코드 사전 · 뷰어 · DDL 실행문 0줄.

import 'dart:convert';
import 'dart:io';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';

import 'c00_support.dart';

Map<String, Object?> _env(String path) =>
    jsonDecode(readFixture(path)) as Map<String, Object?>;

String _lib(String rel) => File('${libDir.path}/src/$rel').readAsStringSync();

/// JSON 안의 모든 객체.
Iterable<Map<String, Object?>> _maps(Object? v) sync* {
  if (v is Map<String, Object?>) {
    yield v;
    yield* v.values.expand(_maps);
  }
  if (v is List<Object?>) yield* v.expand(_maps);
}

void main() {
  group('C-95 계약 v1.63 (01 §71)', () {
    // 🔵 v1.64(01 §72) — 판 글자 · 수 고정 = 최신 창 시험(C-96 ①)만.
    test('C-95 ① 판 · 표본 — 1.63.0 이상 · 427 이상(신설 1) · 봉투 판 = 계약 판', () {
      expect(contractVersion.compareTo('1.63.0'), greaterThanOrEqualTo(0));
      expect(FixturePaths.all.length, greaterThanOrEqualTo(427));
      expect(allFixtureFilesOnDisk(), hasLength(FixturePaths.all.length));
      for (final String path in FixturePaths.all) {
        final Map<String, Object?> meta =
            _env(path)['meta']! as Map<String, Object?>;
        expect(meta['contract_version'], contractVersion, reason: path);
      }
    });

    test(
      'C-95 ② 🔴 실전 전환 5단계 — 어느 쪽을 골라도 폰에 남는다고 말한다 · 저장값 = KEEP · DISCARD 그대로',
      () {
        int steps = 0;
        final Map<String, String> labels = <String, String>{};
        for (final String path in FixturePaths.all) {
          final String raw = readFixture(path);
          for (final String old in <String>[
            '앱 밖에 파일로 보관',
            '모의 기록 지우기',
            '보관할지 지울지',
          ]) {
            expect(raw, isNot(contains(old)), reason: path);
          }
          for (final Map<String, Object?> m in _maps(jsonDecode(raw))) {
            if (m['step_id'] == SimToAutoStepIds.simLedger) {
              steps++;
              expect(
                m['why_line'],
                contains('어느 쪽을 골라도 이 폰에 남고'),
                reason: path,
              );
              expect(
                m['state_label'],
                isIn(<String>['고르기 전', '모의 기록을 이 폰에 남겨 둡니다']),
              );
            }
            // 결과 표본(`action_results`)의 행은 인자가 없다 — 단추만 센다.
            if ((m['id'], m['args'])
                case (final String id, {'fate': final String fate})
                when id == SettingsActionId.handoverSimLedgerFate.wire) {
              labels[fate] = m['label']! as String;
            }
          }
        }
        expect(steps, 16);
        expect(labels, <String, String>{
          'KEEP': '(합성) 이 폰에 남겨 두기',
          'DISCARD': '(합성) 지우기로 표시해 두기',
        });
      },
    );

    test('C-95 ③ «아직 값이 없음» = 예외 하나 · 글을 그대로 든다', () {
      const NotYetAvailable e = NotYetAvailable('아직 값이 없습니다.');
      expect(e, isA<Exception>());
      expect(e, isNot(isA<Error>()));
      expect(e.text, '아직 값이 없습니다.');
      expect('$e', contains(e.text));
    });

    test(
      'C-95 ④ 계획의 계좌 줄 = 별칭 + 표시 이름 · A 몫 = ISA · 이름이 없는 옛 계획도 읽힌다 · 제안 글 둘',
      () {
        const Map<String, String> labels = <String, String>{
          'ISA': 'ISA',
          '연금저축': '연금저축',
          '일반': '일반 위탁',
        };
        int rows = 0;
        final List<String?> suggestions = <String?>[];
        for (final String path in <String>[
          FixturePaths.m7M7DepositPlanDefault,
          FixturePaths.m7M7DepositPlanExpired,
          FixturePaths.m7M7DepositPlanFunding,
          FixturePaths.m7M7DepositPlanLimit,
          FixturePaths.m7DepositPlanLimitIsa,
          FixturePaths.m7M7RebalancePreviewDefault,
        ]) {
          final Map<String, Object?> row =
              (_env(path)['rows']! as List<Object?>).single!
                  as Map<String, Object?>;
          final DepositPlan? plan = row['plan'] == null
              ? null
              : DepositPreviewResult.fromJson(row).plan;
          final List<OrderDraft> drafts =
              plan?.orderDrafts ??
              RebalancePreviewResult.fromJson(row).preview!.orderDrafts;
          for (final (SleeveId sleeve, String? alias, String? label)
              in <(SleeveId, String?, String?)>[
                for (final SleeveAllocation a
                    in plan?.allocations ?? const <SleeveAllocation>[])
                  (a.sleeve, a.accountAlias, a.accountLabel),
                for (final OrderDraft o in drafts)
                  (o.sleeve, o.accountAlias, o.accountLabel),
              ]) {
            rows++;
            expect(label, labels[alias], reason: '$path $sleeve $alias');
            expect(alias == 'ISA', sleeve == SleeveId.a, reason: path);
          }
          if (plan case final DepositPlan p) {
            suggestions.add(p.pensionLimit?.suggestionText);
            // 이 칸이 없던 때 저장한 계획 — 읽히고 이름만 비어 있다.
            final Map<String, Object?> old = p.toJson();
            for (final String list in <String>['allocations', 'order_drafts']) {
              for (final Object? r in old[list]! as List<Object?>) {
                (r! as Map<String, Object?>).remove('account_label');
              }
            }
            final DepositPlan back = DepositPlan.fromJson(old);
            expect(<String?>[
              for (final SleeveAllocation a in back.allocations) a.accountLabel,
              for (final OrderDraft o in back.orderDrafts) o.accountLabel,
            ], everyElement(isNull));
            expect(
              back.allocations.map((SleeveAllocation a) => a.accountAlias),
              p.allocations.map((SleeveAllocation a) => a.accountAlias),
            );
          }
        }
        expect(rows, 26);
        expect(suggestions.nonNulls, <String>[
          '이번 입금액은 ISA와 일반 계좌에 나누어 넣는 것을 제안합니다.',
          '이번 입금액은 ISA에 넣는 것을 제안합니다.',
        ]);
      },
    );

    test('C-95 ⑤ 원천 주석 · 판 이력 — 1.63.0 · 01 §71 · 생성 도구 · 앞 판 그대로', () {
      final String ver = _lib('contract_version.dart');
      expect(ver, contains("'1.63.0'"));
      expect(ver, contains('01 §71'));
      expect(ver, contains('gen_v163_screen_words_fixtures.py'));
      expect(ver, contains("'1.62.0'"));
    });
  });
}
