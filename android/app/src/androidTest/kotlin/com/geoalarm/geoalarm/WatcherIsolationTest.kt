package com.geoalarm.geoalarm

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class WatcherIsolationTest {
    @Test
    fun detachedFlutterListenerDoesNotInterruptNativeState() {
        val prior = TripSession.snapshot
        val listener = TripSession.sink
        try {
            TripSession.sink = { error("Flutter detached") }
            TripSession.publish(mapOf("phase" to "idle", "gps" to "available"))
            assertNull(TripSession.sink)
            assertEquals("available", TripSession.snapshot["gps"])
            TripSession.publish(mapOf("phase" to "triggered"))
            assertEquals("triggered", TripSession.snapshot["phase"])
        } finally {
            TripSession.publish(prior)
            TripSession.sink = listener
        }
    }
}
