// 🆕 R294(설계 13 §8 R294 · R277 VC10 · R290 VV1 · 01 §8 미결 223 꼬리) — 뷰어 읽기 모델 원천 실물(PostgREST · Realtime 0).
//
// 🔵 조건 = 전부 `and=(…)` **한 칸** — 같은 열이 두 번 나와도(거래일 양끝 = `gte` + `lte`) 질의 맵에서 하나가 다른 하나를 덮지 않고,
//    열 이름이 PostgREST 예약어(`order` · `limit` …)와 부딪치지 않는다. 글자 값 = 늘 큰따옴표(`"` · `\` 만 `\` 로 — PostgREST 12 ·
//    13 원문 `pQuotedValue`)라 `,` `.` `(` `)` `%` 한글이 뜻을 바꾸지 않는다(주소 부호화 = `Uri`).
// 🔴 `limit` null = **전부**. 쪽 크기를 보내지 않고 서버 상한(PostgREST `db-max-rows` · Supabase 기본 1000)이 준 만큼을 한 쪽으로
//    받아 `Prefer: count=exact` 전체 개수(`Content-Range`)까지 이어 읽는다 → 서버 상한이 얼마든(요청보다 작아도) 조용히 잘리지
//    않는다. 전체 개수가 없으면 «다 받았다»를 알 수 없으므로 실패다(짧은 목록을 내지 않는다).
// 🔴 한 쪽에 다 들어오면 한 문장 = 한 시점이다. 여러 쪽이면 그 사이 행이 밀려 빠지거나 겹칠 수 있으므로 **마지막 쪽을 받은 뒤 앞쪽들을
//    다시 읽어** 행 · 전체 개수가 모두 그대로이고 **같은 키가 두 번 나오지 않을 때만** 낸다. 까닭: 앞쪽 행은 다시 읽어 그대로다 = 마지막
//    쪽을 읽은 그 시점에도 그대로였다(행이 바뀌면 `row_version` 이 커져 «바뀌었다 되돌아온» 것도 드러난다) → 그 시점에 앞쪽 행은 모두
//    목록 안이다. 남의 행이 그 사이 앞으로 끼었다 나갔다면 앞쪽 행이 마지막 쪽으로 밀려 나와 키가 겹친다 · 겹치지 않으면 끼어든 행이
//    없었다 = 마지막 쪽은 꼭 그 뒤다. 달라졌으면 처음부터 한 번 더 · 또 달라지면 `unsteady`.
//    차례 끝에 늘 키 열을 붙인다 — 같은 차례 값 둘이 쪽마다 다르게 서지 않게.
//    🔵 한 장면이어도 push 는 200행씩 따로 커밋한다 — 덜 보낸 장면은 읽는 쪽이 가를 수 없다(차례 동률 = R290 VV3 이 받는다).
// 🔴 🆕 R310(01 §8 미결 287) 목록 행 + 봉투 = **봉투 → 행 → 봉투**. 두 요청은 두 시점이라 그 사이 push 가 들어오면 섞인다 — 행을 먼저
//    읽으면 낡은 행 옆에 새 기준 시각이 서고(더 새로 보인다 — 틀린 쪽), 봉투를 먼저 읽으면 새 행 옆에 옛 봉투가 선다. 앞뒤 봉투가 같으면
//    (봉투는 push 마다 판이 커지므로 «바뀌었다 되돌아온» 것도 드러난다) 행을 읽은 그 시점에도 그 봉투였다 = 짝은 서버의 한 시점이다.
//    달라졌으면 새 봉투로 한 번 더 · 또 달라지면 `unsteady`. 지난 짝 그대로면 낼 것이 없으니 뒤 봉투를 묻지 않는다(평소 = 조회마다 한 번).
//    🔵 남는 것 = 서버 쪽 어긋남: 봉투는 모든 표 뒤에 가고(push 가 끝나는 중) 다 가지 못한 표의 봉투는 보류된다(R293) — 그동안 새 행 옆의
//    옛 기준 시각(더 낡아 보인다 — 안전한 쪽)은 그대로 낸다 · 0행 옆의 옛 봉투는 창구가 부재로 낸다(0행에는 견줄 것이 없다).
// 🔴 🆕 R345(01 §8 미결 313) 한 번 읽는 짝(`selectPair`)도 같은 길 — 시리즈 = 머리(`rm_performance_series`) → 점 → 머리. 머리도
//    push 마다 판이 커진다(표마다 새 `row_version`). 서버는 점 → 머리 차례로 받으므로(계약 표 차례) 덜 끝난 push(새 점 · 옛 머리)는
//    앞뒤 머리가 같아 그대로 남는다(옛 머리의 기준 시각 = 더 낡아 보이는 쪽).
// 🔴 0행 = «없다»가 아니라 «안 보인다»일 수 있다: 폐기된 기기는 RLS(`ReadModelRls.selectUsing`)로 모든 `rm_*` 가 0행이다 →
//    0행이면 자기 기기 행을 읽어 행이 없거나 ACTIVE 뷰어가 아니면 `revoked`(R277 VC6 과 같은 판정 — HTTP 상태로 짓지 않는다 · K365).
//    그 확인을 못 읽으면 0행도 내지 않는다(그 실패 그대로 — 가르지 못한 빈 목록을 «없음»으로 그리지 않는다).
// 🔴 실패 = `ReadModelSourceFailure` 하나 — 토큰 · 주소 · 키 · 행 값 0 · `FormatException` 0(게이트 업데이트 안내로 새지 않게).
// 🆕 R354(01 §8 미결 400 ⓐ · 계약 v1.51 K485) 운영 폰 «지금 실행 모드» 판정 구독(`watchCommandGate`) — 읽기 모델 표가 아닌 배치 D
//    `operator_run_mode` → `operator_lease` 를 같은 주기 · 멈춤 · 취소 · 403 · 폐기 확인 길로 읽는다(차례 · 판정 = `viewer_command_gate.dart`).
// 🆕 R357(01 §8 미결 413 ⓐ) 같은 읽기를 화면 모드와 견주기 전 값으로도 낸다(`watchRunMode`) — 뷰어 조립이 이 하나를 듣고 화면 모드를
//    따르게 하며 명령 판정도 그 값으로 견준다(한 주기 읽기 한 벌 · `watchCommandGate` = 그 위 견줌).

