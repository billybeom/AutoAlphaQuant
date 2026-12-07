// E16b — X1-2 이전 티켓(설계 13 §8 R117 B6 · SPEC v2.45 04 §3-1 ②).
//
// 🔵 잡는 것: ① 영수증 = RETIRED 끝난 저널에서만(그 앞 · 중단 = 없음) ② 발급 = 6키 · 만료 = 지금 + TTL · 칸 꼴 검사
//    ③ 페이로드 왕복 · 다른 키 · 빠진 키 · 글자 아님 · 시간대 없는 만료 = 거부 ④ 유효 = 신뢰 시각 < 만료 · 모름 = 무효.
// 🆕 R340 D9e2 ⑤ 서버 만료로 발급(`issued`) = 그 시각 그대로 · UTC 아님 = 거부 ⑥ 논스 = 32바이트 base64url 43자(덧붙임 0) · 같은 씨앗 = 같음
//    ⑦ 논스 해시 = sha256(utf8) 16진 64 소문자(독립 계산 벡터) · 꼴 아님 = ArgumentError(🔴 값 가림).
import 'dart:convert';
import 'dart:math' show Random;

import 'package:core_engine/core_engine.dart';
import 'package:test/test.dart';

const String _run = 'mig-2026-12-01-1';
final DateTime _t = DateTime.utc(2026, 12, 1, 3);
final String _sha = 'a' * 64;
final String _chain = 'b' * 64;
const String _nonce = 'n0nce_ABCDEFGHIJKLMNOPQRS';

MigrationStepRow _r(PlanStep s, MigrationStepState st) =>
    MigrationStepRow(runId: _run, step: s.wire, state: st.wire, atUtc: _t);

List<MigrationStepRow> _doneThrough(PlanStep upTo) => <MigrationStepRow>[
  for (final PlanStep s in PlanStep.values.take(
    upTo.index + 1,
  )) ...<MigrationStepRow>[
    _r(s, MigrationStepState.entered),
    _r(s, MigrationStepState.done),
  ],
];

DemotionReceipt _receipt() =>
    demotionReceiptOf(planProgressOf(_run, _doneThrough(PlanStep.retired)))!;

TransferTicket _issue({
  String? sha,
  String? chain,
  String date = '2026-11-30',
  String nonce = _nonce,
  Duration ttl = const Duration(minutes: 15),
}) => TransferTicket.issue(
  _receipt(),
  backupSha256: sha ?? _sha,
  chainHash: chain ?? _chain,
  authoredDate: date,
  nonce: nonce,
  trustedNowUtc: _t,
  ttl: ttl,
);

