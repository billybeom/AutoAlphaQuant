// E11p3d-5f — M9 `S07` 연결 관리 VM 짓기(설계 13 §8 R140 · 앱 05 S07 · 01 §27 K-n · K-r).
//
// 🔴 글자 = 엔진(표본 `m9/connections*` · `m8/incident_token_expired` 꼴) — 화면은 세지도 · 고르지도 않는다.
// 🔴 행 = 원천이 있는 연결만 · 차례 = 증권사 → Supabase → GitHub → 생존 신호(표본 `incident_token_expired` 차례).
//    · 알림 채널(텔레그램 · 카카오톡) = 엔진에 바깥 채널이 없다 → 행 부재(받을 채널 «정확히 1 선택»을 지어낼 수 없다).
//    · 구글 캘린더 = `calendarEnabled == false` 면 행 0(계약 머리 글).
// 🔴 버튼(연결 테스트 · 지금 동기화) = operator 동작 구현 전 → 빈 목록(누르면 실패하는 버튼을 만들지 않는다).
// 🆕 R423(미결 551) — 증권사 = 모의면 모의 키 · 실전이면 실전 키 세 벌을 한 줄로(대상은 한 화면에 하나 · 나쁜 것이 먼저) ·
//    Supabase · GitHub = 온보딩의 연결 확인 기록(o_07 · o_08) + 이 폰의 저장 여부 — 말하는 것은 «그때 확인 통과» 까지다(지금 바깥을
//    부르지 않는다) · 한 번도 연결하지 않음 = 전처럼 «연결 안 됨» INFO(모의 체험에는 필요 없다 — 경보로 만들지 않는다).
// 🆕 R468(미결 672 ⓑ) — 생존 신호 = 지금 모드의 체크만 센다(멈춰 둔 옛 모드 체크가 «정상» 수를 부풀리지 않게) · 멈춘 체크가 하나라도
//    있으면 정상이 아니다(WATCH) — 다만 일부러 멈춘 것(점검 창 · 온보딩 시험 체크)은 경보로 만들지 않는다.

import 'package:domain_contracts/domain_contracts.dart'
    show
        AppRoutes,
        AsOf,
        AsOfSource,
        ConnectionRow,
        ConnectionTargetCodes,
        ConnectionsVm,
        OperatingMode,
        RunMode,
        RunModeIsSim,
        StepState,
        TradeDate,
        UiLevel;

import '../onboarding/credential_list.dart'
    show
        LiveCredentialFacts,
        LiveCredentialStatus,
        LiveCredentialTexts,
        PaperCredentialFacts;
import '../onboarding/onboarding_steps.dart' show onboardingStepLink;
import 'ledger_views.dart' show kstDateText;
import 'watchdog_ports.dart'
    show
        PauseReason,
        RemoteCheck,
        RemoteCheckStatus,
        pausePermitted,
        watchdogCheckPrefix,
        watchdogPrefixOf;

/// 연결 화면 신선도(표본 93600초 = 26시간).
const Duration kConnectionsStaleAfter = Duration(hours: 26);

/// 연결 상태 코드(표본 사전 · 🔴 화면 미참조).
abstract final class ConnectionStatusCodes {
  /// 정상.
  static const String ok = 'OK';

  /// 연결 전.
  static const String notSet = 'NOT_SET';

  /// 실패(검증 거절 · 신호 끊김).
  static const String failed = 'FAILED';

  /// 검증 기록 없음.
  static const String unverified = 'UNVERIFIED';

  /// 바깥을 읽지 못함.
  static const String unreadable = 'UNREADABLE';

  /// 체크 없음.
  static const String noChecks = 'NO_CHECKS';

  /// 유예 안(늦음).
  static const String late = 'LATE';

  /// 첫 신호 대기.
  static const String waiting = 'WAITING';

  /// 🆕 R468 — 감시가 멈춰 있음(일시정지).
  static const String paused = 'PAUSED';

  /// 🆕 R468 — 이 앱이 모르는 상태.
  static const String stateUnknown = 'STATE_UNKNOWN';
}

/// healthchecks 에 닿았나.
enum HealthchecksReach {
  /// 연결 전(클라이언트 없음 · 읽기 키 없음).
  notSet,

  /// 읽지 못함(네트워크 · 응답 이상).
  unreadable,

