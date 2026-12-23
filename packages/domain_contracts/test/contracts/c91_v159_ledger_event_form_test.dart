// C-91 계약 v1.59 — `L-4` 입출금 · 분배금 기록 — 01 §67
// (🆕 계약 v1.59 · 발주자 «495 진행» 2026-12-23 · 세부 = 발주자 위임 2026-11-14 — 권고대로 · 13 §8 R393 · 01 §8 미결 495).
//
// 정의: 「매매가 아닌데 원장의 현금을 바꾸는 사실(출금 · 분배금 · 원천징수 · 그 무효)을 적는 자리가 하나 있다. 화면은 사람이 친 원문을
//        «화면 제출» 로 보내고, 날짜 · 글자 · 칸의 유무 · 무효할 수 있는 줄은 엔진이 정한다」.
//   ① 판 · 표본(1.59.0 · 425 · 신설 4 · 개정 0) ② 라우트 · 창구 ③ 제출 왕복 · 기본값(빈칸은 0 이 아니다) ④ 종류 셋 — 입금 · 기업행위 없음 ·
//   칸의 유무 = 라벨 ⑤ 날짜 — 최근 것부터 · 겹침 0 · 막히면 0 ⑥ 최근 기록 — 무효 버튼과 확인 문장은 짝 · 무효된 줄 · 막힌 화면에는 없다
//   ⑦ 접수증 — 되묻기는 중복 의심 하나 · 보류 = 사유 코드 없음 · 글자 규칙 ⑧ 원천 주석 · 판 이력.
// 🔴 이 판 = 계약 + core · data_sync · read_model_client · ui_journal · ui_shell · 운영 앱 한 PR — 코드 사전 · 동작 id · DDL · 뷰어 화면 0줄.

import 'dart:convert';
import 'dart:io';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:domain_contracts/testing.dart';
import 'package:test/test.dart';

import 'c00_support.dart';

Map<String, Object?> _env(String path) =>
    jsonDecode(readFixture(path)) as Map<String, Object?>;

List<Map<String, Object?>> _rows(String path) =>
    (_env(path)['rows']! as List<Object?>).cast<Map<String, Object?>>();

LedgerEventFormVm _form(String path) =>
    LedgerEventFormVm.fromJson(_rows(path).single);

String _lib(String rel) => File('${libDir.path}/src/$rel').readAsStringSync();

const List<String> _forms = <String>[
  FixturePaths.m6LedgerEventForm,
  FixturePaths.m6LedgerEventFormEmpty,
  FixturePaths.m6LedgerEventFormBlocked,
];

