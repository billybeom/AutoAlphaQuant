// 카드 안 동작 단추 — 그 단계를 앞으로 보내는 하나만 진하게, 나머지(취소 · 중단 · 고르기)는 옅게.
//
// 🔴 모양만 — 어느 동작이 앞으로 가는지는 화면이 동작 id 로 정한다(글자를 보고 가르지 않는다).

import 'package:flutter/material.dart';

/// 동작 단추 하나 — [forward] = 앞으로 보내는 동작.
Widget safetyActionButton({
  required Key key,
  required bool forward,
  required VoidCallback? onPressed,
  required String label,
}) => forward
    ? FilledButton(
        key: key,
        // 옆의 옅은 단추와 키를 맞춘다.
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20),
        ),
        onPressed: onPressed,
        child: Text(label),
      )
    : OutlinedButton(key: key, onPressed: onPressed, child: Text(label));
