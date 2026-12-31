// 운영 상태 원천 operator 판(E11p3d-2 · 설계 13 §8 R109 · 06 M1-12 · 앱 04 §7 `W-01`).
//
// 🔴 감시 보드 = 엔진 로컬 판정(잡 표 × `job_run` · 마지막 회차) + 바깥 대조(healthchecks 체크 목록) → `buildWatchdogBoard`.
//    바깥을 못 읽으면(키 없음 · 네트워크) 행은 로컬 그대로 · 머리 문구만 «바깥을 읽지 못했습니다»(R45).
// 🔴 다시 낸다 = 들을 때 · `job_run` 이 바뀔 때(같은 연결) · 1분마다(유예가 지나 «대기 → 실패»로 넘어가는 것) · 화면 상태가 바뀔 때.
//    바깥 목록은 5분 동안 다시 묻지 않는다(호출 아끼기).
// 🔴 화면 상태가 없으면(온보딩 전) 체크도 없다 — 빈 보드(«등록된 워치독 체크가 아직 없습니다»).
// 🔵 진단 = 원장 진단 원천(E13c2) · 연결 · 기기 접근 · 백업 · 연간 = 원천 없음(R109 — 지어내지 않는다).
// 🆕 E11q-c2(R201) — 백업(S09) = 엔진 `backupVmOf`(사실 = `OperatorBackup` · 화면 원장 · 백업 폴더 · 아카이브 체크포인트 — E11n 전 없음).
// 🆕 E11p3d-5h(R146) — 기기 · 접근(S06) = 엔진 `deviceAccessVmOf` · 사실 = 이 기기 id(실행 묶음 · R142) · 화면 상태 원장의 리스 판정
//    (🆕 리뷰 3차 C-3 · 01 §8 미결 236 ⓒ · R267 — `SqliteLeaseGate.recorded` = 주문을 막는 그 판정의 «기록된 사실» 판 · 원격 RPC 0 ·
//    원장 쓰기 0 · 전에는 `check()` 가 원격 성공을 `sync_state` 에 적어 이 감시를 다시 울려 lease_renew 를 끝없이 불렀다) ·
//    다시 냄 = 들을 때 · 1분 · 리스 표(`sync_state`) · 화면 상태 변경(새 원장으로 감시를 옮긴다) ·
//    바뀐 값만 · 화면 상태 없음 · 기기 id 없음 = 오류(지어내지 않는다).
//    🆕 미결 342 ⓑ(설계 13 §8 R358) — QR 카드 = 페어링 처리기([pairing] · 없음 = 카드 부재)의 메모리 티켓 만료 + 지금(신뢰 시각 · 모르면 이
//    폰 시각 — 가리기만) → 엔진 `pairingTicketCardOf` · 다시 냄 += 티켓이 바뀔 때(발급 · 만료 · 버림 — 처리기 타이머가 만료 순간에 버린다).
// 🆕 E11p3d-5f(R140) — 연결(S07) = 엔진 `connectionsVmOf` · 사실 = 키 검증 기록(S02 와 같은 원천) · healthchecks 목록(감시 보드와
//    같은 5분 캐시 · 키 없음 = «연결 안 됨» · 그 밖 실패 = «읽지 못했습니다») · 링크 = 셸 레지스트리에 본문이 있을 때만([hasBody]) ·
//    다시 냄 = 들을 때 · 1분 · sim 진척 표(키 검증) · 화면 상태 변경 · 바뀐 값만.
//    🆕 R423(미결 551) — 실전 = 실전 키 세 벌(S02 와 같은 사실 · 화면 원장의 `credential_registry` 도 따라간다) · 원격 사본 · 기록 저장소 =
//    온보딩 확인 기록(sim 진척 o_07 · o_08) + 이 폰의 저장 여부(금고 · 저장소 이름 파일 — 값은 넘기지 않는다 · 바깥 요청 0 ·
//    금고를 못 열면 그 오류 그대로 · R262).
// 🆕 E11p3d-2c(R136) — 기기 리스크(H-03) = 플랫폼 측정(`OperatorRuntime.deviceProbe`) → 엔진 `deviceRiskVmOf` ·
//    들을 때 · [riskTick] 마다 다시 잰다 · 바뀐 값만 · 측정 실패 = 오류 한 번(다음 주기에 다시 잰다) · 측정기 없음(플랫폼 밖) = 원천 없음.
// 🆕 미결 423(설계 13 §8 R363) — S06 조회 전용 기기 행 = 페어링 처리기가 쥔 마지막 목록(원격 읽기 · 주기 · 캐시 = 처리기 ·
//    🔴 VM 은 기다리지 않고 쓰기 0 — `sync_state` 를 건드리면 이 스트림이 다시 울린다 · R267) · 다시 냄 += 목록이 보이게 바뀔 때.
// 🆕 미결 449 ⓑ(설계 13 §8 R380) — 다음 알람이 걸리지 않았으면 감시 보드 맨 앞에 까닭과 할 일(`OperatorRuntime.alarms` · 못 정한 작업 이름) ·
//    거래일 달력이 끝나도 보드가 던지지 않는다(그 잡 이름을 같은 행에 더한다) · 다시 냄 += 알람의 탈이 바뀔 때.

