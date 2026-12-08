package com.geoalarm.geoalarm

import org.junit.Assert.*
import org.junit.Test

class MonitoringContinuityTest {
    @Test
    fun repeatedWatchAndAcknowledgmentReuseTheSameGpsRegistration() {
        val subscription = GpsSubscription()
        var registered = 0
        var removed = 0
        val register = { registered++; Unit }
        assertTrue(subscription.start(register))
        repeat(3) { assertFalse(subscription.start(register)) }
        assertEquals(1, registered)
        assertEquals(1, subscription.count)
        assertTrue(subscription.active)

        subscription.stop { removed++ }
        subscription.stop { removed++ }
        assertEquals(1, removed)
        assertFalse(subscription.active)
        assertTrue(subscription.start(register))
        assertEquals(2, registered)
    }

    @Test
    fun failedRegistrationDoesNotReportAnActiveSubscription() {
        val subscription = GpsSubscription()
        assertTrue(runCatching { subscription.start { error("registration failed") } }.isFailure)
        assertFalse(subscription.active)
        assertEquals(0, subscription.count)
        assertTrue(subscription.start {})
    }

    @Test
    fun fixAgeIsMonotonicAndExpiresAfterTwentySeconds() {
        val fix = GpsReading(elapsedMs = 10_000, accuracyM = 12f)
        assertFalse(fix.isRecent(now = 9_999))
        assertTrue(fix.isRecent(now = 10_000))
        assertTrue(fix.isRecent(now = 30_000))
        assertFalse(fix.isRecent(now = 30_001))
        assertEquals(20_001L, fix.ageMs(now = 30_001))
    }
}
