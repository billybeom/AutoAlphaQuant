// 🆕 D9e2 — 옛 폰 계획 이전 4~9단계 바깥 재료 · 거부 코드(설계 13 §8 R340 · 01 §8 미결 228 ⓒ · 계약 v1.37 K324 · SPEC v2.45 04 §3-1 ②).
//
// 🔴 운영 앱이 잇는다(D9f — 풀기와 한꺼번에) · 지금 부르는 곳 0. 진행기(`SqliteX1PlanStepper`)는 4단계부터 이 재료 없이는 들어가지 않는다.
// 🔴 키 삭제가 남기는 금고 이름 = Supabase 셋(주소 · 공개 키 · 새로고침 토큰) — 7 «RETIRED 서명» · 9 티켓 · 끝난 뒤 재발급이 같은
//    `device_retire` 를 부른다(K324 «재발급 = 같은 RPC 재호출»). 그 밖 전부(증권 앱키 · 감시 핑 키 · 아카이브 토큰 · 회전 대기 값)는 지운다.
// 🔴 새 코드 넷 = data_sync 상수 · 계약 등재 · 화면 글자 = 계약 창(01 §8 미결 354 · D9 코드와 함께) · 그 전 글자 = 엔진 기본 «진행하지 않았습니다».

import 'dart:math' show Random;

import 'package:core_engine/core_engine.dart' show SecretId, SecretVault;

import '../jobs/archive_remote_sync_job.dart' show BackupNowResult;
import '../supabase/supabase_lease.dart' show LeaseRpcResult;
import '../supabase/supabase_server_time.dart' show SupabaseSecretIds;
import 'ledger_backup_remote.dart' show ArchiveRemote;

/// 🆕 `device_retire` 부르기(운영 = `SupabaseLeaseRpc.retire` · 시험 = 가짜).
typedef X1RetireCall = Future<LeaseRpcResult> Function({
  required String deviceId,
  required int epoch,
  required String ticketNonceHash,
  required int ticketTtlMinutes,
});

/// 🆕 4~9단계 거부 코드(data_sync · 계약 등재 = 01 §8 미결 354).
abstract final class X1PlanStepCodes {
  /// 4단계 — 바깥 올리기 전송 실패 · 원격 확인 읽기 실패(지점은 이 폰에 남는다 · 다시).
  static const String backupPushFailed = 'X1_BACKUP_PUSH_FAILED';

  /// 4단계 — 이번 지점이 원격에 없다(올리기가 건너뛰었거나 미뤘다 · 스냅숏 거부 코드가 없을 때).
  static const String backupNotUploaded = 'X1_BACKUP_NOT_UPLOADED';

  /// 4단계 — 원격 지점이 이 폰 지점과 다르다(매니페스트 · 바이트 sha · 원격 체크포인트 머리 중 하나).
  static const String backupNotConfirmed = 'X1_BACKUP_NOT_CONFIRMED';

  /// 7 · 9단계 · 재발급 — 서버에 `device_retire` 가 없다(HTTP 404 = 발주자 이주 SQL 전 · 01 §8 미결 371) · 은퇴 0 · 붙인 뒤 다시.
  static const String retireNotMigrated = 'X1_RETIRE_NOT_MIGRATED';

  /// 전량.
  static const Set<String> values = <String>{
    backupPushFailed,
    backupNotUploaded,
    backupNotConfirmed,
    retireNotMigrated,
  };
}

/// 🔴 키 삭제(6단계)가 남기는 금고 이름 — Supabase 셋(은퇴 · 티켓 · 재발급이 쓴다).
Set<SecretId> get kX1KeepSecretIds => <SecretId>{
  SupabaseSecretIds.projectUrl,
  SupabaseSecretIds.publishableKey,
  SupabaseSecretIds.refreshToken,
};

/// 🆕 옛 폰 4~9단계 바깥 재료.
class X1PlanPorts {
  /// 만든다 — [ticketTtlMinutes] = 운영 설정 `migration.ticket_ttl_minutes`(잠정 값 · 1 미만 = [ArgumentError]) ·
  /// [random] = 논스 난수(기본 = `Random.secure()`).
  X1PlanPorts({
    required this.backupNow,
    required this.remote,
    required this.vault,
    required this.retire,
    required this.stopService,
    required int ticketTtlMinutes,
    Random? random,
  }) : ticketTtlMinutes = ticketTtlMinutes < 1
           ? throw ArgumentError.value(
               ticketTtlMinutes,
               'ticketTtlMinutes',
               '1 이상',
             )
           : ticketTtlMinutes,
       random = random ?? Random.secure();

  /// 4단계 — 이 폰에 지점을 만들고 곧바로 비공개 아카이브 저장소에 싣는다(`ArchiveRemoteSyncJob.backupNow` 를 묶은 것).
  final Future<BackupNowResult> Function() backupNow;

  /// 4단계 원격 확인 — 같은 비공개 아카이브 저장소(읽기만).
  final ArchiveRemote remote;

  /// 6단계 키 삭제 — 이 폰 금고.
  final SecretVault vault;

  /// 7 · 9단계 · 재발급 — `device_retire`.
  final X1RetireCall retire;

  /// 8단계 — 엔진 서비스 종료(앞 서비스 · 일 · 감시 핑).
  final Future<void> Function() stopService;

  /// 넘김 티켓 TTL(분).
  final int ticketTtlMinutes;

  /// 논스 난수.
  final Random random;
}
