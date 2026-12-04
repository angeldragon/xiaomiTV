package com.example.xiaomi_tv

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo

/**
 * 自动化自检入口：允许通过 adb 显式广播触发弹题/推进轮次/设置已观看秒数，
 * 仅 debug 构建生效（正式包不响应），方便不依赖前端页面验证守护服务。
 */
class SelfTestReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        val debuggable = (context.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0
        if (!debuggable) return

        when (intent.action) {
            "com.example.xiaomi_tv.STATE" -> {
                resultData = AntiAddictionService.instance?.debugState() ?: "stopped"
            }
            "com.example.xiaomi_tv.ANSWER" -> {
                AntiAddictionService.instance?.debugAnswer(intent.getBooleanExtra("correct", false))
                resultData = AntiAddictionService.instance?.debugState() ?: "stopped"
            }
            "com.example.xiaomi_tv.CONFIG" -> {
                GuardSettings.write(context,
                    if (intent.hasExtra("enabled")) intent.getBooleanExtra("enabled", true) else null,
                    if (intent.hasExtra("minutes")) intent.getIntExtra("minutes", 30) else null,
                    null)
                AntiAddictionService.instance?.settingsChanged()
                resultData = GuardSettings.read(context).toString()
            }
            AntiAddictionService.ACTION_SHOW_QUIZ,
            AntiAddictionService.ACTION_FAIL_QUIZ,
            AntiAddictionService.ACTION_RESET -> {
                AntiAddictionService.start(context) {
                    action = intent.action
                }
            }
            AntiAddictionService.ACTION_SET_WATCHED -> {
                val seconds = intent.getIntExtra(AntiAddictionService.EXTRA_SECONDS, 0)
                AntiAddictionService.start(context) {
                    action = AntiAddictionService.ACTION_SET_WATCHED
                    putExtra(AntiAddictionService.EXTRA_SECONDS, seconds)
                }
            }
        }
    }
}
