// 🆕 E11q-b1a — M5-1 킬스위치 화면 원천(operator · 설계 13 §8 R178 · 01 §34 K146).
//
// 🔴 셈 · 문장 = 엔진(`killSwitchScreenVmOf`) · 여기는 원장 원문만 모은다: 킬스위치 상태 행(`kill_switch_state`) ·
//    지금 발동 뒤의 마지막 취소 보고(`kill_switch_event` CANCEL_REPORT 요약 — 금액 0).
// 🔴 시각 = 신뢰 시각(해제 시각 줄 · 모르면 엔진이 «셀 수 없습니다»라 말한다) · 관측 시각 = 기기 시계.

import 'dart:convert';

import 'package:core_engine/core_engine.dart'
    show
        KillActivationReplay,
        KillReasonKind,
        KillScope,
        KillSwitchRecord,
        ResumeChecklist,
        TrustedClock,
        killResumeGateVmOf,
        killSwitchActive,
        killSwitchScreenVmOf;
import 'package:domain_contracts/domain_contracts.dart'
    show Clock, DecisionJournalKinds, KillResumeGateVm, KillSwitchScreenVm;
import 'package:sqlite3/sqlite3.dart';

import 'kill_switch_store.dart' show lastKillCancelReport, readKillSwitchRecord;

/// M5-1 한 화면 읽기(동기 — 화면 흐름이 원장 변경 · 주기마다 다시 부른다).
class SqliteKillSwitchScreenSource {
  /// 만든다 — [canRecord] = 발동 뒤 기록 쓰기 창구가 있나(폰 · 이 기기 id) · [hasBody] = 조립 앱 등록 화면.
  SqliteKillSwitchScreenSource(
    this._db, {
    required this._clock,
    required this._trusted,
    required this._canRecord,
    required this._hasBody,
  });

  final Database _db;
  final Clock _clock;
  final TrustedClock _trusted;
  final bool _canRecord;
  final bool Function(String route) _hasBody;

  /// 다시 낼 표.
  static const Set<String> watchedTables = <String>{
    'kill_switch_state',
    'kill_switch_event',
    'decision_journal',
  };

  /// M5-1 VM.
  KillSwitchScreenVm screen() {
    final KillSwitchRecord r = readKillSwitchRecord(_db);
    return killSwitchScreenVmOf(
      record: r,
      trustedNowUtc: _trusted.trustedNowUtc(),
      nowUtc: _clock.nowUtc(),
      cancel: lastKillCancelReport(_db, r),
      canRecord: _canRecord,
      hasBody: _hasBody,
    );
  }
}

/// 🆕 E11q-b1b — M5-2 재개 게이트 VM — [checklist] = 지금 초안(구현이 든다).
extension KillResumeGateSource on SqliteKillSwitchScreenSource {
  /// M5-2 VM.
  KillResumeGateVm gate(ResumeChecklist checklist) {
    final KillSwitchRecord r = readKillSwitchRecord(_db);
    return killResumeGateVmOf(
      record: r,
      trustedNowUtc: _trusted.trustedNowUtc(),
      nowUtc: _clock.nowUtc(),
      replay: lastKillActivationReplay(_db, r),
      checklist: checklist,
    );
  }
}

/// 지금 발동 뒤의 마지막 발동 뒤 기록 원문(`decision_journal` KILL_SWITCH_CHECKLIST · 꺼짐 · 없음 = null).
KillActivationReplay? lastKillActivationReplay(
  Database db,
  KillSwitchRecord r,
) {
  final DateTime? at = r.activatedAtUtc;
  if (at == null || !killSwitchActive(r)) return null;
  DateTime? best;
  String? json;
  for (final Row row in db.select(
    'SELECT created_at, signal_value FROM decision_journal WHERE kind = ?',
    <Object?>[DecisionJournalKinds.killSwitchChecklist],
  )) {
    final DateTime t = DateTime.parse(row['created_at'] as String).toUtc();
    if (t.isBefore(at)) continue;
    if (best == null || !t.isBefore(best)) {
      best = t;
      json = row['signal_value'] as String?;
    }
  }
  if (json == null) return null;
  final Map<String, Object?> j = jsonDecode(json) as Map<String, Object?>;
  return KillActivationReplay(
    ruleAction: j['rule_action']! as String,
    reasonKind: KillReasonKind.values.byName(j['reason']! as String),
    emotion: j['emotion'] as String?,
    intensity: (j['intensity'] as num?)?.toInt(),
    sleepHours: (j['sleep_hours'] as num?)?.toDouble(),
    scenario: j['scenario'] as String?,
    resumeCondition: j['resume_condition']! as String,
    scope: KillScope.values.byName(j['scope']! as String),
  );
}
