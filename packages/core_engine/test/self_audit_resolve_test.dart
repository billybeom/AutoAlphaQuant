// 🆕 R280 — `M5-13` 원장 실사 해소 게이트 엔진 몫(01 §8 미결 226 · 계약 v1.37 §46 K318~K322 · 표본 `m5/self_audit_resolve_*` ·
// `m5/held_review_results`).

import 'dart:convert';
import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';

import 'golden/calendar_fixture.dart';

List<Map<String, dynamic>> _rows(String rel) => <Map<String, dynamic>>[
  for (final Object? r
      in (jsonDecode(
            File('../domain_contracts/fixtures/$rel').readAsStringSync(),
          ) as Map<String, dynamic>)['rows']
          as List<dynamic>)
    r! as Map<String, dynamic>,
];

final ExchangeCalendar _kr = frozenCalendar(Market.kr);

/// 플래그 발동 시각(2026-09-01 00:00 KST) · 대응 계좌 둘 다 그 뒤에 냈다(낸 시각을 보지 않는 시험의 기본값).
final DateTime _flagAt = DateTime.utc(2026, 8, 31, 15);
final Map<String, DateTime> _filedAfter = <String, DateTime>{
  for (final String a in _accounts) a: DateTime.utc(2026, 12),
};

const List<String> _accounts = <String>['일반', '연금저축'];

String _strip(String s) => s.replaceFirst('(합성) ', '');

StoredLedgerDiff _diff(
  String id, {
  LedgerAxis axis = LedgerAxis.quantity,
  String alias = '연금저축',
  String asOf = '2026-08-31',
  DiffStatus status = DiffStatus.open,
  LedgerPair pair = LedgerPair.canonSelfReport,
}) => StoredLedgerDiff(
  diffId: id,
  pair: pair,
  axis: axis,
  authoredDate: TradeDate(asOf),
  delta: jsonEncode(<String, Object?>{
    'account': alias,
    'candidates': kSelfReportDiffCandidates,
  }),
  deltaLabel: '133690 수량 −3주 (장부 245 / 자가 보고 242)',
  severity: DiffSeverity.observational,
  status: status,
  detectedAtUtc: DateTime.utc(2026, 8, 31, 3, 10),
  applicable: true,
);

StoredHeldCommand _held(
  String id,
  int minute, {
  String kind = 'RECORD_MANUAL_FILL',
}) => StoredHeldCommand(
  commandId: id,
  kind: kind,
  ingestedAtUtc: DateTime.utc(2026, 9, 2, 1, minute),
);

final DateTime _now = DateTime.utc(2026, 9, 1, 9);