import 'dart:async';
import 'dart:convert';

import 'package:domain_contracts/domain_contracts.dart'
    show OperatorRunModeColumns, OpsPushTables, ReadModelTable, RunMode;

import '../read_model_rows.dart' show ReadModelRow;
import '../read_model_source.dart'
    show
        ReadModelDateSpan,
        ReadModelOrder,
        ReadModelPair,
        ReadModelQuery,
        ReadModelSource,
        ReadModelSourceFailure,
        ReadModelSourceFailureKind;
import 'viewer_command_gate.dart'
    show
        ViewerCommandGate,
        ViewerRunModeRead,
        viewerCommandGateFor,
        viewerLeaseEpochColumn,
        viewerLeaseTable,
        viewerRunModeReadOf,
        viewerRunModeUnknownOf;
import 'viewer_rest.dart';

/// 배치 D 표 이름(계약 `ddl/batch_d_supabase.sql` — 시험이 원문과 대조).
const String _kDeviceTable = 'app_device';

/// 서버(PostgREST)가 이 물음을 받아들이지 않았다 — 본문의 오류 코드(`PGRST205` 표 없음 · SQLSTATE `42703` 열 없음 …)로만 안다.
/// 상태만 같은 남의 응답(와이파이 로그인 쪽 404 HTML · 관문의 숫자 코드)은 코드 글자가 없다.
final RegExp _serverCode = RegExp(r'^(PGRST\d{3}|[0-9A-Z]{5})$');

