package com.example.xiaomi_tv

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.PowerManager

/** Explicit recovery request from the paired ADB host. No UI or configuration changes. */
class PcRecoveryReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != "com.example.xiaomi_tv.RECOVER") return
        resultData = when {
            !GuardSettings.read(context).enabled -> "disabled"
            !context.getSystemService(PowerManager::class.java).isInteractive -> "asleep"
            AntiAddictionService.isRunning -> "running"
            else -> {
                AntiAddictionService.start(context)
                "requested"
            }
        }
    }
}
