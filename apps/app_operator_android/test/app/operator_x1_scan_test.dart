// 🆕 D9f2b2b(설계 13 §8 R349 · 01 §8 미결 374 ⓒ · 307) — X1 새 폰 받기 스캔 칸 — 동작 · 칸 위젯 · 셸 조립(실 SQLite · 가짜 GitHub).
//
// 🔵 잡는 것: ① 읽기 그만둠 · 열 수 없음 · 읽기 오류 = 받기 0 · 엔진 글자 ② 읽음 = 그 글자 · 그 모드로 곧바로 받기 · 결과 = 엔진 글자
//    ③ 🔴 표식 못 씀 = «바뀐 것 없음» · 연결 없음 = 막힘 · 그 밖(클레임 뒤 파일 오류 포함) = «같은 QR 다시» — 바뀐 것 없음을 지어내지
//    않는다 ④ 🔴 읽은 글자 = 결과 · `toString` 0 ⑤ 307 연결 확인 = o_08 흐름(빈 커밋 1회) → 이름 파일 + 금고 → 칸 비움 · 진척 기록 0 ·
//    실패 = 저장 0 · 금고 실패 = 저장 실패 글자 · 흐름 오류 = 망 실패 글자 ⑥ 조립 = 받기 흐름 + 스캐너 둘 다 · 연결 판정 = 이름 + 토큰 ·
//    307 입구 = 원천 셋 ⑦ 칸 = 연결 없음 → 안내 + o_08 칸 + 연결 확인 → 통과 → 읽기 버튼 → 결과 한 줄 · 누르는 동안 잠금
//    ⑧ 셸 슬롯 · 받기 준비 켬 = 둘 다 있을 때만.
// 🔴 시험 토큰은 이어 붙여 만든다(저장소에 토큰 꼴 리터럴 0 · 실 GitHub 호출 0).

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:app_operator_android/app/operator_runtime.dart';
import 'package:app_operator_android/app/operator_settings_actions.dart'
    show CredentialVerifyText;
import 'package:app_operator_android/app/operator_shell.dart'
    show operatorMigrationProvider, operatorRuntimeProvider, operatorX1Slot;
import 'package:app_operator_android/app/operator_x1_receive.dart';
import 'package:app_operator_android/app/operator_x1_scan.dart';
import 'package:app_operator_android/app/secure_screen.dart';
import 'package:app_operator_android/engine/ledger_files.dart';
import 'package:app_operator_android/platform/android_ops.dart'
    show QrScanResult, QrScanStatus;
import 'package:app_operator_android/safety/x1_receive_scan_field.dart';
import 'package:app_operator_android/secret/github_archive_connect_field.dart'
    show GithubArchiveConnectField;
import 'package:app_operator_android/secret/secret_handoff.dart';
import 'package:core_engine/core_engine.dart'
    show SecretId, SecretVault, TrustedClock, X1ScreenTexts;
import 'package:core_engine/testing.dart' show MemorySecretVault;
import 'package:data_sync/data_sync.dart'
    show
        ArchiveRemote,
        GithubArchiveErrorKind,
        GithubArchiveOnboarding,
        GithubArchiveRemote,
        GithubArchiveRepoFile,
        SqliteOnboardingProgressStore,
        SqliteX1PlanReceiver,
        X1PlanReceivePorts,
        X1PlanReceiveResult,
        githubArchiveFailureOutcome;
import 'package:domain_contracts/domain_contracts.dart'
    show OperatingMode, UiLevel, X1SlotIds;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../engine/support.dart';

const String _dev = 'dev-new';
const String _repo = 'aaq-owner/aaq-archive';
final String _token = 'github_pat_${'R' * 22}_${'3' * 59}';

/// 넘김 티켓 자리 글자(논스 흉내 — 결과 · `toString` 에 나오면 안 된다).
const String _payload = 'xt-NONCE-SECRET-0123456789';

class _Trusted implements TrustedClock {
  @override
  DateTime? trustedNowUtc() => DateTime.utc(2027, 2, 10, 1);
}

/// 가짜 원격(받기 몸통을 갈아 끼우므로 부르지 않는다).
class _Remote implements ArchiveRemote {
  @override
  Future<Uint8List?> read(String path) async => null;
  @override
  Future<List<String>> list(String dir) async => const <String>[];
  @override
  Future<void> commit(
    Map<String, Uint8List> add, {
    required String message,
  }) async {}
}

