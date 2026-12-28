// M2-9 · M3-5 — 세후 사다리 DTO(`AfterTaxLadder`) 조립. 01 §2-4 · §15-4-5 · C-30 · C-41 ⑦.
//
// 🔴 표시의 정본은 엔진이 만든 글자(`valueText` · `noteLine` · 갈래 라벨)다 — 화면은 수치를 포맷하지 않는다(C-30 ⓑ).
//    `cagrPct` · `endMult` 는 골든 대조 전용 값(4자리)이고 글자는 그 값의 둘째 자리 반올림이다(C-30 ⓚ).
// 🔴 §8 미결 18(외부 현금흐름 보정판) 확정 전에는 **늘 골든 참고 사다리**다 — `isReferenceOnly = true` ·
//    `referenceOnlyLabel` non-null(C-41 ⑦). 실계좌 세후를 «실측»으로 표기하지 않는다.
// 🔴 갈래는 계좌 배치가 정한다(SAF-309) — 이 함수는 받은 갈래로 조립만 한다(고르는 쪽은 계좌 매핑 읽기 경로).
// 🔵 문장은 계약 픽스처 `fixtures/m7/aftertax_ladder_1.json`(정본 갈래 · 반사실 38.5%)과 글자까지 같다.
//    픽스처에 없는 두 반사실 갈래(26.4% · 종합과세 없음)의 라벨은 같은 꼴로 지었다.

import 'package:domain_contracts/domain_contracts.dart';

import '../numeric/pandas_compat.dart';
import 'after_tax.dart';

/// 정직 기대 = 16.5% 인출 층 − 낙관 감액(%p) — F회차 «계절 게이트 ×0.5 0.26 + KOSDAQ150 프록시 0.21»
/// (tax_lib `assumption` 문장 · 06 M2-9 ⓒ ③).
const double kHonestHaircutPctPoints = 0.47;

const Map<TaxLadderBranch, String> _branchLabels = <TaxLadderBranch, String>{
  TaxLadderBranch.specPotTaxFree: '연금저축 안에서 굴릴 때',
  TaxLadderBranch.cfPotTaxableComp26:
      '비교용 가정: 파킹을 일반계좌에서 굴리고 종합과세 26.4% 구간이었다면',
  TaxLadderBranch.cfPotTaxableComp38:
      '비교용 가정: 파킹을 일반계좌에서 굴리고 종합과세 38.5% 구간이었다면',
  TaxLadderBranch.cfPotTaxableFlat: '비교용 가정: 파킹을 일반계좌에서 굴렸다면(종합과세 없이)',
};

const Map<String, String> _stepLabels = <String, String>{
  AfterTaxStepCodes.pretax: '세금 전',
  AfterTaxStepCodes.afterPot: '파킹 자산 세금을 뺀 뒤',
  AfterTaxStepCodes.afterPotC: '방어 자산 세금까지 뺀 뒤',
  AfterTaxStepCodes.wd5p5: '연금 수령 5.5% 뒤',
  AfterTaxStepCodes.wd16p5: '연금 외 수령 16.5% 뒤',
  AfterTaxStepCodes.honest: '현실적 기대치',
};

/// 층 코드 → 골든 층 키(«정직 기대»는 골든에 없다).
const Map<String, String> _pointKeys = <String, String>{
  AfterTaxStepCodes.pretax: 'pretax',
  AfterTaxStepCodes.afterPot: 'after_pot',
  AfterTaxStepCodes.afterPotC: 'after_pot_c',
  AfterTaxStepCodes.wd5p5: 'wd_5p5',
  AfterTaxStepCodes.wd16p5: 'wd_16p5',
};

const String _pretaxNote = '과거 데이터로 계산한 추정치입니다. 앞으로의 수익을 약속하지 않습니다.';
const String _specAfterPotNote = '이 경우에는 파킹 자산을 절세계좌에 두므로 세금 전과 같습니다.';
const String _comprehensiveNote =
    '1년 동안 실현한 이익 가운데 종합과세 대상이 되는 금액의 세금도 여기서 뺍니다.';

