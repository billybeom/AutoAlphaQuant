// 🆕 E11-viewer-223(01 §8 미결 223 · 지도 D2) — 뷰어가 읽기 모델 표에 닿는 창구 뼈대(네트워크 0).
//
// 🔴 실제 읽기(PostgREST · RLS select)는 이 파일 밖이다 — 실물 = `supabase/viewer_read_source.dart`(🆕 R294 · 설계 13 §8
//    R277 VC10 · Realtime 0) · 시험 = 메모리 가짜.
// 🔴 조회 = 표 하나 · 조건 · 차례 · 개수뿐 — 표 이름 · 열 이름은 계약 상수 안에서만(모르는 표 · 열 = ArgumentError).
//    조인 · 집계 · 세기는 없다(경계 규칙 ① — 뷰어가 행을 세어 글자를 만들지 않는다).
// 🆕 R290(R277 VC9 · 01 §48 K339) — 조건 = 같음 · 비지 않음(`<목록>_rank is not null`) · 거래일 범위(양끝 포함) · 목록 안
//    (알림 `min`). 조건은 모두 함께 걸린다(그리고) — 또는 · 아님 · 크다 · 작다 · 글자 찾기는 없다(엔진 의미 0).

import 'package:domain_contracts/domain_contracts.dart'
    show
        DateRange,
        OnboardingResultCodes,
        ReadModelColumn,
        ReadModelColumnType,
        ReadModelPushColumns,
        ReadModelTable,
        TradeDate;

import 'read_model_rows.dart' show ReadModelRow;

/// 차례 한 칸.
final class ReadModelOrder {
  /// 차례를 만든다.
  const ReadModelOrder(this.column, {this.descending = false});

  /// 열 이름.
  final String column;

  /// 내림차순.
  final bool descending;
}

/// 🆕 R290 거래일 범위 한 칸 — **양끝 포함**(`열 >= from` 그리고 `열 <= to` · K339 «구간 = `trade_date` 양끝 포함»).
///
/// 🔴 견주기 = `yyyy-MM-dd` 글자 그대로(엔진 `journalTimelineOf` 와 같은 셈 — 날짜 산술 0) · 꼴이 다르면 조용히 틀린
///    답이 되므로 [ReadModelQuery] 가 [ArgumentError] 로 막는다. 거꾸로 된 구간(from > to) = 0행(엔진과 같다).
final class ReadModelDateSpan {
  /// 범위를 만든다.
  const ReadModelDateSpan({required this.from, required this.to});

  /// 창구의 구간 인자 → 범위(프리셋 코드 · 글자는 조건이 아니다).
  ReadModelDateSpan.of(DateRange range) : from = range.from, to = range.to;

  /// 첫 거래일(포함).
  final TradeDate from;

  /// 끝 거래일(포함).
  final TradeDate to;
}

/// `yyyy-MM-dd`.
final RegExp _isoDay = RegExp(r'^\d{4}-\d{2}-\d{2}$');

/// 조회 한 건 — 표 하나.
final class ReadModelQuery {
  /// 조회를 만든다. 🔴 [table] 밖의 열 이름 · 글자 열이 아닌 [between] · 빈 [within] = [ArgumentError].
  ReadModelQuery(
    this.table, {
    this.equals = const <String, Object?>{},
    this.notNull = const <String>[],
    this.between = const <String, ReadModelDateSpan>{},
    this.within = const <String, List<Object>>{},
    this.orderBy = const <ReadModelOrder>[],
    this.limit,
  }) {
    final Map<String, ReadModelColumnType> cols = <String, ReadModelColumnType>{
      for (final ReadModelColumn c in ReadModelPushColumns.all) c.name: c.type,
      for (final ReadModelColumn c in table.columns) c.name: c.type,
    };
    for (final String c in <String>[
      ...equals.keys,
      ...notNull,
      ...between.keys,
      ...within.keys,
      for (final ReadModelOrder o in orderBy) o.column,
    ]) {
      if (!cols.containsKey(c)) {
        throw ArgumentError.value(c, 'column', '${table.name} 의 열 아님');
      }
    }
    for (final MapEntry<String, ReadModelDateSpan> e in between.entries) {
      if (cols[e.key] != ReadModelColumnType.text) {
        throw ArgumentError.value(e.key, 'between', '거래일(글자) 열만');
      }
      for (final TradeDate d in <TradeDate>[e.value.from, e.value.to]) {
        if (!_isoDay.hasMatch(d.yyyyMmDd)) {
          throw ArgumentError.value(d.yyyyMmDd, 'between', 'yyyy-MM-dd 아님');
        }
      }
    }
    for (final MapEntry<String, List<Object>> e in within.entries) {
      if (e.value.isEmpty) {
        throw ArgumentError.value(e.key, 'within', '값이 하나도 없다');
      }
    }
    final int? n = limit;
    if (n != null && n < 0) {
      throw ArgumentError.value(n, 'limit', '0 이상이어야 한다');
    }
  }

