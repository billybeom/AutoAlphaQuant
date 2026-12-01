// 🆕 미결 275(설계 13 §8 R299) — 원장을 열지 못한 것을 가르는 자리 — 실 SQLite · 실 열기(`openLocalLedger`) · 실 엔진.
//
// 🔴 잡는 것: 어떤 까닭이든 [LedgerOpenRefused](파일 축) · 그대로 던진다(열림 0 · 쓰기 0) · 기억하지 않는다(다음 깨어남에 다시) ·
//    알림이 앞선다(FGS) · 알리기의 실패가 판정을 바꾸지 않는다 · 온보딩 미완 = 앞 거부를 걷는다.

import 'dart:io';
import 'dart:typed_data';

import 'package:app_operator_android/engine/engine_boot.dart';
import 'package:app_operator_android/engine/fgs_status_source.dart';
import 'package:app_operator_android/engine/job_runners.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/engine/operator_engine.dart';
import 'package:core_engine/core_engine.dart'
    show LedgerOpenKind, kBoundaryX1Headline, kSaf405;
import 'package:data_sync/data_sync.dart' show LedgerOpenRefusal;
import 'package:domain_contracts/domain_contracts.dart'
    show
        AppRoutes,
        LedgerFile,
        LedgerOpenGuide,
        LedgerOpenRefusalText,
        OperatingMode,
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
        expect(r.cause, isA<LedgerOpenRefusal>());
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
              damaged: kind == LedgerOpenKind.openFailed,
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

    test('🔴 시작한 적 있는 원장이 «온보딩 미완»으로 읽히면 앞 경보를 걷지 않는다(실전 파일 사라짐)', () async {
      seed(live: true);
      // 2단 커밋의 남은 반(모의 CLOSE)은 기동 판정이 쓴다.
      final LedgerFiles f = openFiles(dir, clock);
      await bootEngine(f, clock: clock);
      f.close();
      _file(dir, LedgerFile.live).deleteSync();
      final OperatorEngine e = engine();
      expect((await e.wake()).boot, isA<EngineOnboardingIncomplete>());
      expect(cleared, 0);
    });

    test('🔴 실전 파일은 있는데 모드 행이 없다(모의를 버린 폰) — 걷지 않는다', () async {
      final LedgerFiles f = openFiles(dir, clock);
      f.openLive();
      f.close();
      final OperatorEngine e = engine();
      expect((await e.wake()).boot, isA<EngineOnboardingIncomplete>());
      expect(cleared, 0);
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