/// [_serverCode] 가 «물음이 서버 꼴과 맞지 않는다»를 뜻하는 상태(표 · 열 · 형 · 스키마).
const Set<int> _kSchemaStatuses = <int>{400, 404, 406};

/// 읽기 주기 — [ViewerReadSource.pollInterval] 의 기본값(R277 VC7 · R294) · 🆕 R370 뷰어 앱의 화면 시계 주기도 이 값을 쓴다
/// (01 §8 미결 403 — 새 수치 0 · 읽기보다 잦게 볼 까닭이 없다).
const Duration kViewerReadPollInterval = Duration(seconds: 15);

/// 🆕 뷰어 읽기 원천 실물 — 원천 = [ViewerRest](같은 세션).
final class ViewerReadSource implements ReadModelSource {
  /// 만든다 — [pollInterval] = [watch] 가 다시 읽는 간격(`ViewerCommandApi.pollInterval` 과 같은 기본값 · R277 VC7).
  ViewerReadSource(this._rest, {this.pollInterval = kViewerReadPollInterval});

  final ViewerRest _rest;

  /// 토큰을 새로 받아도 403 이었던 표 — 그 표가 다시 읽힐 때까지 403 에 토큰을 새로 받지 않는다(표 권한이 없으면(01 §8 미결 271)
  /// 새 토큰도 소용없다 · 주기 읽기가 새로고침을 쏟아붓지 않게). 401 은 늘 새로 받는다(토큰 만료).
  final Set<String> _forbidden = <String>{};

  /// [watch] 읽기 간격(듣는 동안만 · 앞 읽기가 끝난 뒤부터 잰다).
  final Duration pollInterval;

  @override
  Future<List<ReadModelRow>> select(ReadModelQuery query) =>
      _read(query, () => true);

  /// 듣자마자 한 번 읽고 [pollInterval] 마다 다시 읽는다 — 값이 바뀔 때만 낸다.
  ///
  /// 읽기 실패 = 오류 하나 내고 다음 주기에 다시(닫지 않는다) · 🔴 오류 뒤 첫 성공은 값이 같아도 낸다(내지 않으면 받는 쪽이 오류에
  /// 머문다 — 게이트도). 멈춤(pause) = 새로 청하지 않는다(남은 쪽도) · 다시 들으면 밀린 읽기 한 번(처음부터). 취소 = 곧바로
  /// 끝난다(받던 응답은 버리고 남은 쪽은 읽지 않는다).
  @override
  Stream<List<ReadModelRow>> watch(ReadModelQuery query) =>
      _poll((bool Function() wanted, _) => _read(query, wanted));

  /// 🆕 R310 한 주기에 봉투 → 행 → 봉투(이 파일 머리) — 주기 · 멈춤 · 취소 · 오류 = [watch] 와 같은 길([_poll]).
  @override
  Stream<ReadModelPair> watchPair(
    ReadModelQuery rows,
    ReadModelQuery envelope,
  ) => _poll(
    (bool Function() wanted, List<List<ReadModelRow>>? last) =>
        _readPair(rows, envelope, wanted, last),
  ).map((List<List<ReadModelRow>> pair) => (rows: pair[0], envelope: pair[1]));

  /// 🆕 R345(01 §8 미결 313) 한 번 = 머리 → 행 → 머리([watchPair] 한 주기와 같은 길 — 지난 짝 없음 = 늘 뒤 머리까지 묻는다) ·
  /// 앞뒤 머리가 다르면 새 머리로 한 번 더 · 또 다르면 `unsteady`.
  @override
  Future<ReadModelPair> selectPair(
    ReadModelQuery rows,
    ReadModelQuery envelope,
  ) async {
    final List<List<ReadModelRow>> pair = await _readPair(
      rows,
      envelope,
      () => true,
      null,
    );
    return (rows: pair[0], envelope: pair[1]);
  }

