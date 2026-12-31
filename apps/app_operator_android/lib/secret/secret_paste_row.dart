// apps/app_operator_android/lib/secret/secret_paste_row.dart
//
// 붙여넣기 한 줄 · 한 묶음의 모양 — 시크릿 칸 다섯(증권사 키 · Supabase · 로그인 · GitHub · healthchecks)이 같은 꼴을 쓴다.
//
// 🔴 모양만 — 값 원문을 받지 않는다([SecretPasteRow.shown] = 부르는 칸이 이미 가린 글자) · 글자 입력 칸 0 · 열람 버튼 0.

import 'package:flutter/material.dart';

/// 붙여넣기 한 줄 — 채워짐 표시 · 이름 · 가린 값 · 붙여넣기 단추 · (있으면) 거부 까닭.
///
/// [id] 하나로 키 넷을 짓는다: `id`(줄) · `id-shown` · `id-paste` · `id-note`.
class SecretPasteRow extends StatelessWidget {
  /// 만든다.
  const SecretPasteRow({
    super.key,
    required this.id,
    required this.label,
    required this.shown,
    required this.filled,
    required this.pasteLabel,
    required this.onPaste,
    this.note,
  });

  /// 키의 앞머리.
  final String id;

  /// 칸 이름.
  final String label;

  /// 보여 줄 글자(가린 값 또는 «비어 있음»).
  final String shown;

  /// 값을 쥐고 있는가.
  final bool filled;

  /// 단추 글자.
  final String pasteLabel;

  /// 붙여넣기.
  final VoidCallback onPaste;

  /// 거부 까닭(없음 = null).
  final String? note;

  @override
  Widget build(BuildContext context) {
    final ThemeData th = Theme.of(context);
    final ColorScheme cs = th.colorScheme;
    final String? why = note;
    return Padding(
      key: Key(id),
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: DecoratedBox(
        decoration: BoxDecoration(
          // 글자 입력 칸과 같은 면 — 흰 카드 위든 바탕 위든 뒤보다 한 단계 짙다.
          color: th.inputDecorationTheme.fillColor ?? cs.surfaceContainerHigh,
          borderRadius: const BorderRadius.all(Radius.circular(16)),
          border: why == null ? null : Border.all(color: cs.error, width: 1.5),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // 🆕 R490 — 한 줄에 못 서면(큰 글자) 단추가 다음 줄로 내려간다. 전에는 «APP Secret»이 두 글자씩 여러 줄로 섰다.
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: <Widget>[
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(
                        filled
                            ? Icons.check_circle
                            : Icons.radio_button_unchecked,
                        size: 22,
                        color: filled ? cs.primary : cs.outline,
                      ),
                      const SizedBox(width: 12),
                      Flexible(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(label, style: th.textTheme.titleSmall),
                            Text(
                              shown,
                              key: Key('$id-shown'),
                              style: th.textTheme.bodySmall?.copyWith(
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  TextButton(
                    key: Key('$id-paste'),
                    style: TextButton.styleFrom(
                      backgroundColor: cs.primaryContainer,
                      foregroundColor: cs.onPrimaryContainer,
                    ),
                    onPressed: onPaste,
                    child: Text(pasteLabel),
                  ),
                ],
              ),
              if (why != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6, right: 4, bottom: 2),
                  child: Text(
                    why,
                    key: Key('$id-note'),
                    // 회색 칸 위라 error 색은 읽기 기준(4.5)에 조금 모자란다 — 더 짙은 짝을 쓴다.
                    style: th.textTheme.bodySmall?.copyWith(
                      color: cs.onErrorContainer,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 붙여넣기 줄 묶음 + 아래 안내 한 단락.
class SecretPasteGroup extends StatelessWidget {
  /// 만든다.
  const SecretPasteGroup({super.key, required this.rows, required this.guide});

  /// 줄들(받은 차례).
  final List<Widget> rows;

  /// 안내 글.
  final String guide;

  @override
  Widget build(BuildContext context) {
    final ThemeData th = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        ...rows,
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 6, 4, 4),
          child: Text(
            guide,
            style: th.textTheme.bodySmall?.copyWith(
              color: th.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}
