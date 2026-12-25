// M3-1 What-if 입력 포트 — 미리보기가 읽는 상태 한 벌(설계 13 §8 R18 D-4 · 발주자 2026-10-21 · 추천안).
//
// 🔴 미리보기는 **읽기만** 한다(06 M3-1 «부작용 0» = 원장·명령 테이블 쓰기 0). 이 포트가 상태를 주고, 쓰는 곳은
//    계획 스냅샷 저장소 하나다(E7a2-3).
// 🔵 원천은 아직 정하지 않고 필드로만 받는다 — 실데이터 어댑터는 E8(데이터) · E11(런타임) 몫이다(D-4):
//    `recovery` = 열린 재개가 복구 모드(`ResumeMode.recoveryDry` · `recoveryFull`)인가 ·
//    `accounts.pensionAlias == null` = «계좌 매핑 미완»(슬리브 B 의 연금저축 계좌 미지정) ·
//    `pensionUsedThisYear` = 올해 연금 합산 납입 누계(🆕 E7b3 R22 D7 — `pensionUsedInYear`: 원장 연금 계좌 입금 합 +
//    시스템 밖 납입 신고값 · ⏸ 월말 C→B 납입은 E10).
// 🔵 E7a2-2 — 배분 계산 입력: 슬리브 평가액(회계 기준 — POT 는 A 소속 · 03 §2-9) · as-of 종가 · 기준일 고지 원천.

import 'package:decimal/decimal.dart';
import 'package:domain_contracts/domain_contracts.dart'
    show AsOfSource, BlockFlag, SleeveId, TradeDate;

import '../calendar/exchange_calendar.dart';
import '../ops/cash_close_trail.dart' show CashCloseTrail;
import '../portfolio/month_end_plan.dart';

/// 계좌 매핑 — 별칭만 싣는다(계좌 번호는 엔진 밖으로 내지 않는다 · 01 §5).
class WhatIfAccounts {
  const WhatIfAccounts({
    required this.pensionAlias,
    required this.generalAlias,
    this.sleeveAAlias,
    this.labels = const <String, String>{},
  });

  /// 슬리브 B 가 서는 연금 계좌 별칭(03 §2-7-1 — 연금저축 · IRP 는 주문 불가). null = 매핑 미완.
  final String? pensionAlias;

  /// 과세(일반) 계좌 별칭 — C 몫과 원화 대기가 간다(ISA 가 따로 없으면 A 몫도).
  final String? generalAlias;

  /// 🆕 R421(미결 555) — 슬리브 A 가 서는 계좌 별칭 그대로(운영 설정의 `P0S_A` 대응). null = 모른다.
  final String? sleeveAAlias;

  /// 🆕 R425(미결 557) — 계좌 별칭 → 표시 이름(사람 설정의 `account_labels`). 🔴 화면 글에만 쓴다 — 장부 · 입력 원값은 별칭 그대로다.
  final Map<String, String> labels;

  /// 🆕 R421(미결 555) — 세 번째 계좌 역할 ISA(R153 D1): A 몫(POT 포함)이 가는 계좌. null = 따로 없다 — A 몫도 일반(옛 뜻).
  ///
  /// 🔴 까닭: 주문은 계좌마다 그 계좌의 현금 안에서만 산다 — A 몫을 일반에 넣으면 10월 말 A 를 살 때 이 계좌의 현금이 모자란다.
  /// 🔴 A 의 계좌가 연금이어도 null 이다 — 연금 납입 한도 셈은 B 몫만 보므로, 그리로 보내면 한도를 말없이 넘는다.
  String? get isaAlias =>
      sleeveAAlias == generalAlias || sleeveAAlias == pensionAlias
      ? null
      : sleeveAAlias;
}

/// 미리보기가 읽는 상태.
class WhatIfState {
  const WhatIfState({
    required this.asOfTradeDate,
    required this.configHash,
    required this.activeFlags,
    required this.recovery,
    required this.accounts,
    required this.pensionUsedThisYear,
    required this.observedAt,
    required this.source,
    required this.sleeveValues,
    required this.prices,
    this.unknownSymbols = const <String>{},
    this.monthEnd,
    this.krCalendar,
    this.cashCloses,
  });