void main() {
  group('C-91 계약 v1.59 (01 §67)', () {
    test('C-91 ① 판 · 표본 — 1.59.0 이상 · 425 이상(신설 4 · 개정 0 · 나머지 버전 줄만) · 봉투 판 = 계약 판', () {
      expect(contractVersion.compareTo('1.59.0'), greaterThanOrEqualTo(0));
      expect(FixturePaths.all.length, greaterThanOrEqualTo(425));
      expect(allFixtureFilesOnDisk(), hasLength(FixturePaths.all.length));
      for (final String path in FixturePaths.all) {
        final Map<String, Object?> meta =
            _env(path)['meta']! as Map<String, Object?>;
        expect(meta['contract_version'], contractVersion, reason: path);
      }
    });

    test('C-91 ② 라우트 · 창구 — 파라미터 0 · 등록 · 받침대는 값을 지어내지 않는다', () {
      expect(AppRoutes.ledgerEvent, 'aaq://ledger/event');
      expect(AppRoutes.ledgerEvent, isNot(contains('{')));
      expect(AppRoutes.isRegistered(AppRoutes.ledgerEvent), isTrue);
      expect(
        () => UnimplementedLedgerEventRepository().watchLedgerEventForm(),
        throwsUnimplementedError,
      );
      expect(
        () => UnimplementedCommandApi().recordLedgerEvent(
          const LedgerEventSubmission(kind: LedgerEventKind.withdrawal),
        ),
        throwsUnimplementedError,
      );
    });

    test('C-91 ③ 제출 왕복 · 기본값 — 빈칸은 0 이 아니라 빈 글자 · 고르지 않은 값은 null', () {
      const LedgerEventSubmission bare = LedgerEventSubmission(
        kind: LedgerEventKind.taxWithheld,
      );
      expect(bare.effectiveDate, isNull);
      expect(bare.accountAlias, isNull);
      expect(bare.symbol, isNull);
      expect(bare.voidsEventId, isNull);
      expect(
        <String>[bare.amountText, bare.taxText, bare.noteText],
        <String>['', '', ''],
      );
      expect(bare.retryCodes, isEmpty);
      final LedgerEventSubmission full = LedgerEventSubmission(
        kind: LedgerEventKind.distribution,
        effectiveDate: TradeDate('2026-12-22'),
        accountAlias: '일반',
        symbol: '0085P0',
        amountText: '12,345',
        taxText: '0',
        noteText: '12월 분배금',
        retryCodes: const <String>['DUPLICATE_ACK'],
      );
      for (final LedgerEventSubmission s in <LedgerEventSubmission>[
        bare,
        full,
        const LedgerEventSubmission(
          kind: LedgerEventKind.withdrawal,
          voidsEventId: 'LE-0000000000000002',
        ),
      ]) {
        final Object? json = jsonDecode(jsonEncode(s.toJson()));
        expect(
          LedgerEventSubmission.fromJson(json! as Map<String, dynamic>),
          s,
        );
      }
      expect(full.toJson()['effective_date'], '2026-12-22');
      expect(full.toJson()['kind'], 'DISTRIBUTION');
    });

    test('C-91 ④ 종류 — 출금 · 분배금 · 원천징수 셋 · 종목 · 세금 칸은 분배금만', () {
      for (final String path in _forms) {
        final LedgerEventFormVm vm = _form(path);
        expect(
          <LedgerEventKind>[
            for (final LedgerEventKindOption k in vm.kinds) k.kind,
          ],
          <LedgerEventKind>[
            LedgerEventKind.withdrawal,
            LedgerEventKind.distribution,
            LedgerEventKind.taxWithheld,
          ],
          reason: path,
        );
        for (final LedgerEventKindOption k in vm.kinds) {
          final bool distribution = k.kind == LedgerEventKind.distribution;
          expect(k.symbolLabel != null, distribution, reason: k.label);
          expect(k.taxLabel != null, distribution, reason: k.label);
        }
        expect(vm.noticeText, contains('입금 계획'), reason: '입금은 다른 화면이다');
      }
    });

    test('C-91 ⑤ 날짜 — 최근 것부터 · 겹침 0 · 막힌 화면은 0', () {
      for (final String path in _forms) {
        final LedgerEventFormVm vm = _form(path);
        final List<String> days = <String>[
          for (final TradeDateOption d in vm.dates) d.date.yyyyMmDd,
        ];
        expect(days.isEmpty, vm.blockedText != null, reason: path);
        expect(days.toSet(), hasLength(days.length), reason: path);
        expect(
          days,
          <String>[...days]..sort((String a, String b) => b.compareTo(a)),
          reason: path,
        );
      }
    });

    test('C-91 ⑥ 최근 기록 — 무효 버튼 · 확인 문장은 짝 · 무효된 줄과 막힌 화면에는 없다', () {
      int voided = 0;
      int open = 0;
      for (final String path in _forms) {
        final LedgerEventFormVm vm = _form(path);
        expect(vm.recentEmptyLabel != null, vm.recent.isEmpty, reason: path);
        for (final LedgerEventRow r in vm.recent) {
          expect(
            r.voidLabel == null,
            r.voidConfirmText == null,
            reason: r.eventId,
          );
          final bool canVoid = r.statusLabel == null && vm.blockedText == null;
          expect(r.voidLabel != null, canVoid, reason: '$path ${r.eventId}');
          voided += r.statusLabel != null ? 1 : 0;
          open += canVoid ? 1 : 0;
        }
      }
      expect(voided, greaterThan(0));
      expect(open, greaterThan(0));
    });

    test('C-91 ⑦ 접수증 — 되묻기 = 중복 의심 하나 · 보류 = 사유 없음 · 적지 않았으면 그렇게 말한다', () {
      final List<CommandReceipt> rs = <CommandReceipt>[
        for (final Map<String, Object?> r in _rows(
          FixturePaths.m6LedgerEventReceipts8,
        ))
          CommandReceipt.fromJson(r),
      ];
      expect(rs, hasLength(8));
      for (final CommandReceipt r in rs) {
        expect(r.kind, CommandKind.ledgerEventRecord);
        final bool rejected = r.state == CommandState.rejected;
        expect(r.rejectReasonCode != null, rejected, reason: r.commandId);
        expect(
          r.retryCode,
          r.rejectReasonCode == LedgerEventRejectCodes.duplicateSuspected
              ? 'DUPLICATE_ACK'
              : isNull,
          reason: r.commandId,
        );
        expect(r.retryLabel != null, r.retryCode != null, reason: r.commandId);
        expect(
          r.stateLabel.startsWith('적지 않았습니다'),
          r.state != CommandState.executed,
          reason: r.commandId,
        );
        expect(r.stateLabel, isNot(contains('—')), reason: '줄표를 남용하지 않는다');
      }
      expect(
        <CommandState>{for (final CommandReceipt r in rs) r.state},
        <CommandState>{
          CommandState.executed,
          CommandState.rejected,
          CommandState.heldForIntegrity,
        },
      );
    });

    test('C-91 ⑧ 원천 주석 · 판 이력 — 1.59.0 · 01 §67 · 생성 도구 · 뺀 것 · 앞 판 그대로', () {
      for (final String rel in <String>[
        'dto/ledger_event.dart',
        'commands/payloads_x7.dart',
        'repositories/ledger_event_repository.dart',
        'navigation/app_links.dart',
        'fixtures/fixture_paths.dart',
      ]) {
        expect(_lib(rel), contains('01 §67'), reason: rel);
      }
      final String ver = _lib('contract_version.dart');
      expect(ver, contains("'1.59.0'"));
      expect(ver, contains('01 §67'));
      expect(ver, contains('gen_v159_ledger_event_form_fixtures.py'));
      expect(ver, contains('미결 498'));
      expect(ver, contains('미결 499'));
      expect(ver, contains("'1.58.0'"));
    });
  });
}
