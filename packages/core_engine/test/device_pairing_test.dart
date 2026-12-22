// 🆕 미결 247 ⓑ — M9 S06 뷰어 페어링 동작 결과 글자(설계 13 §8 R323) · 표본 = domain_contracts `m9/device_action_results` ·
// `m9/device_access_ticket`.
//
// ① 표본에 있는 갈래 = 표본 글자 · 등급 · 코드 그대로(발급 성공 · 닿지 못함 · 생체 · 폐기 성공) · 만료 글자 = 표본 «09:15 까지 유효»
// ② 서버 거부 = 원문 코드 그대로 · 이 RPC 가 돌려줄 수 없는 코드 = 인자 오류(지어내지 않는다)
// ③ 🔴 답을 받지 못한 폐기 = «확인하지 못했다»(«끊지 못했다» 0) · 다시 눌러도 안전
// ④ 성공 · 코드 · 실패 정확히 하나 · 폐기에 발급 갈래(수명 · 생체) = 인자 오류 · `retryable` 늘 false · `handoffRoute` 늘 null
// ⑤ 🆕 R358(미결 342 ⓑ) QR 카드 = 표본 `m9/device_access`(발급 버튼) · `device_access_ticket`(QR 자리 + 만료) · `device_access_locked`
//    (머리만) 그대로 · 🔴 발급 버튼 XOR QR 자리 · 지금 ≥ 만료 = 닫힘(발급 버튼) · 잠김 = 티켓이 있어도 머리만 ·
//    🆕 R368(미결 438 ⓑ · 계약 v1.54) 연결 결과 머리 = 표본 `m9/device_access_claimed` · 원래 QR 만료까지만 · 산 티켓 · 잠김이 이긴다

import 'dart:convert';
import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';

const String _run = 'ar-1';

// 09:15 KST = 00:15 UTC.
final DateTime _exp = DateTime.utc(2026, 8, 31, 0, 15);

List<Map<String, Object?>> _rows(String name) {
  final Map<String, Object?> env = jsonDecode(
    File('../domain_contracts/fixtures/m9/$name.json').readAsStringSync(),
  ) as Map<String, Object?>;
  return (env['rows']! as List<Object?>).cast<Map<String, Object?>>();
}

Map<String, Object?> _fxResult(String runId) =>
    _rows('device_action_results')
        .firstWhere((Map<String, Object?> r) => r['action_run_id'] == runId);

void _same(ActionResult r, String fixtureRunId) {
  final Map<String, Object?> fx = _fxResult(fixtureRunId);
  expect(r.id.wire, fx['id']);
  expect(r.level.wire, fx['level']);
  expect(r.headline, fx['headline']);
  expect(r.reasonCode, fx['reason_code']);
  expect(r.retryable, fx['retryable']);
  expect(r.handoffRoute, fx['handoff_route']);
}

void _plain(ActionResult r) {
  expect(r.actionRunId, _run);
  expect(r.retryable, isFalse);
  expect(r.handoffRoute, isNull);
}

