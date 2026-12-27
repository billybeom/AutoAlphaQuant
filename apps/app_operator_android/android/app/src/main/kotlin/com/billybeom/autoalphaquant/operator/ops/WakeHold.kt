// 깨어남이 도는 동안 CPU 붙잡기(설계 13 §8 R438 · 리뷰 4차 F3 · 06 M1-11).
//
// 🔴 깨어남 하나 = 셈 하나 — Dart 는 깨어남을 한 줄로 차례로 돌리고 하나가 끝날 때마다 `idle` 을 한 번 부른다(`OperatorEngineHost.handleWake`).
//    앞 것이 끝났다고 놓으면 줄에 남은 깨어남이 CPU 없이 돌고, 화면이 꺼진 폰은 그때 잠들 수 있다 → 마지막 것이 끝날 때만 놓는다.
// 🔴 붙잡기에는 늘 끝이 있다([LIMIT_MS]) — 깨어남이 올 때와, 앞 것이 끝나고 남은 것이 있을 때 그 끝을 새로 세운다(깨어남마다 10분).
//    Dart 가 죽거나 멈춰 `idle` 이 오지 않으면 새로 세우는 일도 없으니 저절로 놓인다.
// 🔵 서비스가 깨어남을 받기까지의 틈도 붙잡는다 — 알람 매니저는 수신기가 끝나는 순간 CPU 를 놓아서, 그 뒤 서비스가 뜨기 전에 폰이 잠들 수
//    있다(Android 문서 `AlarmManager`). 셈에는 넣지 않는다(시작이 막히거나 서비스가 내려가면 끝이 오지 않는다).
// 🔴 모두 메인 스레드에서만 부른다(수신기 · 서비스 · 채널).

package com.billybeom.autoalphaquant.operator.ops

import android.content.Context
import android.os.PowerManager

internal object WakeHold {
    private const val LIMIT_MS = 10 * 60 * 1000L

    /** 건네받아 아직 끝나지 않은 깨어남 수(Dart 가 받기 전에 모아 둔 것까지). */
    private var open = 0
    private var work: PowerManager.WakeLock? = null
    private var start: PowerManager.WakeLock? = null

    /** 지금 깨어남 몫으로 붙잡고 있나(자가진단 · 기기 시험). */
    val held: Boolean
        get() = work?.isHeld == true

    /** 서비스를 깨우기 직전 — 서비스가 깨어남을 받을 때까지([started]) 붙잡는다. */
    fun starting(ctx: Context) {
        (start ?: lock(ctx, "aaq:wake_start").also { start = it }).acquire(LIMIT_MS)
    }

    /** 서비스가 깨어남을 받았다(또는 시작이 막혔다). */
    fun started() = drop(start)

    /** 깨어남 하나를 건네받았다. */
    fun begin(ctx: Context) {
        open++
        hold(ctx)
    }

    /** 깨어남 하나가 끝났다 — 남은 것이 있으면 새로 붙잡고, 없으면 놓는다(건네받은 것 없이 와도 0 아래로 내려가지 않는다). */
    fun end(ctx: Context) {
        if (open > 0) open--
        if (open > 0) hold(ctx) else drop(work)
    }

    /** 엔진이 새로 붙었다 — 앞 엔진에 건넨 것의 끝은 오지 않는다 → 아직 건네지 않은 [waiting] 개만 센다. */
    fun restart(waiting: Int) {
        open = waiting
    }

    private fun hold(ctx: Context) {
        (work ?: lock(ctx, "aaq:wake").also { work = it }).acquire(LIMIT_MS)
    }

    private fun drop(l: PowerManager.WakeLock?) {
        if (l?.isHeld == true) l.release()
    }

    private fun lock(ctx: Context, tag: String): PowerManager.WakeLock =
        ctx.applicationContext.getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, tag)
            .also { it.setReferenceCounted(false) }
}
