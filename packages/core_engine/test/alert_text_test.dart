// E13h2 — 알림 문구 사전 · AckState 글자 · 인박스 · 센터 · 상세 VM(설계 13 §8 R69).
//
// 🔵 잡는 것: ① 사전 = 등급 표의 코드 31 그대로(🆕 E14b 재개 3) · 빈 글자 0 · 링크 = AppRoutes 상수 · 픽스처 글자(그대로 쓴 9코드)
//    ② 모르는 코드 = 오류 ③ AckState 갈래(사다리 없는 알림 = null · 확인 · 0 · 1 · 2단) · 픽스처 글자
//    ④ 고정 = 미확인 P0(나이 무관) + 기간 안 확인 P0 · 차례 ⑤ 섹션 = 한국 날 · 오늘 머리 · P1 펼침 · P2 접힘 · 접힘 머리 ·
//    7일 경계 ⑥ 빈 문장 · P0만 ⑦ 인박스 차례 · min ⑧ 상세 있음 · 모르는 id · 기간 밖 ⑨ 행 글자.
import 'dart:convert';
import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:domain_contracts/domain_contracts.dart' hide BreakerLevel;
import 'package:test/test.dart';

// 한국 2026-11-05 10:00.
final DateTime _now = DateTime.utc(2026, 11, 5, 1);

StoredAlert _a(
  String id,
  String code,
  AlertLevel level,
  DateTime at, {
  DateTime? acked,
  int steps = 0,
}) => StoredAlert(
  alertId: id,
  code: code,
  level: level,
  raisedAtUtc: at,
  ackedAtUtc: acked,
  escalationSteps: steps,
);

List<Map<String, Object?>> _fixtureItems(String name) {
  final List<Map<String, Object?>> out = <Map<String, Object?>>[];
  void walk(Object? o) {
    if (o is Map<String, Object?>) {
      if (o.containsKey('alert_id') && o.containsKey('code')) out.add(o);
      o.values.forEach(walk);
    } else if (o is List<Object?>) {
      o.forEach(walk);
    }
  }

  walk(
    jsonDecode(
      File('../domain_contracts/fixtures/m8/$name').readAsStringSync(),
    ),
  );
  return out;
}

