// SAF-309 — POT 절세계좌 게이트 판정(SPEC 06_시스템설계/04 Level 3 · 05 GV-SAF-309 · 설계 13 §8 R305 · 01 §8 미결 270 ⓒ).
//
// 🔴 진리표 = `09_백테스트/백테스트6/runs/H2_saf/saf309_vector.json`(사본 = 이 패키지 시험 자료) — 코드 · 허용/거부를 여기서 짓지 않는다.
// 🔴 절세계좌 = «발주자 등록 계좌 목록» 조회 결과 — 목록에 없는 유형 · 모름 = 전부 확인 안 됨(fail-closed).
// 🔴 조회는 주문이 아니다(게이트 밖) · 실전 = 거부 · 모의(DRY_RUN) · 백테스트 = 경고만.
// 🔵 쓰는 곳 = 온보딩 o_03 «절세계좌 판정 1회»(시작 시 검사 [saf309StartupCheck]) · 실주문 · 실전 기동 관문 배선 = 01 §8 미결 304(다음 조각).

import 'package:domain_contracts/domain_contracts.dart' show Saf309Codes;

/// 계좌 유형(발주자 등록 목록이 말하는 것).
enum TaxAccountType {
  /// 연금저축.
  pensionSavings('PENSION_SAVINGS'),

  /// ISA.
  isa('ISA'),

  /// 일반(과세) 계좌.
  taxable('TAXABLE'),

  /// 확인 안 됨(목록에 없음 · 모르는 글자 · 조회 실패).
  unverified('UNVERIFIED');

  const TaxAccountType(this.wire);

  /// 등록 목록의 글자.
  final String wire;

  /// 글자 → 유형(모르면 [unverified] — 절세로 지어내지 않는다).
  static TaxAccountType of(String? wire) => TaxAccountType.values.firstWhere(
    (TaxAccountType t) => t.wire == wire,
    orElse: () => TaxAccountType.unverified,
  );

  /// 절세계좌인가.
  bool get taxAdvantaged =>
      this == TaxAccountType.pensionSavings || this == TaxAccountType.isa;
}

/// POT 서브북에 하려는 것.
enum PotRequest {
  /// 매수.
  buy,

  /// 매도.
  sell,

  /// 조회(주문이 아니다).
  query,
}

/// 판정.
enum Saf309Decision {
  /// 허용.
  allow,

  /// 실주문 거부.
  deny,

  /// 경고하고 허용(모의 · 백테스트).
  warnAllow,
}

/// 판정 한 건.
typedef Saf309Verdict = ({Saf309Decision decision, String code});

/// 🔴 SAF-309 판정(진리표 그대로).
Saf309Verdict saf309Decide({
  required TaxAccountType account,
  required PotRequest request,
  required bool live,
}) {
  if (request == PotRequest.query) {
    return (
      decision: Saf309Decision.allow,
      code: Saf309Codes.naQueryNotAnOrder,
    );
  }
  if (account.taxAdvantaged) {
    return (decision: Saf309Decision.allow, code: Saf309Codes.okTaxAdvantaged);
  }
  final bool taxable = account == TaxAccountType.taxable;
  if (live) {
    return (
      decision: Saf309Decision.deny,
      code: taxable
          ? Saf309Codes.denyTaxableAccount
          : Saf309Codes.denyUnverifiedFailClosed,
    );
  }
  return (
    decision: Saf309Decision.warnAllow,
    code: taxable ? Saf309Codes.warnTaxableAccount : Saf309Codes.warnUnverified,
  );
}

/// 🔴 시작 시 검사 — POT 서브북이 켜져 있으면 실전 POT 매수를 미리 판정한다(꺼져 있으면 대상 아님).
/// 온보딩 o_03 은 모의에서 시작하지만 **실전 잣대**로 본다(나중에 실전으로 그대로 간다 — 모의의 «경고만» 으로 통과시키지 않는다).
Saf309Verdict saf309StartupCheck({
  required bool potEnabled,
  required TaxAccountType potAccount,
}) => saf309Decide(
  account: potAccount,
  request: potEnabled ? PotRequest.buy : PotRequest.query,
  live: true,
);
