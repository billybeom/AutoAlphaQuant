// C-97 계약 v1.65 — 오래 쉰 뒤의 안전 정지를 사람이 확인하는 단추 — 01 §73
// (🆕 계약 v1.65 · 발주자 결정 OD3 · OD4(13 §8 R431) · 세부 = 발주자 위임 2026-11-14 — 권고대로 · K566~ · 01 §8 미결 579 · 13 §8 R446).
//
// 정의: 「안전 정지는 날이 바뀌어도 저절로 풀리지 않는다 — 사람이 재개 화면에서 확인해야 하고, 화면은 지금 할 일과 까닭을 말한다」.
//   ① 판 · 표본(1.65.0 · 431 · 신설 4) ② 게이트 칸 둘(8벌 전부 키 · 왕복 · 없는 키 = null) ③ 단추 ⇔ 안전 정지 ∧ 확인 전 ∧ 막는 것 0 ·
//   문단 ⇔ 안전 정지 ④ 결과 6 = 남김 1 + 거부 5(사전 ∪ 멈춤 사유 셋) ⑤ 이름 셋(동작 · 저널 · 사전 도메인) ⑥ 원천 주석 · 판 이력.
// 🔴 이 판 = 계약 + core · data_sync · `ui_safety` · 운영 앱 한 PR — 창구 · 라우트 · 제출 DTO · DDL · 뷰어 · 한도 수치 0.

import 'dart:convert';
import 'dart:io';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';

import 'c00_support.dart';

Map<String, Object?> _env(String path) =>
    jsonDecode(readFixture(path)) as Map<String, Object?>;

List<Map<String, Object?>> _rows(String path) =>
    (_env(path)['rows']! as List<Object?>).cast<Map<String, Object?>>();

String _lib(String rel) => File('${libDir.path}/src/$rel').readAsStringSync();

const List<String> _stops = <String>[
  FixturePaths.x2ResumeGateSafetyStop,
  FixturePaths.x2ResumeGateSafetyStopConfirmed,
  FixturePaths.x2ResumeGateSafetyStopRecon,
];

