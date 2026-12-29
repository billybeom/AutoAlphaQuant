// 실전 키 세트 셋의 사실(R464 · 미결 691) — 키 관리 화면(S02) · 계좌 화면(S03) · 저장 뒤 «같은 계좌» 확인이 같은 읽기를 쓴다.
//
// 🔴 계좌 표지 = 확정 관문이 부르는 계좌와 같은 셈(`liveAccountMark` · 일반 위탁 01 · 연금저축 22 갈음) — 여기서 «다르다»고 한 두 카드를
//    관문이 «같다»고 거부하지 않게. 앱키 · 시크릿은 싣지 않는다.

import 'package:broker_gateway/broker_gateway.dart'
    show KisCredentialRead, KisCredentialsStored, KisKeySet, readKisCredentials;
import 'package:core_engine/core_engine.dart'
    show
        CredentialHealthRecord,
        LiveAccountFacts,
        LiveCredentialFacts,
        SecretVault,
        kP0sLiveKeyKindOfAlias,
        kP0sLiveProductCodeOfAlias,
        liveAccountMark,
        maskAccount;

/// 실전 세트 셋(카드 차례 = 실전 → ISA → 연금저축) · 금고를 못 열면 그 오류 그대로.
Future<List<LiveAccountFacts>> readLiveAccounts(
  SecretVault? vault, {
  List<CredentialHealthRecord> records = const <CredentialHealthRecord>[],
}) async {
  final List<LiveAccountFacts> out = <LiveAccountFacts>[];
  for (final KisKeySet set in const <KisKeySet>[
    KisKeySet.live,
    KisKeySet.isa,
    KisKeySet.pension,
  ]) {
    final KisCredentialRead? read = vault == null
        ? null
        : await readKisCredentials(vault, set);
    CredentialHealthRecord? last;
    for (final CredentialHealthRecord r in records) {
      if (r.kind == set.wire) last = r;
    }
    final String? no = read is KisCredentialsStored
        ? read.credentials.accountNo
        : null;
    out.add(
      LiveAccountFacts(
        key: LiveCredentialFacts(
          kind: set.wire,
          stored: read is KisCredentialsStored,
          record: last,
          accountText: no == null ? null : maskAccount(no),
          accountMark: read is KisCredentialsStored
              ? liveAccountMark(
                  accountNo: read.credentials.accountNo,
                  productCode:
                      _fixedProductOf(set) ?? read.credentials.productCode,
                )
              : null,
        ),
        accountNo: no,
      ),
    );
  }
  return out;
}

/// 그 세트가 늘 부르는 상품코드(정해 두지 않음 = null → 저장된 값).
String? _fixedProductOf(KisKeySet set) {
  for (final MapEntry<String, String> e in kP0sLiveKeyKindOfAlias.entries) {
    if (e.value == set.wire) return kP0sLiveProductCodeOfAlias[e.key];
  }
  return null;
}
