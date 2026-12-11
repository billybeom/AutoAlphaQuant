// 🆕 R345(01 §8 미결 288 ⓒ · 설계 13 §8 R345) — 데이터 요청(읽기 · 넣기 · RPC)은 상한을 넘기면 **끊는다**.
//
// 🔴 시간 초과는 기다림만 그만둔다 — 요청이 남으면 망이 멎은 동안 주기 읽기가 버린 요청(소켓)이 쌓인다. 끊는 요청(`AbortableRequest`)은
//    조립 앱이 넣는 클라이언트의 연결 · 유휴 상한에 기대지 않는다.
// 🔴 `MockClient` 는 끊는 신호를 버리므로 클라이언트를 손으로 짓는다(`fake_gotrue.dart` 와 같은 꼴) — 떠 있는 요청 · 끊긴 요청을 센다.

import 'dart:async';
import 'dart:convert';

import 'package:domain_contracts/domain_contracts.dart';
import 'package:http/http.dart' as http;
import 'package:read_model_client/read_model_client.dart';
import 'package:test/test.dart';

import 'support/fake_postgrest.dart';

/// 답을 손에 쥔 서버 — [answer] 가 null 이면 끊길 때까지 답하지 않는다.
final class _HangingClient extends http.BaseClient {
  final List<http.BaseRequest> requests = <http.BaseRequest>[];

  /// 요청마다 답(차례 = 0부터) · null = 답하지 않음(끊길 때까지).
  http.Response? Function(int index)? answer;

  /// 머리는 곧바로 · 본문은 끊길 때까지 멈춘다.
  bool stallBody = false;

  int inFlight = 0;
  int maxInFlight = 0;
  int aborted = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest r) async {
    final int index = requests.length;
    requests.add(r);
    r.finalize();
    inFlight++;
    if (inFlight > maxInFlight) maxInFlight = inFlight;
    final Completer<void> cut = Completer<void>();
    if (r case http.Abortable(:final Future<void> abortTrigger?)) {
      unawaited(abortTrigger.then((_) => cut.complete()));
    }
    void land() {
      inFlight--;
    }

    final http.Response? res = answer?.call(index);
    if (res != null && !stallBody) {
      land();
      return http.StreamedResponse(
        Stream<List<int>>.value(res.bodyBytes),
        res.statusCode,
        headers: res.headers,
        request: r,
      );
    }
    if (res != null && stallBody) {
      // 머리는 왔다 · 본문은 끊길 때까지 오지 않는다.
      final StreamController<List<int>> chunks = StreamController<List<int>>();
      unawaited(
        cut.future.then((_) {
          aborted++;
          land();
          chunks.addError(http.RequestAbortedException(r.url));
          unawaited(chunks.close());
        }),
      );
      return http.StreamedResponse(
        chunks.stream,
        res.statusCode,
        headers: res.headers,
        request: r,
      );
    }
    await cut.future;
    aborted++;
    land();
    throw http.RequestAbortedException(r.url);
  }
}

http.Response _rows(Object? rows) => http.Response.bytes(
  utf8.encode(jsonEncode(rows)),
  200,
  headers: const <String, String>{'content-range': '0-0/1'},
);

