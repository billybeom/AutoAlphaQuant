// 계좌 유형 읽기(R342 · 01 §8 미결 304 · SPEC 04 §1 SAF-309) — 발주자 등록 계좌 목록(`p0s_human.json` 의 `account_types`)을 읽는다.
//
// 🔴 못 읽음(자산 없음 · 꼴 틀림 · 던짐) = 빈 목록 = 전부 «확인 안 됨» — 실전 POT 는 막히고(기동 hold · 주문 거부) 나머지 잡은 돈다.
//    기동을 던져서 끊지 않는다(대사까지 멈춘다).
// 🔴 별칭 = **지금 설정**(개시 결정이 가리키는 등재 판) — 자산의 «정한 값» 별칭이 아니다(등재 뒤 자산이 바뀌어도 실제 주문 계좌를 본다).
// 🔵 기본 = 실물 자산([registeredAccountTypes]) — 부르는 쪽이 잊어도 막이가 꺼지지 않는다.

import 'package:core_engine/core_engine.dart'
    show P0sStrategyIds, TaxAccountType;
import 'package:data_sync/data_sync.dart'
    show
        OpsConfigReady,
        OpsConfigUnavailable,
        currentP0sOpsConfig,
        kP0sHumanAssetKey,
        p0sHumanDecisionFromText;
import 'package:domain_contracts/domain_contracts.dart' show RunMode;
import 'package:flutter/services.dart' show rootBundle;
import 'package:sqlite3/sqlite3.dart' show Database;

/// 발주자 등록 계좌 목록(별칭 → 유형)의 원천 — 못 읽으면 던진다.
typedef AccountTypesSource = Future<Map<String, TaxAccountType>> Function();

/// 실물 — 앱에 실린 사람 값 자산(🔴 `cache: false` — 실패한 읽기가 묶음 캐시에 남지 않게).
Future<Map<String, TaxAccountType>> registeredAccountTypes() async =>
    p0sHumanDecisionFromText(
      await rootBundle.loadString(kP0sHumanAssetKey, cache: false),
    ).accountTypes;

/// 🔴 읽는다 — 못 읽음 = 빈 목록(전부 확인 안 됨).
Future<Map<String, TaxAccountType>> accountTypesOrNone(
  AccountTypesSource source,
) async {
  try {
    return await source();
  } on Object {
    return const <String, TaxAccountType>{};
  }
}

/// 지금 설정의 POT 계좌 별칭 — 설정을 못 세움 = null(확인 안 됨).
String? currentPotAlias(Database db, RunMode mode) {
  try {
    return switch (currentP0sOpsConfig(db, mode)) {
      OpsConfigReady(:final config) =>
        config.human.accountByStrategy[P0sStrategyIds.pot],
      OpsConfigUnavailable() => null,
    };
  } on Object {
    return null;
  }
}
