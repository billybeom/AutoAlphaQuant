// 🆕 D9f2c — X1 옛 폰 계획 이전 4~9단계 재료 잇기 · 넘김 티켓 보관(설계 13 §8 R355 · 01 §8 미결 374 ⓐ ⓑ · 계약 v1.37 K324).
//
// 🔴 재료(`X1PlanPorts`): 백업 = `OperatorArchive.backupNow`(R353 · S09 «지금 백업»과 같은 인스턴스 · 일일 아카이브와 차례로) ·
//    원격 확인 = o_08 저장소(`GithubArchiveRemote` · 단계마다 새 HTTP · 끝나면 닫는다) · 키 삭제 = 이 폰 금고 · 은퇴 · 티켓 · 재발급 =
//    `SupabaseLeaseRpc.retire`(`device_retire`) · 서비스 종료 = 알람 비우기 + FGS 내리기(플랫폼 몫 [OperatorX1PlanPlatform]) ·
//    TTL = 운영 설정 `migration.ticket_ttl_minutes`(잠정 값 그대로 읽기만).
// 🔴 하나라도 없으면 재료 없음 → 부르지 않는다(쓰기 0 · 부르는 쪽 = «아직 열리지 않았다» 오류 · 지어내지 않는다).
//    원격 연결을 요구하는 것은 4단계뿐 — 6단계가 GitHub 토큰을 지운 뒤 5 · 6 · 7 · 8 · 9 · 재발급은 원격을 읽지 않는다(그 자리 =
//    부르면 던지는 빈 원천 [_NoArchiveRemote]).
// 🔴 티켓 = 프로세스 메모리 하나([held] — run id + 티켓) · 재발급 = 덮는다(새 논스 · 새 만료) · 원장 · 금고 · 로그 0 · 앱을 다시
//    열면 없다(화면 = 저널 칸으로 카드만 · QR 칸 = «QR 다시 받기»).
// 🔴 문 = core `kX1PlanOpenThrough` 그대로 — 🔴 이 카드에서 풀지 않는다(풀기 = 발주자 두 폰 실기기 시험 뒤 따로) · [openThrough] 를
//    넓히는 것은 시험뿐(진행기 문과 앱 문이 같은 값 — 두 겹).

import 'dart:async';
import 'dart:math' show Random;
import 'dart:typed_data' show Uint8List;

import 'package:core_engine/core_engine.dart'
    show
        PlanStep,
        SecretVault,
        TransferTicket,
        X1ScreenTexts,
        kX1PlanOpenThrough;
import 'package:data_sync/data_sync.dart'
    show
        ArchiveRemote,
        BackupNowResult,
        SqliteX1PlanStepper,
        X1PlanPorts,
        X1RetireCall;
import 'package:domain_contracts/domain_contracts.dart' show UiLevel;
import 'package:flutter/foundation.dart' show ValueNotifier, visibleForTesting;
import 'package:http/http.dart' as http;

import 'operator_archive.dart'
    show OperatorArchiveRemoteOf, operatorArchiveRemote;
import 'operator_runtime.dart';
import 'operator_view.dart';

/// 옛 폰 7 · 8 · 9단계 · 재발급의 플랫폼 몫(bootstrap 이 만든다 · 없음 = 기기 id 없음 · 플랫폼 밖 → 4단계부터 재료 없음).
class OperatorX1PlanPlatform {
  /// 만든다.
  const OperatorX1PlanPlatform({
    required this.retire,
    required this.stopService,
  });

  /// `device_retire`(운영 = `SupabaseLeaseRpc.retire`).
  final X1RetireCall retire;

  /// 8단계 — 알람 비우기 + FGS 내리기(엔진은 프로세스에 남는다 · 다시 열면 FGS 가 다시 뜬다 = 미결 414).
  final Future<void> Function() stopService;
}

/// 이 폰 메모리의 넘김 티켓(어느 이전 run 의 것인가).
typedef X1HeldTicket = ({String runId, TransferTicket ticket});

/// 넘김 QR 칸 동작 결과(글자 = 엔진).
typedef X1TicketOutcome = ({UiLevel level, String text});

/// 🆕 D9f2c — 옛 폰 4~9단계 재료 · 티켓 보관(프로세스에 하나).
class OperatorX1Plan {
  /// 만든다 — [backupNow] = `OperatorArchive.backupNow`(같은 인스턴스) · [remote] = 원격 원천(기본 = 운영 — o_08 이름 파일 + 금고
  /// 토큰) · [openThrough] = 열린 마지막 단계(🔴 시험만 넓힌다 · 운영 = core 문).
  OperatorX1Plan(
    this._rt, {
    required this._backupNow,
    OperatorArchiveRemoteOf? remote,
    this._http = http.Client.new,
    this._random,
    @visibleForTesting this.openThrough = kX1PlanOpenThrough,
  }) : _remote =
           remote ??
           operatorArchiveRemote(repo: _rt.githubArchiveRepo, vault: _rt.vault);

  final OperatorRuntime _rt;
  final Future<BackupNowResult> Function() _backupNow;
  final OperatorArchiveRemoteOf _remote;
  final http.Client Function() _http;
  final Random? _random;

  /// 열린 마지막 단계(운영 = core `kX1PlanOpenThrough`).
  final PlanStep openThrough;

