// 🆕 R493 — 안내함(`A-1`) · 상세(`A-2`) · 기록 폼 사양(`A-3` · `A-4`) · 지난 안내의 화면 값 — 글자 · 차례 · 버튼을 모두 여기서 정한다.
//
// 🔴 차례 = 확인 카드(최대 셋) → 그날 안에 할 것 → 나머지(먼저 난 것 · 파는 것부터). 화면은 받은 차례 그대로 그린다(01 §21 K13).
// 🔴 확인 카드 = 기한이 지났는데 아무것도 적지 않은 안내 — 같은 자리의 새 안내가 났거나 오늘 미룬 것은 묻지 않는다.

import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart'
    show
        AccountOption,
        AdviceAction,
        AdviceActionId,
        AdviceInboxSummary,
        AdviceItem,
        AdvicePriceBand,
        AdviceSkipReason,
        AdviceStatus,
        AppRoutes,
        AsOf,
        AsOfSource,
        ChipTone,
        DateRange,
        DecisionRef,
        EmptyKind,
        LedgerTrustBadge,
        LedgerTrustGrade,
        LinkAction,
        ListResult,
        ManualFillFormSpec,
        OrderSide,
        ReasonChip,
        ReasonOption,
        SideOption,
        SymbolOption,
        TradeDate,
        TradeDateOption,
        UiLevel;

import '../calendar/exchange_calendar.dart' show ExchangeCalendar;
import '../ops/journal_view.dart' show JournalAdviceFact;
import '../ops/ledger_views.dart' show kReconStaleAfter, kstDateText;
import '../whatif/what_if_text.dart' show commaWonText;
import 'advice_record.dart'
    show AdviceRecordTexts, adviceDayText, kAdviceQuantityMax;
import 'advice_state.dart';

/// 확인 카드의 최대 수(02 §3-6 C16).
const int kAdviceConfirmCards = 3;

/// 안내 화면 글자.
abstract final class AdviceViewTexts {
  /// 열린 안내 없음.
  static const String inboxEmpty =
      '지금 따를 안내가 없습니다. 사고팔 때가 되면 그날 09:10 무렵 알려 드립니다.';

  /// 지난 안내 없음.
  static const String historyEmpty = '이 기간에는 지난 안내가 없습니다.';

  /// 머리 — 열린 것.
  static String open(int n) => '오늘 처리할 안내가 $n건입니다.';

  /// 머리 — 확인할 것만.
  static String confirm(int n) => '매매했는지 확인할 안내가 $n건입니다.';

  /// 머리 — 없음.
  static const String none = '오늘 처리할 안내가 없습니다.';

  /// 오늘까지인 것.
  static String dueToday(int n) => '$n건이 오늘까지입니다';

  /// 접은 확인 줄.
  static String overdue(int n) => '확인하지 않은 지난 안내 $n건';

  /// 모의 장부 표시.
  static const String trust = '모의투자 장부';

  /// 모의 장부 뜻.
  static const String trustLine =
      '기록한 대로 가상 보유와 가상 현금이 바뀝니다. 실제 계좌로는 주문이 나가지 않습니다.';

  /// 확인 물음.
  static const String confirmQuestion = '혹시 이미 매매하셨나요?';

  /// 앞 매도 기다림.
  static const String hold = AdviceRecordTexts.sellFirst;

  /// 근거 링크.
  static const String decision = '결정 당시 근거 보기';

  /// 폼 — 가격 도움말.
  static const String priceHint = '그날의 가격 범위 안에서만 입력할 수 있습니다';

  /// 폼 — 고치지 못함.
  static const String appendOnly =
      '거래일, 수량, 가격만 적으면 됩니다. 나머지를 비워 두면 종목, 방향, 계좌는 안내대로 적고 수수료와 세금은 계산해서 넣습니다. '
      '기록은 지우거나 고칠 수 없으니 제출하기 전에 확인하세요. '
      '며칠 전에 한 매매는 그날 나온 안내에 적습니다. 안내 목록의 ‘지난 안내’에서 찾을 수 있습니다.';

  /// 폼 — 건너뛰기.
  static const String skipNotice = '이 안내는 오늘로 닫히고, 다음 작업은 지금 보유 상태로 다시 계산합니다';

  /// 새 안내로 바뀜.
  static const String supersededWhy = '뒤에 나온 안내가 이 안내를 대신합니다.';

