package com.geoalarm.geoalarm

import android.location.LocationManager

internal fun isMapGpsFix(provider: String?) = provider == LocationManager.GPS_PROVIDER

internal val mapGpsHandoff = MapGpsHandoff()

// All transitions and location registrations run on the Android main looper.
internal class MapGpsHandoff {
    private var observer: (() -> Unit)? = null
    var watcherOwnsGps = false
        private set

    fun observe(listener: () -> Unit) {
        observer = listener
    }

    fun detach(listener: () -> Unit) {
        if (observer === listener) observer = null
    }

    fun startWatcher(register: () -> Unit) {
        val wasOwned = watcherOwnsGps
        watcherOwnsGps = true
        try {
            // Switching the map to passive removes its active request first.
            observer?.invoke()
            register()
        } catch (error: RuntimeException) {
            watcherOwnsGps = wasOwned
            runCatching { observer?.invoke() }.onFailure(error::addSuppressed)
            throw error
        }
    }

    fun stopWatcher(unregister: () -> Unit) {
        unregister()
        if (!watcherOwnsGps) return
        watcherOwnsGps = false
        observer?.invoke()
    }
}