import 'dart:async';

import 'package:core_engine/core_engine.dart'
    show
        AnnualReviewIndexFacts,
        ConnectionsFacts,
        DeviceAccessFacts,
        DevicePairingFacts,
        DeviceRiskFacts,
        HealthchecksReach,
        LeaseVerdict,
        LinkCheckFacts,
        LiveCredentialFacts,
        RemoteCheck,
        SecretId,
        SecretVault,
        WatchdogRemote,
        annualReviewIndexVmOf,
        backupVmOf,
        connectionsVmOf,
        deviceAccessVmOf,
        deviceRiskVmOf,
        kstDateText,
        ledgerCheckModeOf,
        watchdogCheckPrefix;
import 'package:data_sync/data_sync.dart'
    show
        GithubArchiveRemote,
        HealthchecksError,
        HealthchecksErrorKind,
        LedgerDiagnosticsSource,
        OnboardingProgressRecord,
        SqliteCredentialRegistry,
        SqliteJobRunLog,
        SqliteOnboardingProgressStore,
        SupabaseSecretIds,
        ViewerDevice,
        maintenancePauseExpectedOf,
        modeStartedAtUtc,
        watchLedgerQuery;
import 'package:domain_contracts/domain_contracts.dart'
    show
        AnnualReviewIndexVm,
        BackupVm,
        ConnectionsVm,
        DeviceAccessVm,
        DeviceRiskVm,
        DiagnosticsVm,
        FeatureFlags,
        OpsStatusRepository,
        RunMode,
        TradeDate,
        WatchdogBoardVm;
import 'package:flutter/foundation.dart' show Listenable;
import 'package:trading_runtime/trading_runtime.dart'
    show
        AlarmTrouble,
        WatchdogBoardInput,
        alarmBoardRowsFor,
        buildWatchdogBoard,
        kstDateOf,
        watchdogBoardInputsFor;

import '../engine/lease_wiring.dart' show operatorLeaseGate;
import 'operator_backup.dart';
import 'operator_pairing.dart'
    show OperatorPairing, OperatorViewerList, operatorPairingNowUtc;
import 'operator_runtime.dart';
import 'operator_settings_repository.dart';
import 'operator_view.dart';

bool _noBody(String _) => false;

/// 운영 상태 원천(operator).
class OperatorOpsStatusRepository implements OpsStatusRepository {
  /// 만든다 — [tick] = 시간만 흐를 때 다시 내는 주기 · [remoteTtl] = 바깥 목록 재사용 시간 · [riskTick] = 기기 다시 재는 주기.
  OperatorOpsStatusRepository(
    this._rt, {
    this.tick = const Duration(minutes: 1),
    this.remoteTtl = const Duration(minutes: 5),
    this.riskTick = const Duration(minutes: 5),
    this.hasBody = _noBody,
    this.backup,
    this.pairing,
  });

  final OperatorRuntime _rt;

  /// 🆕 미결 342 ⓑ(R358) — S06 QR 카드 원천(셸 `operatorPairingProvider` 와 같은 인스턴스 · 없음 = 카드 부재).
  final OperatorPairing? pairing;