void main() {
  late _HangingClient client;
  late FakeSession session;

  ViewerRest make({Duration timeout = const Duration(milliseconds: 5)}) =>
      ViewerRest(client, session, timeout: timeout);

  setUp(() {
    client = _HangingClient();
    session = FakeSession();
  });

  group('상한을 넘긴 요청 = 끊는다', () {
    for (final (String name, Future<ViewerRestResult> Function(ViewerRest) call)
        in <(String, Future<ViewerRestResult> Function(ViewerRest))>[
          (
            '읽기(GET)',
            (ViewerRest rest) =>
                rest.select('rm_alert', const <String, String>{'select': '*'}),
          ),
          (
            '넣기(POST)',
            (ViewerRest rest) =>
                rest.insert('command_queue', const <String, Object?>{'a': 1}),
          ),
          (
            'RPC(POST)',
            (ViewerRest rest) => rest.rpc(
              'command_status',
              const <String, Object?>{'ids': <String>[]},
            ),
          ),
        ]) {
      test('$name — 답이 없으면 상한 뒤 닿지 못함 · 그 요청을 끊는다 · 떠 있는 요청 0', () async {
        final ViewerRestResult r = await call(make());
        await pumpEventQueue();
        expect(r.failure, ViewerRestFailure.network);
        expect(client.requests, hasLength(1));
        expect(client.requests.single, isA<http.Abortable>());
        expect(client.aborted, 1);
        expect(client.inFlight, 0);
      });
    }

    test('머리만 오고 본문이 멎어도 끊는다(본문까지 받아야 «받았다»)', () async {
      client
        ..answer = ((_) => _rows(<Object?>[]))
        ..stallBody = true;
      final ViewerRestResult r = await make().select(
        'rm_alert',
        const <String, String>{'select': '*'},
      );
      await pumpEventQueue();
      expect(r.failure, ViewerRestFailure.network);
      expect(client.aborted, 1);
      expect(client.inFlight, 0);
    });

    test('상한 안에 답하면 끊지 않는다 — 상한이 지난 뒤에도(늦은 신호 0)', () async {
      client.answer = (_) => _rows(<Object?>[
        <String, Object?>{'a': '한글'},
      ]);
      final ViewerRestResult r = await make(
        timeout: const Duration(milliseconds: 20),
      ).select('rm_alert', const <String, String>{'select': '*'});
      expect(r.statusCode, 200);
      expect(r.rows, <Object?>[
        <String, Object?>{'a': '한글'},
      ]);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(client.aborted, 0);
    });

    test('401 뒤 새 토큰으로 한 번 더 — 그 둘째 요청이 멎으면 그것만 끊는다(첫 요청은 이미 받았다)', () async {
      client.answer = (int i) =>
          i == 0 ? http.Response('{"code":"PGRST301"}', 401) : null;
      final ViewerRestResult r = await make().select(
        'rm_alert',
        const <String, String>{'select': '*'},
      );
      await pumpEventQueue();
      expect(r.failure, ViewerRestFailure.network);
      expect(client.requests, hasLength(2));
      expect(session.refreshes, 1);
      expect(client.aborted, 1);
      expect(client.inFlight, 0);
    });

    test(
      '🔴 망이 멎은 동안 주기 읽기 — 떠 있는 요청이 쌓이지 않는다(끊긴 수 = 보낸 수 · 동시에 하나)',
      () async {
        final ViewerReadSource source = ViewerReadSource(
          make(),
          pollInterval: const Duration(milliseconds: 1),
        );
        final List<Object> events = <Object>[];
        final StreamSubscription<List<ReadModelRow>> sub = source
            .watch(
              ReadModelQuery(
                ReadModelTables.alert,
                equals: const <String, Object?>{'mode': 'LIVE'},
              ),
            )
            .listen(events.add, onError: events.add);
        while (events.length < 5) {
          await Future<void>.delayed(const Duration(milliseconds: 1));
        }
        await sub.cancel();
        await Future<void>.delayed(const Duration(milliseconds: 30));
        expect(events, everyElement(isA<ReadModelSourceFailure>()));
        expect(client.maxInFlight, 1);
        expect(client.inFlight, 0);
        expect(client.aborted, client.requests.length);
      },
    );
  });

  group('요청 꼴 — 끊는 요청이 되어도 앞과 같다', () {
    setUp(() => client.answer = (_) => _rows(<Object?>[]));

    test('읽기 — GET · 머리 넷 · 질의 그대로 · 넘겨 주기를 따르지 않는다', () async {
      await make().select('rm_alert', const <String, String>{
        'select': '*',
        'and': '(mode.eq."LIVE")',
      }, prefer: 'count=exact');
      final http.BaseRequest r = client.requests.single;
      expect(r.method, 'GET');
      expect(r.url.path, '/rest/v1/rm_alert');
      expect(r.url.queryParameters, <String, String>{
        'select': '*',
        'and': '(mode.eq."LIVE")',
      });
      expect(r.followRedirects, isFalse);
      expect(r.headers, <String, String>{
        'apikey': 'sb_publishable_SECRET',
        'authorization': 'Bearer tok-SECRET-1',
        'content-type': 'application/json',
        'prefer': 'count=exact',
      });
      expect(r.contentLength, 0);
    });

    test('넣기 · RPC — POST · 본문 = JSON(UTF-8) · 내용 형 = http.post 가 짓던 것과 같다 · 넘겨 주기 0', () async {
      // 앞(`http.post`)과 같은 길 — 머리 다음에 글자 본문(이 `http` 판이 charset 을 붙이는지는 판이 정한다).
      final String contentType =
          (http.Request('POST', Uri.parse('https://x.test/'))
                ..headers['content-type'] = 'application/json'
                ..body = '{}')
              .headers['content-type']!;
      await make().insert('command_queue', const <String, Object?>{
        'payload': <String, Object?>{'글': '한'},
      });
      await make().rpc('command_status', const <String, Object?>{
        'ids': <String>['x'],
      });
      final List<http.BaseRequest> rs = client.requests;
      expect(
        <String>[for (final http.BaseRequest r in rs) r.method],
        <String>['POST', 'POST'],
      );
      expect(rs[0].url.path, '/rest/v1/command_queue');
      expect(rs[1].url.path, '/rest/v1/rpc/command_status');
      expect(rs[0].headers['prefer'], 'return=representation');
      expect(rs[1].headers.containsKey('prefer'), isFalse);
      for (final http.BaseRequest r in rs) {
        expect(r.followRedirects, isFalse);
        expect(r.headers['content-type'], contentType);
        expect(r.headers['authorization'], 'Bearer tok-SECRET-1');
      }
      expect(
        utf8.decode((rs[0] as http.Request).bodyBytes),
        '{"payload":{"글":"한"}}',
      );
      expect(utf8.decode((rs[1] as http.Request).bodyBytes), '{"ids":["x"]}');
    });

    test('받은 3xx = 그 상태 그대로(따라가지 않는다 · 토큰을 다른 곳으로 싣지 않는다)', () async {
      client.answer = (_) => http.Response(
        '',
        302,
        headers: const <String, String>{'location': 'https://elsewhere.test/'},
      );
      final ViewerRestResult r = await make().select(
        'rm_alert',
        const <String, String>{'select': '*'},
      );
      expect(r.statusCode, 302);
      expect(client.requests, hasLength(1));
    });
  });
}
