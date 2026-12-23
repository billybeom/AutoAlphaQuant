// E11q-c1b — 실전 키 검증 사실(설계 13 §8 R196 · 미결 207 ⓑ).
//
// 🔴 별칭 → 세트(general → KIS_LIVE · isa → KIS_ISA · 🔵 R387 pension → KIS_PENSION) · 대응표 밖 별칭 = 세트 모름(아직) ·
//    통과 = 필요한 세트 모두 OK · 실패 = 하나라도 INVALID · 그 밖 = null.

import 'package:core_engine/core_engine.dart';
import 'package:domain_contracts/domain_contracts.dart'
    show CredentialKindCodes;
import 'package:test/test.dart';

CredentialHealthRecord _r(String kind, String health) => CredentialHealthRecord(
  kind: kind,
  health: health,
  lastVerifiedAtUtc: DateTime.utc(2026, 12, 21, 1),
);

const Map<String, String> _p0s = <String, String>{
  'P0S_A': 'isa',
  'P0S_B': 'pension',
  'P0S_C': 'general',
  'P0S_POT': 'isa',
};

void main() {
  test('🔵 R387 별칭 → 세트 = 계좌마다 하나(위탁 · ISA · 연금저축 따로) · 기록 별칭 = 표본 글자', () {
    expect(kP0sLiveKeyKindOfAlias, <String, String>{
      'general': CredentialKindCodes.kisLive,
      'pension': CredentialKindCodes.kisPension,
      'isa': CredentialKindCodes.kisIsa,
    });
    expect(
      kP0sLiveKeyKindOfAlias.values.toSet(),
      hasLength(kP0sLiveKeyKindOfAlias.length),
      reason: '두 계좌가 세트 하나를 나눠 쓰지 않는다',
    );
    // 🆕 R202 — 연금저축 = 상품코드 22 · 🆕 R262(A-2) 일반 위탁 = 01 고정 · ISA = 저장된 세트 값.
    expect(kP0sLiveProductCodeOfAlias, <String, String>{
      'general': '01',
      'pension': '22',
    });
    expect(
      kSimToAutoWatchdogPrepareFailedHeadline,
      startsWith('외부 감시를 준비하지 못해 전환하지 않았습니다'),
    );
    expect(kLiveKeyRegistryAlias, <String, String>{
      CredentialKindCodes.kisLive: 'kis_live',
      CredentialKindCodes.kisIsa: 'kis_isa',
      CredentialKindCodes.kisPension: 'kis_pension',
    });
  });

  test('필요한 세트 = 대응표 별칭의 세트 · 공백은 다듬는다 · 대응표 밖 별칭 = null', () {
    expect(requiredLiveKeyKindsOf(_p0s), <String>{
      CredentialKindCodes.kisLive,
      CredentialKindCodes.kisIsa,
      CredentialKindCodes.kisPension,
    });
    expect(
      requiredLiveKeyKindsOf(const <String, String>{'P0S_B': ' pension '}),
      <String>{CredentialKindCodes.kisPension},
    );
    expect(
      requiredLiveKeyKindsOf(const <String, String>{'P0S_A': 'irp'}),
      isNull,
    );
    expect(requiredLiveKeyKindsOf(const <String, String>{}), isEmpty);
  });

  test('🔴 사실 = 모두 OK 통과 · 하나라도 INVALID 실패 · 기록 없음 · UNKNOWN · 세트 모름 = 아직', () {
    final Set<String> all = requiredLiveKeyKindsOf(_p0s)!;
    bool? of(List<CredentialHealthRecord> rs, [Set<String>? req]) =>
        liveKeysVerifiedOf(required: req ?? all, records: rs);
    expect(
      of(<CredentialHealthRecord>[
        _r(CredentialKindCodes.kisLive, CredentialHealthCodes.ok),
        _r(CredentialKindCodes.kisIsa, CredentialHealthCodes.ok),
        _r(CredentialKindCodes.kisPension, CredentialHealthCodes.ok),
      ]),
      isTrue,
    );
    // 🔴 R387 — 위탁 · ISA 만 통과 = 아직(연금저축 키가 빠졌다) · 연금저축 거절 = 실패.
    expect(
      of(<CredentialHealthRecord>[
        _r(CredentialKindCodes.kisLive, CredentialHealthCodes.ok),
        _r(CredentialKindCodes.kisIsa, CredentialHealthCodes.ok),
      ]),
      isNull,
    );
    expect(
      of(<CredentialHealthRecord>[
        _r(CredentialKindCodes.kisLive, CredentialHealthCodes.ok),
        _r(CredentialKindCodes.kisIsa, CredentialHealthCodes.ok),
        _r(CredentialKindCodes.kisPension, CredentialHealthCodes.invalid),
      ]),
      isFalse,
    );
    expect(
      of(<CredentialHealthRecord>[
        _r(CredentialKindCodes.kisLive, CredentialHealthCodes.ok),
      ]),
      isNull,
    );
    expect(
      of(<CredentialHealthRecord>[
        _r(CredentialKindCodes.kisLive, CredentialHealthCodes.invalid),
      ]),
      isFalse,
    );
    expect(
      of(<CredentialHealthRecord>[
        _r(CredentialKindCodes.kisLive, CredentialHealthCodes.ok),
        _r(CredentialKindCodes.kisIsa, CredentialHealthCodes.unknown),
        _r(CredentialKindCodes.kisPension, CredentialHealthCodes.ok),
      ]),
      isNull,
    );
    // 모의 세트 기록은 실전 판정에 들지 않는다.
    expect(
      of(<CredentialHealthRecord>[
        _r(CredentialKindCodes.kisPaper, CredentialHealthCodes.ok),
      ]),
      isNull,
    );
    expect(of(const <CredentialHealthRecord>[], <String>{}), isNull);
    expect(liveKeysVerifiedOf(required: null, records: const []), isNull);
  });
}
