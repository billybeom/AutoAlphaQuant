// 운영 채널 어댑터 — FGS 알림 · 정확 알람 · 깨어남 · 자가진단(E11p2 · 설계 e11p-map P8 · P10 · P12 · 06 M1-11 · M1-15).
//
// 실물 = Kotlin `OpsChannel` · `EngineService` · `AlarmPlanner` · `OpsNotifications`.
// 🔴 판정 · 문구 0 — 알림 문구는 `buildFgsNotice`, 알람 시각은 `nextOccurrence`, 놓친 발화는 `wakeDecisions`(trading_runtime).
// 🆕 E11p3d-5g(R142) — 기기 id(`deviceId` · 백업 제외 자리 · 꼴 = UUID v4 소문자 · 꼴이 틀리면 거부 — 정체성을 지어내지 않는다).
// 🆕 E11p3d-2c(R136) — H-03 기기 측정(`deviceRisk` · 값만 · 임계 · 판정 · 문구 = 엔진 `deviceRiskVmOf`).
// 🆕 D9f2b2b(R349 · 01 §8 미결 374 ⓒ) — X1 넘김 QR 읽기(`scanQr` · Google 코드 스캐너 · 카메라 권한 0 · 읽은 글자 = 부른 곳에 한 번).
// 🆕 D9f2c(R355 · 01 §8 미결 374 ⓐ) — X1 옛 폰 8단계 서비스 종료(`stopService` · FGS 만 · 엔진 = 프로세스에 남는다).
// 🆕 미결 294(설계 13 §8 R369) — ⓐ 서 있는 FGS 알림 읽기(`lastFgs` · 앞 프로세스가 띄운 것까지) · ⓑ 서비스 되살림 까닭(`revived`).

import 'package:core_engine/core_engine.dart'
    show BiometricOutcome, DeviceRiskFacts, biometricOutcomeOfWire;
import 'package:domain_contracts/domain_contracts.dart'
    show BiometricPrompt, BiometricPromptText, BiometricPurpose, UiLevel;
import 'package:flutter/services.dart';
import 'package:trading_runtime/trading_runtime.dart'
    show FgsChannel, FgsNotice;

import 'operator_channels.dart';

/// 깨어난 까닭(Kotlin `Wake` 의 글자).
enum WakeReason {
  /// 정확 알람.
  alarm('alarm'),

  /// 부팅 완료.
  boot('boot'),

  /// 앱 갱신 설치.
  packageReplaced('package_replaced'),

  /// 시각 변경.
  timeSet('time_set'),

  /// 시간대 변경.
  timezone('timezone'),

  /// 서비스 시작(화면 · 콜드 스타트).
  start('start'),

  /// 🆕 미결 294 ⓑ(설계 13 §8 R369) — 시스템이 죽은 서비스를 되살렸다(`START_STICKY` · 빈 인텐트).
  revived('revived'),

  /// 🆕 리뷰 3차 H1(설계 13 §8 R261) — 화면 동작 뒤 깨어남(`OperatorEngineHost.wakeNow`) · 🔴 Dart 안 전용(Kotlin 은 보내지 않는다).
  app('app'),

  /// 모르는 글자(새 Kotlin · 낡은 Dart) — 버리지 않고 «깨어남»으로 다룬다.
  unknown('?');

  const WakeReason(this.wire);

  /// 와이어 글자.
  final String wire;

  /// 글자 → 까닭.
  static WakeReason of(String? w) => WakeReason.values.firstWhere(
    (WakeReason r) => r.wire == w,
    orElse: () => WakeReason.unknown,
  );
}

/// 깨어남 한 건.
class WakeEvent {
  /// 만든다.
  const WakeEvent({
    required this.reason,
    required this.firedAtUtc,
    this.tag,
    this.scheduledAtUtc,
  });

