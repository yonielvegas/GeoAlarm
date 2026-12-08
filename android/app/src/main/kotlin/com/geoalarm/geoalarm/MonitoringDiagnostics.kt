package com.geoalarm.geoalarm

import android.content.Context
import android.os.SystemClock
import java.time.Instant

// Call sites supply only technical event names, booleans, counts and timing metrics.
internal object MonitoringLog {
    private const val LIMIT = 240

    private fun preferences(context: Context) =
        context.getSharedPreferences("monitoring_log", Context.MODE_PRIVATE)

    fun record(context: Context, event: String) {
        runCatching {
            val prefs = preferences(context)
            val index = prefs.getInt("next", 0)
            prefs.edit()
                .putString("event_$index", "${Instant.now()} $event")
                .putInt("next", (index + 1) % LIMIT)
                .apply()
        }.onFailure { android.util.Log.w("GeoAlarm", "monitoring_log_write_error") }
    }

    fun export(context: Context): String {
        val entries = preferences(context).all
        val next = entries["next"] as? Int ?: 0
        return (0 until LIMIT).mapNotNull { entries["event_${(next + it) % LIMIT}"] as? String }
            .joinToString("\n")
    }
}

internal data class GpsReading(val elapsedMs: Long, val accuracyM: Float) {
    fun ageMs(now: Long = SystemClock.elapsedRealtime()): Long = now - elapsedMs
    fun isRecent(now: Long = SystemClock.elapsedRealtime()): Boolean = ageMs(now) in 0..20_000
}

internal fun nextQueuedAlarm(
    queued: MutableMap<Long, ScheduledAlarm>,
    accuracyM: Float?,
    distanceM: (ScheduledAlarm) -> Double,
): ScheduledAlarm? {
    if (accuracyM == null) return null
    val candidates = queued.values.iterator()
    while (candidates.hasNext()) {
        val alarm = candidates.next()
        val radius = alarm.destination.radius
        if (accuracyM > radius / 2) continue
        if (distanceM(alarm) <= radius) return alarm
        candidates.remove()
    }
    return null
}

internal class GpsSubscription {
    var active = false
        private set
    var count = 0
        private set

    fun start(register: () -> Unit): Boolean {
        if (active) return false
        register()
        active = true
        count++
        return true
    }

    fun stop(unregister: () -> Unit) {
        if (!active) return
        try {
            unregister()
        } finally {
            active = false
        }
    }
}
