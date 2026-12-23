// 정적 UI 라벨 — 이 파일이 ui_journal에서 한글 문자열 리터럴이 허용되는
// **유일한 자리**다(01 §1-5 · C-5).
//
// 여기 두는 것: 데이터가 바뀌어도 글자가 그대로인 것.
//   예: '닫기' · '다시 시도' · '필터' · '기간' · '슬리브' · 탭 이름 · '모의' 배지
//
// 🔴 여기 두면 안 되는 것: 상태를 설명하는 문장. 사유·판정·빈 상태·차단 사유는
//    전부 엔진이 DTO 필드로 준다 — label · statusLabel · visibilityLabel ·
//    emptyLabel · actionLine · clearInstruction · disclosureNote.
//    01 §3의 사유 문구를 이 파일에 베껴 적는 것도 위반이다.
//
// 🔴 판단 기준: 데이터가 바뀌어도 글자가 같으면 정적 라벨, 데이터·상태에 따라
//    달라지면 사유 문구다. `if 상태 then '차단됨' else '정상'`처럼 **분기로
//    고르는 것은 정적 라벨이 아니라 생성**이다.
//
// 🔴 짝이 되는 *Label 필드가 없는 열거값을 발견하면, 문구를 지어내지 말고
//    **계약 결함으로 보고**한다(01 §1-5).

/// ui_journal의 정적 UI 라벨 모음. 인스턴스를 만들지 않는다.
abstract final class JournalLabels {
  static const String simulation = '모의';
  static const String retry = '다시 시도';

  /// 오래된 데이터 배너 제목 (A4 · F3).
  static const String staleBannerTitle = '오래된 데이터';

  /// 수수료 필드 이름 (A3 · F6).
  static const String commission = '수수료';

  /// 세금 필드 이름 (A3 · F6).
  static const String tax = '세금';

  // ── 🆕 v1.1 — 필터 UI 정적 라벨 (ⓒ) ───────────────────────────────────────

  /// 필터 버튼 / 바텀시트 제목.
  static const String filter = '필터';

  /// 「전체」 선택지(필터 없음 = 인자 null).
  static const String filterAll = '전체';

  /// 필터 적용 버튼.
  static const String filterApply = '적용';

  /// 필터 초기화 버튼.
  static const String filterReset = '초기화';

  /// 필터 바텀시트 — 기간 섹션 제목.
  static const String filterRange = '기간';

  /// 필터 바텀시트 — 슬리브 섹션 제목.
  static const String filterSleeve = '슬리브';

  /// 필터 바텀시트 — 종목 섹션 제목.
  static const String filterSymbol = '종목';

  /// 필터 바텀시트 — 상태 섹션 제목.
  static const String filterStatus = '상태';

  /// 필터 바텀시트 — 출처 섹션 제목.
  static const String filterOrigin = '출처';

  // ── 🆕 R2 — J-2 거래 상세 ─────────────────────────────────────────────────

  /// 결정 당시 스냅샷 접이식 제목.
  static const String decisionSnapshot = '결정 당시 스냅샷';

  /// 임계값 대조 표 제목.
  static const String thresholdCompare = '트리거 값 vs 사전 등록 임계값';

  /// 거부 추적 접이식 제목.
  static const String rejectTrace = '검사 기록';

  /// configHash 길게 누름 → 클립보드 복사 완료 안내.
  static const String copied = '복사했습니다';

  // ── 🆕 R2 — J-3 사전 저널 폼 ────────────────────────────────────────────

  /// 사전 근거 입력란 레이블.
  static const String draftRationale = '사전 근거';

  /// 기대 결과 입력란 레이블.
  static const String draftExpected = '기대 결과';

  /// 인용 규칙 드롭다운 레이블.
  static const String draftRuleCited = '인용 규칙';

  /// 메모 입력란 레이블.
  static const String draftNote = '메모';

  /// 제출 버튼 레이블.
  static const String draftSubmit = '제출';

  // ── 🆕 R2b — J-3 접수 실패 1줄(01 §12-3) ──────────────────────────────────

