// 🆕 계약 v1.45(01 §53 · K396~K398 · 01 §8 미결 291 ⓑ) — `V-01` 조회 전용 페어링의 고정 글자 카탈로그.
// 🔴 표지 글자 상수라 C-5 사전 대상(`lib/src/labels/`) 밖에 둔다(`CommandStatusText` · `BiometricPromptText` 선례 · byDomain 0).
// 🔴 누가 쓰나 = 뷰어 조립 앱의 `PairingRepository` 구현(뷰어에는 폰 엔진이 없다) — 글자를 골라 `PairingVm.headline` ·
//    `PairingResult` 에 싣는다. 화면은 받은 글자 · 등급 · 코드를 그대로 그린다(코드로 문장을 고르지 않는다).
// 🔴 모르는 코드도 문장이 있다([failed] 는 늘 돌려준다) — 조립 앱이 문장을 지을 자리를 남기지 않는다. 코드는 받은 원문 그대로 싣는다.
// 🔴 답을 받지 못한 것은 «연결되지 않았다»고 말하지 않는다 — 클레임이 서버에 닿아 티켓이 쓰였을 수 있다(«확인하지 못했습니다»).
//    그때와 저장하지 못한 때는 **같은 QR** 을 먼저 다시 비추게 한다(페어링 클라이언트가 쓰기만 다시 하거나 서버에 다시 묻는다 — 13 §8 R311) ·
//    곧바로 새 QR 을 띄우게 하면 쓰지 않는 뷰어 기기 행이 하나 더 남는다.
// 🔴 주소 · 키 · 논스 · 기기 id · 금액 · 계좌 · 수치 0.

import 'dto/common.dart';
import 'dto/onboarding.dart';
import 'enums/ui.dart';
import 'labels/onboarding_codes.dart';
import 'labels/supabase_codes.dart';
import 'navigation/app_links.dart';

/// `V-01` 고정 글자.
abstract final class ViewerPairingText {
  /// 스캔 전 머리(`PairingVm.headline` · `result` null).
  static const String waiting = '운영 폰에 뜬 QR 코드를 비추세요.';

  /// 결과가 있을 때의 머리(`PairingVm.headline`).
  static const String title = '조회 전용 기기 연결';

  /// 성공.
  static const String connected = '연결되었습니다. 이 기기는 보기만 합니다.';

  /// 성공 뒤 다음 화면 버튼.
  static const String nextLabel = '보유현황 보기';

  /// 모르는 코드.
  static const String unknown = '연결하지 못했습니다. $_again';

  static const String _again = '운영 폰에서 QR 코드를 새로 띄워 비추세요.';

  static const String _same =
      '같은 QR 코드를 다시 비추세요. 쓸 수 없는 코드라고 나오면 운영 폰에서 QR 코드를 새로 띄워 비추세요.';

  static const String _broken = '연결 코드가 온전하지 않습니다. $_again';

  static const String _secret =
      '연결 코드에 앱에서 쓰면 안 되는 비밀 키가 들어 있어 연결하지 않았습니다. 운영 폰의 Supabase 연결에서 공개 키를 확인하세요.';

  static const String _unread = '서버의 응답을 읽지 못해 결과를 확인하지 못했습니다. 잠시 뒤 $_same';

  /// 성공 결과 — 다음 링크는 이때만(K27).
  static PairingResult ok() => const PairingResult(
    level: UiLevel.ok,
    headline: connected,
    nextLink: LinkAction(
      label: nextLabel,
      deepLink: AppRoutes.holdingsOverview,
    ),
  );

  /// 실패 결과 — [reasonCode] 원문을 그대로 싣는다.
  static PairingResult failed(String reasonCode) {
    final (UiLevel level, String headline) =
        _lines[reasonCode] ?? (UiLevel.act, unknown);
    return PairingResult(
      level: level,
      headline: headline,
      reasonCode: reasonCode,
    );
  }

  /// 코드 → (등급, 글자). 🔴 여기 없는 코드 = [unknown](C-12 — 나머지 전부 받기 대신 표 + 하나뿐인 기본).
  static const Map<String, (UiLevel, String)> _lines =
      <String, (UiLevel, String)>{
        // ── 서버가 답했다(`pairing_claim`) ──
        PairingRpcResultCodes.ticketInvalid: (
          UiLevel.act,
          '쓸 수 없는 연결 코드입니다. $_again',
        ),
        PairingRpcResultCodes.ticketExpired: (
          UiLevel.act,
          '유효 시간이 지난 연결 코드입니다. $_again',
        ),
        PairingRpcResultCodes.deviceNotEligible: (
          UiLevel.blocked,
          '이 기기는 이 연결 코드로 연결할 수 없습니다. 운영 폰의 기기 목록을 확인하세요.',
        ),
        OnboardingResultCodes.pairingTokenRevoked: (
          UiLevel.blocked,
          '폐기된 연결 코드입니다. 운영 폰에서 새로 발급하세요.',
        ),
        // ── QR 을 읽지 못했다(망에 가지 않았다) ──
        PairingQrResultCodes.notRecognized: (
          UiLevel.act,
          '이 앱의 연결 코드가 아닙니다. 운영 폰에 뜬 QR 코드를 비추세요.',
        ),
        PairingQrResultCodes.versionUnsupported: (
          UiLevel.act,
          '이 앱에서 읽을 수 없는 버전의 연결 코드입니다. 두 기기의 앱을 모두 최신으로 맞추세요.',
        ),
        PairingQrResultCodes.invalid: (UiLevel.act, _broken),
        SupabaseInputResultCodes.empty: (UiLevel.act, _broken),
        SupabaseInputResultCodes.whitespace: (UiLevel.act, _broken),
        SupabaseInputResultCodes.notProjectUrl: (UiLevel.act, _broken),
        SupabaseInputResultCodes.notPublishableKey: (UiLevel.act, _broken),
        SupabaseInputResultCodes.secretKey: (UiLevel.blocked, _secret),
        SupabaseInputResultCodes.serviceRoleKey: (UiLevel.blocked, _secret),
        // ── 답을 받지 못했거나 믿을 답이 아니다 ──
        SupabaseTimeResultCodes.network: (
          UiLevel.watch,
          '인터넷에 연결되지 않아 결과를 확인하지 못했습니다. 연결을 확인한 뒤 $_same',
        ),
        SupabaseTimeResultCodes.server: (UiLevel.watch, _unread),
        SupabaseTimeResultCodes.badResponse: (UiLevel.watch, _unread),
        SupabaseAuthResultCodes.rateLimited: (
          UiLevel.watch,
          '요청이 너무 잦아 서버가 거절했습니다. 잠시 뒤 $_same',
        ),
        SupabaseTimeResultCodes.unauthorized: (
          UiLevel.act,
          '서버가 연결 코드의 공개 키를 받지 않았습니다. 운영 폰의 Supabase 연결을 확인한 뒤 $_again',
        ),
        SupabaseAuthResultCodes.vault: (
          UiLevel.act,
          '연결 정보를 이 기기에 저장하지 못했습니다. 기기 잠금을 푼 뒤 $_same',
        ),
      };
}
