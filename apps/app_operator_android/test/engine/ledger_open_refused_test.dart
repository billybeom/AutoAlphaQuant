// 🆕 미결 275(설계 13 §8 R299) — 원장을 열지 못한 것을 가르는 자리 — 실 SQLite · 실 열기(`openLocalLedger`) · 실 엔진.
//
// 🔴 잡는 것: 어떤 까닭이든 [LedgerOpenRefused](파일 축) · 그대로 던진다(열림 0 · 쓰기 0) · 기억하지 않는다(다음 깨어남에 다시) ·
//    알림이 앞선다(FGS) · 알리기의 실패가 판정을 바꾸지 않는다 · 온보딩 미완 = 앞 거부를 걷는다.
// 🆕 미결 295(설계 13 §8 R315) — 있어야 할 원장이 없는 것도 같은 거부(빈 파일 · 곁 파일만 · 볼 수 없음 · 모의 CLOSE 인데 실전 원장 없음 ·
//    열린 원장의 파일이 사라짐 · 거꾸로 모의를 잃음) · 새로 만들지 않는다.

import 'dart:io';
import 'dart:typed_data';

import 'package:app_operator_android/engine/engine_boot.dart';
import 'package:app_operator_android/engine/fgs_status_source.dart';
import 'package:app_operator_android/engine/job_runners.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/engine/operator_engine.dart';
import 'package:core_engine/core_engine.dart'
    show LedgerOpenKind, kBoundaryX1Headline, kSaf405;
import 'package:data_sync/data_sync.dart'
    show LedgerOpenRefusal, SqliteModeStore, openLocalLedger;
import 'package:domain_contracts/domain_contracts.dart'
    show
        AppRoutes,
        LedgerFile,
        LedgerOpenGuide,
        LedgerOpenRefusalText,
        OperatingMode,
        RunMode,
        UiLevel;
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:trading_runtime/trading_runtime.dart'
    show FgsChannel, FgsNotice, FgsStatus;

import 'support.dart';

/// 원장 파일을 못 열게 만드는 길(실 파일) — 이름 → (고치는 일 · 종류).
final Map<String, (void Function(File f), LedgerOpenKind)> _breaks =
    <String, (void Function(File), LedgerOpenKind)>{
      '다른 계열(application_id)': (
        (File f) => _sql(f, 'PRAGMA application_id = 1'),
        LedgerOpenKind.notOurs,
      ),
      '식별 없음': (
        (File f) => _sql(f, 'PRAGMA application_id = 0'),
        LedgerOpenKind.notOurs,
      ),
      '더 새 판(앱 되돌림)': (
        (File f) => _sql(
          f,
          'INSERT INTO schema_version (version, applied_at, description) '
          "VALUES (99, '2026-12-01T00:00:00.000Z', 'x')",
        ),
        LedgerOpenKind.newerThanApp,
      ),
      '판 행 없음': (
        (File f) => _sql(f, 'DELETE FROM schema_version'),
        LedgerOpenKind.notOurs,
      ),
      '낮은 판 · 걸음 없음': (
        (File f) => _sql(f, 'UPDATE schema_version SET version = 0'),
        LedgerOpenKind.migrationMissing,
      ),
      // 🆕 R289(#378) — 판 번호는 같은데 표 본문이 다른 파일.
      '표 본문 다름 · 남는 표': (
        (File f) => _sql(f, 'CREATE TABLE extra_r299 (a TEXT)'),
        LedgerOpenKind.bodyMismatch,
      ),
      '표 본문 다름 · 없는 표': (
        (File f) => _sql(f, 'DROP TABLE self_report_balance'),
        LedgerOpenKind.bodyMismatch,
      ),
      'SQLite 파일이 아님': (
        (File f) =>
            f.writeAsBytesSync(List<int>.filled(8192, 0x5a), flush: true),
        LedgerOpenKind.openFailed,
      ),
      // 🆕 미결 295(R315) — 있던 원장이 사라진 자리(새 원장으로 채우지 않는다).
      '잘림(0바이트)': (
        (File f) => f.writeAsBytesSync(const <int>[], flush: true),
        LedgerOpenKind.openFailed,
      ),
      '표도 식별도 없음(머리만)': (
        (File f) {
          f.deleteSync();
          sqlite3.open(f.path)
            ..execute('PRAGMA journal_mode = WAL')
            ..close();
        },
        LedgerOpenKind.notOurs,
      ),
    };

void _sql(File f, String sql) {
  final Database db = sqlite3.open(f.path);
  try {
    db.execute(sql);
  } finally {
    db.close();
  }
}

File _file(Directory d, LedgerFile f) => File('${d.path}/${f.fileName}');