  /// 🆕 R506 — 새 안내로 바뀌었지만 그날 한 매매는 여기에 적는다([from] ~ [to] = 받는 날).
  static String replacedWhy(TradeDate from, TradeDate to) {
    final String a = adviceDayText(from);
    final String b = adviceDayText(to);
    return from == to
        ? '$supersededWhy $a에 이미 매매했다면 여기에 기록하세요.'
        : '$supersededWhy $a부터 $b 사이에 이미 매매했다면 여기에 기록하세요.';
  }

  /// 🆕 R506 — 앞 안내에 적은 매매가 채운 몫([recorded] = 이 안내에 적은 수량 · [left] = 남은 수량).
  static String credited(int quantity, int recorded, int credited, int left) {
    final String done = recorded > 0
        ? '$quantity주 중 $recorded주를 기록했고 $credited주는 앞 안내에 기록한 매매로 채웠습니다'
        : '$quantity주 중 $credited주를 앞 안내에 기록한 매매로 채웠습니다';
    return left > 0 ? '$done. 남은 수량은 $left주입니다' : done;
  }
}

/// 건너뛴 까닭 → 글자(폼의 버튼 · 지난 안내의 칩).
String adviceSkipReasonLabel(AdviceSkipReason r) => switch (r) {
  AdviceSkipReason.priceUnacceptable => '가격을 받아들일 수 없었습니다',
  AdviceSkipReason.cashShort => '현금이 모자랐습니다',
  AdviceSkipReason.intentionalPause => '의도적으로 쉬었습니다',
  AdviceSkipReason.brokerIssue => '증권사 쪽 문제였습니다',
  AdviceSkipReason.misissued => '안내가 잘못 나왔습니다',
  AdviceSkipReason.other => '그 밖의 사유',
};

/// 안내 화면이 읽는 값.
class AdviceViewFacts {
  /// 만든다.
  const AdviceViewFacts({
    required this.rows,
    required this.nowUtc,
    required this.symbolLabels,
    required this.hasDecision,
    this.accountLabels = const <String, String>{},
    this.integrityBroken = false,
  });

  /// 안내 전부(차례 무관).
  final List<StoredAdvice> rows;

  /// 지금.
  final DateTime nowUtc;

  /// 종목 → 이름.
  final Map<String, String> symbolLabels;

  /// 계좌 별칭 → 이름(없으면 카드에 계좌를 적지 않는다).
  final Map<String, String> accountLabels;

  /// 근거 화면(`J-2`)이 셸에 있나.
  final bool hasDecision;

  /// 장부를 점검하는 중인가.
  final bool integrityBroken;

  /// 오늘(한국).
  TradeDate get today => TradeDate(kstDateText(nowUtc));

  /// 기준 줄.
  AsOf get asOf => AsOf(
    observedAt: nowUtc.toUtc(),
    tradeDate: today,
    source: AsOfSource.localSqlite,
    staleAfter: kReconStaleAfter,
    label: '안내 기준 ${today.yyyyMmDd}',
  );
}

// 링크 조각에 쓸 수 없는 글자만 감싼다(일지 링크와 같은 규칙).
String _route(String pattern, String id) =>
    '${pattern.split('/:').first}/${id.replaceAll('%', '%25').replaceAll('#', '%23').replaceAll('?', '%3F').replaceAll('/', '%2F')}';

Decimal? _dec(double? v) => v == null ? null : Decimal.parse(v.toString());

AdvicePriceBand? _band(StoredAdvice a) {
  final Decimal? low = _dec(a.priceLow);
  final Decimal? high = _dec(a.priceHigh);
  final Decimal? ref = _dec(a.priceRef);
  if (low == null || high == null || ref == null) return null;
  final bool buy = a.side == OrderSide.buy;
  return AdvicePriceBand(
    low: low,
    high: high,
    reference: ref,
    label: !a.limited
        ? '시장가로 ${buy ? '사세요' : '파세요'}'
        : buy
        ? '1주에 ${commaWonText(high.floor())} 이하로 사세요'
        : '1주에 ${commaWonText(low.ceil())} 이상으로 파세요',
  );
}

