package com.example.xiaomi_tv

import android.content.Context

/**
 * 守护服务与 Flutter 设置页共用的配置。
 *
 * Flutter 的 shared_preferences 保存在 FlutterSharedPreferences（键带 flutter. 前缀），
 * 但服务开机时 Flutter 引擎并未启动，因此每次设置页保存时同时同步到原生自有
 * preferences 文件；服务读取时优先使用自有文件，兜底读取 Flutter 的文件。
 */
object GuardSettings {

    private const val OWN_PREFS = "anti_addiction_guard"
    private const val FLUTTER_PREFS = "FlutterSharedPreferences"

    private const val KEY_ENABLED = "antiAddictionEnabled"
    private const val KEY_THRESHOLD = "antiAddictionThresholdMinutes"
    private const val KEY_BANK_URL = "questionBankUrl"

    data class Config(
        val enabled: Boolean = true,
        val thresholdMinutes: Int = 30,
        val bankUrl: String? = null,
    )

    private fun own(context: Context) =
        context.getSharedPreferences(OWN_PREFS, Context.MODE_PRIVATE)

    private fun flutter(context: Context) =
        context.getSharedPreferences(FLUTTER_PREFS, Context.MODE_PRIVATE)

    fun read(context: Context): Config {
        val own = own(context)
        val flutter = flutter(context)
        val enabled = if (own.contains(KEY_ENABLED)) {
            own.getBoolean(KEY_ENABLED, true)
        } else {
            flutter.getBoolean("flutter.$KEY_ENABLED", true)
        }
        val threshold = if (own.contains(KEY_THRESHOLD)) {
            own.getInt(KEY_THRESHOLD, 30)
        } else {
            (flutter.all["flutter.$KEY_THRESHOLD"] as? Number)?.toInt() ?: 30
        }
        val bankUrl = if (own.contains(KEY_BANK_URL)) {
            own.getString(KEY_BANK_URL, null)
        } else {
            flutter.getString("flutter.$KEY_BANK_URL", null)
        }
        return Config(enabled, threshold.coerceIn(1, 720), bankUrl)
    }

    /** 由 Flutter 设置页通过 MethodChannel 调用，写入不依赖 Flutter 引擎的配置。 */
    fun write(context: Context, enabled: Boolean?, thresholdMinutes: Int?, bankUrl: String?, includeBankUrl: Boolean = false) {
        own(context).edit().apply {
            if (enabled != null) putBoolean(KEY_ENABLED, enabled)
            if (thresholdMinutes != null) putInt(KEY_THRESHOLD, thresholdMinutes.coerceIn(1, 720))
            if (includeBankUrl && bankUrl.isNullOrEmpty()) {
                remove(KEY_BANK_URL)
            } else if (includeBankUrl) {
                putString(KEY_BANK_URL, bankUrl)
            }
            apply()
        }
    }
}
