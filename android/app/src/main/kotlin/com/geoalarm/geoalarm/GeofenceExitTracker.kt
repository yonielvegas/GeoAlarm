package com.geoalarm.geoalarm

internal class GeofenceExitTracker {
    private val outsideSince = mutableMapOf<Long, Long>()

    fun confirmed(id: Long, distance: Double, radius: Double, accuracy: Float, elapsedMs: Long): Boolean {
        if (distance <= radius + 25 + accuracy) {
            outsideSince.remove(id)
            return false
        }
        val previous = outsideSince.putIfAbsent(id, elapsedMs) ?: return false
        if (elapsedMs - previous < 3_000) return false
        outsideSince.remove(id)
        return true
    }

    fun keep(ids: Set<Long>) {
        outsideSince.keys.retainAll(ids)
    }
}
