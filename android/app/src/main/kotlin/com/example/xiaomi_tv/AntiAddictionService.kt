package com.example.xiaomi_tv

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.BroadcastReceiver
import android.content.IntentFilter
import android.content.pm.ServiceInfo
import android.media.AudioManager
import android.media.AudioAttributes
import android.media.AudioPlaybackConfiguration
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.provider.Settings
import android.util.Log
import android.view.KeyEvent

/**
 * 防沉迷后台守护服务（前台服务）——无需打开任何页面即可独立运行。
 *
 * - 亮屏期间累计观看时长，达到阈值（默认 30 分钟，设置页可改）自动弹题。
 * - 弹题时通过媒体键请求暂停正在播放的内容，并用系统级悬浮窗覆盖画面。
 * - 第 n 次弹 n+2 道题，必须全部答对才关闭；关闭后计时清零重新开始。
 * - 设置页开关关闭时停止计时（服务仍驻留，随时可恢复）。
 * - START_STICKY：进程被杀后系统自动拉起；开机由 BootReceiver 拉起。
 */
class AntiAddictionService : Service() {

    companion object {
        private const val TAG = "AntiAddictionService"
        private const val CHANNEL_ID = "anti_addiction_guard"
        private const val NOTIFICATION_ID = 1001
        private const val TICK_MS = 1_000L

        const val ACTION_SHOW_QUIZ = "com.example.xiaomi_tv.SHOW_QUIZ"
        const val ACTION_FAIL_QUIZ = "com.example.xiaomi_tv.FAIL_QUIZ"
        const val ACTION_SET_WATCHED = "com.example.xiaomi_tv.SET_WATCHED"
        const val ACTION_RESET = "com.example.xiaomi_tv.RESET"
        const val EXTRA_SECONDS = "seconds"

        @Volatile
        var isRunning = false
            private set

        @Volatile
        var watchedSeconds = 0
            private set

        @Volatile
        var instance: AntiAddictionService? = null
            private set

        /** 启动守护服务；可携带 action 用于自检。 */
        fun start(context: Context, block: (Intent.() -> Unit)? = null) {
            val intent = Intent(context, AntiAddictionService::class.java)
            block?.invoke(intent)
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(intent)
                } else {
                    context.startService(intent)
                }
            } catch (e: Throwable) {
                // Android 12+ 后台启动前台服务可能被系统拒绝；记录后由 UI 提示用户。
                Log.e(TAG, "start foreground service failed: ${e.message}", e)
            }
        }
    }

    private val handler = Handler(Looper.getMainLooper())
    private lateinit var quizOverlay: QuizOverlayManager
    private var wakeLock: PowerManager.WakeLock? = null
    private lateinit var timer: GuardTimer
    private var resumeAfterQuiz = false
    private var hasAudioFocus = false
    private val focusListener = AudioManager.OnAudioFocusChangeListener { }
    private val progress by lazy { getSharedPreferences("guard_progress", Context.MODE_PRIVATE) }
    private val screenReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) { tick() }
    }

    private fun saveProgress() {
        progress.edit().putLong("elapsedMs", timer.elapsedMs).apply()
        watchedSeconds = (timer.elapsedMs / 1000).coerceAtMost(Int.MAX_VALUE.toLong()).toInt()
    }

    fun settingsChanged() {
        quizOverlay.preload()
        tick()
    }


    private val tickRunnable = object : Runnable {
        override fun run() {
            tick()
            handler.postDelayed(this, TICK_MS)
        }
    }

    override fun onCreate() {
        super.onCreate()
        // Earlier versions included idle screen time; start a fresh viewing interval on upgrade.
        timer = GuardTimer(if (progress.getBoolean("mediaTiming", false)) progress.getLong("elapsedMs", 0) else 0)
        progress.edit().putBoolean("mediaTiming", true).putLong("elapsedMs", timer.elapsedMs).apply()
        quizOverlay = QuizOverlayManager(this) {
            // 全部答对后清零重新计时。
            watchedSeconds = 0
            timer.reset(SystemClock.elapsedRealtime())
            resumePlayback()
            saveProgress()
            Log.i(TAG, "quiz passed, timer reset")
        }
        registerReceiver(screenReceiver, IntentFilter().apply {
            addAction(Intent.ACTION_SCREEN_ON)
            addAction(Intent.ACTION_SCREEN_OFF)
        })
        // 提前把题库读进内存，弹题时可同步显示，不受后台冻结打断。
        quizOverlay.preload()
        instance = this
        if (Build.VERSION.SDK_INT >= 26) audio.registerAudioPlaybackCallback(playbackCallback, handler)
        tick()
        WatchdogReceiver.schedule(this)
        Log.i(TAG, "service created")
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        startForegroundWithNotification()
        isRunning = true
        handler.removeCallbacks(tickRunnable)
        handler.postDelayed(tickRunnable, TICK_MS)

        when (intent?.action) {
            ACTION_SHOW_QUIZ -> showQuiz()
            ACTION_FAIL_QUIZ -> quizOverlay.debugFailCurrentAttempt()
            ACTION_SET_WATCHED -> {
                watchedSeconds = intent.getIntExtra(EXTRA_SECONDS, 0)
                timer.elapsedMs = watchedSeconds.coerceAtLeast(0).toLong() * 1000
                saveProgress()
                Log.i(TAG, "watchedSeconds set to $watchedSeconds (debug)")
            }
            ACTION_RESET -> {
                watchedSeconds = 0
                timer.reset(SystemClock.elapsedRealtime())
                saveProgress()
                quizOverlay.reset()
                resumePlayback()
                Log.i(TAG, "state reset (debug)")
            }
        }
        return START_STICKY
    }

    override fun onDestroy() {
        handler.removeCallbacks(tickRunnable)
        unregisterReceiver(screenReceiver)
        if (Build.VERSION.SDK_INT >= 26) audio.unregisterAudioPlaybackCallback(playbackCallback)
        saveProgress()
        quizOverlay.dismiss()
        resumePlayback()
        releaseWakeLock()
        isRunning = false
        instance = null
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    private val audio by lazy { getSystemService(AudioManager::class.java) }
    @get:android.annotation.TargetApi(26)
    private val playbackCallback by lazy {
        object : AudioManager.AudioPlaybackCallback() {
            override fun onPlaybackConfigChanged(configs: MutableList<AudioPlaybackConfiguration>?) {
                tick()
            }
        }
    }

    private fun mediaPlaying(): Boolean {
        if (Build.VERSION.SDK_INT < 26) return false
        return try {
            audio.activePlaybackConfigurations.any { player ->
                val attributes = player.audioAttributes
                // On this REDMI the built-in player's main track is tagged MUSIC;
                // its pause page starts a separate MOVIE track.
                attributes.usage == AudioAttributes.USAGE_MEDIA &&
                    (Build.DEVICE != "blueplanet" || attributes.contentType == AudioAttributes.CONTENT_TYPE_MUSIC)
            }
        } catch (_: SecurityException) { false }
    }

    private fun tick() {
        val now = SystemClock.elapsedRealtime()
        val config = GuardSettings.read(this)
        val interactive = getSystemService(PowerManager::class.java).isInteractive
        val playing = interactive && mediaPlaying()
        timer.update(now, config.enabled, playing, quizOverlay.isShowing, maxIntervalMs = 2 * TICK_MS)
        saveProgress()
        if (!config.enabled) {
            quizOverlay.reset()
            resumePlayback()
            releaseWakeLock()
            return
        }
        if (!playing) {
            releaseWakeLock()
            return
        }
        if (wakeLock?.isHeld != true) acquireWakeLock()
        if (!quizOverlay.isShowing && watchedSeconds >= config.thresholdMinutes * 60) {
            showQuiz()
        }
    }

    /**
     * 看门狗广播唤醒时补计时并检查是否该弹题。
     *
     * 小米/MIUI 会冻结非前台的第三方后台进程（日志：ActivityManager: freezing），
     * 广播到达时进程被短暂解冻，此时把冻结期间真实流逝的时间补上，
     * 保证「累计观看 30 分钟弹题」不因冻结而失效。
     */
    fun onWatchdogWakeup() {
        tick()
    }

    /** 持有部分唤醒锁，降低后台进程被厂商冻结/CPU 休眠的概率（电视为常供电设备）。 */
    private fun acquireWakeLock() {
        try {
            val pm = getSystemService(PowerManager::class.java)
            wakeLock = pm.newWakeLock(
                PowerManager.PARTIAL_WAKE_LOCK,
                "xiaomi_tv:AntiAddictionGuard",
            ).apply {
                setReferenceCounted(false)
                acquire()
            }
            Log.i(TAG, "partial wake lock acquired")
        } catch (e: Throwable) {
            Log.w(TAG, "acquire wake lock failed: ${e.message}")
        }
    }

    private fun releaseWakeLock() {
        try {
            wakeLock?.let { if (it.isHeld) it.release() }
        } catch (_: Throwable) {
            // 忽略释放失败
        }
        wakeLock = null
    }

    /** 弹出系统级答题窗（需要悬浮窗权限）。 */
    fun showQuiz() {
        if (quizOverlay.isShowing || !GuardSettings.read(this).enabled) return
        if (!Settings.canDrawOverlays(this)) {
            Log.w(TAG, "SYSTEM_ALERT_WINDOW not granted, cannot show quiz")
            return
        }
        quizOverlay.showNext()
        if (quizOverlay.isShowing) {
            timer.update(SystemClock.elapsedRealtime(), true, true, true)
            saveProgress()
            requestPausePlayback()
        }
        // 同步显示后立刻记录真实状态，便于排查厂商冻结导致的「只打日志不弹窗」。
        Log.i(TAG, "quiz requested, showing=${quizOverlay.isShowing}, attempt=1")
    }

    /** 通过媒体键请求暂停当前正在播放的内容（对支持媒体会话的应用有效）。 */
    private fun requestPausePlayback() {
        try {
            val am = getSystemService(AudioManager::class.java)
            // Do not wake previously paused media after a quiz triggered on the launcher.
            if (!am.isMusicActive) return
            @Suppress("DEPRECATION")
            val focus = am.requestAudioFocus(focusListener, AudioManager.STREAM_MUSIC,
                AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
            hasAudioFocus = focus == AudioManager.AUDIOFOCUS_REQUEST_GRANTED
            Log.i(TAG, "temporary audio focus granted=$hasAudioFocus")
            am.dispatchMediaKeyEvent(KeyEvent(KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_MEDIA_PAUSE))
            am.dispatchMediaKeyEvent(KeyEvent(KeyEvent.ACTION_UP, KeyEvent.KEYCODE_MEDIA_PAUSE))
            resumeAfterQuiz = true
        } catch (e: Throwable) {
            Log.w(TAG, "dispatch media pause failed: ${e.message}")
        }
    }

    private fun resumePlayback() {
        if (hasAudioFocus) {
            @Suppress("DEPRECATION")
            getSystemService(AudioManager::class.java).abandonAudioFocus(focusListener)
            hasAudioFocus = false
        }
        if (!resumeAfterQuiz) return
        resumeAfterQuiz = false
        val am = getSystemService(AudioManager::class.java)
        if (!getSystemService(PowerManager::class.java).isInteractive || am.isMusicActive) return
        try {
            am.dispatchMediaKeyEvent(KeyEvent(KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_MEDIA_PLAY))
            am.dispatchMediaKeyEvent(KeyEvent(KeyEvent.ACTION_UP, KeyEvent.KEYCODE_MEDIA_PLAY))
        } catch (e: Exception) { Log.w(TAG, "resume failed", e) }
    }

    /** 仅供自检：模拟本轮未全对，进入下一轮（题数 +1）。 */
    fun debugFailQuiz() {
        quizOverlay.debugFailCurrentAttempt()
    }

    fun debugAnswer(correct: Boolean) = quizOverlay.debugAnswer(correct)
    fun debugState(): String = "seconds=$watchedSeconds,${quizOverlay.debugState()}"

    private fun startForegroundWithNotification() {
        // 小米/MIUI 的 AppsRelaunchController 会拒绝第三方应用的 startForeground，
        // 此时不能让异常杀死服务：降级为普通后台服务 + 唤醒锁 + 看门狗保活。
        try {
            val nm = getSystemService(NotificationManager::class.java)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                nm.createNotificationChannel(
                    NotificationChannel(CHANNEL_ID, "防沉迷守护", NotificationManager.IMPORTANCE_LOW)
                )
            }
            val launchIntent = packageManager.getLaunchIntentForPackage(packageName)
            val pending = PendingIntent.getActivity(
                this, 0, launchIntent,
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
            val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Notification.Builder(this, CHANNEL_ID)
            } else {
                @Suppress("DEPRECATION") Notification.Builder(this)
            }
            val notification = builder
                .setContentTitle("防沉迷守护运行中")
                .setContentText("达到观看时长后将自动弹出答题")
                .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
                .setContentIntent(pending)
                .setOngoing(true)
                .build()

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(
                    NOTIFICATION_ID, notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE,
                )
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
        } catch (e: Throwable) {
            Log.w(TAG, "startForeground rejected, fallback to watchdog: ${e.message}")
        }
    }
}