  /// 🆕 R357(01 §8 미결 413 ⓐ) 운영 폰 «지금 실행 모드» 읽기를 구독한다 — 화면 모드와 견주기 전(화면 모드를 정하는 쪽이 듣는다).
  ///
  /// 한 주기 = `operator_run_mode` → `operator_lease`(차례 = `viewer_command_gate.dart` 머리 · 행 0 = 폐기 확인 뒤 리스를 묻지 않는다) ·
  /// 주기 · 멈춤 · 취소 = [watch] 와 같은 길. 🔴 값만 낸다(오류 0) — 읽지 못함 = 모름 값(`schema` = 서버 칸 없음 · 그 밖 = 못 읽음) ·
  /// 읽기가 바뀔 때만 낸다.
  Stream<ViewerRunModeRead> watchRunMode() =>
      _poll((bool Function() wanted, _) => _readRunMode(wanted))
          .transform(
            StreamTransformer<
              List<List<ReadModelRow>>,
              ViewerRunModeRead
            >.fromHandlers(
              handleData:
                  (
                    List<List<ReadModelRow>> read,
                    EventSink<ViewerRunModeRead> sink,
                  ) => sink.add(
                    viewerRunModeReadOf(
                      runModeRows: read[0],
                      leaseRows: read[1],
                    ),
                  ),
              handleError: (
                Object e,
                StackTrace _,
                EventSink<ViewerRunModeRead> sink,
              ) => sink.add(viewerRunModeUnknownOf(e)),
            ),
          )
          .distinct();

  /// 🆕 R354(01 §8 미결 400 ⓐ · K485) 운영 폰 «지금 실행 모드» 판정을 구독한다 — [screenMode] = 화면 모드.
  ///
  /// 🆕 R357 = [watchRunMode] 를 [screenMode] 와 견준 것(`viewerCommandGateFor`) — 주기 · 멈춤 · 취소 · 값만 · 판정이 바뀔 때만 = 그대로.
  Stream<ViewerCommandGate> watchCommandGate(RunMode screenMode) =>
      watchRunMode()
          .map(
            (ViewerRunModeRead read) => viewerCommandGateFor(screenMode, read),
          )
          .distinct();

  /// 실행 모드 행 → 리스 행(이 차례 그대로 · 바꾸지 말 것 — `viewer_command_gate.dart` 머리).
  Future<List<List<ReadModelRow>>> _readRunMode(bool Function() wanted) async {
    final List<ReadModelRow> mode = await _rows(
      OpsPushTables.operatorRunMode,
      <String, String>{
        'select':
            '${OperatorRunModeColumns.runMode},'
            '${OperatorRunModeColumns.leaseEpoch}',
      },
      wanted,
    );
    if (mode.isEmpty) {
      // 폐기된 기기 = RLS 로 0행 — «아직 올리지 않음»으로 둔갑하지 않게(읽기 모델 0행과 같은 판정).
      await _rejectRevoked(wanted);
      return <List<ReadModelRow>>[mode, const <ReadModelRow>[]];
    }
    final List<ReadModelRow> lease = await _rows(
      viewerLeaseTable,
      const <String, String>{'select': viewerLeaseEpochColumn},
      wanted,
    );
    return <List<ReadModelRow>>[mode, lease];
  }

  /// 배치 D 표 한 번(쪽 나눔 0 — 한 행 표) · 200 아님 = 그 실패 · JSON 행 아님 = `badResponse`.
  Future<List<ReadModelRow>> _rows(
    String table,
    Map<String, String> params,
    bool Function() wanted,
  ) async {
    final ViewerRestResult r = await _get(table, params, wanted);
    if (r.statusCode != 200) throw _failureOf(r);
    final List<ReadModelRow>? rows = r.rows;
    if (rows == null) {
      throw const ReadModelSourceFailure(
        ReadModelSourceFailureKind.badResponse,
        statusCode: 200,
      );
    }
    return rows;
  }

