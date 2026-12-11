// 🆕 계약 v1.51(01 §59 · 미결 321 · K23) — 월간 리포트 발행 알림 판정 시험.
//
// ① 알릴 달 = 지금 닫힌 가장 최근 달(이번 달 → 지난달 차례) · 닫힘 = 한국 오늘 > 그 달 마지막 KR 세션(한국 날 경계 15:00Z) ·
//    개시 0 · 개시 전 = null · 달력 밖 = null(지어내지 않는다) · 그 앞 달을 몰아 알리지 않는다
// ② 코드 갈래 = J-4 대기 ≥ 1 → REVIEW_PENDING · 0 → PUBLISHED · 음수 = 오류
// ③ 낸 곳 = monthly_report_YYYY-MM ↔ 달 · 행 링크 = PUBLISHED ∧ 그 달 낸 곳만 그 달 S7-1(나머지 = 문구 사전 링크)

import 'package:core_engine/core_engine.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';

/// 한국 시각 → UTC.
DateTime _kst(int y, int m, int d, [int h = 0, int min = 0]) =>
    DateTime.utc(y, m, d, h, min).subtract(const Duration(hours: 9));

const Map<String, String> _ends = <String, String>{
  '2026-10': '2026-10-30',
  '2026-11': '2026-11-30',
  '2026-12': '2026-12-30', // 12-31 = 연말 휴장
  '2027-01': '2027-01-29',
};

TradeDate _monthEnd(String m) {
  final String? e = _ends[m];
  if (e == null) throw StateError('달력 밖 $m');
  return TradeDate(e);
}

String? _closed(DateTime now, {String? opening = '2026-11-03'}) =>
    latestClosedReportMonthOf(
      openingDate: opening,
      nowUtc: now,
      monthEndOf: _monthEnd,
    );

void main() {
  group('① 알릴 달', () {
    test('이번 달이 닫히기 전 = 지난달 · 마지막 세션 다음 한국 날 = 이번 달', () {
      expect(_closed(_kst(2026, 12, 15, 18, 30)), '2026-11');
      expect(
        _closed(_kst(2026, 12, 30, 23, 59)),
        '2026-11',
        reason: '월말 세션 날 = 아직',
      );
      expect(
        _closed(_kst(2026, 12, 31, 0, 0)),
        '2026-12',
        reason: '첫 닫힌 달 = 12-31 부터',
      );
      expect(
        _closed(_kst(2027, 1, 4, 18, 30)),
        '2026-12',
        reason: '1월 = 아직 → 12월',
      );
      expect(_closed(_kst(2027, 1, 30, 9)), '2027-01');
    });

    test('개시 0 · 개시 전 = null · 개시 달 = 그 달부터', () {
      expect(_closed(_kst(2026, 12, 31), opening: null), isNull);
      expect(
        _closed(_kst(2026, 12, 15, 18), opening: '2026-12-01'),
        isNull,
        reason: '지난달 = 개시 전 · 이번 달 = 아직',
      );
      expect(_closed(_kst(2026, 12, 31), opening: '2026-12-29'), '2026-12');
      expect(
        _closed(_kst(2027, 1, 4, 18), opening: '2027-01-02'),
        isNull,
        reason: '1월 = 아직 · 12월 = 개시 전',
      );
    });

    test('달력이 이번 달을 덮지 않으면 null(지난달로 건너뛰지 않는다)', () {
      expect(_closed(_kst(2027, 2, 10)), isNull);
    });

    test('그 앞 달을 몰아 알리지 않는다 — 두 달 꺼져 있었어도 가장 최근 달 하나', () {
      expect(_closed(_kst(2027, 1, 30, 9), opening: '2026-10-01'), '2027-01');
    });
  });

  test('② 코드 갈래(K23)', () {
    expect(
      monthlyReportPublishCodeOf(pendingBlindReviews: 0),
      AlertCodes.monthlyReportPublished,
    );
    expect(
      monthlyReportPublishCodeOf(pendingBlindReviews: 1),
      AlertCodes.monthlyReportReviewPending,
    );
    expect(
      monthlyReportPublishCodeOf(pendingBlindReviews: 7),
      AlertCodes.monthlyReportReviewPending,
    );
    expect(
      () => monthlyReportPublishCodeOf(pendingBlindReviews: -1),
      throwsArgumentError,
    );
  });

  test('③ 낸 곳 ↔ 달 · 행 링크', () {
    expect(monthlyReportAlertSourceOf('2026-12'), 'monthly_report_2026-12');
    expect(kMonthlyReportAlertSourcePrefix, 'monthly_report_');
    expect(() => monthlyReportAlertSourceOf('2026-13'), throwsArgumentError);
    expect(() => monthlyReportAlertSourceOf('202612'), throwsArgumentError);
    expect(monthlyReportMonthOfSource('monthly_report_2026-12'), '2026-12');
    for (final String other in <String>[
      'shared_push',
      'monthly_report_',
      'monthly_report_2026-1',
      'x_monthly_report_2026-12',
    ]) {
      expect(monthlyReportMonthOfSource(other), isNull, reason: other);
    }
    expect(
      monthlyReportAlertLinkOf(
        code: AlertCodes.monthlyReportPublished,
        source: 'monthly_report_2026-12',
      ),
      'aaq://report/2026-12',
    );
    expect(
      monthlyReportAlertLinkOf(
        code: AlertCodes.monthlyReportReviewPending,
        source: 'monthly_report_2026-12',
      ),
      isNull,
      reason: '리뷰 먼저 = 문구 사전의 J-4',
    );
    expect(
      monthlyReportAlertLinkOf(
        code: AlertCodes.monthlyReportPublished,
        source: 'shared_push',
      ),
      isNull,
    );
    expect(
      monthlyReportAlertLinkOf(
        code: AlertCodes.selfAuditDue,
        source: 'monthly_report_2026-12',
      ),
      isNull,
    );
  });
}
