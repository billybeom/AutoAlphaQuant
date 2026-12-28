// 잡 → 한국어 이름표 — 감시 보드 · 운영 관리 · 바깥 감시 체크 이름(🆕 R454 텔레그램)이 같은 글을 쓴다(R109 · `watchdog_rows.dart` 에서 옮김).

/// 🔴 잡 → 보드 이름표(엔진 문구 · R109).
const Map<String, String> kJobWatchdogLabels = <String, String>{
  'daily_reconcile': '잔고 대조 작업',
  'us_data': '미국 시세 받기',
  'seasonal_a': '계절 판정',
  'monthly_rebalance': '월말 계획',
  'kr_order': '주문 작업',
  'kr_order_close': '체결 확인 작업',
  'daily_data': '국내 시세 받기',
  'daily_signal': '시장 국면 계산',
  'equity_snapshot': '평가 기록',
};
