// packages/domain_contracts/lib/src/dto/ledger_event.dart
//
// 🆕 계약 v1.59(01 §67 · K534~K536 · 01 §8 미결 495) — `L-4` 입출금 · 분배금 기록 한 화면
//    (창구 = `LedgerEventRepository.watchLedgerEventForm()` · 라우트 = `AppRoutes.ledgerEvent`(파라미터 0) · 🔒 `ui_journal` 폰 전용 묶음).
// 🔴 매매가 아닌데 원장의 현금을 바꾸는 사실을 적는 자리다 — 출금 · 분배금(세전 + 원천징수) · 따로 떼인 세금 · 그 무효.
//    입금은 여기서 적지 않는다(`S7-2` 입금 계획 = `depositRegister`). 분할 · 병합은 아직 받지 않는다(01 §8 미결 498).
// 🔴 화면은 받은 글자 · 차례 그대로 그린다 — 날짜를 만들거나 비교하지 않고(`TradeDateOption`), 칸의 유무 = 라벨의 null 여부뿐이다.
// 🔴 원장 값(추정 현금 · 보유 수량)을 싣지 않는다 — 이 화면은 «사람이 본 사실»을 적는 자리다.

import 'package:freezed_annotation/freezed_annotation.dart';

import '../enums/ledger.dart';
import '../primitives/as_of.dart';
import 'advice.dart'; // AccountOption · SymbolOption · TradeDateOption

part 'ledger_event.freezed.dart';
part 'ledger_event.g.dart';

/// 종류 하나 — 고르면 그 종류의 칸만 그린다.
@freezed
abstract class LedgerEventKindOption with _$LedgerEventKindOption {
  const factory LedgerEventKindOption({
    required LedgerEventKind kind,

    /// "출금" · "분배금" · "원천징수" — 엔진.
    required String label,

    /// 무엇을 적는 종류인지 한두 문장 — 엔진.
    required String hintText,

    /// "출금일" · "입금된 날" — 엔진.
    required String dateLabel,

    /// "출금액(원)" · "세전 금액(원)" — 엔진.
    required String amountLabel,

    /// non-null = 원천징수 칸이 있다("원천징수액(원) · 선택").
    String? taxLabel,

    /// non-null = 종목 칸이 있다("종목").
    String? symbolLabel,
  }) = _LedgerEventKindOption;

  factory LedgerEventKindOption.fromJson(Map<String, dynamic> json) =>
      _$LedgerEventKindOptionFromJson(json);
}

/// 최근 기록 한 줄(원 사건만 — 무효 행은 원 사건의 [statusLabel] 로 보인다).
/// 🔴 불변식(엔진 의무 · C-91) — [voidLabel] non-null ⇔ [voidConfirmText] non-null · [statusLabel] non-null(무효됨) ⇒ [voidLabel] null.
@freezed
abstract class LedgerEventRow with _$LedgerEventRow {
  const factory LedgerEventRow({
    required String eventId,
    required LedgerEventKind kind,

    /// "출금 500,000원" — 엔진.
    required String summaryText,

    /// "2026-12-21 · 일반 계좌" — 엔진(분배금 = 종목 · 원천징수까지).
    required String detailText,

    /// "무효로 함" — 엔진.
    String? statusLabel,

    /// "무효로 하기" — non-null = 무효 버튼이 있다.
    String? voidLabel,

    /// 무효 확인 문장(버튼을 누른 뒤 한 번 더 묻는다) — 엔진.
    String? voidConfirmText,
  }) = _LedgerEventRow;

  factory LedgerEventRow.fromJson(Map<String, dynamic> json) =>
      _$LedgerEventRowFromJson(json);
}

/// `L-4` 한 화면.
/// 🔴 불변식(엔진 의무 · C-91) — [recentEmptyLabel] non-null ⇔ [recent] 빈 · [blockedText] non-null = 입력 폼 부재 + 문장(최근 기록은 보인다 ·
///    무효 버튼도 없다) · [blockedText] null ⇒ [kinds] · [accounts] · [dates] 비지 않음 · 종목 칸이 있는 종류가 있으면 [symbols] 비지 않음.
@freezed
abstract class LedgerEventFormVm with _$LedgerEventFormVm {
  const factory LedgerEventFormVm({
    required String titleText,

    /// 무엇을 적는 자리인지 · 입금은 어디서 적는지 — 엔진.
    required String noticeText,
    @Default(<LedgerEventKindOption>[]) List<LedgerEventKindOption> kinds,
    @Default(<AccountOption>[]) List<AccountOption> accounts,
    @Default(<SymbolOption>[]) List<SymbolOption> symbols,

    /// 거래일만 · 최근 것부터 — 엔진.
    @Default(<TradeDateOption>[]) List<TradeDateOption> dates,

    /// "휴장일에 움직인 돈은 다음 거래일로 적으십시오" — 엔진.
    required String dateHintText,

    /// "원장에 적기" — 엔진.
    required String submitLabel,

    /// 최근 기록 제목 — 엔진.
    required String recentTitle,
    @Default(<LedgerEventRow>[]) List<LedgerEventRow> recent,
    String? recentEmptyLabel,

    /// non-null = 지금은 적을 수 없다(까닭 문장).
    String? blockedText,
    required AsOf asOf,
  }) = _LedgerEventFormVm;

  factory LedgerEventFormVm.fromJson(Map<String, dynamic> json) =>
      _$LedgerEventFormVmFromJson(json);
}