  /// 표(계약 상수).
  final ReadModelTable table;

  /// 열 = 값(와이어 · null = `is null`).
  final Map<String, Object?> equals;

  /// 🆕 R290 비지 않은 열(`is not null`) — 목록 소속(`<목록>_rank` · null = 그 목록 밖).
  final List<String> notNull;

  /// 🆕 R290 열 → 거래일 범위(양끝 포함 · 빈 칸(null) = 맞지 않음).
  final Map<String, ReadModelDateSpan> between;

  /// 🆕 R290 열 → 그 값 가운데 하나(`in (…)` · 와이어 · 빈 칸(null) = 맞지 않음).
  final Map<String, List<Object>> within;

  /// 차례(빈 = 원천 차례 — 차례가 뜻을 갖는 조회는 반드시 적는다).
  final List<ReadModelOrder> orderBy;

  /// 개수(null = **전부** · 목록 창구 = limit+1) — 🔴 원천은 null 을 서버의 기본 행 상한으로 자르지 않는다(자르면 목록이
  /// 조용히 짧아진다 — 나눠 읽기 = 원천 몫).
  final int? limit;
}

/// 그 키의 행이 없다 — push 전이거나 그 키가 아직 없다.
///
/// 🔵 «못 읽음»([FormatException] · 버전 게이트 incompatible)과 다르다: 꼴 판정이 아니라 부재다(화면 = 공용 오류).
final class ReadModelRowMissing implements Exception {
  /// 부재를 만든다.
  const ReadModelRowMissing(this.table, this.key);

  /// 표 이름.
  final String table;

  /// 찾은 키(열 = 값).
  final Map<String, Object?> key;

  @override
  String toString() => 'ReadModelRowMissing: $table $key 행 없음';
}

/// 🆕 R294 원천이 읽지 못한 까닭.
enum ReadModelSourceFailureKind {
  /// 주소 · 공개 키 · 기기 id 없음(페어링 전 · 보관 실패).
  notPaired,

  /// 접근 토큰 없음(세션 없음 · 새로고침 실패).
  notSignedIn,

  /// 이 기기가 ACTIVE 뷰어가 아니다(행 0 포함) — 자기 기기 행을 **읽었을 때만**(`PAIRING_TOKEN_REVOKED` · V-01 재페어링).
  revoked,

  /// 401 · 403(토큰을 새로 받아 한 번 더 해도).
  unauthorized,

  /// 망 · 시간 초과.
  network,

  /// 서버 오류(5xx).
  server,

  /// 나눠 읽는 사이 행이 바뀌었다(한 번 더 읽어도) · 🆕 R310 행을 읽는 앞뒤로 봉투가 바뀌었다(한 번 더 읽어도) — 섞인 목록을 내지
  /// 않는다.
  unsteady,

  /// 서버가 이 물음을 받아들이지 않았다 — 표 · 열 · 형 · 스키마가 이 빌드와 다르다(서버가 부르는 오류 코드로만).
  schema,

  /// 그 밖의 HTTP · 응답 꼴(JSON 행 아님 · 전체 개수 없음).
  badResponse,
}

