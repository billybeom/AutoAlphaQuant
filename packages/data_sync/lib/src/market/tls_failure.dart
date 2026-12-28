// 보안 연결(TLS) 실패 가르기 — 잠깐 끊긴 것(다시 물을 만하다)과 인증서가 틀린 것(되풀이해도 같다) · 🆕 R463(미결 628).
//
// 🔵 `package:http` 는 `SocketException` 만 `ClientException` 으로 감싸고 보안 연결 실패는 그대로 던진다 — 그래서 http 를 쓰는 곳마다
//    `on TlsException` 이 따로 있어야 한다. broker_gateway `KisRestClient`(R451 · 미결 621)와 같은 규칙이다(그쪽은 의존 방향 때문에 제 것을 쓴다).

import 'dart:io' show CertificateException, TlsException;

/// 인증서가 틀렸나(발급자 · 이름 · 기한) — 거짓이면 연결을 맺다가 끊긴 것이다.
///
/// 🔴 종류만으로는 가를 수 없다 — Dart 는 틀린 인증서도 `HandshakeException` 으로 던지고 까닭을 글자로만 적는다(2026-12-28 실측 · R451).
/// 글자는 보기만 하고 문구에 싣지 않는다.
bool isBadCertificate(TlsException e) =>
    e is CertificateException || '$e'.contains('CERTIFICATE_VERIFY_FAILED');