void main() {
  group('① 표본 글자', () {
    test('발급 성공 = ar_s06_01(서버 만료 한국 시각 HH:MM)', () {
      _same(
        pairingIssueResultOf(actionRunId: _run, expiresAtUtc: _exp),
        'ar_s06_01',
      );
    });

    test('발급 닿지 못함 = ar_s06_02 · 생체 = ar_s06_03', () {
      _same(
        pairingIssueResultOf(
          actionRunId: _run,
          failure: PairingCallFailure.unreachable,
        ),
        'ar_s06_02',
      );
      _same(
        pairingIssueResultOf(
          actionRunId: _run,
          failure: PairingCallFailure.biometric,
        ),
        'ar_s06_03',
      );
    });

    test('폐기 성공 = ar_s06_04', () {
      _same(pairingRevokeResultOf(actionRunId: _run, ok: true), 'ar_s06_04');
    });

    test('만료 글자 = 표본 «09:15 까지 유효» · 한국 시각 · 자정 넘김 · 오프셋 시각', () {
      final Map<String, Object?> pairing =
          _rows('device_access_ticket').single['pairing']!
              as Map<String, Object?>;
      expect(pairingExpiresText(_exp), pairing['expires_text']);
      expect(pairingExpiryClockText(DateTime.utc(2026, 12, 8, 15, 5)), '00:05');
      expect(
        pairingExpiryClockText(DateTime.utc(2026, 12, 8, 14, 59)),
        '23:59',
      );
      expect(
        pairingExpiryClockText(DateTime.parse('2026-12-08T09:07:00+09:00')),
        '09:07',
      );
    });
  });

  group('② 서버 거부 = 원문 코드', () {
    test('발급 거부 셋', () {
      final Map<String, (UiLevel, String)> want = <String, (UiLevel, String)>{
        LeaseRpcResultCodes.lost: (
          UiLevel.blocked,
          DevicePairingTexts.leaseLost('QR 을 만들지 않았습니다'),
        ),
        LeaseRpcResultCodes.deviceNotEligible: (
          UiLevel.blocked,
          DevicePairingTexts.notOperator('QR 을 만들지 않았습니다'),
        ),
        PairingRpcResultCodes.ticketInvalid: (
          UiLevel.blocked,
          DevicePairingTexts.issueTicketInvalid,
        ),
      };
      for (final MapEntry<String, (UiLevel, String)> e in want.entries) {
        final ActionResult r = pairingIssueResultOf(
          actionRunId: _run,
          code: e.key,
        );
        _plain(r);
        expect(r.id, SettingsActionId.devicePairingTicketCreate);
        expect(
          (r.level, r.headline, r.reasonCode),
          (e.value.$1, e.value.$2, e.key),
        );
      }
      for (final String bad in <String>[
        PairingRpcResultCodes.ticketExpired,
        PairingRpcResultCodes.deviceNotEligible,
        LeaseRpcResultCodes.heldByOther,
        'NOPE',
      ]) {
        expect(
          () => pairingIssueResultOf(actionRunId: _run, code: bad),
          throwsArgumentError,
          reason: bad,
        );
      }
    });

    test('폐기 거부 셋', () {
      final Map<String, (UiLevel, String)> want = <String, (UiLevel, String)>{
        LeaseRpcResultCodes.lost: (
          UiLevel.blocked,
          DevicePairingTexts.leaseLost('연결을 끊지 않았습니다'),
        ),
        LeaseRpcResultCodes.deviceNotEligible: (
          UiLevel.blocked,
          DevicePairingTexts.notOperator('연결을 끊지 않았습니다'),
        ),
        PairingRpcResultCodes.deviceNotEligible: (
          UiLevel.blocked,
          DevicePairingTexts.revokeNotViewer,
        ),
      };
      for (final MapEntry<String, (UiLevel, String)> e in want.entries) {
        final ActionResult r = pairingRevokeResultOf(
          actionRunId: _run,
          code: e.key,
        );
        _plain(r);
        expect(r.id, SettingsActionId.deviceTokenRevoke);
        expect(
          (r.level, r.headline, r.reasonCode),
          (e.value.$1, e.value.$2, e.key),
        );
      }
      for (final String bad in <String>[
        PairingRpcResultCodes.ticketInvalid,
        PairingRpcResultCodes.ticketExpired,
        SettingsResultCodes.deviceAlreadyRevoked,
        'NOPE',
      ]) {
        expect(
          () => pairingRevokeResultOf(actionRunId: _run, code: bad),
          throwsArgumentError,
          reason: bad,
        );
      }
    });
  });

  group('③ 답이 없는 갈래', () {
    test('발급 — 갈래마다 글자 · 등급 · 코드(계약에 있는 것만)', () {
      final Map<PairingCallFailure, (UiLevel, String, String?)> want =
          <PairingCallFailure, (UiLevel, String, String?)>{
            PairingCallFailure.notConfigured: (
              UiLevel.blocked,
              DevicePairingTexts.notConfigured('QR 을 만들지 않았습니다'),
              null,
            ),
            PairingCallFailure.notSignedIn: (
              UiLevel.act,
              DevicePairingTexts.notSignedIn('QR 을 만들지 않았습니다'),
              null,
            ),
            PairingCallFailure.unreachable: (
              UiLevel.act,
              DevicePairingTexts.issueUnreachable,
              null,
            ),
            PairingCallFailure.unreadable: (
              UiLevel.act,
              DevicePairingTexts.issueUnreadable,
              null,
            ),
            PairingCallFailure.noLease: (
              UiLevel.blocked,
              DevicePairingTexts.noLease('QR 을 만들지 않았습니다'),
              null,
            ),
            PairingCallFailure.noTicketTtl: (
              UiLevel.blocked,
              DevicePairingTexts.issueNoTtl,
              null,
            ),
            PairingCallFailure.biometric: (
              UiLevel.blocked,
              DevicePairingTexts.issueBiometric,
              SettingsResultCodes.biometricUnavailable,
            ),
          };
      expect(want.keys.toSet(), PairingCallFailure.values.toSet());
      for (final MapEntry<PairingCallFailure, (UiLevel, String, String?)> e
          in want.entries) {
        final ActionResult r = pairingIssueResultOf(
          actionRunId: _run,
          failure: e.key,
        );
        _plain(r);
        expect(
          (r.level, r.headline, r.reasonCode),
          e.value,
          reason: '${e.key}',
        );
      }
      // 연결 값 축 코드는 그 갈래에서만 싣는다.
      expect(
        pairingIssueResultOf(
          actionRunId: _run,
          failure: PairingCallFailure.notConfigured,
          inputCode: SupabaseInputResultCodes.notPublishableKey,
        ).reasonCode,
        SupabaseInputResultCodes.notPublishableKey,
      );
      expect(
        pairingIssueResultOf(
          actionRunId: _run,
          failure: PairingCallFailure.unreachable,
          inputCode: SupabaseInputResultCodes.notPublishableKey,
        ).reasonCode,
        isNull,
      );
    });

    test('🔴 폐기 — 답을 받지 못함 = «확인하지 못했다»(«끊지 못했다» 0) · 다시 눌러도 안전', () {
      for (final PairingCallFailure f in <PairingCallFailure>[
        PairingCallFailure.unreachable,
        PairingCallFailure.unreadable,
      ]) {
        final ActionResult r = pairingRevokeResultOf(
          actionRunId: _run,
          failure: f,
        );
        _plain(r);
        expect(
          (r.level, r.headline, r.reasonCode),
          (UiLevel.watch, DevicePairingTexts.revokeUnknown, null),
        );
        expect(r.headline, contains('확인하지 못했습니다'));
        expect(r.headline, contains('다시 눌러도 안전'));
        expect(r.headline, isNot(contains('끊지 못했')));
      }
      expect(
        pairingRevokeResultOf(
          actionRunId: _run,
          failure: PairingCallFailure.notConfigured,
        ).headline,
        DevicePairingTexts.notConfigured('연결을 끊지 않았습니다'),
      );
      final ActionResult signedOut = pairingRevokeResultOf(
        actionRunId: _run,
        failure: PairingCallFailure.notSignedIn,
      );
      expect(
        (signedOut.level, signedOut.headline),
        (UiLevel.act, DevicePairingTexts.notSignedIn('연결을 끊지 않았습니다')),
      );
      final ActionResult noLease = pairingRevokeResultOf(
        actionRunId: _run,
        failure: PairingCallFailure.noLease,
      );
      expect(
        (noLease.level, noLease.headline, noLease.reasonCode),
        (UiLevel.blocked, DevicePairingTexts.noLease('연결을 끊지 않았습니다'), null),
      );
    });
  });

  group('④ 인자', () {
    test('성공 · 코드 · 실패 정확히 하나', () {
      expect(
        () => pairingIssueResultOf(actionRunId: _run),
        throwsArgumentError,
      );
      expect(
        () => pairingIssueResultOf(
          actionRunId: _run,
          expiresAtUtc: _exp,
          code: LeaseRpcResultCodes.lost,
        ),
        throwsArgumentError,
      );
      expect(
        () => pairingIssueResultOf(
          actionRunId: _run,
          code: LeaseRpcResultCodes.lost,
          failure: PairingCallFailure.unreachable,
        ),
        throwsArgumentError,
      );
      expect(
        () => pairingRevokeResultOf(actionRunId: _run),
        throwsArgumentError,
      );
      expect(
        () => pairingRevokeResultOf(
          actionRunId: _run,
          ok: true,
          failure: PairingCallFailure.unreachable,
        ),
        throwsArgumentError,
      );
      expect(
        () => pairingRevokeResultOf(
          actionRunId: _run,
          ok: true,
          code: LeaseRpcResultCodes.lost,
        ),
        throwsArgumentError,
      );
    });

    test('폐기에 발급 갈래(수명 · 생체) = 인자 오류', () {
      for (final PairingCallFailure f in <PairingCallFailure>[
        PairingCallFailure.noTicketTtl,
        PairingCallFailure.biometric,
      ]) {
        expect(
          () => pairingRevokeResultOf(actionRunId: _run, failure: f),
          throwsArgumentError,
        );
      }
    });

    test('🔴 글자에 시각 외 값 0 — 만료 글자 = 한국 HH:MM 하나', () {
      final ActionResult r = pairingIssueResultOf(
        actionRunId: _run,
        expiresAtUtc: DateTime.utc(2026, 12, 8, 3, 4, 59),
      );
      expect(r.headline, 'QR 을 만들었습니다. 12:04 까지 스캔하세요.');
    });
  });

  group('⑤ 🆕 R358 QR 카드(PairingTicketCard)', () {
    Map<String, Object?> js(PairingTicketCard c) =>
        jsonDecode(jsonEncode(c.toJson())) as Map<String, Object?>;
    Map<String, Object?> card(String fixture) =>
        _rows(fixture).first['pairing']! as Map<String, Object?>;
    // 표본 만료 09:15 KST 앞 · 뒤.
    final DateTime before = DateTime.utc(2026, 8, 31, 0, 14, 59);

    test('티켓 없음 = 표본 m9/device_access(머리 · «QR 만들기» 버튼 · 자리 · 만료 0)', () {
      final PairingTicketCard c = pairingTicketCardOf(
        DevicePairingFacts(nowUtc: before),
      );
      expect(js(c), card('device_access'));
      expect(js(c), card('device_access_no_viewers'));
      expect(c.issueAction, kPairingIssueAction);
      expect(
        kPairingIssueAction.id,
        SettingsActionId.devicePairingTicketCreate,
      );
      expect(kPairingIssueAction.args, isEmpty);
    });

    test(
      '🔴 지금 < 쥔 티켓 만료 = 표본 device_access_ticket(QR 자리 + «09:15 까지 유효» · 버튼 0)',
      () {
        final PairingTicketCard c = pairingTicketCardOf(
          DevicePairingFacts(nowUtc: before, ticketExpiresAtUtc: _exp),
        );
        expect(js(c), card('device_access_ticket'));
        expect(c.qrSlotId, SettingsSlotIds.pairingQrDisplay);
        expect(c.issueAction, isNull);
      },
    );

    test('🔴 지금 ≥ 만료 = 카드를 닫는다(발급 버튼 · 자리 · 만료 0) — 만료 순간 그 자체도 닫힘', () {
      for (final DateTime now in <DateTime>[
        _exp,
        _exp.add(const Duration(seconds: 1)),
        _exp.add(const Duration(days: 1)),
      ]) {
        final PairingTicketCard c = pairingTicketCardOf(
          DevicePairingFacts(nowUtc: now, ticketExpiresAtUtc: _exp),
        );
        expect(js(c), card('device_access'), reason: '$now');
      }
    });

    test('🆕 R368 — 지금 < 쓰인 티켓의 원래 만료 = 표본 device_access_claimed(연결 결과 머리 · «QR 만들기» 그대로 · 자리 · 만료 0)', () {
      final PairingTicketCard c = pairingTicketCardOf(
        DevicePairingFacts(nowUtc: before, claimedUntilUtc: _exp),
      );
      expect(js(c), card('device_access_claimed'));
      expect(c.headline, PairingTicketCardTexts.headlineClaimed);
      expect(c.issueAction, kPairingIssueAction);
      // 버튼 이름 = 글자 속 이름(누를 것을 말한다).
      expect(c.headline, contains('«${PairingTicketCardTexts.issueLabel}»'));
    });

    test('🔴 R368 — 원래 만료가 되면 보통 머리로 돌아간다(그 순간 그 자체도) · 오프셋 시각도 같은 순간', () {
      for (final DateTime now in <DateTime>[
        _exp,
        _exp.add(const Duration(days: 1)),
      ]) {
        final PairingTicketCard c = pairingTicketCardOf(
          DevicePairingFacts(nowUtc: now, claimedUntilUtc: _exp),
        );
        expect(js(c), card('device_access'), reason: '$now');
      }
      final PairingTicketCard local = pairingTicketCardOf(
        DevicePairingFacts(
          nowUtc: before.toLocal(),
          claimedUntilUtc: _exp.toLocal(),
        ),
      );
      expect(js(local), card('device_access_claimed'));
    });

    test('🔴 R368 — 산 티켓이 이긴다(QR 자리 · 새 QR 을 보이는 동안 앞 결과를 말하지 않는다) · 만료된 티켓 곁 = 결과 머리', () {
      expect(
        js(
          pairingTicketCardOf(
            DevicePairingFacts(
              nowUtc: before,
              ticketExpiresAtUtc: _exp,
              claimedUntilUtc: _exp,
            ),
          ),
        ),
        card('device_access_ticket'),
      );
      expect(
        js(
          pairingTicketCardOf(
            DevicePairingFacts(
              nowUtc: _exp,
              ticketExpiresAtUtc: _exp,
              claimedUntilUtc: _exp.add(const Duration(minutes: 1)),
            ),
          ),
        ),
        card('device_access_claimed'),
      );
    });

    test('🔴 R368 — 잠김 = 연결 결과가 있어도 표본 device_access_locked(머리만)', () {
      expect(
        js(
          pairingTicketCardOf(
            DevicePairingFacts(nowUtc: before, claimedUntilUtc: _exp),
            locked: true,
          ),
        ),
        card('device_access_locked'),
      );
    });

    test('지금 · 만료가 오프셋 시각이어도 같은 순간으로 견준다', () {
      final PairingTicketCard c = pairingTicketCardOf(
        DevicePairingFacts(
          nowUtc: before.toLocal(),
          ticketExpiresAtUtc: _exp.toLocal(),
        ),
      );
      expect(c.qrSlotId, SettingsSlotIds.pairingQrDisplay);
      expect(c.expiresText, '09:15 까지 유효');
    });

    test(
      '🔴 잠김 = 표본 device_access_locked(머리만 — 티켓이 살아 있어도 버튼 · 자리 · 만료 0 · K35)',
      () {
        for (final DateTime? exp in <DateTime?>[null, _exp]) {
          final PairingTicketCard c = pairingTicketCardOf(
            DevicePairingFacts(nowUtc: before, ticketExpiresAtUtc: exp),
            locked: true,
          );
          expect(js(c), card('device_access_locked'), reason: '$exp');
        }
      },
    );

    test('🔴 버튼 XOR 자리 · 자리 ⇔ 만료(모든 갈래)', () {
      for (final bool locked in <bool>[false, true]) {
        for (final DateTime? exp in <DateTime?>[null, _exp, before]) {
          final PairingTicketCard c = pairingTicketCardOf(
            DevicePairingFacts(nowUtc: before, ticketExpiresAtUtc: exp),
            locked: locked,
          );
          expect(
            c.issueAction != null && c.qrSlotId != null,
            isFalse,
            reason: '$locked $exp',
          );
          expect(c.qrSlotId != null, c.expiresText != null);
          // 잠김이 아니면 버튼 · 자리 가운데 하나는 늘 있다.
          expect(
            locked || c.issueAction != null || c.qrSlotId != null,
            isTrue,
            reason: '$locked $exp',
          );
        }
      }
    });
  });
}