/// 🆕 R294 원천이 읽지 못했다 — 부재([ReadModelRowMissing])도 «못 읽는 행»([FormatException])도 아니다.
///
/// 🔴 [FormatException] 이 아닌 까닭 — 게이트는 그것을 `incompatible`(본문 중단 · 업데이트 안내)로 읽는다. 망이 끊긴 것을
///    «앱을 업데이트하세요»로 그리지 않는다. 🔴 토큰 · 주소 · 키 · 행 값은 [toString] 에 없다.
final class ReadModelSourceFailure implements Exception {
  /// 만든다.
  const ReadModelSourceFailure(this.kind, {this.statusCode});

  /// 까닭.
  final ReadModelSourceFailureKind kind;

  /// HTTP 상태(있을 때).
  final int? statusCode;

  /// 계약 코드 — 폐기 = `PAIRING_TOKEN_REVOKED` · 그 밖 = null(상태 코드로 짓지 않는다 · K365).
  String? get reasonCode => kind == ReadModelSourceFailureKind.revoked
      ? OnboardingResultCodes.pairingTokenRevoked
      : null;

  @override
  String toString() =>
      'ReadModelSourceFailure(${kind.name}'
      '${statusCode == null ? '' : ' · $statusCode'})';
}

/// 🆕 R310 한 시점의 짝 — 목록 행 · 그 목록의 봉투 행([ReadModelSource.watchPair]).
typedef ReadModelPair = ({
  List<ReadModelRow> rows,
  List<ReadModelRow> envelope,
});

/// 읽기 모델 원천 — 실물 = `ViewerReadSource`(🆕 R294 · Supabase) · 시험 = 메모리 가짜.
///
/// 🆕 R294 — 읽지 못하면 [ReadModelSourceFailure] 를 낸다(망 · 세션 · 서버를 [FormatException] · 빈 목록으로 바꾸지 않는다).
/// 🔵 구현 주의(시험 실측) — [watch] 를 `async*` + 변경 스트림 `await for` 로 짜면 구독 취소가 «다음 변경»까지
///    끝나지 않는다(목록 봉투 창구가 두 구독을 함께 끊을 때 멈춤) → `StreamController`(onListen · onCancel)로 짓는다.
abstract interface class ReadModelSource {
  /// 한 번 읽는다(`Future` 창구).
  Future<List<ReadModelRow>> select(ReadModelQuery query);

  /// 구독한다(`Stream` 창구 — 행이 바뀌면 다시 낸다).
  Stream<List<ReadModelRow>> watch(ReadModelQuery query);

  /// 🆕 R310(01 §8 미결 287) 목록 행과 봉투를 **한 시점의 짝**으로 구독한다(어느 쪽이 바뀌어도 짝으로 다시 낸다).
  ///
  /// 🔴 짝 = 원천이 그 시점에 쥐고 있던 [rows] 와 [envelope] — 따로 읽은 둘을 맞추지 않는다(한쪽만 새것이면 0행 옆의 옛 봉투 · 낡은 행 옆의
  ///    새 기준 시각이 된다). 어느 쪽이든 못 읽으면 짝도 없다(오류 하나 · [watch] 와 같은 문).
  Stream<ReadModelPair> watchPair(ReadModelQuery rows, ReadModelQuery envelope);

  /// 🆕 R345(01 §8 미결 313) [watchPair] 의 한 번 판(`Future` 창구) — 행과 그 머리를 **한 시점의 짝**으로 한 번 읽는다.
  ///
  /// [envelope] = 짝의 머리 행(목록 봉투 · 시리즈 머리 `rm_performance_series` — push 마다 판(`row_version`)이 커지는 행) ·
  /// [rows] = 그 머리 아래 행(목록 행 · 시리즈 점). 🔴 짝 = [watchPair] 와 같은 문(따로 읽은 둘을 맞추지 않는다 · 못 읽으면 짝도 없다).
  Future<ReadModelPair> selectPair(
    ReadModelQuery rows,
    ReadModelQuery envelope,
  );
}