/// 일지 · 결정 상세가 읽는 안내 상태(글자는 안내 화면과 같다).
JournalAdviceFact journalAdviceFactOf(StoredAdvice a, TradeDate today) {
  // 🆕 R506 — 늦게라도 다 적었거나 앞 안내가 채웠으면 «기록 완료»다(안내의 상태는 만료 · 바뀜 그대로).
  final AdviceStatus now = a.settled
      ? AdviceStatus.filled
      : a.effectiveStatus(today);
  return JournalAdviceFact(
    status: now,
    why: switch (now) {
      AdviceStatus.filled when !a.fullyRecorded && a.credited > 0 => ReasonChip(
        code: 'ADVICE_CREDITED',
        label: _progress(a, now),
        tone: ChipTone.neutral,
      ),
      AdviceStatus.skipped => _skipChip(a),
      AdviceStatus.expired when a.recorded == 0 => const ReasonChip(
        code: 'ADVICE_EXPIRED',
        label: '기록 없이 유효기한이 지났습니다',
        tone: ChipTone.neutral,
      ),
      AdviceStatus.superseded => const ReasonChip(
        code: 'ADVICE_SUPERSEDED',
        label: AdviceViewTexts.supersededWhy,
        tone: ChipTone.neutral,
      ),
      _ => null,
    },
  );
}

ReasonChip _skipChip(StoredAdvice a) => ReasonChip(
  code: 'ADVICE_SKIP',
  label: switch (AdviceSkipReason.values
      .where((AdviceSkipReason r) => r.wire == a.closeReasonCode)
      .firstOrNull) {
    final AdviceSkipReason r => adviceSkipReasonLabel(r),
    null => '건너뛰었습니다',
  },
  tone: ChipTone.caution,
);

/// 확인을 물어야 하는 안내인가.
bool adviceNeedsConfirm(StoredAdvice a, TradeDate today) =>
    a.effectiveStatus(today) == AdviceStatus.expired &&
    a.recorded == 0 &&
    a.remaining > 0 &&
    a.replacedBy == null &&
    a.deferredOn != today.yyyyMmDd;

/// 안내 한 건의 화면 값 — [confirm] = 확인 카드로 낸다.
AdviceItem adviceItemOf(
  StoredAdvice a,
  AdviceViewFacts f, {
  bool confirm = false,
}) {
  final TradeDate today = f.today;
  final AdviceStatus now = a.effectiveStatus(today);
  final bool open = StoredAdvice.isOpenStatus(now);
  final bool past = now == AdviceStatus.expired;
  // 기한이 지났고 같은 자리의 새 안내도 없으면 «안 했다»고 답할 수 있다.
  final bool canSkip =
      open || (past && a.replacedBy == null && a.recorded == 0);
  // 🆕 R506 — 기한이 지났거나 새 안내로 바뀌었어도 그날 한 매매는 여기에 적는다.
  final bool canRecord = a.canRecord;
  final bool replaced =
      now == AdviceStatus.superseded || (past && a.replacedBy != null);
  final bool fill = canRecord && a.remaining > 0;
  final bool hold = open && a.dependencyOpen;
  final String symbol = f.symbolLabels[a.symbol] ?? a.symbol;
  return AdviceItem(
    adviceId: a.adviceId,
    batchId: a.batchId,
    kind: a.kind,
    tradeDate: a.tradeDate,
    issuedAt: a.issuedAtUtc,
    validUntilDate: a.validUntil,
    validityLabel:
        past ||
            (replaced && today.yyyyMmDd.compareTo(a.validUntil.yyyyMmDd) > 0)
        ? '${adviceDayText(a.validUntil)}까지였습니다'
        : a.validUntil == today
        ? '오늘까지 기록하세요'
        : '${adviceDayText(a.validUntil)}까지 기록하세요',
    sleeve: a.sleeve,
    // 어느 계좌에서 사고팔지도 함께 — 계좌가 셋이라 이것이 없으면 따를 수 없다.
    sizingLabel: <String>[
      ?f.accountLabels[a.accountAlias],
      a.sizingLabel,
    ].join(' · '),
    progressLabel: _progress(a, now),
    reasons: <ReasonChip>[
      ReasonChip(code: a.reasonCode, label: a.reason, tone: ChipTone.neutral),
    ],
    status: a.status,
    effectiveStatus: now,
    statusLabel: switch (now) {
      AdviceStatus.open => '아직 기록 안 함',
      AdviceStatus.partial => '일부만 기록됨',
      AdviceStatus.filled => '기록 완료',
      AdviceStatus.skipped => '건너뜀',
      AdviceStatus.expired => '유효기한 지남',
      AdviceStatus.superseded => '새 안내로 바뀜',
      AdviceStatus.revoked => '회수됨',
    },
    statusTone: switch (now) {
      AdviceStatus.open || AdviceStatus.filled => ChipTone.neutral,
      AdviceStatus.revoked => ChipTone.blocked,
      _ => ChipTone.caution,
    },
    actions: f.integrityBroken
        ? const <AdviceAction>[]
        : <AdviceAction>[
            if (canRecord)
              AdviceAction(
                actionId: AdviceActionId.record,
                label: open ? '기록하기' : '기록한다',
                enabled: true,
                deepLink: _route(AppRoutes.adviceFill, a.adviceId),
              ),
            if (canSkip)
              AdviceAction(
                actionId: AdviceActionId.skip,
                label: open ? '건너뛰기' : '안 했다',
                enabled: true,
                deepLink: _route(AppRoutes.adviceSkip, a.adviceId),
              ),
          ],
    recordedDeviationChips: _chips(a, now),
    isUrgent: a.isUrgent && open,
    onHold: hold,
    holdReasonLabel: hold ? AdviceViewTexts.hold : null,
    decision: DecisionRef(
      decisionId: a.decisionId,
      intentId: a.intentId,
      configHash: a.configHash,
    ),
    suppressed: false,
    deferAvailable: confirm && a.deferredOn == null && !f.integrityBroken,
    asOf: f.asOf,
    symbol: a.symbol,
    symbolLabel: symbol.contains(a.symbol) ? symbol : '$symbol(${a.symbol})',
    side: a.side,
    sideLabel: a.side == OrderSide.buy ? '매수' : '매도',
    quantity: a.quantity,
    priceBand: _band(a),
    recordedQuantity: a.recorded == 0 ? null : a.recorded,
    closeReasonCode: a.closeReasonCode,
    closeReasonLabel: !replaced
        ? null
        : canRecord
        ? AdviceViewTexts.replacedWhy(a.recordableFrom, a.validUntil)
        : AdviceViewTexts.supersededWhy,
    dependsOnAdviceId: a.dependsOn,
    accountAlias: a.accountAlias,
    detailDeepLink: _route(AppRoutes.adviceDetail, a.adviceId),
    expiredConfirmLabel: confirm ? AdviceViewTexts.confirmQuestion : null,
    decisionLink: f.hasDecision
        ? LinkAction(
            label: AdviceViewTexts.decision,
            deepLink: _route(AppRoutes.journalDecision, a.decisionId),
          )
        : null,
    prefillQuantityText: fill ? '${a.remaining}' : null,
    prefillQuantityLabel: !fill
        ? null
        : a.remaining == a.quantity
        ? '안내 수량(${a.remaining}주) 채우기'
        : '남은 수량(${a.remaining}주) 채우기',
  );
}