  /// 주기 읽기 — [read] 에 마지막으로 낸 값(없음 · 오류 뒤 = null)을 준다.
  Stream<T> _poll<T extends List<Object?>>(
    Future<T> Function(bool Function() wanted, T? last) read,
  ) {
    late final StreamController<T> out;
    Timer? timer;
    bool live = true;
    bool paused = false;
    bool due = false;
    T? last;

    late final Future<void> Function() tick;

    /// 밀린 읽기가 있으면 한다(멈춰 있으면 다시 들을 때).
    void catchUp() {
      if (!due || paused) return;
      due = false;
      unawaited(tick());
    }

    tick = () async {
      try {
        final T? before = last;
        final T now = await read(() => live && !paused, before);
        if (!live) return;
        if (before == null || !_sameJson(before, now)) {
          last = now;
          out.add(now);
        }
      } on _NotWanted {
        if (!live) return;
        due = true; // 나눠 읽던 중에 멈췄다 — 다시 들으면 처음부터.
        catchUp();
        return;
      } on Object catch (e, st) {
        if (!live) return;
        last = null;
        out.addError(e, st);
      }
      timer = Timer(pollInterval, () {
        due = true;
        catchUp();
      });
    };

    out = StreamController<T>(
      onListen: () => unawaited(tick()),
      onPause: () => paused = true,
      onResume: () {
        paused = false;
        catchUp();
      },
      onCancel: () {
        live = false;
        timer?.cancel();
        unawaited(out.close()); // 기다리지 않는다 — 취소는 곧바로 끝난다.
      },
    );
    return out.stream;
  }

  // ───── 읽기 ─────

  /// 🆕 R310 한 시점의 짝(행 · 봉투) — [last] = 지난 짝(그대로면 뒤 봉투를 묻지 않는다).
  Future<List<List<ReadModelRow>>> _readPair(
    ReadModelQuery rows,
    ReadModelQuery envelope,
    bool Function() wanted,
    List<List<ReadModelRow>>? last,
  ) async {
    List<ReadModelRow> before = await _read(envelope, wanted);
    for (int turn = 0; turn < 2; turn++) {
      final List<List<ReadModelRow>> pair = <List<ReadModelRow>>[
        await _read(rows, wanted),
        before,
      ];
      if (last != null && _sameJson(last, pair)) return pair;
      final List<ReadModelRow> after = await _read(envelope, wanted);
      if (_sameJson(before, after)) return pair;
      before = after; // 행을 읽는 사이 봉투가 바뀌었다 — 새 봉투로 한 번만 더.
    }
    throw const ReadModelSourceFailure(ReadModelSourceFailureKind.unsteady);
  }

  Future<List<ReadModelRow>> _read(
    ReadModelQuery q,
    bool Function() wanted,
  ) async {
    if (q.limit == 0) return const <ReadModelRow>[];
    final Map<String, String> params = _paramsOf(q);
    // 나눠 읽는 사이 바뀌었으면 처음부터 한 번만 더.
    final List<ReadModelRow>? rows =
        await _collect(q, params, wanted) ?? await _collect(q, params, wanted);
    if (rows == null) {
      throw const ReadModelSourceFailure(ReadModelSourceFailureKind.unsteady);
    }
    if (rows.isEmpty) await _rejectRevoked(wanted);
    return rows;
  }