  /// 🆕 E11q-c2(R201) — M9 S09 백업(없음 = 원천 없음 · 시험 · 화면 없는 조립).
  final OperatorBackup? backup;

  /// 다시 내는 주기.
  final Duration tick;

  /// 바깥 목록 재사용 시간.
  final Duration remoteTtl;

  /// 🆕 R136 — 기기 다시 재는 주기(측정 = 채널 한 번 · 가볍다).
  final Duration riskTick;

  /// 🆕 R140 — 라우트 본문 유무(없으면 연결 행에 링크를 싣지 않는다).
  final bool Function(String route) hasBody;

  List<RemoteCheck>? _remote;
  DateTime? _remoteAt;
  Object? _remoteError;

  /// 읽을 때의 모드 접두(화면 상태 없음 = null).
  String? _remotePrefix;

  /// 🔴 바깥 체크 목록(없음 · 실패 = null — 보드가 «읽지 못했습니다»).
  Future<List<RemoteCheck>?> _remoteChecks(DateTime now) async {
    final WatchdogRemote? r = _rt.watchdogRemote;
    if (r == null) return null;
    // 🆕 R468(미결 672 ⓑ) — 모드가 바뀌면 옛 목록을 버린다: 확정 직후 모의 때 목록으로 «지금 모드의 감시 항목이 없다»고 하지 않게.
    final FeatureFlags? f = _rt.view.value?.flags;
    final String? prefix = f == null
        ? null
        : watchdogCheckPrefix(f.runMode, f.operatingMode);
    final DateTime? at = _remoteAt;
    if (at != null &&
        prefix == _remotePrefix &&
        now.difference(at) < remoteTtl) {
      return _remote;
    }
    List<RemoteCheck>? got;
    Object? error;
    try {
      got = await r.checks();
    } on Object catch (e) {
      got = null;
      error = e;
    }
    _remote = got;
    _remoteError = error;
    _remoteAt = now;
    _remotePrefix = prefix;
    return got;
  }

  /// 🆕 R140 — healthchecks 에 닿았나(클라이언트 없음 · 읽기 키 없음 = 연결 전 · 그 밖 실패 = 읽지 못함).
  Future<(HealthchecksReach, List<RemoteCheck>)> _reach(DateTime now) async {
    if (_rt.watchdogRemote == null) {
      return (HealthchecksReach.notSet, const <RemoteCheck>[]);
    }
    final List<RemoteCheck>? got = await _remoteChecks(now);
    if (got != null) return (HealthchecksReach.read, got);
    final Object? e = _remoteError;
    return e is HealthchecksError && e.kind == HealthchecksErrorKind.missingKey
        ? (HealthchecksReach.notSet, const <RemoteCheck>[])
        : (HealthchecksReach.unreadable, const <RemoteCheck>[]);
  }

  /// 🆕 R423(미결 551) — 온보딩 연결 단계 [step] 의 마지막 확인 기록 + 이 폰의 저장 여부.
  LinkCheckFacts _link(
    String step, {
    required bool stored,
    bool signedOut = false,
  }) {
    final SqliteOnboardingProgressStore store = SqliteOnboardingProgressStore(
      _rt.files.sim,
      clock: _rt.clock,
    );
    final OnboardingProgressRecord? last = store.lastRecord(step);
    return LinkCheckFacts(
      stored: stored,
      signedOut: signedOut,
      lastState: last?.state,
      lastAtUtc: last?.updatedAtUtc,
      lastFailureCode: last?.failureReasonCode,
      validUntilUtc: store.facts()[step]?.verifiedUntil,
    );
  }

  /// 금고에 이 칸들이 모두 있나(값은 버린다 · 금고 없는 조립 = 아니오 · 못 엶 = 던진다).
  Future<bool> _stored(List<SecretId> ids) async {
    final SecretVault? vault = _rt.vault;
    if (vault == null) return false;
    for (final SecretId id in ids) {
      if (await vault.read(id) == null) return false;
    }
    return true;
  }

