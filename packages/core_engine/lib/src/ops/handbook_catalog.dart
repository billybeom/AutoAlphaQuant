// M8 `B-01`·`B-02` 전략 핸드북 — 원고 번들 · 목차 · 쪽 VM 짓기(E11q-d1 · 설계 13 §8 · 06 M4-12 ① · 04 §8 ·
// 앱 01 §26 K13 · K14 · K16 · 표본 `m8/handbook_*`).
//
// 🔴 글자 = 표본 제안 문장 그대로(장 이름 · 슬리브 장 · 보관 장 «왜 없앴나» · 밴드 이탈 쪽 · 뒤처짐 · 없는 쪽 문장).
// 🔴 원고가 없는 장 = 목차 «준비 중»(`PREPARING` · 링크 0 — 04 §8 «본문을 대신 쓰지 마십시오») · 그 앵커로 열면 «준비 중» 쪽.
//    표본이 적은 쪽 = 슬리브 B · 새틀라이트(보관) · 밴드 이탈 리밸런싱 셋 · 🆕 E11q-d1b(R236) 원고 창 = ① 구조 · ② 묶음 ·
//    슬리브 A · C · ③ 매매 · ④ 안전장치 · ⑤ 용어(원천 = 06 00_SPEC · 03_알고리즘 · 04_안전장치 P0S 현행 · 발주자 확정본) ·
//    🆕 R456 — ⑥⑦⑧ = HB-1~HB-3 원고(06 §3-11 · 발주자 요청 2026-12-28)가 섰다 → 목차에 «준비 중»인 장 0.
//    («준비 중» 갈래 자체는 남는다 — 목차에만 있고 쪽이 없는 장이 생기면 그대로 말한다.)
// 🔴 원고 글자에 숫자 리터럴 0(04 §8 — 비중 · 기간 · 문턱 같은 수치는 엔진 설정 · «현재 상태» 값이 말한다).
// 🆕 R456 — 백테스트 수치 = 원고의 `{키}` 자리표시자를 엔진 글자로 채운다(`handbook_figures.dart`) · 모르는 키 = 블록째 뺀다.
// 🔴 «현재 상태»(live) 블록 = 엔진이 읽은 값이 있을 때만 싣는다 — 값이 없으면 블록째 뺀다(지어내지 않는다) · 실린 블록이
//    있으면 쪽 `asOf` = 그 값의 기준(가장 이른 것 · 엔진 의무 — K20) · 🆕 E11q-d1b 금 상한 값 = [goldCapLiveReadingOf].
// 🆕 E11q-d1b — 슬리브 B 주의 블록 = 표본 글자(«상한에 닿으면 신규 매수가 멈춥니다»)가 SAF-308(경고만 · 주문 무차단)과
//    달라 정정한 글(발주자 확정) — 표본 정정은 계약 창 몫.
// 🔴 뒤처짐 판정(K14) = 엔진: 원고가 적힌 규칙 지문 ↔ 지금 규칙 지문(`p0sRuleFingerprint` — 사람 값 · SPEC 판 제외).
//    다르면 목차 · 원고 있는 쪽 머리에 표본 문장(숨김 · 닫기 0) · 보관 장 · 준비 중 · 없는 쪽 = 고지 없음(고칠 본문이 아니다).
// 🔴 앵커 별칭 해석 = 엔진(표본 목차 `handbook://sleeves/sleeve-b` → 쪽 `sleeve-b`) · 모르는 앵커 = 받은 앵커 그대로 + 표본 문장.
// 🔴 원천 = 이 번들 + 부르는 쪽이 준 설정 지문 · 규칙 지문(원장 0) — 온보딩 전에도 열린다(뷰어도 같은 번들 — 06 M4-12 ②).

import 'package:domain_contracts/domain_contracts.dart'
    show
        AppLinkSchemes,
        AsOf,
        AsOfSource,
        HandbookBlock,
        HandbookEntry,
        HandbookEntryState,
        HandbookIndex,
        HandbookLiveValue,
        HandbookPage,
        TradeDate,
        UiLevel;

import 'handbook_figures.dart' show fillHandbookFigures, p0sHandbookFigures;
import 'p0s_warn.dart' show P0sExposure, P0sWarnConfig, judgeP0sDailyWarnings;

/// M8 핸드북 글자(표본 제안 문장 · 엔진 사유 문장).
abstract final class HandbookTexts {
  /// 목차 «준비 중»(표본).
  static const String preparing = '준비 중';

  /// 목차 «보관됨»(표본).
  static const String archived = '보관됨';

  /// 뒤처짐 고지(표본 `handbook_index_outdated` · `handbook_page_outdated`).
  static const String outdatedNotice =
      '규칙이 바뀐 뒤 아직 고치지 않은 장이 있습니다. 설명과 지금 설정이 다르면 설정이 맞습니다.';

  /// 모르는 앵커의 제목(표본 `handbook_page_missing`).
  static const String missingTitle = '핸드북';

  /// 모르는 앵커(표본 `handbook_page_missing`).
  static const String missingLabel = '이 장은 핸드북에 없습니다. 목차에서 다른 장을 고르세요.';

  /// 🆕 목차에 있지만 원고가 아직 없는 장(엔진 사유 — 본문을 지어내지 않는다).
  static const String preparingLabel = '이 장은 아직 준비 중입니다. 목차에서 다른 장을 고르세요.';
}

