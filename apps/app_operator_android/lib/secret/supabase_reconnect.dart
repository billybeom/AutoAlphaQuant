// 처음 설정 중의 «주소와 키 다시 넣기»(설계 13 §8 R505 · 01 §8 미결 781) — 연결(o_07 ②)을 지난 뒤 주소 · 공개 키 칸으로 되돌아가는 길.
//
// 왜 있나: 다른 프로젝트의 주소를 붙여도 연결 확인은 통과하고 로그인만 «비밀번호가 맞지 않습니다»로 실패한다. 전에는 그 뒤로 주소
//   칸이 어디에도 다시 서지 않아 앱 데이터를 지우는 수밖에 없었다.
// 🔴 누름 = 칸만 바꾼다(금고 · 진척 0) — 새 값이 확인돼 저장될 때만 로그인부터 다시 받는다 · 그만두면 원래 화면 그대로.
// 🔴 처음 설정 중에만(끝난 폰 = 부르는 쪽이 이 조각을 쓰지 않는다 — 다른 프로젝트로 옮기면 기록이 갈라진다).

import 'package:flutter/material.dart';
import 'package:ui_shell/ui_shell.dart' show OnboardingStepResultDismissed;

/// 🔴 이 조각의 글자(조립 앱 몫).
abstract final class SupabaseReconnectLabels {
  /// 다시 넣기.
  static const String ask = '주소와 키 다시 넣기';

  /// 그만두기.
  static const String cancel = '다시 넣지 않고 돌아가기';

  /// 로그인 칸 아래 — 언제 누르나.
  static const String loginHint =
      '비밀번호가 맞는데도 로그인되지 않으면 다른 프로젝트의 주소를 넣었을 수 있습니다. 주소와 키를 다시 넣어 보세요.';

  /// 끝난 단계 — 언제 누르나.
  static const String doneHint =
      '프로젝트를 바꾸거나 키를 새로 만들었을 때만 누르세요. 다시 넣으면 로그인부터 다시 해야 합니다.';
}

/// 칸을 바꾼다 — 앞 칸에서 받은 결과 글(예: «비밀번호가 맞지 않습니다»)은 함께 내린다.
void _go(BuildContext context, ValueNotifier<bool> asked, bool on) {
  const OnboardingStepResultDismissed().dispatch(context);
  asked.value = on;
}

/// 로그인 칸(또는 끝난 단계) 아래의 «다시 넣기».
class SupabaseReconnectAsk extends StatelessWidget {
  /// 만든다 — [asked] = 눌렀나 · [hint] = 언제 누르나.
  const SupabaseReconnectAsk({
    super.key,
    required this.asked,
    required this.hint,
  });

  /// 눌렀나(값 0).
  final ValueNotifier<bool> asked;

  /// 안내 글.
  final String hint;

  @override
  Widget build(BuildContext context) {
    final ThemeData th = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              hint,
              style: th.textTheme.bodySmall?.copyWith(
                color: th.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          TextButton(
            key: const Key('m4-supabase-reconnect'),
            onPressed: () => _go(context, asked, true),
            child: const Text(SupabaseReconnectLabels.ask),
          ),
        ],
      ),
    );
  }
}

/// 주소 · 공개 키 칸([field]) + 되돌아온 사람에게만 «그만두기».
class SupabaseReconnectField extends StatelessWidget {
  /// 만든다.
  const SupabaseReconnectField({
    super.key,
    required this.asked,
    required this.field,
  });

  /// «다시 넣기»를 눌러서 선 칸인가.
  final ValueNotifier<bool> asked;

  /// 붙여넣기 칸.
  final Widget field;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: asked,
    child: field,
    builder: (BuildContext context, bool on, Widget? child) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        child!,
        if (on)
          TextButton(
            key: const Key('m4-supabase-reconnect-cancel'),
            onPressed: () => _go(context, asked, false),
            child: const Text(SupabaseReconnectLabels.cancel),
          ),
      ],
    ),
  );
}