  /// 와이어 → 사건(꼴이 틀리면 null).
  static WakeEvent? fromWire(Object? raw) {
    if (raw is! Map) return null;
    final Object? fired = raw['firedAtMs'];
    if (fired is! int) return null;
    final Object? sched = raw['scheduledAtMs'];
    final Object? tag = raw['tag'];
    return WakeEvent(
      reason: WakeReason.of(raw['reason'] as String?),
      firedAtUtc: DateTime.fromMillisecondsSinceEpoch(fired, isUtc: true),
      tag: tag is String ? tag : null,
      scheduledAtUtc: sched is int
          ? DateTime.fromMillisecondsSinceEpoch(sched, isUtc: true)
          : null,
    );
  }

  /// 까닭.
  final WakeReason reason;

  /// 알람 꼬리표(알람만).
  final String? tag;

  /// 예정 시각(알람만).
  final DateTime? scheduledAtUtc;

  /// 실제 시각.
  final DateTime firedAtUtc;

  /// 늦은 정도(알람만) — 실측(D11) 재료.
  Duration? get delay =>
      scheduledAtUtc == null ? null : firedAtUtc.difference(scheduledAtUtc!);
}

/// 🆕 미결 294 ⓐ(R369) — 와이어 → 서 있는 FGS 알림 · 🔴 없음 · 칸 모자람 · 모르는 채널 · 등급 = null(«모름» — 지어내지 않는다).
FgsNotice? fgsNoticeFromWire(Object? raw) {
  if (raw is! Map) return null;
  final Object? text = raw['text'];
  final Object? link = raw['link'];
  if (text is! String || link is! String) return null;
  for (final FgsChannel c in FgsChannel.values) {
    if (c.id != raw['channel']) continue;
    for (final UiLevel l in UiLevel.values) {
      if (l.wire == raw['level']) {
        return FgsNotice(channel: c, text: text, level: l, link: link);
      }
    }
  }
  return null;
}

/// 알람 한 개.
class AlarmItem {
  /// 만든다.
  const AlarmItem({required this.tag, required this.atUtc});

  /// 꼬리표(잡@발화 날).
  final String tag;

  /// 울릴 시각.
  final DateTime atUtc;
}

/// 🆕 R142 — 기기 id 꼴(UUID v4 · 소문자 — Kotlin `UUID.randomUUID().toString()`).
final RegExp kDeviceIdPattern = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
);

/// 🆕 R142 — 와이어 → 기기 id · 🔴 꼴이 틀리면(빈 값 · 깨진 파일) 던진다 — 새 id 를 만들거나 «없음»으로 넘기지 않는다
/// (부르는 쪽이 정한다 · 값은 오류 글에 싣지 않는다).
String deviceIdFromWire(Object? raw) {
  if (raw is String && kDeviceIdPattern.hasMatch(raw)) return raw;
  throw const FormatException('기기 id 꼴이 아니다');
}

/// 🆕 리뷰 3차 G-2(01 §8 미결 237) — 와이어 → 이 앱 설치 판 `versionName+versionCode@lastUpdateTime`(골든 기록 «지금 앱 통과» 지문 재료) ·
/// 🔴 칸이 없거나 꼴이 틀리면 null(부르는 쪽 = 판정 보류 — 판을 지어내지 않는다) · 설치 시각 = 버전을 올리지 않은 다시 설치도 가른다.
String? appBuildFromWire(Object? raw) {
  if (raw is! Map) return null;
  final Object? name = raw['versionName'];
  final Object? code = raw['versionCode'];
  final Object? at = raw['updatedAt'];
  if (name is! String || name.isEmpty) return null;
  if (code is! int || code <= 0 || at is! int || at <= 0) return null;
  return '$name+$code@$at';
}

/// 🆕 D9f2b2b(R349 · 01 §8 미결 374 ⓒ) — 넘김 QR 읽기 상태(Kotlin `QrScanner` 의 글자).
enum QrScanStatus {
  /// 읽음(글자 = [QrScanResult.text] · 글자가 아닌 QR = 빈 글자).
  ok('OK'),

