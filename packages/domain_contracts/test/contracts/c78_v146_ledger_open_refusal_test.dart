// C-78 원장을 열지 못한 까닭의 종류별 글자 — 01 §54
// (🆕 계약 v1.46 · 발주자 위임 2026-11-14 — 권고대로 · 01 §8 미결 275 ⓐ · 294 ⓐ · 13 §8 R299 LR1 · LR13 · R314).
//
// 정의: 「열지 못한 까닭 = 다섯 ∪ `DB_OPEN_FAILED` · 까닭마다 사람이 할 일 하나(넷 가운데) · 백업 복원(X1) = 실계좌 장부 ∧ 손상 하나뿐 ·
//        모르는 코드 = 지원 요청 · 모든 종류에 «앱 데이터를 지우지 마세요» · 글자에 경로 · SQL · 파일 이름 · 금액 · 수치 0」.
//   ① 판 · 표본 ② 거부 사전 ③ 까닭 → 할 일(전수) ④ 모르는 코드 ⑤ 글자 고정 ⑥ 복원은 하나뿐 ⑦ 지우라고 하지 않음 ⑧ 말하지 않을 것
//   ⑨ 사본 0 — 앱 · 화면 · 엔진 코드에 이 글자가 없다.

import 'dart:convert';
import 'dart:io';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';

import 'c00_support.dart';

Map<String, Object?> _env(String path) =>
    jsonDecode(readFixture(path)) as Map<String, Object?>;

const String _open = LedgerBoundaryReasonCodes.dbOpenFailed;

/// 까닭 여섯.
const List<String> _codes = <String>[
  ...<String>[
    LedgerOpenRefusalCodes.newerThanApp,
    LedgerOpenRefusalCodes.migrationMissing,
    LedgerOpenRefusalCodes.migrationFailed,
    LedgerOpenRefusalCodes.bodyMismatch,
    LedgerOpenRefusalCodes.notOurs,
  ],
  _open,
];

/// 할 일 넷.
const List<LedgerOpenGuide> _guides = <LedgerOpenGuide>[
  LedgerOpenRefusalText.appTooOld,
  LedgerOpenRefusalText.checkStorage,
  LedgerOpenRefusalText.askSupport,
  LedgerOpenRefusalText.damagedLedger,
];

/// 사람이 볼 수 있는 글자 전부.
List<String> _texts() => <String>[
  LedgerOpenRefusalText.title,
  LedgerOpenRefusalText.keepData,
  EngineWakeText.stale,
  // 🆕 v1.57(01 §65) — 같은 묶음의 글자라 ⑤ ~ ⑨ 를 함께 받는다(뜻 · 할 일 = C-89).
  EngineWakeText.alarmNotSet,
  EngineWakeText.alarmNotSetMeaning,
  EngineWakeText.alarmNotSetTodo,
  EngineWakeText.alarmUnplanned,
  EngineWakeText.alarmUnplannedTodo,
  ModeMarkerText.unknown,
  for (final LedgerOpenGuide g in _guides) ...<String>[g.headline, g.todo],
];

LedgerOpenGuide _of(String code, LedgerFile file, {required bool damaged}) =>
    LedgerOpenRefusalText.of(code, file: file, damaged: damaged);

