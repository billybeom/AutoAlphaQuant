// E11q-q6 — `L-3` 정기 실사 operator 조립(01 §21-3 · §21-4 · 02 §3-10) — 실 SQLite(sim 원장 · 투자 안내 화면 상태).
//
// 🔴 세션 = 이 폰 메모리(설정 동작 start/stop · 동기) · 판정 · 글자 = 엔진 · VM 흐름 = 원장 변경 · 세션 바뀜마다 ·
//    제출 = 엔진 판정 → 원장 한 트랜잭션 → 세션 닫음 · 접수증 = 엔진 글자(명령 API 가 다시 낸다) · 레지스트리 = L-3 본문.

import 'dart:async';
import 'dart:math';

import 'package:app_operator_android/app/operator_command_api.dart';
import 'package:app_operator_android/app/operator_ops_summary.dart';
import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_self_report.dart';
import 'package:app_operator_android/app/operator_shell.dart';
import 'package:app_operator_android/app/operator_view.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:core_engine/core_engine.dart'
    show
        LedgerTrustTexts,
        OperationsConfig,
        P0sHumanInputs,
        P0sStrategyIds,
        SelfReportTexts,
        TrustedClock,
        routePatternOf,
        selfReportTrustBadgeOf;
import 'package:data_sync/data_sync.dart'
    show P0sHumanDecision, SqliteSelfReportSource;
import 'package:domain_contracts/domain_contracts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' show Database, Row;

import '../engine/support.dart';

class _Trusted implements TrustedClock {
  _Trusted(this.at);
  DateTime? at;
  @override
  DateTime? trustedNowUtc() => at;
}

const Map<String, String> _accounts = <String, String>{
  P0sStrategyIds.sleeveA: '일반',
  P0sStrategyIds.sleeveB: '연금저축',
  P0sStrategyIds.sleeveC: '일반',
  P0sStrategyIds.pot: '연금저축',
};

const String _dev = 'dev-op-1';

OperatorView _viewOf(Database db, OperatingMode mode) => OperatorView(
  db: db,
  flags: FeatureFlags(
    satelliteEnabled: false,
    webViewerEnabled: false,
    calendarEnabled: false,
    runMode: RunMode.simInternal,
    operatingMode: mode,
    configHash: 'cfg_test',
  ),
);

const Map<String, String> _args = <String, String>{
  'yyyy_mm': '2026-08',
  'account_alias': '연금저축',
};

SelfReportSubmission _sub({
  String? m = '2026-08',
  String alias = '연금저축',
  String b = '242',
  String cash = '1,000,000',
}) => SelfReportSubmission(
  purpose: SelfReportPurpose.periodicAudit,
  yyyyMm: m,
  input: SelfReportInput(
    lines: <SelfReportLineInput>[
      const SelfReportLineInput(symbol: '069500', quantityText: '0'),
      SelfReportLineInput(symbol: '133690', quantityText: b),
      const SelfReportLineInput(symbol: '214980', quantityText: '0'),
      const SelfReportLineInput(symbol: '411060', quantityText: '0'),
      const SelfReportLineInput(symbol: '0085P0', quantityText: '0'),
    ],
    cashKrwText: cash,
    accountAlias: alias,
  ),
  declaredComplete: true,
);