String _progress(StoredAdvice a, AdviceStatus now) => switch (now) {
  _ when a.credited > 0 && !a.fullyRecorded => AdviceViewTexts.credited(
    a.quantity,
    a.recorded,
    a.quantity - a.recorded - a.remaining,
    a.remaining,
  ),
  AdviceStatus.filled => '${a.quantity}주를 모두 기록했습니다',
  AdviceStatus.skipped when a.recorded == 0 => '건너뛰었습니다',
  AdviceStatus.expired when a.recorded == 0 => '기록 없이 유효기한이 지났습니다',
  _ when a.recorded > 0 => '${a.quantity}주 중 ${a.recorded}주를 기록했습니다',
  _ => '아직 기록이 없습니다',
};

List<ReasonChip> _chips(StoredAdvice a, AdviceStatus now) => <ReasonChip>[
  if (now == AdviceStatus.skipped) _skipChip(a),
  if (a.recorded > a.quantity)
    const ReasonChip(
      code: 'ADVICE_QTY_DEVIATION',
      label: '안내보다 많이 기록',
      tone: ChipTone.caution,
    ),
  if (now == AdviceStatus.expired && a.recorded > 0 && a.remaining > 0)
    const ReasonChip(
      code: 'ADVICE_QTY_DEVIATION',
      label: '안내보다 적게 기록',
      tone: ChipTone.caution,
    ),
];

// 파는 것부터 — 그 돈으로 산다.
int _sellFirst(StoredAdvice x, StoredAdvice y) =>
    (x.side == OrderSide.sell ? 0 : 1).compareTo(
      y.side == OrderSide.sell ? 0 : 1,
    );