  /// 읽음.
  read,
}

/// 🆕 R423 — 원격 사본 · 기록 저장소 연결의 사실(온보딩 확인 기록 + 이 폰의 저장 여부 · 값 0).
class LinkCheckFacts {
  /// 사실을 만든다.
  const LinkCheckFacts({
    required this.stored,
    this.signedOut = false,
    this.lastState,
    this.lastAtUtc,
    this.lastFailureCode,
    this.validUntilUtc,
  });

  /// 연결에 쓰는 값이 이 폰에 모두 저장돼 있나.
  final bool stored;

  /// 🆕 R491 — 연결 값(주소 · 공개 키)은 있는데 로그인만 없나([stored] = false 의 한 갈래 · 할 일 = 다시 로그인).
  final bool signedOut;

  /// 마지막 확인 결과(기록 없음 = null).
  final StepState? lastState;

  /// 마지막 확인 시각.
  final DateTime? lastAtUtc;

  /// 마지막 거절 코드.
  final String? lastFailureCode;

  /// 접근 토큰 만료(없음 = null).
  final DateTime? validUntilUtc;
}

/// 연결 화면 사실.
class ConnectionsFacts {
  /// 사실을 만든다.
  const ConnectionsFacts({
    required this.runMode,
    required this.kis,
    required this.healthchecks,
    required this.hasBody,
    this.checks = const <RemoteCheck>[],
    this.operatingMode,
    this.live = const <LiveCredentialFacts>[],
    this.supabase = const LinkCheckFacts(stored: false),
    this.github = const LinkCheckFacts(stored: false),
    this.maintenanceOpen = false,
  });

  /// 지금 실행 모드.
  final RunMode runMode;

  /// 지금 운영 방식(모름 = null).
  final OperatingMode? operatingMode;

  /// 모의 키(모의 실행의 증권사 줄).
  final PaperCredentialFacts kis;

  /// 🆕 R423 — 실전 키 세트마다 하나(실전의 증권사 줄).
  final List<LiveCredentialFacts> live;

  /// 🆕 R423 — 원격 사본(Supabase).
  final LinkCheckFacts supabase;

  /// 🆕 R423 — 기록 저장소(GitHub).
  final LinkCheckFacts github;

  /// healthchecks 에 닿았나.
  final HealthchecksReach healthchecks;

  /// 읽은 체크([healthchecks] == read 일 때만).
  final List<RemoteCheck> checks;

  /// 🆕 R468 — 감시를 일부러 멈춰 둔 점검 창이 열려 있나(넘김 · 재개 실패가 난 창 = 거짓 — 더는 «잠깐»이 아니다).
  final bool maintenanceOpen;

  /// 조립 앱에 이 라우트의 본문이 있나(없으면 링크를 싣지 않는다).
  final bool Function(String route) hasBody;
}

String _two(int n) => n.toString().padLeft(2, '0');

String _kstShort(DateTime utc) {
  final DateTime k = utc.toUtc().add(const Duration(hours: 9));
  return '${_two(k.month)}-${_two(k.day)} ${_two(k.hour)}:${_two(k.minute)}';
}

/// «방금» · «n분 전» · «n시간 전» · «n일 전»(미래 시각 = «방금»).
String connectionAgoText(DateTime atUtc, DateTime nowUtc) {
  final Duration d = nowUtc.toUtc().difference(atUtc.toUtc());
  if (d.inMinutes < 1) return '방금';
  if (d.inHours < 1) return '${d.inMinutes}분 전';
  if (d.inDays < 1) return '${d.inHours}시간 전';
  return '${d.inDays}일 전';
}