void main() {
  group('ⓕ 자가 보고 차이 행(K320)', () {
    test(
      '경로 = AUTO 그대로 · 글자 «다음 실사로 해소» · 폰 조치 «실사 결과 보기» = 그 달 · 그 계좌 L-3',
      () {
        final LedgerDiffRow r = ledgerDiffRowOf(_diff('ld_sr_1'));
        expect(r.route, RepairRoute.auto);
        expect(r.routeLabel, '다음 잔고 점검으로 해결');
        expect(r.actionLink?.label, '잔고 점검 결과 보기');
        expect(r.actionLink?.deepLink, 'aaq://ledger/self-report/2026-08/연금저축');
        expect(r.actionLink!.deepLink, isNot(contains('repair-wizard')));
      },
    );

    test('뷰어 · 닫힌 행 · 별칭 없음 · 링크 못 지음 = 조치 0(글자는 같다)', () {
      expect(ledgerDiffRowOf(_diff('a'), phone: false).actionLink, isNull);
      final LedgerDiffRow closed = ledgerDiffRowOf(
        _diff('b', status: DiffStatus.resolved),
      );
      expect(closed.actionLink, isNull);
      expect(closed.routeLabel, '다음 잔고 점검으로 해결');
      expect(ledgerDiffRowOf(_diff('c', alias: 'a/b')).actionLink, isNull);
      final StoredLedgerDiff noAlias = StoredLedgerDiff(
        diffId: 'd',
        pair: LedgerPair.canonSelfReport,
        axis: LedgerAxis.quantity,
        authoredDate: const TradeDate('2026-08-31'),
        delta: '{}',
        deltaLabel: 'x',
        severity: DiffSeverity.observational,
        status: DiffStatus.open,
        detectedAtUtc: _now,
        applicable: true,
      );
      expect(ledgerDiffRowOf(noAlias).actionLink, isNull);
    });

    test('다른 쌍 = 옛 글자 그대로(관측 = «자동 재동기화» · 링크 0)', () {
      final LedgerDiffRow r = ledgerDiffRowOf(
        _diff('x', pair: LedgerPair.canonBroker),
      );
      expect(r.routeLabel, '자동 재동기화');
      expect(r.actionLink, isNull);
    });

    test('L-3 결과 안 = 행 링크 0(자기 자신으로 가는 고리 방지) · 경로 글자는 같다', () {
      final SelfReportResult res = selfReportResultOf(
        diffs: <StoredLedgerDiff>[_diff('ld_sr_1')],
        yyyyMm: '2026-08',
        nextAlias: null,
        resolveRegistered: true,
        cashSkipped: null,
      );
      expect(res.diffs.single.actionLink, isNull);
      expect(res.diffs.single.routeLabel, '다음 잔고 점검으로 해결');
      expect(res.resolveLink?.deepLink, AppRoutes.m5SelfAuditResolve);
    });

    test('ⓗ 정정한 옛 표본 `m6/self_report_diff_result` = 엔진 경로 · 글자와 같다', () {
      final Map<String, dynamic> d =
          ((_rows(FixturePaths.m6SelfReportDiffResult).single['result']
                          as Map<String, dynamic>)['diffs']
                      as List<dynamic>)
                  .single
              as Map<String, dynamic>;
      final LedgerDiffRow r = ledgerDiffRowOf(_diff('ld_sr_0001'));
      expect(d['route'], r.route.wire);
      expect(d['route_label'], r.routeLabel);
    });
  });

  group('ⓑ 두 카운터(K321 ② ③)', () {
    test('미처리 갭 = 덮이지 않은 가장 이른 만료 마감 뒤 · 안내가 열린 거래일만', () {
      // 마감 09-01 뒤 거래일 = 09-02 · 03 · 04 · 07 · 08 · 09 · 10 — 안내가 열린 날 = 09-04 · 07 · 08(창 둘째)만.
      final int? n = selfAuditUnprocessedGapOf(
        lapsed: const <LapsedAdvice>[
          LapsedAdvice(deadline: TradeDate('2026-09-01'), accountAlias: '일반'),
        ],
        windows: const <AdviceWindow>[
          AdviceWindow(
            from: TradeDate('2026-08-25'),
            until: TradeDate('2026-09-01'),
          ),
          AdviceWindow(
            from: TradeDate('2026-09-04'),
            until: TradeDate('2026-09-08'),
          ),
        ],
        latestZeroError: const <String, TradeDate>{},
        accounts: _accounts,
        today: const TradeDate('2026-09-10'),
        kr: _kr,
      );
      expect(n, 3);
    });

    test('0오차 실사 기준일 ≥ 마감 = 덮임 → 0 · 계좌 없는 안내 = 대응 계좌 전부가 덮어야', () {
      const List<AdviceWindow> w = <AdviceWindow>[
        AdviceWindow(
          from: TradeDate('2026-08-03'),
          until: TradeDate('2026-09-30'),
        ),
      ];
      int? gap(
        Map<String, TradeDate> z,
        String? alias, {
        List<String> accounts = _accounts,
      }) => selfAuditUnprocessedGapOf(
        lapsed: <LapsedAdvice>[
          LapsedAdvice(
            deadline: const TradeDate('2026-08-20'),
            accountAlias: alias,
          ),
        ],
        windows: w,
        latestZeroError: z,
        accounts: accounts,
        today: const TradeDate('2026-08-31'),
        kr: _kr,
      );
      expect(
        gap(const <String, TradeDate>{'일반': TradeDate('2026-08-20')}, '일반'),
        0,
      );
      expect(
        gap(const <String, TradeDate>{'일반': TradeDate('2026-07-31')}, '일반'),
        7,
      );
      expect(
        gap(const <String, TradeDate>{'연금저축': TradeDate('2026-08-31')}, '일반'),
        7,
      );
      expect(
        gap(const <String, TradeDate>{'일반': TradeDate('2026-08-31')}, null),
        7,
      );
      expect(
        gap(const <String, TradeDate>{
          '일반': TradeDate('2026-08-31'),
          '연금저축': TradeDate('2026-08-31'),
        }, null),
        0,
      );
      // 🔴 R392 — 대응에서 빠진 계좌의 만료 안내: 그 계좌 실사는 더 열리지 않는다 → 지금 대응 계좌가 전부 덮으면 덮인다(별칭 없음과 같은
      // 셈 · 영영 자라지 않는다) · 그 계좌가 스스로 덮었으면 그대로 덮인다 · 하나라도 모자라면 덮이지 않는다.
      expect(
        gap(const <String, TradeDate>{
          '일반': TradeDate('2026-08-31'),
          '연금저축': TradeDate('2026-08-31'),
        }, '옛계좌'),
        0,
      );
      expect(
        gap(const <String, TradeDate>{'옛계좌': TradeDate('2026-08-20')}, '옛계좌'),
        0,
      );
      expect(
        gap(const <String, TradeDate>{
          '일반': TradeDate('2026-08-31'),
          '옛계좌': TradeDate('2026-07-31'),
        }, '옛계좌'),
        7,
      );
      // 대응 계좌 0 = 덮을 실사가 없다 → 덮이지 않는다.
      for (final String? alias in <String?>[null, '옛계좌']) {
        expect(
          gap(const <String, TradeDate>{}, alias, accounts: const <String>[]),
          7,
          reason: '$alias',
        );
      }
    });

    test('🔴 덮이지 않은 만료가 여럿 = 가장 이른 마감부터 센다', () {
      // 마감 09-01 · 09-07(둘 다 일반 · 덮임 0) · 창 = 09-02 ~ 09-10 → 09-01 뒤 = 09-02 · 03 · 04 · 07 · 08 · 09 · 10 = 7
      // (09-07 부터면 08 · 09 · 10 = 3).
      expect(
        selfAuditUnprocessedGapOf(
          lapsed: const <LapsedAdvice>[
            LapsedAdvice(deadline: TradeDate('2026-09-07'), accountAlias: '일반'),
            LapsedAdvice(deadline: TradeDate('2026-09-01'), accountAlias: '일반'),
          ],
          windows: const <AdviceWindow>[
            AdviceWindow(
              from: TradeDate('2026-09-02'),
              until: TradeDate('2026-09-10'),
            ),
          ],
          latestZeroError: const <String, TradeDate>{},
          accounts: _accounts,
          today: const TradeDate('2026-09-10'),
          kr: _kr,
        ),
        7,
      );
    });

    test('만료 안내 0 = 0 · 달력 밖 = null(세지 않는다)', () {
      expect(
        selfAuditUnprocessedGapOf(
          lapsed: const <LapsedAdvice>[],
          windows: const <AdviceWindow>[],
          latestZeroError: const <String, TradeDate>{},
          accounts: _accounts,
          today: const TradeDate('2026-09-10'),
          kr: _kr,
        ),
        0,
      );
      expect(
        selfAuditUnprocessedGapOf(
          lapsed: const <LapsedAdvice>[
            LapsedAdvice(deadline: TradeDate('2026-09-01'), accountAlias: '일반'),
          ],
          windows: const <AdviceWindow>[
            AdviceWindow(
              from: TradeDate('2026-09-01'),
              until: TradeDate('2099-12-31'),
            ),
          ],
          latestZeroError: const <String, TradeDate>{},
          accounts: _accounts,
          today: const TradeDate('2099-12-31'),
          kr: _kr,
        ),
        isNull,
      );
    });

    test('실사 갭 = 가장 큰 계좌 · 같으면 계좌 차례 앞 · 기록 0 = null', () {
      final SelfAuditGap? g = selfAuditGapOf(
        accounts: _accounts,
        lastVerified: const <String, TradeDate>{
          '일반': TradeDate('2026-06-30'),
          '연금저축': TradeDate('2026-07-31'),
        },
        today: const TradeDate('2026-09-01'),
      );
      expect((g?.accountAlias, g?.days), ('일반', 63));
      final SelfAuditGap? tie = selfAuditGapOf(
        accounts: _accounts,
        lastVerified: const <String, TradeDate>{
          '일반': TradeDate('2026-08-31'),
          '연금저축': TradeDate('2026-08-31'),
        },
        today: const TradeDate('2026-09-01'),
      );
      expect((tie?.accountAlias, tie?.days), ('일반', 1));
      expect(
        selfAuditGapOf(
          accounts: _accounts,
          lastVerified: const <String, TradeDate>{},
          today: const TradeDate('2026-09-01'),
        ),
        isNull,
      );
    });

    test('카운터 줄 = 투자 안내 2줄(차례 미처리 → 실사) · 그 밖 0줄 · 신뢰 시각 모름 = 세지 않았다는 2줄', () {
      final List<String> l = selfAuditCounterLinesOf(
        operatingMode: OperatingMode.advisory,
        trustedKnown: true,
        unprocessed: 6,
        auditGap: const SelfAuditGap('일반', 63),
      );
      expect(l, <String>[
        '기록하지 않은 안내: 기록 없이 끝난 안내부터 6거래일(안내가 없던 날은 빼고 셉니다)',
        '잔고 점검 간격: 일반 계좌 마지막 잔고 점검 뒤 63일',
      ]);
      expect(
        selfAuditCounterLinesOf(
          operatingMode: OperatingMode.advisory,
          trustedKnown: true,
          unprocessed: 0,
          auditGap: null,
        ),
        <String>['기록하지 않은 안내: 0거래일', '잔고 점검 간격: 아직 잔고 점검 기록이 없습니다'],
      );
      expect(
        selfAuditCounterLinesOf(
          operatingMode: OperatingMode.autoTrade,
          trustedKnown: true,
          unprocessed: 6,
          auditGap: const SelfAuditGap('일반', 1),
        ),
        isEmpty,
      );
      expect(
        selfAuditCounterLinesOf(
          operatingMode: null,
          trustedKnown: true,
          unprocessed: 0,
          auditGap: null,
        ),
        isEmpty,
      );
      expect(
        selfAuditCounterLinesOf(
          operatingMode: OperatingMode.advisory,
          trustedKnown: false,
          unprocessed: 3,
          auditGap: const SelfAuditGap('일반', 1),
        ),
        <String>[
          SelfAuditResolveTexts.unprocessedUnknown,
          SelfAuditResolveTexts.auditGapUnknown,
        ],
      );
      expect(
        selfAuditCounterLinesOf(
          operatingMode: OperatingMode.advisory,
          trustedKnown: true,
          unprocessed: null,
          auditGap: null,
        ).first,
        SelfAuditResolveTexts.unprocessedUnknown,
      );
    });
  });

  group('ⓒ 플래그 발동 · 해제(K321 ① ④)', () {
    test('🔴 문턱 null(미결 118 ⓐ 대기) = 발동 0 · 투자 안내 ∧ 갭 ≥ 문턱만', () {
      for (final int gap in <int>[0, 5, 1000]) {
        expect(
          adviceLedgerUnverifiedRaiseOf(
            operatingMode: OperatingMode.advisory,
            unprocessedGap: gap,
            thresholdTradingDays: null,
          ),
          isFalse,
        );
      }
      expect(
        adviceLedgerUnverifiedRaiseOf(
          operatingMode: OperatingMode.advisory,
          unprocessedGap: 3,
          thresholdTradingDays: 3,
        ),
        isTrue,
      );
      expect(
        adviceLedgerUnverifiedRaiseOf(
          operatingMode: OperatingMode.advisory,
          unprocessedGap: 2,
          thresholdTradingDays: 3,
        ),
        isFalse,
      );
      expect(
        adviceLedgerUnverifiedRaiseOf(
          operatingMode: OperatingMode.autoTrade,
          unprocessedGap: 9,
          thresholdTradingDays: 3,
        ),
        isFalse,
      );
      expect(
        adviceLedgerUnverifiedRaiseOf(
          operatingMode: OperatingMode.advisory,
          unprocessedGap: null,
          thresholdTradingDays: 3,
        ),
        isFalse,
      );
      expect(
        () => adviceLedgerUnverifiedRaiseOf(
          operatingMode: OperatingMode.advisory,
          unprocessedGap: 1,
          thresholdTradingDays: 0,
        ),
        throwsArgumentError,
      );
    });

    test('해제 = 대응 계좌 전부 발동한 날 이후 기준일 0오차 · 계좌 0 = 풀지 않음', () {
      bool rel(Map<String, TradeDate> z, {List<String> accounts = _accounts}) =>
          adviceLedgerUnverifiedReleaseOf(
            flagSetAtUtc: _flagAt,
            accounts: accounts,
            latestZeroError: z,
            zeroErrorFiledAtUtc: _filedAfter,
            lastVerified: z,
            openDiffAccounts: const <String>{},
          );
      expect(rel(const <String, TradeDate>{}), isFalse);
      expect(
        rel(const <String, TradeDate>{
          '일반': TradeDate('2026-09-30'),
          '연금저축': TradeDate('2026-08-31'),
        }),
        isFalse,
      );
      expect(
        rel(const <String, TradeDate>{
          '일반': TradeDate('2026-09-30'),
          '연금저축': TradeDate('2026-09-30'),
        }),
        isTrue,
      );
      expect(
        rel(const <String, TradeDate>{
          '일반': TradeDate('2026-09-01'),
          '연금저축': TradeDate('2026-09-01'),
        }),
        isTrue,
      );
      expect(
        rel(const <String, TradeDate>{}, accounts: const <String>[]),
        isFalse,
      );
    });

    test('🔴 R291 해제 — 마지막 실사가 0오차가 아니거나 열린 차이가 남은 대응 계좌가 하나라도 있으면 풀지 않는다', () {
      const Map<String, TradeDate> zero = <String, TradeDate>{
        '일반': TradeDate('2026-09-30'),
        '연금저축': TradeDate('2026-10-30'),
      };
      bool rel({
        Map<String, TradeDate> last = zero,
        Set<String> open = const <String>{},
        List<String> accounts = _accounts,
      }) => adviceLedgerUnverifiedReleaseOf(
        flagSetAtUtc: _flagAt,
        accounts: accounts,
        latestZeroError: zero,
        zeroErrorFiledAtUtc: _filedAfter,
        lastVerified: last,
        openDiffAccounts: open,
      );
      expect(rel(), isTrue);
      for (final String a in _accounts) {
        expect(
          rel(
            last: <String, TradeDate>{
              ...zero,
              a: const TradeDate('2026-11-30'),
            },
          ),
          isFalse,
          reason: '$a 마지막 실사 = 차이',
        );
        expect(rel(open: <String>{a}), isFalse, reason: '$a 열린 차이');
        final Map<String, TradeDate> none = <String, TradeDate>{...zero}
          ..remove(a);
        expect(rel(last: none), isFalse, reason: '$a 마지막 실사 모름 = 닫힌 쪽');
      }
      // 🔴 R392 — 대응에서 빠진 계좌: 열린 차이가 남았으면 막는다(그 계좌의 L-3 가 열려 닫을 길이 있다) · 차이가 없으면 마지막
      // 실사는 보지 않는다.
      const Map<String, TradeDate> withOld = <String, TradeDate>{
        ...zero,
        '옛계좌': TradeDate('2026-11-30'),
      };
      expect(rel(last: withOld, open: const <String>{'옛계좌'}), isFalse);
      expect(rel(last: withOld), isTrue);
      expect(
        rel(
          last: withOld,
          open: const <String>{'옛계좌'},
          accounts: const <String>[],
        ),
        isFalse,
        reason: '대응 계좌 0 = 풀지 않는다 그대로',
      );
    });

    test('🔴 R392 실사 링크 — 대응에서 빠졌지만 열린 차이가 남은 계좌 = 대응 계좌 뒤 · 별칭 차례 · 플래그가 없어도 · 낼 수 있는 달(미결 282)', () {
      List<String> links({
        DateTime? flagAt,
        Set<String> open = const <String>{'옛나', '옛가'},
        Map<String, TradeDate> last = const <String, TradeDate>{
          '옛가': TradeDate('2026-08-31'),
          '옛나': TradeDate('2026-07-31'),
        },
        List<String> accounts = _accounts,
        DateTime? now,
      }) => <String>[
        for (final LinkAction l in selfAuditLinksOf(
          flagSetAtUtc: flagAt,
          accounts: accounts,
          latestZeroError: const <String, TradeDate>{},
          zeroErrorFiledAtUtc: const <String, DateTime>{},
          lastVerified: last,
          openDiffAccounts: open,
          trustedNowUtc: now,
          kr: _kr,
        ))
          l.deepLink,
      ];
      // 플래그 없음 — 마지막 실사 다음 달 · 그 달이 지났으면 지금 낼 수 있는 달.
      expect(links(), <String>[
        'aaq://ledger/self-report/2026-09/옛가',
        'aaq://ledger/self-report/2026-08/옛나',
      ]);
      expect(links(now: DateTime.utc(2026, 12, 1)), <String>[
        'aaq://ledger/self-report/2026-11/옛가',
        'aaq://ledger/self-report/2026-11/옛나',
      ]);
      // 플래그 — 대응 계좌 먼저 · 빠진 계좌도 발동한 달부터.
      expect(links(flagAt: DateTime.utc(2026, 10, 5)), <String>[
        for (final String a in _accounts) 'aaq://ledger/self-report/2026-10/$a',
        'aaq://ledger/self-report/2026-10/옛가',
        'aaq://ledger/self-report/2026-10/옛나',
      ]);
      // 대응 계좌의 열린 차이 = 플래그가 없으면 링크 없음(월말 실사가 연다) · 대응 계좌 0 · 실사 줄 없는 차이 = 링크 없음.
      expect(links(open: _accounts.toSet()), isEmpty);
      expect(links(accounts: const <String>[]), isEmpty);
      expect(links(last: const <String, TradeDate>{}), isEmpty);
    });

    test('🔴 R392 해제 규칙 문장 — 빠진 계좌에 열린 차이가 남았으면 그 계좌를 이름으로 · 없으면 그대로', () {
      expect(
        SelfAuditResolveTexts.releaseRuleLeftover(const <String>['옛가', '옛나']),
        '연결된 계좌를 모두 점검해 차이가 0이고, 연결에서 빠진 옛가 계좌 · 옛나 계좌의 남은 차이도 점검으로 해결되어야 자동으로 풀립니다. 직접 풀 수는 없습니다.',
      );
      String rule(List<String> leftover) => selfAuditResolveVmOf(
        leftoverAccounts: leftover,
        flagSetAtUtc: _flagAt,
        counterLines: const <String>[],
        openDiffs: const <StoredLedgerDiff>[],
        auditLinks: const <LinkAction>[],
        held: const <StoredHeldCommand>[],
        integrityActive: false,
        confirmReady: false,
        nowUtc: _now,
      ).releaseRuleText;
      expect(rule(const <String>[]), SelfAuditResolveTexts.releaseRule);
      expect(
        rule(const <String>['옛가']),
        SelfAuditResolveTexts.releaseRuleLeftover(const <String>['옛가']),
      );
    });

    test('🔴 R302 해제 — 0오차 실사를 낸 시각이 발동 시각 뒤일 때만 센다(같은 시각 · 모름 = 세지 않음) · 발동한 날 = 한국 날', () {
      // 발동 = 2026-09-30 20:30 KST(9월 기준일과 같은 날).
      final DateTime raised = DateTime.utc(2026, 9, 30, 11, 30);
      bool rel({
        Map<String, DateTime>? filed,
        DateTime? at,
        String asOf = '2026-09-30',
        List<String> accounts = _accounts,
      }) {
        final Map<String, TradeDate> z = <String, TradeDate>{
          for (final String a in _accounts) a: TradeDate(asOf),
        };
        return adviceLedgerUnverifiedReleaseOf(
          flagSetAtUtc: at ?? raised,
          accounts: accounts,
          latestZeroError: z,
          zeroErrorFiledAtUtc: filed ?? _filedAfter,
          lastVerified: z,
          openDiffAccounts: const <String>{},
        );
      }

      expect(rel(), isTrue);
      for (final String a in _accounts) {
        for (final (int, bool) c in <(int, bool)>[
          (-1, false),
          (0, false),
          (1, true),
        ]) {
          expect(
            rel(
              filed: <String, DateTime>{
                ..._filedAfter,
                a: raised.add(Duration(microseconds: c.$1)),
              },
            ),
            c.$2,
            reason: '$a ${c.$1}µs',
          );
        }
        expect(
          rel(filed: <String, DateTime>{..._filedAfter}..remove(a)),
          isFalse,
          reason: '$a 낸 시각 모름 = 닫힌 쪽',
        );
      }
      // 현지 시각으로 와도 같은 순간으로 견준다(낸 시각 쪽 · 발동 시각 쪽 · 앞뒤 둘 다).
      for (final (int, bool) c in <(int, bool)>[(-1, false), (1, true)]) {
        final DateTime t = raised.add(Duration(seconds: c.$1));
        Map<String, DateTime> all(DateTime x) => <String, DateTime>{
          for (final String a in _accounts) a: x,
        };
        expect(rel(filed: all(t.toLocal())), c.$2, reason: '낸 시각 ${c.$1}s');
        expect(
          rel(filed: all(t), at: raised.toLocal()),
          c.$2,
          reason: '발동 시각 ${c.$1}s',
        );
      }
      // 낸 시각만 뒤여도 기준일이 발동일 앞이면 세지 않는다 · 한국 날 = 15:00Z 부터 다음 날.
      expect(rel(asOf: '2026-09-29'), isFalse);
      expect(rel(at: DateTime.utc(2026, 9, 30, 14, 59)), isTrue);
      expect(rel(at: DateTime.utc(2026, 9, 30, 15)), isFalse);
      expect(
        rel(at: DateTime.utc(2026, 9, 29, 15), asOf: '2026-09-30'),
        isTrue,
      );
      // 대응 밖 계좌의 낸 시각은 보지 않는다.
      expect(
        rel(
          filed: <String, DateTime>{
            ..._filedAfter,
            '옛계좌': raised.subtract(const Duration(days: 1)),
          },
        ),
        isTrue,
      );
    });

    test('🔴 R302 실사 링크 — 발동 앞에 낸 같은 날 실사 = 그 계좌의 다음 달(해제와 같은 한 셈) · 발동 뒤에 냈으면 링크 없음', () {
      final DateTime raised = DateTime.utc(2026, 9, 30, 11, 30);
      const Map<String, TradeDate> z = <String, TradeDate>{
        '일반': TradeDate('2026-09-30'),
        '연금저축': TradeDate('2026-09-30'),
      };
      List<String> links(
        Map<String, DateTime> filed, {
        Map<String, TradeDate> zero = z,
      }) => <String>[
        for (final LinkAction l in selfAuditLinksOf(
          flagSetAtUtc: raised,
          accounts: _accounts,
          latestZeroError: zero,
          zeroErrorFiledAtUtc: filed,
          lastVerified: zero,
          openDiffAccounts: const <String>{},
          trustedNowUtc: raised,
          kr: _kr,
        ))
          l.deepLink,
      ];
      expect(links(_filedAfter), isEmpty);
      for (final String a in _accounts) {
        for (final DateTime t in <DateTime>[
          raised,
          raised.subtract(const Duration(hours: 4)),
        ]) {
          expect(links(<String, DateTime>{..._filedAfter, a: t}), <String>[
            'aaq://ledger/self-report/2026-10/$a',
          ], reason: '$a $t');
        }
      }
      expect(links(const <String, DateTime>{}), <String>[
        for (final String a in _accounts) 'aaq://ledger/self-report/2026-10/$a',
      ]);
      // 아직 그 달을 실사하지 않은 계좌 = 그 달(발동 뒤에 내면 세인다).
      expect(
        links(
          const <String, DateTime>{},
          zero: const <String, TradeDate>{'일반': TradeDate('2026-09-30')},
        ),
        <String>[
          'aaq://ledger/self-report/2026-10/일반',
          'aaq://ledger/self-report/2026-09/연금저축',
        ],
      );
    });

    test('🔴 R317 실사 링크 — 해제에 필요한 달이 지났으면 지금 낼 수 있는 달 · 아직 앞이면 그 달 · 모름 = 그 달(막다른 길 0 · 미결 280)', () {
      List<String> links(
        DateTime? now, {
        DateTime? flagAt,
        Map<String, TradeDate> last = const <String, TradeDate>{},
      }) => <String>[
        for (final LinkAction l in selfAuditLinksOf(
          flagSetAtUtc: flagAt ?? DateTime.utc(2026, 8, 20),
          accounts: _accounts,
          latestZeroError: const <String, TradeDate>{},
          zeroErrorFiledAtUtc: const <String, DateTime>{},
          lastVerified: last,
          openDiffAccounts: const <String>{},
          trustedNowUtc: now,
          kr: _kr,
        ))
          l.deepLink,
      ];
      List<String> both(String m) => <String>[
        for (final String a in _accounts) 'aaq://ledger/self-report/$m/$a',
      ];
      expect(links(null), both('2026-08'));
      // 아직 8월도 닫히지 않음 · 8월이 마지막 = 8월.
      expect(links(DateTime.utc(2026, 8, 21)), both('2026-08'));
      expect(links(DateTime.utc(2026, 8, 31, 9)), both('2026-08'));
      expect(links(DateTime.utc(2026, 9, 30, 8, 59)), both('2026-08'));
      // 9월을 낼 수 있는 순간부터 = 9월 · 그 뒤로도 늘 지금 낼 수 있는 달.
      expect(links(DateTime.utc(2026, 9, 30, 9)), both('2026-09'));
      expect(links(DateTime.utc(2026, 12, 1)), both('2026-11'));
      // 발동한 달이 아직 앞이면 = 그 달(지금 낼 수 있는 이른 달로 보내지 않는다 — 해제에 세이지 않는다).
      expect(
        links(DateTime.utc(2026, 9, 2), flagAt: DateTime.utc(2026, 9, 1)),
        both('2026-09'),
      );
      // 계좌마다 — 이미 낸 달 다음이 기준이다.
      expect(
        links(
          DateTime.utc(2026, 12, 1),
          last: const <String, TradeDate>{'일반': TradeDate('2026-11-30')},
        ),
        <String>[
          'aaq://ledger/self-report/2026-12/일반',
          'aaq://ledger/self-report/2026-11/연금저축',
        ],
      );
      expect(
        links(
          DateTime.utc(2026, 12, 1),
          last: const <String, TradeDate>{'일반': TradeDate('2026-08-31')},
        ),
        both('2026-11'),
      );
    });

    test(
      '🔴 R291 열린 차이 계좌 = 자가 보고 쌍 · OPEN 만(축 무관) · 다른 쌍 · 닫힌 행 · 계좌 없는 행 = 빠짐',
      () {
        final StoredLedgerDiff open = _diff('a', alias: '일반');
        final StoredLedgerDiff noAlias = StoredLedgerDiff(
          diffId: 'n',
          pair: open.pair,
          axis: open.axis,
          authoredDate: open.authoredDate,
          delta: '{"axis":"QUANTITY"}',
          deltaLabel: open.deltaLabel,
          severity: open.severity,
          status: open.status,
          detectedAtUtc: open.detectedAtUtc,
          applicable: true,
        );
        expect(selfAuditOpenDiffAccountsOf(<StoredLedgerDiff>[open]), <String>{
          '일반',
        });
        for (final LedgerAxis x in LedgerAxis.values) {
          expect(
            selfAuditOpenDiffAccountsOf(<StoredLedgerDiff>[
              _diff('x', alias: '일반', axis: x),
            ]),
            <String>{'일반'},
            reason: x.wire,
          );
        }
        expect(
          selfAuditOpenDiffAccountsOf(<StoredLedgerDiff>[
            _diff('b', alias: '연금저축', status: DiffStatus.resolved),
            _diff('c', alias: '연금저축', status: DiffStatus.accepted),
            for (final LedgerPair p in LedgerPair.values)
              if (p != LedgerPair.canonSelfReport) _diff('p', pair: p),
            noAlias,
          ]),
          isEmpty,
        );
      },
    );

    test('🔴 R291 실사는 대조한 축의 차이만 닫는다 — 현금 = 대조한 때만 · 체결 줄 · 체인 해시 = 닫지 않음', () {
      const Map<LedgerAxis, Set<SelfReportCashCheck>> closes =
          <LedgerAxis, Set<SelfReportCashCheck>>{
            LedgerAxis.quantity: <SelfReportCashCheck>{
              SelfReportCashCheck.compared,
              SelfReportCashCheck.noTolerance,
              SelfReportCashCheck.ledgerUnknown,
            },
            LedgerAxis.cash: <SelfReportCashCheck>{
              SelfReportCashCheck.compared,
            },
            LedgerAxis.executionRow: <SelfReportCashCheck>{},
            LedgerAxis.chainHash: <SelfReportCashCheck>{},
          };
      expect(closes.keys.toSet(), LedgerAxis.values.toSet());
      for (final LedgerAxis a in LedgerAxis.values) {
        for (final SelfReportCashCheck c in SelfReportCashCheck.values) {
          expect(
            selfReportAuditClosesAxis(a, c),
            closes[a]!.contains(c),
            reason: '${a.wire} ${c.wire}',
          );
        }
      }
    });

    test(
      '해제에 필요한 달 = 기준일 ≥ 발동일인 첫 달 · 실사 링크 = 아직 0오차 없는 계좌 · 이미 실사한 달 = 그 뒤 첫 달',
      () {
        expect(
          selfAuditReleaseMonthOf(const TradeDate('2026-09-01'), _kr),
          '2026-09',
        );
        // 08-31(월) = 8월 마지막 세션 → 8월 기준일 = 발동일 → 8월.
        expect(
          selfAuditReleaseMonthOf(const TradeDate('2026-08-31'), _kr),
          '2026-08',
        );
        // 토요일 발동(10-31) → 10월 기준일(10-30) < 발동일 → 11월.
        expect(
          selfAuditReleaseMonthOf(const TradeDate('2026-10-31'), _kr),
          '2026-11',
        );
        List<String> links(
          Map<String, TradeDate> zero,
          Map<String, TradeDate> last, {
          bool flag = true,
          Set<String> open = const <String>{},
        }) => <String>[
          for (final LinkAction l in selfAuditLinksOf(
            flagSetAtUtc: flag ? _flagAt : null,
            accounts: _accounts,
            latestZeroError: zero,
            zeroErrorFiledAtUtc: _filedAfter,
            lastVerified: last,
            openDiffAccounts: open,
            trustedNowUtc: null,
            kr: _kr,
          ))
            '${l.label} ${l.deepLink}',
        ];
        expect(
          links(
            const <String, TradeDate>{'연금저축': TradeDate('2026-09-30')},
            const <String, TradeDate>{'연금저축': TradeDate('2026-09-30')},
          ),
          <String>['일반 계좌 잔고 점검 하기 aaq://ledger/self-report/2026-09/일반'],
        );
        // 0오차라도 기준일이 발동일 앞이면 = 아직 필요하다.
        expect(
          links(
            const <String, TradeDate>{
              '일반': TradeDate('2026-08-31'),
              '연금저축': TradeDate('2026-09-30'),
            },
            const <String, TradeDate>{
              '일반': TradeDate('2026-08-31'),
              '연금저축': TradeDate('2026-09-30'),
            },
          ),
          <String>['일반 계좌 잔고 점검 하기 aaq://ledger/self-report/2026-09/일반'],
        );
        // 발동 앞 기준일만 실사 = 해제에 필요한 첫 달 그대로 · 그 달을 차이로 마쳤으면 = 다음 달(같은 달 다시 실사 없음).
        expect(
          links(const <String, TradeDate>{}, const <String, TradeDate>{
            '일반': TradeDate('2026-08-31'),
            '연금저축': TradeDate('2026-09-30'),
          }),
          <String>[
            '일반 계좌 잔고 점검 하기 aaq://ledger/self-report/2026-09/일반',
            '연금저축 계좌 잔고 점검 하기 aaq://ledger/self-report/2026-10/연금저축',
          ],
        );
        expect(
          links(
            const <String, TradeDate>{},
            const <String, TradeDate>{},
            flag: false,
          ),
          isEmpty,
        );
        // 🔴 R291 — 0오차 뒤의 실사가 차이(마지막 실사 > 0오차) · 열린 차이가 남음 = 그 뒤 달의 링크(막다른 길로 두지 않는다).
        const Map<String, TradeDate> both = <String, TradeDate>{
          '일반': TradeDate('2026-09-30'),
          '연금저축': TradeDate('2026-09-30'),
        };
        expect(links(both, both), isEmpty);
        expect(
          links(both, const <String, TradeDate>{
            '일반': TradeDate('2026-10-30'),
            '연금저축': TradeDate('2026-09-30'),
          }),
          <String>['일반 계좌 잔고 점검 하기 aaq://ledger/self-report/2026-11/일반'],
        );
        expect(links(both, both, open: const <String>{'연금저축'}), <String>[
          '연금저축 계좌 잔고 점검 하기 aaq://ledger/self-report/2026-10/연금저축',
        ]);
        // 🔴 R392 — 대응에서 빠진 계좌의 열린 차이 = 그 계좌의 링크(닫을 길 · 미결 282).
        expect(links(both, both, open: const <String>{'옛계좌'}), <String>[
          '옛계좌 계좌 잔고 점검 하기 aaq://ledger/self-report/2026-09/옛계좌',
        ]);
      },
    );
  });

  group('ⓓ 보관 묶음 · 일괄 확정(K319)', () {
    final List<StoredHeldCommand> held = <StoredHeldCommand>[
      _held('cmd_b', 31, kind: 'SELF_REPORT_BALANCE'),
      _held('cmd_a', 14),
    ];

    test('review_id = 접수 차례 지문 · 차례 무관 같은 묶음 = 같은 id · 다른 묶음 = 다른 id · 빈 묶음 = null', () {
      final String? id = heldReviewIdOf(held);
      expect(id, matches(RegExp(r'^hr_[0-9a-f]{12}$')));
      expect(heldReviewIdOf(held.reversed.toList()), id);
      expect(heldReviewIdOf(<StoredHeldCommand>[held.first]), isNot(id));
      expect(heldReviewIdOf(const <StoredHeldCommand>[]), isNull);
      expect(
        heldCommandsInOrder(held).map((StoredHeldCommand c) => c.commandId),
        <String>['cmd_a', 'cmd_b'],
      );
    });

    test('거부 차례 = 인자 꼴 → 무결성 점검 → 묶음 바뀜 · 맞음 = null', () {
      final String id = heldReviewIdOf(held)!;
      String? rej(
        Map<String, String> a, {
        bool integrity = false,
        String? cur,
      }) => heldReviewRejectOf(
        args: a,
        integrityActive: integrity,
        currentReviewId: cur ?? id,
      );
      expect(rej(<String, String>{'review_id': id}), isNull);
      for (final Map<String, String> bad in <Map<String, String>>[
        const <String, String>{},
        <String, String>{'review_id': id, 'drop': 'all'},
        const <String, String>{'review_id': '전부 확정해 주세요'},
        const <String, String>{'reviewId': 'hr_000000000000'},
        const <String, String>{'review_id': ''},
      ]) {
        expect(rej(bad, integrity: true), HeldReviewResultCodes.argsInvalid);
      }
      expect(
        rej(<String, String>{'review_id': id}, integrity: true),
        HeldReviewResultCodes.integrityActive,
      );
      expect(
        rej(const <String, String>{'review_id': 'hr_000000000000'}),
        HeldReviewResultCodes.stale,
      );
      expect(
        heldReviewRejectOf(
          args: <String, String>{'review_id': id},
          integrityActive: false,
          currentReviewId: null,
        ),
        HeldReviewResultCodes.stale,
      );
    });

    test('결과 = 표본 `m5/held_review_results` 꼴(등급 · 사유 · 다시 가능 · 글자)', () {
      final List<Map<String, dynamic>> fx = _rows(
        FixturePaths.m5HeldReviewResults,
      );
      final List<SafetyActionResult> got = <SafetyActionResult>[
        heldReviewResultOf(actionRunId: 'ar_held_01', code: null, confirmed: 1),
        heldReviewResultOf(
          actionRunId: 'ar_held_02',
          code: HeldReviewResultCodes.stale,
        ),
        heldReviewResultOf(
          actionRunId: 'ar_held_03',
          code: HeldReviewResultCodes.integrityActive,
        ),
        heldReviewResultOf(
          actionRunId: 'ar_held_04',
          code: HeldReviewResultCodes.argsInvalid,
        ),
        heldReviewResultOf(
          actionRunId: 'ar_held_05',
          code: HeldReviewResultCodes.notReplayable,
        ),
      ];
      expect(fx, hasLength(got.length));
      for (int i = 0; i < fx.length; i++) {
        final SafetyActionResult want = SafetyActionResult.fromJson(fx[i]);
        expect(got[i].id, want.id);
        expect(got[i].level, want.level);
        expect(got[i].reasonCode, want.reasonCode);
        expect(got[i].retryable, want.retryable);
        expect(got[i].handoffRoute, isNull);
      }
      // 거부 글자 = 표본 · 🔴 확정 글자 = 표본(«보통 접수 규칙으로 처리합니다»)과 다르다 — 처리하는 곳이 없는 종류가 있다(미결 259).
      expect(
        got.skip(1).map((SafetyActionResult r) => r.headline),
        fx
            .skip(1)
            .map(
              (Map<String, dynamic> r) =>
                  _strip(SafetyActionResult.fromJson(r).headline),
            ),
      );
      expect(
        got.first.headline,
        '보관된 요청 1건을 접수로 되돌렸습니다. 같은 요청이 다시 들어와야 처리됩니다.',
      );
      final SafetyActionResult bio = heldReviewResultOf(
        actionRunId: 'x',
        code: SettingsResultCodes.biometricUnavailable,
      );
      expect(
        (bio.level, bio.reasonCode, bio.retryable, bio.headline),
        (
          UiLevel.blocked,
          'BIOMETRIC_UNAVAILABLE',
          false,
          '생체 인증을 하지 못해 확정하지 않았습니다. 보관된 요청은 그대로 남습니다.',
        ),
      );
      expect(
        () => heldReviewResultOf(actionRunId: 'x', code: 'NOPE'),
        throwsArgumentError,
      );
    });

    test('보관 행 글자 = 종류 · 요약(원문 없음 — 초안 · 처리를 지어내지 않는다) · 접수 시각 · 상태', () {
      final HeldCommandRow r = heldCommandRowOf(_held('cmd_a', 14));
      expect(r.kindLabel, '체결 직접 기록');
      expect(r.receivedAtText, '2026-09-02 10:14 접수');
      expect(r.stateLabel, '보관: 장부 점검 뒤 확정');
      for (final CommandKind k in CommandKind.values) {
        final HeldCommandRow h = heldCommandRowOf(_held('k', 1, kind: k.wire));
        expect(h.summaryText, '요청의 원래 내용은 장부에 없고, 접수했다는 기록만 남아 있습니다');
        expect(h.summaryText, isNot(contains('초안')));
      }
      expect(
        SelfAuditResolveTexts.kindLabel('SELF_REPORT_BALANCE'),
        '정기 잔고 점검 제출',
      );
      expect(SelfAuditResolveTexts.kindLabel('NOT_A_KIND'), '기록 요청');
      for (final CommandKind k in CommandKind.values) {
        expect(SelfAuditResolveTexts.kindLabel(k.wire), isNot('기록 요청'));
      }
    });
  });

  group('ⓐ `M5-13` VM(K318 · 불변식 C-70 ②)', () {
    void invariants(SelfAuditResolveVm v) {
      expect(v.diffsEmptyLabel != null, v.diffs.isEmpty);
      expect(v.heldEmptyLabel != null, v.heldCommands.isEmpty);
      if (v.confirmHeld != null) {
        expect(v.heldCommands, isNotEmpty);
        expect(v.heldBlockedText, isNull);
        expect(v.confirmHeld!.id, SafetyActionId.heldCommandsConfirm);
        expect(v.confirmHeld!.args.keys.toSet(), <String>{'review_id'});
      }
      if (v.heldBlockedText != null) {
        expect(v.confirmHeld, isNull);
        expect(v.heldCommands, isNotEmpty);
      }
      expect(<int>{0, 2}, contains(v.counterLines.length));
      for (final LedgerDiffRow r in v.diffs) {
        expect(r.pair, LedgerPair.canonSelfReport);
        expect(r.status, DiffStatus.open);
      }
      for (final LinkAction l in v.auditLinks) {
        expect(l.deepLink, startsWith('aaq://ledger/self-report/'));
      }
      expect(v.releaseRuleText, contains('직접 풀 수는 없습니다'));
    }

    test('표본 open 꼴 — 플래그 · 카운터 2 · 차이(수량 → 현금) · 실사 링크 · 보관 1 · 확정', () {
      final SelfAuditResolveVm want = SelfAuditResolveVm.fromJson(
        _rows(FixturePaths.m5SelfAuditResolveOpen).single,
      );
      final List<String> counters = selfAuditCounterLinesOf(
        operatingMode: OperatingMode.advisory,
        trustedKnown: true,
        unprocessed: 6,
        auditGap: const SelfAuditGap('일반', 63),
      );
      final SelfAuditResolveVm v = selfAuditResolveVmOf(
        leftoverAccounts: const <String>[],
        flagSetAtUtc: DateTime.utc(2026, 9, 1, 0, 30),
        counterLines: counters,
        openDiffs: <StoredLedgerDiff>[
          _diff('ld_sr_cash', axis: LedgerAxis.cash),
          _diff('ld_sr_qty'),
          _diff('ld_sr_closed', status: DiffStatus.resolved),
          _diff('ld_broker', pair: LedgerPair.canonBroker),
        ],
        auditLinks: const <LinkAction>[
          LinkAction(
            label: '일반 계좌 잔고 점검 하기',
            deepLink: 'aaq://ledger/self-report/2026-09/일반',
          ),
        ],
        held: <StoredHeldCommand>[_held('cmd_20260902_0101', 14)],
        integrityActive: false,
        confirmReady: true,
        nowUtc: _now,
      );
      invariants(v);
      expect(v.headline, _strip(want.headline));
      expect(v.level, want.level);
      expect(v.flagLine, _strip(want.flagLine));
      expect(v.releaseRuleText, _strip(want.releaseRuleText));
      expect(v.diffs.map((LedgerDiffRow r) => r.axis), <LedgerAxis>[
        LedgerAxis.quantity,
        LedgerAxis.cash,
      ]);
      expect(
        v.diffs.map((LedgerDiffRow r) => (r.routeLabel, r.actionLink?.label)),
        everyElement((
          want.diffs.first.routeLabel,
          want.diffs.first.actionLink!.label,
        )),
      );
      expect(
        v.heldCommands.single.stateLabel,
        want.heldCommands.single.stateLabel,
      );
      expect(
        v.heldCommands.single.receivedAtText,
        want.heldCommands.single.receivedAtText,
      );
      expect(
        v.heldCommands.single.kindLabel,
        want.heldCommands.single.kindLabel,
      );
      expect(v.confirmHeld?.label, want.confirmHeld?.label);
      // 🆕 R286(미결 259) — 카운터 · 실사 링크 글자 · 목적지도 표본 = 엔진.
      expect(counters, want.counterLines);
      expect(
        selfAuditLinksOf(
          flagSetAtUtc: _flagAt,
          accounts: _accounts,
          latestZeroError: const <String, TradeDate>{},
          zeroErrorFiledAtUtc: const <String, DateTime>{},
          lastVerified: const <String, TradeDate>{
            '연금저축': TradeDate('2026-08-31'),
          },
          openDiffAccounts: const <String>{'연금저축'},
          trustedNowUtc: DateTime.utc(2026, 9, 1, 9),
          kr: _kr,
        ),
        want.auditLinks,
      );
      expect(v.asOf.label, '잔고 점검 기준 2026-09-01 18:00');
      expect(v.asOf.label, want.asOf.label);
      expect(v.asOf.staleAfter, want.asOf.staleAfter);
    });

    test(
      '표본 held_blocked 꼴 — 무결성 점검 중 = 확정 null · 막힘 문장 · 머리 = 보관 · WATCH',
      () {
        final SelfAuditResolveVm want = SelfAuditResolveVm.fromJson(
          _rows(FixturePaths.m5SelfAuditResolveHeldBlocked).single,
        );
        final SelfAuditResolveVm v = selfAuditResolveVmOf(
          leftoverAccounts: const <String>[],
          flagSetAtUtc: null,
          counterLines: selfAuditCounterLinesOf(
            operatingMode: OperatingMode.advisory,
            trustedKnown: true,
            unprocessed: 0,
            auditGap: const SelfAuditGap('일반', 1),
          ),
          openDiffs: const <StoredLedgerDiff>[],
          auditLinks: const <LinkAction>[],
          held: <StoredHeldCommand>[
            _held('cmd_20260902_0102', 31, kind: 'SELF_REPORT_BALANCE'),
            _held('cmd_20260902_0101', 14),
          ],
          integrityActive: true,
          confirmReady: true,
          nowUtc: _now,
        );
        invariants(v);
        expect(v.headline, _strip(want.headline));
        expect(v.level, want.level);
        expect(v.flagLine, _strip(want.flagLine));
        expect(v.confirmHeld, isNull);
        expect(v.heldBlockedText, _strip(want.heldBlockedText!));
        expect(v.diffsEmptyLabel, _strip(want.diffsEmptyLabel!));
        expect(
          v.heldCommands.map((HeldCommandRow h) => (h.commandId, h.kindLabel)),
          <(String, String)>[
            for (final HeldCommandRow h in want.heldCommands)
              (h.commandId, h.kindLabel),
          ],
        );
        expect(v.counterLines.first, want.counterLines.first);
      },
    );

    test('표본 clear 꼴 — 빈 문장 둘 · OK · 확정 · 막힘 0', () {
      final SelfAuditResolveVm want = SelfAuditResolveVm.fromJson(
        _rows(FixturePaths.m5SelfAuditResolveClear).single,
      );
      final SelfAuditResolveVm v = selfAuditResolveVmOf(
        leftoverAccounts: const <String>[],
        flagSetAtUtc: null,
        counterLines: const <String>[],
        openDiffs: const <StoredLedgerDiff>[],
        auditLinks: const <LinkAction>[],
        held: const <StoredHeldCommand>[],
        integrityActive: false,
        confirmReady: true,
        nowUtc: _now,
      );
      invariants(v);
      expect(v.headline, _strip(want.headline));
      expect(v.level, want.level);
      expect(v.heldEmptyLabel, _strip(want.heldEmptyLabel!));
      expect(v.diffsEmptyLabel, _strip(want.diffsEmptyLabel!));
      expect(v.confirmHeld, isNull);
      expect(v.heldBlockedText, isNull);
    });

    test('머리 차례 = 플래그 → 보관(확정 기다림) → 차이 → 없음 · 플래그 섬에도 보관 확정은 선다', () {
      SelfAuditResolveVm vm({
        DateTime? flag,
        List<StoredHeldCommand> held = const <StoredHeldCommand>[],
        List<StoredLedgerDiff> diffs = const <StoredLedgerDiff>[],
      }) => selfAuditResolveVmOf(
        leftoverAccounts: const <String>[],
        flagSetAtUtc: flag,
        counterLines: const <String>[],
        openDiffs: diffs,
        auditLinks: const <LinkAction>[],
        held: held,
        integrityActive: false,
        confirmReady: true,
        nowUtc: _now,
      );
      final SelfAuditResolveVm heldOnly = vm(
        held: <StoredHeldCommand>[_held('a', 1)],
      );
      expect(heldOnly.headline, '보관된 요청 1건: 확정을 기다립니다');
      expect(heldOnly.level, UiLevel.watch);
      expect(heldOnly.confirmHeld?.label, '보관된 요청 1건 확정');
      final SelfAuditResolveVm diffOnly = vm(
        diffs: <StoredLedgerDiff>[_diff('d')],
      );
      expect(diffOnly.headline, '직접 보고한 잔고 차이 1건 · 다음 점검에서 맞으면 해결됩니다');
      expect(diffOnly.level, UiLevel.watch);
      final SelfAuditResolveVm flagged = vm(
        flag: DateTime.utc(2026, 9, 1, 0, 30),
        held: <StoredHeldCommand>[_held('a', 1)],
      );
      expect(flagged.level, UiLevel.act);
      expect(flagged.confirmHeld, isNotNull);
      invariants(flagged);
    });

    test('🔴 보관 0 = 무결성 점검 중이어도 막힘 문장 0 · 확정 0(불변식 — 막힘 ⇒ 보관 있음)', () {
      final SelfAuditResolveVm v = selfAuditResolveVmOf(
        leftoverAccounts: const <String>[],
        flagSetAtUtc: null,
        counterLines: const <String>[],
        openDiffs: const <StoredLedgerDiff>[],
        auditLinks: const <LinkAction>[],
        held: const <StoredHeldCommand>[],
        integrityActive: true,
        confirmReady: true,
        nowUtc: _now,
      );
      invariants(v);
      expect(v.heldBlockedText, isNull);
      expect(v.confirmHeld, isNull);
      expect(v.heldEmptyLabel, SelfAuditResolveTexts.heldEmpty);
    });

    test('🔴 다시 처리할 수 있는지 확인되지 않음(v1.43 K382 · 미결 267) = 확정 0 · 막힘 문장 · 머리도 확정을 약속하지 않는다 · 무결성 중 = 그 문장이 먼저', () {
      SelfAuditResolveVm vm({required bool integrity, int n = 1}) =>
          selfAuditResolveVmOf(
            leftoverAccounts: const <String>[],
            flagSetAtUtc: null,
            counterLines: const <String>[],
            openDiffs: const <StoredLedgerDiff>[],
            auditLinks: const <LinkAction>[],
            held: <StoredHeldCommand>[
              for (int i = 0; i < n; i++) _held('c$i', i),
            ],
            integrityActive: integrity,
            confirmReady: false,
            nowUtc: _now,
          );
      final SelfAuditResolveVm v = vm(integrity: false);
      invariants(v);
      final SelfAuditResolveVm want = SelfAuditResolveVm.fromJson(
        _rows(FixturePaths.m5SelfAuditResolveHeldNotReplayable).single,
      );
      expect(v.heldBlockedText, _strip(want.heldBlockedText!));
      expect(vm(integrity: false, n: 2).headline, _strip(want.headline));
      expect(v.level, want.level);
      expect(
        v.heldCommands.single.summaryText,
        want.heldCommands.last.summaryText,
      );
      expect(v.confirmHeld, isNull);
      expect(v.heldBlockedText, SelfAuditResolveTexts.heldNotReady);
      expect(v.headline, '보관된 요청 1건: 아직 확정할 수 없습니다');
      expect(v.heldCommands, hasLength(1));
      final SelfAuditResolveVm busy = vm(integrity: true);
      invariants(busy);
      expect(busy.confirmHeld, isNull);
      expect(busy.heldBlockedText, SelfAuditResolveTexts.heldBlocked);
      final SelfAuditResolveVm none = vm(integrity: false, n: 0);
      invariants(none);
      expect(none.heldBlockedText, isNull);
      expect(none.headline, SelfAuditResolveTexts.headlineClear);
    });

    test('🔴 수동 해제 칸 0 — VM 키 = 계약 13키(해제 · 버림 동작 키 없음)', () {
      final Map<String, Object?> j = selfAuditResolveVmOf(
        leftoverAccounts: const <String>[],
        flagSetAtUtc: _now,
        counterLines: const <String>[],
        openDiffs: const <StoredLedgerDiff>[],
        auditLinks: const <LinkAction>[],
        held: <StoredHeldCommand>[_held('a', 1)],
        integrityActive: false,
        confirmReady: true,
        nowUtc: _now,
      ).toJson();
      expect(
        j.keys.any(
          (String k) => k.contains('release') && k != 'release_rule_text',
        ),
        isFalse,
      );
      expect(
        j.keys.any((String k) => k.contains('discard') || k.contains('drop')),
        isFalse,
      );
    });
  });
}
