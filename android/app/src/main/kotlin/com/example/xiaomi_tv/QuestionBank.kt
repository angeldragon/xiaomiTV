package com.example.xiaomi_tv

import android.content.Context
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL

/**
 * 题库（原生侧）：与 Flutter 侧共用同一份配置与资源。
 *
 * - 内置题库：APK 内 Flutter assets（flutter_assets/assets/questions/grade4.json）
 * - 网络题库：设置页配置的 URL（存储在 FlutterSharedPreferences 的 flutter.questionBankUrl），
 *   下载失败时回退内置题库。
 */
object QuestionBank {

    data class Question(
        val subject: String,
        val question: String,
        val options: List<String>,
        val answerIndex: Int,
    )

    /** 加载题库。可能执行网络请求，禁止在主线程调用。 */
    fun load(context: Context): List<Question> {
        val url = GuardSettings.read(context).bankUrl
        if (!url.isNullOrEmpty()) {
            try {
                return parse(fetch(url))
            } catch (_: Exception) {
                // 网络下载失败时回退内置题库，保证防沉迷功能始终可用。
            }
        }
        return try {
            parse(readBundled(context))
        } catch (_: Exception) {
            emptyList()
        }
    }

    private fun readBundled(context: Context): String =
        context.assets.open("flutter_assets/assets/questions/grade4.json")
            .bufferedReader().use { it.readText() }

    fun loadBundled(context: Context): List<Question> = parse(readBundled(context))

    private fun fetch(url: String): String {
        val conn = URL(url).openConnection() as HttpURLConnection
        conn.connectTimeout = 10_000
        conn.readTimeout = 10_000
        try {
            if (conn.responseCode != HttpURLConnection.HTTP_OK) {
                throw IllegalStateException("题库下载失败: HTTP ${conn.responseCode}")
            }
            return conn.inputStream.bufferedReader().use { it.readText() }
        } finally {
            conn.disconnect()
        }
    }

    fun parse(json: String): List<Question> {
        val root = JSONObject(json)
        val arr = root.getJSONArray("questions")
        if (arr.length() == 0) throw IllegalArgumentException("题库为空")
        return (0 until arr.length()).map { i ->
            val o = arr.getJSONObject(i)
            val opts = o.getJSONArray("options")
            val options = (0 until opts.length()).map { opts.getString(it) }
            val answerIndex = o.getInt("answerIndex")
            if (options.isEmpty() || answerIndex < 0 || answerIndex >= options.size) {
                throw IllegalArgumentException("题目数据无效: ${o.optString("id")}")
            }
            Question(
                subject = o.optString("subject", "综合"),
                question = o.getString("question"),
                options = options,
                answerIndex = answerIndex,
            )
        }
    }
}