void main() {
  final List<String> gates = <String>[
    for (final String p in FixturePaths.all)
      if (p.startsWith('x2/resume_gate_')) p,
  ];

  group('C-97 계약 v1.65 (01 §73)', () {
    // 🔵 v1.66(01 §74) — 판 글자 · 수 고정 = 최신 창 시험(C-98 ①)만.
    test('C-97 ① 판 · 표본 — 1.65.0 이상 · 431 이상(신설 4) · 봉투 판 = 계약 판', () {
      expect(contractVersion.compareTo('1.65.0'), greaterThanOrEqualTo(0));
      expect(FixturePaths.all.length, greaterThanOrEqualTo(431));
      expect(allFixtureFilesOnDisk(), hasLength(FixturePaths.all.length));
      expect(
        FixturePaths.all,
        containsAll(<String>[..._stops, FixturePaths.x2ResumeReleaseResults]),
      );
      for (final String path in FixturePaths.all) {
        final Map<String, Object?> meta =
            _env(path)['meta']! as Map<String, Object?>;
        expect(meta['contract_version'], contractVersion, reason: path);
      }
    });

    test('C-97 ② 칸 — 게이트 8벌 전부 두 키 · 왕복 = 같은 글자 · 없는 키(앞 판) = null', () {
      expect(gates, hasLength(8));
      for (final String path in gates) {
        final Map<String, Object?> raw = _rows(path).single;
        expect(raw, contains('release_text'), reason: path);
        expect(raw, contains('release'), reason: path);
        final ResumeGateVm vm = ResumeGateVm.fromJson(raw);
        final Map<String, Object?> back =
            jsonDecode(jsonEncode(vm.toJson())) as Map<String, Object?>;
        expect(back['release_text'], raw['release_text'], reason: path);
        expect(back['release'], raw['release'], reason: path);
        expect(ResumeGateVm.fromJson(back), vm, reason: path);
        final ResumeGateVm old = ResumeGateVm.fromJson(
          <String, Object?>{...raw}
            ..remove('release_text')
            ..remove('release'),
        );
        expect((old.releaseText, old.release), (null, null), reason: path);
      }
    });

    test('C-97 ③ 🔴 문단 ⇔ 안전 정지 · 단추 = 확인할 수 있을 때만(인자 0 · 잠김 아님)', () {
      for (final String path in gates) {
        final ResumeGateVm vm = ResumeGateVm.fromJson(_rows(path).single);
        final bool stopped = _stops.contains(path);
        expect(vm.releaseText != null, stopped, reason: path);
        expect(
          vm.rows.any(
            (ResumeGateRow r) =>
                r.reasonCode == ResumeItemReasonCodes.safetyStop,
          ),
          stopped,
          reason: path,
        );
        expect(
          vm.release != null,
          path == FixturePaths.x2ResumeGateSafetyStop,
          reason: path,
        );
        if (stopped) {
          expect(vm.level, UiLevel.blocked, reason: path);
          expect(vm.modeLabel, endsWith('안전 정지'), reason: path);
          expect(vm.headline, contains('재개 화면에서 직접 확인해야'), reason: path);
        }
        if (vm.release == null) continue;
        expect(vm.release!.id, SafetyActionId.resumeRelease);
        expect(vm.release!.args, isEmpty);
        expect(vm.lockedLabel, isNull);
        // 누르면 무슨 일이 생기는지(밀린 계획을 새로 주문하지 않는다)까지 말한다.
        expect(vm.releaseText, contains('새로 주문하지 않고'));
        expect(vm.releaseText, contains('저절로 풀리지 않습니다'));
      }
    });

    test('C-97 ④ 결과 — 남김 1 + 거부 5 = 사전 둘 ∪ 멈춤 사유 셋 · id · 다시 시도 0', () {
      final List<SafetyActionResult> rs = <SafetyActionResult>[
        for (final Map<String, Object?> r in _rows(
          FixturePaths.x2ResumeReleaseResults,
        ))
          SafetyActionResult.fromJson(r),
      ];
      expect(rs.map((SafetyActionResult r) => r.reasonCode).toSet(), <String?>{
        null,
        ...ResumeReleaseResultCodes.values,
        ResumeItemReasonCodes.reconMismatch,
        ResumeItemReasonCodes.unknownOrders,
        ResumeItemReasonCodes.residualOrders,
      });
      expect(rs, hasLength(6));
      for (final SafetyActionResult r in rs) {
        expect(r.id, SafetyActionId.resumeRelease, reason: r.actionRunId);
        expect(
          (r.handoffRoute, r.retryable),
          (null, false),
          reason: r.actionRunId,
        );
        expect(r.level == UiLevel.ok, r.reasonCode == null);
      }
    });

    test('C-97 ⑤ 이름 — 동작 id = 저널 kind(글자 같고 축 다름) · 사전 도메인 · 멈춤 사유와 겹침 0', () {
      expect(SafetyActionId.resumeRelease.wire, 'RESUME_RELEASE');
      expect(
        DecisionJournalKinds.resumeRelease,
        SafetyActionId.resumeRelease.wire,
      );
      expect(
        ContractCodes.byDomain['resume_release_result'],
        ResumeReleaseResultCodes.values,
      );
      expect(ResumeReleaseResultCodes.values, <String>{
        'RESUME_RELEASE_NOT_STOPPED',
        'RESUME_RELEASE_ALREADY',
      });
      expect(
        ResumeReleaseResultCodes.values.intersection(
          ResumeItemReasonCodes.values,
        ),
        isEmpty,
      );
      // 이 확인은 규칙에서 벗어난 일이 아니다 — 이탈 배지 사전에 넣지 않는다.
      expect(
        DeviationKindCodes.values,
        isNot(contains(DecisionJournalKinds.resumeRelease)),
      );
    });

    test('C-97 ⑥ 원천 주석 · 판 이력 — 1.65.0 · 01 §73 · 표본 · 생성 도구 · 앞 판 1.64.0', () {
      final String dto = _lib('dto/resume.dart');
      expect(dto, contains('01 §73'));
      expect(dto, contains('SafetyActionCall? release'));
      final String ver = _lib('contract_version.dart');
      expect(ver, contains("'1.65.0'"));
      expect(ver, contains('01 §73'));
      expect(ver, contains('x2/resume_gate_safety_stop'));
      expect(ver, contains('gen_v165_safety_stop_release_fixtures.py'));
      expect(ver, contains("'1.64.0'"));
      expect(ver, contains("'1.63.0'"));
    });
  });
}