void main() {
  group('C-78 원장을 열지 못한 까닭 (01 §54)', () {
    // 🔵 v1.47(01 §55) — 판 글자 · 수 고정 = 최신 창 시험(C-79 ①)만 · 여기는 «1.46.0 이상 · 403 이상 · 봉투 판 = 계약 판».
    test('C-78 ① 판 · 표본 — 1.46.0 이상 · 403 이상(버전 줄만) · 봉투 판 = 계약 판', () {
      expect(contractVersion, isNot(anyOf('1.43.0', '1.45.0')));
      expect(FixturePaths.all.length, greaterThanOrEqualTo(403));
      expect(allFixtureFilesOnDisk().length, FixturePaths.all.length);
      for (final String path in FixturePaths.all) {
        final Map<String, Object?> meta =
            _env(path)['meta']! as Map<String, Object?>;
        expect(meta['contract_version'], contractVersion, reason: path);
      }
    });

    test('C-78 ② 거부 사전 — 다섯 글자 · 도메인 등재 · 다른 사전과 겹침 0(열리지 않음 = 경계 사전 한 벌)', () {
      expect(LedgerOpenRefusalCodes.values, <String>{
        'LEDGER_NEWER_THAN_APP',
        'LEDGER_MIGRATION_MISSING',
        'LEDGER_MIGRATION_FAILED',
        'LEDGER_BODY_MISMATCH',
        'LEDGER_NOT_OURS',
      });
      expect(
        ContractCodes.byDomain['ledger_open_refusal'],
        LedgerOpenRefusalCodes.values,
      );
      ContractCodes.byDomain.forEach((String domain, Set<String> codes) {
        if (domain == 'ledger_open_refusal') return;
        expect(
          codes.intersection(LedgerOpenRefusalCodes.values),
          isEmpty,
          reason: domain,
        );
      });
      expect(_open, 'DB_OPEN_FAILED');
      expect(LedgerBoundaryReasonCodes.values, contains(_open));
    });

    test('C-78 ③ 까닭 → 할 일(R299 LR1 · 파일 둘 × 손상 둘 전수)', () {
      for (final LedgerFile f in LedgerFile.values) {
        for (final bool damaged in <bool>[false, true]) {
          final Map<String, LedgerOpenGuide> want = <String, LedgerOpenGuide>{
            LedgerOpenRefusalCodes.newerThanApp:
                LedgerOpenRefusalText.appTooOld,
            LedgerOpenRefusalCodes.migrationMissing:
                LedgerOpenRefusalText.askSupport,
            LedgerOpenRefusalCodes.migrationFailed:
                LedgerOpenRefusalText.checkStorage,
            LedgerOpenRefusalCodes.bodyMismatch:
                LedgerOpenRefusalText.askSupport,
            LedgerOpenRefusalCodes.notOurs: LedgerOpenRefusalText.askSupport,
            _open: damaged && f == LedgerFile.live
                ? LedgerOpenRefusalText.damagedLedger
                : LedgerOpenRefusalText.checkStorage,
          };
          expect(want.keys.toSet(), _codes.toSet());
          want.forEach((String code, LedgerOpenGuide g) {
            expect(
              identical(_of(code, f, damaged: damaged), g),
              isTrue,
              reason: '$code · $f · 손상 $damaged',
            );
          });
        }
      }
    });

    test('C-78 ④ 🔴 모르는 코드 = 지원 요청(복원도 «다시 켜기»도 아니다)', () {
      for (final String code in <String>[
        '',
        'X',
        'DB_OPEN_FAILED ',
        'db_open_failed',
        LedgerBoundaryReasonCodes.sqliteIntegrity,
        LedgerBoundaryReasonCodes.restoreRollback,
      ]) {
        for (final LedgerFile f in LedgerFile.values) {
          for (final bool damaged in <bool>[false, true]) {
            expect(
              identical(
                _of(code, f, damaged: damaged),
                LedgerOpenRefusalText.askSupport,
              ),
              isTrue,
              reason: '«$code» · $f · $damaged',
            );
          }
        }
      }
    });

    test('C-78 ⑤ 글자 고정 — FGS 머리 넷 · 할 일 넷 · 제목 · 꼬리 · 모드 모름 · 깨어남', () {
      expect(_texts(), <String>[
        '장부를 열지 못했습니다 — 새 주문은 나가지 않습니다',
        '앱을 지우거나 앱 데이터를 지우지 마세요 — 기록이 사라집니다',
        '마지막 상태를 새로 쓰지 못했습니다',
        '다음 알람을 걸지 못했습니다',
        '이대로면 정해진 시각에 작업이 시작되지 않습니다.',
        '운영 폰에서 앱을 열면 다시 겁니다. 그래도 남으면 폰을 다시 켜 주세요.',
        '다음 시각을 정하지 못한 작업',
        '앱을 새 판으로 올려 주세요.',
        '모드 모름',
        '장부를 열지 못해 멈춤 — 앱을 올려 주세요',
        '장부가 이 앱보다 새 판입니다. 앱을 지우지 말고 최신 판을 덮어 설치해 주세요.',
        '장부를 열지 못해 멈춤 — 저장 공간을 확인하고 다시 켜 주세요',
        '저장 공간을 확인하고 앱을 다시 켜 주세요. 다시 켜도 열리지 않으면 지원을 요청해 주세요.',
        '장부를 열지 못해 멈춤 — 지원을 요청해 주세요',
        '지원을 요청해 주세요. 이 화면의 영문 글자를 함께 알려 주세요.',
        '장부를 열지 못해 멈춤 — 백업 복원이 필요할 수 있습니다',
        '앱을 다시 켜도 열리지 않으면 지원을 요청해 주세요. 백업 복원이 필요할 수 있으니 혼자 시작하지 마세요.',
      ]);
      expect(_texts().toSet(), hasLength(_texts().length));
      // 🔴 모드 모름은 다른 표지와 섞이지 않는다(모의 · 안내로 읽히지 않게).
      for (final String m in <String>[
        ModeMarkerText.sim,
        ModeMarkerText.advisory,
      ]) {
        expect(ModeMarkerText.unknown, isNot(contains(m)));
        for (final String t in _texts()) {
          expect(t, isNot(contains(m)), reason: t);
        }
      }
    });

    test('C-78 ⑥ 🔴 «복원»을 말하는 것은 ④ 하나 — 실계좌 ∧ 손상 밖에는 나오지 않고, 그때도 시키지 않는다', () {
      for (final LedgerOpenGuide g in _guides) {
        final bool restore = identical(g, LedgerOpenRefusalText.damagedLedger);
        expect(g.headline.contains('복원'), restore, reason: g.headline);
        expect(g.todo.contains('복원'), restore, reason: g.todo);
        // 🔴 비상 경로(옛 폰을 끊는 길)로 보내지 않는다 — 복원이 아직 열리지 않았다.
        for (final String t in <String>[g.headline, g.todo]) {
          for (final String no in <String>['비상', '기기 이전', '새 폰']) {
            expect(t, isNot(contains(no)), reason: t);
          }
        }
      }
      const LedgerOpenGuide damaged = LedgerOpenRefusalText.damagedLedger;
      expect(damaged.headline, endsWith('필요할 수 있습니다'));
      expect(damaged.todo, startsWith('앱을 다시 켜도 열리지 않으면 지원을 요청'));
      expect(damaged.todo, endsWith('혼자 시작하지 마세요.'));
      for (final String code in _codes) {
        expect(
          identical(_of(code, LedgerFile.sim, damaged: true), damaged),
          isFalse,
          reason: '모의 장부 · $code',
        );
        expect(
          identical(_of(code, LedgerFile.live, damaged: false), damaged),
          isFalse,
          reason: '손상 아님 · $code',
        );
      }
    });

    test(
      'C-78 ⑦ 🔴 지우기 · 다시 설치를 권하지 않는다 — 장부가 정본이다(앱 삭제 · 데이터 지우기 둘 다 말린다)',
      () {
        for (final String t in _texts()) {
          for (final String no in <String>[
            '지우세요',
            '지워',
            '삭제',
            '초기화',
            '다시 설치',
            '재설치',
          ]) {
            expect(t, isNot(contains(no)), reason: t);
          }
          // «지우»가 나오면 말리는 글뿐이다.
          expect(
            t.contains('지우'),
            <String>[
              LedgerOpenRefusalText.keepData,
              LedgerOpenRefusalText.appTooOld.todo,
            ].contains(t),
            reason: t,
          );
        }
        expect(
          LedgerOpenRefusalText.keepData,
          startsWith('앱을 지우거나 앱 데이터를 지우지 마세요'),
        );
        expect(LedgerOpenRefusalText.appTooOld.todo, contains('앱을 지우지 말고'));
      },
    );

    test('C-78 ⑧ 🔴 말하지 않을 것 — 경로 · SQL · 파일 이름 · 금액 · 수치 · 영문 0 · 한 줄', () {
      for (final String t in _texts()) {
        expect(t, isNot(matches(RegExp(r'[0-9A-Za-z/\\₩$%]'))), reason: t);
        expect(t, isNot(contains('원장')), reason: '사람 글자는 «장부» 하나');
        expect(t.trim(), t);
        expect(t, isNot(contains('\n')));
        expect(t, isNotEmpty);
      }
    });

    test('C-78 ⑨ 사본 0 — 앱 · 화면 · 엔진 코드에 이 글자가 없다(계약 한 벌)', () {
      final List<String> hits = <String>[];
      for (final String base in <String>['packages', 'apps']) {
        for (final FileSystemEntity pkg in Directory(
          '${repoRoot.path}/$base',
        ).listSync()) {
          if (pkg is! Directory) continue;
          final String name = pkg.uri.pathSegments
              .where((String s) => s.isNotEmpty)
              .last;
          final Directory lib = Directory('${pkg.path}/lib');
          if (name == 'domain_contracts' || !lib.existsSync()) continue;
          for (final File f
              in lib
                  .listSync(recursive: true)
                  .whereType<File>()
                  .where((File f) => f.path.endsWith('.dart'))) {
            // 주석의 인용은 사본이 아니다.
            final String src = f
                .readAsLinesSync()
                .where((String l) => !l.trimLeft().startsWith('//'))
                .join('\n');
            for (final String t in _texts()) {
              if (src.contains(t)) hits.add('$name: $t');
            }
          }
        }
      }
      expect(hits, isEmpty);
    });
  });
}