/// «현재 상태» 값 키(원고 블록 ↔ 엔진이 읽은 값).
abstract final class HandbookLiveKeys {
  /// 금 비중 ↔ 상한(슬리브 B 쪽).
  static const String goldCap = 'GOLD_CAP';
}

/// 목차 한 항목(원고 번들 · 차례 = 목록 차례).
class HandbookChapter {
  /// 만든다.
  const HandbookChapter({
    required this.anchor,
    required this.title,
    this.linkAnchor,
    this.archived = false,
    this.children = const <HandbookChapter>[],
  });

  /// 쪽 앵커.
  final String anchor;

  /// 장 이름.
  final String title;

  /// 탭 링크의 앵커(별칭 · null = [anchor]).
  final String? linkAnchor;

  /// 보관 장(목차 접힘 · «왜 없앴나» 한 단락).
  final bool archived;

  /// 하위 항목(차례 그대로).
  final List<HandbookChapter> children;
}

/// 원고 블록 한 개.
class HandbookManuscriptBlock {
  /// 만든다.
  const HandbookManuscriptBlock(
    this.kind,
    this.text, {
    this.deepLink,
    this.liveKey,
  });

  /// 블록 종류 코드(화면 = 모양만).
  final String kind;

  /// 글자(🆕 R456 — `{키}` = 엔진 숫자 글자 자리 · `HandbookFigureKeys`).
  final String text;

  /// 링크(null = 없음).
  final String? deepLink;

  /// «현재 상태» 값 키(null = 일반 블록) — 값이 없으면 블록째 뺀다.
  final String? liveKey;
}

/// 원고 한 쪽.
class HandbookManuscriptPage {
  /// 만든다.
  const HandbookManuscriptPage({
    required this.anchor,
    required this.title,
    required this.blocks,
  });

  /// 앵커.
  final String anchor;

  /// 제목.
  final String title;

  /// 블록(차례 그대로).
  final List<HandbookManuscriptBlock> blocks;
}

/// 핸드북 원고 번들.
class HandbookManuscript {
  /// 만든다.
  const HandbookManuscript({
    required this.ruleFingerprint,
    required this.chapters,
    required this.pages,
    this.aliases = const <String, String>{},
  });

  /// 원고가 적힌 규칙 지문(`p0sRuleFingerprint` 꼴) — 지금 규칙 지문과 다르면 «뒤처짐».
  final String ruleFingerprint;

  /// 목차(차례 그대로).
  final List<HandbookChapter> chapters;

  /// 원고가 있는 쪽.
  final List<HandbookManuscriptPage> pages;

  /// 앵커 별칭 → 쪽 앵커.
  final Map<String, String> aliases;
}

/// 엔진이 읽은 «현재 상태» 값 한 개.
class HandbookLiveReading {
  /// 만든다.
  const HandbookLiveReading({required this.value, required this.asOf});

  /// 라벨 · 등급.
  final HandbookLiveValue value;

  /// 그 값의 기준.
  final AsOf asOf;
}

/// 🆕 E11q-d1b — «현재 상태» 값의 신선도(보유 화면과 같은 축 — 엔진 일 1회 배치).
const Duration kHandbookLiveStaleAfter = Duration(hours: 26);

/// 🆕 E11q-d1b — «현재 상태» 값이 오래됐을 때의 문장(표본 `handbook_page_sleeve_b` 그대로).
const String kHandbookLiveStaleLabel = '현재 상태가 오래된 값입니다. 앱이 새 값을 보내면 바뀝니다.';

String _livePct(double x) {
  final String s = (x * 100).toStringAsFixed(1);
  return '${s.endsWith('.0') ? s.substring(0, s.length - 2) : s}%';
}

/// 🆕 E11q-d1b — 슬리브 B «현재 상태»(금 상한) = SAF-308 총자산 금 비중 감시(04 §1 Level 3 v2.27 · v2.46).
///
/// 🔴 판정 = 일간 경고 단계와 같은 규칙([judgeP0sDailyWarnings] — 감시선 초과 = 엄격) · 🔴 경고만 — 주문을 막지 않는다
///    (SAF-308 = 모니터링 규칙 · 강제 매도 0). 값 = [closeDate] 종가 기준 노출([exposure]) · 감시선 = [config].
HandbookLiveReading goldCapLiveReadingOf({
  required P0sExposure exposure,
  required P0sWarnConfig config,
  required TradeDate closeDate,
  required DateTime nowUtc,
}) {
  final bool over = judgeP0sDailyWarnings(exposure, config).goldHigh;
  final String share = _livePct(exposure.goldSharePct);
  final String line = _livePct(config.goldTotalMonitorPct);
  return HandbookLiveReading(
    value: HandbookLiveValue(
      label: over
          ? '금 비중 $share: 감시 기준 $line를 넘었습니다. 알림만 하고 주문은 막지 않습니다.'
          : '금 비중 $share: 감시 기준 $line 안입니다.',
      level: over ? UiLevel.watch : UiLevel.ok,
    ),
    asOf: AsOf(
      observedAt: nowUtc.toUtc(),
      tradeDate: closeDate,
      source: AsOfSource.localSqlite,
      staleAfter: kHandbookLiveStaleAfter,
      label: '현재 상태 기준 ${closeDate.yyyyMmDd} 종가',
      staleLabel: kHandbookLiveStaleLabel,
    ),
  );
}

