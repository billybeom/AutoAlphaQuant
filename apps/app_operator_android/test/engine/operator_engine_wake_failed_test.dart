// 🆕 미결 294 ⓐ(설계 13 §8 R369) — 깨어남이 원장 열기 밖의 까닭으로 던지면 «끝까지 가지 못했다»를 알린다 — 어느 단계든 · 원장이 열렸나 ·
// 기동 판정이 말한 모드(판정 앞 = 모름) · 원장 거부 = 이 길이 아니다(R299 가 말한다) · 실 SQLite.

import 'dart:io';

import 'package:app_operator_android/engine/engine_boot.dart';
import 'package:app_operator_android/engine/fgs_status_source.dart';
import 'package:app_operator_android/engine/job_runners.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/engine/operator_engine.dart';
import 'package:domain_contracts/domain_contracts.dart'
    show LedgerFile, OperatingMode, RunMode;
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' show Database, SqliteException;
import 'package:trading_runtime/trading_runtime.dart' show FgsStatus;

import 'support.dart';

typedef _Told = ({bool opened, ({RunMode run, OperatingMode op})? mode});

void main() {
  tearDownAll(deleteTempDirs);

  late FakeClock clock;
  late Directory dir;
  late List<_Told> told;
  late List<LedgerOpenRefused> refused;
  late List<LedgerFiles> toClose;

  setUp(() {
    clock = FakeClock(kst(2026, 12, 1, 8, 30));
    dir = tempLedgerDir();
    told = <_Told>[];
    refused = <LedgerOpenRefused>[];
    toClose = <LedgerFiles>[];
  });
  tearDown(() {
    for (final LedgerFiles f in toClose) {
      f.close();
    }
  });

  LedgerFiles open() {
    final LedgerFiles f = openFiles(dir, clock);
    toClose.add(f);
    return f;
  }

  OperatorEngine engine({
    LedgerFilesOpener? files,
    JobRunnerFactory? runners,
    SeedAssets? seed,
    FgsSink? fgs,
    BootInputs inputs = const BootInputs(),
    bool tellFails = false,
  }) => OperatorEngine(
    openFiles: files ?? open,
    calendars: calendars(),
    heartbeat: RecordingHeartbeat(),
    clock: clock,
    bootInputs: inputs,
    runners: runners ?? composeJobRunners,
    seed: seed,
    fgs: fgs,
    ledgerRefused: (LedgerOpenRefused r) async => refused.add(r),
    wakeFailed: (WakeFailure f) async {
      told.add((opened: f.ledgerOpened, mode: f.mode));
      if (tellFails) throw StateError('알리기');
    },
  );

  /// 모의 운영 원장(모드 커밋 = 열흘 앞 → 08:30 회차가 있다 · [now] = 지금 → 회차 0).
  void commit(OperatorEngine e, {bool early = false}) {
    final DateTime now = clock.now;
    if (early) clock.now = now.subtract(const Duration(days: 10));
    writeSimMode(e.files!.sim, clock, committed: OperatingMode.autoTrade);
    clock.now = now;
  }

  const ({OperatingMode op, RunMode run}) sim = (
    run: RunMode.simInternal,
    op: OperatingMode.autoTrade,
  );

  test('🔴 시드 자산 = 원장은 열렸다 · 모드 모름 · 던진 것은 그대로', () async {
    await expectLater(
      engine(seed: () async => throw StateError('자산 없음')).wake(),
      throwsStateError,
    );
    expect(told, <_Told>[(opened: true, mode: null)]);
    expect(refused, isEmpty);
  });

  test('🔴 기동 판정 = 원장은 열렸다 · 모드 모름', () async {
    open();
    writeLiveMode(dir, clock).close();
    final OperatorEngine e = engine(
      inputs: BootInputs(
        approvedOf: (Database _, RunMode _) => throw StateError('승인 읽기'),
      ),
    );
    await expectLater(e.wake(), throwsStateError);
    expect(told, <_Told>[(opened: true, mode: null)]);
  });

  test('🔴 회차 계획(표에 칸 없음) = 판정이 말한 모드', () async {
    final OperatorEngine e = engine(
      runners: (JobContext _) => const <String, JobRunner>{},
    );
    await e.wake();
    commit(e, early: true);
    await expectLater(e.wake(), throwsStateError);
    expect(told, <_Told>[(opened: true, mode: sim)]);
  });

  test('🔴 상태 만들기 · 띄우기 = 판정이 말한 모드', () async {
    final OperatorEngine making = engine(fgs: (FgsStatus _) async {});
    await making.wake();
    commit(making);
    making.files!.sim
      ..execute('PRAGMA foreign_keys = OFF')
      ..execute('ALTER TABLE alert_event RENAME TO alert_event_gone');
    await expectLater(making.wake(), throwsA(isA<SqliteException>()));
    expect(told, <_Told>[(opened: true, mode: sim)]);

    told.clear();
    dir = tempLedgerDir();
    final OperatorEngine posting = engine(
      fgs: (FgsStatus _) async => throw StateError('채널'),
    );
    await posting.wake();
    commit(posting);
    await expectLater(posting.wake(), throwsStateError);
    expect(told, <_Told>[(opened: true, mode: sim)]);
  });

  test('🔴 기동 거부를 띄우지 못함 = 거부가 말한 모드(실전)', () async {
    final OperatorEngine e = engine(
      fgs: (FgsStatus _) async => throw StateError('채널'),
    );
    await e.wake();
    commit(e);
    writeLiveMode(dir, clock).close();
    await expectLater(e.wake(), throwsStateError);
    expect(told, <_Told>[
      (opened: true, mode: (run: RunMode.live, op: OperatingMode.autoTrade)),
    ]);
  });

  test('🔴 원장을 열지도 못함(거부가 아닌 던짐) = 열리지 않음 · 모드 모름', () async {
    await expectLater(
      engine(files: () => throw StateError('폴더')).wake(),
      throwsStateError,
    );
    expect(told, <_Told>[(opened: false, mode: null)]);
    expect(refused, isEmpty);
  });

  test('🔴 같은 엔진 — 앞 깨어남이 말한 모드가 뒤 깨어남의 실패에 남지 않는다', () async {
    bool approvalFails = false;
    bool noTable = false;
    final OperatorEngine e = engine(
      runners: (JobContext c) =>
          noTable ? const <String, JobRunner>{} : composeJobRunners(c),
      inputs: BootInputs(
        approvedOf: (Database _, RunMode _) =>
            approvalFails ? throw StateError('승인 읽기') : 1,
      ),
    );
    await e.wake();
    commit(e, early: true);
    noTable = true;
    await expectLater(e.wake(), throwsStateError);
    writeLiveMode(dir, clock).close();
    approvalFails = true;
    await expectLater(e.wake(), throwsStateError);
    expect(told, <_Told>[
      (opened: true, mode: sim),
      (opened: true, mode: null),
    ]);
  });

  test('🔴 원장 거부 = 이 길이 아니다(거부만 알린다)', () async {
    final LedgerOpenRefused r = LedgerOpenRefused(
      LedgerFile.sim,
      StateError('x'),
    );
    await expectLater(engine(files: () => throw r).wake(), throwsA(same(r)));
    expect(refused, <LedgerOpenRefused>[r]);
    expect(told, isEmpty);
  });

  test('🔴 알리기가 던져도 처음 까닭이 그대로 나간다', () async {
    await expectLater(
      engine(
        seed: () async => throw const FormatException('자산'),
        tellFails: true,
      ).wake(),
      throwsFormatException,
    );
    expect(told, hasLength(1));
  });

  test('끝까지 간 깨어남(온보딩 전 · 준비 · 기동 거부) = 알리지 않는다', () async {
    final OperatorEngine e = engine(fgs: (FgsStatus _) async {});
    expect((await e.wake()).boot, isA<EngineOnboardingIncomplete>());
    commit(e);
    expect((await e.wake()).boot, isA<EngineReady>());
    writeLiveMode(dir, clock).close();
    expect((await e.wake()).boot, isA<EngineRejected>());
    expect(told, isEmpty);
  });

  test('받는 쪽이 없으면 앞과 같다(던짐 그대로)', () async {
    final OperatorEngine e = OperatorEngine(
      openFiles: open,
      calendars: calendars(),
      heartbeat: RecordingHeartbeat(),
      clock: clock,
      seed: () async => throw StateError('자산 없음'),
    );
    await expectLater(e.wake(), throwsStateError);
  });
}
