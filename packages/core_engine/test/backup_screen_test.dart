// E11q-c2 — M9 S09 백업·복원 VM · «지금 백업» 결과(설계 13 §8 R201) — 기대값 = 계약 표본(`m9/backup*` · `m9/backup_action_results`).
//
// 🔵 잡는 것: ① 표본 6벌 = 엔진 VM 그대로(기본 · 나이 경고 · 빈 · 모의 · 잠김 · 오래됨(as_of 만 다름)) ② 버튼 부재 갈래(K133 —
//    스탬프 0 · 아카이브 IN_SYNC 아님 · 창구 없음 · 잠김) + 까닭 고지 ③ 지점 행(새것부터 · 해시 앞 8 · 상태 줄 = 체크포인트 같음)
//    ④ 결과 10행 = 표본 글자에서 «(합성) » 만 뺀 것 · 엔진 코드 == 계약 사전 ⑤ 사전 밖 코드 = 거부 ⑥ 스냅숏 이름 ↔ 시각.
//    🆕 R353(368 ⓐ) ⑦ 바깥 올리기 표본 3벌(올림 · 못 올림 · 꺼짐) · 갈래(바깥이 새것 · 바깥 0 · 지점 0 · 나이 · 고지 차례 · 모의)
//    ⑧ «지금 백업» 올리기 결과 7행 = 표본 · 엔진 코드 = 사전 − 받기 · 지점 거부 = 기존 결과.

import 'dart:convert';
import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:domain_contracts/domain_contracts.dart';
import 'package:test/test.dart';

Map<String, dynamic> _env(String name) =>
    jsonDecode(File('../domain_contracts/fixtures/m9/$name').readAsStringSync())
        as Map<String, dynamic>;

BackupVm _want(String name) => BackupVm.fromJson(
  (_env(name)['rows'] as List<Object?>).first! as Map<String, dynamic>,
);

// 표본 기준 = 2026-11-18T06:00Z(한국 15:00).
final DateTime _now = DateTime.utc(2026, 11, 18, 6);

// 지점 1 = 한국 11-17 21:40 만듦 · 11-17 장부까지 · 지점 2 = 한국 11-10 20:05 만듦 · 11-10 장부까지.
final DateTime _at1 = DateTime.utc(2026, 11, 17, 12, 40);
final DateTime _at2 = DateTime.utc(2026, 11, 10, 11, 5);

String _hex(String head) => head.padRight(64, '0');

BackupManifest _manifest(String day, String chain, {int epoch = 0}) =>
    BackupManifest(
      sha256: _hex('ab'),
      chainHash: chain,
      authoredDate: day,
      schemaVersion: 1,
      hashFormatVersion: 1,
      operatorEpoch: epoch,
      writerDeviceId: 'dev-c2',
    );

final String _chain1 = _hex('5e0c9a4f');
final String _chain2 = _hex('b71d03e8');

BackupPointFacts _p1({int epoch = 0}) => BackupPointFacts(
  code: 'rp_s09_01',
  createdAtUtc: _at1,
  manifest: _manifest('2026-11-17', _chain1, epoch: epoch),
);

BackupPointFacts _p2() => BackupPointFacts(
  code: 'rp_s09_02',
  createdAtUtc: _at2,
  manifest: _manifest('2026-11-10', _chain2),
);

ArchiveCheckpoint _cp({
  String day = '2026-11-17',
  String? chain,
  int epoch = 0,
}) => ArchiveCheckpoint(
  schemaVersion: 1,
  hashFormatVersion: 1,
  authoredDate: day,
  chainHash: chain ?? _chain1,
  operatorEpoch: epoch,
  writerDeviceId: 'dev-c2',
  committedAt: '2026-11-17T15:00:00Z',
);

BackupScreenFacts _facts({
  bool live = true,
  bool stamped = true,
  bool inSync = true,
  ArchiveCheckpoint? archive,
  bool noArchive = false,
  List<BackupPointFacts>? points,
  bool canRun = true,
  bool linkable = true,
  DateTime? now,
  String? locked,
  BackupRemoteFacts? remote,
}) => BackupScreenFacts(
  liveLedger: live,
  stamped: stamped,
  archiveInSync: inSync,
  archive: noArchive ? null : (archive ?? _cp()),
  points: points ?? <BackupPointFacts>[_p2(), _p1()],
  canRun: canRun,
  migrationLinkable: linkable,
  nowUtc: now ?? _now,
  lockedLabel: locked,
  remote: remote,
);

BackupRemoteFacts _on([DateTime? at]) =>
    BackupRemoteFacts(uploadOn: true, lastPointAtUtc: at);

