// C-87 계약 v1.55 — S06 조회 기기 목록 읽기 실패 칸 — 01 §63
// (🆕 계약 v1.55 · 발주자 위임 2026-11-14 — 권고대로 · K511~ · 01 §8 미결 436 · 13 §8 R363 V8 · R376).
//
// 정의: 「조회 기기 목록을 지금 읽지 못했을 때만 `DeviceAccessVm.listNotice`(글자 + 등급)가 온다 — 앞서 읽은 행은 그대로 온다 ·
//        기준 고지(`as_of.label`)는 기준 시각만 말한다 · 다시 읽기 = 다시 듣기(동작 id 0)」.
//   ① 판 · 표본(1.55.0 이상 · 420 이상 · 신설 2) ② 칸(8벌 전부 `list_notice` 키 · 실패 두 판만 값 · 왕복 · 없는 키 = null)
//   ③ 한 번도 못 읽음 ④ 앞서 읽은 목록 ⑤ 글자 규칙 ⑥ 원천 주석 · 판 이력.
// 🔴 이 판 = 계약 + core + 운영 앱 + `ui_settings` 한 PR — 뷰어 · read_model_client · 창구 · 라우트 · 동작 id · DDL 0줄.

import 'dart:convert';
import 'dart:io';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';

import 'c00_support.dart';

Map<String, Object?> _env(String path) =>
    jsonDecode(readFixture(path)) as Map<String, Object?>;

Map<String, Object?> _row(String path) =>
    (_env(path)['rows']! as List<Object?>).single! as Map<String, Object?>;

String _lib(String rel) => File('${libDir.path}/src/$rel').readAsStringSync();

const List<String> _quiet = <String>[
  FixturePaths.m9DeviceAccess,
  FixturePaths.m9DeviceAccessClaimed,
  FixturePaths.m9DeviceAccessLocked,
  FixturePaths.m9DeviceAccessNoViewers,
  FixturePaths.m9DeviceAccessStale,
  FixturePaths.m9DeviceAccessTicket,
];

const List<String> _failed = <String>[
  FixturePaths.m9DeviceAccessListFailed,
  FixturePaths.m9DeviceAccessListHeld,
];

void main() {
  group('C-87 계약 v1.55 (01 §63)', () {
    // 🔵 v1.56(01 §64) — 판 글자 · 수 고정 = 최신 창 시험(C-88 ①)만.
    test('C-87 ① 판 · 표본 — 1.55.0 이상 · 420 이상(신설 2 · 개정 6 · 나머지 버전 줄만) · 봉투 판 = 계약 판', () {
      expect(contractVersion.compareTo('1.55.0'), greaterThanOrEqualTo(0));
      expect(FixturePaths.all.length, greaterThanOrEqualTo(420));
      expect(allFixtureFilesOnDisk(), hasLength(FixturePaths.all.length));
      expect(FixturePaths.all, containsAll(_failed));
      for (final String path in FixturePaths.all) {
        final Map<String, Object?> meta =
            _env(path)['meta']! as Map<String, Object?>;
        expect(meta['contract_version'], contractVersion, reason: path);
      }
    });

    test('C-87 ② 칸 — S06 8벌 전부 `list_notice` 키 · 실패 두 판만 값 · 왕복 = 같은 글자 · 없는 키(앞 판) = null', () {
      for (final String path in <String>[..._quiet, ..._failed]) {
        final Map<String, Object?> raw = _row(path);
        expect(raw, contains('list_notice'), reason: path);
        final DeviceAccessVm vm = DeviceAccessVm.fromJson(raw);
        expect(
          vm.listNotice,
          _quiet.contains(path) ? isNull : isNotNull,
          reason: path,
        );
        final Map<String, Object?> back =
            jsonDecode(jsonEncode(vm.toJson())) as Map<String, Object?>;
        expect(DeviceAccessVm.fromJson(back), vm, reason: path);
        expect(back['list_notice'], raw['list_notice'], reason: path);
      }
      expect(
        DeviceAccessVm.fromJson(
          <String, Object?>{..._row(FixturePaths.m9DeviceAccess)}
            ..remove('list_notice'),
        ).listNotice,
        isNull,
      );
    });

    test('C-87 ③ 한 번도 못 읽음 — `device_access_no_viewers` 에서 0대 줄 null + 칸 WATCH(모르는 것을 «0대»라 하지 않는다)', () {
      final Map<String, Object?> base = _row(
        FixturePaths.m9DeviceAccessNoViewers,
      );
      final Map<String, Object?> now = _row(
        FixturePaths.m9DeviceAccessListFailed,
      );
      expect(base['empty_label'], isNotNull);
      expect(now['empty_label'], isNull);
      expect(<String, Object?>{
        ...now,
        'empty_label': base['empty_label'],
        'list_notice': null,
      }, base);
      final DeviceAccessVm vm = DeviceAccessVm.fromJson(now);
      expect(vm.devices, hasLength(1));
      expect(vm.listNotice!.level, UiLevel.watch);
    });

    test('C-87 ④ 앞서 읽은 목록 — `device_access` 에서 칸만 ACT · 행 · 끊기 버튼 그대로 · 읽은 시각을 말한다', () {
      final Map<String, Object?> base = _row(FixturePaths.m9DeviceAccess);
      final Map<String, Object?> now = _row(
        FixturePaths.m9DeviceAccessListHeld,
      );
      expect(<String, Object?>{...now, 'list_notice': null}, base);
      final DeviceListNotice n = DeviceAccessVm.fromJson(now).listNotice!;
      expect(n.level, UiLevel.act);
      expect(n.text, matches(RegExp(r'\d\d-\d\d \d\d:\d\d 에 읽은 것입니다')));
    });

    test('C-87 ⑤ 글자 — 못 읽었다 + 할 일 · 합쇼체 끝 · 줄표 · 코드 0 · 기준 고지에는 실패 글자 0', () {
      final Set<String> texts = <String>{};
      for (final String path in _failed) {
        final DeviceAccessVm vm = DeviceAccessVm.fromJson(_row(path));
        final String text = vm.listNotice!.text;
        texts.add(text);
        expect(text, contains('읽지 못했습니다.'), reason: path);
        expect(text, contains('확인하세요.'), reason: path);
        expect(text, isNot(matches(RegExp('[A-Z]{2,}_|—'))), reason: path);
        expect(vm.asOf.label, isNot(contains('못했')), reason: path);
      }
      expect(texts, hasLength(2));
    });

    test(
      'C-87 ⑥ 원천 주석 · 판 이력 — 1.55.0 · 01 §63 · 칸 · 표본 둘 · 생성 도구 · 앞 판 그대로',
      () {
        final String ops = _lib('dto/ops.dart');
        expect(ops, contains('01 §63'));
        expect(ops, contains('DeviceListNotice? listNotice'));
        expect(
          _lib('repositories/ops_repository.dart'),
          contains('01 §63 K513'),
        );
        final String ver = _lib('contract_version.dart');
        expect(ver, contains("'1.55.0'"));
        expect(ver, contains('01 §63'));
        expect(ver, contains('m9/device_access_list_failed'));
        expect(ver, contains('m9/device_access_list_held'));
        expect(ver, contains('gen_v155_device_list_notice_fixtures.py'));
        expect(ver, contains("'1.54.0'"));
      },
    );
  });
}