  /// 사용자가 닫음.
  canceled('CANCELED'),

  /// 열 수 없음(화면 없음 · Google Play 서비스 · 스캐너 모듈 없음 · 오류).
  unavailable('UNAVAILABLE');

  const QrScanStatus(this.wire);

  /// 와이어 글자.
  final String wire;
}

/// 🆕 D9f2b2b(R349) — 넘김 QR 읽기 결과 · 🔴 [text] = 부른 곳에만(넘김 티켓 논스가 들어 있다 — `toString` · 로그 · 저장 0).
class QrScanResult {
  /// 만든다.
  const QrScanResult(this.status, [this.text]);

  /// 상태.
  final QrScanStatus status;

  /// 읽은 글자([QrScanStatus.ok] 일 때만).
  final String? text;

  @override
  String toString() => 'QrScanResult(${status.wire})';
}

/// 🆕 D9f2b2b(R349) — 와이어 → 읽기 결과 · 🔴 모르는 상태 · `OK` 인데 글자 칸 없음 = [FormatException](부르는 쪽 = 열 수 없음과 같이 다룬다 —
/// 읽은 것을 지어내지 않는다 · 오류 글자에 와이어 값 0).
QrScanResult qrScanFromWire(Object? raw) {
  final Object? s = raw is Map ? raw['status'] : null;
  for (final QrScanStatus v in QrScanStatus.values) {
    if (v.wire != s) continue;
    if (v != QrScanStatus.ok) return QrScanResult(v);
    final Object? t = (raw! as Map)['text'];
    if (t is String) return QrScanResult(v, t);
    break;
  }
  throw const FormatException('QR 읽기 결과 꼴이 아니다');
}

/// 🆕 R136 — 와이어 → 기기 측정값 · 🔴 모르는 칸 · 꼴 틀림 = null(그 행 부재 — «정상»으로 지어내지 않는다) ·
/// 남은 공간 음수 = 못 잼 · 충전 횟수 음수 = 못 잼.
DeviceRiskFacts deviceRiskFactsFromWire(Object? raw, DateTime measuredAtUtc) {
  final Map<Object?, Object?> m = raw is Map ? raw : const <Object?, Object?>{};
  int? n(String k, {bool nonNegative = false}) {
    final Object? v = m[k];
    if (v is! int) return null;
    return nonNegative && v < 0 ? null : v;
  }

  String? t(String k) {
    final Object? v = m[k];
    return v is String && v.trim().isNotEmpty ? v : null;
  }

  return DeviceRiskFacts(
    measuredAtUtc: measuredAtUtc.toUtc(),
    storageFreeBytes: n('storageFreeBytes', nonNegative: true),
    batteryHealth: t('batteryHealth'),
    batteryCycleCount: n('batteryCycleCount', nonNegative: true),
    batteryTempTenthsC: n('batteryTempTenthsC'),
    securityPatch: t('securityPatch'),
  );
}

/// 자가진단 사실(06 M1-15 «Android 생존 자가진단») — 🔴 사실만 · 문구는 엔진.
class SurvivalFacts {
  /// 만든다.
  const SurvivalFacts({
    required this.notificationsEnabled,
    required this.exactAlarm,
    required this.batteryExempt,
    required this.p0BypassDnd,
    required this.fgsRunning,
    required this.fgsStartDenied,
  });

  /// 와이어 → 사실 — 🔴 모르는 칸 · 꼴 틀림 = false(«좋음»으로 지어내지 않는다).
  factory SurvivalFacts.fromWire(Object? raw) {
    final Map<Object?, Object?> m = raw is Map
        ? raw
        : const <Object?, Object?>{};
    bool b(String k) => m[k] == true;
    final Object? d = m['fgsStartDenied'];
    return SurvivalFacts(
      notificationsEnabled: b('notificationsEnabled'),
      exactAlarm: b('exactAlarm'),
      batteryExempt: b('batteryExempt'),
      p0BypassDnd: b('p0BypassDnd'),
      fgsRunning: b('fgsRunning'),
      fgsStartDenied: d is int ? d : 0,
    );
  }