class _Draft implements GithubArchiveDraftSource {
  _Draft(this.repo, this.token);
  String? repo;
  String? token;
  int cleared = 0;
  @override
  ({String? repo, String? token}) current() => (repo: repo, token: token);
  @override
  void clear() {
    cleared++;
    repo = null;
    token = null;
  }
}

/// 가짜 GitHub(저장소 하나 · 기본 브랜치 `main` · 부른 차례).
class _Gh {
  bool private = true;
  String head = 'c0';
  int made = 0;
  final List<String> log = <String>[];

  http.Response _json(Object body, [int code = 200]) =>
      http.Response(jsonEncode(body), code);

  Future<http.Response> handle(http.Request r) async {
    // 토큰이 다르면 401(차례 기록 0 — 통과 시험이 실패로 드러난다).
    if (r.headers['Authorization'] != 'Bearer $_token') {
      return _json(<String, Object?>{'message': 'Bad credentials'}, 401);
    }
    final String p = r.url.pathSegments.skip(3).join('/');
    switch ((r.method, p)) {
      case ('GET', ''):
        log.add('REPO');
        return _json(<String, Object?>{
          'private': private,
          'default_branch': 'main',
        });
      case ('GET', 'git/ref/heads/main'):
        log.add('REF');
        return _json(<String, Object?>{
          'object': <String, Object?>{'sha': head},
        });
      case ('POST', 'git/commits'):
        log.add('COMMIT');
        made++;
        return _json(<String, Object?>{'sha': 'c$made'}, 201);
      case ('PATCH', 'git/refs/heads/main'):
        final Map<String, Object?> b =
            jsonDecode(r.body) as Map<String, Object?>;
        log.add('MOVE');
        head = b['sha']! as String;
        return _json(<String, Object?>{});
      case ('GET', _):
        log.add('PARENT');
        return _json(<String, Object?>{
          'tree': <String, Object?>{'sha': 'tree-${p.split('/').last}'},
        });
    }
    return http.Response('?', 500);
  }
}

/// 쓰기가 실패하는 금고.
class _BrokenVault implements SecretVault {
  @override
  Future<String?> read(SecretId id) async => null;
  @override
  Future<void> write(SecretId id, String value) async =>
      throw StateError('금고 쓰기 실패');
  @override
  Future<void> delete(SecretId id) async {}
  @override
  Future<Set<SecretId>> ids() async => <SecretId>{};
}