/// 🔴 현실적 기대치가 앞 층(연금 외 수령)보다 낮은 까닭 = 진입 게이트 이득 ×0.5 감액(0.26%p) + 코스닥150 ETF 괴리(0.21%p) 둘뿐이다
/// (00 «정직 기대치» · 합 0.47%p). 주문 지연 · 비용 · 규칙 미준수는 여기서 빼지 않는다(비용은 세금 전 값에 이미 들어 있다) —
/// 옛 글이 그렇게 말해 R456 뒤따름이 고쳤다. 핸드북 ⑥ «현실적 기대치»와 같은 뜻.
const String _honestNote =
    '슬리브 A의 진입 조건으로 얻은 이득은 절반만 인정하고, 코스닥 지수와 실제로 사는 ETF의 수익률 차이도 뺀 값입니다.';
const String _referenceOnlyLabel = '검증용으로 계산해 둔 참고값입니다. 실제 계좌의 결과가 아닙니다.';

/// 세후 사다리 한 갈래의 층 — 층 순서 = `AfterTaxStepCodes` 사전 순서(C-30 ⓖ).
///
/// 🆕 R456 — [buildAfterTaxLadder] 에서 떼어 냈다(핸드북 ⑥ 도 같은 글자를 쓴다 — 산식 · 반올림을 두 벌로 두지 않는다).
List<AfterTaxStep> afterTaxStepsOf(AfterTaxFull full, TaxLadderBranch branch) {
  final AfterTaxBranch b =
      full.branches[branch] ??
      (throw ArgumentError.value(branch, 'branch', '세후 계산에 없는 갈래'));
  final bool spec = branch == TaxLadderBranch.specPotTaxFree;
  final bool comprehensive = kTaxLadderBranchRates[branch]!.$2 != null;
  double pct(String key) => pyRound(b.points[key]!.cagrPct, 4);
  double mult(String key) => pyRound(b.points[key]!.endMult, 4);
  String yearly(double pct4) => '연 ${pct4.toStringAsFixed(2)}%';

  final List<AfterTaxStep> steps = <AfterTaxStep>[];
  for (final String code in AfterTaxStepCodes.values) {
    final String? key = _pointKeys[code];
    if (key == null) {
      // 정직 기대 — 16.5% 인출 층에서 낙관 감액을 뺀 «안팎» 값(점값이 아니다 · 대조 값 없음).
      final double honest = pct('wd_16p5') - kHonestHaircutPctPoints;
      steps.add(
        AfterTaxStep(
          stepCode: code,
          label: _stepLabels[code]!,
          valueText: '연 ${honest.toStringAsFixed(1)}% 안팎',
          noteLine: _honestNote,
        ),
      );
      continue;
    }
    final String? note = switch (code) {
      AfterTaxStepCodes.pretax => _pretaxNote,
      AfterTaxStepCodes.afterPot when spec => _specAfterPotNote,
      AfterTaxStepCodes.afterPotC when comprehensive => _comprehensiveNote,
      AfterTaxStepCodes.wd5p5 || AfterTaxStepCodes.wd16p5 =>
        '세액공제 환급을 합치면 ${yearly(pct('${key}_refund_nominal'))}, '
            '환급을 다시 투자하면 ${yearly(pct('${key}_refund_reinvested'))}입니다.',
      _ => null,
    };
    steps.add(
      AfterTaxStep(
        stepCode: code,
        label: _stepLabels[code]!,
        valueText: yearly(pct(key)),
        cagrPct: pct(key),
        endMult: mult(key),
        noteLine: note,
      ),
    );
  }
  return steps;
}

/// 세후 사다리 한 갈래를 조립한다(층 = [afterTaxStepsOf]).
AfterTaxLadder buildAfterTaxLadder(
  AfterTaxFull full,
  TaxLadderBranch branch, {
  required AsOf asOf,
  required String configHash,
}) {
  final bool spec = branch == TaxLadderBranch.specPotTaxFree;
  return AfterTaxLadder(
    branch: branch,
    branchLabel: _branchLabels[branch]!,
    steps: afterTaxStepsOf(full, branch),
    honestExpectationLine: spec
        ? '현실적 기대치는 추정치보다 낮게 잡은 값입니다.'
        : '다른 경우를 가정해 비교한 값이며, 지금 계좌에서 나온 결과가 아닙니다.',
    basisNote: spec
        ? '세율 가정과 계좌 배치는 앱의 운용 설정을 따릅니다.'
        : '어느 계좌에서 굴리는지에 따라 달라집니다.',
    // §8 미결 18 확정 전 — 늘 골든 참고치(C-41 ⑦ · SIM 에서도 같다 · 01 §9-4).
    isReferenceOnly: true,
    referenceOnlyLabel: _referenceOnlyLabel,
    configHash: configHash,
    asOf: asOf,
  );
}
