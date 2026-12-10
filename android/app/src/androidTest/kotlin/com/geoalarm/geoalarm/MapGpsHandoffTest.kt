package com.geoalarm.geoalarm

import android.location.LocationManager
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class MapGpsHandoffTest {
    @Test
    fun passiveFixMustComeFromGps() {
        assertTrue(isMapGpsFix(LocationManager.GPS_PROVIDER))
        assertFalse(isMapGpsFix(LocationManager.NETWORK_PROVIDER))
        assertFalse(isMapGpsFix(LocationManager.PASSIVE_PROVIDER))
        assertFalse(isMapGpsFix("fused"))
        assertFalse(isMapGpsFix(null))
    }

    @Test
    fun mapAndWatcherUnregisterBeforeTheOtherRequestsGps() {
        val handoff = MapGpsHandoff()
        val calls = mutableListOf<String>()
        val map: () -> Unit = {
            calls += if (handoff.watcherOwnsGps) "map releases GPS" else "map requests GPS"
        }
        handoff.observe(map)

        handoff.startWatcher { calls += "watcher requests GPS" }
        handoff.stopWatcher { calls += "watcher releases GPS" }
        handoff.detach(map)
        handoff.startWatcher { calls += "watcher requests GPS" }

        assertEquals(listOf(
            "map releases GPS", "watcher requests GPS",
            "watcher releases GPS", "map requests GPS",
            "watcher requests GPS",
        ), calls)
    }

    @Test
    fun failedMapReleasePreventsWatcherRegistration() {
        val handoff = MapGpsHandoff()
        var attempted = false
        handoff.observe {
            if (handoff.watcherOwnsGps) throw SecurityException("map release failed")
        }

        val failure = runCatching { handoff.startWatcher { attempted = true } }

        assertTrue(failure.exceptionOrNull() is SecurityException)
        assertFalse(attempted)
        assertFalse(handoff.watcherOwnsGps)
    }

    @Test
    fun failedWatcherRegistrationReturnsGpsToMap() {
        val handoff = MapGpsHandoff()
        val ownership = mutableListOf<Boolean>()
        handoff.observe { ownership += handoff.watcherOwnsGps }

        val failure = runCatching { handoff.startWatcher { throw SecurityException("GPS denied") } }

        assertTrue(failure.exceptionOrNull() is SecurityException)
        assertEquals(listOf(true, false), ownership)
    }

    @Test
    fun failedWatcherReleaseDoesNotLetTheMapRequestGps() {
        val handoff = MapGpsHandoff()
        val ownership = mutableListOf<Boolean>()
        handoff.observe { ownership += handoff.watcherOwnsGps }
        handoff.startWatcher {}

        val failure = runCatching { handoff.stopWatcher { throw SecurityException("release failed") } }

        assertTrue(failure.exceptionOrNull() is SecurityException)
        assertTrue(handoff.watcherOwnsGps)
        assertEquals(listOf(true), ownership)
    }
}
