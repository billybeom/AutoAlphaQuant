// 운영 채널 `aaq/ops`(E11p2 · 설계 e11p-map P5 · P8 · P10 · P12).
//
// Dart → Kotlin: ensureChannels · postFgs · startService · arm · diagnose · ready · idle · takeLaunchLink
//                🆕 E11p3d-5(R107): setSecure · requestPermission · openUrl · 🆕 미결 275(R299): clearFgs · 🆕 미결 294(R369): lastFgs
// Kotlin → Dart: onWake(깨어남 한 건) · onLink(알림 탭 딥링크)
//
// 🔴 판정 0 — 깨어나면 «깨어났다»만 알린다(무엇을 돌릴지는 Dart). 자가진단은 «사실»만 보낸다(문구는 엔진).
// 🔴 Dart 가 `ready` 를 부르기 전의 깨어남 · 링크는 줄에 모았다가 그때 보낸다(콜드 스타트 · 알람으로 뜬 프로세스).
// 🆕 E11p3d-5(R107) — 화면 몫 플랫폼: FLAG_SECURE(지금 화면 · 화면이 없으면 기억했다가 붙을 때) · 권한 요청(결과 = 사실 코드 넷 ·
//    허용 여부는 `diagnose` 로 다시 읽는다) · 외부 링크(https 만 · 다른 꼴 = bad_args).
// 🆕 E11p3d-5g(R142) — `deviceId`: 기기 id(백업 제외 자리 · 처음 한 번 만든다 · 덮어쓰지 않는다 — `DeviceId`).
// 🆕 E11p3d-2c(R136) — `deviceRisk`: H-03 기기 측정(저장공간 · 배터리 상태 · 충전 횟수 · 온도 · 보안 패치) — 값만 · 임계 · 판정 = 엔진.
// 🆕 리뷰 3차 G-2(미결 237) — `appBuild`: 이 앱 설치 판(versionName · versionCode · lastUpdateTime) — 골든 기록 지문 재료 · 값만.
// 🆕 D9f2b2b(R349) — `scanQr`: X1 새 폰 받기 넘김 QR 읽기(Google 코드 스캐너 · 카메라 권한 0 · 결과 = 상태 + 글자 · `QrScanner`).
// 🆕 D9f2c(R355 · 01 §8 미결 374 ⓐ) — `stopService`: X1 옛 폰 8단계 엔진 서비스 종료(FGS 만 내린다 · 엔진(EngineHost)은 프로세스에 남는다 —
//    화면이 그 단계를 끝까지 적는다 · 알람 지우기 = Dart 가 먼저 `arm([])` · 다시 열면 FGS 가 다시 뜬다 = 미결 414).
// 🆕 R438(리뷰 4차 F3) — `idle` 은 깨어남 하나의 끝이다: CPU 는 건네받은 깨어남이 모두 끝날 때 놓는다(`WakeHold`) ·
//    `diagnose` 의 `wakeHeld` = 지금 붙잡고 있나(기기 시험이 읽는다).
// 🆕 R438(리뷰 4차 F4) — 폰이 다시 켜져 잠겨 있는 동안의 알림(`LockedBoot`): 문구 = `ensureChannels` 가 받아 적어 둔다 · 켬 = `postFgs` ·
//    끔 = `clearFgs`(온보딩 미완) · `stopService`(은퇴).

package com.billybeom.autoalphaquant.operator.ops

import android.Manifest
import android.app.Activity
import android.app.NotificationManager
import android.app.UiModeManager
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.net.Uri
import android.os.BatteryManager
import android.os.Build
import android.os.PowerManager
import android.os.StatFs
import android.provider.Settings
import android.view.WindowManager
import java.lang.ref.WeakReference
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

internal object OpsChannel {
    /** 채널 이름 — Dart `OperatorChannelNames.ops` 와 같은 글자. */
    const val OPS = "aaq/ops"

    private var channel: MethodChannel? = null
    private var ready = false
    private val pendingWakes = ArrayList<Map<String, Any?>>()
    private var pendingLink: String? = null

