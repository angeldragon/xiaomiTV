package com.example.xiaomi_tv

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.SystemClock
import android.util.Log

/**
 * 看门狗：电视厂商（MIUI）可能在内存紧张时回收前台服务，
 * 因此定时检查服务是否仍在运行，被杀掉则自动拉起；开机时也会重新登记。
 */
class WatchdogReceiver : BroadcastReceiver() {

    companion object {
        private const val TAG = "GuardWatchdog"
        // 每分钟唤醒一次：厂商会冻结后台进程，缩短间隔可把计时误差控制在 1 分钟内。
        private const val INTERVAL_MS = 60 * 1000L
        private const val REQ_CODE = 2026

        private fun pendingIntent(context: Context, flags: Int): PendingIntent {
            val intent = Intent(context, WatchdogReceiver::class.java).apply {
                action = ACTION_CHECK
            }
            return PendingIntent.getBroadcast(
                context, REQ_CODE, intent,
                PendingIntent.FLAG_UPDATE_CURRENT or flags,
            )
        }

        const val ACTION_CHECK = "com.example.xiaomi_tv.WATCHDOG_CHECK"

        /** 登记周期检查（重复调用会覆盖，不会重复注册）。 */
        fun schedule(context: Context) {
            val am = context.getSystemService(AlarmManager::class.java)
            val flags = PendingIntent.FLAG_IMMUTABLE
            try {
                am.setRepeating(
                    AlarmManager.ELAPSED_REALTIME_WAKEUP,
                    SystemClock.elapsedRealtime() + INTERVAL_MS,
                    INTERVAL_MS,
                    pendingIntent(context, flags),
                )
                Log.i(TAG, "watchdog scheduled every ${INTERVAL_MS / 1000}s")
            } catch (e: Throwable) {
                Log.e(TAG, "schedule failed: ${e.message}")
            }
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != ACTION_CHECK) return
        if (!AntiAddictionService.isRunning) {
            Log.i(TAG, "service not running, restarting")
            GuardStarter.ensureRunning(context)
        }
        // 广播会让被冻结的进程短暂解冻：补上冻结期间流逝的观看时长，
        // 达到阈值时立即弹题，避免厂商冻结导致累计观看规则失效。
        AntiAddictionService.instance?.onWatchdogWakeup()
        // 每次触发后确保下一轮仍在（系统重启后由 BootReceiver 重新登记）。
        schedule(context)
    }
}