/// 증권사 연결 행(모의) — 키 검증 기록(S02 와 같은 원천).
ConnectionRow connectionKisRowOf(
  PaperCredentialFacts k, {
  required RunMode runMode,
  String? route,
}) {
  final DateTime? at = k.lastAtUtc;
  final bool failed = k.lastState == StepState.failed;
  final bool ok = k.stored && k.lastState == StepState.verified;
  final String code;
  final String status;
  final String lastOk;
  final UiLevel level;
  String? detail;
  if (failed) {
    code = ConnectionStatusCodes.failed;
    status = '검증 실패';
    lastOk = '최근 성공 기록 없음';
    level = UiLevel.act;
    detail = at == null
        ? null
        : '${_kstShort(at)} 키가 거절됨(${k.lastFailureCode ?? '코드 없음'})';
  } else if (ok) {
    code = ConnectionStatusCodes.ok;
    status = '정상';
    lastOk = at == null ? '검증 시각 모름' : '${_kstShort(at)} 검증 통과';
    level = UiLevel.ok;
  } else if (k.stored) {
    code = ConnectionStatusCodes.unverified;
    status = '검증 기록 없음';
    lastOk = '검증한 적 없음';
    level = UiLevel.watch;
  } else {
    code = ConnectionStatusCodes.notSet;
    status = '연결 안 됨';
    lastOk = '연결한 적 없음';
    // 모의 실행에는 모의 키가 필수 — 실전에서는 선택(S02 «필수/선택»과 같은 축).
    level = runMode.isSim ? UiLevel.act : UiLevel.info;
  }
  return ConnectionRow(
    target: ConnectionTargetCodes.brokerKis,
    label: '증권사 연결(모의투자)',
    statusCode: code,
    statusLabel: status,
    lastOkText: lastOk,
    detailLine: detail,
    level: level,
    route: route,
  );
}

/// 🆕 R423 — 증권사 연결 행(실전) — 실전 키 세트 전부를 한 줄로: 거절 → 미등록 → 기록 없음 → 모두 통과 차례로 나쁜 것을 말한다 ·
/// 모두 통과의 시각 = 가장 오래된 확인(하나라도 시각을 모르면 «검증 시각 모름»).
ConnectionRow connectionLiveKisRowOf(
  List<LiveCredentialFacts> live, {
  OperatingMode? operatingMode,
  String? route,
}) {
  List<LiveCredentialFacts> of(LiveCredentialStatus s) =>
      live.where((LiveCredentialFacts f) => f.status == s).toList();
  String names(List<LiveCredentialFacts> l) => l
      .map((LiveCredentialFacts f) => LiveCredentialTexts.kindLabel(f.kind))
      .join(', ');
  final List<LiveCredentialFacts> rejected = of(LiveCredentialStatus.rejected);
  final List<LiveCredentialFacts> missing = of(
    LiveCredentialStatus.notRegistered,
  );
  final List<LiveCredentialFacts> unverified = of(
    LiveCredentialStatus.unverified,
  );
  final List<LiveCredentialFacts> verified = of(LiveCredentialStatus.verified);
  final String passed = '실전 키 ${live.length}벌 중 ${verified.length}벌 검증 통과';
  ConnectionRow row(
    String code,
    String status,
    String lastOk,
    UiLevel level,
    String detail,
  ) => ConnectionRow(
    target: ConnectionTargetCodes.brokerKis,
    label: '증권사 연결(실전)',
    statusCode: code,
    statusLabel: status,
    lastOkText: lastOk,
    detailLine: detail,
    level: level,
    route: route,
  );
  if (rejected.isNotEmpty) {
    return row(
      ConnectionStatusCodes.failed,
      '검증 실패',
      passed,
      UiLevel.act,
      rejected
          .map((LiveCredentialFacts f) {
            final DateTime? at = f.record?.lastVerifiedAtUtc;
            final String name = LiveCredentialTexts.kindLabel(f.kind);
            return at == null
                ? '$name: 키가 거절됨'
                : '$name: ${_kstShort(at)} 키가 거절됨';
          })
          .join(', '),
    );
  }
  final bool none = missing.length == live.length;
  if (none || missing.isNotEmpty) {
    return row(
      ConnectionStatusCodes.notSet,
      none ? '연결 안 됨' : '일부 미등록',
      none ? '이 폰에 실전 키 없음' : passed,
      // 투자 안내 = 주문 권한 키가 없어도 된다(S02 «선택»과 같은 축).
      operatingMode == OperatingMode.advisory ? UiLevel.info : UiLevel.act,
      none ? '«증권사 키» 화면에서 실전 키를 먼저 등록하세요' : '아직 등록하지 않은 키: ${names(missing)}',
    );
  }
  if (unverified.isNotEmpty) {
    return row(
      ConnectionStatusCodes.unverified,
      '검증 기록 없음',
      passed,
      UiLevel.watch,
      '검증 기록이 없는 키: ${names(unverified)}',
    );
  }
  DateTime? oldest;
  bool unknownAt = false;
  for (final LiveCredentialFacts f in verified) {
    final DateTime? at = f.record?.lastVerifiedAtUtc;
    if (at == null) {
      unknownAt = true;
    } else if (oldest == null || at.isBefore(oldest)) {
      oldest = at;
    }
  }
  return row(
    ConnectionStatusCodes.ok,
    '정상',
    oldest == null || unknownAt ? '검증 시각 모름' : '${_kstShort(oldest)} 검증 통과',
    UiLevel.ok,
    '실전 키 ${live.length}벌이 모두 검증을 통과했습니다. 표시한 시각은 그중 가장 오래된 검증 시각입니다',
  );
}

