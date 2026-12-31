// E11p3d-5i — M9 `S03` 계좌 · 슬리브 매핑 VM 짓기(설계 13 §8 R151 · 앱 05 S03 · 01 §29 K20 · K29 · K35).
//
// 🔴 글자 = 엔진(표본 `m9/account_mapping*` 꼴) — 화면은 세지도 · 가리지도 · 고르지도 않는다.
// 🔴 계좌 = 지금 엔진에 있는 것만 — 모의 계좌(모의 키 세트 · 금고) 한 행은 늘 싣는다(1행 이상 · K29) ·
//    실전 계좌 별칭 = 지금 운영 설정(개시 판)의 전략 → 계좌 별칭에서 · 🆕 R423(미결 551) 번호 · 확인 = 그 별칭의 실전 키 세트
//    (`kP0sLiveKeyKindOfAlias`)의 저장 여부와 마지막 조회 검증 기록(S02 와 같은 판정 `LiveCredentialFacts.status`) —
//    저장 없음 · 세트를 모르는 별칭 = «등록 전» · 기록 없음 = «기록 없음»(확인됨으로 지어내지 않는다).
// 🔴 번호 = 엔진 마스킹(`maskAccount` · 뒤 4 · SAF-906) · 원번호는 VM 에 싣지 않는다.
// 🔴 슬리브 칸 = A · B · C(POT = A 행의 한 줄 · 4번째 칸 아님 · K20) · 운영 설정이 없으면(사람 값 P0-① 전) = «미지정».
// 🔴 선택 · 전체 검증 버튼 = operator 동작 구현 전 + 실전 키 전 → 없음(누르면 실패하는 버튼을 만들지 않는다) · 잠김 = 생체 가드 전 → 없음.
// 🆕 E11p4e(R154) — 발주자가 정한 대응표(사람 값 자산 · R153)가 있고 운영 설정(모의 개시 판)이 아직 없으면 = 그 별칭을 싣되
//    «모의 개시 전» 한 줄 · INFO(정한 값 ≠ 지금 설정 — 주문은 아직 그 판으로 나가지 않는다) · 별칭 → 표시 글자(«isa» → «ISA»).
// 🆕 R468(미결 672 ⓒ) — 못 읽은 까닭([AccountConfigGap])을 가른다: 설정 어긋남 · 내용 깨짐 · 실전 시작 기록 없음은 «시작 전»이 아니라
//    이상이다(ACT · 새 앱의 매매 설정 지문이 잘못 바뀌었을 때 여기서 먼저 보인다).

import 'package:domain_contracts/domain_contracts.dart'
    show
        AccountMappingOption,
        AccountMappingVm,
        AccountRow,
        AsOf,
        AsOfSource,
        SleeveMappingRow,
        TradeDate,
        UiLevel;

import '../onboarding/credential_list.dart'
    show LiveCredentialFacts, LiveCredentialStatus;
import '../orders/order_draft.dart' show P0sStrategyIds;
import '../security/secret_mask.dart' show maskAccount;
import 'ledger_views.dart' show kstDateText;
import 'live_keys.dart' show kP0sLiveKeyKindOfAlias;

/// 계좌 화면 신선도(표본 93600초 = 26시간).
const Duration kAccountMappingStaleAfter = Duration(hours: 26);

/// 슬리브 미지정 한 줄(표본 문장).
const String kSleeveUnmappedLine = '계좌를 정하지 않았습니다. 이 슬리브의 주문은 내지 않습니다.';

/// 🆕 R154 — 정한 대응표만 있고 모의 개시 판이 아직 없을 때의 한 줄.
const String kSleevePendingLine = '모의투자 시작 전입니다. 시작하면 이 계좌로 운영합니다.';

/// 🆕 R468(미결 672 ⓒ) — 지금 운영 설정을 장부에서 얻지 못한 까닭(화면 글만 가른다 — 주문은 어느 쪽이든 나가지 않는다).
enum AccountConfigGap {
  /// 모의투자를 아직 시작하지 않았다.
  simNotOpened(null),

  /// 실전 장부에 시작 기록이 없다(실전은 확정할 때 시작 기록을 함께 쓴다 → 없으면 이상이다).
  liveOpeningMissing('실전을 시작한 기록을 장부에서 찾지 못했습니다.'),

  /// 시작 기록이 가리키는 매매 설정이 장부에 없거나 내용이 깨졌다.
  unreadable('장부에서 매매 설정을 읽지 못했습니다.'),