void main() {
  test('🔴 영수증 = RETIRED 끝난 저널에서만 — 그 앞 · 들어가기만 · 중단 = 없음', () {
    expect(
      demotionReceiptOf(
        planProgressOf(_run, _doneThrough(PlanStep.keysDeleted)),
      ),
      isNull,
    );
    expect(
      demotionReceiptOf(
        planProgressOf(_run, <MigrationStepRow>[
          ..._doneThrough(PlanStep.keysDeleted),
          _r(PlanStep.retired, MigrationStepState.entered),
        ]),
      ),
      isNull,
    );
    expect(
      demotionReceiptOf(
        planProgressOf(_run, <MigrationStepRow>[
          _r(PlanStep.freeze, MigrationStepState.entered),
          _r(PlanStep.freeze, MigrationStepState.failed),
        ]),
      ),
      isNull,
    );
    expect(_receipt().runId, _run);
    expect(
      demotionReceiptOf(
        planProgressOf(_run, _doneThrough(PlanStep.ticketIssued)),
      )!.runId,
      _run,
    );
  });

  test('🔴 발급 — 페이로드 = 정확히 6키 · id = xt-{이전} · 만료 = 신뢰 시각 + TTL', () {
    final TransferTicket t = _issue();
    final Map<String, Object?> j =
        jsonDecode(t.toPayload()) as Map<String, Object?>;
    expect(j.keys.toList(), kTransferTicketKeys);
    expect(j, <String, Object?>{
      'id': 'xt-$_run',
      'sha256': _sha,
      'chain': _chain,
      'date': '2026-11-30',
      'nonce': _nonce,
      'exp': '2026-12-01T03:15:00.000Z',
    });
    expect(t.expiresAtUtc, DateTime.utc(2026, 12, 1, 3, 15));
  });

  test('발급 칸 꼴 — TTL 0 · sha · chain · 날 · 논스', () {
    expect(() => _issue(ttl: Duration.zero), throwsArgumentError);
    expect(() => _issue(sha: 'A' * 64), throwsArgumentError);
    expect(() => _issue(chain: 'b' * 63), throwsArgumentError);
    expect(() => _issue(date: '2026-11-3'), throwsArgumentError);
    expect(() => _issue(nonce: 'short'), throwsArgumentError);
    expect(() => _issue(nonce: '${'x' * 22}!'), throwsArgumentError);
  });

  test('페이로드 왕복', () {
    final TransferTicket t = _issue();
    final TransferTicket back = TransferTicket.parse(t.toPayload());
    expect(
      (
        back.ticketId,
        back.backupSha256,
        back.chainHash,
        back.authoredDate,
        back.nonce,
        back.expiresAtUtc,
      ),
      (t.ticketId, _sha, _chain, '2026-11-30', _nonce, t.expiresAtUtc),
    );
  });

  test('🔴 페이로드 거부 — 다른 키(시크릿) · 빠진 키 · 글자 아님 · 시간대 없는 만료 · 객체 아님', () {
    Map<String, Object?> base() =>
        jsonDecode(_issue().toPayload()) as Map<String, Object?>;
    String enc(Map<String, Object?> m) => jsonEncode(m);
    expect(
      () => TransferTicket.parse(enc(base()..['appKey'] = 'x')),
      throwsFormatException,
    );
    expect(
      () => TransferTicket.parse(enc(base()..remove('nonce'))),
      throwsFormatException,
    );
    expect(
      () => TransferTicket.parse(enc(base()..['date'] = 20261130)),
      throwsFormatException,
    );
    expect(
      () => TransferTicket.parse(enc(base()..['exp'] = '2026-12-01T03:15:00')),
      throwsFormatException,
    );
    expect(
      () => TransferTicket.parse(enc(base()..['id'] = 'mig-1')),
      throwsFormatException,
    );
    expect(() => TransferTicket.parse('[]'), throwsFormatException);
  });

  test('🔴 유효 = 신뢰 시각 < 만료 · 모름 · 만료 시각 · 뒤 = 무효', () {
    final TransferTicket t = _issue();
    expect(transferTicketValid(t, null), isFalse);
    expect(
      transferTicketValid(t, DateTime.utc(2026, 12, 1, 3, 14, 59)),
      isTrue,
    );
    expect(transferTicketValid(t, DateTime.utc(2026, 12, 1, 3, 15)), isFalse);
    expect(transferTicketValid(t, DateTime.utc(2026, 12, 1, 4)), isFalse);
  });

  test(
    '🆕 서버 만료로 발급 — 만료 = 준 시각 그대로 · id = xt-{이전} · UTC 아님 = 거부 · 칸 꼴 검사 같음',
    () {
      final DateTime exp = DateTime.utc(2026, 12, 1, 3, 42, 7);
      TransferTicket issued({DateTime? at, String nonce = _nonce}) =>
          TransferTicket.issued(
            _receipt(),
            backupSha256: _sha,
            chainHash: _chain,
            authoredDate: '2026-11-30',
            nonce: nonce,
            expiresAtUtc: at ?? exp,
          );
      final TransferTicket t = issued();
      expect(t.ticketId, 'xt-$_run');
      expect(t.expiresAtUtc, exp);
      expect(
        (jsonDecode(t.toPayload()) as Map<String, Object?>)['exp'],
        '2026-12-01T03:42:07.000Z',
      );
      expect(TransferTicket.parse(t.toPayload()).expiresAtUtc, exp);
      expect(() => issued(at: DateTime(2026, 12, 1, 3)), throwsArgumentError);
      expect(() => issued(nonce: 'short'), throwsArgumentError);
    },
  );

  test(
    '🆕 논스 = 32바이트 → base64url 43자(덧붙임 0) · 꼴 통과 · 같은 씨앗 = 같음 · 다른 씨앗 = 다름',
    () {
      final String a = newTransferTicketNonce(Random(1));
      expect(a, hasLength(43));
      expect(RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(a), isTrue);
      expect(base64Url.decode('$a='), hasLength(32));
      expect(newTransferTicketNonce(Random(1)), a);
      expect(newTransferTicketNonce(Random(2)), isNot(a));
      final Random r = Random(3);
      expect(newTransferTicketNonce(r), isNot(newTransferTicketNonce(r)));
      expect(transferTicketNonceHash(a), hasLength(64));
    },
  );

  test('🆕 논스 해시 = sha256(utf8) 16진 64 소문자(독립 벡터) · 🔴 꼴 아님 = ArgumentError · 값 가림', () {
    expect(
      transferTicketNonceHash(_nonce),
      'c869f991931a0d58c17f35ca6ce51746a9d8ac83b19ef79b6e76a60a55902490',
    );
    for (final String bad in <String>['short', '${'x' * 22}!', 'x' * 129]) {
      expect(
        () => transferTicketNonceHash(bad),
        throwsA(
          isA<ArgumentError>().having(
            (ArgumentError e) => e.toString(),
            'message',
            isNot(contains(bad)),
          ),
        ),
      );
    }
    expect(transferTicketNonceHash('x' * 128), hasLength(64));
    expect(transferTicketNonceHash('x' * 22), hasLength(64));
  });
}
