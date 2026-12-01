// 🆕 E11-viewer-223(01 §8 미결 223 ⓑ · 계약 v1.36 §45 K310) — 목록 창구 = 행 표 + `rm_list_envelope` 그 `list_code` 행.
//
// 🔴 빈 목록에도 봉투가 와야 한다(01 §2-1 · 계약 3조 ③) — 봉투 없이는 목록을 만들지 못한다([listResultOf] 는 봉투를 꼭 받는다 ·
//    빈 상태를 지어내지 않는다).
// 🆕 R297(01 §8 미결 285) — 봉투 **행이 없다** = 부재(`ReadModelRowMissing` — 부르는 창구가 던진다): push 전이거나 그 표의 행이 아직
//    다 가지 않았을 뿐이다(13 R293) · 업데이트로 풀리지 않으므로 게이트를 바꾸지 않는다. 봉투 행이 **있는데** 열 없음 · 꼴 틀림 · 다른
//    창구 = [FormatException] 그대로(게이트 incompatible).
// 🔴 `hasMore` = 뷰어 조회(limit+1 · 01 §4-1 · 열 0) — 행은 «받은 차례 그대로»(차례는 조회가 정한다 · 이 파일은
//    다시 정렬 · 거르기 · 세기를 하지 않는다).
// 🔴 빈 문장 = 전부 엔진 글자(뷰어가 짓지 않는다) · 🆕 R290(계약 v1.39 §48 K340) 차례 = 엔진 그대로:
//    ① 일지 회차 필터가 빔 → `scope_empty_label`(목록 전체가 비어도 이 글자가 먼저) ② 목록 전체가 빔 → `empty_label`
//    (봉투 = 그 창구의 «무필터» 값) ③ 필터가 비웠다 → `filtered_empty_label`. 그 글자가 null = 그 목록에 그 문장 없음 → 다음
//    갈래. 행이 하나라도 있으면 빈 문장 0(행과 봉투는 따로 온다 — 낡은 봉투 글자를 행 옆에 싣지 않는다 · 엔진 일곱 목록이
//    모두 «행 0 일 때만 글자»).

import 'package:domain_contracts/domain_contracts.dart'
    show AsOf, EmptyKind, ListResult, ReadModelListCodes, ReadModelTables;

import 'read_model_rows.dart' show ReadModelRow, decodeReadModelJson;

/// `rm_list_envelope` 한 행(K310).
final class ReadModelListEnvelope {
  /// 봉투를 만든다.
  const ReadModelListEnvelope({
    required this.listCode,
    required this.asOf,
    required this.emptyKind,
    required this.emptyLabel,
    this.filteredEmptyLabel,
    this.scopeEmptyLabel,
  });

  /// 목록 창구 이름(`ReadModelListCodes`).
  final String listCode;

  /// `ListResult.asOf`.
  final AsOf asOf;

  /// `ListResult.emptyKind`.
  final EmptyKind emptyKind;

  /// `ListResult.emptyLabel`(엔진 · 없으면 null).
  final String? emptyLabel;

  /// 🆕 R290(K340) 필터를 건 조회가 빈 때 엔진 문장(없으면 null).
  final String? filteredEmptyLabel;

  /// 🆕 R290(K340) 일지 회차 필터가 빈 때 엔진 문장(없으면 null).
  final String? scopeEmptyLabel;
}

/// `rm_list_envelope` 행 → 봉투. 🔴 [listCode] 와 행의 `list_code` 가 다르거나 꼴이 틀리면 [FormatException].
ReadModelListEnvelope listEnvelopeOfRow(
  ReadModelRow row, {
  required String listCode,
}) {
  final String t = ReadModelTables.listEnvelope.name;
  if (!ReadModelListCodes.all.contains(listCode)) {
    throw ArgumentError.value(listCode, 'listCode', '계약 목록 창구 아님');
  }
  for (final String col in <String>[
    'list_code',
    'as_of',
    'empty_kind',
    'empty_label',
    'filtered_empty_label',
    'scope_empty_label',
  ]) {
    if (!row.containsKey(col)) {
      throw FormatException('$t: 열 $col 없음');
    }
  }
  if (row['list_code'] != listCode) {
    throw FormatException('$t: list_code ${row['list_code']} ≠ $listCode');
  }
  final Object? asOf = row['as_of'];
  if (asOf is! Map<String, Object?>) {
    throw FormatException('$t: as_of 객체 아님');
  }
  final Object? kind = row['empty_kind'];
  EmptyKind? emptyKind;
  for (final EmptyKind k in EmptyKind.values) {
    if (k.wire == kind) emptyKind = k;
  }
  if (emptyKind == null) {
    throw FormatException('$t: empty_kind $kind 모름');
  }
  String? label(String col) => switch (row[col]) {
    null => null,
    final String s => s,
    _ => throw FormatException('$t: $col 글자 아님'),
  };
  return ReadModelListEnvelope(
    listCode: listCode,
    asOf: decodeReadModelJson('$t.as_of', asOf, AsOf.fromJson),
    emptyKind: emptyKind,
    emptyLabel: label('empty_label'),
    filteredEmptyLabel: label('filtered_empty_label'),
    scopeEmptyLabel: label('scope_empty_label'),
  );
}

/// 행(받은 차례 · limit+1 까지 조회한 것) + 봉투 → `ListResult`(K310 · 01 §4-1).
///
/// - [limit] = 창구 인자(null = 목록 전부를 받았다 — jsonb 목록 열 · `hasMore` false).
/// - [filtered] = 봉투의 무필터 기준 밖 조건(기간 · 슬리브 · 종목 · 상태 · 출처 · 회차)이 걸린 조회.
/// - [scoped] = 🆕 R290 회차 필터가 걸린 조회(빈 문장 차례의 맨 앞 — 이 파일 머리).
/// 🔴 [envelope] 는 꼭 있다(빈 목록에도 — 행이 없으면 부르는 창구가 부재로 던진다) · 다른 창구의 봉투 = [FormatException].
ListResult<T> listResultOf<T>({
  required List<T> fetched,
  required ReadModelListEnvelope envelope,
  required String listCode,
  int? limit,
  bool filtered = false,
  bool scoped = false,
}) {
  if (envelope.listCode != listCode) {
    throw FormatException(
      '${ReadModelTables.listEnvelope.name}: 봉투 ${envelope.listCode} ≠ $listCode',
    );
  }
  if (limit != null && limit < 0) {
    throw ArgumentError.value(limit, 'limit', '0 이상이어야 한다');
  }
  final bool hasMore = limit != null && fetched.length > limit;
  final List<T> rows = hasMore
      ? fetched.take(limit).toList(growable: false)
      : List<T>.unmodifiable(fetched);
  return ListResult<T>(
    rows: rows,
    asOf: envelope.asOf,
    emptyKind: envelope.emptyKind,
    emptyLabel: fetched.isNotEmpty
        ? null
        : (scoped ? envelope.scopeEmptyLabel : null) ??
              envelope.emptyLabel ??
              (filtered ? envelope.filteredEmptyLabel : null),
    hasMore: hasMore,
  );
}