  /// 명령 Future 에러 때 제출 버튼 바로 위 1줄(01 §12-3 · 문구 5원칙).
  static const String submitNotAccepted = '제출이 접수되지 않았습니다. 입력은 그대로 있습니다.';

  // ── 🆕 R3 — J-4 사후 blind 리뷰 ──────────────────────────────────────────

  /// 카드 갈래 상단 고정 고지(02 §3-4).
  static const String blindReviewNotice = '결과는 채점 후 공개됩니다';

  /// 결과 갈래 하단 «다음 건» 버튼.
  static const String blindReviewNext = '다음 건';

  // ── 🆕 R4a — H6-1 보유현황 ────────────────────────────────────────────────

  /// 종목 행 — 평균 단가 값 앞 머리(펼친 행에서만).
  static const String holdingsAvgPrice = '매수가';

  /// 종목 행 — 진입일 값 앞 머리(펼친 행에서만).
  static const String holdingsEntryDate = '진입일';

  /// 시스템 밖 행 — 등록일 값 앞 머리(섹션 펼침에서만).
  static const String holdingsRegisteredOn = '등록일';

  // ── 🆕 R4b — H6-2 종목 상세 · H6-3 슬리브·비중 ──────────────────────────────

  /// 종목 상세 — 손절선 절 머리.
  static const String holdingsStopLines = '손절선';

  /// 종목 상세 — 최근 체결 절 머리.
  static const String holdingsRecentEntries = '최근 체결';

  /// 슬리브·비중 — 투자분 값 앞 머리.
  static const String holdingsDeployed = '투자분';

  /// 슬리브·비중 — 파킹 값 앞 머리.
  static const String holdingsParking = '파킹';

  /// 슬리브·비중 — 하단 다음 리밸런싱 날짜 앞 머리.
  static const String holdingsNextRebalance = '다음 리밸런싱';

  // ── 🆕 R5a — L-1 차이 상세 · L-2 정정 이력 ──────────────────────────────────

  /// L-1 하단 정정 이력 화면 이동 버튼.
  static const String ledgerRepairsLink = '정정 이력';

  /// L-1 원인 후보 칩 묶음 머리.
  static const String ledgerCandidateOrigins = '원인 후보';

  /// L-1 근거 해시 앞 머리.
  static const String ledgerEvidence = '근거';

  // ── 🆕 R5b — A-1 오늘의 매매 안내 · 지난 안내 ──────────────────────────────

  /// A-1 확인 카드 «내일 다시» 버튼.
  static const String adviceDeferConfirm = '내일 다시';

  /// A-1 하단 «지난 안내» 화면 이동 버튼.
  static const String adviceHistoryLink = '지난 안내';

  // ── 🆕 R5c — A-2 안내 상세 · A-4 미이행 사유 ──────────────────────────────

  /// A-2·A-4 안내를 찾지 못했을 때의 한 줄.
  static const String adviceNotFound = '이 안내를 찾을 수 없습니다';

  /// A-2 체결 블록 머리.
  static const String adviceRecordedFills = '기록된 체결';

  // ── 🆕 R5d — A-3 수기 체결 기록 ──────────────────────────────────────────

  /// A-3 거래일 필드 이름.
  static const String manualFillTradeDate = '거래일';

  /// A-3 종목 필드 이름.
  static const String manualFillSymbol = '종목';

  /// A-3 방향 필드 이름.
  static const String manualFillSide = '방향';

  /// A-3 수량 필드 이름.
  static const String manualFillQuantity = '수량';

  /// A-3 가격 필드 이름.
  static const String manualFillPrice = '가격';

  /// A-3 계좌 필드 이름.
  static const String manualFillAccount = '계좌';

  // ── 🆕 R393 — L-4 입출금 · 분배금 기록 ────────────────────────────────────

  /// L-4 무효 확인에서 물러서는 버튼(나머지 글자 = 엔진).
  static const String ledgerEventKeep = '그대로 두기';
}
