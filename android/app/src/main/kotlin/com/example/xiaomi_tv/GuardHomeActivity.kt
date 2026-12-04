package com.example.xiaomi_tv

import android.app.Activity
import android.content.Context
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Bundle

class GuardHomeActivity : Activity() {
    companion object {
        fun homeIntent() = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME)
        fun current(context: Context) = homeIntent().resolveActivity(context.packageManager)
        fun enable(context: Context, enabled: Boolean) {
            context.packageManager.setComponentEnabledSetting(
                ComponentName(context, GuardHomeActivity::class.java),
                if (enabled) PackageManager.COMPONENT_ENABLED_STATE_ENABLED else PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                PackageManager.DONT_KILL_APP
            )
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        try {
            if (GuardSettings.read(this).enabled) AntiAddictionService.start(this)
        } finally {
            val original = homeIntent().setPackage("com.mitv.tvhome")
            val target = original.resolveActivity(packageManager)
            if (target != null) {
                startActivity(original.setComponent(target).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            } else {
                enable(this, false)
                startActivity(homeIntent().addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            }
            finish()
        }
    }
}