/// 이름이 [blocked] 인 파일만 크기를 못 읽게 한다(권한 · 입출력 — `existsSync` 는 그때도 false 다).
base class _Unreadable extends IOOverrides {
  _Unreadable(this.blocked);

  final String blocked;

  @override
  File createFile(String path) {
    final File real = super.createFile(path);
    return path.endsWith(blocked) ? _BlockedFile(real) : real;
  }
}

class _BlockedFile extends Fake implements File {
  _BlockedFile(this.real);

  final File real;

  @override
  bool existsSync() => false;

  @override
  int lengthSync() =>
      throw FileSystemException('막힘', real.path, const OSError('EACCES', 13));
}

void main() {
  tearDownAll(deleteTempDirs);

  late FakeClock clock;
  late Directory dir;

  setUp(() {
    clock = FakeClock(kst(2026, 12, 1, 8, 30));
    dir = tempLedgerDir();
  });

  /// 멀쩡한 두 파일(sim = 모의 운영 · live = 실전 모드 행).
  void seed({bool sim = true, bool live = false}) {
    final LedgerFiles f = openFiles(dir, clock);
    if (sim) {
      final DateTime now = clock.now;
      clock.now = now.subtract(const Duration(days: 10));
      writeSimMode(f.sim, clock, committed: OperatingMode.autoTrade);
      clock.now = now;
    }
    f.close();
    if (live) writeLiveMode(dir, clock).close();
  }

  LedgerOpenRefused refusedBy(Object? Function() open) {
    try {
      open();
    } on LedgerOpenRefused catch (e) {
      return e;
    }
    throw TestFailure('열렸다');
  }

  group('LedgerFiles', () {
    _breaks.forEach((String name, (void Function(File), LedgerOpenKind) c) {
      final (void Function(File) spoil, LedgerOpenKind kind) = c;
      test('🔴 sim · $name = LedgerOpenRefused(sim) · 파일은 한 바이트도 바뀌지 않는다', () {
        seed();
        final File f = _file(dir, LedgerFile.sim);
        spoil(f);
        final Uint8List before = f.readAsBytesSync();
        final LedgerOpenRefused r = refusedBy(() => openFiles(dir, clock));
        expect(r.file, LedgerFile.sim);
        // 🔵 빈 파일은 열기 앞의 사실(R315)이라 종류가 없다 → «열리지 않았다».
        expect(
          r.cause,
          name == '잘림(0바이트)' ? isA<StateError>() : isA<LedgerOpenRefusal>(),
        );
        // 🔴 종류 → 코드 · 글자(모의 장부는 손상이어도 복원이 아니다).
        expect(r.kind, kind);
        expect(r.code, kind.wire);
        expect(
          identical(
            r.guide,
            LedgerOpenRefusalText.of(
              kind.wire,
              file: LedgerFile.sim,
              damaged: false,
            ),
          ),
          isTrue,
        );
        expect(f.readAsBytesSync(), before);
        // 🔴 live 파일을 만들지 않는다.
        expect(_file(dir, LedgerFile.live).existsSync(), isFalse);
      });

      test('🔴 live · $name = LedgerOpenRefused(live) · sim 은 열린 채', () {
        seed(live: true);
        spoil(_file(dir, LedgerFile.live));
        final LedgerFiles f = openFiles(dir, clock);
        addTearDown(f.close);
        final LedgerOpenRefused r = refusedBy(f.liveIfExists);
        expect(r.file, LedgerFile.live);
        expect(r.kind, kind);
        expect(
          identical(
            r.guide,
            LedgerOpenRefusalText.of(
              kind.wire,
              file: LedgerFile.live,
              damaged: name == 'SQLite 파일이 아님',
            ),
          ),
          isTrue,
        );
        // 🔴 여는 다른 길(simToAuto)도 같은 거부다.
        expect(refusedBy(f.openLive).file, LedgerFile.live);
        expect(f.sim.select('SELECT 1 AS x').single['x'], 1);
      });
    });

    test('🔴 원장 폴더를 못 만듦(입출력)도 같은 거부 — 원장이 열리지 않았다', () {
      final File blocked = File('${dir.path}/engine')..writeAsStringSync('x');
      final LedgerOpenRefused r = refusedBy(
        () => LedgerFiles.open(blocked.path, clock: clock),
      );
      expect(r.file, LedgerFile.sim);
      expect(r.cause, isA<FileSystemException>());
      // 🔴 종류가 없는 던짐 = «열리지 않았다» · 손상이라 하지 않는다.
      expect(r.kind, LedgerOpenKind.openFailed);
      expect(identical(r.guide, LedgerOpenRefusalText.checkStorage), isTrue);
    });

    test('🔴 종류가 없는 던짐은 live 여도 «복원»으로 보내지 않는다', () {
      final LedgerOpenRefused r = LedgerOpenRefused(
        LedgerFile.live,
        SqliteException(extendedResultCode: 11, message: 'x'),
      );
      expect(r.kind, LedgerOpenKind.openFailed);
      expect(identical(r.guide, LedgerOpenRefusalText.checkStorage), isTrue);
    });

    test('🔴 글자에 경로 · SQL · 까닭이 없다(파일 축만) · cause 는 그대로 쥔다', () {
      seed();
      _sql(_file(dir, LedgerFile.sim), 'PRAGMA application_id = 1');
      final LedgerOpenRefused r = refusedBy(() => openFiles(dir, clock));
      expect(r.toString(), 'LedgerOpenRefused(sim)');
      expect((r.cause as LedgerOpenRefusal).message, contains('다른 계열'));
      const LedgerOpenRefused live = LedgerOpenRefused(
        LedgerFile.live,
        'C:/비밀/ledger.sqlite',
      );
      expect(live.toString(), 'LedgerOpenRefused(live)');
    });

    test('🔴 못 연 live 는 기억하지 않는다 — 고쳐지면 다음에 열린다 · 연 뒤로는 같은 연결', () {
      seed(live: true);
      final File f = _file(dir, LedgerFile.live);
      _sql(f, 'PRAGMA application_id = 1');
      final LedgerFiles files = openFiles(dir, clock);
      addTearDown(files.close);
      refusedBy(files.liveIfExists);
      _sql(f, 'PRAGMA application_id = ${LedgerFile.live.applicationId}');
      final Database? live = files.liveIfExists();
      expect(live, isNotNull);
      expect(identical(files.openLive(), live), isTrue);
      expect(identical(files.liveIfExists(), live), isTrue);
    });

    test('던진 자리(쌓인 자리)를 잃지 않는다', () {
      StackTrace? at;
      try {
        LedgerFiles.open(
          dir.path,
          clock: clock,
          opener: (_, _) => _throwHere(),
        );
      } on LedgerOpenRefused catch (_, s) {
        at = s;
      }
      expect('$at', contains('_throwHere'));
    });
  });

  group('미결 295 — 있어야 할 원장이 없으면 거부다', () {
    /// 실전으로 넘어간 폰(모의 = CLOSE · 실전 모드 행).
    Future<LedgerFiles> moved() async {
      seed(live: true);
      final LedgerFiles f = openFiles(dir, clock);
      addTearDown(f.close);
      await bootEngine(f, clock: clock);
      expect(
        SqliteModeStore(f.sim, LedgerFile.sim, clock: clock).closed(),
        isTrue,
      );
      return f;
    }

    /// 모의 = CLOSE 인데 실전 파일이 없는 폰.
    Future<LedgerFiles> lost() async {
      (await moved()).close();
      _file(dir, LedgerFile.live).deleteSync();
      final LedgerFiles f = openFiles(dir, clock);
      addTearDown(f.close);
      return f;
    }

    test(
      '🔴 모의 CLOSE ∧ 실전 파일 없음 = LedgerOpenRefused(live) · 만들지 않는다',
      () async {
        final LedgerFiles f = await lost();
        final LedgerOpenRefused r = refusedBy(f.liveForBoot);
        expect(r.file, LedgerFile.live);
        expect(r.cause, isA<StateError>());
        await expectLater(
          bootEngine(f, clock: clock),
          throwsA(
            isA<LedgerOpenRefused>().having(
              (LedgerOpenRefused e) => e.file,
              'file',
              LedgerFile.live,
            ),
          ),
        );
        expect(_file(dir, LedgerFile.live).existsSync(), isFalse);
        expect(f.sim.select('SELECT total_changes() AS n').single['n'], 0);
      },
    );

    test('🔴 모의 CLOSE ∧ 실전 파일은 있는데 모드 행 0(새로 만들어진 빈 원장) = 같은 거부', () async {
      (await moved()).close();
      _file(dir, LedgerFile.live).deleteSync();
      openLocalLedger(dir.path, RunMode.live, clock: clock.nowUtc).close();
      final LedgerFiles f = openFiles(dir, clock);
      addTearDown(f.close);
      expect(refusedBy(f.liveForBoot).file, LedgerFile.live);
      await expectLater(
        bootEngine(f, clock: clock),
        throwsA(isA<LedgerOpenRefused>()),
      );
    });

    test('🔴 닫힌 모의 옆에서는 실전 원장을 새로 만들지 않는다(openLive) — 있으면 연다', () async {
      final LedgerFiles f = await lost();
      expect(refusedBy(f.openLive).file, LedgerFile.live);
      expect(_file(dir, LedgerFile.live).existsSync(), isFalse);
      writeLiveMode(dir, clock).close();
      expect(f.openLive(), isNotNull);
      expect(identical(f.openLive(), f.liveForBoot()), isTrue);
    });

    test('넘어간 폰 · 두 원장이 다 있으면 그대로 연다', () async {
      final LedgerFiles f = await moved();
      final Database? live = f.liveForBoot();
      expect(live, isNotNull);
      expect(identical(live, f.liveIfExists()), isTrue);
    });

    test('아직 넘어가지 않은 폰(모의 안 닫힘) — 실전 없음 = null · 빈 실전(전환 세션) = 그대로', () {
      seed();
      final LedgerFiles f = openFiles(dir, clock);
      addTearDown(f.close);
      expect(f.liveForBoot(), isNull);
      final Database live = f.openLive();
      expect(identical(f.liveForBoot(), live), isTrue);
    });

    test('한 번도 시작하지 않은 폰 = null(온보딩)', () {
      final LedgerFiles f = openFiles(dir, clock);
      addTearDown(f.close);
      expect(f.liveForBoot(), isNull);
      expect(neverStarted(f, clock: clock), isTrue);
    });

    test('🔴 X1 비상 시작의 «실전 원장 없음»은 막지 않는다(liveIfExists = null 그대로)', () async {
      final LedgerFiles f = await lost();
      expect(f.liveIfExists(), isNull);
    });

    for (final String s in <String>['-wal', '-shm', '-journal']) {
      test('🔴 본체 없이 ledger.sqlite$s 만 남음 = 거부(모의가 닫히기 전이어도) · 만들지 않는다', () {
        seed();
        final File left = File('${_file(dir, LedgerFile.live).path}$s')
          ..writeAsBytesSync(const <int>[1, 2, 3]);
        final LedgerFiles f = openFiles(dir, clock);
        addTearDown(f.close);
        for (final Object? Function() open in <Object? Function()>[
          f.liveIfExists,
          f.liveForBoot,
          f.openLive,
        ]) {
          expect(refusedBy(open).file, LedgerFile.live);
        }
        expect(_file(dir, LedgerFile.live).existsSync(), isFalse);
        expect(left.readAsBytesSync(), <int>[1, 2, 3]);
      });

      test('🔴 본체 없이 ledger_sim.sqlite$s 만 남음 = 거부 · 만들지 않는다(첫 실행이 아니다)', () {
        File('${_file(dir, LedgerFile.sim).path}$s').createSync();
        expect(refusedBy(() => openFiles(dir, clock)).file, LedgerFile.sim);
        expect(_file(dir, LedgerFile.sim).existsSync(), isFalse);
      });
    }

    test('🔴 실전 파일을 볼 수 없음(권한 · 입출력) = 거부 — «없다»로 읽지 않는다', () {
      seed(live: true);
      final LedgerFiles f = openFiles(dir, clock);
      addTearDown(f.close);
      for (final Object? Function() open in <Object? Function()>[
        f.liveIfExists,
        f.liveForBoot,
        f.openLive,
      ]) {
        final LedgerOpenRefused r = IOOverrides.runWithIOOverrides(
          () => refusedBy(open),
          _Unreadable(LedgerFile.live.fileName),
        );
        expect(r.file, LedgerFile.live);
        expect(r.cause, isA<FileSystemException>());
      }
    });

    test('🔴 열린 모의 원장의 파일이 사라짐 = 거부(sim) — 그 연결에 쓰는 것은 사라진다', () {
      final Directory other = tempLedgerDir();
      final LedgerFiles f = LedgerFiles.open(
        dir.path,
        clock: clock,
        opener: (String _, RunMode m) =>
            openLocalLedger(other.path, m, clock: clock.nowUtc),
      );
      addTearDown(f.close);
      expect(refusedBy(f.liveForBoot).file, LedgerFile.sim);
    });

    test('🔴 열린 모의 원장의 파일이 사라짐 — 같은 이름이 돌아와도 이 프로세스에서는 다시 쓰지 않는다 · 사라진 것은 모의뿐(실전 화면은 그대로)', () {
      writeLiveMode(dir, clock).close();
      final File place = _file(dir, LedgerFile.sim)..writeAsStringSync('x');
      final Directory other = tempLedgerDir();
      final LedgerFiles f = LedgerFiles.open(
        dir.path,
        clock: clock,
        opener: (String d, RunMode m) => openLocalLedger(
          m == RunMode.live ? d : other.path,
          m,
          clock: clock.nowUtc,
        ),
      );
      addTearDown(f.close);
      final Database live = f.liveForBoot()!;
      expect(f.lost(f.sim), isFalse);
      place.deleteSync();
      expect(refusedBy(f.liveForBoot).file, LedgerFile.sim);
      expect(f.lost(f.sim), isTrue);
      expect(f.lost(live), isFalse);
      expect(f.lost(null), isFalse);
      place.writeAsStringSync('돌아온 다른 파일');
      expect(refusedBy(f.liveForBoot).file, LedgerFile.sim);
      expect(f.sim.select('SELECT 1 AS x').single['x'], 1);
    });

    /// 자리(`ledger.sqlite`)와 실제 연결이 따로인 실전 원장 — Windows 에서도 «열린 채 사라짐»을 흉내 낸다.
    (LedgerFiles, File) ghost() {
      seed();
      final File place = _file(dir, LedgerFile.live)..writeAsStringSync('x');
      final Directory other = tempLedgerDir();
      final LedgerFiles f = LedgerFiles.open(
        dir.path,
        clock: clock,
        opener: (String d, RunMode m) => openLocalLedger(
          m == RunMode.live ? other.path : d,
          m,
          clock: clock.nowUtc,
        ),
      );
      addTearDown(f.close);
      return (f, place);
    }

    test(
      '🔴 열린 실전 원장의 파일이 사라짐 = 거부(live) — 같은 이름이 돌아와도 이 프로세스에서는 다시 쓰지 않는다',
      () {
        final (LedgerFiles f, File place) = ghost();
        final Database live = f.liveForBoot()!;
        expect(f.lost(live), isFalse);
        place.deleteSync();
        expect(identical(f.liveIfExists(), live), isTrue, reason: '아직 보지 않았다');
        expect(refusedBy(f.liveForBoot).file, LedgerFile.live);
        expect(f.lost(live), isTrue);
        expect(f.lost(f.sim), isFalse);
        expect(f.lost(null), isFalse);
        place.writeAsStringSync('돌아온 다른 파일');
        for (final Object? Function() open in <Object? Function()>[
          f.liveForBoot,
          f.liveIfExists,
          f.openLive,
        ]) {
          expect(refusedBy(open).file, LedgerFile.live);
        }
        // 🔴 쥔 연결을 닫지 않는다(닫으면 SQLite 가 이름으로 -wal 을 지운다).
        expect(live.select('SELECT 1 AS x').single['x'], 1);
      },
    );

    test('🔴 열린 실전 원장이 0바이트로 잘림 = 거부(live) · 기억한다', () {
      final (LedgerFiles f, File place) = ghost();
      final Database live = f.liveForBoot()!;
      place.writeAsBytesSync(const <int>[], flush: true);
      expect(refusedBy(f.liveForBoot).file, LedgerFile.live);
      expect(f.lost(live), isTrue);
    });

    test('🔴 열린 실전 원장을 볼 수 없음(입출력) = 이번만 거부 — 사라졌다고 기억하지 않는다', () {
      final (LedgerFiles f, File _) = ghost();
      final Database live = f.liveForBoot()!;
      IOOverrides.runWithIOOverrides(() {
        final LedgerOpenRefused r = refusedBy(f.liveForBoot);
        expect(r.file, LedgerFile.live);
        expect(r.cause, isA<FileSystemException>());
      }, _Unreadable(LedgerFile.live.fileName));
      expect(f.lost(live), isFalse);
      expect(identical(f.liveForBoot(), live), isTrue);
    });

    test('🔴 모의를 잃음(실전 파일은 있다) = 거부(sim) · 새로 만들지 않는다 — 커밋 전 · 커밋 뒤', () async {
      (await moved()).close();
      final File sim = _file(dir, LedgerFile.sim);
      sim.deleteSync();
      final LedgerOpenRefused r = refusedBy(() => openFiles(dir, clock));
      expect(r.file, LedgerFile.sim);
      expect(r.cause, isA<StateError>());
      expect(sim.existsSync(), isFalse);
      // 커밋 전(전환 세션이 만든 빈 실전)도 같다.
      _file(dir, LedgerFile.live).deleteSync();
      final LedgerFiles f = openFiles(dir, clock);
      writeSimMode(f.sim, clock, committed: OperatingMode.autoTrade);
      f
        ..openLive()
        ..close();
      sim.deleteSync();
      expect(refusedBy(() => openFiles(dir, clock)).file, LedgerFile.sim);
      expect(sim.existsSync(), isFalse);
    });

    test('🔴 모의도 없고 실전 자리가 잘렸으면 거부(live) · 둘 다 만들지 않는다', () {
      _file(dir, LedgerFile.live).createSync();
      final LedgerOpenRefused r = refusedBy(() => openFiles(dir, clock));
      expect(r.file, LedgerFile.live);
      expect(r.cause, isNot(isA<LedgerOpenRefused>()));
      expect(_file(dir, LedgerFile.sim).existsSync(), isFalse);
      expect(_file(dir, LedgerFile.live).lengthSync(), 0);
    });

    test('🔴 실전 파일은 있는데 두 원장 다 모드 행이 없음 = 거부(sim) — 실전 파일은 모의 운영 중에만 생긴다', () {
      final LedgerFiles f = openFiles(dir, clock);
      addTearDown(f.close);
      expect(f.openLive(), isNotNull);
      expect(refusedBy(f.liveForBoot).file, LedgerFile.sim);
      writeSimMode(f.sim, clock, committed: OperatingMode.autoTrade);
      expect(f.liveForBoot(), isNotNull);
    });

    test('🔴 모의 모드 행을 읽지 못함 = 거부(sim) — 실전 파일이 있는 커밋 전 폰', () {
      seed();
      final LedgerFiles f = openFiles(dir, clock);
      addTearDown(f.close);
      f.openLive();
      f.sim
        ..execute('PRAGMA foreign_keys = OFF')
        ..execute('DROP TABLE mode_transition');
      expect(refusedBy(f.liveForBoot).file, LedgerFile.sim);
    });

    test(
      '🔴 반쯤 끝난 커밋 — 실전이 본 파일까지 내려가지 않았으면 모의를 닫지 않는다 → 다음 깨어남이 닫는다',
      () async {
        seed();
        final LedgerFiles f = openFiles(dir, clock);
        addTearDown(f.close);
        bool closed() =>
            SqliteModeStore(f.sim, LedgerFile.sim, clock: clock).closed();
        final Database live = f.openLive()..execute('PRAGMA busy_timeout = 1');
        final Database reader = sqlite3.open(_file(dir, LedgerFile.live).path);
        addTearDown(reader.close);
        reader
          ..execute('BEGIN')
          ..select('SELECT count(*) FROM mode_transition');
        writeLiveMode(dir, clock).close();
        live.select('SELECT count(*) FROM mode_transition');
        final EngineBoot held = await bootEngine(f, clock: clock);
        expect((held as EngineRejected).repaired, isFalse);
        expect(closed(), isFalse);
        reader.execute('COMMIT');
        final EngineBoot done = await bootEngine(f, clock: clock);
        expect((done as EngineRejected).repaired, isTrue);
        expect(closed(), isTrue);
      },
    );

    test('🔴 열린 채 실제로 지워진 파일 = 거부(실전 · 모의) — 지워진 파일에 쓰며 돌지 않는다', () {
      seed(live: true);
      final LedgerFiles f = openFiles(dir, clock);
      addTearDown(f.close);
      expect(f.liveForBoot(), isNotNull);
      _file(dir, LedgerFile.live).deleteSync();
      expect(refusedBy(f.liveForBoot).file, LedgerFile.live);
      _file(dir, LedgerFile.sim).deleteSync();
      expect(refusedBy(f.liveForBoot).file, LedgerFile.sim);
    }, skip: Platform.isWindows ? '열린 SQLite 파일을 지울 수 없는 파일 시스템' : false);

    test('🔴 모의 CLOSE 를 읽지 못함 = 거부(sim) — «닫히지 않았다»로 읽지 않는다', () {
      seed();
      final LedgerFiles f = openFiles(dir, clock);
      addTearDown(f.close);
      f.sim
        ..execute('PRAGMA foreign_keys = OFF')
        ..execute('DROP TABLE mode_transition');
      expect(refusedBy(f.liveForBoot).file, LedgerFile.sim);
      expect(refusedBy(f.openLive).file, LedgerFile.sim);
      expect(_file(dir, LedgerFile.live).existsSync(), isFalse);
    });

    test('🔴 실전 모드 행을 읽지 못함 = 거부(live)', () async {
      final LedgerFiles f = await moved();
      f.liveForBoot()!
        ..execute('PRAGMA foreign_keys = OFF')
        ..execute('DROP TABLE mode_transition');
      expect(refusedBy(f.liveForBoot).file, LedgerFile.live);
    });
  });

  group('엔진 깨어남', () {
    late RecordingHeartbeat hb;
    late List<LedgerOpenRefused> refused;
    late List<FgsStatus> shown;
    late int cleared;
    late int opened;
    late List<LedgerFiles> toClose;
    Error? sinkThrows;
    void Function()? onOpened;

    setUp(() {
      hb = RecordingHeartbeat();
      refused = <LedgerOpenRefused>[];
      shown = <FgsStatus>[];
      cleared = 0;
      opened = 0;
      toClose = <LedgerFiles>[];
      sinkThrows = null;
      onOpened = null;
    });
    tearDown(() {
      for (final LedgerFiles f in toClose) {
        f.close();
      }
    });

    OperatorEngine engine({SeedAssets? seed}) => OperatorEngine(
      openFiles: () {
        final LedgerFiles f = openFiles(dir, clock);
        toClose.add(f);
        return f;
      },
      calendars: calendars(),
      heartbeat: hb,
      clock: clock,
      runners: composeJobRunners,
      seed: seed,
      fgs: (FgsStatus s) async => shown.add(s),
      ledgerRefused: (LedgerOpenRefused r) async {
        refused.add(r);
        final Error? t = sinkThrows;
        if (t != null) throw t;
      },
      ledgerOpened: () {
        opened++;
        onOpened?.call();
      },
      fgsClear: () async {
        cleared++;
        final Error? t = sinkThrows;
        if (t != null) throw t;
      },
    );

    Future<void> refusedWake(OperatorEngine e) =>
        expectLater(e.wake(), throwsA(isA<LedgerOpenRefused>()));

    test(
      '🔴 sim 을 못 열면 알린 뒤 그대로 던진다 · FGS 상태 · 걷기 · 핑 0 → 고쳐지면 다음에 연다',
      () async {
        seed();
        final File f = _file(dir, LedgerFile.sim);
        _sql(f, 'PRAGMA application_id = 1');
        final OperatorEngine e = engine();
        await refusedWake(e);
        await refusedWake(e);
        expect(refused.map((LedgerOpenRefused r) => r.file), <LedgerFile>[
          LedgerFile.sim,
          LedgerFile.sim,
        ]);
        expect(shown, isEmpty);
        expect(cleared, 0);
        expect(hb.pings, isEmpty);
        expect(e.files, isNull);
        _sql(f, 'PRAGMA application_id = ${LedgerFile.sim.applicationId}');
        final EngineWakeReport r = await e.wake();
        expect(r.boot, isA<EngineReady>());
        expect(refused, hasLength(2));
        expect(shown, hasLength(1));
        expect(opened, 1, reason: '열린 깨어남에만 «열렸다»');
      },
    );

    test('🔴 live 를 못 열면 알린 뒤 던진다 — 모의로 돌지 않는다(잡 · 핑 · 시드 0)', () async {
      seed(live: true);
      _sql(_file(dir, LedgerFile.live), 'PRAGMA application_id = 1');
      int seeded = 0;
      final OperatorEngine e = engine(
        seed: () async {
          seeded++;
          return <String, List<int>>{};
        },
      );
      await refusedWake(e);
      expect(refused.single.file, LedgerFile.live);
      expect(hb.pings, isEmpty);
      expect(shown, isEmpty);
      expect(seeded, 0);
      expect(opened, 0, reason: 'sim 만 열린 것은 «열렸다»가 아니다');
      expect(
        e.files!.sim.select('SELECT COUNT(*) AS n FROM job_run').single['n'],
        0,
      );
    });

    test('🔴 알리기가 실패해도 거부는 거부다(까닭이 바뀌지 않는다)', () async {
      seed();
      _sql(_file(dir, LedgerFile.sim), 'PRAGMA application_id = 1');
      sinkThrows = StateError('채널');
      await refusedWake(engine());
      expect(refused, hasLength(1));
    });

    test('🔴 다른 실패(시드 자산)는 «열지 못했다»가 아니다', () async {
      seed();
      await expectLater(
        engine(seed: () async => throw StateError('자산 없음')).wake(),
        throwsStateError,
      );
      expect(refused, isEmpty);
      expect(opened, 1, reason: '원장은 열렸다 — 화면이 «열지 못했다»로 남지 않게');
    });

    test('🔴 깨어남의 어느 자리에서 거부돼도 알린다(첫 열기 뒤 생긴 live = 기동 판정이 연다)', () async {
      seed();
      onOpened = () {
        writeLiveMode(dir, clock).close();
        _sql(_file(dir, LedgerFile.live), 'PRAGMA application_id = 1');
      };
      await refusedWake(engine());
      expect(refused.single.file, LedgerFile.live);
      expect(shown, isEmpty);
      expect(hb.pings, isEmpty);
    });

    test('🔴 실전으로 넘어간 폰(모의 = CLOSE)의 실전 파일이 사라지면 거부 — 온보딩 미완이 아니다(잡 · 핑 · 시드 · 쓰기 0)', () async {
      seed(live: true);
      // 2단 커밋의 남은 반(모의 CLOSE)은 기동 판정이 쓴다.
      final LedgerFiles f = openFiles(dir, clock);
      await bootEngine(f, clock: clock);
      f.close();
      _file(dir, LedgerFile.live).deleteSync();
      int seeded = 0;
      final OperatorEngine e = engine(
        seed: () async {
          seeded++;
          return <String, List<int>>{};
        },
      );
      await refusedWake(e);
      await refusedWake(e);
      expect(refused.map((LedgerOpenRefused r) => r.file), <LedgerFile>[
        LedgerFile.live,
        LedgerFile.live,
      ]);
      expect(opened, 0, reason: '«열렸다»가 앞서면 화면이 깜빡인다');
      expect(cleared, 0);
      expect(shown, isEmpty);
      expect(hb.pings, isEmpty);
      expect(seeded, 0);
      expect(
        e.files!.sim.select('SELECT total_changes() AS n').single['n'],
        0,
        reason: '거부는 원장에 쓰지 않는다',
      );
      expect(_file(dir, LedgerFile.live).existsSync(), isFalse);
    });

    test('🔴 사라진 실전 파일이 돌아오면(복원) 다음 깨어남이 연다 — 거부를 기억하지 않는다', () async {
      seed(live: true);
      final LedgerFiles f = openFiles(dir, clock);
      await bootEngine(f, clock: clock);
      f.close();
      final File live = _file(dir, LedgerFile.live);
      final Uint8List bytes = live.readAsBytesSync();
      live.deleteSync();
      final OperatorEngine e = engine();
      await refusedWake(e);
      live.writeAsBytesSync(bytes, flush: true);
      expect((await e.wake()).boot, isA<EngineRejected>());
      expect(refused, hasLength(1));
      expect(opened, 1);
      expect(shown.single.headline, kSaf405);
    });

    test('🔴 실전 파일은 있는데 두 원장 다 모드 행이 없다(모의를 잃은 폰) = 거부 · 걷지 않는다', () async {
      final LedgerFiles f = openFiles(dir, clock);
      f.openLive();
      f.close();
      await refusedWake(engine());
      expect(refused.single.file, LedgerFile.sim);
      expect(cleared, 0);
      expect(opened, 0);
    });

    test('🔴 모의 모드 행이 있는데 운영 방식이 없는 원장도 걷지 않는다', () async {
      final LedgerFiles f = openFiles(dir, clock);
      writeSimMode(f.sim, clock);
      f.close();
      final OperatorEngine e = engine();
      expect((await e.wake()).boot, isA<EngineOnboardingIncomplete>());
      expect(cleared, 0);
    });

    test('🔴 온보딩 미완(한 번도 시작 안 함) = 앞 거부를 걷는다 · 걷기가 실패해도 깨어남은 성공', () async {
      seed(sim: false);
      final OperatorEngine e = engine();
      expect((await e.wake()).boot, isA<EngineOnboardingIncomplete>());
      expect(cleared, 1);
      sinkThrows = StateError('채널');
      expect((await e.wake()).boot, isA<EngineOnboardingIncomplete>());
      expect(cleared, 2);
      expect(shown, isEmpty);
    });

    test('준비 · 기동 거부 = 걷지 않는다(상태를 띄운다)', () async {
      seed();
      final OperatorEngine e = engine();
      expect((await e.wake()).boot, isA<EngineReady>());
      writeLiveMode(dir, clock).close();
      expect((await e.wake()).boot, isA<EngineRejected>());
      expect(shown.last.headline, kSaf405);
      expect(cleared, 0);
      expect(refused, isEmpty);
    });
  });

  group('글자', () {
    LedgerOpenRefused of(LedgerOpenKind kind) => LedgerOpenRefused(
      LedgerFile.live,
      LedgerOpenRefusal(kind, '/data/ledger.sqlite · SELECT 1 · 1,000,000원'),
    );

    test('🔴 FGS = 종류마다 «모드 모름» · 할 일 · «지우지 마세요» · 코드 — BLOCKED', () {
      for (final (LedgerOpenKind kind, LedgerOpenGuide guide)
          in <(LedgerOpenKind, LedgerOpenGuide)>[
            (LedgerOpenKind.newerThanApp, LedgerOpenRefusalText.appTooOld),
            (LedgerOpenKind.migrationMissing, LedgerOpenRefusalText.askSupport),
            (
              LedgerOpenKind.migrationFailed,
              LedgerOpenRefusalText.checkStorage,
            ),
            (LedgerOpenKind.bodyMismatch, LedgerOpenRefusalText.askSupport),
            (LedgerOpenKind.notOurs, LedgerOpenRefusalText.askSupport),
            (LedgerOpenKind.openFailed, LedgerOpenRefusalText.checkStorage),
          ]) {
        final FgsNotice n = fgsNoticeForLedgerRefused(of(kind));
        expect(
          n.text,
          '모드 모름 · ${guide.headline} · '
          '앱을 지우거나 앱 데이터를 지우지 마세요 — 기록이 사라집니다 · ${kind.wire}',
        );
        expect(n.level, UiLevel.blocked);
        expect(n.channel, FgsChannel.opsStatus);
        for (final String no in <String>['sqlite', 'SELECT', '원)', '1,000']) {
          expect(n.text, isNot(contains(no)), reason: '${kind.wire} · $no');
        }
      }
    });

    test('🔴 X1 안내(비상 복원 링크 · 문장)로 보내지 않는다 — 종류 여섯 전부', () {
      for (final LedgerOpenKind kind in LedgerOpenKind.values) {
        final FgsNotice n = fgsNoticeForLedgerRefused(of(kind));
        expect(n.link, isNot(AppRoutes.x1MigrationEmergency));
        expect(n.text, isNot(contains(kBoundaryX1Headline)));
        expect(n.text, isNot(contains('복원')), reason: '손상이라 말하지 않았다');
        expect(n.link, AppRoutes.alertsInbox);
      }
    });
  });
}

Never _throwHere() => throw StateError('열기 실패');
