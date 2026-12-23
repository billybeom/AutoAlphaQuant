// 01 §4-1 — 🆕 계약 v1.59(01 §67 · K534 · 01 §8 미결 495) — `L-4` 입출금 · 분배금 기록 읽기 창구(`ui_journal` 폰 전용 묶음만).
//
// 🔴 기존 `LedgerRepository`(`L-1` · `L-2`) 무변경 — 이 창구는 폼 선택지(종류 · 계좌 · 종목 · 날짜)와 최근 기록을 한 스트림으로 준다.
// 🔴 쓰기 = `CommandApi.recordLedgerEvent` 하나(상태를 바꾸는 경로 0 — C-7).

import '../dto/ledger_event.dart';

/// `L-4` 한 화면.
abstract interface class LedgerEventRepository {
  Stream<LedgerEventFormVm> watchLedgerEventForm();
}
