package com.example.xiaomi_tv

/** Monotonic timer. The previous interval's state owns its elapsed time. */
class GuardTimer(var elapsedMs: Long = 0) {
    private var last: Long? = null
    private var counting = false

    fun update(now: Long, enabled: Boolean, interactive: Boolean, quiz: Boolean, maxIntervalMs: Long = Long.MAX_VALUE) {
        last?.let {
            val interval = now - it
            if (counting && interval in 0..maxIntervalMs) elapsedMs += interval
        }
        last = now
        counting = enabled && interactive && !quiz
        if (!enabled) elapsedMs = 0
    }

    fun reset(now: Long) { elapsedMs = 0; last = now }
}
