// 🆕 R371(설계 13 §8 · 01 §8 미결 452) — 표가 바뀔 때만 다시 읽는 원천을 기한 전에 다시 읽는다.
//
// 🔴 왜 있나: 알림 센터 · 알림 상세 · 핸드북 «현재 상태»와 대사 기록이 아직 없는 원장 대조 · 정정 이력은 관측 시각이 **읽은 순간**인데
//    표가 바뀔 때만 다시 읽는다. 화면을 열어 둔 채 기한(26시간)이 지나면 목록은 멀쩡한데 관측만 낡아, 박자(`operator_clock.dart`)가
//    거짓 «오래된 데이터»를 세운다. → 읽은 지 기한의 절반이 지나면 다시 읽어 관측을 새로 한다.
// 🔵 절반 = 새 수치 0(기한에서 나온다). 1분마다 다시 읽지 않는 까닭 = 이 화면들의 읽기는 한 번 열면 앱이 사는 동안 남는다(본 알림
//    상세마다 하나씩) — 분마다는 나이만 보고, 읽기는 하루 두 번 안팎이다.
// 🔴 원장 창구는 감싸지 않고 **하위 클래스**로 둔다 — 읽기 모델 push 가 `is SqliteLedgerRepository` 로 «목록 전부»를 얻는다(감싸면 그
//    목록이 조용히 빠진다).

import 'dart:async';

import 'package:core_engine/core_engine.dart' show kReconStaleAfter;
import 'package:data_sync/data_sync.dart'
    show SqliteAlertRepository, SqliteLedgerRepository;
import 'package:domain_contracts/domain_contracts.dart'
    show
        AlertCenterVm,
        AlertDetailVm,
        Clock,
        LedgerDiffRow,
        LedgerRepairRow,
        ListResult;

/// [open](들으면 곧바로 지금 값을 내는 흐름)을 따라가다가, 읽은 지 [staleAfter] 의 절반이 지나면 다시 연다([tick] = 나이를 보는 주기).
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

  void follow() {
    unawaited(sub?.cancel());
    readAt = clock.nowUtc();
    sub = open().listen(
      (T v) {
        readAt = clock.nowUtc();
        if (!c.isClosed) c.add(v);
      },
      onError: (Object e, StackTrace st) {
        if (!c.isClosed) c.addError(e, st);
      },
    );
  }

  c = StreamController<T>(
    onListen: () {
      timer = Timer.periodic(tick, (_) {
        if (clock.nowUtc().difference(readAt) >= staleAfter ~/ 2) follow();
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

/// 알림 읽기(operator) — 센터 · 상세의 관측이 기한 전에 새로 선다(탭 배지 `watchInbox` = 관측 칸 없음 → 그대로).
class OperatorAlertRepository extends SqliteAlertRepository {
  /// 만든다.
  OperatorAlertRepository(super.db, {required Clock clock})
    : _wall = clock,
      super(clock: clock);

  final Clock _wall;

  Stream<T> _reread<T>(Stream<T> Function() open) =>
      rereadBeforeStale(open, clock: _wall, staleAfter: kReconStaleAfter);

  @override
  Stream<AlertCenterVm> watchCenter({required bool p0Only}) =>
      _reread(() => super.watchCenter(p0Only: p0Only));

  @override
  Stream<AlertDetailVm> watchAlert(String alertId) =>
      _reread(() => super.watchAlert(alertId));
}

/// 원장 대조 · 정정 이력 읽기(operator) — 대사 기록이 없어 관측 = 읽은 순간일 때도 기한 전에 새로 선다
/// (대사가 있으면 관측 = 마지막 대사 그대로 — 다시 읽어도 같은 값).
class OperatorLedgerRepository extends SqliteLedgerRepository {
  /// 만든다.
  OperatorLedgerRepository(super.db, {required Clock clock})
    : _wall = clock,
      super(clock: clock);

  final Clock _wall;

  Stream<T> _reread<T>(Stream<T> Function() open) =>
      rereadBeforeStale(open, clock: _wall, staleAfter: kReconStaleAfter);

  @override
  Stream<ListResult<LedgerDiffRow>> watchOpenDiffs() =>
      _reread(super.watchOpenDiffs);

  @override
  Stream<ListResult<LedgerRepairRow>> watchRepairs({int limit = 50}) =>
      _reread(() => super.watchRepairs(limit: limit));
}
