// 🆕 R446(01 §8 미결 579 · 13 §8 R431 OD3 · OD4 · 08M 그림 10-3 · SPEC 04 §3-1) — 멈춤 표시(`RESUME_INCOMPLETE`)가 서 있는 동안
// 다음 재개 회차가 앞 회차의 모드를 이어받는 규칙.
//
// 🔴 공백은 «평가가 성공한 마지막 날»부터 센다 — 멈춘 날 저녁 평가가 성공하면 이튿날 공백은 0 이다. 그 공백만 보고 모드를 정하면
//    안전 정지가 하룻밤 사이에 저절로 풀린다(미결 579 가 그 결함). 그래서 멈춤이 풀릴 때까지는 앞 회차보다 가벼워지지 않는다.
// 🔴 안전 정지를 푸는 길 = 사람의 확인 하나 · 확인 뒤에도 평상이 아니라 보수로 잇는다(묵은 월말 계획은 다음 정기 회차로).

import 'package:domain_contracts/domain_contracts.dart'
    show ResumeMode, ResumeReleaseResultCodes;

import 'resume_judge.dart' show ResumePreconditions;

/// 다음 회차의 모드 — [measured] = 오늘 잰 공백의 모드(`resumeModeOf`) · [held] = 앞 회차의 모드 · [heldFinished] = 그 회차가 끝났나 ·
/// [sameDay] = 그 회차가 오늘 것인가 · [released] = 사람이 그 안전 정지를 확인했나.
///
/// 안전 정지 = 확인 전 그대로 · 확인 뒤 보수 / 관찰 = 끝난 하루 뒤 보수 · 그날 안과 끊긴 회차는 아직 관찰 / 보수 = 보수 /
/// 평상 = 오늘 잰 대로. 오늘 잰 모드가 더 무거우면 그쪽.
ResumeMode resumeCarriedModeOf({
  required ResumeMode measured,
  required ResumeMode held,
  required bool heldFinished,
  required bool sameDay,
  required bool released,
}) {
  final ResumeMode floor = switch (held) {
    ResumeMode.normal => ResumeMode.normal,
    ResumeMode.conservative => ResumeMode.conservative,
    ResumeMode.recoveryDry =>
      heldFinished && !sameDay
          ? ResumeMode.conservative
          : ResumeMode.recoveryDry,
    ResumeMode.recoveryFull =>
      released ? ResumeMode.conservative : ResumeMode.recoveryFull,
  };
  return _weight(measured) > _weight(floor) ? measured : floor;
}

/// 안전 정지 확인을 지금 받을 수 없는 까닭 — null = 받을 수 있다(화면 단추 · 쓰기가 같은 판정을 쓴다).
///
/// [stopped] = `RESUME_INCOMPLETE` 활성 · [mode] · [finished] = 가장 최근 회차(없으면 null · false) · [released] = 그 회차를 이미 확인했나 ·
/// 나머지 까닭 = 멈춤 사유 글자 그대로(대사 → 결과 모르는 주문 → 처리 중 주문).
String? resumeReleaseRejectCode({
  required bool stopped,
  required ResumeMode? mode,
  required bool finished,
  required bool released,
  required ResumePreconditions preconditions,
}) {
  if (!stopped || mode != ResumeMode.recoveryFull || !finished) {
    return ResumeReleaseResultCodes.notStopped;
  }
  if (released) return ResumeReleaseResultCodes.already;
  return preconditions.failureCode;
}

int _weight(ResumeMode m) => switch (m) {
  ResumeMode.normal => 0,
  ResumeMode.conservative => 1,
  ResumeMode.recoveryDry => 2,
  ResumeMode.recoveryFull => 3,
};