  /// 한 시점의 행 전부 · null = 나눠 읽는 사이 바뀌었다.
  Future<List<ReadModelRow>?> _collect(
    ReadModelQuery q,
    Map<String, String> params,
    bool Function() wanted,
  ) async {
    final int? limit = q.limit;
    final List<_Page> pages = <_Page>[];
    int got = 0;
    while (true) {
      final _Page? p = await _page(
        q,
        params,
        wanted,
        offset: got,
        limit: limit == null ? null : limit - got,
      );
      // 그 자리가 사라졌다 · 전체 개수가 달라졌다 = 첫 쪽과 다른 장면(더 읽지 않는다 — 늘기만 하는 목록에 끝없이 묻지 않게).
      if (p == null || (pages.isNotEmpty && p.total != pages.first.total)) {
        return null;
      }
      pages.add(p);
      got += p.rows.length;
      final int want = limit == null || limit > p.total ? p.total : limit;
      if (got >= want) break;
      if (p.rows.isEmpty) return null; // 더 있다는데 오지 않았다.
    }
    // 앞쪽들을 다시 읽어 마지막 쪽과 같은 시점인지 본다(쪽이 하나면 볼 것이 없다 — 이 파일 머리).
    final int total = pages.first.total;
    int offset = 0;
    for (final _Page p in pages.take(pages.length - 1)) {
      final _Page? again = await _page(
        q,
        params,
        wanted,
        offset: offset,
        limit: p.rows.length,
      );
      if (again == null ||
          again.total != total ||
          !_sameJson(again.rows, p.rows)) {
        return null;
      }
      offset += p.rows.length;
    }
    if (pages.length > 1) {
      final Set<String> keys = <String>{};
      for (final _Page p in pages) {
        for (final ReadModelRow r in p.rows) {
          final String key = jsonEncode(<Object?>[
            for (final String k in q.table.keyColumns) r[k],
          ]);
          if (!keys.add(key)) return null;
        }
      }
    }
    return List<ReadModelRow>.unmodifiable(<ReadModelRow>[
      for (final _Page p in pages) ...p.rows,
    ]);
  }

  /// 한 쪽 · null = 그 자리가 이제 없다(416 — 앞 쪽을 읽은 뒤 줄었다).
  Future<_Page?> _page(
    ReadModelQuery q,
    Map<String, String> params,
    bool Function() wanted, {
    required int offset,
    required int? limit,
  }) async {
    final ViewerRestResult r = await _get(
      q.table.name,
      <String, String>{
        ...params,
        if (offset > 0) 'offset': '$offset',
        if (limit != null) 'limit': '$limit',
      },
      wanted,
      prefer: 'count=exact',
    );
    final int? status = r.statusCode;
    if (status == 416 && offset > 0) return null;
    if (status != 200 && status != 206) throw _failureOf(r);
    final List<ReadModelRow>? rows = r.rows;
    final _Range? range = _Range.tryParse(r.contentRange);
    // 전체 개수 없음 · 자리가 행과 다름 · 청한 것보다 많음 = 응답 꼴 아님(잘린 · 남의 응답일 수 있다).
    if (rows == null ||
        range == null ||
        range.length != rows.length ||
        (rows.isNotEmpty && range.first != offset) ||
        range.first + range.length > range.total ||
        (limit != null && rows.length > limit)) {
      throw ReadModelSourceFailure(
        ReadModelSourceFailureKind.badResponse,
        statusCode: status,
      );
    }
    return _Page(rows, range.total);
  }

  /// 0행 뒤 — 자기 기기 행이 없거나 ACTIVE 뷰어가 아니면 던진다(R277 VC6 과 같은 판정).
  Future<void> _rejectRevoked(bool Function() wanted) async {
    final String? deviceId;
    try {
      deviceId = await _rest.session.deviceId().timeout(_rest.timeout);
    } on Object {
      // 🆕 R298 세션이 지금은 못 준다(보관소 · 상한) — «페어링 전»이 아니다(잠시 뒤 다시).
      throw const ReadModelSourceFailure(ReadModelSourceFailureKind.network);
    }
    if (deviceId == null || deviceId.isEmpty) {
      throw const ReadModelSourceFailure(ReadModelSourceFailureKind.notPaired);
    }
    final ViewerRestResult r = await _get(_kDeviceTable, <String, String>{
      'device_id': 'eq.$deviceId',
      'select': 'owner_uid,role,status',
    }, wanted);
    if (r.statusCode != 200) throw _failureOf(r);
    final List<ReadModelRow>? rows = r.rows;
    if (rows == null) {
      throw const ReadModelSourceFailure(
        ReadModelSourceFailureKind.badResponse,
        statusCode: 200,
      );
    }
    final ReadModelRow? d = rows.length == 1 ? rows.single : null;
    final Object? owner = d?['owner_uid'];
    if (d == null ||
        d['role'] != 'viewer' ||
        d['status'] != 'ACTIVE' ||
        owner is! String ||
        owner.isEmpty) {
      throw const ReadModelSourceFailure(ReadModelSourceFailureKind.revoked);
    }
  }

