// 🆕 R456 — M8 `B-02` 핸드북 ⑥ · ⑦ · ⑧ 의 숫자 글자(06 §3-11 HB-1 ~ HB-3 «수치 = 자리표시자(엔진 문자열)» · 04 §8).
//
// 🔴 원고(`handbook_catalog.dart`)는 숫자를 적지 않고 `{키}` 자리표시자만 둔다 — 글자는 여기 한 곳에서 짓는다.
// 🔴 세후 네 층 · 현실적 기대치 · 최악 = 연간 리뷰 `S7-7` «단계별 세후 수익률»과 같은 함수([afterTaxStepsOf] ·
//    P0S 골든 참고치 [p0sAfterTaxFullS7]) — 두 화면의 숫자가 갈리지 않는다.
// 🔴 그 밖의 값 = 정본 백테스트 기록의 사본(새 수치 0 · 출처 = 상수마다). 차이 값은 여기서 빼서 낸다(손으로 적지 않는다).
//    전부 과거 자료로 계산한 참고값이고 실제 계좌의 결과가 아니다 — 그 문장은 원고가 같은 쪽에 싣는다.

import 'package:domain_contracts/domain_contracts.dart'
    show AfterTaxStep, AfterTaxStepCodes, TaxLadderBranch;

import '../whatif/after_tax_ladder.dart' show afterTaxStepsOf;
import 'annual_review_view.dart' show p0sAfterTaxFullS7;

/// 원고 자리표시자 키(`{키}` — 원고 글자의 숫자 0 규칙 때문에 키에도 숫자를 쓰지 않는다).
abstract final class HandbookFigureKeys {
  /// 세금 전 연 수익률(규칙대로).
  static const String pretax = 'PRETAX';

  /// 방어 자산 세금까지 뺀 연 수익률.
  static const String afterDefense = 'AFTER_DEFENSE';

  /// 연금으로 나눠 받을 때(낮은 세율)까지 뺀 연 수익률.
  static const String pension = 'PENSION';

  /// 연금이 아닌 방식으로 찾을 때(높은 세율)까지 뺀 연 수익률.
  static const String lumpSum = 'LUMP_SUM';

  /// 현실적 기대치.
  static const String honest = 'HONEST';

  /// 최악 가정의 현실적 기대치(POT 일반계좌 · 종합과세 높은 구간).
  static const String honestWorst = 'HONEST_WORST';

  /// 규칙대로 했을 때의 최대 낙폭.
  static const String ruleMdd = 'RULE_MDD';

  /// 규칙 없이 들고 있을 때의 연 수익률.
  static const String noRule = 'NO_RULE';

  /// 규칙 없이 들고 있을 때의 최대 낙폭.
  static const String noRuleMdd = 'NO_RULE_MDD';

  /// 수익률 차이(규칙 − 규칙 없음).
  static const String ruleGain = 'RULE_GAIN';

  /// 낙폭 차이.
  static const String ruleMddGain = 'RULE_MDD_GAIN';

  /// 세 규칙만 썼을 때의 연 수익률.
  static const String coreRules = 'CORE_RULES';

  /// 세 규칙만 썼을 때의 최대 낙폭.
  static const String coreRulesMdd = 'CORE_RULES_MDD';

  /// 계산이 끝난 날의 낙폭(내려온 크기).
  static const String cutoffDrawdown = 'CUTOFF_DRAWDOWN';

  /// 원화가 강할 때 슬리브 B 를 줄인 안의 연 수익률.
  static const String strongKrw = 'STRONG_KRW';

  /// 계좌를 나누고 실제 이자로 다시 계산했을 때 낮아진 폭.
  static const String accountSplitCost = 'ACCOUNT_SPLIT_COST';
}

/// 정본 P0S 최대 낙폭(%) — 골든 `golden_p0s.json` `S7_P0S.full.mdd_pct`(SPEC 00 v2.31 · v2.32 헤드라인 불변).
const double kP0sGoldenMddPct = -12.5952;

/// 규칙 없는 대조군(같은 자산 · 명목 배분 · 월말 재조정 · 비용 0) — 백테스트6 P6 `runs/P6_records` ⑭.
const double kP0sNoRuleCagrPct = 8.38;

/// 〃 최대 낙폭(%).
const double kP0sNoRuleMddPct = -35.05;

/// 세 규칙(A 계절 · B 추세 · 약세 감축)만 쓴 조각 분해 — 백테스트6 P6 `review_C`.
const double kP0sCoreRulesCagrPct = 10.14;