/// 블록 종류 코드(표본).
abstract final class HandbookBlockKinds {
  /// 문단.
  static const String paragraph = 'PARAGRAPH';

  /// «현재 상태».
  static const String live = 'LIVE';

  /// 주의.
  static const String caution = 'CAUTION';
}

/// 핸드북 원고 번들(표본 목차 · 쪽 글자 그대로 + 🆕 E11q-d1b 장 여섯 쪽 · 규칙 지문 = 이 판 `p0sRuleFingerprint()`).
const HandbookManuscript kHandbookManuscript = HandbookManuscript(
  ruleFingerprint: '35aaa3719a81591a',
  chapters: <HandbookChapter>[
    HandbookChapter(anchor: 'structure', title: '① 전략 구조'),
    HandbookChapter(
      anchor: 'sleeves',
      title: '② 슬리브마다 사고파는 방식',
      children: <HandbookChapter>[
        HandbookChapter(anchor: 'sleeve-a', title: '슬리브 A: 국내 지수 ETF'),
        HandbookChapter(
          anchor: 'sleeve-b',
          title: '슬리브 B: 해외 지수·금 ETF',
          linkAnchor: 'sleeves/sleeve-b',
        ),
        HandbookChapter(anchor: 'sleeve-c', title: '슬리브 C: 방어 자산'),
        HandbookChapter(
          anchor: 'satellite',
          title: '새틀라이트: 지금은 쓰지 않음',
          archived: true,
        ),
      ],
    ),
    HandbookChapter(anchor: 'trading', title: '③ 주문이 나가는 과정'),
    HandbookChapter(anchor: 'safety', title: '④ 안전장치'),
    HandbookChapter(anchor: 'glossary', title: '⑤ 용어 사전'),
    HandbookChapter(anchor: 'after-tax', title: '⑥ 세금을 뺀 수익 표시 방법'),
    HandbookChapter(anchor: 'rejected-ideas', title: '⑦ 채택하지 않은 아이디어'),
    HandbookChapter(anchor: 'rule-value', title: '⑧ 규칙의 가치와 기대치의 한계'),
  ],
  aliases: <String, String>{'sleeves/sleeve-b': 'sleeve-b'},
  pages: <HandbookManuscriptPage>[
    HandbookManuscriptPage(
      anchor: 'sleeve-b',
      title: '슬리브 B: 해외 지수·금 ETF',
      blocks: <HandbookManuscriptBlock>[
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '슬리브 B는 해외 지수와 금을 담습니다. 목표 비중은 앱의 운용 설정에서 정합니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.live,
          '현재 상태: 앱이 지금 보고 있는 값입니다.',
          liveKey: HandbookLiveKeys.goldCap,
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '이동평균(SMA) 신호로 살지 말지를 정하고, 비중이 허용 범위(밴드)를 벗어나면 리밸런싱합니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.caution,
          '금은 총자산에서 차지하는 비중을 따로 지켜봅니다. 감시 기준을 넘으면 알림만 하고, 매수를 멈추거나 팔지는 않습니다.',
          deepLink: 'handbook://safety',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '환헤지를 하지 않습니다. 원화 환산 결과에는 환율이 섞여 있습니다.',
        ),
      ],
    ),
    HandbookManuscriptPage(
      anchor: 'satellite',
      title: '새틀라이트: 지금은 쓰지 않음',
      blocks: <HandbookManuscriptBlock>[
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '왜 없앴나: 새틀라이트는 과거 데이터로 검증해 보니 수익에 보탬이 되지 않고 위험과 규칙만 늘려 최종 전략에서 뺐습니다. 이 장은 기록으로만 남깁니다.',
        ),
      ],
    ),
    HandbookManuscriptPage(
      anchor: 'rebalance/band',
      title: '허용 범위(밴드)를 벗어났을 때의 리밸런싱',
      blocks: <HandbookManuscriptBlock>[
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '목표 비중에서 밴드만큼 벗어나면 리밸런싱합니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.caution,
          '밴드 폭은 앱의 운용 설정에서 정합니다. 설정이 바뀐 뒤 이 설명이 늦게 바뀔 수 있습니다.',
          deepLink: 'handbook://safety',
        ),
      ],
    ),
    // 🆕 E11q-d1b(R236) — 장 여섯 쪽(① 구조 · ② 묶음 · 슬리브 A · C · ③ 매매 · ④ 안전장치 · ⑤ 용어) — 발주자 확정본.
    HandbookManuscriptPage(
      anchor: 'structure',
      title: '① 전략 구조',
      blocks: <HandbookManuscriptBlock>[
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '이 시스템은 돈을 역할이 다른 세 칸(슬리브)으로 나눠 굴립니다. 슬리브 A는 국내 주식 지수를 계절에 맞춰 사고팔고, 슬리브 B는 해외 지수와 금을 추세에 따라 담고, 슬리브 C는 국채와 금으로 전체 자산의 흔들림을 줄입니다.',
          deepLink: 'handbook://sleeves',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '칸마다 목표 비중이 정해져 있습니다. 이 핸드북에는 숫자를 적지 않습니다. 지금 값은 설정과 각 화면에서 볼 수 있습니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '슬리브 A가 쉬는 철에는 그 돈을 놀리지 않고 슬리브 B와 같은 방식으로 굴립니다. 이 몫을 POT 라고 부르며, 절세계좌에서만 주문합니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '모든 매매 판단은 정해진 규칙이 합니다. 사람이 끼어들면 그 사유가 일지에 남고, 확인할 수 없는 상황이면 거래하지 않습니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '주문은 국내에 상장된 ETF로만 냅니다. 해외 주식을 직접 사지 않고, 빚을 내거나 파생상품을 쓰지 않습니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.caution,
          '새틀라이트(해외 주도주) 칸은 지금 쓰지 않습니다. 규칙은 기록으로만 남아 있습니다.',
          deepLink: 'handbook://satellite',
        ),
      ],
    ),
    HandbookManuscriptPage(
      anchor: 'sleeves',
      title: '② 슬리브마다 사고파는 방식',
      blocks: <HandbookManuscriptBlock>[
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '슬리브마다 언제 담고 언제 비우는지가 다릅니다. 이 장에서는 세 슬리브의 차이를 간단히 살펴봅니다. 자세한 규칙은 각 장에 있습니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '슬리브 A: 달력이 정합니다. 가을 끝에 사서 봄 끝에 팝니다.',
          deepLink: 'handbook://sleeve-a',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '슬리브 B: 추세가 정합니다. 달마다 한 번, 값이 최근 평균보다 위에 있는지를 봅니다.',
          deepLink: 'handbook://sleeves/sleeve-b',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '슬리브 C: 늘 담아 둡니다. 국채와 금을 정해 둔 비율로 들고, 따로 쓸 곳이 정해지지 않은 돈도 여기로 모입니다.',
          deepLink: 'handbook://sleeve-c',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.caution,
          '새틀라이트: 지금은 쓰지 않습니다. 기록으로만 남아 있습니다.',
          deepLink: 'handbook://satellite',
        ),
      ],
    ),
    HandbookManuscriptPage(
      anchor: 'sleeve-a',
      title: '슬리브 A: 국내 지수 ETF',
      blocks: <HandbookManuscriptBlock>[
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '슬리브 A는 코스닥 지수 ETF 하나를 계절에 맞춰 사고팝니다. 가을 끝에 사서 봄 끝에 파는 규칙이며, 과거에 이 시기의 주가가 상대적으로 강했던 데서 나온 규칙입니다. 앞으로도 그렇다는 보장은 없습니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '가을 끝에 살지 판정합니다. 국내 시장의 추세 점수가 약하면 진입을 미루고, 다음 달 끝에 다시 봅니다. 무한정 미루지는 않고, 정해진 마지막 달에는 그대로 삽니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '들어갈 때는 며칠에 나눠 삽니다. 다 채우지 못한 몫은 마지막 날에 모아서 마저 삽니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '봄 끝에는 전부 팝니다. 늦게 들어갔어도 파는 날은 같습니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '쉬는 철에는 그 돈을 POT로 굴리고, 다시 들어가는 날 POT를 비워 매수 재원으로 씁니다.',
          deepLink: 'handbook://sleeves/sleeve-b',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.caution,
          '하락 단계가 깊으면 진입 판정과 상관없이 새로 사지 않습니다.',
          deepLink: 'handbook://safety',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.caution,
          '판정 날을 놓치면 앱이 대신 정하지 않습니다. 건너뛸지, 줄여서 살지, 그대로 살지를 사람이 정합니다. 파는 날을 놓치면 다시 판정한 뒤 자동으로 팝니다.',
        ),
      ],
    ),
    HandbookManuscriptPage(
      anchor: 'sleeve-c',
      title: '슬리브 C: 방어 자산',
      blocks: <HandbookManuscriptBlock>[
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '슬리브 C는 자산을 지키는 역할입니다. 미국 국채 ETF와 금 ETF를 정해 둔 비율로 담아, 주식이 흔들릴 때 전체가 덜 흔들리게 합니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '두 자산 모두 국내에 상장된 ETF로 삽니다. 환헤지를 하지 않아 원화 환산 값에는 환율이 섞입니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '따로 쓸 곳이 정해지지 않은 원화는 슬리브 C로 들어가 국채와 금으로 나뉩니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.caution,
          '슬리브 C 안의 금에는 따로 상한이 있어, 상한을 넘는 몫은 금을 더 사지 않고 원화로 둡니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '이와 별개로 앱은 총자산에서 금이 차지하는 비중을 매일 지켜봅니다. 감시 기준을 넘으면 알림만 하고 주문은 막지 않습니다.',
          deepLink: 'handbook://sleeves/sleeve-b',
        ),
      ],
    ),
    HandbookManuscriptPage(
      anchor: 'trading',
      title: '③ 주문이 나가는 과정',
      blocks: <HandbookManuscriptBlock>[
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '앱은 날마다 정해 둔 순서대로 움직입니다. 장이 열리기 전에 장부와 증권사 잔고를 맞춰 보고, 장중에 그날 낼 주문을 내고, 장이 끝난 뒤 체결을 확인하고 그날의 평가를 남깁니다. 장중에 시세를 지켜보며 사고파는 일은 없습니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '큰 판단은 달마다 한 번입니다. 월말 종가로 슬리브 B의 비율과 슬리브 C의 재조정, 비중 되돌리기를 다음 거래일 아침에 판정하고 그날 냅니다. 슬리브 A는 계절 판정 날에만 움직입니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '주문을 내기 전에 앱은 차례로 확인합니다. 이 폰에 주문 권한이 있는지, 킬스위치나 정지 단계나 차단 표시가 없는지, 한도 안인지를 봅니다. 하나라도 걸리면 그 주문은 내지 않습니다.',
          deepLink: 'handbook://safety',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '주문은 먼저 장부에 이 주문을 내겠다고 적고 저장한 다음에 증권사로 보냅니다. 그래서 중간에 폰이 꺼져도 같은 주문이 두 번 나가지 않습니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.caution,
          '주문이 나갔는지 모르는 상태가 되면 다시 보내지 않습니다. 증권사 조회로 확인될 때까지 그 종목의 새 주문을 막습니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '파는 주문을 먼저 내고 체결을 확인한 뒤, 남은 돈 안에서 사는 주문을 냅니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '그날 다 체결되지 않은 주문은 장이 끝나면 효력을 잃은 것(실효)으로 기록하고, 다음 거래일에 새 주문으로 넘깁니다. 넘길 수 있는 날수는 정해져 있고, 그래도 남은 차이는 다음 월말 판정에서 맞춥니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '슬리브 B의 몫이 목표에서 밴드만큼 벗어나면 벗어난 만큼을 자동으로 옮깁니다.',
          deepLink: 'handbook://rebalance/band',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '매달 넣는 돈은 목표보다 가장 모자란 슬리브부터 채웁니다. 납입만으로 비중 되돌리기가 걸리지는 않습니다.',
        ),
      ],
    ),
    HandbookManuscriptPage(
      anchor: 'safety',
      title: '④ 안전장치',
      blocks: <HandbookManuscriptBlock>[
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '안전장치는 모르면 거래하지 않는다는 한 원칙을 따릅니다. 확인할 수 없는 것이 있으면 앱은 주문을 내지 않습니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '하락 단계: 전체 자산이 최고점에서 얼마나 내려왔는지에 따라 단계가 오릅니다. 깊은 단계에서는 슬리브 A의 새 매수를 멈추고, 가장 깊은 정지 단계에서는 새 주문을 모두 멈춥니다. 가진 종목을 자동으로 팔지는 않습니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '단계는 나빠질 때는 바로 오르고, 좋아질 때는 정해진 기간을 기다린 뒤 한 단계씩만 내려옵니다. 정지 단계는 저절로 풀리지 않고 사람이 결정해야 풀립니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '킬스위치: 사람이 누르는 긴급 정지입니다. 누르면 확인 없이 새 주문을 바로 막고, 체결되지 않은 주문의 취소를 시도합니다. 다시 켜려면 체크리스트를 마치고 정해진 대기 시간이 지나야 합니다. 감정이 격한 순간에 끄고 켜기를 되풀이하지 않게 하려는 장치입니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '잔고 대조: 매일 장부와 증권사 잔고를 맞춰 봅니다. 다시 맞춰 봐도 어긋나면 모든 주문을 막고, 사람이 원인을 골라 기록해야 풀립니다. 앱이 어긋남을 스스로 고치지 않습니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '한도: 하루 주문 수, 한 번에 내는 금액, 위험자산 비중 같은 한도를 넘는 주문은 내지 않습니다. 한도를 확인할 수 없을 때도 내지 않습니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '감시 기준: 방어 자산 비중이 너무 낮을 때, 총자산에서 금 비중이 높을 때, 한 해 금융소득이 과세 기준을 넘을 때는 넘은 첫날 알림을 보내지만 주문은 막지 않습니다. 과거 성과를 계산할 때 이런 시기도 포함했기 때문에, 이때 주문을 막으면 검증한 것과 다른 전략이 됩니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.caution,
          '규칙과 다르게 움직였다면 일지를 써야 새 매수가 다시 열립니다. 일지를 채우면 저절로 풀립니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.caution,
          '폰을 쓸 수 없을 때는 가족이 종이 긴급 정지 카드로 멈출 수 있습니다. 카드는 대응 절차 목록에서 엽니다.',
        ),
      ],
    ),
    HandbookManuscriptPage(
      anchor: 'glossary',
      title: '⑤ 용어 사전',
      blocks: <HandbookManuscriptBlock>[
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '슬리브: 돈을 역할별로 나눈 칸입니다. A는 계절, B는 추세, C는 방어를 맡습니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '목표 비중: 슬리브마다 정해 둔 몫입니다. 값은 앱의 운용 설정에서 정합니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          'POT: 슬리브 A가 쉬는 철에 그 돈을 슬리브 B 방식으로 굴리는 작은 장부입니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '이동평균(SMA): 최근 몇 달의 월말 종가를 평균한 값입니다. 값이 이보다 위에 있으면 오르는 추세로 봅니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '트랜치: 슬리브 B의 돈을 세 몫으로 나눈 것 가운데 하나입니다. 몫마다 다른 기간의 이동평균으로 따로 판단합니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '국면: 미국 시장 지표로 본 시장의 상태입니다. 강세·중립·약세로 나누고, 약세면 슬리브 B를 줄입니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '파킹: 슬리브 B에서 빠진 돈을 같은 연금계좌 안의 아주 짧은 채권 ETF에 두는 것입니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '밴드: 목표 비중 둘레에 둔 허용 폭입니다. 이 폭을 벗어나야 비중 되돌리기가 걸립니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '진입 조건: 국내 주식의 추세가 약하면 슬리브 A의 가을 매수를 미루는 조건입니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '분할 매수: 한 번에 다 사지 않고 며칠에 나눠 사는 것입니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '실효와 이월: 그날 다 체결되지 않은 주문은 그날로 끝나고(실효), 남은 수량을 다음 거래일에 새 주문으로 내는 것(이월)입니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '결과 불명: 주문이 증권사에 들어갔는지 모르는 상태입니다. 다시 보내지 않고 조회로 확인합니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '잔고 대조: 앱의 장부와 증권사 잔고를 맞춰 보는 일입니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '하락 단계(서킷브레이커): 자산이 최고점에서 내려온 정도에 따라 매매를 줄이거나 멈추는 단계입니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '킬스위치: 사람이 누르는 긴급 정지입니다. 다시 켜려면 체크리스트와 대기 시간을 거칩니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '일지: 사람이 규칙에 끼어든 이유를 남기는 기록입니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '감시 기준: 넘으면 알림만 보내고 주문은 막지 않는 기준입니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '모의 운영: 실제 돈 대신 가상으로 주문해 보는 운영입니다. 실제 주문 전에 먼저 돌려 봅니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '알림 등급: 지금 바로 개입할 것, 오늘 안에 확인할 것, 기록만 하는 것의 세 단계입니다.',
        ),
      ],
    ),
    // 🆕 R456(HB-1 ~ HB-3 · 발주자 요청 2026-12-28) — ⑥ 세후 · ⑦ 기각 등록부 · ⑧ 규칙의 가치. 숫자 = `{키}` 자리(엔진 글자).
    HandbookManuscriptPage(
      anchor: 'after-tax',
      title: '⑥ 세금을 뺀 수익 표시 방법',
      blocks: <HandbookManuscriptBlock>[
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '수익률은 세금을 어디까지 뺐는지에 따라 달라집니다. 그래서 앱은 세금을 한 단계씩 빼면서 숫자를 보여 줍니다. 이 장의 숫자는 모두 과거 자료로 계산한 참고값이며 실제 계좌의 결과가 아닙니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '세금 전: {PRETAX}입니다. 사고파는 비용은 뺐지만 세금은 아직 빼지 않은 값입니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '방어 자산의 세금까지 뺀 뒤: {AFTER_DEFENSE}입니다. 슬리브 C는 일반계좌에 두기 때문에 ETF를 팔아 이익이 나면 세금을 냅니다. POT는 절세계좌에서 굴리므로 이 단계에서 낼 세금이 없습니다.',
          deepLink: 'handbook://sleeve-c',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '연금을 찾을 때 내는 세금까지 뺀 뒤: 연금으로 나눠 받으면 {PENSION}, 연금이 아닌 방식으로 찾으면 {LUMP_SUM}입니다. 연금계좌는 돈을 찾을 때 세금을 내는데 찾는 방법에 따라 세율이 다릅니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '현실적 기대치: {HONEST}입니다. 앞 단계의 낮은 쪽 값에서 두 가지를 더 뺐습니다. 슬리브 A의 진입 조건으로 얻은 이득은 절반만 인정했습니다. 그 이득의 절반이 한 해에 몰려 있었기 때문입니다. 계산에 쓴 코스닥 지수와 실제로 사는 ETF 사이의 수익률 차이도 뺐습니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '계획을 세울 때는 현실적 기대치를 보세요. 세금 전 숫자만 보면 손에 쥘 돈을 실제보다 크게 잡게 됩니다.',
          deepLink: 'handbook://rule-value',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.caution,
          '세금이 가장 불리한 경우: POT를 일반계좌에서 굴리고 금융소득종합과세를 높은 세율로 낸다고 가정하면 {HONEST_WORST}입니다. 지금 계좌 배치와는 다른 가정이며 수익률이 여기까지만 떨어진다는 뜻은 아닙니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '예전 문서에 적힌 기대치가 현실적 기대치보다 높다면 그 숫자는 연금을 찾을 때 내는 세금을 빼기 전 값입니다. 지금은 쓰지 않습니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '같은 숫자는 연간 리뷰의 «단계별 세후 수익률»에서도 볼 수 있습니다.',
        ),
      ],
    ),
    HandbookManuscriptPage(
      anchor: 'rejected-ideas',
      title: '⑦ 채택하지 않은 아이디어',
      blocks: <HandbookManuscriptBlock>[
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '좋아 보였지만 과거 자료로 시험해 본 뒤 넣지 않기로 한 아이디어를 모았습니다. 나중에 같은 생각이 떠올랐을 때 처음부터 다시 따지지 않도록 이유도 함께 적어 두었습니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '원화가 강할 때 해외 지수 줄이기: 환율이 최근 평균 아래로 내려가면 슬리브 B를 한 단계 줄이는 방법입니다. 시험해 보니 수익률이 {PRETAX}에서 {STRONG_KRW}로 낮아졌고 가장 크게 떨어진 시기의 손실도 줄지 않았습니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '넣지 않은 이유: 원화가 강했던 달의 다음 달에는 나스닥이 오히려 더 많이 올랐습니다. 오를 달을 골라 슬리브 B를 줄이는 셈입니다. 조건을 여덟 가지로 바꿔 봐도 나아지지 않아서 비슷한 방법은 다시 시험하지 않기로 했습니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '남는 원화를 채권으로 옮기기: 금 상한을 넘어 원화로 남겨 둔 돈을 미국 국채로 옮기는 방법입니다. 수익률은 거의 같았지만 크게 떨어질 위험은 커졌습니다.',
          deepLink: 'handbook://sleeve-c',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '넣지 않은 이유: 이 원화는 노는 돈이 아닙니다. 자산이 달러에 쏠리지 않게 하고 시장이 떨어질 때 충격을 덜어 줍니다. 다만 계산에서는 이 돈에 단기금리만큼 이자가 붙는다고 봤는데, 실제 증권사 이자는 그보다 훨씬 낮습니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '환율 고정하기(환헤지): 환율이 움직여도 손익이 바뀌지 않게 하는 방법입니다. 전부 고정하는 방법부터 절반만 고정하거나 국채만 고정하는 방법까지 여러 가지를 비교했습니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '넣지 않은 이유: 위기가 오면 대개 달러가 올라 손실을 덜어 줍니다. 환율을 고정하면 이 효과가 사라지고 비용도 듭니다. 위기를 가정한 시험에서는 여러 방법이 손실 한도를 넘었습니다. 한도를 지킨 방법도 비용까지 빼면 나아지지 않았습니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.caution,
          '대신 감수하는 것: 원화가 강해지는 시기에는 몇 년 동안 수익이 뒤처질 수 있습니다. 알고 받아들인 일이라 그때 가서 규칙을 바꾸지 않습니다. 한국 금리가 미국보다 뚜렷하게 높은 상태가 반년 동안 이어질 때만 다시 검토합니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '국내 대형주 지수 넣기: 슬리브 B에 코스피 대형주 지수 ETF를 섞는 방법입니다. 하루 단위로 쟀을 때는 최대 낙폭이 줄어드는 것처럼 보였습니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '넣지 않은 이유: 한국과 미국은 장이 열리는 시간이 달라서 하루 단위로 재면 두 시장이 실제보다 더 따로 움직이는 것처럼 보입니다. 한 달 단위로 다시 재니 위험에 비해 얻는 수익이 오히려 조금 낮았습니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '새틀라이트(해외 주도주)도 시험 끝에 뺐습니다. 이유는 새틀라이트 장에 따로 적어 두었습니다.',
          deepLink: 'handbook://satellite',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.caution,
          '이 장의 결과는 모두 과거 자료로 계산한 값입니다. 여기 있는 아이디어는 설정에서 켤 수 없습니다.',
        ),
      ],
    ),
    HandbookManuscriptPage(
      anchor: 'rule-value',
      title: '⑧ 규칙의 가치와 기대치의 한계',
      blocks: <HandbookManuscriptBlock>[
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '규칙이 얼마나 도움이 되는지 보려고 같은 자산을 규칙 없이 들고만 있었을 때와 비교했습니다. 규칙이 없을 때는 {NO_RULE}에 최대 낙폭 {NO_RULE_MDD}, 규칙대로 했을 때는 {PRETAX}에 최대 낙폭 {RULE_MDD}였습니다. 차이는 수익률이 {RULE_GAIN}, 낙폭이 {RULE_MDD_GAIN}입니다. 둘 다 같은 기간의 과거 자료로 계산한 세금 전 값이며 앞으로도 이만큼 차이가 난다는 보장은 없습니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '비교한 방법: 규칙이 없는 쪽은 매달 말에 목표 비중만 다시 맞췄고 사고파는 비용은 빼지 않았습니다. 규칙이 없는 쪽에 유리한 조건입니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '차이는 주로 세 가지 규칙에서 나왔습니다. 계절에 맞춰 슬리브 A를 사고파는 규칙, 추세에 따라 슬리브 B를 늘리고 줄이는 규칙, 시장이 약세일 때 슬리브 B를 더 줄이는 규칙입니다. 이 셋만 썼을 때도 {CORE_RULES}에 최대 낙폭 {CORE_RULES_MDD}였습니다.',
          deepLink: 'handbook://sleeves',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '수익 차이보다 낙폭 차이가 훨씬 큽니다. 이 규칙은 더 버는 데보다 덜 잃는 데 효과가 컸습니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.caution,
          '최대 낙폭은 앞으로 겪을 가장 큰 손실이 아닙니다. 계산이 끝난 날에도 자산은 최고점에서 {CUTOFF_DRAWDOWN} 내려와 있었고 그 뒤에 더 떨어졌는지는 이 숫자에 들어 있지 않습니다. 앞으로 더 크게 떨어질 수 있습니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '오래된 기간은 실제 ETF 가격으로 계산하지 못했습니다. 그때는 지금 사는 ETF가 없어서 지수나 금리로 대신 계산했습니다. 실제로 샀다면 결과가 조금 달랐을 수 있습니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '운영 규칙에는 처음에 돈을 일부만 넣고 단계를 밟아 늘려 가는 절차가 있습니다. 이 계산에는 그 과정이 빠져 있습니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.caution,
          '계좌를 나눴을 때의 영향: 이 계산에서는 모든 돈을 한 계좌에서 굴린다고 봤습니다. 실제 앱처럼 계좌를 셋으로 나누고 지금 증권사가 주는 이자로 다시 계산하니 수익률이 {ACCOUNT_SPLIT_COST}쯤 낮았고 처음 여섯 달은 돈의 절반 남짓이 현금으로 남았습니다.',
        ),
        HandbookManuscriptBlock(
          HandbookBlockKinds.paragraph,
          '그래서 앱은 세금 전 숫자가 아니라 {HONEST}을 기대치로 씁니다. 다만 계좌를 나눠서 생기는 차이는 이 값에도 들어 있지 않아서 실제로는 더 낮게 나올 수 있습니다. 계획을 세울 때 쓰는 값이지 약속은 아닙니다.',
          deepLink: 'handbook://after-tax',
        ),
      ],
    ),
  ],
);