  Future<ViewerRestResult> _get(
    String table,
    Map<String, String> params,
    bool Function() wanted, {
    String? prefer,
  }) async {
    if (!wanted()) throw const _NotWanted(); // 취소 · 멈춤 — 더 청하지 않는다.
    try {
      final ViewerRestResult r = await _rest.select(
        table,
        params,
        prefer: prefer,
        refreshOnForbidden: !_forbidden.contains(table),
      );
      switch (r.statusCode) {
        case 403:
          _forbidden.add(table);
        case 200 || 206:
          _forbidden.remove(table);
      }
      return r;
    } on Object {
      // 호출기가 예외를 내면(틀린 주소의 ArgumentError 등) 그 글자에 주소가 실린다 → 버리고 «닿지 못했다».
      return const ViewerRestResult.failed(ViewerRestFailure.network);
    }
  }

  static ReadModelSourceFailure _failureOf(ViewerRestResult r) {
    switch (r.failure) {
      case ViewerRestFailure.notPaired:
        return const ReadModelSourceFailure(
          ReadModelSourceFailureKind.notPaired,
        );
      case ViewerRestFailure.notSignedIn:
        return const ReadModelSourceFailure(
          ReadModelSourceFailureKind.notSignedIn,
        );
      case ViewerRestFailure.network:
        return const ReadModelSourceFailure(ReadModelSourceFailureKind.network);
      case null:
        final int c = r.statusCode!;
        return ReadModelSourceFailure(
          c == 401 || c == 403
              ? ReadModelSourceFailureKind.unauthorized
              : c >= 500
              ? ReadModelSourceFailureKind.server
              : _kSchemaStatuses.contains(c) &&
                    _serverCode.hasMatch(_errorCodeOf(r.body) ?? '')
              ? ReadModelSourceFailureKind.schema
              : ReadModelSourceFailureKind.badResponse,
          statusCode: c,
        );
    }
  }
}

/// 취소 · 멈춘 watch(내부 신호 — 밖으로 나가지 않는다).
final class _NotWanted implements Exception {
  const _NotWanted();
}

/// 받은 한 쪽.
final class _Page {
  const _Page(this.rows, this.total);

  final List<ReadModelRow> rows;

  /// 조건에 맞는 전체 개수(쪽 · 상한과 무관).
  final int total;
}

/// `Content-Range` — `첫-끝/전체` · 빈 쪽 = `*/전체`(전체 모름 `/*` = 꼴 아님).
final class _Range {
  const _Range(this.first, this.length, this.total);

  static final RegExp _re = RegExp(r'^(?:(\d+)-(\d+)|\*)/(\d+)$');

  static _Range? tryParse(String? text) {
    final RegExpMatch? m = text == null ? null : _re.firstMatch(text);
    if (m == null) return null;
    final int? total = int.tryParse(m.group(3)!);
    final String? from = m.group(1);
    if (total == null) return null;
    if (from == null) return _Range(0, 0, total);
    final int? first = int.tryParse(from);
    final int? last = int.tryParse(m.group(2)!);
    if (first == null || last == null) return null;
    return _Range(first, last - first + 1, total);
  }

