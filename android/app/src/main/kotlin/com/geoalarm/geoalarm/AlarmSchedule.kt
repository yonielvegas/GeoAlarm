package com.geoalarm.geoalarm

import java.time.LocalDate

internal data class ScheduledAlarm(
    val id: Long,
    val destination: Destination,
    val sound: Boolean,
    val vibration: Boolean,
    val toneUri: String? = null,
    val destinationLabel: String? = null,
)

internal object AlarmSchedule {
    const val ALL_DAYS = 127

    fun isActive(enabled: Boolean, days: Int, pausedDate: String?, date: LocalDate): Boolean =
        enabled && (days and (1 shl (date.dayOfWeek.value - 1))) != 0 &&
            pausedDate != date.toString()
}