  /// 장부에 적힌 매매 설정이 지금 앱의 것과 다르다.
  drift('앱의 매매 설정이 장부에 적힌 것과 다릅니다.');

  const AccountConfigGap(this.reason);

  /// 까닭 문장(시작 전 = 없음 — 이상이 아니다).
  final String? reason;

  /// 슬리브 한 줄 — [decided] = 보이는 계좌가 앱에 들어 있는 대응표에서 온 것인가.
  String? line({required bool decided}) => reason == null
      ? (decided ? kSleevePendingLine : null)
      : decided
      ? '$reason 화면에 보이는 계좌는 앱에 미리 정해 둔 계좌이며, 이 슬리브의 주문은 내지 않습니다.'
      : '$reason 이 슬리브의 주문은 내지 않습니다.';
}

/// 모의 계좌 사실(금고의 모의 키 세트 · 마지막 검증).
class PaperAccountFacts {
  /// 사실을 만든다.
  const PaperAccountFacts({
    this.accountNo,
    this.productCode,
    this.verifiedAtUtc,
  });

  /// 계좌 번호 8자리(저장 안 됨 = null).
  final String? accountNo;

  /// 상품 코드 2자리(저장 안 됨 = null).
  final String? productCode;

  /// 마지막 검증 통과 시각(검증 = 모의 서버 잔고 조회 · 기록 없음 · 거절 = null).
  final DateTime? verifiedAtUtc;
}

/// 🆕 R423 — 실전 계좌 사실(그 계좌의 실전 키 세트 · 금고의 계좌 번호).
class LiveAccountFacts {
  /// 사실을 만든다.
  const LiveAccountFacts({required this.key, this.accountNo});

  /// 실전 키 세트(저장 여부 · 마지막 조회 검증 = 실전 서버 잔고 조회).
  final LiveCredentialFacts key;

  /// 계좌 번호 8자리(저장 안 됨 = null · 🔴 VM 에는 가려서만 싣는다).
  final String? accountNo;
}

/// 계좌 화면 사실.
class AccountMappingFacts {
  /// 사실을 만든다.
  const AccountMappingFacts({
    required this.paper,
    this.live = const <LiveAccountFacts>[],
    this.accountByStrategy,
    this.decidedByStrategy,
    this.accountLabels = const <String, String>{},
    this.configGap = AccountConfigGap.simNotOpened,
  });

  /// 모의 계좌.
  final PaperAccountFacts paper;

  /// 🆕 R423 — 실전 키 세트마다 하나(없는 세트 = «등록 전»).
  final List<LiveAccountFacts> live;

  /// 지금 운영 설정(모의 개시 판)의 전략 → 계좌 별칭(없음 = 운영 설정 없음).
  final Map<String, String>? accountByStrategy;

  /// 🆕 R154 — 발주자가 정한 전략 → 계좌 별칭(사람 값 자산 · 없음 = 아직 안 정함).
  final Map<String, String>? decidedByStrategy;

  /// 🆕 R154 — 별칭 → 화면 글자(없는 별칭 = 별칭 그대로).
  final Map<String, String> accountLabels;

  /// 🆕 R468 — [accountByStrategy] 가 없는 까닭(있으면 읽지 않는다).
  final AccountConfigGap configGap;
}

String _two(int n) => n.toString().padLeft(2, '0');

String _kstShort(DateTime utc) {
  final DateTime k = utc.toUtc().add(const Duration(hours: 9));
  return '${_two(k.month)}-${_two(k.day)} ${_two(k.hour)}:${_two(k.minute)}';
}

AccountRow _paperRow(PaperAccountFacts p) {
  final String? no = p.accountNo;
  final DateTime? at = p.verifiedAtUtc;
  if (no == null) {
    return const AccountRow(
      label: '모의투자',
      kindLabel: '모의',
      maskedNumberText: '등록 전',
      checkText: '모의 키를 먼저 등록하세요(증권사 키)',
      badgeText: '실전 계좌 연결 대상 아님',
      level: UiLevel.act,
    );
  }
  return AccountRow(
    label: '모의투자',
    kindLabel: '모의 ${p.productCode ?? '01'}',
    maskedNumberText: maskAccount(no),
    checkText: at == null
        ? '모의 서버 잔고 확인 기록 없음'
        : '모의 서버 잔고 확인 ${_kstShort(at)}',
    badgeText: '실전 계좌 연결 대상 아님',
    level: at == null ? UiLevel.watch : UiLevel.info,
  );
}