  final int first;
  final int length;
  final int total;
}

/// 조회 → PostgREST 질의(개수 · 자리는 쪽마다 따로).
Map<String, String> _paramsOf(ReadModelQuery q) {
  final List<String> conds = <String>[
    for (final MapEntry<String, Object?> e in q.equals.entries)
      e.value == null
          ? '${e.key}.is.null'
          : '${e.key}.eq.${_literal(q, e.key, e.value!)}',
    for (final String c in q.notNull) '$c.not.is.null',
    for (final MapEntry<String, ReadModelDateSpan> e in q.between.entries) ...[
      '${e.key}.gte.${_literal(q, e.key, e.value.from.yyyyMmDd)}',
      '${e.key}.lte.${_literal(q, e.key, e.value.to.yyyyMmDd)}',
    ],
    // 값 하나 = 같음 — PostgREST 는 `in.("")` 하나를 «빈 목록»(0행)으로 읽는다(원문 `In [""]`).
    for (final MapEntry<String, List<Object>> e in q.within.entries)
      e.value.length == 1
          ? '${e.key}.eq.${_literal(q, e.key, e.value.single)}'
          : '${e.key}.in.(${e.value.map((Object v) => _literal(q, e.key, v)).join(',')})',
  ];
  return <String, String>{
    'select': '*',
    if (conds.isNotEmpty) 'and': '(${conds.join(',')})',
    'order': _orderOf(q),
  };
}

/// 차례 + 키 열(동률을 가른다 — 쪽 사이에 같은 차례 값이 자리를 바꾸지 않게).
String _orderOf(ReadModelQuery q) {
  final ReadModelTable t = q.table;
  final Set<String> named = <String>{
    for (final ReadModelOrder o in q.orderBy) o.column,
  };
  return <String>[
    for (final ReadModelOrder o in q.orderBy)
      '${o.column}.${o.descending ? 'desc' : 'asc'}',
    for (final String k in t.keyColumns)
      if (!named.contains(k)) '$k.asc',
  ].join(',');
}

/// 조건 값 → 글자. 글자 = 큰따옴표(`"` · `\` 만 `\` 로) · 수 · 참거짓 = 그대로. 🔴 그 밖 = [ArgumentError](값은 싣지 않는다) —
/// NUL 이 든 글자도(Postgres 글자에 없는 값인데 PostgREST 는 목록 안에서 그 뒤를 잘라 다른 값과 맞춘다).
String _literal(ReadModelQuery q, String column, Object value) {
  if (value is String && !value.contains('\u0000')) {
    final String escaped = value.replaceAllMapped(
      RegExp(r'["\\]'),
      (Match m) => '\\${m.group(0)}',
    );
    return '"$escaped"';
  }
  if (value is bool || (value is num && value.isFinite)) return '$value';
  throw ArgumentError(
    '${q.table.name}.$column: 조건 값은 글자(NUL 없는) · 유한한 수 · 참거짓 · null 만',
  );
}

/// 오류 본문(`{"code": …}`)의 코드 — 객체가 아니거나 글자가 아니면 null.
String? _errorCodeOf(String? body) {
  if (body == null) return null;
  Object? decoded;
  try {
    decoded = jsonDecode(body);
  } on FormatException {
    return null;
  }
  if (decoded is! Map<String, Object?>) return null;
  final Object? code = decoded['code'];
  return code is String ? code : null;
}

/// JSON 값이 같은가(차례 포함 — 목록 차례가 바뀌면 다른 값이다).
bool _sameJson(Object? a, Object? b) {
  if (a is Map<String, Object?> && b is Map<String, Object?>) {
    return a.length == b.length &&
        a.entries.every(
          (MapEntry<String, Object?> e) =>
              b.containsKey(e.key) && _sameJson(e.value, b[e.key]),
        );
  }
  if (a is List<Object?> && b is List<Object?>) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (!_sameJson(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}
