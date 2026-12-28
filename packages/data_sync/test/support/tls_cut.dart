// R463(미결 628) 시험 받침 — 보안 연결(TLS)을 맺다가 끊는 이 PC 안의 서버 · 인증서가 틀렸을 때 Dart 가 던지는 것.
//
// broker_gateway `kis_rest_client_test.dart` 의 621 시험과 같은 꼴이다(바깥 요청 0).

import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

/// 인사(ClientHello)를 받자마자 끊는 서버.
class CutTlsServer {
  CutTlsServer._(this._server) {
    _server.listen((Socket s) {
      s.listen((_) {
        cuts++;
        s.destroy();
      }, onError: (_) {});
    });
  }

  /// 연다.
  static Future<CutTlsServer> start() async =>
      CutTlsServer._(await ServerSocket.bind(InternetAddress.loopbackIPv4, 0));

  final ServerSocket _server;
  final IOClient _client = IOClient();

  /// 끊은 수.
  int cuts = 0;

  /// 진짜 소켓으로 맺다가 끊긴다(`HandshakeException` · http 가 감싸지 않는다).
  Future<http.Response> cut(String method) async => http.Response.fromStream(
    await _client.send(
      http.Request(method, Uri.parse('https://127.0.0.1:${_server.port}/x')),
    ),
  );

  /// 닫는다.
  Future<void> close() async {
    _client.close();
    await _server.close();
  }
}

/// 인증서가 틀렸을 때 Dart 가 던지는 것 — 첫째 = 2026-12-28 이 PC 에서 잰 글자 그대로(R451 · `CertificateException` 이 아니다).
const List<Exception> kBadCertificates = <Exception>[
  HandshakeException(
    'Handshake error in client (OS Error: \n'
    '\tCERTIFICATE_VERIFY_FAILED: unable to get local issuer certificate'
    '(../../third_party/boringssl/src/ssl/handshake.cc:320))',
  ),
  CertificateException('틀린 인증서'),
];