/// 🆕 R423 — 원격 사본 · 기록 저장소 행([neverDetail] = 한 번도 연결하지 않았을 때의 한 줄 · 🆕 R491 [route] = 그 연결을 다시 하는
/// 단계 화면 — 상태와 무관하게 늘 연다: 끊기기 전에 미리 바꾸는 것도 이 줄에서 한다).
ConnectionRow connectionLinkRowOf(
  LinkCheckFacts f, {
  required String target,
  required String label,
  required String neverDetail,
  required DateTime nowUtc,
  String? route,
}) {
  final DateTime? at = f.lastAtUtc;
  final DateTime? until = f.validUntilUtc;
  final String when = at == null ? '' : '${_kstShort(at)} ';
  ConnectionRow row(
    String code,
    String status,
    String lastOk,
    UiLevel level, [
    String? detail,
  ]) => ConnectionRow(
    target: target,
    label: label,
    statusCode: code,
    statusLabel: status,
    lastOkText: lastOk,
    detailLine: detail,
    level: level,
    route: route,
  );
  const String never = '확인에 성공한 기록 없음';
  final String confirmed = at == null ? '확인 시각 모름' : '$when확인됨';
  // 🆕 R491(미결 743) — 로그인이 풀리면 운영 권한을 받지 못해 주문이 멈춘다: 저장 값이 없는 것과 할 일이 다르다.
  if (f.signedOut && f.lastState != StepState.failed) {
    final bool once =
        f.lastState == StepState.verified || f.lastState == StepState.expired;
    return row(
      ConnectionStatusCodes.notSet,
      '로그인 풀림',
      once ? confirmed : never,
      UiLevel.act,
      '이 폰의 로그인이 풀렸습니다. 다시 로그인하세요',
    );
  }
  switch (f.lastState) {
    case StepState.failed:
      return row(
        ConnectionStatusCodes.failed,
        '확인 실패',
        never,
        UiLevel.act,
        '$when거절됨(${f.lastFailureCode ?? '코드 없음'})',
      );
    case StepState.verified || StepState.expired:
      if (!f.stored) {
        return row(
          ConnectionStatusCodes.notSet,
          '연결 안 됨',
          confirmed,
          UiLevel.watch,
          '이 폰에 저장된 연결 정보가 없습니다',
        );
      }
      final String? detail = until == null
          ? null
          : '토큰 만료일 ${kstDateText(until)}';
      final bool expired =
          f.lastState == StepState.expired ||
          (until != null && !nowUtc.toUtc().isBefore(until.toUtc()));
      return expired
          ? row(
              ConnectionStatusCodes.failed,
              '토큰 만료',
              confirmed,
              UiLevel.act,
              detail,
            )
          : row(ConnectionStatusCodes.ok, '연결됨', confirmed, UiLevel.ok, detail);
    case StepState.inProgress:
      return row(
        ConnectionStatusCodes.unverified,
        '확인 전',
        never,
        UiLevel.watch,
      );
    case StepState.notStarted || null:
      return f.stored
          ? row(ConnectionStatusCodes.unverified, '확인 전', never, UiLevel.watch)
          : row(
              ConnectionStatusCodes.notSet,
              '연결 안 됨',
              '연결한 적 없음',
              UiLevel.info,
              neverDetail,
            );
  }
}

