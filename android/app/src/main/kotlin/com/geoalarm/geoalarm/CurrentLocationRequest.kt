package com.geoalarm.geoalarm

import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Bundle
import android.os.Handler
import android.os.SystemClock

internal class CurrentLocationRequest(
    private val manager: LocationManager,
    private val handler: Handler,
    private val deliver: (Location?, String?) -> Unit,
) : LocationListener {
    private var finished = false
    private val timeout = Runnable { finish(null, "gps_unavailable") }

    fun start() {
        if (!manager.isProviderEnabled(LocationManager.GPS_PROVIDER)) {
            finish(null, "gps_disabled")
            return
        }
        val providers = listOf(LocationManager.GPS_PROVIDER, "fused", LocationManager.NETWORK_PROVIDER)
            .filter { it in manager.allProviders && manager.isProviderEnabled(it) }

        val cached = providers.mapNotNull { runCatching { manager.getLastKnownLocation(it) }.getOrNull() }
            .filter { usable(it) && SystemClock.elapsedRealtimeNanos() - it.elapsedRealtimeNanos <= 5_000_000_000L }
            .minByOrNull { it.accuracy }
        if (cached != null) {
            finish(cached, null)
            return
        }
        handler.postDelayed(timeout, 15_000)
        val subscribed = providers.map {
            runCatching { manager.requestLocationUpdates(it, 500L, 0f, this, handler.looper) }.isSuccess
        }.any { it }
        if (!subscribed) finish(null, "gps_unavailable")
    }

    override fun onLocationChanged(location: Location) {
        if (usable(location)) finish(location, null)
    }

    override fun onProviderDisabled(provider: String) {
        if (provider == LocationManager.GPS_PROVIDER) finish(null, "gps_disabled")
    }

    override fun onProviderEnabled(provider: String) = Unit
    override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) = Unit

    fun close() {
        if (finished) return
        finished = true
        handler.removeCallbacks(timeout)
        runCatching { manager.removeUpdates(this) }
    }

    private fun finish(location: Location?, error: String?) {
        if (finished) return
        close()
        deliver(location, error)
    }

    private fun usable(location: Location): Boolean =
        SystemClock.elapsedRealtimeNanos() - location.elapsedRealtimeNanos in 0L..15_000_000_000L &&
            location.latitude in -90.0..90.0 && location.longitude in -180.0..180.0 &&
            location.hasAccuracy() && location.accuracy in 0f..150f
}
