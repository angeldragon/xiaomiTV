package com.example.xiaomi_tv

import android.app.Activity
import android.os.Bundle

/**
 * 透明的引导 Activity：开机或看门狗唤醒时短暂进入前台以启动守护服务，
 * 然后立即关闭，不显示任何界面、不进入最近任务、用户完全无感。
 */
class BootstrapActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        AntiAddictionService.start(this)
        WatchdogReceiver.schedule(this)
        finish()
    }
}