/// 🆕 R468 — 생존 신호 줄이 세는 체크 — 지금 모드([prefix] · 모르면 거르지 않는다)의 것 ∖ 멈춰 둔 온보딩 시험 체크(신호를 받은 뒤
/// 늘 멈춰 둔다 = 감시가 아니다 · 🔴 멈추지 않은 시험 체크는 센다 — 끊기면 실제로 알림이 온다).
List<RemoteCheck> _watchedChecksOf(
  List<RemoteCheck> checks, {
  required String? prefix,
}) => <RemoteCheck>[
  for (final RemoteCheck c in checks)
    if ((prefix == null || watchdogPrefixOf(c.slug) == prefix) &&
        !(c.status == RemoteCheckStatus.paused &&
            pausePermitted(c.slug, PauseReason.onboardingTest)))
      c,
];

/// 생존 신호 행 — 바깥 체크 목록 요약(목록 = `W-01`).
///
/// 🆕 R468 — [all] 가운데 [prefix](지금 모드 접두)의 체크만 센다 · 차례 = 끊김 → 늦음 → 멈춤 → 모르는 상태 → 점검 창의 멈춤 →
/// 첫 신호 전 → 정상 · [maintenanceOpen] = 일부러 멈춘 점검 창이 열려 있음(그때의 멈춤 = INFO).
ConnectionRow connectionHealthchecksRowOf(
  HealthchecksReach reach,
  List<RemoteCheck> all, {
  required DateTime nowUtc,
  String? prefix,
  bool maintenanceOpen = false,
  String? route,
}) {
  final List<RemoteCheck> checks = _watchedChecksOf(all, prefix: prefix);
  const String label = '생존 신호(healthchecks)';
  ConnectionRow row(
    String code,
    String status,
    String lastOk,
    UiLevel level,
    String? detail,
  ) => ConnectionRow(
    target: ConnectionTargetCodes.healthchecks,
    label: label,
    statusCode: code,
    statusLabel: status,
    lastOkText: lastOk,
    detailLine: detail,
    level: level,
    route: route,
  );
  switch (reach) {
    case HealthchecksReach.notSet:
      return row(
        ConnectionStatusCodes.notSet,
        '연결 안 됨',
        '연결한 적 없음',
        UiLevel.info,
        '읽기 키를 넣으면 체크 상태를 여기서 봅니다',
      );
    case HealthchecksReach.unreadable:
      return row(
        ConnectionStatusCodes.unreadable,
        '읽지 못했습니다',
        '확인할 수 없음',
        UiLevel.watch,
        '네트워크나 읽기 키를 확인하세요',
      );
    case HealthchecksReach.read:
      break;
  }
  if (checks.isEmpty) {
    return row(
      ConnectionStatusCodes.noChecks,
      '체크 없음',
      '받은 적 없음',
      UiLevel.watch,
      all.isEmpty
          ? 'healthchecks.io에 감시 항목을 아직 만들지 않았습니다'
          : 'healthchecks.io에 지금 모드의 감시 항목이 없습니다',
    );
  }
  int count(RemoteCheckStatus s) =>
      checks.where((RemoteCheck c) => c.status == s).length;
  final int down = count(RemoteCheckStatus.down);
  final int grace = count(RemoteCheckStatus.grace);
  final int fresh = count(RemoteCheckStatus.fresh);
  final int unknown = count(RemoteCheckStatus.unknown);
  final int paused = count(RemoteCheckStatus.paused);
  final int n = checks.length;
  // 더 무거운 말이 앞설 때도 멈춘 수는 그 줄에 남긴다.
  final String andPaused = paused > 0 ? ' · $paused개 멈춤' : '';
  DateTime? last;
  for (final RemoteCheck c in checks) {
    final DateTime? p = c.lastPingUtc;
    if (p != null && (last == null || p.isAfter(last))) last = p;
  }
  final String ago = last == null
      ? '받은 적 없음'
      : '${connectionAgoText(last, nowUtc)}에 ${down > 0 ? '마지막 수신' : '수신'}';
  if (down > 0) {
    return row(
      ConnectionStatusCodes.failed,
      '신호 끊김',
      ago,
      UiLevel.blocked,
      '감시 항목 $n개 중 $down개 신호 끊김$andPaused',
    );
  }
  if (grace > 0) {
    return row(
      ConnectionStatusCodes.late,
      '늦음',
      ago,
      UiLevel.watch,
      '감시 항목 $n개 중 $grace개 기다리는 중$andPaused',
    );
  }
  if (paused > 0 && !maintenanceOpen) {
    return row(
      ConnectionStatusCodes.paused,
      paused == n ? '감시 멈춤' : '일부 멈춤',
      ago,
      UiLevel.watch,
      '감시 항목 $n개 중 $paused개 멈춤: 감시하던 작업이 멈춰도 알림이 오지 않습니다',
    );
  }
  if (unknown > 0) {
    // 🔴 «첫 신호 전»으로 세지 않는다 — 저절로 풀린다는 보장이 없다.
    return row(
      ConnectionStatusCodes.stateUnknown,
      '상태를 읽지 못함',
      ago,
      UiLevel.watch,
      '감시 항목 $n개 중 $unknown개의 상태를 이 앱에서는 알 수 없습니다. healthchecks.io에서 확인하세요',
    );
  }
  if (paused > 0) {
    // 점검 창이 일부러 멈췄다 — 창이 끝나면 다시 켜진다(안 켜지면 창이 «넘김» · «재개 실패»가 되어 위로 간다).
    return row(
      ConnectionStatusCodes.paused,
      '유지보수로 일시정지',
      ago,
      UiLevel.info,
      '유지보수 시간이 끝나면 다시 봅니다',
    );
  }
  if (fresh > 0) {
    // 첫 잡이 돌면 저절로 풀린다 — 사람이 고칠 것이 없어 경보로 만들지 않는다.
    return row(
      ConnectionStatusCodes.waiting,
      '첫 신호 대기',
      ago,
      UiLevel.info,
      '체크 $n개 중 $fresh개 첫 신호 전',
    );
  }
  return row(ConnectionStatusCodes.ok, '정상', ago, UiLevel.ok, '체크 $n개 모두 정상');
}

