// 🆕 R371(설계 13 §8 · 01 §8 미결 452) — 표가 바뀔 때만 다시 읽는 원천을 기한 전에 다시 읽는다.
//
// 🔴 왜 있나: 알림 센터 · 알림 상세 · 핸드북 «현재 상태»와 대사 기록이 아직 없는 원장 대조 · 정정 이력은 관측 시각이 **읽은 순간**인데
//    표가 바뀔 때만 다시 읽는다. 화면을 열어 둔 채 기한(26시간)이 지나면 목록은 멀쩡한데 관측만 낡아, 박자(`operator_clock.dart`)가
//    거짓 «오래된 데이터»를 세운다. → 읽은 지 기한의 절반이 지나면 다시 읽어 관측을 새로 한다.
// 🔵 절반 = 새 수치 0(기한에서 나온다). 1분마다 다시 읽지 않는 까닭 = 이 화면들의 읽기는 한 번 열면 앱이 사는 동안 남는다(본 알림
//    상세마다 하나씩) — 분마다는 나이만 보고, 읽기는 하루 두 번 안팎이다.
// 🔴 원장 창구는 감싸지 않고 **하위 클래스**로 둔다 — 읽기 모델 push 가 `is SqliteLedgerRepository` 로 «목록 전부»를 얻는다(감싸면 그
//    목록이 조용히 빠진다).

// 🆕 R484 — 읽기에 실패하면 다음 주기에 다시 연다(표가 바뀔 때만 다시 읽는 원천은 한 번 실패하면 다음 표 변경까지 «못 읽음»에 머문다).
//    탭의 알림 점(`watchInbox`)도 그래서 이 길을 지난다.

import 'dart:async';

import 'package:core_engine/core_engine.dart'
    show kReconStaleAfter, maskedLedgerDiffRowOf, maskedLedgerRepairRowOf;
import 'package:data_sync/data_sync.dart'
    show SqliteAlertRepository, SqliteLedgerRepository;
import 'package:domain_contracts/domain_contracts.dart'
    show
        AlertCenterVm,
        AlertDetailVm,
        AlertItem,
        AlertLevel,
        Clock,
        LedgerDiffRow,
        LedgerRepairRow,
        ListResult;

import 'operator_self_report.dart' show OperatorSelfReportSessions, mergeKicks;

/// [open](들으면 곧바로 지금 값을 내는 흐름)을 따라가다가, 읽은 지 [staleAfter] 의 절반이 지나거나 🆕 읽기에 실패했으면 다시 연다([tick] =
/// 나이 · 실패를 보는 주기).
Stream<T> rereadBeforeStale<T>(
  Stream<T> Function() open, {
  required Clock clock,
  required Duration staleAfter,
  Duration tick = const Duration(minutes: 1),
}) {
  late final StreamController<T> c;
  StreamSubscription<T>? sub;
  Timer? timer;
  late DateTime readAt;
  bool failed = false;

  void follow() {
    unawaited(sub?.cancel());
    readAt = clock.nowUtc();
    sub = open().listen(
      (T v) {
        readAt = clock.nowUtc();
        failed = false;
        if (!c.isClosed) c.add(v);
      },
      onError: (Object e, StackTrace st) {
        failed = true;
        if (!c.isClosed) c.addError(e, st);
      },
    );
  }

  c = StreamController<T>(
    onListen: () {
      timer = Timer.periodic(tick, (_) {
        if (failed || clock.nowUtc().difference(readAt) >= staleAfter ~/ 2) {
          follow();
        }
      });
      follow();
    },
    onCancel: () async {
      timer?.cancel();
      await sub?.cancel();
      await c.close();
    },
  );
  return c.stream;
}

/// 알림 읽기(operator) — 센터 · 상세의 관측이 기한 전에 새로 선다 · 🆕 R484 셋 다 실패하면 다음 주기에 다시 읽는다.
class OperatorAlertRepository extends SqliteAlertRepository {
  /// 만든다.
  OperatorAlertRepository(super.db, {required super.clock}) : _wall = clock;

  final Clock _wall;

  Stream<T> _reread<T>(Stream<T> Function() open) =>
      rereadBeforeStale(open, clock: _wall, staleAfter: kReconStaleAfter);

  @override
  Stream<List<AlertItem>> watchInbox({AlertLevel? min}) =>
      _reread(() => super.watchInbox(min: min));

  @override
  Stream<AlertCenterVm> watchCenter({required bool p0Only}) =>
      _reread(() => super.watchCenter(p0Only: p0Only));

  @override
  Stream<AlertDetailVm> watchAlert(String alertId) =>
      _reread(() => super.watchAlert(alertId));
}

/// 원장 대조 · 정정 이력 읽기(operator) — 대사 기록이 없어 관측 = 읽은 순간일 때도 기한 전에 새로 선다
/// (대사가 있으면 관측 = 마지막 대사 그대로 — 다시 읽어도 같은 값).
///
/// 🆕 R385(01 §21-4 · §8 미결 281) — `L-3` 실사 세션이 열린 동안 두 화면 창구의 수량 글자 = «숨김»(장부가 바뀌면 곧바로 다시 낸다).
/// 🔴 화면 창구(`watch…`)만 가린다 — 읽기 모델 push 는 [recentDiffsAll] 을 읽으므로 뷰어는 가려지지 않는다(W7).
class OperatorLedgerRepository extends SqliteLedgerRepository {
  /// 만든다 — [selfReportSessions] = 실사 세션 장부(필수 — 빠뜨리면 조용히 새므로).
  OperatorLedgerRepository(
    super.db, {
    required super.clock,
    required this.selfReportSessions,
  }) : _wall = clock;

  final Clock _wall;

  /// 실사 세션 장부.
  final OperatorSelfReportSessions selfReportSessions;

  Stream<T> _reread<T>(Stream<T> Function() open) =>
      rereadBeforeStale(open, clock: _wall, staleAfter: kReconStaleAfter);

  ListResult<T> _screen<T>(ListResult<T> r, T Function(T row) mask) =>
      selfReportSessions.anyOpen()
      ? r.copyWith(rows: <T>[for (final T x in r.rows) mask(x)])
      : r;

  @override
  Stream<ListResult<LedgerDiffRow>> watchOpenDiffs() => mergeKicks(
    _reread(
      super.watchOpenDiffs,
    ).map((ListResult<LedgerDiffRow> r) => _screen(r, maskedLedgerDiffRowOf)),
    selfReportSessions.changes,
    () => _screen(recentDiffs(), maskedLedgerDiffRowOf),
  );

  @override
  Stream<ListResult<LedgerRepairRow>> watchRepairs({int limit = 50}) =>
      mergeKicks(
        _reread(() => super.watchRepairs(limit: limit)).map(
          (ListResult<LedgerRepairRow> r) =>
              _screen(r, maskedLedgerRepairRowOf),
        ),
        selfReportSessions.changes,
        () => _screen(repairs(limit: limit), maskedLedgerRepairRowOf),
      );
}