  /// 🆕 R140 — 지금 연결 화면(화면 상태 없음 = 모의로 본다 — 키 목록과 같은 축).
  Future<ConnectionsVm> connections() async {
    final DateTime now = _rt.clock.nowUtc();
    final OperatorSettingsRepository keys = OperatorSettingsRepository(_rt);
    final OperatorView? v = _rt.view.value;
    final RunMode run = v?.flags.runMode ?? RunMode.simInternal;
    final (HealthchecksReach reach, List<RemoteCheck> checks) = await _reach(
      now,
    );
    // 🆕 R491(미결 743) — 연결 값은 있는데 로그인만 없음(비밀번호 변경 · 로그아웃 뒤) = 할 일이 다르다.
    final bool linked = await _stored(<SecretId>[
      SupabaseSecretIds.projectUrl,
      SupabaseSecretIds.publishableKey,
    ]);
    final bool signedIn =
        linked && await _stored(<SecretId>[SupabaseSecretIds.refreshToken]);
    return connectionsVmOf(
      ConnectionsFacts(
        runMode: run,
        operatingMode: v?.flags.operatingMode,
        kis: await keys.paperFacts(),
        live: run == RunMode.live
            ? await keys.liveFacts()
            : const <LiveCredentialFacts>[],
        supabase: _link(
          'o_07',
          stored: signedIn,
          signedOut: linked && !signedIn,
        ),
        github: _link(
          'o_08',
          stored:
              await _stored(<SecretId>[GithubArchiveRemote.tokenId]) &&
              await _rt.githubArchiveRepo?.read() != null,
        ),
        healthchecks: reach,
        checks: checks,
        maintenanceOpen: v != null && maintenancePauseExpectedOf(v.db),
        hasBody: hasBody,
      ),
      nowUtc: now,
    );
  }

  bool _holiday(TradeDate today) {
    try {
      return !_rt.calendars.kr.isSession(today);
    } on StateError {
      return false;
    }
  }

  /// 지금 보드.
  Future<WatchdogBoardVm> board() async {
    final DateTime now = _rt.clock.nowUtc();
    final OperatorView? v = _rt.view.value;
    final List<RemoteCheck>? remote = await _remoteChecks(now);
    final bool holiday = _holiday(kstDateOf(now));
    final AlarmTrouble alarms = _rt.alarms.value;
    if (v == null) {
      // 🆕 미결 449(R380) — 호스트가 서지 못한 프로세스는 깨어남이 없어 화면 상태도 없다: 상시 알림이 여기로 보내므로 까닭은 보인다.
      return buildWatchdogBoard(
        rows: const [],
        alarmRows: alarmBoardRowsFor(alarms),
        nowUtc: now,
        holiday: holiday,
        remote: remote,
      );
    }
    final SqliteJobRunLog log = SqliteJobRunLog(v.db);
    final List<String> unplanned = <String>[...alarms.unplanned];
    final List<WatchdogBoardInput> rows = watchdogBoardInputsFor(
      run: v.flags.runMode,
      op: v.flags.operatingMode,
      calendars: _rt.calendars,
      nowUtc: now,
      entriesOf: log.entriesOf,
      notBeforeUtc: modeStartedAtUtc(v.db),
      onUnplannable: unplanned.add,
    );
    return buildWatchdogBoard(
      rows: rows,
      alarmRows: alarmBoardRowsFor(
        AlarmTrouble(notSet: alarms.notSet, unplanned: unplanned),
      ),
      nowUtc: now,
      holiday: holiday,
      remote: remote,
    );
  }

  @override
  Stream<WatchdogBoardVm> watchWatchdog() {
    late final StreamController<WatchdogBoardVm> c;
    StreamSubscription<String>? dbSub;
    Timer? timer;
    bool busy = false;
    bool again = false;

    Future<void> emit() async {
      if (busy) {
        again = true;
        return;
      }
      busy = true;
      try {
        do {
          again = false;
          final WatchdogBoardVm vm = await board();
          if (!c.isClosed) c.add(vm);
        } while (again);
      } on Object catch (e, st) {
        if (!c.isClosed) c.addError(e, st);
      } finally {
        busy = false;
      }
    }

    void watchDb() {
      unawaited(dbSub?.cancel());
      final OperatorView? v = _rt.view.value;
      dbSub = v == null
          ? null
          : watchLedgerQuery<String>(
              v.db,
              const <String>{'job_run'},
              // 바뀐 값만 내보내는 감시라 «job_run 지문»(행 수 · 마지막 끝 시각)을 읽는다.
              () {
                final r = v.db
                    .select(
                      'SELECT COUNT(*) AS n, MAX(finished_at) AS f FROM job_run',
                    )
                    .first;
                return '${r['n']}|${r['f']}';
              },
            ).skip(1).listen((_) => unawaited(emit()));
    }

    void onView() {
      watchDb();
      unawaited(emit());
    }

    void onAlarms() => unawaited(emit());

    c = StreamController<WatchdogBoardVm>(
      onListen: () {
        watchDb();
        _rt.view.addListener(onView);
        _rt.alarms.addListener(onAlarms);
        timer = Timer.periodic(tick, (_) => unawaited(emit()));
        unawaited(emit());
      },
      onCancel: () async {
        _rt.view.removeListener(onView);
        _rt.alarms.removeListener(onAlarms);
        timer?.cancel();
        await dbSub?.cancel();
        await c.close();
      },
    );
    return c.stream;
  }