  /// 알림 허용.
  final bool notificationsEnabled;

  /// 정확 알람 가능.
  final bool exactAlarm;

  /// 배터리 최적화 제외.
  final bool batteryExempt;

  /// P0 채널 방해금지 관통.
  final bool p0BypassDnd;

  /// FGS 실행 중.
  final bool fgsRunning;

  /// 백그라운드 FGS 시작이 막힌 횟수(누적).
  final int fgsStartDenied;
}

/// 앱 전용 폴더(E11p3a Q1).
class OperatorPaths {
  /// 만든다.
  const OperatorPaths({required this.files, required this.noBackup});

  /// 채널 값 → 폴더 · 꼴이 아니면 null.
  static OperatorPaths? fromWire(Object? w) {
    if (w is! Map<Object?, Object?>) return null;
    final Object? f = w['files'];
    final Object? n = w['noBackup'];
    if (f is! String || n is! String || f.isEmpty || n.isEmpty) return null;
    return OperatorPaths(files: f, noBackup: n);
  }

  /// `filesDir`.
  final String files;

  /// `noBackupFilesDir`.
  final String noBackup;

  /// 엔진 원장 폴더(`noBackup/engine`).
  String get engineDir => '$noBackup/engine';
}

/// 🆕 E11p3d-5(R107) — 요청할 권한(06 M1-15 · 04 O-02 플랫폼 몫).
enum OpsPermission {
  /// 알림(Android 13+ 실행 중 권한 · 그 전 = 앱 알림 설정).
  notifications('notifications'),

  /// 배터리 최적화 예외(엔진 생존).
  batteryExemption('batteryExemption'),

  /// 정확 알람(Android 12 전용 사용자 허용 · 13+ = `USE_EXACT_ALARM` 으로 이미 허용).
  exactAlarm('exactAlarm');

  const OpsPermission(this.wire);

  /// 채널 글자.
  final String wire;
}

/// 🆕 R107 — 권한 요청 결과(사실 · 허용 여부는 `diagnose` 로 다시 읽는다).
enum PermissionRequestOutcome {
  /// 이미 허용.
  alreadyGranted('ALREADY_GRANTED'),

  /// 시스템 화면을 띄웠다(사람이 고른다).
  requested('REQUESTED'),

  /// 대화상자를 띄울 화면이 없다(앱 화면이 앞에 없음).
  noActivity('NO_ACTIVITY'),

  /// 이 기기 · 이 판에서 불가(또는 모르는 응답).
  unsupported('UNSUPPORTED');

  const PermissionRequestOutcome(this.wire);

  /// 채널 글자.
  final String wire;

  /// 채널 글자 → 결과(모르는 글자 = [unsupported] — 지어내지 않는다).
  static PermissionRequestOutcome fromWire(Object? w) {
    for (final PermissionRequestOutcome o in values) {
      if (o.wire == w) return o;
    }
    return unsupported;
  }
}

/// 운영 채널 어댑터.
class AndroidOps {
  /// 만든다 — [channel] 은 시험용 대체.
  AndroidOps({MethodChannel? channel})
    : _ch = channel ?? const MethodChannel(OperatorChannelNames.ops);

  final MethodChannel _ch;

  /// 깨어남 · 링크 받기를 시작하고 Kotlin 에 «준비됨»을 알린다(모아 둔 것이 그때 온다).
  Future<void> listen({
    required void Function(WakeEvent e) onWake,
    required void Function(String link) onLink,
  }) async {
    _ch.setMethodCallHandler((MethodCall call) async {
      switch (call.method) {
        case 'onWake':
          final WakeEvent? e = WakeEvent.fromWire(call.arguments);
          if (e != null) onWake(e);
        case 'onLink':
          final Object? l = call.arguments;
          if (l is String) onLink(l);
      }
      return null;
    });
    await _ch.invokeMethod<void>('ready');
  }

