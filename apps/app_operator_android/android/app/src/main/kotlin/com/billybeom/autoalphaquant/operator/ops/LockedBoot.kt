// 폰이 다시 켜진 뒤 처음 잠금을 풀기 전 알림(설계 13 §8 R438 · 리뷰 4차 F4).
//
// 🔴 왜 — 다시 켜진 폰은 사람이 잠금을 한 번 풀 때까지 앱 자료와 키를 열 수 없고 `BOOT_COMPLETED` 도 오지 않는다. 그동안 알람은 하나도 울리지
//    않는다. 앱이 대신 풀 수는 없으니 «잠금을 풀어야 한다»만 말한다(주문 · 엔진 · 원장 0).
// 🔴 잠금 전에 여는 것 = 기기 보호 저장소의 [FILE] 한 장뿐 — 원장 · 금고 · 기기 id · 보통 저장소는 읽지 않는다(그때 읽으면 던진다).
//    그 파일에는 표시 하나와 고정 문구 하나만 둔다(계좌 · 금액 · 종목 · 모드 0).
// 🔴 수신기는 자기 프로세스(`:locked_boot`)에서 돈다 — 잠금을 풀기 전에 뜬 프로세스를 엔진이 이어 쓰지 않게(엔진 프로세스는 전처럼 잠금을
//    푼 뒤에 새로 뜬다).
// 🔵 표시([ON]) = 엔진이 상시 알림을 띄운 적이 있다 → 온보딩을 마치지 않은 폰 · 은퇴한 폰은 꺼져 있어 말하지 않는다.
// 🔴 채널 = 긴급(P0) — 상시 채널(낮은 중요도)의 알림은 Android 가 잠금 화면에서 숨긴다(에뮬레이터 실측 2026-12-27 · API 36 기본 설정).
//    그 대신 이 알림만 소리 · 진동을 끈다([QUIET]) — 밤에 다시 켜질 때마다 깨우지 않는다.
// 🔵 문구 = Dart 가 넘긴 글자 그대로 · 채널이 없으면 말하지 않는다(여기서 만들지 않는다 — 이름은 Dart 가 정한다 · 이미 만든 채널은 OS 가
//    다시 켜진 뒤에도 갖고 있다).

package com.billybeom.autoalphaquant.operator.ops

import android.app.Notification
import android.app.NotificationManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.os.Build
import android.os.UserManager
import com.billybeom.autoalphaquant.operator.R

/** 다시 켜짐 · 잠금 풀기 전 수신(`LOCKED_BOOT_COMPLETED`). */
class LockedBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_LOCKED_BOOT_COMPLETED) LockedBoot.tell(context)
    }
}

internal object LockedBoot {
    /** 알림 id(FGS = 1). */
    private const val NOTICE_ID = 2

    /** 묶음 이름 — 대표 없는 묶음의 한 장은 울리지 않는다(`GROUP_ALERT_SUMMARY` · androidx `setSilent` 와 같은 길). */
    private const val QUIET = "locked_boot"
    private const val FILE = "aaq_locked_boot"
    private const val ON = "on"
    private const val TEXT = "text"

    /** Dart 가 준 문구를 적어 둔다. */
    fun remember(ctx: Context, text: String) = file(ctx).edit().putString(TEXT, text).apply()

    /** 이 폰에서 자동 작업이 도나 — 엔진이 상태를 말했다 = 켬 · 온보딩 미완 · 은퇴 = 끔. */
    fun mark(ctx: Context, on: Boolean) = file(ctx).edit().putBoolean(ON, on).apply()

    /** 아직 잠겨 있으면 말한다. */
    fun tell(ctx: Context) {
        if (Build.VERSION.SDK_INT < 26) return
        // 이미 풀려 있다 — 화면 잠금이 없는 폰 · 업데이트 뒤 OS 가 스스로 연 폰 · 강제 종료한 앱의 첫 실행(Android 15 부터 그때도 온다).
        if (ctx.getSystemService(UserManager::class.java).isUserUnlocked) return
        val p = file(ctx)
        if (!p.getBoolean(ON, false)) return
        val text = p.getString(TEXT, null) ?: return
        val nm = ctx.getSystemService(NotificationManager::class.java)
        if (nm.getNotificationChannel(OpsNotifications.P0) == null) return
        nm.notify(
            NOTICE_ID,
            Notification.Builder(ctx, OpsNotifications.P0)
                .setSmallIcon(R.drawable.ic_stat_alert)
                .setContentTitle(ctx.applicationInfo.loadLabel(ctx.packageManager))
                .setContentText(text)
                .setStyle(Notification.BigTextStyle().bigText(text))
                .setShowWhen(true)
                .setGroup(QUIET)
                .setGroupAlertBehavior(Notification.GROUP_ALERT_SUMMARY)
                // 잠금 화면에서 글자가 보여야 쓸모가 있다(가릴 것이 없는 고정 문구다).
                .setVisibility(Notification.VISIBILITY_PUBLIC)
                .build(),
        )
    }

    /** 걷는다 — 서비스를 깨우는 자리에서 부른다(그 자리에 왔다 = 잠금이 풀렸다). */
    fun clear(ctx: Context) = ctx.getSystemService(NotificationManager::class.java).cancel(NOTICE_ID)

    private fun file(ctx: Context): SharedPreferences =
        ctx.createDeviceProtectedStorageContext().getSharedPreferences(FILE, Context.MODE_PRIVATE)
}