  @override
  Stream<DiagnosticsVm> watchDiagnostics() {
    final OperatorView? v = _rt.view.value;
    if (v == null) {
      return Stream<DiagnosticsVm>.error(StateError('진단: 화면 상태 없음(온보딩 전)'));
    }
    return LedgerDiagnosticsSource(
      v.db,
      clock: _rt.clock,
      operatingMode: () {
        final OperatorView now = _rt.view.value ?? v;
        return ledgerCheckModeOf(now.flags.runMode, now.flags.operatingMode);
      },
    ).watchDiagnostics();
  }

  static Stream<T> _none<T>(String what) =>
      Stream<T>.error(UnsupportedError('$what: 원천 없음(R109)'));

  /// 🆕 R140 — S07 연결 · 🆕 R423 화면 원장의 실전 키 조회 검증 기록도 따라간다.
  @override
  Stream<ConnectionsVm> watchConnections() => _followView(
    connections,
    SqliteCredentialRegistry.watchedTables,
    simTables: const <String>{'onboarding_progress'},
  );

  /// 🆕 R146 — 지금 기기 화면(화면 상태 없음 · 기기 id 없음 = 오류).
  Future<DeviceAccessVm> deviceAccess() async {
    final OperatorView? v = _rt.view.value;
    if (v == null) {
      throw StateError('기기: 화면 상태 없음(온보딩 전)');
    }
    final String? id = _rt.deviceId;
    if (id == null) {
      throw StateError('기기: 기기 id 없음');
    }
    // 🆕 R229 — 주문을 막는 그 판정(원격 = live · simBroker) · 🆕 리뷰 3차 C-3(미결 236 ⓒ · R267) — 화면은 기록된 사실만 읽는다
    //    (원격 RPC · 쓰기 0 — 원격 판정 · 갱신은 주문 직전 잡이 한다 · 마지막 원격 성공이 T 안 = 유효 · 그 밖 = 확인 대기).
    final LeaseVerdict lease = operatorLeaseGate(
      v.db,
      mode: v.flags.runMode,
      clock: _rt.clock,
      remote: _rt.leaseRemote,
    ).recorded();
    // 🆕 R358 — 만료가 지난 티켓은 여기서도 버린다(처리기 타이머가 늦어도 카드는 지금 닫힌다).
    final OperatorPairing? p = pairing;
    DevicePairingFacts? card;
    if (p != null) {
      final DateTime now = operatorPairingNowUtc(_rt);
      card = DevicePairingFacts(
        nowUtc: now,
        ticketExpiresAtUtc: p.liveAt(now)?.expiresAtUtc,
        // 🆕 미결 438 ⓑ(R368) — 방금 이 QR 로 연결됨(원래 만료까지만 머리 한 줄 · 가리기 = 엔진).
        claimedUntilUtc: p.claimed.value?.untilUtc,
      );
      // 🆕 미결 423(R363) — 조회 기기 목록 = 처리기가 쥔 마지막 목록 · 원격 읽기는 처리기 몫(🔴 여기서 기다리지 않는다 · 쓰기 0 ·
      //    처음 한 번만 시작 — 다시 읽기 = 처리기 계기).
      unawaited(p.ensureViewers());
    }
    final OperatorViewerList? list = p?.viewers.value;
    return deviceAccessVmOf(
      DeviceAccessFacts(
        deviceId: id,
        runMode: v.flags.runMode,
        lease: lease,
        hasBody: hasBody,
        pairing: card,
        viewers: p == null
            ? null
            : (
                rows: list?.rows
                    ?.map(
                      (ViewerDevice d) => (
                        deviceId: d.deviceId,
                        label: d.label,
                        status: d.status,
                        pairedAtUtc: d.pairedAtUtc,
                        lastSeenAtUtc: d.lastSeenAtUtc,
                      ),
                    )
                    .toList(),
                readAtUtc: list?.readAtUtc,
                failure: list?.failure,
              ),
      ),
      nowUtc: _rt.clock.nowUtc(),
    );
  }