  /// 채널 둘을 만든다 — [names] = 채널 id → 표시 이름 · 🆕 R438 다시 켜진 폰이 잠겨 있을 때의 문구도 이때 적어 둔다.
  Future<void> ensureChannels(Map<String, String> names) =>
      _ch.invokeMethod<void>('ensureChannels', <String, Object?>{
        'names': names,
        'lockedBoot': kLockedBootNotice,
      });

  /// FGS 알림을 띄운다 — 🔴 부르는 쪽이 «전이 때만» 부른다(`FgsPresenter`) · 울릴지는 Kotlin 이 떠 있는 것과 견준다(R476 · `rings`).
  Future<void> postFgs(FgsNotice n) =>
      _ch.invokeMethod<void>('postFgs', <String, Object?>{
        'channel': n.channel.id,
        'text': n.text,
        'level': n.level.wire,
        'link': n.link,
        'rings': n.rings,
      });

  /// 🆕 미결 275(설계 13 §8 R299) — 기억한 FGS 알림을 지우고 앱 이름만 남긴다(기억한 것이 없으면 아무 일 없음).
  Future<void> clearFgs() => _ch.invokeMethod<void>('clearFgs');

  /// 🆕 미결 294 ⓐ(설계 13 §8 R369) — Kotlin 이 기억한 마지막 FGS 알림(앞 프로세스가 띄운 것까지 · 없음 · 꼴 틀림 = null).
  Future<FgsNotice?> lastFgs() async =>
      fgsNoticeFromWire(await _ch.invokeMethod<Object?>('lastFgs'));

  /// FGS 를 띄운다(이미 돌면 아무 일 없음).
  Future<void> startService() => _ch.invokeMethod<void>('startService');

  /// 🆕 D9f2c(R355 · 01 §8 미결 374 ⓐ) — X1 옛 폰 8단계: FGS 를 내린다(엔진은 프로세스에 남는다 · 알람 지우기 = 먼저 [arm] 빈 목록).
  Future<void> stopService() => _ch.invokeMethod<void>('stopService');

  /// 알람 계획을 통째로 바꾼다 — 정확하게 걸렸으면 true.
  Future<bool> arm(List<AlarmItem> items) async =>
      await _ch.invokeMethod<bool>('arm', <String, Object?>{
        'items': <Map<String, Object?>>[
          for (final AlarmItem i in items)
            <String, Object?>{
              'tag': i.tag,
              'atMs': i.atUtc.toUtc().millisecondsSinceEpoch,
            },
        ],
      }) ??
      false;

  /// 자가진단 사실.
  Future<SurvivalFacts> diagnose() async =>
      SurvivalFacts.fromWire(await _ch.invokeMethod<Object?>('diagnose'));

  /// 🆕 R142 — 기기 id(백업 제외 자리 · 없으면 Kotlin 이 처음 한 번 만든다 · 같은 기기 = 늘 같은 값).
  Future<String> deviceId() async =>
      deviceIdFromWire(await _ch.invokeMethod<Object?>('deviceId'));

  /// 🆕 리뷰 3차 G-2(미결 237) — 이 앱 설치 판(골든 기록 지문 재료 · 꼴이 틀리면 null).
  Future<String?> appBuild() async =>
      appBuildFromWire(await _ch.invokeMethod<Object?>('appBuild'));

  /// 🆕 D9f2b2b(R349) — 넘김 QR 읽기(Google 코드 스캐너 · 카메라 권한 0 · 모르는 꼴 = [FormatException]).
  Future<QrScanResult> scanQr() async =>
      qrScanFromWire(await _ch.invokeMethod<Object?>('scanQr'));