void main() {
  tearDownAll(deleteTempDirs);
  late FakeClock clock;
  late LedgerFiles files;
  late List<(String, OperatingMode)> bodies;
  setUp(() {
    clock = FakeClock(kst(2027, 2, 10, 10, 0));
    files = openFiles(tempLedgerDir(), clock);
    bodies = <(String, OperatingMode)>[];
  });
  tearDown(() => files.close());

  Future<X1PlanReceivePorts?> ports() async => X1PlanReceivePorts(
    remote: _Remote(),
    registerDevice: ({required String deviceId}) async => null,
    claim: ({required String deviceId, required String ticketNonce}) =>
        throw StateError('몸통을 갈아 끼웠다 — 클레임 0'),
  );

  OperatorX1PlanReceive make({
    X1ReceivePortsOf? portsOf,
    String? marker,
    Future<X1PlanReceiveResult> Function(SqliteX1PlanReceiver rec)? body,
  }) => OperatorX1PlanReceive(
    deviceId: _dev,
    ledgerDir: files.directory,
    markerDirectory: marker,
    trusted: _Trusted(),
    clock: clock,
    ports: portsOf ?? ports,
    body: (SqliteX1PlanReceiver rec, String p, OperatingMode m) async {
      bodies.add((p, m));
      return body == null ? (runId: 'rec-1', code: null) : body(rec);
    },
  );

  OperatorX1ReceiveScan scanner(
    OperatorX1PlanReceive r,
    Future<QrScanResult> Function() scan, {
    OperatingMode mode = OperatingMode.advisory,
  }) => OperatorX1ReceiveScan(
    receive: r,
    scan: scan,
    operatingMode: () => mode,
    connected: () async => true,
  );

  group('읽고 곧바로 받기', () {
    test(
      '읽기 그만둠 = 받기 0 · 그만둠 글자(INFO) · 열 수 없음 · 읽기 오류 = 받기 0 · 열 수 없음 글자',
      () async {
        final OperatorX1PlanReceive r = make();
        final X1ScanOutcome c = await scanner(
          r,
          () async => const QrScanResult(QrScanStatus.canceled),
        ).scanAndReceive();
        expect(c, (level: UiLevel.info, text: X1ScreenTexts.scanCanceled));
        final X1ScanOutcome u = await scanner(
          r,
          () async => const QrScanResult(QrScanStatus.unavailable),
        ).scanAndReceive();
        expect(u, (
          level: UiLevel.blocked,
          text: X1ScreenTexts.scanUnavailable,
        ));
        final X1ScanOutcome t = await scanner(
          r,
          () async => throw const FormatException('QR 읽기 결과 꼴이 아니다'),
        ).scanAndReceive();
        expect(t, u);
        expect(bodies, isEmpty);
        expect(r.received.value, 0);
      },
    );

    test('🔴 읽음 = 그 글자 · 그 모드로 곧바로 받기 · 결과 = 엔진 글자 · 접수 신호 하나 · 글자 아닌 QR(글자 없음) = 빈 글자로 받기', () async {
      final OperatorX1PlanReceive r = make();
      final X1ScanOutcome ok = await scanner(
        r,
        () async => const QrScanResult(QrScanStatus.ok, _payload),
      ).scanAndReceive();
      expect(bodies.single, (_payload, OperatingMode.advisory));
      expect(ok.level, UiLevel.ok);
      expect(
        ok.text,
        (await make().receive(
          'q',
          operatingMode: OperatingMode.advisory,
        )).headline,
        reason: '결과 = 엔진 x1ActionResultOf 그대로',
      );
      expect(r.received.value, 1);
      bodies.clear();
      await scanner(
        make(),
        () async => const QrScanResult(QrScanStatus.ok),
        mode: OperatingMode.autoTrade,
      ).scanAndReceive();
      expect(bodies.single, ('', OperatingMode.autoTrade));
    });

    test('거부 = 엔진 거부 글자(막힘) · 신호 0', () async {
      final OperatorX1PlanReceive r = make(
        body: (_) async => (runId: null, code: 'X1_TICKET_UNREADABLE'),
      );
      final X1ScanOutcome o = await scanner(
        r,
        () async => const QrScanResult(QrScanStatus.ok, _payload),
      ).scanAndReceive();
      expect(o.text, X1ScreenTexts.rejected('X1_TICKET_UNREADABLE'));
      expect(o.level, isNot(UiLevel.ok));
      expect(r.received.value, 0);
    });

    test(
      '🔴 표식 못 씀 = «서버 · 원장 바뀐 것 없음» · 연결 없음(포트 0) = 연결 먼저 · 몸통 0',
      () async {
        final String marker = '${tempLedgerDir().path}/marker';
        Directory('$marker/$kX1ReceiveClaimingMarker')
            .createSync(recursive: true);
        final X1ScanOutcome m = await scanner(
          make(
            marker: marker,
            body: (SqliteX1PlanReceiver rec) async {
              rec.beforeClaim!();
              return (runId: 'rec-1', code: null);
            },
          ),
          () async => const QrScanResult(QrScanStatus.ok, _payload),
        ).scanAndReceive();
        expect(m, (
          level: UiLevel.blocked,
          text: X1ScreenTexts.receiveMarkerFailed,
        ));
        bodies.clear();
        final X1ScanOutcome n = await scanner(
          make(portsOf: () async => null),
          () async => const QrScanResult(QrScanStatus.ok, _payload),
        ).scanAndReceive();
        expect(n, (
          level: UiLevel.blocked,
          text: X1ScreenTexts.receiveNoGithub,
        ));
        expect(bodies, isEmpty);
      },
    );

    test('🔴 그 밖 오류 = «같은 QR 다시»(클레임 뒤 파일 오류도 «바뀐 것 없음» 으로 말하지 않는다)', () async {
      for (final Exception Function() e in <Exception Function()>[
        () => const FileSystemException('놓기 실패', '/x/live.db'),
        () => http.ClientException('망 끊김'),
      ]) {
        final X1ScanOutcome o = await scanner(
          make(body: (_) async => throw e()),
          () async => const QrScanResult(QrScanStatus.ok, _payload),
        ).scanAndReceive();
        expect(o, (
          level: UiLevel.blocked,
          text: X1ScreenTexts.receiveUnfinished,
        ), reason: '${e()}');
      }
      final X1ScanOutcome err = await scanner(
        make(body: (_) async => throw StateError('저널 시작 실패')),
        () async => const QrScanResult(QrScanStatus.ok, _payload),
      ).scanAndReceive();
      expect(err.text, X1ScreenTexts.receiveUnfinished);
    });

    test('🔴 읽은 글자 = 결과 · toString 0', () async {
      final OperatorX1ReceiveScan s = scanner(
        make(body: (_) async => throw StateError('x')),
        () async => const QrScanResult(QrScanStatus.ok, _payload),
      );
      final X1ScanOutcome o = await s.scanAndReceive();
      expect('$o', isNot(contains('NONCE')));
      expect('$s', isNot(contains('NONCE')));
      expect(
        const QrScanResult(QrScanStatus.ok, _payload).toString(),
        isNot(contains('NONCE')),
      );
    });
  });

  group('307 새 폰 GitHub 연결 확인', () {
    late MemorySecretVault vault;
    late SecretHandoff handoff;
    late _Draft draft;
    late GithubArchiveRepoFile repoFile;
    late _Gh gh;
    setUp(() {
      vault = MemorySecretVault();
      handoff = SecretHandoff();
      draft = _Draft(_repo, _token);
      handoff.attachGithubArchive(draft);
      repoFile = GithubArchiveRepoFile(
        '${tempLedgerDir().path}/settings/github_archive.json',
      );
      gh = _Gh();
    });

    GithubArchiveOnboarding flow() => GithubArchiveOnboarding(
      MockClient(gh.handle),
      timeout: const Duration(milliseconds: 200),
      sleep: (Duration d) async {},
    );

    Future<X1ScanOutcome> connect({
      SecretVault? v,
      GithubArchiveOnboarding? g,
    }) => operatorX1ReceiveConnect(
      gh: g ?? flow(),
      repoFile: repoFile,
      vault: v ?? vault,
      secrets: handoff,
    );

    test('🔴 통과 = o_08 흐름(빈 커밋 1회) → 이름 파일 + 금고 토큰 → 칸 비움 · 연결 판정 = 있음 · 🔴 온보딩 진척 기록 0', () async {
      expect(
        await operatorX1ReceiveConnected(repo: repoFile, vault: vault),
        isFalse,
      );
      final X1ScanOutcome o = await connect();
      expect(o.level, UiLevel.ok);
      // o_08 과 같은 차례(읽기 → 빈 커밋 한 번 · 머리 한 칸).
      expect(gh.log, <String>[
        'REPO',
        'REF',
        'REPO',
        'REF',
        'PARENT',
        'COMMIT',
        'MOVE',
      ]);
      expect(gh.made, 1);
      expect(gh.head, 'c1');
      expect(await repoFile.read(), _repo);
      expect(await vault.read(GithubArchiveRemote.tokenId), _token);
      expect(draft.cleared, 1);
      expect(
        await operatorX1ReceiveConnected(repo: repoFile, vault: vault),
        isTrue,
      );
      expect(
        SqliteOnboardingProgressStore(
          files.sim,
          clock: clock,
        ).lastRecord('o_08'),
        isNull,
      );
      for (final String v in <String>[_token, _repo]) {
        expect('$o', isNot(contains(v)));
      }
    });

    test('🔴 공개 저장소 = 엔진 실패 글자 · 쓰기 0 · 저장 0 · 칸 그대로', () async {
      gh.private = false;
      final X1ScanOutcome o = await connect();
      expect(
        o.text,
        githubArchiveFailureOutcome(GithubArchiveErrorKind.repoPublic).headline,
      );
      expect(o.level, isNot(UiLevel.ok));
      expect(gh.made, 0);
      expect(await repoFile.read(), isNull);
      expect(await vault.read(GithubArchiveRemote.tokenId), isNull);
      expect(draft.cleared, 0);
    });

    test('칸 없음 = 입력 문제 · 망 0 · 저장 0', () async {
      draft
        ..repo = null
        ..token = null;
      final X1ScanOutcome o = await connect();
      expect(o.level, isNot(UiLevel.ok));
      expect(gh.log, isEmpty);
      expect(await repoFile.read(), isNull);
    });

    test('금고 쓰기 실패 = 저장 실패 글자(막힘) · 칸 그대로 · 흐름이 던짐 = 망 실패 글자', () async {
      final X1ScanOutcome s = await connect(v: _BrokenVault());
      expect(s, (
        level: UiLevel.blocked,
        text: CredentialVerifyText.saveFailed,
      ));
      expect(draft.cleared, 0);
      final X1ScanOutcome t = await connect(
        g: GithubArchiveOnboarding(
          MockClient((_) async => throw StateError('예상 밖')),
          timeout: const Duration(milliseconds: 200),
          sleep: (Duration d) async {},
        ),
      );
      expect(t.level, isNot(UiLevel.ok));
      expect(
        t.text,
        githubArchiveFailureOutcome(GithubArchiveErrorKind.network).headline,
      );
    });

    test('연결 판정 = 이름 + 토큰 둘 다(토큰 빈칸 = 없음)', () async {
      await repoFile.write(_repo);
      expect(
        await operatorX1ReceiveConnected(repo: repoFile, vault: vault),
        isFalse,
      );
      await vault.write(GithubArchiveRemote.tokenId, '  ');
      expect(
        await operatorX1ReceiveConnected(repo: repoFile, vault: vault),
        isFalse,
      );
      await vault.write(GithubArchiveRemote.tokenId, _token);
      expect(
        await operatorX1ReceiveConnected(repo: repoFile, vault: vault),
        isTrue,
      );
    });
  });

  group('조립 · 셸', () {
    OperatorRuntime rt({
      OperatorX1PlanReceive? receive,
      Future<QrScanResult> Function()? qrScan,
      bool github = true,
    }) => OperatorRuntime(
      files: files,
      clock: clock,
      deviceId: _dev,
      x1PlanReceive: receive,
      qrScan: qrScan,
      vault: github ? MemorySecretVault() : null,
      githubArchiveRepo: github
          ? GithubArchiveRepoFile('${tempLedgerDir().path}/gh.json')
          : null,
      githubArchiveOnboarding: github
          ? GithubArchiveOnboarding(
              MockClient((_) async => http.Response('', 500)),
            )
          : null,
    );

    Future<QrScanResult> scan() async =>
        const QrScanResult(QrScanStatus.canceled);

    test(
      '🔴 조립 = 받기 흐름 + 스캐너 둘 다 · 307 입구 = 원천 셋 · 없으면 연결 없음 · 입구 0',
      () async {
        expect(operatorX1ReceiveScanOf(rt(receive: make())), isNull);
        expect(operatorX1ReceiveScanOf(rt(qrScan: scan)), isNull);
        final OperatorX1ReceiveScan full = operatorX1ReceiveScanOf(
          rt(receive: make(), qrScan: scan),
        )!;
        expect(full.connect, isNotNull);
        expect(await full.connected(), isFalse);
        final OperatorX1ReceiveScan bare = operatorX1ReceiveScanOf(
          rt(receive: make(), qrScan: scan, github: false),
        )!;
        expect(bare.connect, isNull);
        expect(await bare.connected(), isFalse);
      },
    );

    test('🔴 운영 모드 = 화면 상태 없음 → 자동 매매(복구 화면과 같은 관례)', () async {
      final OperatorX1ReceiveScan s = operatorX1ReceiveScanOf(
        rt(
          receive: make(),
          qrScan: () async => const QrScanResult(QrScanStatus.ok, _payload),
        ),
      )!;
      await s.scanAndReceive();
      expect(bodies.single, (_payload, OperatingMode.autoTrade));
    });

    test('🔴 셸 슬롯 = 둘 다 있을 때만 스캔 칸 · 받기 준비 켬도 같은 조건', () {
      final OperatorRuntime both = rt(receive: make(), qrScan: scan);
      expect(
        operatorX1Slot(both)(X1SlotIds.ticketQrScan),
        isA<X1ReceiveScanField>(),
      );
      for (final OperatorRuntime r in <OperatorRuntime>[
        rt(receive: make()),
        rt(qrScan: scan),
      ]) {
        expect(
          (operatorX1Slot(r)(X1SlotIds.ticketQrScan) as SizedBox).key,
          const Key('x1-slot-absent'),
        );
      }
      bool flag(OperatorRuntime r) {
        final ProviderContainer c = ProviderContainer(
          overrides: <Override>[operatorRuntimeProvider.overrideWithValue(r)],
        );
        addTearDown(c.dispose);
        return c.read(operatorMigrationProvider).planReceiveScanSlot;
      }

      expect(flag(both), isTrue);
      expect(flag(rt(receive: make())), isFalse);
      expect(flag(rt(qrScan: scan)), isFalse);
    });
  });

  group('칸 위젯', () {
    Future<void> pump(WidgetTester t, OperatorX1ReceiveScan s) => t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: X1ReceiveScanField(
            scan: s,
            handoff: SecretHandoff(),
            janitor: ClipboardJanitor(),
            secure: SecureScreen((bool on) async {}),
          ),
        ),
      ),
    );

    testWidgets(
      '🔴 연결 없음 = 안내 + o_08 칸 + 연결 확인 → 통과 → 다시 판정 → 읽기 버튼 → 결과 한 줄',
      (WidgetTester t) async {
        bool linked = false;
        int scans = 0;
        final OperatorX1ReceiveScan s = OperatorX1ReceiveScan(
          receive: make(),
          scan: () async {
            scans++;
            return const QrScanResult(QrScanStatus.canceled);
          },
          operatingMode: () => OperatingMode.autoTrade,
          connected: () async => linked,
          connect: () async {
            linked = true;
            return (level: UiLevel.ok, text: '연결됨');
          },
        );
        await pump(t, s);
        await t.pump();
        expect(find.text(X1ScreenTexts.receiveGithubFirst), findsOneWidget);
        expect(find.byType(GithubArchiveConnectField), findsOneWidget);
        expect(find.byKey(const Key('x1-scan-read')), findsNothing);
        await t.tap(find.byKey(const Key('x1-scan-github-connect')));
        await t.pump();
        await t.pump();
        expect(find.byType(GithubArchiveConnectField), findsNothing);
        expect(find.text('연결됨'), findsOneWidget);
        await t.tap(find.byKey(const Key('x1-scan-read')));
        await t.pump();
        await t.pump();
        expect(scans, 1);
        expect(find.text(X1ScreenTexts.scanCanceled), findsOneWidget);
      },
    );

    testWidgets('연결 확인 실패 = 칸 그대로 · 결과 한 줄', (WidgetTester t) async {
      final OperatorX1ReceiveScan s = OperatorX1ReceiveScan(
        receive: make(),
        scan: () async => const QrScanResult(QrScanStatus.canceled),
        operatingMode: () => OperatingMode.autoTrade,
        connected: () async => false,
        connect: () async => (level: UiLevel.blocked, text: '공개 저장소'),
      );
      await pump(t, s);
      await t.pump();
      await t.tap(find.byKey(const Key('x1-scan-github-connect')));
      await t.pump();
      await t.pump();
      expect(find.byType(GithubArchiveConnectField), findsOneWidget);
      expect(find.text('공개 저장소'), findsOneWidget);
    });

    testWidgets('🔴 연결 판정이 던짐 = 연결 없음(읽기 버튼 0 · 연결 칸) · 입구 없음 = 안내만', (
      WidgetTester t,
    ) async {
      await pump(
        t,
        OperatorX1ReceiveScan(
          receive: make(),
          scan: () async => const QrScanResult(QrScanStatus.canceled),
          operatingMode: () => OperatingMode.autoTrade,
          connected: () async => throw StateError('읽기 실패'),
          connect: () async => (level: UiLevel.ok, text: '연결됨'),
        ),
      );
      await t.pump();
      expect(find.text(X1ScreenTexts.receiveGithubFirst), findsOneWidget);
      expect(find.byType(GithubArchiveConnectField), findsOneWidget);
      expect(find.byKey(const Key('x1-scan-read')), findsNothing);
      // 새 나무(같은 자리 위젯은 상태를 이어 써 판정을 다시 하지 않는다).
      await t.pumpWidget(const SizedBox.shrink());
      await pump(
        t,
        OperatorX1ReceiveScan(
          receive: make(),
          scan: () async => const QrScanResult(QrScanStatus.canceled),
          operatingMode: () => OperatingMode.autoTrade,
          connected: () async => throw StateError('읽기 실패'),
        ),
      );
      await t.pump();
      expect(find.text(X1ScreenTexts.receiveGithubFirst), findsOneWidget);
      expect(find.byType(GithubArchiveConnectField), findsNothing);
      expect(find.byKey(const Key('x1-scan-github-connect')), findsNothing);
      expect(find.byKey(const Key('x1-scan-read')), findsNothing);
    });

    testWidgets('🔴 연결 확인 누르는 동안 잠금(겹쳐 누름 = 한 번) · 끝나면 다시 판정', (
      WidgetTester t,
    ) async {
      final Completer<X1ScanOutcome> gate = Completer<X1ScanOutcome>();
      int connects = 0;
      await pump(
        t,
        OperatorX1ReceiveScan(
          receive: make(),
          scan: () async => const QrScanResult(QrScanStatus.canceled),
          operatingMode: () => OperatingMode.autoTrade,
          connected: () async => false,
          connect: () {
            connects++;
            return gate.future;
          },
        ),
      );
      await t.pump();
      await t.tap(find.byKey(const Key('x1-scan-github-connect')));
      await t.pump();
      expect(
        t
            .widget<FilledButton>(
              find.byKey(const Key('x1-scan-github-connect')),
            )
            .onPressed,
        isNull,
      );
      await t.tap(
        find.byKey(const Key('x1-scan-github-connect')),
        warnIfMissed: false,
      );
      gate.complete((level: UiLevel.blocked, text: '공개 저장소'));
      await t.pump();
      await t.pump();
      expect(connects, 1);
      expect(find.text('공개 저장소'), findsOneWidget);
      expect(
        t
            .widget<FilledButton>(
              find.byKey(const Key('x1-scan-github-connect')),
            )
            .onPressed,
        isNotNull,
      );
    });

    testWidgets('동작이 던져도 «끝나지 않음» 한 줄 · 잠금 풂(멈춘 버튼 0)', (WidgetTester t) async {
      await pump(
        t,
        OperatorX1ReceiveScan(
          receive: make(),
          scan: () async => const QrScanResult(QrScanStatus.canceled),
          operatingMode: () => OperatingMode.autoTrade,
          connected: () async => false,
          connect: () async => throw StateError('예상 밖'),
        ),
      );
      await t.pump();
      await t.tap(find.byKey(const Key('x1-scan-github-connect')));
      await t.pump();
      await t.pump();
      expect(find.text(X1ScreenTexts.receiveUnfinished), findsOneWidget);
      expect(
        t
            .widget<FilledButton>(
              find.byKey(const Key('x1-scan-github-connect')),
            )
            .onPressed,
        isNotNull,
      );
    });

    testWidgets('🔴 누르는 동안 잠금(겹쳐 누름 = 한 번) · 읽은 글자 = 화면 0 · 끝나면 잠금 풂', (
      WidgetTester t,
    ) async {
      final Completer<QrScanResult> gate = Completer<QrScanResult>();
      int scans = 0;
      final OperatorX1ReceiveScan s = OperatorX1ReceiveScan(
        receive: make(),
        scan: () {
          scans++;
          return gate.future;
        },
        operatingMode: () => OperatingMode.autoTrade,
        connected: () async => true,
      );
      await pump(t, s);
      await t.pump();
      await t.tap(find.byKey(const Key('x1-scan-read')));
      await t.pump();
      expect(
        t.widget<FilledButton>(find.byKey(const Key('x1-scan-read'))).onPressed,
        isNull,
      );
      await t.tap(find.byKey(const Key('x1-scan-read')), warnIfMissed: false);
      gate.complete(const QrScanResult(QrScanStatus.ok, _payload));
      await t.pump();
      await t.pump();
      expect(scans, 1);
      expect(find.textContaining('NONCE'), findsNothing);
      expect(
        t.widget<FilledButton>(find.byKey(const Key('x1-scan-read'))).onPressed,
        isNotNull,
      );
    });
  });
}