String _handbookLink(String anchor) => '${AppLinkSchemes.handbook}://$anchor';

HandbookManuscriptPage? _pageOf(HandbookManuscript m, String anchor) {
  for (final HandbookManuscriptPage p in m.pages) {
    if (p.anchor == anchor) return p;
  }
  return null;
}

HandbookChapter? _chapterOf(List<HandbookChapter> cs, String anchor) {
  for (final HandbookChapter c in cs) {
    if (c.anchor == anchor) return c;
    final HandbookChapter? hit = _chapterOf(c.children, anchor);
    if (hit != null) return hit;
  }
  return null;
}

bool _outdated(HandbookManuscript m, String ruleFingerprint) =>
    ruleFingerprint != m.ruleFingerprint;

HandbookEntry _entryOf(HandbookManuscript m, HandbookChapter c, int order) {
  final String link = _handbookLink(c.linkAnchor ?? c.anchor);
  final List<HandbookEntry> children = <HandbookEntry>[
    for (final (int i, HandbookChapter k) in c.children.indexed)
      _entryOf(m, k, i + 1),
  ];
  if (c.archived) {
    return HandbookEntry(
      anchor: c.anchor,
      title: c.title,
      order: order,
      state: HandbookEntryState.archived,
      stateLabel: HandbookTexts.archived,
      deepLink: link,
      children: children,
    );
  }
  final bool ready = _pageOf(m, c.anchor) != null;
  return HandbookEntry(
    anchor: c.anchor,
    title: c.title,
    order: order,
    state: ready ? HandbookEntryState.ready : HandbookEntryState.preparing,
    stateLabel: ready ? null : HandbookTexts.preparing,
    deepLink: ready ? link : null,
    children: children,
  );
}