    /** 🆕 R107 — 지금 보이는 화면(약한 참조 · FLAG_SECURE · 권한 대화상자). */
    private var activityRef: WeakReference<Activity>? = null

    /** 🆕 R107 — 바라는 FLAG_SECURE(화면이 없으면 기억했다가 붙을 때 건다). */
    private var secure = false

    private const val REQ_NOTIFICATIONS = 7301

    /** 화면이 앞에 왔다(MainActivity.onResume) — 바라는 FLAG_SECURE 를 건다. 🔴 메인 스레드. */
    fun attachActivity(a: Activity) {
        activityRef = WeakReference(a)
        applySecure(a)
    }

    /** 화면이 물러났다(MainActivity.onPause). */
    fun detachActivity(a: Activity) {
        if (activityRef?.get() === a) activityRef = null
    }

    private fun applySecure(a: Activity) {
        a.runOnUiThread {
            if (secure) {
                a.window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
            } else {
                a.window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
            }
        }
    }

    /** [messenger] 에 단다(엔진 하나에 한 번). */
    fun register(ctx: Context, messenger: BinaryMessenger) {
        val app = ctx.applicationContext
        val ch = MethodChannel(messenger, OPS)
        ch.setMethodCallHandler { call, result -> handle(app, call, result) }
        channel = ch
        ready = false
        WakeHold.restart(pendingWakes.size)
    }

    /** 깨어남을 Dart 로(아직이면 줄에) — 그 깨어남의 `idle` 이 올 때까지 CPU 를 붙잡는다([WakeHold]). 🔴 메인 스레드. */
    fun deliverWake(ctx: Context, w: Wake) {
        WakeHold.begin(ctx)
        val m = w.toMap()
        val ch = channel
        if (ready && ch != null) ch.invokeMethod("onWake", m) else pendingWakes.add(m)
    }

    /** 알림 탭 딥링크를 Dart 로(아직이면 기억). 🔴 메인 스레드. */
    fun deliverLink(link: String) {
        val ch = channel
        if (ready && ch != null) ch.invokeMethod("onLink", link) else pendingLink = link
    }

