// 엔진 FGS(E11p2 · 설계 e11p-map P6 · P9 · 06 M1-11 · 앱 README §3).
//
// 🔴 타입 = specialUse — dataSync 는 Android 15 에서 24h 중 6h 한도 + BOOT_COMPLETED 시작 금지라 상시 FGS 가 될 수 없다.
// 🔴 상시 알림은 사양이다(앱 04 §5-6) — ongoing · 스와이프 불가 · 끄는 버튼 없음.
// 🔴 이 서비스가 엔진(FlutterEngine)을 소유한다(EngineHost) — 화면이 닫혀도 Dart 가 산다.
// 🔵 깨어남을 처리하는 동안은 부분 wakelock(깨어남마다 최대 10분) — 건네받은 깨어남이 모두 끝나면 놓는다(`WakeHold` · R438).
// 🆕 미결 294 ⓑ(설계 13 §8 R369) — 시스템이 죽은 서비스를 되살리면(`START_STICKY` = 빈 인텐트) 그것도 깨어남이다: 기억한 옛 알림이 다음
//    알람까지 남지 않게 실측 기록에 적고 Dart 로 보낸다(CPU 붙잡기 포함). 🔴 내린 서비스(`stopService` = 은퇴한 폰)는 시스템이 되살리지
//    않는다.
// 🔴 R476(01 §8 미결 676 `I1-N1`) — 앞에 세우는 일(`startForeground`)을 OS 가 막아도(배터리 예외 없이 뒤에서 되살아남) 프로세스를 죽이지
//    않는다: 횟수를 세고 **깨어남은 그대로 Dart 에 건넨다**(그날 주문 회차가 빠지지 않게). 서비스는 깨어남이 모두 끝난 뒤에 내린다([settle]) —
//    바로 내리면 프로세스가 얼어 회차가 중간에 멈출 수 있다. 다음 정확 알람은 이 제한의 예외라 다시 앞에 선다.

package com.billybeom.autoalphaquant.operator.ops

import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder

class EngineService : Service() {
    private var lastStart = 0

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        running = true
        goForeground()
        EngineHost.obtain(this)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        lastStart = startId
        goForeground()
        if (intent == null) {
            val w = Wake(Wake.REVIVED, null, null, System.currentTimeMillis())
            WakeLog.append(this, w)
            OpsChannel.deliverWake(this, w)
        } else if (intent.action == ACTION_WAKE) {
            OpsChannel.deliverWake(
                this,
                Wake(
                    reason = intent.getStringExtra(X_REASON) ?: Wake.START,
                    tag = intent.getStringExtra(X_TAG),
                    scheduledAtMs = intent.getLongExtra(X_SCHEDULED, 0L).takeIf { it > 0L },
                    firedAtMs = intent.getLongExtra(X_FIRED, System.currentTimeMillis()),
                ),
            )
        }
        WakeHold.started()
        return START_STICKY
    }

    override fun onDestroy() {
        running = false
        behind = null
        super.onDestroy()
    }

    private fun goForeground() {
        OpsNotifications.ensureExisting(this)
        val n = OpsNotifications.build(this, OpsNotifications.last(this))
        try {
            if (Build.VERSION.SDK_INT >= 34) {
                startForeground(OpsNotifications.FGS_ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
            } else {
                startForeground(OpsNotifications.FGS_ID, n)
            }
            behind = null
        } catch (e: IllegalStateException) {
            // ForegroundServiceStartNotAllowedException(31+) — 한 서비스에 한 번만 센다(`onCreate` 와 `onStartCommand` 가 잇달아 부른다).
            if (behind == null) countDenied(this)
            behind = this
            // 🔴 상단이 비지 않게 서비스 없이 올린다 — Dart 는 이미 떴다고 알고 있을 수 있다(그러면 다시 올리지 않는다).
            getSystemService(NotificationManager::class.java).notify(OpsNotifications.FGS_ID, n)
        }
    }

    companion object {
        private const val ACTION_WAKE = "com.billybeom.autoalphaquant.operator.WAKE"
        private const val X_REASON = "reason"
        private const val X_TAG = "tag"
        private const val X_SCHEDULED = "scheduledAtMs"
        private const val X_FIRED = "firedAtMs"
        private const val PREFS = "aaq_ops"
        private const val KEY_DENIED = "fgs_start_denied"

        /** 실행 중인가(자가진단). */
        @Volatile
        var running: Boolean = false
            private set

        /** R476 — 앞에 서지 못한 채 깨어남을 처리하는 서비스(없음 = null). 🔴 메인 스레드. */
        private var behind: EngineService? = null

        /**
         * R476 — 깨어남 하나가 끝났다: 앞에 서지 못한 서비스는 남은 깨어남이 없으면 내린다(다음 시작이 새로 앞에 서게).
         * 🔴 마지막으로 받은 시작 번호로만 내린다 — 그 사이 새 시작이 와 있으면 OS 가 내리지 않는다(내리면 그 시작이 «앞에 서지 않았다»로 앱을
         *    죽인다).
         */
        internal fun settle() {
            val s = behind ?: return
            if (!WakeHold.held) s.stopSelf(s.lastStart)
        }

        /** 화면이 떴을 때 — 아직 안 돌거나 앞에 서지 못했으면 띄운다(포그라운드라 시작 제한이 없다). */
        internal fun startFromForeground(ctx: Context) {
            if (!running || behind != null) wake(ctx, Wake(Wake.START, null, null, System.currentTimeMillis()))
        }

        /** 서비스를 깨워 [w] 를 Dart 로 보낸다 — 먼저 실측 기록에 적고, 시작이 막히면 횟수를 센다(자가진단 · 실측) · 시작했으면 true. */
        internal fun wake(ctx: Context, w: Wake): Boolean {
            LockedBoot.clear(ctx)
            WakeLog.append(ctx, w)
            val i = Intent(ctx, EngineService::class.java).setAction(ACTION_WAKE)
                .putExtra(X_REASON, w.reason)
                .putExtra(X_TAG, w.tag)
                .putExtra(X_SCHEDULED, w.scheduledAtMs ?: 0L)
                .putExtra(X_FIRED, w.firedAtMs)
            WakeHold.starting(ctx)
            try {
                if (Build.VERSION.SDK_INT >= 26) ctx.startForegroundService(i) else ctx.startService(i)
                return true
            } catch (e: IllegalStateException) {
                // ForegroundServiceStartNotAllowedException(31+) 포함 — 던지지 않고 센다.
                WakeHold.started()
                countDenied(ctx)
                return false
            }
        }

        private fun countDenied(ctx: Context) {
            val p = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            p.edit().putInt(KEY_DENIED, p.getInt(KEY_DENIED, 0) + 1).apply()
        }

        /** 시작이 막힌 횟수. */
        internal fun deniedCount(ctx: Context): Int =
            ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getInt(KEY_DENIED, 0)
    }
}
