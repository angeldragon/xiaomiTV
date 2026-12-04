package com.example.xiaomi_tv

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Flutter 侧只是一个可选的设置/状态面板；真正的防沉迷逻辑在 AntiAddictionService。
 * 打开 App 时顺带确保服务已启动（服务本身开机自启，无需打开 App）。
 */
class MainActivity : FlutterActivity() {

    companion object {
        private const val CHANNEL = "com.example.xiaomi_tv/guard"
        private const val REQ_NOTIFICATION = 1001
    }

    private var homeResult: MethodChannel.Result? = null
    private fun isGuardHome() = Build.VERSION.SDK_INT >= 29 &&
        getSystemService(android.app.role.RoleManager::class.java)
            .isRoleHeld(android.app.role.RoleManager.ROLE_HOME)

    private fun setHome(enabled: Boolean, result: MethodChannel.Result) {
        check(homeResult == null)
        if (!enabled || isGuardHome()) {
            if (!enabled) GuardHomeActivity.enable(this, false)
            result.success(isGuardHome())
            return
        }
        check(GuardHomeActivity.current(this)?.packageName == "com.mitv.tvhome")
        check(Build.VERSION.SDK_INT >= 29)
        val roles = getSystemService(android.app.role.RoleManager::class.java)
        check(roles.isRoleAvailable(android.app.role.RoleManager.ROLE_HOME))
        GuardHomeActivity.enable(this, true)
        try {
            homeResult = result
            startActivityForResult(roles.createRequestRoleIntent(android.app.role.RoleManager.ROLE_HOME), 1002)
        } catch (e: Exception) {
            homeResult = null
            GuardHomeActivity.enable(this, false)
            throw e
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == 1002) {
            val active = isGuardHome()
            if (!active) GuardHomeActivity.enable(this, false)
            homeResult?.success(active)
            homeResult = null
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "isGuardHome" -> result.success(isGuardHome())
                        "setGuardHome" -> setHome(call.arguments == true, result)
                        "startService" -> {
                            AntiAddictionService.start(this)
                            result.success(true)
                        }
                        "stopService" -> {
                            stopService(Intent(this, AntiAddictionService::class.java))
                            result.success(true)
                        }
                        "isRunning" -> result.success(AntiAddictionService.isRunning)
                        "hasBootAccess" -> result.success(Build.VERSION.SDK_INT >= 31 &&
                            getSystemService(android.app.NotificationManager::class.java)
                                .isNotificationListenerAccessGranted(android.content.ComponentName(this, GuardSystemListener::class.java)))
                        "watchedSeconds" -> result.success(AntiAddictionService.watchedSeconds)
                        "canDrawOverlays" -> result.success(Settings.canDrawOverlays(this))
                        "openOverlaySettings" -> {
                            val i = Intent(
                                Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                                Uri.parse("package:$packageName"),
                            )
                            i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(i)
                            result.success(true)
                        }
                        "openAutostartSettings" -> {
                            openManufacturerSettings()
                            result.success(true)
                        }
                        "syncSettings" -> {
                            val enabled = call.argument<Boolean>("enabled")
                            val minutes = call.argument<Int>("minutes")
                            val bankUrl = call.argument<String>("bankUrl")
                            GuardSettings.write(this, enabled, minutes, bankUrl, call.hasArgument("bankUrl"))
                            AntiAddictionService.instance?.settingsChanged()
                            result.success(true)
                        }
                        "showTestQuiz" -> {
                            AntiAddictionService.start(this) {
                                action = AntiAddictionService.ACTION_SHOW_QUIZ
                            }
                            result.success(true)
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Throwable) {
                    result.error("GUARD_ERROR", e.message, null)
                }
            }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // The default launcher may have been restored from the system settings.
        if (homeResult == null && savedInstanceState == null && !isGuardHome()) {
            GuardHomeActivity.enable(this, false)
        }
        // Android 13+ 前台服务通知需要通知权限（不授予服务仍运行，仅通知不可见）。
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQ_NOTIFICATION)
        }
        // 首次安装后打开设置页即拉起服务；之后开机由 BootReceiver 自动拉起。
        AntiAddictionService.start(this)
    }

    /** 尽量跳转到厂商的自启动/权限管理页（小米电视通常在"应用权限管理"里）。 */
    private fun openManufacturerSettings() {
        val candidates = listOf(
            Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS).takeIf { Build.VERSION.SDK_INT >= 31 },
            Intent().setClassName(
                "com.miui.securitycenter",
                "com.miui.permcenter.autostart.AutoStartManagementActivity",
            ),
            Intent().setClassName(
                "com.miui.securitycenter",
                "com.miui.powerkeeper.autostart.AutoStartManagementActivity",
            ),
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName")),
        )
        for (i in candidates.filterNotNull()) {
            try {
                i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                if (i.resolveActivity(packageManager) != null) {
                    startActivity(i)
                    return
                }
            } catch (_: Throwable) {
                // 继续尝试下一个
            }
        }
        startActivity(Intent(Settings.ACTION_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }
}