int _byIssue(StoredAdvice x, StoredAdvice y) {
  int c = (y.isUrgent ? 1 : 0).compareTo(x.isUrgent ? 1 : 0);
  if (c == 0) c = x.issuedAtUtc.compareTo(y.issuedAtUtc);
  if (c == 0) c = _sellFirst(x, y);
  return c == 0 ? x.adviceId.compareTo(y.adviceId) : c;
}

// 새것부터 — 🆕 R506 같은 날 것은 파는 안내가 위(늦게 적을 때도 그것부터 적어야 산 것을 적을 돈이 생긴다).
int _newest(StoredAdvice x, StoredAdvice y) {
  int c = y.tradeDate.yyyyMmDd.compareTo(x.tradeDate.yyyyMmDd);
  if (c == 0) c = _sellFirst(x, y);
  if (c == 0) c = y.issuedAtUtc.compareTo(x.issuedAtUtc);
  return c == 0 ? x.adviceId.compareTo(y.adviceId) : c;
}

/// `A-1` 안내함([limit] = 열린 안내의 수 — 확인 카드는 세지 않는다).
ListResult<AdviceItem> adviceInboxOf(
  AdviceViewFacts f, {
  AdviceStatus? status,
  int limit = 50,
}) {
  final TradeDate today = f.today;
  final List<StoredAdvice> confirm = <StoredAdvice>[
    for (final StoredAdvice a in f.rows)
      if (adviceNeedsConfirm(a, today)) a,
  ]..sort(_newest);
  final List<StoredAdvice> open = <StoredAdvice>[
    for (final StoredAdvice a in f.rows)
      if (a.isOpen(today) &&
          (status == null || a.effectiveStatus(today) == status))
        a,
  ]..sort(_byIssue);
  final List<AdviceItem> rows = <AdviceItem>[
    if (status == null || status == AdviceStatus.expired)
      for (final StoredAdvice a in confirm.take(kAdviceConfirmCards))
        adviceItemOf(a, f, confirm: true),
    for (final StoredAdvice a in open.take(limit)) adviceItemOf(a, f),
  ];
  return ListResult<AdviceItem>(
    rows: rows,
    asOf: f.asOf,
    emptyKind: EmptyKind.noData,
    emptyLabel: rows.isEmpty ? AdviceViewTexts.inboxEmpty : null,
    hasMore: open.length > limit,
  );
}

/// 「지난 안내」 — [range] 에 난 끝난 것 전부(확인할 것 포함 · 새것부터). 🆕 R506 아직 적을 수 있는 것은 그보다 오래됐어도 남긴다 — 화면은
/// 최근 30일만 부르고 늦은 기록은 여기서만 열 수 있다.
ListResult<AdviceItem> adviceHistoryOf(
  AdviceViewFacts f, {
  required DateRange range,
}) {
  final TradeDate today = f.today;
  final List<StoredAdvice> rows = <StoredAdvice>[
    for (final StoredAdvice a in f.rows)
      if (!a.isOpen(today) &&
          (a.canRecord ||
              a.tradeDate.yyyyMmDd.compareTo(range.from.yyyyMmDd) >= 0) &&
          a.tradeDate.yyyyMmDd.compareTo(range.to.yyyyMmDd) <= 0)
        a,
  ]..sort(_newest);
  return ListResult<AdviceItem>(
    rows: <AdviceItem>[for (final StoredAdvice a in rows) adviceItemOf(a, f)],
    asOf: f.asOf,
    emptyKind: EmptyKind.noData,
    emptyLabel: rows.isEmpty ? AdviceViewTexts.historyEmpty : null,
    hasMore: false,
  );
}