/// 〃 최대 낙폭(%).
const double kP0sCoreRulesMddPct = -12.17;

/// 자료가 끝난 날(2026-08-14) 최고점에서 내려와 있던 크기(%) — 백테스트6 P6 ⑮ ⓑ(최대 낙폭은 하한이다).
const double kP0sCutoffDrawdownPct = 8.62;

/// 원화 강세 때 슬리브 B 를 한 단계 줄인 안(기각) — 백테스트6 P1 V1.
const double kP0sStrongKrwCagrPct = 10.17;

/// 실전 조건(시작 원금 + 월 납입) · 한 계좌로 굴릴 때 — 백테스트6 P3 · `10_리뷰/2026-12-24_계좌를_나눈_백테스트.md` §2.
const double kP0sOnePocketCagrPct = 10.91;

/// 〃 계좌 셋 · 확인한 예탁금 이자 — `10_리뷰/2026-12-25_노는돈_이자_확인.md` §2-2.
const double kP0sSplitAccountsCagrPct = 9.05;

String _yearly(double pct) => '연 ${pct.toStringAsFixed(2)}%';

String _minusPct(double pct) => '−${pct.abs().toStringAsFixed(2)}%';

/// 자리표시자 키 → 화면 글자.
Map<String, String> p0sHandbookFigures() {
  final full = p0sAfterTaxFullS7();
  String stepOf(TaxLadderBranch branch, String code) => afterTaxStepsOf(
    full,
    branch,
  ).firstWhere((AfterTaxStep s) => s.stepCode == code).valueText;
  const TaxLadderBranch spec = TaxLadderBranch.specPotTaxFree;
  final double pretaxPct = full.branches[spec]!.points['pretax']!.cagrPct;
  return <String, String>{
    HandbookFigureKeys.pretax: stepOf(spec, AfterTaxStepCodes.pretax),
    HandbookFigureKeys.afterDefense: stepOf(spec, AfterTaxStepCodes.afterPotC),
    HandbookFigureKeys.pension: stepOf(spec, AfterTaxStepCodes.wd5p5),
    HandbookFigureKeys.lumpSum: stepOf(spec, AfterTaxStepCodes.wd16p5),
    HandbookFigureKeys.honest: stepOf(spec, AfterTaxStepCodes.honest),
    HandbookFigureKeys.honestWorst: stepOf(
      TaxLadderBranch.cfPotTaxableComp38,
      AfterTaxStepCodes.honest,
    ),
    HandbookFigureKeys.ruleMdd: _minusPct(kP0sGoldenMddPct),
    HandbookFigureKeys.noRule: _yearly(kP0sNoRuleCagrPct),
    HandbookFigureKeys.noRuleMdd: _minusPct(kP0sNoRuleMddPct),
    HandbookFigureKeys.ruleGain:
        '연 ${(pretaxPct - kP0sNoRuleCagrPct).toStringAsFixed(2)}%p',
    HandbookFigureKeys.ruleMddGain:
        '${(kP0sGoldenMddPct - kP0sNoRuleMddPct).toStringAsFixed(1)}%p',
    HandbookFigureKeys.coreRules: _yearly(kP0sCoreRulesCagrPct),
    HandbookFigureKeys.coreRulesMdd: _minusPct(kP0sCoreRulesMddPct),
    HandbookFigureKeys.cutoffDrawdown:
        '${kP0sCutoffDrawdownPct.toStringAsFixed(2)}%',
    HandbookFigureKeys.strongKrw: _yearly(kP0sStrongKrwCagrPct),
    HandbookFigureKeys.accountSplitCost:
        '연 ${(kP0sOnePocketCagrPct - kP0sSplitAccountsCagrPct).toStringAsFixed(1)}%p',
  };
}

final RegExp _placeholder = RegExp(r'\{([A-Z_]+)\}');

/// 원고 글자의 `{키}` 를 [figures] 로 채운다 — 🔴 모르는 키가 하나라도 있으면 null(부르는 쪽이 블록째 뺀다 · 빈칸이나
/// `{키}` 를 화면에 내지 않는다).
String? fillHandbookFigures(String text, Map<String, String> figures) {
  bool missing = false;
  final String out = text.replaceAllMapped(_placeholder, (Match m) {
    final String? v = figures[m.group(1)!];
    if (v == null) {
      missing = true;
      return '';
    }
    return v;
  });
  return missing ? null : out;
}