/// `B-01` 목차 — 원고 번들 차례 · [configHash] = 지금 설정 지문(없으면 빈 글자) · [ruleFingerprint] = 지금 규칙 지문.
HandbookIndex handbookIndexOf({
  required String configHash,
  required String ruleFingerprint,
  HandbookManuscript manuscript = kHandbookManuscript,
}) => HandbookIndex(
  entries: <HandbookEntry>[
    for (final (int i, HandbookChapter c) in manuscript.chapters.indexed)
      _entryOf(manuscript, c, i + 1),
  ],
  configHash: configHash,
  outdatedNotice: _outdated(manuscript, ruleFingerprint)
      ? HandbookTexts.outdatedNotice
      : null,
);

/// `B-02` 쪽 — [anchor] = `handbook://` 뒤 글자 전부(별칭 = 엔진이 푼다) · [live] = 엔진이 읽은 «현재 상태» 값(키 → 값).
HandbookPage handbookPageOf(
  String anchor, {
  required String configHash,
  required String ruleFingerprint,
  Map<String, HandbookLiveReading> live = const <String, HandbookLiveReading>{},
  HandbookManuscript manuscript = kHandbookManuscript,
}) {
  final String canonical = manuscript.aliases[anchor] ?? anchor;
  final HandbookChapter? chapter = _chapterOf(manuscript.chapters, canonical);
  final HandbookManuscriptPage? page = _pageOf(manuscript, canonical);
  if (page == null) {
    return HandbookPage(
      anchor: chapter == null ? anchor : canonical,
      title: chapter?.title ?? HandbookTexts.missingTitle,
      blocks: const <HandbookBlock>[],
      configHash: configHash,
      missingLabel: chapter == null
          ? HandbookTexts.missingLabel
          : HandbookTexts.preparingLabel,
    );
  }
  AsOf? asOf;
  final Map<String, String> figures = p0sHandbookFigures();
  final List<HandbookBlock> blocks = <HandbookBlock>[];
  for (final HandbookManuscriptBlock b in page.blocks) {
    final String? text = fillHandbookFigures(b.text, figures);
    if (text == null) continue;
    final String? key = b.liveKey;
    if (key == null) {
      blocks.add(HandbookBlock(kind: b.kind, text: text, deepLink: b.deepLink));
      continue;
    }
    final HandbookLiveReading? r = live[key];
    if (r == null) continue;
    blocks.add(
      HandbookBlock(
        kind: b.kind,
        text: text,
        deepLink: b.deepLink,
        live: r.value,
      ),
    );
    final AsOf? was = asOf;
    if (was == null || r.asOf.observedAt.isBefore(was.observedAt)) {
      asOf = r.asOf;
    }
  }
  final bool archived = chapter?.archived ?? false;
  return HandbookPage(
    anchor: canonical,
    title: page.title,
    blocks: List<HandbookBlock>.unmodifiable(blocks),
    configHash: configHash,
    outdatedNotice: !archived && _outdated(manuscript, ruleFingerprint)
        ? HandbookTexts.outdatedNotice
        : null,
    asOf: asOf,
  );
}