/// 안내 머리(홈 블록 · 안내함 위).
AdviceInboxSummary adviceSummaryOf(AdviceViewFacts f) {
  final TradeDate today = f.today;
  final List<StoredAdvice> open = <StoredAdvice>[
    for (final StoredAdvice a in f.rows)
      if (a.isOpen(today)) a,
  ];
  final int due = open.where((StoredAdvice a) => a.validUntil == today).length;
  final int confirm = f.rows
      .where((StoredAdvice a) => adviceNeedsConfirm(a, today))
      .length;
  final int folded = confirm - kAdviceConfirmCards;
  final StoredAdvice? last = f.rows.isEmpty
      ? null
      : f.rows.reduce(
          (StoredAdvice x, StoredAdvice y) => _newest(x, y) <= 0 ? x : y,
        );
  return AdviceInboxSummary(
    batchId: last?.batchId ?? 'AB-NONE',
    tradeDate: last?.tradeDate ?? today,
    openCount: open.length,
    dueTodayCount: due,
    hasSuppressedNotice: false,
    overdueUnrecordedCount: confirm,
    headline: open.isNotEmpty
        ? AdviceViewTexts.open(open.length)
        : confirm > 0
        ? AdviceViewTexts.confirm(confirm)
        : AdviceViewTexts.none,
    level: due > 0
        ? UiLevel.act
        : open.isNotEmpty || confirm > 0
        ? UiLevel.watch
        : UiLevel.ok,
    dueSoonLabel: due > 0 ? AdviceViewTexts.dueToday(due) : null,
    handoverCoolingActive: false,
    trust: const LedgerTrustBadge(
      grade: LedgerTrustGrade.selfReported,
      level: UiLevel.info,
      label: AdviceViewTexts.trust,
      consequenceLine: AdviceViewTexts.trustLine,
    ),
    overdueUnrecordedLink: folded > 0
        ? LinkAction(
            label: AdviceViewTexts.overdue(folded),
            deepLink: AppRoutes.adviceHistory,
          )
        : null,
    asOf: f.asOf,
  );
}

/// `A-3` · `A-4` 폼 사양 — [symbols] · [accounts] = 설정(전략 ↔ 계좌 짝)에서.
ManualFillFormSpec adviceFormSpecOf(
  AdviceViewFacts f, {
  required ExchangeCalendar kr,
  required List<SymbolOption> symbols,
  required List<AccountOption> accounts,
}) {
  // 🆕 R506 고를 날 = 적을 수 있는 안내들이 받는 날(오늘까지) — 안내가 오래됐어도 그 안내의 날이 있다. 어느 안내도 받지 않는 날은 고르면
  // 늘 거부된다 → 보이지 않는다(모의투자를 시작하기 전 날짜도 여기서 빠진다).
  final List<StoredAdvice> takers = <StoredAdvice>[
    for (final StoredAdvice a in f.rows)
      if (a.canRecord) a,
  ];
  String first = f.today.yyyyMmDd;
  for (final StoredAdvice a in takers) {
    if (a.recordableFrom.yyyyMmDd.compareTo(first) < 0) {
      first = a.recordableFrom.yyyyMmDd;
    }
  }
  final List<TradeDate> days = <TradeDate>[];
  final List<TradeDate> closed = <TradeDate>[];
  TradeDate? last;
  for (
    DateTime t = DateTime.parse('${f.today.yyyyMmDd}T00:00:00Z');
    ;
    t = t.subtract(const Duration(days: 1))
  ) {
    final TradeDate d = TradeDate(t.toIso8601String().substring(0, 10));
    final bool past = d.yyyyMmDd.compareTo(first) < 0;
    if (past && last != null) break;
    final bool session;
    try {
      session = kr.isSession(d);
    } on Object {
      break;
    }
    if (!session) {
      closed.add(d);
      continue;
    }
    last ??= d;
    if (takers.any((StoredAdvice a) => a.takes(d))) days.add(d);
  }
  // 적을 안내가 하나도 없어도 칸은 비우지 않는다(고르면 까닭을 말한다).
  if (days.isEmpty && last != null) days.add(last);
  return ManualFillFormSpec(
    symbols: symbols,
    accounts: accounts,
    skipReasons: <ReasonOption>[
      for (final AdviceSkipReason r in AdviceSkipReason.values)
        ReasonOption(
          code: r.wire,
          label: adviceSkipReasonLabel(r),
          requiresNote: false,
        ),
    ],
    minTradeDate: days.isEmpty ? f.today : days.last,
    maxTradeDate: f.today,
    nonTradingDates: closed
      ..sort((TradeDate x, TradeDate y) => x.yyyyMmDd.compareTo(y.yyyyMmDd)),
    priceHintLabel: AdviceViewTexts.priceHint,
    quantityMax: kAdviceQuantityMax,
    appendOnlyNotice: AdviceViewTexts.appendOnly,
    asOf: f.asOf,
    sides: const <SideOption>[
      SideOption(side: OrderSide.buy, label: '매수'),
      SideOption(side: OrderSide.sell, label: '매도'),
    ],
    tradeDateOptions: <TradeDateOption>[
      for (final TradeDate d in days.reversed)
        TradeDateOption(date: d, label: adviceDayText(d)),
    ],
    skipNoticeText: AdviceViewTexts.skipNotice,
    blockedText: f.integrityBroken ? AdviceRecordTexts.held : null,
  );
}
