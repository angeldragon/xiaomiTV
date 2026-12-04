package com.example.xiaomi_tv

import org.junit.Assert.*
import org.junit.Test

class GuardLogicTest {
    @Test fun playbackSamplesExcludePausesAndUnknownGaps() {
        val timer = GuardTimer()
        fun sample(time: Long, playing: Boolean) =
            timer.update(time, true, playing, false, maxIntervalMs = 2000)
        sample(0, false)
        sample(8000, true)
        sample(9000, false)
        sample(24000, true)
        sample(25000, true)
        sample(45000, false)
        assertEquals(2000L, timer.elapsedMs)
    }
    @Test fun screenAndQuizBoundariesExcludeIdleTime() {
        val timer = GuardTimer()
        timer.update(0, true, true, false)
        timer.update(60_000, true, false, false)
        assertEquals(60_000L, timer.elapsedMs)
        timer.update(360_000, true, true, false)
        assertEquals(60_000L, timer.elapsedMs)
        timer.update(420_000, true, true, true)
        timer.update(600_000, true, true, true)
        assertEquals(120_000L, timer.elapsedMs)
        timer.reset(600_000)
        timer.update(600_000, true, true, false)
        timer.update(660_000, true, true, false)
        assertEquals(60_000L, timer.elapsedMs)
    }

    @Test fun disablingResetsAndDoesNotCountDisabledInterval() {
        val timer = GuardTimer()
        timer.update(0, true, true, false)
        timer.update(60_000, false, true, false)
        assertEquals(0L, timer.elapsedMs)
        timer.update(600_000, true, true, false)
        assertEquals(0L, timer.elapsedMs)
    }

    @Test fun restartKeepsProgressWithoutCountingUnknownDowntime() {
        val timer = GuardTimer(45_000)
        timer.update(900_000, true, true, false)
        assertEquals(45_000L, timer.elapsedMs)
        timer.update(915_000, true, true, false)
        assertEquals(60_000L, timer.elapsedMs)
    }

    @Test fun fractionalTicksAndFrozenProcessDoNotLoseTime() {
        val timer = GuardTimer()
        timer.update(0, true, true, false)
        (1L..10L).forEach { timer.update(it * 100, true, true, false) }
        assertEquals(1000L, timer.elapsedMs)
        timer.update(3_600_000, true, true, false)
        assertEquals(3_600_000L, timer.elapsedMs)
    }

    @Test fun questionsCoverSubjectsAndNeverTruncateLaterAttempts() {
        val bank = listOf("语文1", "语文2", "数学1", "数学2", "英语1", "英语2")
        for (count in 3..100) {
            val picked = QuizSelection.pick(bank, count) { it.take(2) }
            assertEquals(count, picked.size)
            assertEquals(3, picked.map { it.take(2) }.toSet().size)
            if (count <= bank.size) assertEquals(count, picked.toSet().size)
        }
    }
}