void main() {
  test('사전 = 등급 표 코드 49(🆕 R273 push 2 · R276 킬스위치 확인 1 · R325 킬스위치 취소 1 · v1.51 월간 리포트 2 · v1.52 올리기 거부 3 · v1.53 뷰어 명령 소비 2 · v1.62 빠진 주문 1 · v1.66 운영 권한 없음 1) 그대로 · 빈 글자 0 · 링크 = AppRoutes 상수', () {
    expect(kAlertTexts.keys.toSet(), kAlertLevels.keys.toSet());
    expect(kAlertTexts, hasLength(49));
    for (final MapEntry<String, AlertText> e in kAlertTexts.entries) {
      expect(
        <String>[
          e.value.title,
          e.value.body,
          e.value.action,
        ].every((String s) => s.trim().isNotEmpty),
        isTrue,
        reason: e.key,
      );
      if (e.value.deepLink != null) {
        expect(AppRoutes.all, contains(e.value.deepLink), reason: e.key);
      }
    }
    // 조치가 다르면 다르게 말한다 — D-7 은 할 일 없음 · D-1 은 미리보기.
    expect(
      kAlertTexts['REBALANCE_D7']!.action,
      isNot(kAlertTexts['REBALANCE_D1']!.action),
    );
    // 🆕 R273 — push 두 경보 = 조치가 다르다(원인 확인 ↔ 앱 업데이트 · 원격 설정) · 찾은 글자 · 값 0.
    final AlertText secret = kAlertTexts['READ_MODEL_PUSH_SECRET_BLOCKED']!;
    final AlertText rejected = kAlertTexts['READ_MODEL_PUSH_REJECTED']!;
    expect(secret.action, isNot(rejected.action));
    expect(
      (secret.deepLink, rejected.deepLink),
      (null, AppRoutes.settingsConnections),
    );
    for (final AlertText t in <AlertText>[secret, rejected]) {
      expect(t.body, contains('주문은 막지 않습니다'));
      expect(
        '${t.title}${t.body}${t.action}',
        isNot(contains(RegExp(r'rm_|op_push|READ_MODEL'))),
      );
    }
    // 🆕 R276(K348 · B-03) — 킬스위치 확인 불일치 = 할 일(다시 조회 · 취소 · 다시 확인) · 링크 = 킬스위치 화면 · 건수 · 코드 글자 0.
    final AlertText kill = kAlertTexts['KILL_SWITCH_ACK_MISMATCH']!;
    expect(kill.deepLink, AppRoutes.m5KillSwitch);
    expect(kill.action, contains('다시 조회'));
    expect(
      '${kill.title}${kill.body}${kill.action}',
      isNot(contains(RegExp(r'\d|KILL_'))),
    );
    // 🆕 R325(미결 310) — 취소 못 끝냄 = 할 일(증권사 앱에서 조회 · 직접 취소 · 건별 결과) · 확인 어긋남과 조치가 다르다 ·
    //    링크 = 킬스위치 화면 · 건수 · 종목 · 계좌 · 코드 글자 0.
    final AlertText cancel = kAlertTexts['KILL_SWITCH_CANCEL_INCOMPLETE']!;
    expect(cancel.deepLink, AppRoutes.m5KillSwitch);
    expect(cancel.action, contains('증권사 앱'));
    expect(cancel.action, contains('직접 취소'));
    expect(cancel.action, isNot(kill.action));
    expect(cancel.body, contains('체결될 수 있습니다'));
    expect(
      '${cancel.title}${cancel.body}${cancel.action}',
      isNot(contains(RegExp(r'\d|KILL_|NO_BROKER|pension|isa|irp'))),
    );
    // 🆕 미결 321(계약 v1.51 · 01 §59 · K23) — 월간 리포트 발행 2 = 할 일이 다르다(리포트 열기 ↔ 리뷰 먼저) · 링크 = 리포트 목록(행이
    //    그 달 링크를 붙인다) ↔ J-4 · 금액 · 수익률 · 건수 · 달 · 코드 글자 0 · 운용 영향 없음을 말한다.
    final AlertText published = kAlertTexts['MONTHLY_REPORT_PUBLISHED']!;
    final AlertText review = kAlertTexts['MONTHLY_REPORT_REVIEW_PENDING']!;
    expect(
      (published.deepLink, review.deepLink),
      (AppRoutes.reportArchive, AppRoutes.journalBlindReview),
    );
    expect(published.action, isNot(review.action));
    expect(review.action, contains('리뷰'));
    expect(review.action, contains('먼저'));
    for (final AlertText t in <AlertText>[published, review]) {
      expect(t.body, contains('영향이 없습니다'));
      expect(
        '${t.title}${t.body}${t.action}',
        isNot(contains(RegExp(r'\d|%|원|MONTHLY_|blind'))),
      );
    }
    // 🆕 R356(미결 410 ⓐ) — 백업 오래됨 = S09 백업·복원(«지금 백업» · 바깥 지점) · 본문 없는 `ops/archive` 로 보내는 알림 0.
    expect(kAlertTexts['BACKUP_STALE']!.deepLink, AppRoutes.settingsBackup);
    expect(<String>[
      for (final MapEntry<String, AlertText> e in kAlertTexts.entries)
        if (e.value.deepLink == AppRoutes.opsArchive) e.key,
    ], isEmpty);
    // 🆕 미결 409(계약 v1.52 · 01 §60) — 바깥 백업 올리기 거부 3 = 목적지 S09(`BACKUP_STALE` 과 같은 곳) · 할 일이 달라 글이 셋 다
    //    다르다(크기 = 혼자 못 고침 · 시크릿 = 붙여 넣은 키 · 충돌 = 다른 쓰는 곳) · push 시크릿과도 조치가 다르다(키 폐기까지) ·
    //    주문 안 막음을 말한다 · 크기 · 건수 · 이름 · 코드 · 줄표 0.
    final List<AlertText> upload = <AlertText>[
      for (final String c in AlertCodes.backupUpload) kAlertTexts[c]!,
    ];
    expect(upload, hasLength(3));
    expect(upload.map((AlertText t) => t.title).toSet(), hasLength(3));
    expect(upload.map((AlertText t) => t.action).toSet(), hasLength(3));
    for (final AlertText t in upload) {
      expect(t.deepLink, AppRoutes.settingsBackup);
      expect(t.body, contains('주문은 막지 않습니다'));
      // 🆕 R475(667 ⓐ) — 거부된 회차 = 백업도 매일 기록도 올리지 않는다(앞에서는 «매일 기록은 올렸고»였다).
      expect(t.body, contains('백업과 매일 기록을 올리지 않았'));
      expect(t.body, isNot(contains('올렸고')));
      expect(t.action, isNot(kAlertTexts['BACKUP_STALE']!.action));
      expect(
        '${t.title}${t.body}${t.action}',
        isNot(contains(RegExp(r'\d|MB|GB|BACKUP_|github|ghp_| — '))),
      );
    }
    expect(
      kAlertTexts[AlertCodes.backupUploadTooLarge]!.action,
      contains('다시 알리지 않습니다'),
    );
    expect(
      kAlertTexts[AlertCodes.backupUploadSecretBlocked]!.action,
      contains('폐기'),
    );
    expect(
      kAlertTexts[AlertCodes.backupUploadSecretBlocked]!.action,
      isNot(secret.action),
    );
    expect(
      kAlertTexts[AlertCodes.backupUploadConflict]!.action,
      contains('덮어쓰지 않습니다'),
    );
    // 🆕 R475 — 크기 · 시크릿 = 되살릴 수 있는 것이 예전 백업까지임을 말한다 · 충돌 = 다음 확인 때 저절로 다시 · 시크릿 = 계좌번호도 본다.
    for (final String c in <String>[
      AlertCodes.backupUploadTooLarge,
      AlertCodes.backupUploadSecretBlocked,
    ]) {
      expect(kAlertTexts[c]!.body, contains('그 백업까지만 되살릴 수 있습니다'));
    }
    expect(
      kAlertTexts[AlertCodes.backupUploadConflict]!.body,
      contains('다음 확인 때 새 이름으로 다시 올립니다'),
    );
    expect(
      kAlertTexts[AlertCodes.backupUploadSecretBlocked]!.action,
      contains('계좌번호'),
    );
    // 🆕 미결 433(계약 v1.53 · 01 §61) — 뷰어 명령 소비 2 = 할 일이 달라 글 · 목적지가 다르다(받지 못함 = 연결 관리 · 처리 못 함 = 일지) ·
    //    K344 push 거부와 조치가 다르다 · 받지 못함 = 주문이 돌지 않을 수 있음을 말한다 · 처리 못 함 = 주문 말 0(v1 = 일지 · 채점) ·
    //    명령 내용 · id · 숫자 · 코드 · 줄표 0.
    final AlertText pull = kAlertTexts[AlertCodes.viewerCommandPullBlocked]!;
    final AlertText handler =
        kAlertTexts[AlertCodes.viewerCommandHandlerFailed]!;
    expect(pull.deepLink, AppRoutes.settingsConnections);
    expect(handler.deepLink, AppRoutes.journalTimeline);
    expect(pull.title, isNot(handler.title));
    expect(pull.action, isNot(handler.action));
    expect(pull.action, isNot(kAlertTexts['READ_MODEL_PUSH_REJECTED']!.action));
    expect(pull.body, contains('주문을 내지 않으므로'));
    expect(pull.body, isNot(contains('주문은 막지 않습니다')));
    expect(handler.body, isNot(contains('주문')));
    expect(handler.body, contains('다시 시도합니다'));
    for (final AlertText t in <AlertText>[pull, handler]) {
      expect(
        '${t.title}${t.body}${t.action}',
        isNot(contains(RegExp(r'\d|VIEWER_|COMMAND|command| — '))),
      );
    }
    // 🆕 R417(미결 515 ⓐ · 535 · 536 · 계약 v1.62 · 01 §70) — 빠진 주문 = 다시 내지 않음 · 다음 월말이 맞춤 · 할 일 없음을 말한다 ·
    //    증권사 거부(`ORDER_REJECTED`)와 다른 말 · 종목 · 수량 · 코드 · 줄표 0.
    final AlertText missed = kAlertTexts[AlertCodes.plannedOrdersMissed]!;
    expect(missed.deepLink, AppRoutes.journalTimeline);
    expect(missed.body, contains('다시 내지는 않습니다'));
    expect(missed.body, contains('다음 월말 계획에서 맞춥니다'));
    expect(missed.action, contains('할 일은 없습니다'));
    expect(missed.body, isNot(contains('거부')));
    // 🔴 재개 완료는 «주문이 나간다»고 못 박지 않는다(그달 계획을 넘겼거나 할 일이 없을 수 있다).
    final String resumed = kAlertTexts['RESUME_COMPLETED']!.body;
    expect(resumed, contains('낼 주문이 있으면'));
    expect(resumed, isNot(contains('. 주문은')));
    // 보류 = 계좌를 못 읽은 날도 말이 맞고 · 다시 시도함을 말한다(까닭이 «지난 주문» 하나가 아니다 · 미결 537 · 538).
    final AlertText held = kAlertTexts[AlertCodes.staleOrdersHeld]!;
    expect(held.title, contains('미뤘습니다'));
    expect(held.body, contains('결과를 증권사에서 확인하지 못했거나'));
    expect(held.body, contains('다시 시도합니다'));
    // 🆕 R458(미결 644 ⓐ · 계약 v1.66 · 01 §74) — 운영 권한 없음 = 주문을 내지 않음을 말한다 · 옮긴 폰(그만 써도 됨)과 아닌 폰(기기 화면)의
    //    할 일을 둘 다 말한다 · 연결 · 로그인 말 0(그것은 받지 못함의 할 일) · 이 폰을 지우라고 하지 않는다 · 코드 · 숫자 · 줄표 0.
    final AlertText lease = kAlertTexts[AlertCodes.operatorLeaseRefused]!;
    expect(lease.deepLink, AppRoutes.settingsDevices);
    expect(lease.title, contains('주문을 내지 않습니다'));
    expect(lease.body, contains('운영 권한이 돌아올 때까지'));
    expect(lease.action, contains('다른 폰으로 옮긴 뒤라면'));
    expect(lease.action, contains('기기·접근 화면'));
    expect(lease.action, isNot(pull.action));
    expect(
      '${lease.title}${lease.body}${lease.action}',
      isNot(contains(RegExp(r'\d|LEASE|OPERATOR|리스|로그인|연결|지우| — '))),
    );
    for (final AlertText t in <AlertText>[missed, held]) {
      expect(
        '${t.title}${t.body}${t.action}',
        isNot(contains(RegExp(r'\d|PLANNED|STALE| — '))),
      );
    }
  });

  test('🔴 R503 — 한 코드로 여러 일을 알리는 글은 그 일 모두에 맞다(미결 740 · 747 · 766 · 593)', () {
    String all(AlertText t) => '${t.title}${t.body}${t.action}';
    // 주문 거부 = 증권사가 거부한 것과 앱이 보내기 전에 막은 것(안전 한도 · 킬스위치 · 접속 실패) 둘 다 · 먼저 볼 곳 = 일지의 이유.
    final AlertText rejected = kAlertTexts['ORDER_REJECTED']!;
    expect(rejected.body, contains('증권사가 거부했거나'));
    expect(rejected.body, contains('앱이 안전 한도 등의 이유로 보내기 전에 멈춘'));
    expect(rejected.action, contains('일지'));
    // 시세 = 못 받음 · 받았는데 새 값이 없음 · 지표 하나가 멈춤 · 주식 분할 — 어느 하나로 못 박지 않는다(제공처 탓 0).
    final AlertText source = kAlertTexts['DATA_SOURCE_DOWN']!;
    for (final String cause in <String>['받지 못했거나', '새 값', '지표', '주식 분할']) {
      expect(source.body, contains(cause));
    }
    expect(source.title, isNot(contains('받지 못했습니다')));
    expect(all(source), isNot(contains('제공처')));
    expect(source.action, contains('할 일은 없습니다'));
    // 작업 지연 = 실행되지 않음과 실행됐지만 실패함 둘 다 · 작업 감시 화면에 줄이 없는 월말 계획의 자리를 따로 말한다.
    final AlertText late = kAlertTexts['WATCHDOG_LATE']!;
    expect(late.body, contains('실행되지 않았거나'));
    expect(late.body, contains('마치지 못했습니다'));
    expect(late.action, contains('«운용 관리»'));
    // 원격 사본 거부 = 앱 안에서 못 하는 일(서버 표 고치기)을 앱에서 하라고 하지 않는다.
    final AlertText push = kAlertTexts['READ_MODEL_PUSH_REJECTED']!;
    expect(push.action, contains('앱 안에서 할 수 없으니'));
    expect(all(push), isNot(contains('SQL')));
    for (final AlertText t in <AlertText>[rejected, source, late, push]) {
      expect(all(t), isNot(contains(RegExp(r'\d|[A-Z]{2}| — '))));
    }
    // 운영 앱에 본문이 없는 화면(유지보수 · 세후 리포트)으로 가라고 하지 않는다.
    for (final MapEntry<String, AlertText> e in kAlertTexts.entries) {
      expect(
        e.value.action,
        isNot(contains(RegExp('유지보수 화면|세후 리포트'))),
        reason: e.key,
      );
    }
  });

  test('픽스처 글자 — 그대로 쓴 9코드 · 빈 문장 · 상세 없음 문장', () {
    // 🟡 픽스처끼리 글자가 다른 5코드(ADVICE_DUE_SOON · ADVICE_EXPIRED · ADVICE_ISSUED · CONTRIBUTION_CHANGED ·
    //    SELF_AUDIT_DUE) — 엔진 사전 = 센터 픽스처(`alert_center_*`) 쪽 · 뒤 파일이 이긴다(R69 · 정정 제안).
    final Map<String, Map<String, Object?>> fx = <String, Map<String, Object?>>{
      for (final String f in <String>[
        'alerts_advice_9codes.json',
        'alerts_stale_orders_held.json',
        'alert_center_p0_ack.json',
        'alert_center_digest.json',
      ])
        for (final Map<String, Object?> it in _fixtureItems(f))
          it['code']! as String: it,
    };
    for (final String code in <String>[
      'ADVICE_DUE_SOON',
      'ADVICE_EXIT_URGENT',
      'ADVICE_EXPIRED',
      'ADVICE_REVOKED',
      'ADVICE_SUPPRESSED',
      'LEDGER_TRUST_DOWNGRADE',
      'MAINTENANCE_WINDOW_OVERDUE',
      'MANUAL_FILL_REJECTED',
      'STALE_ORDERS_HELD',
    ]) {
      final AlertText t = alertTextOf(code);
      expect(fx[code], isNotNull, reason: code);
      expect(
        <String>[t.title, t.body, t.action],
        <Object?>[
          fx[code]!['title'],
          fx[code]!['body_text'],
          fx[code]!['action_line'],
        ],
        reason: code,
      );
    }
    final Map<String, Object?> empty = _fixtureRow('alert_center_empty.json');
    final Map<String, Object?> missing = _fixtureRow(
      'alert_detail_missing.json',
    );
    expect(kAlertEmptyLabel, empty['empty_label']);
    expect(kAlertMissingLabel, missing['missing_label']);
  });

  test('🔴 모르는 코드 = 오류', () {
    expect(() => alertTextOf('SOMETHING_NEW'), throwsArgumentError);
    expect(
      () => alertItemOf(_a('x', 'SOMETHING_NEW', AlertLevel.p1, _now)),
      throwsArgumentError,
    );
  });

  test('AckState — 사다리 없는 알림 = null · 확인 · 0 · 1 · 2단(픽스처 글자)', () {
    expect(ackStateOf(_a('x', 'ORDER_REJECTED', AlertLevel.p1, _now)), isNull);
    expect(
      ackStateOf(_a('x', 'ADVICE_EXIT_URGENT', AlertLevel.p0, _now)),
      isNull,
    );
    final DateTime ackAt = _now.add(const Duration(minutes: 3));
    final AckState acked = ackStateOf(
      _a('x', 'RECON_MISMATCH', AlertLevel.p0, _now, acked: ackAt, steps: 1),
    )!;
    expect(
      (acked.acked, acked.ackedAt, acked.stateLabel, acked.escalationStep),
      (true, ackAt, '수신 확인함', 1),
    );
    String label(int steps) => ackStateOf(
      _a('x', 'RECON_MISMATCH', AlertLevel.p0, _now, steps: steps),
    )!.stateLabel;
    expect(label(0), '수신 확인 전');
    expect(label(1), '수신 확인 전 · 백업 채널로 보냈습니다');
    expect(label(2), '수신 확인 전 · 반복 알람을 울렸습니다');
    final AckState s2 = ackStateOf(
      _a('x', 'RECON_MISMATCH', AlertLevel.p0, _now, steps: 2),
    )!;
    expect((s2.acked, s2.ackedAt, s2.escalationStep), (false, null, 2));
  });

  test('🆕 E11q-q6c 목적지 = 저장소가 붙인 링크 먼저 · 없으면 문구 사전', () {
    const String l3 = 'aaq://ledger/self-report/2026-08/연금저축';
    final StoredAlert plain = _a('AL-9', 'SELF_AUDIT_DUE', AlertLevel.p2, _now);
    expect(alertItemOf(plain).deepLink, AppRoutes.ledgerTrust);
    final AlertItem linked = alertItemOf(
      StoredAlert(
        alertId: 'AL-9',
        code: 'SELF_AUDIT_DUE',
        level: AlertLevel.p2,
        raisedAtUtc: _now,
        deepLink: l3,
      ),
    );
    expect(linked, alertItemOf(plain).copyWith(deepLink: l3));
  });

  test('행 글자 — 한국 HH:mm · 묶음 1 · 상세 링크 · 근거 링크', () {
    final AlertItem it = alertItemOf(
      _a(
        'AL-1',
        'ORDER_OUTCOME_UNKNOWN',
        AlertLevel.p0,
        DateTime.utc(2026, 11, 4, 15, 5),
      ),
    );
    expect(
      (
        it.raisedAtText,
        it.groupedCount,
        it.groupedText,
        it.detailDeepLink,
        it.deepLink,
      ),
      (
        '00:05',
        1,
        null,
        'aaq://alerts/detail/AL-1',
        'aaq://journal/unknown-board',
      ),
    );
    expect(
      (it.title, it.level, it.code),
      ('주문 결과를 확인하지 못했습니다', AlertLevel.p0, 'ORDER_OUTCOME_UNKNOWN'),
    );
    expect(it.ack!.stateLabel, '수신 확인 전');
  });

  group('센터 · 인박스 · 상세', () {
    // 한국 날: 오늘 11-05 · 기간 첫날 10-30.
    final List<StoredAlert> rows = <StoredAlert>[
      _a(
        'p0-old-open',
        'BROKER_AUTH_FAILED',
        AlertLevel.p0,
        DateTime.utc(2026, 10, 1),
      ),
      _a(
        'p0-new-open',
        'RECON_MISMATCH',
        AlertLevel.p0,
        DateTime.utc(2026, 11, 5, 0, 30),
      ),
      _a(
        'p0-acked',
        'ORDER_OUTCOME_UNKNOWN',
        AlertLevel.p0,
        DateTime.utc(2026, 11, 4, 3),
        acked: DateTime.utc(2026, 11, 4, 3, 5),
      ),
      _a(
        'p0-acked-old',
        'ORDER_OUTCOME_UNKNOWN',
        AlertLevel.p0,
        DateTime.utc(2026, 10, 29, 3),
        acked: DateTime.utc(2026, 10, 29, 4),
      ),
      _a(
        'p1-today',
        'WATCHDOG_LATE',
        AlertLevel.p1,
        DateTime.utc(2026, 11, 5, 0, 10),
      ),
      _a(
        'p1-today-2',
        'BACKUP_STALE',
        AlertLevel.p1,
        DateTime.utc(2026, 11, 4, 16),
      ),
      _a(
        'p2-today',
        'ADVICE_EXPIRED',
        AlertLevel.p2,
        DateTime.utc(2026, 11, 5, 0, 5),
      ),
      _a(
        'p2-1030',
        'DEPOSIT_REMINDER',
        AlertLevel.p2,
        DateTime.utc(2026, 10, 29, 15),
      ),
      // 같은 시각 둘 = id 차례.
      _a(
        'p1-1031-b',
        'DATA_SOURCE_DOWN',
        AlertLevel.p1,
        DateTime.utc(2026, 10, 31, 3),
      ),
      _a(
        'p1-1031',
        'ORDER_REJECTED',
        AlertLevel.p1,
        DateTime.utc(2026, 10, 31, 3),
      ),
      _a(
        'p1-1029',
        'ORDER_REJECTED',
        AlertLevel.p1,
        DateTime.utc(2026, 10, 29, 14, 59),
      ),
    ];

    test('🔴 고정 = 미확인 P0(나이 무관) 먼저 · 기간 안 확인 P0 · 기간 밖 확인 P0 = 빠짐', () {
      final AlertCenterVm c = alertCenterOf(
        rows: rows,
        nowUtc: _now,
        p0Only: false,
      );
      expect(c.pinned.map((AlertItem i) => i.alertId), <String>[
        'p0-new-open',
        'p0-old-open',
        'p0-acked',
      ]);
      expect(c.emptyLabel, isNull);
      expect(c.asOf.label, '알림 기준 2026-11-05');
      expect(c.asOf.staleAfter, const Duration(hours: 26));
    });

    test('🔴 섹션 = 한국 날 · 최근 날 먼저 · 오늘 머리 · P1 펼침 · P2 접힘 · 7일 경계', () {
      final AlertCenterVm c = alertCenterOf(
        rows: rows,
        nowUtc: _now,
        p0Only: false,
      );
      expect(c.sections.map((AlertSection s) => s.headerText), <String>[
        '오늘',
        '2026-10-31',
        '2026-10-30',
      ]);
      final AlertSection d1031 = c.sections[1];
      expect(d1031.rows.map((AlertItem i) => i.alertId), <String>[
        'p1-1031',
        'p1-1031-b',
      ]);
      expect(d1031.digestLabel, isNull);
      final AlertSection today = c.sections.first;
      // 11-04 16:00Z = 한국 11-05 01:00 → 오늘.
      expect(today.rows.map((AlertItem i) => i.alertId), <String>[
        'p1-today',
        'p1-today-2',
      ]);
      expect(today.digestRows.map((AlertItem i) => i.alertId), <String>[
        'p2-today',
      ]);
      expect(today.digestLabel, 'P2 1건');
      final AlertSection d1030 = c.sections.last;
      // 10-29 15:00Z = 한국 10-30(기간 첫날 · 든다) · 10-29 14:59Z = 한국 10-29(기간 밖).
      expect(d1030.rows, isEmpty);
      expect(d1030.digestRows.map((AlertItem i) => i.alertId), <String>[
        'p2-1030',
      ]);
      final AlertSection p1Only = alertCenterOf(
        rows: <StoredAlert>[rows[4]],
        nowUtc: _now,
        p0Only: false,
      ).sections.single;
      expect(p1Only.digestLabel, isNull);
      expect(p1Only.digestRows, isEmpty);
    });

    test('P0만 보기 = 섹션 0 · 고정 그대로', () {
      final AlertCenterVm c = alertCenterOf(
        rows: rows,
        nowUtc: _now,
        p0Only: true,
      );
      expect(c.sections, isEmpty);
      expect(c.pinned, hasLength(3));
      expect(c.emptyLabel, isNull);
    });

    test('빈 문장 = 고정 0 ∧ 섹션 0 일 때만', () {
      expect(
        alertCenterOf(
          rows: const <StoredAlert>[],
          nowUtc: _now,
          p0Only: false,
        ).emptyLabel,
        kAlertEmptyLabel,
      );
      // P0만 보기에 P1 만 있으면 = 빈 문장.
      expect(
        alertCenterOf(
          rows: <StoredAlert>[rows[4]],
          nowUtc: _now,
          p0Only: true,
        ).emptyLabel,
        kAlertEmptyLabel,
      );
      expect(
        alertCenterOf(
          rows: <StoredAlert>[rows[4]],
          nowUtc: _now,
          p0Only: false,
        ).emptyLabel,
        isNull,
      );
    });

    test('인박스 차례 = 고정 P0 → P1 → P2 · min', () {
      List<String> ids(AlertLevel? min) => alertInboxOf(
        rows: rows,
        nowUtc: _now,
        min: min,
      ).map((AlertItem i) => i.alertId).toList();
      expect(ids(null), <String>[
        'p0-new-open',
        'p0-old-open',
        'p0-acked',
        'p1-today',
        'p1-today-2',
        'p1-1031',
        'p1-1031-b',
        'p2-today',
        'p2-1030',
      ]);
      expect(ids(AlertLevel.p0), <String>[
        'p0-new-open',
        'p0-old-open',
        'p0-acked',
      ]);
      expect(ids(AlertLevel.p1), hasLength(7));
    });

    test('상세 = 보이는 알림 · 모르는 id · 기간 밖 = 없음 문장', () {
      final AlertDetailVm d = alertDetailOf(
        rows: rows,
        nowUtc: _now,
        alertId: 'p1-today',
      );
      expect((d.item!.alertId, d.missingLabel), ('p1-today', null));
      expect(d.item, alertItemOf(rows[4]));
      for (final String id in <String>['NONE', 'p1-1029', 'p0-acked-old']) {
        final AlertDetailVm m = alertDetailOf(
          rows: rows,
          nowUtc: _now,
          alertId: id,
        );
        expect(
          (m.item, m.missingLabel),
          (null, kAlertMissingLabel),
          reason: id,
        );
      }
      // 기간 밖이라도 미확인 P0 = 보인다.
      expect(
        alertDetailOf(rows: rows, nowUtc: _now, alertId: 'p0-old-open').item,
        isNotNull,
      );
    });
  });

  test('상수', () {
    expect(kAlertWindowDays, 7);
  });
}

Map<String, Object?> _fixtureRow(String name) =>
    ((jsonDecode(
                  File('../domain_contracts/fixtures/m8/$name')
                      .readAsStringSync(),
                ) as Map<String, Object?>)['rows']!
                as List<Object?>)
            .first!
        as Map<String, Object?>;