  /// 🔴 넘김 티켓(메모리만 · 재발급 = 덮는다 · 없음 = null) — 화면이 이것을 듣고 다시 읽는다.
  final ValueNotifier<X1HeldTicket?> held = ValueNotifier<X1HeldTicket?>(null);

  /// [step] 을 진행할 수 있나(앱 문 = 진행기 문 — 같은 [openThrough]).
  bool open(PlanStep step) => step.index <= openThrough.index;

  /// 진행기 하나(화면 상태 원장 · 문 = [openThrough] · 재료 = [ports]).
  SqliteX1PlanStepper stepper(
    OperatorView v,
    String deviceId, {
    X1PlanPorts? ports,
  }) => SqliteX1PlanStepper(
    v.db,
    deviceId: deviceId,
    runMode: v.flags.runMode,
    trusted: _rt.trusted,
    clock: _rt.clock,
    watchdog: _rt.watchdogRemote,
    ports: ports,
    openThrough: openThrough,
  );

  /// 4~9단계 하나 — 재료 없음 = null(진행기를 부르지 않는다 · 쓰기 0) · 통과 = (code: null) · 거부 = (code: 그 코드) ·
  /// 9단계 통과 = 티켓을 [held] 에 둔다.
  Future<({String? code})?> step(
    OperatorView v,
    String deviceId,
    String runId,
    PlanStep step,
  ) => _withPorts<({String? code})>(step, (X1PlanPorts ports) async {
    final SqliteX1PlanStepper s = stepper(v, deviceId, ports: ports);
    final String? code = await s.step(
      runId,
      step,
      operatingMode: v.flags.operatingMode,
    );
    if (code == null && step == PlanStep.ticketIssued) _hold(runId, s.ticket);
    return (code: code);
  });

  /// 🆕 넘김 QR 다시 받기 — 이 기기의 마지막 이전이 끝났을 때만(같은 `device_retire` · 새 논스 · 저널 쓰기 0) · 통과 = [held] 를
  /// 덮는다 · 🔴 던지지 않는다(글자 = 엔진).
  Future<X1TicketOutcome> reissue() async {
    try {
      final OperatorView? v = _rt.view.value;
      final String? device = _rt.deviceId;
      if (v == null || device == null || !open(PlanStep.ticketIssued)) {
        return _unfinished;
      }
      final String? runId = stepper(v, device).latestRunId();
      if (runId == null) return _unfinished;
      final ({String? code})? r = await _withPorts<({String? code})>(
        PlanStep.ticketIssued,
        (X1PlanPorts ports) async {
          final SqliteX1PlanStepper s = stepper(v, device, ports: ports);
          final String? code = await s.reissueTicket(runId);
          if (code == null) _hold(runId, s.ticket);
          return (code: code);
        },
      );
      if (r == null) return _unfinished;
      final String? code = r.code;
      if (code != null) {
        return (level: UiLevel.blocked, text: X1ScreenTexts.rejected(code));
      }
      return (level: UiLevel.ok, text: X1ScreenTexts.ticketReissued);
    } on Object {
      return _unfinished;
    }
  }

  static const X1TicketOutcome _unfinished = (
    level: UiLevel.blocked,
    text: X1ScreenTexts.ticketReissueUnfinished,
  );

  void _hold(String runId, TransferTicket? t) {
    if (t != null) held.value = (runId: runId, ticket: t);
  }

  // 재료를 모아 [body] 를 한 번 돌린다 — 하나라도 없으면 null(부르지 않음) · HTTP = 끝나면 닫는다.
  Future<T?> _withPorts<T>(
    PlanStep step,
    Future<T> Function(X1PlanPorts ports) body,
  ) async {
    final OperatorX1PlanPlatform? platform = _rt.x1PlanPlatform;
    final SecretVault? vault = _rt.vault;
    final int? ttl = _rt.operations?.ticketTtlMinutes;
    if (platform == null || vault == null || ttl == null || ttl < 1) {
      return null;
    }
    final http.Client client = _http();
    try {
      ArchiveRemote? remote = await _remote(client);
      if (remote == null) {
        if (step == PlanStep.backupChecksum) return null;
        remote = const _NoArchiveRemote();
      }
      return await body(
        X1PlanPorts(
          backupNow: _backupNow,
          remote: remote,
          vault: vault,
          retire: platform.retire,
          stopService: platform.stopService,
          ticketTtlMinutes: ttl,
          random: _random,
        ),
      );
    } finally {
      client.close();
    }
  }

  /// 끝(프로세스가 내려갈 때).
  void dispose() => held.dispose();
}

/// 원격 연결이 없을 때(6단계가 토큰을 지운 뒤)의 자리 — 🔴 4단계 밖에서는 부르지 않는다 · 부르면 던진다(지어내지 않는다).
class _NoArchiveRemote implements ArchiveRemote {
  const _NoArchiveRemote();

  static Never _none() =>
      throw StateError('X1: 원격 저장소 연결이 없다(4단계 밖에서 원격을 읽지 않는다)');

  @override
  Future<Uint8List?> read(String path) async => _none();

  @override
  Future<List<String>> list(String dir) async => _none();

  @override
  Future<void> commit(
    Map<String, Uint8List> files, {
    required String message,
  }) async => _none();
}
