package com.example.xiaomi_tv

import android.os.SystemClock
import android.provider.Settings
import android.service.notification.NotificationListenerService
import android.util.Log

/** System binding restores the timer. Notification delivery is disabled in the manifest. */
class GuardSystemListener : NotificationListenerService() {
    override fun onListenerConnected() {
        super.onListenerConnected()
        val boot = Settings.Global.getInt(contentResolver, Settings.Global.BOOT_COUNT, -1)
        getSharedPreferences("system_connection", MODE_PRIVATE).edit()
            .putInt("boot", boot).putLong("uptimeMs", SystemClock.elapsedRealtime()).apply()
        Log.i("GuardSystemListener", "System connected on boot $boot")
        if (GuardSettings.read(this).enabled && !AntiAddictionService.isRunning) {
            AntiAddictionService.start(this)
        }
    }
}