/// 🆕 R423 — 실전 계좌 한 행([a] 없음 = 그 별칭의 키 세트를 모른다 · 등록 전).
AccountRow _liveRow(String label, LiveAccountFacts? a) {
  final String? no = a?.accountNo;
  final DateTime? at = a?.key.record?.lastVerifiedAtUtc;
  final (String check, UiLevel level) = switch (a?.key.status) {
    LiveCredentialStatus.rejected => (
      at == null ? '실전 서버 잔고 확인 실패' : '실전 서버 잔고 확인 실패 ${_kstShort(at)}',
      UiLevel.act,
    ),
    LiveCredentialStatus.verified when at != null => (
      '실전 서버 잔고 확인 ${_kstShort(at)}',
      UiLevel.ok,
    ),
    LiveCredentialStatus.verified ||
    LiveCredentialStatus.unverified => ('실전 서버 잔고 확인 기록 없음', UiLevel.watch),
    LiveCredentialStatus.notRegistered ||
    null => ('실전 키 등록 전: 잔고를 확인할 수 없습니다', UiLevel.watch),
  };
  return AccountRow(
    label: label,
    kindLabel: label,
    maskedNumberText: no == null ? '등록 전' : maskAccount(no),
    checkText: check,
    level: level,
  );
}

const List<(String, String)> _sleeves = <(String, String)>[
  (P0sStrategyIds.sleeveA, '슬리브 A'),
  (P0sStrategyIds.sleeveB, '슬리브 B'),
  (P0sStrategyIds.sleeveC, '슬리브 C'),
];

/// 🔴 `S03` 계좌 · 슬리브 매핑.
AccountMappingVm accountMappingVmOf(
  AccountMappingFacts f, {
  required DateTime nowUtc,
}) {
  final Map<String, String>? map = f.accountByStrategy ?? f.decidedByStrategy;
  final bool pending =
      f.accountByStrategy == null && f.decidedByStrategy != null;
  // 🆕 R468 — 못 읽은 까닭 = «시작 전»은 정말 시작 전일 때만(그 밖 = 이상 = 할 일 색).
  final String? gapLine = f.accountByStrategy == null
      ? f.configGap.line(decided: pending)
      : null;
  final bool broken = f.accountByStrategy == null && f.configGap.reason != null;
  String labelOf(String alias) => f.accountLabels[alias] ?? alias;
  LiveAccountFacts? liveOf(String alias) {
    final String? kind = kP0sLiveKeyKindOfAlias[alias.trim()];
    for (final LiveAccountFacts a in f.live) {
      if (a.key.kind == kind) return a;
    }
    return null;
  }

  final List<String> aliases = <String>[
    if (map != null)
      for (final (String id, String _) in _sleeves)
        if (map[id] != null) map[id]!,
    if (map != null && map[P0sStrategyIds.pot] != null)
      map[P0sStrategyIds.pot]!,
  ];
  final List<AccountRow> accounts = <AccountRow>[
    for (final String alias in <String>{...aliases})
      _liveRow(labelOf(alias), liveOf(alias)),
    _paperRow(f.paper),
  ];
  final List<SleeveMappingRow> mappings = <SleeveMappingRow>[
    for (final (String id, String label) in _sleeves)
      if (map?[id] case final String alias)
        SleeveMappingRow(
          sleeveLabel: label,
          accountLabel: labelOf(alias),
          subbookLine:
              id == P0sStrategyIds.sleeveA && map![P0sStrategyIds.pot] == alias
              ? 'POT(슬리브 A가 쉬는 동안 굴리는 돈)도 이 계좌에서 운용합니다.'
              : null,
          statusLine: gapLine,
          level: broken
              ? UiLevel.act
              : pending
              ? UiLevel.info
              : UiLevel.ok,
          options: <AccountMappingOption>[
            AccountMappingOption(label: labelOf(alias), selected: true),
          ],
        )
      else
        SleeveMappingRow(
          sleeveLabel: label,
          statusLine: map == null && broken ? gapLine : kSleeveUnmappedLine,
          level: UiLevel.act,
          options: const <AccountMappingOption>[],
        ),
  ];
  final DateTime k = nowUtc.toUtc().add(const Duration(hours: 9));
  return AccountMappingVm(
    accounts: accounts,
    mappings: mappings,
    asOf: AsOf(
      observedAt: nowUtc.toUtc(),
      tradeDate: TradeDate(kstDateText(nowUtc)),
      source: AsOfSource.localSqlite,
      staleAfter: kAccountMappingStaleAfter,
      label: '계좌 기준 ${kstDateText(nowUtc)} ${_two(k.hour)}:${_two(k.minute)}',
    ),
  );
}