// 표본 7행 → 갈래(코드 = 사전 넷 · 코드 없음 = 레벨로 — OK 올림 · WATCH 못 올림 · INFO 미룸).
BackupUploadStep _stepOf(ActionResult r) => switch (r.reasonCode) {
  BackupUploadResultCodes.uploadOff => BackupUploadStep.off,
  BackupUploadResultCodes.tooLarge => BackupUploadStep.tooLarge,
  BackupUploadResultCodes.secretBlocked => BackupUploadStep.secretBlocked,
  BackupUploadResultCodes.remoteConflict => BackupUploadStep.remoteConflict,
  null when r.level == UiLevel.ok => BackupUploadStep.uploaded,
  null when r.level == UiLevel.watch => BackupUploadStep.failed,
  null when r.level == UiLevel.info => BackupUploadStep.deferred,
  _ => throw StateError('표본 밖 ${r.actionRunId}'),
};

void main() {
  group('backupVmOf — 표본 6벌 = 엔진 VM 그대로', () {
    test(
      '🔴 기본 — 지점 2(받은 차례 무관 · 새것부터) · 새것만 «복원 검증 통과» · 버튼 · X1 링크 · OK',
      () {
        expect(backupVmOf(_facts()), _want('backup.json'));
      },
    );

    test('🔴 나이 경고 — 마지막 백업 26h 넘음 = WATCH + 배지 · 지점 머리 ≠ 체크포인트 = 상태 줄 부재', () {
      expect(
        backupVmOf(_facts(points: <BackupPointFacts>[_p2()])),
        _want('backup_age_warn.json'),
      );
    });

    test('🔴 빈 — live · 지점 0 = INFO «아직 백업한 적이 없습니다» · 빈 줄 · 버튼 · 링크', () {
      expect(
        backupVmOf(_facts(points: const <BackupPointFacts>[])),
        _want('backup_empty.json'),
      );
    });

    test(
      '🔴 모의 원장 = 버튼 · 링크 부재 + 모의 고지 · 지점 0(X1_LIVE_ONLY — 받은 지점이 있어도 그리지 않는다)',
      () {
        expect(backupVmOf(_facts(live: false)), _want('backup_sim.json'));
        expect(
          backupVmOf(_facts(live: false, stamped: false, inSync: false)),
          _want('backup_sim.json'),
        );
      },
    );

    test('🔴 잠김 = 버튼 · 링크 부재 · 나머지 기본과 같다(C-58 ⑬)', () {
      expect(
        backupVmOf(_facts(locked: BackupScreenTexts.locked)),
        _want('backup_locked.json'),
      );
    });

    test('🔵 오래됨 표본 = 기본과 as_of.stale_label 만 다르다(낡음 줄 = 조립 · 엔진은 새로 낸다)', () {
      final BackupVm stale = _want('backup_stale.json');
      expect(
        backupVmOf(_facts()),
        stale.copyWith(asOf: stale.asOf.copyWith(staleLabel: null)),
      );
    });
  });

  group('backupVmOf — 버튼 부재 갈래(K133 · 미결 199 ⓑⓒ) · 까닭 한 줄', () {
    test('🔴 스탬프 0 = 버튼 부재 + «마감된 장부가 없어» 고지 · 링크는 남는다', () {
      final BackupVm vm = backupVmOf(
        _facts(
          stamped: false,
          inSync: false,
          points: const <BackupPointFacts>[],
        ),
      );
      expect(vm.runAction, isNull);
      expect(vm.noticeText, BackupScreenTexts.noStampNotice);
      expect(vm.lastBackupText, BackupScreenTexts.never);
      expect(vm.migrationLink, isNotNull);
    });

    test('🔴 아카이브 IN_SYNC 아님(체크포인트 없음 · 뒤처짐) = 버튼 부재 + 아카이브 대기 고지 · 오래돼도 «눌러 주세요» 배지 0', () {
      for (final BackupScreenFacts f in <BackupScreenFacts>[
        _facts(inSync: false, noArchive: true),
        _facts(inSync: false),
      ]) {
        final BackupVm vm = backupVmOf(f);
        expect(vm.runAction, isNull);
        expect(vm.noticeText, BackupScreenTexts.archiveWaitNotice);
      }
      final BackupVm old = backupVmOf(
        _facts(inSync: false, points: <BackupPointFacts>[_p2()]),
      );
      expect(old.level, UiLevel.watch, reason: '나이는 사실 그대로');
      expect(old.ageBadgeText, isNull, reason: '누를 버튼이 없다');
    });

    test('🔴 창구 없음(설정 동작 · 기기 id) = 버튼만 부재 · 고지 · 링크 그대로', () {
      final BackupVm vm = backupVmOf(_facts(canRun: false));
      expect(vm.runAction, isNull);
      expect(vm.noticeText, BackupScreenTexts.notice);
      expect(vm.migrationLink, isNotNull);
    });

    test('🔴 X1 화면 본문 없음 = 링크 부재(막다른 길 0)', () {
      expect(backupVmOf(_facts(linkable: false)).migrationLink, isNull);
    });

    test('🔴 runAction = backupRunNow · args {} · 글자 엔진', () {
      final SettingsActionCall run = backupVmOf(_facts()).runAction!;
      expect(run.id, SettingsActionId.backupRunNow);
      expect(run.args, isEmpty);
      expect(run.label, BackupScreenTexts.run);
    });
  });

  group('backupVmOf — 지점 행', () {
    test('🔴 해시 앞 8 = 엔진이 자른다 · 상태 줄 = 날 · 체인 · epoch 모두 같을 때만', () {
      final BackupVm vm = backupVmOf(_facts());
      expect(vm.points.map((RestorePointRow p) => p.chainHashText), <String>[
        '5e0c9a4f',
        'b71d03e8',
      ]);
      expect(
        backupVmOf(_facts(archive: _cp(epoch: 1))).points.first.stateLabel,
        isNull,
        reason: 'epoch 다름',
      );
      expect(
        backupVmOf(_facts(archive: _cp(chain: _hex('ff'))))
            .points
            .first
            .stateLabel,
        isNull,
        reason: '체인 다름',
      );
      expect(
        backupVmOf(_facts(noArchive: true)).points.first.stateLabel,
        isNull,
        reason: '체크포인트 없음',
      );
    });

    test('🔵 26h 경계 — 딱 26h = 아직 OK · 1분 넘음 = WATCH', () {
      final DateTime edge = _at1.add(kBackupStaleAfter);
      expect(backupVmOf(_facts(now: edge)).level, UiLevel.ok);
      expect(
        backupVmOf(_facts(now: edge.add(const Duration(minutes: 1)))).level,
        UiLevel.watch,
      );
    });
  });

  group('backupRunResultOf — 결과 사전', () {
    test('🔴 표본 10행 = 글자에서 «(합성) » 만 뺀 것 · 레벨 · 코드 그대로', () {
      final List<ActionResult> rows =
          (_env('backup_action_results.json')['rows'] as List<Object?>)
              .cast<Map<String, dynamic>>()
              .map(ActionResult.fromJson)
              .toList();
      expect(rows, hasLength(10));
      for (final ActionResult want in rows) {
        final ActionResult got = backupRunResultOf(
          actionRunId: want.actionRunId,
          rejectCode: want.reasonCode,
        );
        expect(
          got,
          want.copyWith(headline: want.headline.replaceFirst('(합성) ', '')),
          reason: '${want.reasonCode}',
        );
      }
    });

    test('🔴 엔진 take 코드 8 == 계약 BackupResultCodes(글자 같음) · 나올 수 없는 2 = 거부', () {
      final Set<String> engine = <String>{
        MigrationStartCodes.liveOnly,
        SnapshotCodes.noStamp,
        SnapshotCodes.exists,
        RestoreReason.unreadable.wire,
        RestoreReason.schemaSkew.wire,
        RestoreReason.sqliteIntegrity.wire,
        RestoreReason.chainInvalid.wire,
        RestoreReason.rollback.wire,
      };
      expect(engine, BackupResultCodes.values);
      for (final String code in BackupResultCodes.values) {
        expect(
          backupRunResultOf(actionRunId: 'x', rejectCode: code).reasonCode,
          code,
        );
      }
      for (final String bad in <String>[
        RestoreReason.shaMismatch.wire,
        RestoreReason.manifestMismatch.wire,
        'NOPE',
      ]) {
        expect(
          () => backupRunResultOf(actionRunId: 'x', rejectCode: bad),
          throwsArgumentError,
          reason: bad,
        );
      }
    });
  });

  group('🆕 368 ⓐ backupVmOf 둘째 원천(바깥 올리기 · R353 Z7)', () {
    test('🔴 표본 3벌 = 엔진 VM 그대로(올림 · 못 올림 · 꺼짐)', () {
      expect(
        backupVmOf(_facts(remote: _on(_at1))),
        _want('backup_uploaded.json'),
      );
      expect(
        backupVmOf(_facts(remote: _on(_at2))),
        _want('backup_upload_failed.json'),
      );
      expect(
        backupVmOf(
          _facts(
            remote: BackupRemoteFacts(uploadOn: false, lastPointAtUtc: _at1),
          ),
        ),
        _want('backup_upload_off.json'),
        reason: '꺼짐 = 바깥 지점을 보지 않는다',
      );
    });

    test('🔴 배선 없음(remote null) = 옛 글자 그대로(기본 표본)', () {
      expect(backupVmOf(_facts()), _want('backup.json'));
      expect(backupVmOf(_facts()).noticeText, BackupScreenTexts.notice);
    });

    test(
      '🔴 바깥 지점이 기기 안보다 새것(일일 커밋이 그날 지점을 올림) = 마지막 백업 = 바깥 지점 · 올림 · OK',
      () {
        final DateTime later = _at1.add(const Duration(hours: 3, minutes: 5));
        final BackupVm vm = backupVmOf(_facts(remote: _on(later)));
        expect(vm.lastBackupText, '마지막 백업 11-18 00:45 · 외부 저장소에 올림');
        expect(vm.level, UiLevel.ok);
        expect(vm.noticeText, BackupScreenTexts.uploadedNotice);
        expect(vm.points, hasLength(2), reason: '목록 = 기기 안 지점만');
      },
    );

    test('🔴 바깥 지점 0 · 기기 안 있음 = 못 올림 WATCH + 아직 올린 지점 없음', () {
      final BackupVm vm = backupVmOf(_facts(remote: _on()));
      expect(vm.lastBackupText, '마지막 백업 11-17 21:40 · 외부 저장소에 못 올림');
      expect(vm.level, UiLevel.watch);
      expect(vm.noticeText, BackupScreenTexts.remoteNoneNotice);
    });

    test('🔴 지점 0 · 바깥 0 = 한 적 없음 INFO + 아직 올린 지점 없음 · 바깥만 있음 = 그 시각 · 올림', () {
      final BackupVm none = backupVmOf(
        _facts(remote: _on(), points: const <BackupPointFacts>[]),
      );
      expect(none.lastBackupText, BackupScreenTexts.never);
      expect(none.level, UiLevel.info);
      expect(none.noticeText, BackupScreenTexts.remoteNoneNotice);
      final BackupVm only = backupVmOf(
        _facts(remote: _on(_at1), points: const <BackupPointFacts>[]),
      );
      expect(only.lastBackupText, '마지막 백업 11-17 21:40 · 외부 저장소에 올림');
      expect(only.level, UiLevel.ok);
      expect(only.pointsEmptyLabel, BackupScreenTexts.pointsEmpty);
    });

    test('🔴 꺼짐 = 기기 안만 · 지점 0 = 한 적 없음 INFO · 26h 넘음 = WATCH + 배지', () {
      const BackupRemoteFacts off = BackupRemoteFacts(uploadOn: false);
      final BackupVm none = backupVmOf(
        _facts(remote: off, points: const <BackupPointFacts>[]),
      );
      expect(none.lastBackupText, BackupScreenTexts.never);
      expect(none.level, UiLevel.info);
      expect(none.noticeText, BackupScreenTexts.uploadOffNotice);
      final DateTime late = _at1.add(const Duration(hours: 26, minutes: 1));
      final BackupVm stale = backupVmOf(_facts(remote: off, now: late));
      expect(stale.level, UiLevel.watch);
      expect(stale.ageBadgeText, BackupScreenTexts.ageBadge);
      expect(stale.lastBackupText, '마지막 백업 11-17 21:40');
    });

    test('🔴 올림도 26h 넘으면 WATCH + 배지(나이 = 가장 새 지점) · 경계 = 26h 그대로 OK', () {
      final DateTime edge = _at1.add(const Duration(hours: 26));
      expect(
        backupVmOf(_facts(remote: _on(_at1), now: edge)).level,
        UiLevel.ok,
      );
      final BackupVm late = backupVmOf(
        _facts(remote: _on(_at1), now: edge.add(const Duration(minutes: 1))),
      );
      expect(late.level, UiLevel.watch);
      expect(late.ageBadgeText, BackupScreenTexts.ageBadge);
      expect(late.noticeText, BackupScreenTexts.uploadedNotice);
    });

    test('🔴 고지 차례 = 스탬프 0 → 아카이브 대기 → 바깥 갈래(켬 · 꺼짐 모두)', () {
      for (final BackupRemoteFacts r in <BackupRemoteFacts>[
        _on(_at2),
        const BackupRemoteFacts(uploadOn: false),
      ]) {
        expect(
          backupVmOf(_facts(remote: r, stamped: false, inSync: false))
              .noticeText,
          BackupScreenTexts.noStampNotice,
        );
        expect(
          backupVmOf(_facts(remote: r, inSync: false)).noticeText,
          BackupScreenTexts.archiveWaitNotice,
        );
      }
    });

    test('🔴 모의 원장 = 바깥 갈래 무관(옛 모의 글자)', () {
      expect(
        backupVmOf(_facts(live: false, remote: _on(_at1))),
        _want('backup_sim.json'),
      );
    });

    test('🔴 새 글자 = 약속 · 경로 · 크기 글자 0(C-82 ⑤ 규칙)', () {
      final List<RegExp> bad = <RegExp>[
        RegExp('새 폰에서|받을 수 있|복원할 수 있'),
        RegExp(r'\.sqlite|manifest|backup/'),
        RegExp('KB|MB|GB|바이트'),
        RegExp('https?://|github|@'),
      ];
      for (final String s in <String>[
        BackupScreenTexts.uploadedSuffix,
        BackupScreenTexts.notUploadedSuffix,
        BackupScreenTexts.uploadedNotice,
        BackupScreenTexts.remoteBehindNotice('11-10 20:05'),
        BackupScreenTexts.remoteNoneNotice,
        BackupScreenTexts.uploadOffNotice,
      ]) {
        for (final RegExp rx in bad) {
          expect(rx.hasMatch(s), isFalse, reason: '«$s» ~ ${rx.pattern}');
        }
      }
    });
  });

  group('🆕 368 ⓐ backupNowResultOf(Z8)', () {
    test('🔴 표본 7행 = 글자에서 «(합성) » 만 뺀 것 · 레벨 · 코드 · 재시도 0', () {
      final List<ActionResult> rows =
          (_env('backup_upload_action_results.json')['rows'] as List<Object?>)
              .cast<Map<String, dynamic>>()
              .map(ActionResult.fromJson)
              .toList();
      expect(rows, hasLength(7));
      expect(rows.map(_stepOf).toSet(), BackupUploadStep.values.toSet());
      for (final ActionResult want in rows) {
        final ActionResult got = backupNowResultOf(
          actionRunId: want.actionRunId,
          takeReject: null,
          upload: _stepOf(want),
        );
        expect(
          got,
          want.copyWith(headline: want.headline.replaceFirst('(합성) ', '')),
          reason: want.actionRunId,
        );
      }
    });

    test('🔴 엔진 코드 = 계약 사전 − 받기(BACKUP_REMOTE_MISSING)', () {
      expect(
        <String?>{
          for (final BackupUploadStep s in BackupUploadStep.values)
            backupNowResultOf(
              actionRunId: 'x',
              takeReject: null,
              upload: s,
            ).reasonCode,
        }..remove(null),
        BackupUploadResultCodes.values.difference(<String>{
          BackupUploadResultCodes.remoteMissing,
        }),
      );
    });

    test('🔴 지점 거부 = 기존 결과 그대로(올리기 갈래 무시) · 지점 만들고 갈래 없음 = 거부', () {
      for (final String code in BackupResultCodes.values) {
        expect(
          backupNowResultOf(
            actionRunId: 'x',
            takeReject: code,
            upload: BackupUploadStep.uploaded,
          ),
          backupRunResultOf(actionRunId: 'x', rejectCode: code),
          reason: code,
        );
      }
      expect(
        () =>
            backupNowResultOf(actionRunId: 'x', takeReject: null, upload: null),
        throwsArgumentError,
      );
    });
  });

  group('스냅숏 이름 = 만든 시각(UTC 분)', () {
    test('🔴 이름 ↔ 시각 왕복 · 초 버림 · 꼴 밖 = null', () {
      final DateTime t = DateTime.utc(2026, 11, 17, 12, 40, 59);
      final String n = backupSnapshotNameOf(t);
      expect(n, 'bk_20261117T1240Z');
      expect(backupSnapshotTimeOf(n), DateTime.utc(2026, 11, 17, 12, 40));
      expect(
        backupSnapshotNameOf(DateTime.parse('2026-11-17T21:40:00+09:00')),
        n,
        reason: '시간대 무관',
      );
      for (final String bad in <String>[
        'mig-20261105-1',
        'bk_20261117T1240',
        'bk_20260230T1240Z',
        'bk_20261117T2460Z',
        'rp_s09_01',
      ]) {
        expect(backupSnapshotTimeOf(bad), isNull, reason: bad);
      }
    });
  });
}