  /// 🆕 R159 — 생체 확인(결과 = 세 값 · 모르는 값 = [FormatException]) · 🆕 미결 243 ⓑ(R276 · 계약 v1.39 K350) — 대화상자 글자 =
  /// 계약 `BiometricPromptText.of(purpose)`(무엇에 동의하는가 · 목적마다 한 벌) · 채널 인자 = 제목 · 설명 · 취소(Kotlin 은 받은 그대로
  /// 띄운다 · 문장을 짓지 않는다) · 🔴 판정(결과)은 목적과 무관.
  Future<BiometricOutcome> biometricSign(BiometricPurpose purpose) async {
    final BiometricPrompt p = BiometricPromptText.of(purpose);
    return biometricOutcomeOfWire(
      await _ch.invokeMethod<Object?>('biometricSign', <String, String>{
        'title': p.title,
        'subtitle': p.subtitle,
        'cancel': BiometricPromptText.cancel,
      }),
    );
  }

  /// 🆕 R136 — H-03 기기 측정([measuredAtUtc] = 잰 시각 · 기기 시계).
  Future<DeviceRiskFacts> deviceRisk(DateTime measuredAtUtc) async =>
      deviceRiskFactsFromWire(
        await _ch.invokeMethod<Object?>('deviceRisk'),
        measuredAtUtc,
      );

  /// 깨어남 처리 끝 — CPU 붙잡기를 놓는다.
  Future<void> idle() => _ch.invokeMethod<void>('idle');

  /// 앱 전용 폴더(E11p3a Q1) — 꼴이 아니면 [StateError](경로를 지어내지 않는다).
  Future<OperatorPaths> paths() async {
    final OperatorPaths? p = OperatorPaths.fromWire(
      await _ch.invokeMethod<Object?>('paths'),
    );
    if (p == null) throw StateError('paths: 채널 응답 꼴이 아니다');
    return p;
  }

  /// 알림 탭으로 열렸으면 그 링크(한 번만).
  Future<String?> takeLaunchLink() =>
      _ch.invokeMethod<String>('takeLaunchLink');

  /// 🆕 R107 — 화면 캡처 막기(FLAG_SECURE) — 겹침은 부르는 쪽이 센다(`SecureScreen`).
  Future<void> setSecure(bool on) =>
      _ch.invokeMethod<void>('setSecure', <String, Object?>{'on': on});

  /// 화면 모드를 Android 창에 알린다([mode] = `system` · `light` · `dark` · 12 아래 = 아무 일 없음) — 시작 화면의 색.
  Future<void> setNightMode(String mode) =>
      _ch.invokeMethod<void>('setNightMode', <String, Object?>{'mode': mode});

  /// 🆕 R107 — 권한 요청(결과 = 사실 · 허용 여부는 [diagnose]).
  Future<PermissionRequestOutcome> requestPermission(OpsPermission p) async =>
      PermissionRequestOutcome.fromWire(
        await _ch.invokeMethod<Object?>('requestPermission', <String, Object?>{
          'kind': p.wire,
        }),
      );

  /// 🆕 R107 — 외부 링크(브라우저) — 🔴 https 만(다른 꼴 = [ArgumentError] · 채널에 보내지 않는다) · 열었으면 true.
  Future<bool> openExternalUrl(String url) async {
    if (!isExternalHttps(url)) {
      throw ArgumentError.value(url, 'url', 'https 링크가 아니다');
    }
    return await _ch.invokeMethod<bool>('openUrl', <String, Object?>{
          'url': url,
        }) ??
        false;
  }
}

/// 🔴 바깥 링크인가 — `https://<host>…` 만(앱 링크 `aaq://` · http · 다른 꼴 = 아니다).
bool isExternalHttps(String link) {
  final Uri? u = Uri.tryParse(link);
  return u != null && u.scheme == 'https' && u.host.isNotEmpty;
}