Future<void> until(bool Function() ok) async {
  for (int i = 0; i < 300 && !ok(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  expect(ok(), isTrue);
}

void main() {
  tearDownAll(deleteTempDirs);

  late FakeClock clock;
  late LedgerFiles files;
  late _Trusted trusted;
  late OperatorRuntime rt;
  late OperatorSelfReport sr;
  bool resolveBody = false;

  setUp(() {
    clock = FakeClock(kst(2026, 9, 2, 10, 0));
    files = openFiles(tempLedgerDir(), clock);
    trusted = _Trusted(kst(2026, 9, 2, 10, 0));
    rt = OperatorRuntime(
      files: files,
      clock: clock,
      deviceId: _dev,
      trusted: trusted,
      humanDecision: P0sHumanDecision(
        inputs: P0sHumanInputs(aSymbol: '069500', accountByStrategy: _accounts),
        accountLabels: const <String, String>{},
        decisionRef: 'test',
      ),
    );
    rt.view.value = _viewOf(files.sim, OperatingMode.advisory);
    resolveBody = false;
    sr = OperatorSelfReport(
      rt,
      hasBody: (String r) =>
          r == AppRoutes.m5SelfAuditResolve ? resolveBody : true,
      tick: const Duration(milliseconds: 20),
    );
    files.sim.execute(
      'INSERT INTO positions (market, symbol, strategy_id, quantity, avg_price, entry_date, updated_at) '
      "VALUES ('KR', '133690', 'P0S_B', 245, 1000, '2026-08-03', '2026-08-03T00:00:00Z')",
    );
  });
  tearDown(() {
    sr.sessions.dispose();
    files.close();
  });

  int count(String sql) => files.sim.select(sql).first.columnAt(0) as int;

  group('세션 여닫기 · VM 흐름', () {
    test(
      '🔴 start = 동기로 연다(곧바로 읽어도 열림) · VM = 폼(원장 값 0 · 전 종목) · stop = 닫힘 문장',
      () async {
        final ActionResult r = sr.start('ar1', _args);
        expect(r.level, UiLevel.ok);
        expect(r.id, SettingsActionId.selfReportSessionStart);
        expect(sr.sessions.anyOpen(), isTrue);
        final SelfReportSession vm = sr.sessionOf(
          rt.view.value!,
          '2026-08',
          '연금저축',
        );
        expect(vm.sessionClosedText, isNull);
        expect(vm.result, isNull);
        expect(vm.titleText, '8월 정기 잔고 점검');
        expect(vm.accountLabel, '연금저축 계좌');
        expect(vm.asOfTradeDateText, '2026-08-31 종가 기준으로 적으세요');
        expect(
          <String>[for (final SymbolOption s in vm.symbols) s.symbol],
          <String>['069500', '133690', '214980', '411060', '0085P0'],
        );
        expect(vm.asOf.observedAt, kst(2026, 9, 2, 10, 0));
        expect(vm.trust.grade, LedgerTrustGrade.selfReported);
        expect(vm.trust.lastVerifiedOn, isNull);

        // 주기 = 1시간(주기로는 다시 읽지 않는다 — 세션 바뀜 kick 만이 다시 낸다).
        final OperatorSelfReport slow = OperatorSelfReport(
          rt,
          hasBody: (String _) => true,
          sessions: sr.sessions,
          tick: const Duration(hours: 1),
        );
        final List<SelfReportSession> seen = <SelfReportSession>[];
        final StreamSubscription<SelfReportSession> sub = slow
            .watch('2026-08', '연금저축')
            .listen(seen.add);
        await until(() => seen.isNotEmpty);
        expect(seen.last.sessionClosedText, isNull);
        final ActionResult stop = sr.stop('ar2', _args);
        expect(stop.headline, SelfReportTexts.sessionClosed);
        await until(
          () => seen.last.sessionClosedText == SelfReportTexts.sessionClosed,
        );
        expect(sr.sessions.anyOpen(), isFalse);
        sr.start('ar3', _args);
        await until(() => seen.last.sessionClosedText == null);
        await sub.cancel();
      },
    );

    test('🔴 열지 못한 까닭 = 엔진 문장(신뢰 시각 모름 · 자동 매매 · 모르는 별칭) · 가림 0', () {
      trusted.at = null;
      final ActionResult r = sr.start('ar1', _args);
      expect(r.level, UiLevel.blocked);
      expect(r.headline, SelfReportTexts.closedTrustedTimeUnknown);
      expect(sr.sessions.anyOpen(), isFalse);
      expect(
        sr.sessionOf(rt.view.value!, '2026-08', '연금저축').sessionClosedText,
        SelfReportTexts.closedTrustedTimeUnknown,
      );
      trusted.at = kst(2026, 9, 2, 10, 0);
      rt.view.value = _viewOf(files.sim, OperatingMode.autoTrade);
      expect(sr.start('ar2', _args).headline, SelfReportTexts.closedAutoTrade);
      rt.view.value = _viewOf(files.sim, OperatingMode.advisory);
      expect(
        sr.start('ar3', <String, String>{
          'yyyy_mm': '2026-08',
          'account_alias': '없는계좌',
        }).headline,
        SelfReportTexts.closedUnknownAccount,
      );
      expect(sr.sessions.anyOpen(), isFalse);
    });

    test('🔴 args 화이트리스트(yyyy_mm · account_alias 둘) · 화면 상태 없음 = 오류', () {
      expect(
        () => sr.start('ar', const <String, String>{'yyyy_mm': '2026-08'}),
        throwsArgumentError,
      );
      expect(
        () => sr.stop('ar', <String, String>{..._args, 'x': '1'}),
        throwsArgumentError,
      );
      rt.view.value = null;
      expect(() => sr.start('ar', _args), throwsStateError);
    });
  });

  group('제출', () {
    test('🔴 집행 = 원장 한 트랜잭션 · 세션 닫음 · VM = 결과(차이 · 해소 링크 = 본문 있을 때만 · 다음 계좌)', () async {
      sr.start('ar1', _args);
      final List<SelfReportSession> seen = <SelfReportSession>[];
      final StreamSubscription<SelfReportSession> sub = sr
          .watch('2026-08', '연금저축')
          .listen(seen.add);
      await until(() => seen.isNotEmpty);
      final CommandReceipt r = sr.submit(_sub(), random: Random(3));
      expect(r.state, CommandState.executed);
      expect(r.stateLabel, '기록됨: 잔고 점검 보고가 장부와 대조되었습니다');
      expect(r.kind, CommandKind.selfReportBalance);
      expect(r.issuedByDeviceId, _dev);
      expect(sr.sessions.anyOpen(), isFalse, reason: '원장 값은 제출 뒤에 보인다');
      expect(count('SELECT COUNT(*) FROM self_report_balance'), 1);
      expect(count('SELECT COUNT(*) FROM self_report_line'), 5);
      expect(
        files.sim
            .select(
              'SELECT reported_at, session_started_at FROM self_report_balance',
            )
            .single
            .values,
        <Object?>[
          kst(2026, 9, 2, 10, 0).toIso8601String(),
          kst(2026, 9, 2, 10, 0).toIso8601String(),
        ],
      );
      await until(() => seen.last.result != null);
      final SelfReportResult res = seen.last.result!;
      expect(seen.last.sessionClosedText, isNull);
      expect(res.diffs.single.deltaLabel, '133690 수량 −3주 (장부 245 / 자가 보고 242)');
      expect(res.diffs.single.actionLink, isNull);
      expect(res.resolveLink, isNull, reason: 'M5-13 본문 없음 = 링크 0');
      expect(res.nextAccountLink?.label, '다음 계좌 잔고 점검: 일반 계좌');
      expect(
        res.nextAccountLink?.deepLink,
        'aaq://ledger/self-report/2026-08/일반',
      );
      expect(seen.last.trust.lastVerifiedOn, const TradeDate('2026-08-31'));
      resolveBody = true;
      expect(
        sr.sessionOf(rt.view.value!, '2026-08', '연금저축').result?.resolveLink,
        const LinkAction(
          label: '차이 해결하기',
          deepLink: 'aaq://m5/self-audit-resolve',
        ),
      );
      // 같은 달 다시 열기 = 열지 않는다(결과만).
      expect(sr.start('ar2', _args).headline, SelfReportTexts.alreadyAudited);
      expect(sr.sessions.anyOpen(), isFalse);
      expect(
        sr.submit(_sub(), random: Random(4)).rejectReasonCode,
        'SELF_REPORT_OUTSIDE_SESSION',
      );
      await sub.cancel();
    });

    test(
      '🔴 차이 0 · 허용 오차 값 없음(🆕 R278) = 현금 미대조 문장 · 현금 행 0 · 마지막 계좌 = 다음 링크 0',
      () {
        sr.start('ar1', <String, String>{
          'yyyy_mm': '2026-08',
          'account_alias': '일반',
        });
        expect(
          sr
              .submit(
                _sub(alias: '일반', b: '0'),
                random: Random(1),
              )
              .state,
          CommandState.executed,
        );
        sr.start('ar2', _args);
        expect(
          sr.submit(_sub(b: '245'), random: Random(2)).state,
          CommandState.executed,
        );
        final SelfReportResult res = sr
            .sessionOf(rt.view.value!, '2026-08', '연금저축')
            .result!;
        expect(res.diffs, isEmpty);
        // 🆕 R278(K323 ④) — 운영 설정 없음 · 표식 없음 = 현금은 대조하지 않는다(원장 0원 ≠ 적은 1,000,000원이어도 차이 0).
        expect(
          res.emptyLabel,
          '수량은 장부와 맞습니다. 현금은 허용 오차가 정해지기 전이라 대조하지 않았습니다(적은 값은 기록에 남습니다)',
        );
        expect(
          count("SELECT COUNT(*) FROM ledger_diff WHERE axis = 'CASH'"),
          0,
        );
        expect(res.nextAccountLink, isNull);
      },
    );

    test(
      '🔴 거부 차례 — 달 없음 → 세션 밖 · 다른 계좌 세션 → 자동 매매 → 원문 → 신뢰 시각 → 리스 → 무결성 보관',
      () {
        String? code(CommandReceipt r) => r.rejectReasonCode;
        expect(
          code(sr.submit(_sub(m: null), random: Random(1))),
          'INPUT_INVALID',
        );
        expect(
          code(sr.submit(_sub(), random: Random(1))),
          'SELF_REPORT_OUTSIDE_SESSION',
        );
        sr.start('ar1', <String, String>{
          'yyyy_mm': '2026-08',
          'account_alias': '일반',
        });
        final CommandReceipt other = sr.submit(_sub(), random: Random(1));
        expect(code(other), 'INPUT_INVALID');
        expect(
          other.stateLabel,
          SelfReportTexts.inputInvalid(SelfReportTexts.accountMismatch),
        );
        sr.start('ar2', _args);
        rt.view.value = _viewOf(files.sim, OperatingMode.autoTrade);
        expect(
          code(sr.submit(_sub(), random: Random(1))),
          'OPERATING_MODE_MISMATCH',
        );
        rt.view.value = _viewOf(files.sim, OperatingMode.advisory);
        final CommandReceipt bad = sr.submit(_sub(b: ''), random: Random(1));
        expect(code(bad), 'INPUT_INVALID');
        expect(bad.stateLabel, contains('133690 TIGER 미국나스닥100 수량 칸이 비어 있습니다'));
        expect(
          sr.sessions.of('2026-08', '연금저축'),
          isNotNull,
          reason: '거부 = 세션 그대로',
        );
        trusted.at = null;
        expect(
          code(sr.submit(_sub(), random: Random(1))),
          'TRUSTED_TIME_UNKNOWN',
        );
        trusted.at = kst(2026, 9, 2, 10, 0);
        files.sim.execute(
          'INSERT INTO sync_state(target, last_ok_at, status, operator_epoch, updated_at) '
          "VALUES ('SUPABASE', NULL, 'SEALED', 3, '2026-09-01T00:00:00.000Z')",
        );
        expect(code(sr.submit(_sub(), random: Random(1))), 'LEASE_EXPIRED');
        files.sim.execute(
          "UPDATE sync_state SET status = 'OK' WHERE target = 'SUPABASE'",
        );
        files.sim.execute(
          "INSERT INTO trading_block (flag_id, set_at, reason) VALUES ('LEDGER_INTEGRITY', '2026-09-01T00:00:00Z', 'x')",
        );
        final CommandReceipt held = sr.submit(_sub(), random: Random(1));
        expect(held.state, CommandState.heldForIntegrity);
        expect(
          held.stateLabel,
          '보류됨: 장부를 점검하는 중이라 요청을 보관해 두었습니다. 장부를 복구한 뒤 한꺼번에 확정할 때 처리합니다.',
        );
        expect(count('SELECT COUNT(*) FROM self_report_balance'), 0);
        expect(
          count(
            "SELECT COUNT(*) FROM command_inbox WHERE state = 'HELD_FOR_INTEGRITY'",
          ),
          1,
        );
        expect(count('SELECT COUNT(*) FROM ledger_diff'), 0);
        expect(
          files.sim
              .select(
                "SELECT lease_epoch FROM command_inbox WHERE state = 'HELD_FOR_INTEGRITY'",
              )
              .single['lease_epoch'],
          3,
          reason: '발행 맥락 = 지금 리스 세대',
        );
      },
    );

    test(
      '🔴 명령 API = 정기 실사를 이 조립으로 · 접수증을 다시 낸다(watchCommand) · 바인딩 없음 = 구현 없음',
      () async {
        final OperatorCommandApi api = OperatorCommandApi(
          rt,
          random: Random(5),
          selfReport: sr,
        );
        sr.start('ar1', _args);
        final CommandReceipt r = await api.submitSelfReportBalance(_sub());
        expect(r.state, CommandState.executed);
        expect(await api.watchCommand(r.commandId).first, r);
        final CommandReceipt local = await api.submitSelfReportBalance(
          _sub(m: null),
        );
        expect(local.rejectReasonCode, 'INPUT_INVALID');
        expect(await api.watchCommand(local.commandId).first, local);
        await expectLater(
          OperatorCommandApi(rt).submitSelfReportBalance(_sub()),
          throwsA(isA<UnsupportedError>()),
        );
        rt = OperatorRuntime(files: files, clock: clock, trusted: trusted);
        rt.view.value = _viewOf(files.sim, OperatingMode.advisory);
        expect(
          () => OperatorSelfReport(
            rt,
            hasBody: (String _) => true,
          ).submit(_sub(), random: Random(1)),
          throwsStateError,
          reason: '기기 id 없음',
        );
      },
    );
  });

  group('🔴 R317 더 늦은 달을 낼 수 있으면 지난 달은 열지 않는다(01 §8 미결 280 · 발주자 ⓒ)', () {
    Map<String, String> args(String m, [String alias = '연금저축']) =>
        <String, String>{'yyyy_mm': m, 'account_alias': alias};
    void at(DateTime t) {
      clock.now = t;
      trusted.at = t;
    }

    SelfReportSession vm(String m, [String alias = '연금저축']) =>
        sr.sessionOf(rt.view.value!, m, alias);
    int audits() => count('SELECT COUNT(*) FROM self_report_balance');
    int seed = 70;
    CommandReceipt submit(
      String m, {
      String alias = '연금저축',
      String b = '245',
    }) => sr.submit(
      _sub(m: m, alias: alias, b: b),
      random: Random(seed++),
    );

    test(
      '#364 F2 되풀이 — 10-02 에 8월을 일부러 틀리게 내 원장 수량을 보고 9월을 베끼는 길이 열리지 않는다',
      () {
        at(kst(2026, 10, 2, 10, 0));
        final ActionResult r = sr.start('a1', args('2026-08'));
        expect(r.level, UiLevel.blocked);
        expect(
          r.headline,
          '지금은 2026-09 잔고 점검 기간이라 지난달 점검은 받지 않습니다. 홈이나 알림의 잔고 점검 링크로 다시 들어오세요.',
        );
        expect(vm('2026-08').sessionClosedText, r.headline);
        expect(vm('2026-08').result, isNull, reason: '원장 수량을 보여 주지 않는다');
        expect(sr.sessions.anyOpen(), isFalse);
        expect(
          submit('2026-08', b: '242').rejectReasonCode,
          'SELF_REPORT_OUTSIDE_SESSION',
        );
        expect(audits(), 0);
        expect(count('SELECT COUNT(*) FROM ledger_diff'), 0);
        expect(sr.start('a2', args('2026-09')).level, UiLevel.ok);
        expect(submit('2026-09').state, CommandState.executed);
        expect(audits(), 1);
      },
    );

    for (final (String, String) c in <(String, String)>[
      ('2026-08', '2026-09'),
      ('2026-07', '2026-08'),
    ]) {
      test('경계 — ${c.$2} 기준일 18:00 앞 = ${c.$1} 을 연다 · 18:00 부터 = 닫는다', () {
        final DateTime t = c.$2 == '2026-09'
            ? kst(2026, 9, 30, 18, 0)
            : kst(2026, 8, 31, 18, 0);
        at(t.subtract(const Duration(minutes: 1)));
        expect(sr.start('b1', args(c.$1)).level, UiLevel.ok);
        expect(sr.start('b2', args(c.$2)).level, UiLevel.blocked);
        sr.stop('b3', args(c.$1));
        at(t);
        expect(sr.start('b4', args(c.$1)).level, UiLevel.blocked);
        expect(sr.start('b5', args(c.$2)).level, UiLevel.ok);
      });
    }

    test(
      '세션을 연 뒤 더 늦은 달이 열리면 제출을 받지 않는다 — 세션 밖 · 쓰기 0 · 세션이 닫히고 까닭이 보인다(가림도 걷힘)',
      () {
        at(kst(2026, 9, 30, 17, 50));
        expect(sr.start('c1', args('2026-08')).level, UiLevel.ok);
        expect(sr.sessions.anyOpen(), isTrue);
        at(kst(2026, 9, 30, 18, 5));
        final CommandReceipt r = submit('2026-08', b: '242');
        expect(r.state, CommandState.rejected);
        expect(r.rejectReasonCode, 'SELF_REPORT_OUTSIDE_SESSION');
        expect(audits(), 0);
        expect(count('SELECT COUNT(*) FROM command_inbox'), 0);
        expect(sr.sessions.anyOpen(), isFalse);
        expect(
          vm('2026-08').sessionClosedText,
          startsWith('지금은 2026-09 잔고 점검 기간이라'),
        );
        expect(vm('2026-08').result, isNull);
      },
    );

    test('무결성 점검 중이어도 같다 — 지난 달은 보관하지 않는다', () {
      at(kst(2026, 9, 30, 17, 50));
      sr.start('d1', args('2026-08'));
      files.sim.execute(
        "INSERT INTO trading_block (flag_id, set_at, reason) VALUES ('LEDGER_INTEGRITY', "
        "'2026-09-30T00:00:00Z', 'x')",
      );
      at(kst(2026, 9, 30, 18, 5));
      expect(submit('2026-08').rejectReasonCode, 'SELF_REPORT_OUTSIDE_SESSION');
      expect(count('SELECT COUNT(*) FROM command_inbox'), 0);
    });

    test(
      '18:00 앞에 연 세션을 18:00 앞에 내면 그대로 받는다 · 신뢰 시각 모름 = 전과 같은 거부(세션 그대로)',
      () {
        at(kst(2026, 9, 30, 17, 50));
        sr.start('e1', args('2026-08'));
        trusted.at = null;
        expect(submit('2026-08').rejectReasonCode, 'TRUSTED_TIME_UNKNOWN');
        expect(sr.sessions.anyOpen(), isTrue);
        at(kst(2026, 9, 30, 17, 59));
        expect(submit('2026-08').state, CommandState.executed);
      },
    );

    /// 서 있는 실사 표식(이름 → 목적지).
    Map<String, String> flags() => <String, String>{
      for (final Row r in files.sim.select(
        "SELECT flag_id, reason FROM trading_block WHERE cleared_at IS NULL AND flag_id LIKE 'SELF_AUDIT%' "
        'ORDER BY flag_id',
      ))
        r['flag_id'] as String: r['reason'] as String,
    };
    int alerts() =>
        count("SELECT COUNT(*) FROM alert_event WHERE code = 'SELF_AUDIT_DUE'");

    /// 7월 실사만 마친 연금저축 → 9월 2일 일정이 8월을 가리키는 표식을 세웠다.
    void dueForAugust() {
      at(kst(2026, 8, 10, 10, 0));
      sr.start('s0', args('2026-07'));
      expect(submit('2026-07').state, CommandState.executed);
      at(kst(2026, 9, 2, 18, 30));
      sr.refreshSelfAudit(rt.view.value!, trusted.at!);
      expect(flags(), <String, String>{
        'SELF_AUDIT_DUE': 'aaq://ledger/self-report/2026-08/연금저축',
      });
      expect(alerts(), 1);
    }

    const Map<String, String> now = <String, String>{
      'SELF_AUDIT_OVERDUE': 'aaq://ledger/self-report/2026-09/연금저축',
    };

    test('거절하면 저장된 실사 표식의 목적지를 바로 맞춘다 — 알림 · 블록 보드가 닫힌 달로 되돌려 보내지 않는다(엔진 일정과 같은 판정)', () {
      dueForAugust();
      at(kst(2026, 9, 30, 18, 5));
      expect(sr.start('s1', args('2026-08')).level, UiLevel.blocked);
      expect(flags(), now);
      expect(alerts(), 1, reason: '반복 알림 금지(기한 초과 = 표식만)');
      expect(sr.start('s2', args('2026-09')).level, UiLevel.ok);
    });

    test('제출을 받지 않을 때도 맞춘다', () {
      dueForAugust();
      at(kst(2026, 9, 30, 17, 50));
      sr.start('t1', args('2026-08'));
      at(kst(2026, 9, 30, 18, 5));
      expect(submit('2026-08').rejectReasonCode, 'SELF_REPORT_OUTSIDE_SESSION');
      expect(flags(), now);
    });

    test('열리거나 다른 까닭(아직 확정 전 · 신뢰 시각 모름)으로 닫히면 표식을 손대지 않는다', () {
      dueForAugust();
      final Map<String, String> before = flags();
      at(kst(2026, 9, 30, 17, 59));
      sr.start('u1', args('2026-08'));
      sr.stop('u2', args('2026-08'));
      sr.start('u3', args('2026-09'));
      expect(flags(), before);
      at(kst(2026, 9, 30, 18, 5));
      trusted.at = null;
      sr.start('u4', args('2026-08'));
      expect(flags(), before);
    });

    test(
      '지난 달 결과 — 이미 낸 것은 계속 보인다 · «다음 계좌» 링크는 그 달을 아직 낼 수 있을 때만(막다른 길 0)',
      () {
        at(kst(2026, 9, 2, 10, 0));
        sr.start('f1', args('2026-08'));
        expect(submit('2026-08').state, CommandState.executed);
        const LinkAction next = LinkAction(
          label: '다음 계좌 잔고 점검: 일반 계좌',
          deepLink: 'aaq://ledger/self-report/2026-08/일반',
        );
        expect(vm('2026-08').result?.nextAccountLink, next);
        at(kst(2026, 9, 30, 17, 59));
        expect(vm('2026-08').result?.nextAccountLink, next);
        at(kst(2026, 9, 30, 18, 0));
        expect(vm('2026-08').result, isNotNull);
        expect(vm('2026-08').sessionClosedText, isNull);
        expect(vm('2026-08').result?.nextAccountLink, isNull);
        trusted.at = null;
        expect(
          vm('2026-08').result?.nextAccountLink,
          next,
          reason: '신뢰 시각 모름 = 짓지 않는다(전과 같음)',
        );
      },
    );
  });

  group('🆕 R278 현금 축(01 §8 미결 227 · §46 K323)', () {
    const TradeDate asOf = TradeDate('2026-08-31');
    const Map<String, String> general = <String, String>{
      'yyyy_mm': '2026-08',
      'account_alias': '일반',
    };

    /// 운영 설정 허용 오차를 실은 조립으로 바꾼다(세션 장부 새로).
    void withTolerance(int? krw) {
      sr.sessions.dispose();
      rt = OperatorRuntime(
        files: files,
        clock: clock,
        deviceId: _dev,
        trusted: trusted,
        humanDecision: rt.humanDecision,
        operations: OperationsConfig.fromJson(<String, Object?>{
          'self_report_cash_tolerance_krw': krw,
        }),
      );
      rt.view.value = _viewOf(files.sim, OperatingMode.advisory);
      sr = OperatorSelfReport(
        rt,
        hasBody: (String _) => true,
        tick: const Duration(milliseconds: 20),
      );
    }

    void deposit(String? alias, double amount, {String day = '2026-08-03'}) =>
        files.sim.execute(
          'INSERT INTO cash_flow (flow_id, trade_date, amount, currency, kind, account_alias) '
          "VALUES (?, ?, ?, 'KRW', 'DEPOSIT', ?)",
          <Object?>['cf-${alias ?? 'none'}-$day', day, amount, alias],
        );

    SelfReportResult resultOf(String alias) =>
        sr.sessionOf(rt.view.value!, '2026-08', alias).result!;

    SqliteSelfReportSource src() =>
        SqliteSelfReportSource(files.sim, clock: clock);

    test('🔴 허용 오차 값 = 대조 — 안 = 맞음 문장 · 넘음 = 현금 관측 차이(L-1 사전 글자 · 결과 안 링크 0) · 0오차 판정', () {
      withTolerance(1000);
      deposit('연금저축', 999500);
      sr.start('ar1', _args);
      expect(
        sr.submit(_sub(b: '245'), random: Random(1)).state,
        CommandState.executed,
      );
      final SelfReportResult ok = resultOf('연금저축');
      expect(ok.diffs, isEmpty);
      expect(ok.emptyLabel, SelfReportTexts.resultEmpty);
      sr.start('ar2', general);
      expect(
        sr
            .submit(
              _sub(alias: '일반', b: '0'),
              random: Random(2),
            )
            .state,
        CommandState.executed,
      );
      final SelfReportResult bad = resultOf('일반');
      final LedgerDiffRow row = bad.diffs.single;
      expect(row.axis, LedgerAxis.cash);
      expect(row.pair, LedgerPair.canonSelfReport);
      expect(row.severity, DiffSeverity.observational);
      expect(row.deltaLabel, '원화 현금이 기록과 다릅니다 (장부 0원 / 자가 보고 1,000,000원)');
      expect(row.actionLink, isNull);
      expect(bad.emptyLabel, isNull);
      expect(bad.resolveLink, isNotNull, reason: 'M5-13 본문 있음 · 열린 차이');
      expect(src().zeroErrorAudit(asOf, '연금저축'), isTrue);
      expect(src().zeroErrorAudit(asOf, '일반'), isFalse);
    });

    test('🔴 표식(SELF_AUDIT_PATTERN_UNVERIFIED)이 서 있으면 값이 없어도 0원으로 대조한다', () {
      withTolerance(null);
      files.sim.execute(
        "INSERT INTO trading_block (flag_id, set_at, reason) VALUES ('SELF_AUDIT_PATTERN_UNVERIFIED', "
        "'2026-09-01T00:00:00Z', 'x')",
      );
      deposit('연금저축', 999999);
      sr.start('ar1', _args);
      sr.submit(_sub(b: '245'), random: Random(1));
      expect(
        resultOf('연금저축').diffs.single.deltaLabel,
        '원화 현금이 기록과 다릅니다 (장부 999,999원 / 자가 보고 1,000,000원)',
      );
      expect(count("SELECT COUNT(*) FROM ledger_diff WHERE axis = 'CASH'"), 1);
    });

    test('🔴 계좌를 모르는 현금이 기준일까지 있으면 = 대조 안 함(차이 행 0 · 모름 문장 · 0오차엔 세지 않음)', () {
      withTolerance(0);
      deposit(null, 5, day: '2026-07-01');
      sr.start('ar1', general);
      sr.submit(
        _sub(alias: '일반', b: '0'),
        random: Random(1),
      );
      expect(count('SELECT COUNT(*) FROM ledger_diff'), 0);
      expect(
        resultOf('일반').emptyLabel,
        SelfReportTexts.resultCashLedgerUnknown,
      );
      expect(src().zeroErrorAudit(asOf, '일반'), isTrue);
    });

    test('🆕 R281 🔴 결과 = 실사 행에 적힌 판정 — 나중에 허용 오차가 생겨도 «대조하지 않았습니다» 그대로(옛 실사가 «맞습니다»로 바뀌지 않는다)', () {
      withTolerance(null);
      sr.start('ar1', _args);
      sr.submit(_sub(b: '245'), random: Random(1));
      expect(src().cashCheckOf(asOf, '연금저축'), SelfReportCashCheck.noTolerance);
      expect(
        resultOf('연금저축').emptyLabel,
        SelfReportTexts.resultCashNoTolerance,
      );
      expect(
        files.sim
            .select('SELECT cash_tolerance_krw FROM self_report_balance')
            .single['cash_tolerance_krw'],
        isNull,
      );
      withTolerance(1000);
      deposit('연금저축', 1000000);
      expect(
        resultOf('연금저축').emptyLabel,
        SelfReportTexts.resultCashNoTolerance,
        reason: '판정은 제출 순간 한 번 — 다시 정하지 않는다',
      );
    });

    test(
      '🆕 R281 🔴 표식 0원으로 대조한 실사 = 대조함 + 허용 오차 0 기록 · 표식이 내려가도 «맞습니다» 그대로',
      () {
        withTolerance(null);
        files.sim.execute(
          "INSERT INTO trading_block (flag_id, set_at, reason) VALUES ('SELF_AUDIT_PATTERN_UNVERIFIED', "
          "'2026-09-01T00:00:00Z', 'x')",
        );
        deposit('연금저축', 1000000);
        sr.start('ar1', _args);
        sr.submit(_sub(b: '245'), random: Random(1));
        expect(src().cashCheckOf(asOf, '연금저축'), SelfReportCashCheck.compared);
        expect(
          files.sim
              .select('SELECT cash_tolerance_krw FROM self_report_balance')
              .single['cash_tolerance_krw'],
          0.0,
        );
        files.sim.execute(
          "UPDATE trading_block SET cleared_at = '2026-09-03T00:00:00Z' "
          "WHERE flag_id = 'SELF_AUDIT_PATTERN_UNVERIFIED'",
        );
        expect(resultOf('연금저축').emptyLabel, SelfReportTexts.resultEmpty);
      },
    );

    test('🆕 R281 🔴 원장 모름으로 대조 안 한 실사 = 모름 기록 · 계좌 모를 현금이 사라져도 모름 문장 그대로', () {
      withTolerance(0);
      deposit(null, 5, day: '2026-07-01');
      sr.start('ar1', general);
      sr.submit(
        _sub(alias: '일반', b: '0'),
        random: Random(1),
      );
      expect(src().cashCheckOf(asOf, '일반'), SelfReportCashCheck.ledgerUnknown);
      files.sim.execute('DELETE FROM cash_flow WHERE account_alias IS NULL');
      expect(
        resultOf('일반').emptyLabel,
        SelfReportTexts.resultCashLedgerUnknown,
      );
    });
  });

  group('🆕 E11q-q6c 신뢰 등급 · 실사 표식', () {
    void audit(String alias, String asOf) => files.sim.execute(
      'INSERT INTO self_report_balance (report_id, as_of_trade_date, account_alias, session_started_at, cash_krw, '
      "declared_complete, device_id, command_id, reported_at, cash_check) VALUES (?, ?, ?, ?, 0, 1, ?, ?, ?, 'NO_TOLERANCE')",
      <Object?>[
        'sr-$alias-$asOf',
        asOf,
        alias,
        '2026-08-01T00:00:00Z',
        _dev,
        'c-$alias-$asOf',
        '2026-08-01T00:00:00Z',
      ],
    );

    Map<String, String> flags() => <String, String>{
      for (final Row r in files.sim.select(
        'SELECT flag_id, reason FROM trading_block WHERE cleared_at IS NULL',
      ))
        r['flag_id'] as String: r['reason'] as String,
    };

    test(
      '🔴 배지 = 실사 갭(신뢰 시각) · 모르면 갭 0 · 자동 매매 = 브로커 대사 · 원장이 바뀌면 다시 낸다',
      () async {
        audit('일반', '2026-08-31');
        audit('연금저축', '2026-07-31');
        final List<LedgerTrustBadge> seen = <LedgerTrustBadge>[];
        final StreamSubscription<LedgerTrustBadge> sub = sr.watchGrade().listen(
          seen.add,
        );
        await until(() => seen.isNotEmpty);
        expect(
          (
            seen.last.grade,
            seen.last.consequenceLine,
            seen.last.actionDeepLink,
          ),
          (
            LedgerTrustGrade.selfReported,
            '마지막 잔고 점검 후 33일이 지났습니다. 이번 달에 한 번 점검하면 등급이 유지됩니다.',
            'aaq://ledger/self-report/2026-08/연금저축',
          ),
        );
        audit('연금저축', '2026-08-31');
        await until(
          () => seen.last == selfReportTrustBadgeOf(TradeDate('2026-08-31')),
        );
        await sub.cancel();
        trusted.at = null;
        expect(
          sr.gradeOf(rt.view.value!),
          selfReportTrustBadgeOf(TradeDate('2026-08-31')),
        );
        rt.view.value = _viewOf(files.sim, OperatingMode.autoTrade);
        expect(
          sr.gradeOf(rt.view.value!).consequenceLine,
          LedgerTrustTexts.noReconNowLine,
        );
      },
    );

    test('🔴 실사 기록 뒤 = 표식을 곧바로 맞춘다(그 계좌 갭이 기준일부터 다시)', () {
      audit('일반', '2026-08-31');
      audit('연금저축', '2026-06-30');
      sr.refreshSelfAudit(rt.view.value!, trusted.at!);
      expect(flags(), <String, String>{
        FlagIds.selfAuditOverdue: 'aaq://ledger/self-report/2026-08/연금저축',
      });
      sr.start('ar1', _args);
      expect(sr.submit(_sub(), random: Random(5)).state, CommandState.executed);
      expect(flags(), isEmpty);
    });
  });

  group('주입', () {
    test('🔴 설정 동작(실사 화면 주입) = 세션 둘만 · 결과 기록 · 그 밖 = 오류', () async {
      final OperatorSelfReportActions a = OperatorSelfReportActions(
        sr,
        clock: clock,
      );
      final Future<ActionResult> f = a.run(
        SettingsActionId.selfReportSessionStart,
        args: _args,
      );
      expect(sr.sessions.anyOpen(), isTrue, reason: '부른 자리에서 동기로');
      final ActionResult r = await f;
      expect(await a.watch(r.actionRunId).first, r);
      await a.run(SettingsActionId.selfReportSessionStop, args: _args);
      expect(sr.sessions.anyOpen(), isFalse);
      await expectLater(
        a.run(SettingsActionId.backupRunNow),
        throwsA(isA<UnsupportedError>()),
      );
      await expectLater(
        a.run(SettingsActionId.selfReportSessionStart),
        throwsA(isA<ArgumentError>()),
      );
      await expectLater(a.watch('없음').first, throwsStateError);
    });

    test('🔴 신뢰 창구 = 🆕 E11q-q6c 배지 · 실사 세션 = 이 조립(없으면 둘 다 원천 없음)', () async {
      final OperatorLedgerTrustRepository t = OperatorLedgerTrustRepository(
        selfReport: sr,
      );
      sr.start('ar1', _args);
      expect(
        (await t.watchSelfReportSession('2026-08', '연금저축').first)
            .sessionClosedText,
        isNull,
      );
      expect(await t.watchGrade().first, selfReportTrustBadgeOf(null));
      for (final Stream<Object?> s in <Stream<Object?>>[
        const OperatorLedgerTrustRepository().watchGrade(),
        const OperatorLedgerTrustRepository().watchSelfReportSession(
          '2026-08',
          '연금저축',
        ),
      ]) {
        await expectLater(s.first, throwsA(isA<UnsupportedError>()));
      }
    });

    test('🔴 레지스트리 = L-3 본문(뒤집은 단언 — R228 까지 = 자리 부재) · `SELF_AUDIT_DUE` 링크 꼴이 본문으로 간다', () {
      expect(
        kOperatorRouteBodies.byPattern.containsKey(AppRoutes.ledgerSelfReport),
        isTrue,
      );
      expect(
        routePatternOf('aaq://ledger/self-report/2026-08/연금저축'),
        AppRoutes.ledgerSelfReport,
      );
      expect(
        kOperatorRouteBodies.byPattern.containsKey(
          AppRoutes.m5SelfAuditResolve,
        ),
        isTrue,
        reason: '🆕 R280 — 뒤집은 단언(R234 «M5-13 = 아직»)',
      );
    });

    test('🔴 kick 합류 — 원천 값 그대로 · kick 마다 지금 값 · 던지면 오류 · 취소 = 둘 다', () async {
      final StreamController<int> src = StreamController<int>();
      final StreamController<void> kicks = StreamController<void>.broadcast();
      int n = 100;
      final List<Object> got = <Object>[];
      final StreamSubscription<int> s = mergeKicks<int>(
        src.stream,
        kicks.stream,
        () => n == 0 ? throw StateError('x') : n++,
      ).listen(got.add, onError: got.add);
      src.add(1);
      kicks.add(null);
      await until(() => got.length == 2);
      expect(got, <Object>[1, 100]);
      n = 0;
      kicks.add(null);
      await until(() => got.length == 3);
      expect(got.last, isA<StateError>());
      await s.cancel();
      expect(kicks.hasListener, isFalse);
      unawaited(src.close());
      await kicks.close();
    });
  });
}