  /// 🆕 R146 — S06 기기 · 접근 · 🆕 R358 티켓이 바뀌면(발급 · 만료 · 버림) 다시 낸다 · 🆕 R363 조회 기기 목록이 바뀌어도 · 🆕 R368 연결 결과가 생기거나 걷혀도.
  /// 🆕 미결 436(R376 · 01 §63 K513) — 앞 목록 읽기가 실패였으면 다시 듣는 것이 «다시 읽기»다: 첫 값은 그 읽기가 끝난 뒤(그 사이 화면은
  /// 앞 값을 쥐고 버튼을 막는다 · 시간 제한 = 원격 읽기의 것) · 다른 계기(목록 · 티켓 · 장부 · [tick])는 기다리지 않는다.
  @override
  Stream<DeviceAccessVm> watchDeviceAccess() {
    final OperatorPairing? p = pairing;
    bool first = true;
    return _followView(
      () async {
        if (first) {
          first = false;
          await p?.retryViewers();
        }
        return deviceAccess();
      },
      const <String>{'sync_state'},
      also: p == null
          ? null
          : Listenable.merge(<Listenable>[p.ticket, p.viewers, p.claimed]),
    );
  }

  /// 읽기 하나를 따라간다 — 들을 때 · [tick] · 화면 상태 원장의 [tables](화면 상태가 바뀌면 새 원장으로 옮긴다) ·
  /// 화면 상태 변경 · 🆕 R201 [also](장부 밖 계기 — 백업 폴더) · 🆕 R423 [simTables](온보딩 진척 = 늘 sim 파일) · 바뀐 값만 ·
  /// 읽기 실패 = 오류 한 번(다음 계기에 다시 읽는다).
  Stream<T> _followView<T>(
    Future<T> Function() read,
    Set<String> tables, {
    Set<String> simTables = const <String>{},
    Listenable? also,
  }) {
    late final StreamController<T> c;
    StreamSubscription<Object>? ledger;
    StreamSubscription<Object>? sim;
    Timer? timer;
    T? last;
    bool has = false;

    Future<void> refresh() async {
      try {
        final T v = await read();
        if (c.isClosed || (has && v == last)) return;
        has = true;
        last = v;
        c.add(v);
      } on Object catch (e, st) {
        if (!c.isClosed) c.addError(e, st);
      }
    }

    void followLedger() {
      unawaited(ledger?.cancel());
      ledger = null;
      final OperatorView? v = _rt.view.value;
      if (v == null) return;
      // 값 = 매번 새 표지 — 표가 바뀔 때마다 한 번(«바뀐 값만» 감시라 같은 값을 내지 않게).
      ledger = watchLedgerQuery<Object>(
        v.db,
        tables,
        Object.new,
      ).skip(1).listen((_) => unawaited(refresh()));
    }

    void onView() {
      followLedger();
      unawaited(refresh());
    }

    void onAlso() => unawaited(refresh());

    c = StreamController<T>(
      onListen: () {
        if (simTables.isNotEmpty) {
          sim = watchLedgerQuery<Object>(
            _rt.files.sim,
            simTables,
            Object.new,
          ).skip(1).listen((_) => unawaited(refresh()));
        }
        followLedger();
        _rt.view.addListener(onView);
        also?.addListener(onAlso);
        timer = Timer.periodic(tick, (_) => unawaited(refresh()));
        unawaited(refresh());
      },
      onCancel: () async {
        _rt.view.removeListener(onView);
        also?.removeListener(onAlso);
        timer?.cancel();
        await sim?.cancel();
        await ledger?.cancel();
        await c.close();
      },
    );
    return c.stream;
  }