/// 🔴 `S07` 연결 관리.
ConnectionsVm connectionsVmOf(ConnectionsFacts f, {required DateTime nowUtc}) {
  String? link(String route) => f.hasBody(route) ? route : null;
  // 🆕 R491(미결 743) — 처음 설정의 그 단계 화면(본문 = 단계 하나의 화면 · 여는 길 = 단계 id 를 채운 것).
  String? step(String stepId) =>
      f.hasBody(AppRoutes.onboardingStep) ? onboardingStepLink(stepId) : null;
  final DateTime k = nowUtc.toUtc().add(const Duration(hours: 9));
  final OperatingMode? op = f.operatingMode;
  return ConnectionsVm(
    rows: <ConnectionRow>[
      if (f.runMode == RunMode.live)
        connectionLiveKisRowOf(
          f.live,
          operatingMode: f.operatingMode,
          route: link(AppRoutes.settingsCredentials),
        )
      else
        connectionKisRowOf(
          f.kis,
          runMode: f.runMode,
          route: link(AppRoutes.settingsCredentials),
        ),
      connectionLinkRowOf(
        f.supabase,
        target: ConnectionTargetCodes.supabase,
        label: '원격 사본(Supabase)',
        neverDetail: '프로젝트 연결 전입니다. 실전 투자 전에 필요합니다(운영 권한 · 조회용 사본)',
        nowUtc: nowUtc,
        route: step('o_07'),
      ),
      connectionLinkRowOf(
        f.github,
        target: ConnectionTargetCodes.githubArchive,
        label: '기록 저장소(GitHub)',
        neverDetail: '기록 저장소 · 접근 토큰 등록 전',
        nowUtc: nowUtc,
        route: step('o_08'),
      ),
      connectionHealthchecksRowOf(
        f.healthchecks,
        f.checks,
        nowUtc: nowUtc,
        prefix: op == null ? null : watchdogCheckPrefix(f.runMode, op),
        maintenanceOpen: f.maintenanceOpen,
        route: link(AppRoutes.opsWatchdog),
      ),
    ],
    asOf: AsOf(
      observedAt: nowUtc.toUtc(),
      tradeDate: TradeDate(kstDateText(nowUtc)),
      source: AsOfSource.localSqlite,
      staleAfter: kConnectionsStaleAfter,
      label: '연결 기준 ${kstDateText(nowUtc)} ${_two(k.hour)}:${_two(k.minute)}',
    ),
  );
}