  /// 입력 기준 거래일(그날 종가로 계산한다).
  final TradeDate asOfTradeDate;

  /// 전략 config 해시(M1 config 로더가 생기기 전까지 포트로 받는다 · D-5).
  final String configHash;

  /// 켜져 있는 차단 플래그(`SafetyState.activeFlags` 와 같은 꼴).
  final List<BlockFlag> activeFlags;

  /// 열린 재개가 복구 모드인가.
  final bool recovery;
  final WhatIfAccounts accounts;

  /// 올해 연금 합산 납입 누계(원 · 이번 입금 전).
  final Decimal pensionUsedThisYear;

  /// 기준 데이터가 만들어진 시각(UTC · `AsOf.observedAt`).
  final DateTime observedAt;

  /// 기준 데이터의 출처(`AsOf.source`).
  final AsOfSource source;

  /// 슬리브 평가액(원 · 회계 기준 — POT 는 A 소속 · 03 §2-9). 목표 비중과 같은 슬리브 집합.
  final Map<SleeveId, Decimal> sleeveValues;

  /// as-of 종가(원 · 종목 코드 → 가격) — 지정가의 기준(D-8).
  final Map<String, Decimal> prices;

  /// 체결 확인 중(UNKNOWN)인 직전 주문이 남은 종목 — 초안의 `pendingNoteText`.
  final Set<String> unknownSymbols;

  /// 🆕 E7a3-2 — 리밸런싱 미리보기 입력: 월말 계획기가 읽는 회계 상태(어댑터가 만든다 · null = 계산할 수 없다).
  final MonthEndState? monthEnd;

  /// 🆕 E7a3-2 — KR 거래소 달력(다음 정기 회차 판정 · null = 예정 없음).
  final ExchangeCalendar? krCalendar;

  /// 🆕 R416(미결 540) — 마감 평가 자취(실전 · 브로커 모의). null = 앱 안 모의 — 등록하기 전의 돈은 장부에 없다.
  final CashCloseTrail? cashCloses;

  /// 🆕 R416(미결 540) — 입금 [amount] 을 넣기 전의 상태: 그 돈이 이미 계좌에 들어와 평가의 현금(슬리브 C)에 담겨 있으면 그만큼 뺀다.
  ///
  /// 🔴 빼지 않으면 배분이 그 돈을 «현재 평가»와 «입금액»으로 두 번 세어 연금 · 일반 계좌 몫이 틀어진다(돈을 넣고 다음 날 다시 미리볼 때).
  /// 바뀌는 것은 입금 배분의 입력([sleeveValues])뿐이다 — 리밸런싱 초안([monthEnd])은 계좌에 있는 돈을 그대로 본다.
  WhatIfState beforeDeposit(Decimal amount) {
    final Decimal held = cashCloses?.heldOf(amount) ?? Decimal.zero;
    if (held == Decimal.zero) return this;
    return WhatIfState(
      asOfTradeDate: asOfTradeDate,
      configHash: configHash,
      activeFlags: activeFlags,
      recovery: recovery,
      accounts: accounts,
      pensionUsedThisYear: pensionUsedThisYear,
      observedAt: observedAt,
      source: source,
      sleeveValues: <SleeveId, Decimal>{
        for (final MapEntry<SleeveId, Decimal> e in sleeveValues.entries)
          e.key: e.key == SleeveId.c ? e.value - held : e.value,
      },
      prices: prices,
      unknownSymbols: unknownSymbols,
      monthEnd: monthEnd,
      krCalendar: krCalendar,
      cashCloses: cashCloses,
    );
  }

  /// [flagId] 플래그가 켜져 있으면 그 플래그.
  BlockFlag? flag(String flagId) {
    for (final BlockFlag f in activeFlags) {
      if (f.flagId == flagId) return f;
    }
    return null;
  }
}

/// 상태 공급자 — 실데이터 어댑터(E8 · E11)와 시험이 구현한다.
abstract interface class WhatIfStateSource {
  Future<WhatIfState> load();
}
