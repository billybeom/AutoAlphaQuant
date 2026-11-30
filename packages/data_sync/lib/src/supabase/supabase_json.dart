// 🆕 미결 253 — Supabase 응답 본문 → JSON 한 곳(설계 13 §8 R285 · data_sync 안에서만 — 배럴에 싣지 않는다).
//
// 🔴 늘 UTF-8 로 푼다(RFC 8259 §8.1 — JSON 은 UTF-8): `http.Response.body` 는 머리(content-type)를 믿어서 머리 없음 · JSON 아닌 종류 ·
//    다른 charset 이면 latin1 등으로 풀고, 그러면 한글이 깨진 채 **유효한 JSON** 으로 읽힌다(뷰어 일지 근거가 깨진 글자로 원장에 들어간다).
// 🔴 UTF-8 이 아닌 바이트는 고쳐 읽지 않는다(allowMalformed 0) — null = 부르는 쪽의 «응답 꼴» 실패.

import 'dart:convert';

import 'package:http/http.dart' as http;

/// 본문 → JSON 값 — UTF-8 이 아님 · JSON 이 아님 = null(JSON `null` 과 같은 취급 — 부르는 쪽이 모두 «응답 꼴» 실패로 본다) · 던지지 않는다.
Object? supabaseJsonOf(http.Response r) {
  try {
    return jsonDecode(utf8.decode(r.bodyBytes));
  } on FormatException {
    return null;
  }
}