    private fun handle(ctx: Context, call: MethodCall, r: MethodChannel.Result) {
        when (call.method) {
            "ensureChannels" -> {
                @Suppress("UNCHECKED_CAST")
                val names = (call.argument<Any?>("names") as? Map<String, String>) ?: emptyMap()
                OpsNotifications.ensureChannels(ctx, names)
                call.argument<String>("lockedBoot")?.let { LockedBoot.remember(ctx, it) }
                r.success(null)
            }
            "postFgs" -> {
                val n = OpsNotifications.Notice(
                    channel = call.argument<String>("channel") ?: return r.error("bad_args", null, null),
                    text = call.argument<String>("text") ?: return r.error("bad_args", null, null),
                    level = call.argument<String>("level") ?: return r.error("bad_args", null, null),
                    link = call.argument<String>("link") ?: return r.error("bad_args", null, null),
                    rings = call.argument<List<String>>("rings")?.toSet() ?: emptySet(),
                )
                LockedBoot.mark(ctx, true)
                OpsNotifications.remember(ctx, n)
                OpsNotifications.ensureExisting(ctx)
                // 서비스가 없으면 세워서 올린다 · 🔴 R476 그 시작이 막히면 서비스 없이 올린다(새 긴급이 소리 없이 묻히지 않게).
                if (EngineService.running || !EngineService.wake(ctx, Wake(Wake.START, null, null, System.currentTimeMillis()))) {
                    ctx.getSystemService(NotificationManager::class.java)
                        .notify(OpsNotifications.FGS_ID, OpsNotifications.build(ctx, n))
                }
                r.success(null)
            }
            // 🆕 미결 275(R299) — 띄울 상태가 없다(온보딩 미완) → 기억한 알림을 지우고 앱 이름만(지운 것이 있을 때만 다시 띄운다).
            "clearFgs" -> {
                LockedBoot.mark(ctx, false)
                if (OpsNotifications.forget(ctx) && EngineService.running) {
                    OpsNotifications.ensureExisting(ctx)
                    ctx.getSystemService(NotificationManager::class.java)
                        .notify(OpsNotifications.FGS_ID, OpsNotifications.build(ctx, null))
                }
                r.success(null)
            }
            // 🆕 미결 294 ⓐ(R369) — 기억한 마지막 알림(없으면 null) — 덮어도 되나는 Dart 가 정한다.
            "lastFgs" -> r.success(
                OpsNotifications.last(ctx)?.let {
                    mapOf("channel" to it.channel, "text" to it.text, "level" to it.level, "link" to it.link)
                },
            )
            "startService" -> {
                if (!EngineService.running) {
                    EngineService.wake(ctx, Wake(Wake.START, null, null, System.currentTimeMillis()))
                }
                r.success(null)
            }
            "stopService" -> {
                LockedBoot.mark(ctx, false)
                ctx.stopService(Intent(ctx, EngineService::class.java))
                r.success(null)
            }
            "arm" -> {
                val raw = call.argument<List<Map<String, Any?>>>("items") ?: return r.error("bad_args", null, null)
                val items = raw.map {
                    AlarmPlanner.Item(
                        tag = it["tag"] as? String ?: return r.error("bad_args", null, null),
                        atUtcMs = (it["atMs"] as? Number)?.toLong() ?: return r.error("bad_args", null, null),
                    )
                }
                r.success(AlarmPlanner.arm(ctx, items))
            }
            "diagnose" -> r.success(diagnose(ctx))
            "deviceRisk" -> r.success(deviceRisk(ctx))
            "deviceId" -> try {
                r.success(DeviceId.get(ctx))
            } catch (e: Exception) {
                r.error("device_id", e.message, null)
            }
            // 🆕 미결 237 — 이 앱 설치 판(버전 이름 · 코드 · 마지막 설치 시각).
            "appBuild" -> try {
                r.success(appBuild(ctx))
            } catch (e: Exception) {
                r.error("app_build", e.message, null)
            }
            "ready" -> {
                ready = true
                val ch = channel
                if (ch != null) {
                    pendingWakes.forEach { ch.invokeMethod("onWake", it) }
                    pendingLink?.let { ch.invokeMethod("onLink", it) }
                }
                pendingWakes.clear()
                pendingLink = null
                r.success(null)
            }
            "idle" -> {
                WakeHold.end(ctx)
                EngineService.settle()
                r.success(null)
            }
            // E11p3a(Q1) — 앱 전용 폴더(엔진 원장 = noBackup 아래 · 백업 차단 이중).
            "paths" -> r.success(
                mapOf(
                    "files" to ctx.filesDir.absolutePath,
                    "noBackup" to ctx.noBackupFilesDir.absolutePath,
                ),
            )
            // 🆕 R107 — 시크릿 · QR · 복구 카드 라우트(진입 on · 이탈 off · Dart 가 겹침을 센다).
            "setSecure" -> {
                secure = call.argument<Boolean>("on") ?: return r.error("bad_args", null, null)
                activityRef?.get()?.let { applySecure(it) }
                r.success(null)
            }
            // 화면 모드 — 시작 화면(앱이 그려지기 전 창)의 색. 12 아래에는 앱별 모드가 없다 = 아무 일 없음.
            "setNightMode" -> {
                val night = when (call.argument<String>("mode")) {
                    "system" -> UiModeManager.MODE_NIGHT_AUTO
                    "light" -> UiModeManager.MODE_NIGHT_NO
                    "dark" -> UiModeManager.MODE_NIGHT_YES
                    else -> return r.error("bad_args", null, null)
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    ctx.getSystemService(UiModeManager::class.java)?.setApplicationNightMode(night)
                }
                r.success(null)
            }
            "requestPermission" -> {
                val kind = call.argument<String>("kind") ?: return r.error("bad_args", null, null)
                r.success(requestPermission(ctx, kind))
            }
            "openUrl" -> {
                val url = call.argument<String>("url") ?: return r.error("bad_args", null, null)
                val uri = Uri.parse(url)
                if (uri.scheme != "https" || uri.host.isNullOrEmpty()) return r.error("bad_args", null, null)
                r.success(startView(ctx, Intent(Intent.ACTION_VIEW, uri)))
            }
            "takeLaunchLink" -> {
                r.success(pendingLink)
                pendingLink = null
            }
            // 🆕 E11p4j(R159) — O-04 ③ 생체 서명(결과 = OK · CANCELED · UNAVAILABLE · 글자 = Dart 가 넘긴다).
            "biometricSign" -> {
                val title = call.argument<String>("title") ?: return r.error("bad_args", null, null)
                val subtitle = call.argument<String>("subtitle") ?: return r.error("bad_args", null, null)
                val cancel = call.argument<String>("cancel") ?: return r.error("bad_args", null, null)
                BiometricGate.authenticate(activityRef?.get(), title, subtitle, cancel) { r.success(it) }
            }
            // 🆕 D9f2b2b(R349) — X1 넘김 QR 읽기(결과 = status · text — 글자는 Dart 로 한 번 넘기고 끝).
            "scanQr" -> QrScanner.scan(activityRef?.get()) { r.success(it) }
            else -> r.notImplemented()
        }
    }