  /// 🆕 E11q-c2(R201) — M9 S09 백업·복원(엔진 `backupVmOf` · 사실 = 화면 원장 · 백업 폴더 · 아카이브 체크포인트) ·
  /// 다시 냄 = 들을 때 · [tick](나이) · 스탬프 · 리스 표 · 화면 상태 변경 · 백업을 만들 때 · 바뀐 값만 · 화면 상태 없음 = 오류.
  @override
  Stream<BackupVm> watchBackup() {
    final OperatorBackup? b = backup;
    if (b == null) return _none('watchBackup');
    return _followView(
      () async => backupVmOf(b.facts(hasBody: hasBody)),
      const <String>{'ledger_daily_hash', 'ledger_repair', 'sync_state'},
      also: b.revision,
    );
  }

  /// 🆕 E11p4l(R168) — M9 S12 연간 리뷰 목차(엔진 `annualReviewIndexVmOf` · 창 = 신뢰 시각 한국 12월 · 목차 = 등록된 화면만 ·
  /// 운영 시작 해 = 온보딩 확정 시각 · 시간만 흘러도 [tick] 마다 다시 낸다 · 같은 값 = 다시 내지 않음).
  @override
  Stream<AnnualReviewIndexVm> watchAnnualReview() {
    late final StreamController<AnnualReviewIndexVm> c;
    Timer? timer;
    AnnualReviewIndexVm? last;

    void emit() {
      try {
        final AnnualReviewIndexVm v = annualReviewIndexVmOf(
          AnnualReviewIndexFacts(
            trustedNowUtc: _rt.trusted.trustedNowUtc(),
            firstOperatingYear: operatorFirstOperatingYear(_rt),
            hasBody: hasBody,
            nowUtc: _rt.clock.nowUtc(),
          ),
        );
        if (c.isClosed || v == last) return;
        last = v;
        c.add(v);
      } on Object catch (e, st) {
        if (!c.isClosed) c.addError(e, st);
      }
    }

    c = StreamController<AnnualReviewIndexVm>(
      onListen: () {
        timer = Timer.periodic(tick, (_) => emit());
        emit();
      },
      onCancel: () async {
        timer?.cancel();
        await c.close();
      },
    );
    return c.stream;
  }

  /// 🆕 R136 — H-03 기기 리스크(화면 상태와 무관 — 온보딩 전에도 잰다).
  @override
  Stream<DeviceRiskVm> watchDeviceRisk() {
    final Future<DeviceRiskFacts> Function()? probe = _rt.deviceProbe;
    if (probe == null) return _none('watchDeviceRisk');
    late final StreamController<DeviceRiskVm> c;
    Timer? timer;
    DeviceRiskVm? last;

    Future<void> measure() async {
      try {
        final DeviceRiskVm v = deviceRiskVmOf(
          await probe(),
          nowUtc: _rt.clock.nowUtc(),
        );
        if (c.isClosed || v == last) return;
        last = v;
        c.add(v);
      } on Object catch (e, st) {
        if (!c.isClosed) c.addError(e, st);
      }
    }

    c = StreamController<DeviceRiskVm>(
      onListen: () {
        timer = Timer.periodic(riskTick, (_) => unawaited(measure()));
        unawaited(measure());
      },
      onCancel: () async {
        timer?.cancel();
        await c.close();
      },
    );
    return c.stream;
  }
}

/// 운영을 시작한 해(한국 · `onboarding_choice.committed_at` · 없으면 null = 엔진이 첫 해로 본다) —
/// S12 목차 · 🆕 E11q-q5a M7 `S7-7` 연간 리뷰가 같은 원천(목차가 말한 해 = 본문의 해).
int? operatorFirstOperatingYear(OperatorRuntime rt) {
  final Object? at = rt.files.sim
      .select('SELECT committed_at FROM onboarding_choice WHERE id = 1')
      .firstOrNull?['committed_at'];
  final DateTime? t = at is String ? DateTime.tryParse(at) : null;
  return t == null ? null : int.parse(kstDateText(t.toUtc()).substring(0, 4));
}
