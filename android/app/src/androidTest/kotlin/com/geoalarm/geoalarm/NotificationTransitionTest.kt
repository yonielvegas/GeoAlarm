package com.geoalarm.geoalarm

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class NotificationTransitionTest {
    @Test
    fun cancelDoesNotSilenceAnArrival() {
        assertNull(notificationTransition(CANCEL_TRIP, "triggered", 42, 42))
        assertEquals("completed", notificationTransition(ACKNOWLEDGE_ARRIVAL, "triggered", 42, 42))
    }

    @Test
    fun actionsApplyOnlyToTheirTripAndPhase() {
        assertNull(notificationTransition(CANCEL_TRIP, "active", 42, 41))
        assertNull(notificationTransition(ACKNOWLEDGE_ARRIVAL, "active", 42, 42))
        assertEquals("cancelled", notificationTransition(CANCEL_TRIP, "active", 42, 42))
    }
}