    /**
     * 🆕 R107 — 권한 요청. 결과 = `ALREADY_GRANTED` · `REQUESTED`(시스템 화면을 띄웠다 · 허용 여부는 diagnose 로 다시) ·
     * `NO_ACTIVITY`(대화상자를 띄울 화면이 없다) · `UNSUPPORTED`(모르는 종류 · 이 판에서 불가).
     */
    private fun requestPermission(ctx: Context, kind: String): String {
        val pkg = Uri.parse("package:" + ctx.packageName)
        when (kind) {
            "notifications" -> {
                val nm = ctx.getSystemService(NotificationManager::class.java)
                val granted = Build.VERSION.SDK_INT < 33 ||
                    ctx.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
                if (granted && nm.areNotificationsEnabled()) return "ALREADY_GRANTED"
                if (!granted) {
                    val a = activityRef?.get() ?: return "NO_ACTIVITY"
                    a.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQ_NOTIFICATIONS)
                    return "REQUESTED"
                }
                val i = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                    .putExtra(Settings.EXTRA_APP_PACKAGE, ctx.packageName)
                return if (startView(ctx, i)) "REQUESTED" else "UNSUPPORTED"
            }
            "batteryExemption" -> {
                val pm = ctx.getSystemService(PowerManager::class.java)
                if (pm.isIgnoringBatteryOptimizations(ctx.packageName)) return "ALREADY_GRANTED"
                val i = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, pkg)
                return if (startView(ctx, i)) "REQUESTED" else "UNSUPPORTED"
            }
            "exactAlarm" -> {
                if (AlarmPlanner.canExact(ctx)) return "ALREADY_GRANTED"
                if (Build.VERSION.SDK_INT < 31) return "UNSUPPORTED"
                val i = Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, pkg)
                return if (startView(ctx, i)) "REQUESTED" else "UNSUPPORTED"
            }
        }
        return "UNSUPPORTED"
    }

    /** 시스템 화면 · 브라우저를 띄운다 — 화면이 있으면 그 화면에서, 없으면 새 작업으로. */
    private fun startView(ctx: Context, i: Intent): Boolean {
        val a = activityRef?.get()
        return try {
            if (a != null) {
                a.startActivity(i)
            } else {
                ctx.startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            }
            true
        } catch (_: ActivityNotFoundException) {
            false
        }
    }

    /** 자가진단 사실 5 + 시작 막힘 횟수(06 M1-15 «Android 생존 자가진단»). */
    private fun diagnose(ctx: Context): Map<String, Any?> {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        val pm = ctx.getSystemService(PowerManager::class.java)
        val p0Bypass = if (Build.VERSION.SDK_INT >= 26) nm.getNotificationChannel(OpsNotifications.P0)?.canBypassDnd() ?: false else false
        return mapOf(
            "notificationsEnabled" to nm.areNotificationsEnabled(),
            "exactAlarm" to AlarmPlanner.canExact(ctx),
            "batteryExempt" to pm.isIgnoringBatteryOptimizations(ctx.packageName),
            "p0BypassDnd" to p0Bypass,
            "fgsRunning" to EngineService.running,
            "fgsStartDenied" to EngineService.deniedCount(ctx),
            "wakeHeld" to WakeHold.held,
        )
    }

    /**
     * 🆕 리뷰 3차 G-2(미결 237) — 이 앱 설치 판(골든 기록 «지금 앱 통과» 지문 재료) · 🔴 값만(판정 = 엔진 · 꼴 확인 = Dart).
     * `updatedAt` = 마지막 설치 · 갱신 시각(ms) — 버전을 올리지 않은 다시 설치도 갈린다.
     */
    private fun appBuild(ctx: Context): Map<String, Any?> {
        val pm = ctx.packageManager
        val info = if (Build.VERSION.SDK_INT >= 33) {
            pm.getPackageInfo(ctx.packageName, PackageManager.PackageInfoFlags.of(0))
        } else {
            @Suppress("DEPRECATION")
            pm.getPackageInfo(ctx.packageName, 0)
        }
        val code = if (Build.VERSION.SDK_INT >= 28) {
            info.longVersionCode
        } else {
            @Suppress("DEPRECATION")
            info.versionCode.toLong()
        }
        return mapOf(
            "versionName" to info.versionName,
            "versionCode" to code,
            "updatedAt" to info.lastUpdateTime,
        )
    }

    /** 🆕 R136 — H-03 기기 측정 · 🔴 값만(문구 · 임계 = 엔진) · 못 잰 칸 = null(엔진이 행을 뺀다). */
    private fun deviceRisk(ctx: Context): Map<String, Any?> {
        val free = try {
            StatFs(ctx.noBackupFilesDir.absolutePath).availableBytes
        } catch (e: Exception) {
            null
        }
        // 고정 방송(sticky) — 수신기 없이 마지막 값만 읽는다(시스템 방송이라 내보냄 플래그 불필요).
        val b: Intent? = try {
            ctx.registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
        } catch (e: Exception) {
            null
        }
        val health = when (b?.getIntExtra(BatteryManager.EXTRA_HEALTH, -1)) {
            BatteryManager.BATTERY_HEALTH_GOOD -> "GOOD"
            BatteryManager.BATTERY_HEALTH_OVERHEAT -> "OVERHEAT"
            BatteryManager.BATTERY_HEALTH_COLD -> "COLD"
            BatteryManager.BATTERY_HEALTH_DEAD -> "DEAD"
            BatteryManager.BATTERY_HEALTH_OVER_VOLTAGE -> "OVER_VOLTAGE"
            BatteryManager.BATTERY_HEALTH_UNSPECIFIED_FAILURE -> "FAILURE"
            else -> null // UNKNOWN · 칸 없음 = 못 잼
        }
        val temp = if (b != null && b.hasExtra(BatteryManager.EXTRA_TEMPERATURE)) {
            b.getIntExtra(BatteryManager.EXTRA_TEMPERATURE, 0)
        } else {
            null
        }
        val cycles = if (Build.VERSION.SDK_INT >= 34 && b != null &&
            b.hasExtra(BatteryManager.EXTRA_CYCLE_COUNT)
        ) {
            b.getIntExtra(BatteryManager.EXTRA_CYCLE_COUNT, -1).takeIf { it >= 0 }
        } else {
            null
        }
        return mapOf(
            "storageFreeBytes" to free,
            "batteryHealth" to health,
            "batteryCycleCount" to cycles,
            "batteryTempTenthsC" to temp,
            "securityPatch" to Build.VERSION.SECURITY_PATCH,
        )
    }
}
