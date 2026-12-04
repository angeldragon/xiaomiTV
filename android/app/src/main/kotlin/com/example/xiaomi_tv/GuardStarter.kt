package com.example.xiaomi_tv

import android.content.Context
import android.content.Intent
import android.util.Log

/**
 * 统一的守护服务启动入口。
 *
 * 小米/MIUI 的 AppsRelaunchController 会拒绝第三方应用「从后台广播启动前台服务」。
 * 但持有 SYSTEM_ALERT_WINDOW（悬浮窗）权限的应用允许在后台启动 Activity，
 * 而 Activity 处于前台时启动服务不受该限制。因此开机/看门狗场景先拉起一个
 * 完全透明、立即 finish 的 BootstrapActivity 来启动服务，用户无感。
 */
object GuardStarter {

    private const val TAG = "GuardStarter"

    fun ensureRunning(context: Context) {
        if (AntiAddictionService.isRunning) return
        try {
            val i = Intent(context, BootstrapActivity::class.java).apply {
                addFlags(
                    Intent.FLAG_ACTIVITY_NEW_TASK or
                        Intent.FLAG_ACTIVITY_NO_ANIMATION or
                        Intent.FLAG_ACTIVITY_EXCLUDE_FROM_RECENTS
                )
            }
            context.startActivity(i)
            Log.i(TAG, "bootstrap activity launched")
        } catch (e: Throwable) {
            // 兜底：原生 Android 或已在前台时直接启动服务。
            Log.w(TAG, "activity bootstrap failed, fallback: ${e.message}")
            AntiAddictionService.start(context)
        }
    }
}
