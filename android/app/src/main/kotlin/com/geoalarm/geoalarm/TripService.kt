package com.geoalarm.geoalarm

import android.Manifest
import android.app.*
import android.content.Intent
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.location.LocationRequest
import android.os.*
import kotlin.math.*

internal fun distanceMeters(a: Location, b: Destination): Double {
    val lat = Math.toRadians(a.latitude)
    val target = Math.toRadians(b.latitude)
    val longitudeDelta = Math.toRadians(b.longitude - a.longitude)
    val h = sin((target - lat) / 2).pow(2) +
        cos(lat) * cos(target) * sin(longitudeDelta / 2).pow(2)
    return 2 * 6371008.8 * asin(sqrt(h.coerceIn(0.0, 1.0)))
}

internal fun fresh(location: Location): Boolean {
    val age = SystemClock.elapsedRealtimeNanos() - location.elapsedRealtimeNanos
    return age in 0L..20_000_000_000L && location.latitude in -90.0..90.0 &&
        location.longitude in -180.0..180.0 && location.hasAccuracy() &&
        location.accuracy in 0f..100f
}

internal const val CANCEL_TRIP = "com.geoalarm.geoalarm.CANCEL_TRIP"
internal const val ACKNOWLEDGE_ARRIVAL = "com.geoalarm.geoalarm.ACKNOWLEDGE_ARRIVAL"

internal fun notificationTransition(action: String?, phase: String, expectedId: Long?, requestedId: Long): String? {
    if (expectedId == null || requestedId != expectedId) return null
    return when {
        action == CANCEL_TRIP && phase == "active" -> "cancelled"
        action == ACKNOWLEDGE_ARRIVAL && phase == "triggered" -> "completed"
        else -> null
    }
}

internal object TripSession {
    var service: TripService? = null
    var monitoring: Boolean = false
        internal set
    var sink: ((Map<String, Any?>) -> Unit)? = null
    var snapshot: Map<String, Any?> = mapOf("phase" to "idle", "gps" to "waiting")
        private set

    fun publish(value: Map<String, Any?>) {
        snapshot = value
        val listener = sink
        runCatching { listener?.invoke(value) }.onFailure {
            // A detached Flutter engine must never interrupt the Android watcher.
            if (sink === listener) sink = null
            android.util.Log.w("GeoAlarm", "Canal de interfaz desconectado", it)
        }
    }
}

class TripService : Service(), LocationListener {
    private val clock = Handler(Looper.getMainLooper())
    private lateinit var locations: LocationManager
    private lateinit var notifications: NotificationManager
    private lateinit var store: TripStore
    private var tripId: Long? = null
    private var destination: Destination? = null
    private var phase = "idle"
    private var fix: Location? = null
    private var listening = false
    private var awaitingBootFix = false
    private var claimsLoaded = false
    private var monitoringWakeLock: PowerManager.WakeLock? = null
    private val exitTracker = GeofenceExitTracker()
    private val queued = linkedMapOf<Long, ScheduledAlarm>()
    private var claimed = mutableSetOf<Long>()

    private val heartbeat = object : Runnable {
        override fun run() {
            if (!listening) return
            if (checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) != PackageManager.PERMISSION_GRANTED) {
                if (phase == "triggered") {
                    releaseGps()
                    emit("permission")
                } else stopMonitoring("permission")
                return
            }
            val enabled = locations.isProviderEnabled(LocationManager.GPS_PROVIDER)
            keepMonitoringAwake(enabled)
            val current = fix?.takeIf { enabled && fresh(it) }
            val gps = when {
                !enabled -> "disabled"
                current != null -> "available"
                fix != null -> "stale"
                else -> "waiting"
            }
            emit(gps, current)
            clock.postDelayed(this, 2000)
        }
    }

    override fun onCreate() {
        super.onCreate()
        locations = getSystemService(LocationManager::class.java)
        notifications = getSystemService(NotificationManager::class.java)
        store = TripStore(this)
        notifications.createNotificationChannels(listOf(
            NotificationChannel(CHANNEL, "Monitoreo GeoAlarm", NotificationManager.IMPORTANCE_DEFAULT),
            NotificationChannel(ARRIVAL_CHANNEL, "Llegadas GeoAlarm", NotificationManager.IMPORTANCE_HIGH)
        ).onEach {
            // Playback is controlled by the alarm settings, independent of notification delivery.
            it.setSound(null, null)
            it.enableVibration(false)
        })
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val action = intent?.action
        try {
            if (action == RESTORE_ALARMS) {
                awaitingBootFix = true
                startForeground(NOTICE, notification(false))
                BootRecovery.record(this, "foreground_started")
            }
            if (!claimsLoaded) {
                claimed = store.claimedAlarms().toMutableSet()
                claimsLoaded = true
            }
            reconcileClose()
            if (phase == "idle" && !listening) restoreOpenArrival()
            when {
                action == CANCEL_TRIP || action == ACKNOWLEDGE_ARRIVAL -> {
                    val requested = intent.getLongExtra("id", -1)
                    notificationTransition(action, phase, tripId, requested)?.let { closeTrip(it) }
                    if (phase == "idle" && !listening) refreshWatcher()
                }
                action == WATCH_ALARMS || action == RESTORE_ALARMS || intent == null -> refreshWatcher()
                phase == "idle" && !listening -> stopMonitoring()
            }
        } catch (error: RuntimeException) {
            if (awaitingBootFix) {
                awaitingBootFix = false
                val reason = if (error is android.database.sqlite.SQLiteException) "storage_error"
                    else BootRecovery.failure(error, locations.isProviderEnabled(LocationManager.GPS_PROVIDER))
                BootRecovery.block(this, reason)
            }
            android.util.Log.e(TAG, "No se pudo iniciar el monitoreo: ${error.javaClass.simpleName}")
            if (phase == "idle") stopMonitoring("unavailable")
        }
        return if (listening || phase == "triggered") START_STICKY else START_NOT_STICKY
    }

    private fun restoreOpenArrival() {
        store.recoverInterrupted()
        val open = store.list("history").firstOrNull { it["phase"] == "triggered" && it["simulated"] != true }
            ?: return
        val id = open["id"] as Long
        val target = Destination(
            open["name"] as String, open["latitude"] as Double,
            open["longitude"] as Double, open["radius"] as Double
        )
        // The history row is authoritative. Recovery exposes acknowledgment without replaying audio.
        enterArrival(id, target, sound = false, vibrate = false)
    }

    private fun refreshWatcher() {
        if (!store.hasScheduledAlarms()) {
            if (awaitingBootFix) {
                BootRecovery.record(this, if (phase == "triggered") "arrival_restored" else "no_schedules")
                BootRecovery.clearNotice(this)
            }
            awaitingBootFix = false
            queued.clear()
            if (phase == "triggered") {
                releaseGps()
                emit("waiting")
            } else stopMonitoring()
            return
        }
        val eligible = store.scheduledAlarms().associateBy { it.id }
        pruneQueue(eligible)
        if (checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED) startGps()
        else {
            if (awaitingBootFix) BootRecovery.block(this, "precise_required")
            awaitingBootFix = false
            if (phase != "triggered") stopMonitoring("permission")
        }
    }

    private fun startGps() {
        startForeground(NOTICE, notification(false))
        if (listening) {
            emit("waiting")
            return
        }
        fix = null
        if (Build.VERSION.SDK_INT >= 31) {
            val request = LocationRequest.Builder(1_000L)
                .setQuality(LocationRequest.QUALITY_HIGH_ACCURACY)
                .setMaxUpdateDelayMillis(0L)
                .build()
            locations.requestLocationUpdates(LocationManager.GPS_PROVIDER, request, mainExecutor, this)
        } else {
            locations.requestLocationUpdates(LocationManager.GPS_PROVIDER, 1_000L, 0f, this)
        }
        listening = true
        TripSession.service = this
        TripSession.monitoring = true
        if (awaitingBootFix) {
            val gpsEnabled = locations.isProviderEnabled(LocationManager.GPS_PROVIDER)
            BootRecovery.record(this, if (gpsEnabled) "gps_subscribed" else "gps_waiting_enabled")
            android.util.Log.i(TAG, "Restauración: elegibles hoy=${store.scheduledAlarms().size}")
        }
        BootRecovery.clearNotice(this)
        heartbeat.run()
    }

    override fun onLocationChanged(location: Location) {
        if (!listening || !fresh(location)) return
        if (location.elapsedRealtimeNanos <= (fix?.elapsedRealtimeNanos ?: -1L)) return
        val resumedGps = fix?.let(::fresh) != true
        fix = location
        if (awaitingBootFix) {
            awaitingBootFix = false
            BootRecovery.record(this, "gps_fix")
        }
        try {
            val eligible = store.scheduledAlarms().associateBy { it.id }
            pruneQueue(eligible)
            for (alarm in eligible.values) {
                val radius = alarm.destination.radius
                val distance = distanceMeters(location, alarm.destination)
                if (alarm.id in claimed) {
                    if (exitTracker.confirmed(alarm.id, distance, radius, location.accuracy,
                            location.elapsedRealtimeNanos / 1_000_000L)) {
                        store.rearmAlarm(alarm.id)
                        claimed.remove(alarm.id)
                    }
                } else if (location.accuracy <= radius / 2 && distance <= radius) {
                    queued.putIfAbsent(alarm.id, alarm)
                }
            }
            dispatchQueued()
            if (resumedGps) notifications.notify(NOTICE, notification(false))
            emit("available", location)
        } catch (error: RuntimeException) {
            android.util.Log.e(TAG, "No se pudo evaluar la llegada", error)
            emit("storage_error")
        }
    }

    private fun pruneQueue(eligible: Map<Long, ScheduledAlarm>) {
        queued.entries.removeAll { (id, alarm) -> eligible[id] != alarm }
        exitTracker.keep(eligible.keys)
    }

    private fun dispatchQueued() {
        if (phase != "idle") return
        while (queued.isNotEmpty()) {
            val alarm = queued.entries.first().value
            val id = store.startScheduled(alarm)
            queued.remove(alarm.id)
            if (id == null) continue
            claimed.add(alarm.id)
            enterArrival(id, alarm.destination, alarm.sound, alarm.vibration, alarm.id)
            return
        }
    }
    private fun enterArrival(
        id: Long,
        target: Destination,
        sound: Boolean,
        vibrate: Boolean,
        alarmId: Long? = null,
        gps: String = "waiting",
    ) {
        tripId = id
        destination = target
        phase = "triggered"
        TripSession.service = this
        emit(gps, alarmId = alarmId)
        // Keep the existing foreground notification as the service anchor. The arrival channel
        // is separate so toggling arrival notifications never suppresses the foreground notice.
        runCatching {
            startForeground(NOTICE, notification(false))
            if (store.settings()["arrivalNotification"] != false) {
                notifications.notify(ARRIVAL_NOTICE, notification(true))
            }
        }.onFailure { android.util.Log.e(TAG, "No se pudo publicar la llegada", it) }
        AlertPlayback.start(this, "arrival:$id", sound, vibrate)
    }

    override fun onProviderDisabled(provider: String) {
        fix = null
        if (listening) {
            notifications.notify(NOTICE, notification(false))
            emit("disabled")
        }
    }

    override fun onProviderEnabled(provider: String) {
        if (listening) {
            if (awaitingBootFix) BootRecovery.record(this, "gps_subscribed")
            notifications.notify(NOTICE, notification(false))
            emit("waiting")
        }
    }

    override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) = Unit

    internal fun acknowledge(id: Long?): Boolean = tripId == id && phase == "triggered" && closeTrip("completed")

    private fun closeTrip(next: String, gps: String = "waiting"): Boolean {
        val id = tripId ?: return false
        val closing = PendingClose(id, phase, next)
        val persisted = persistClose(closing)
        if (!persisted) pendingClose = closing
        phase = next
        AlertPlayback.stop("arrival:$id")
        notifications.cancel(ARRIVAL_NOTICE)
        emit(if (persisted) gps else "storage_error")
        tripId = null
        destination = null
        phase = "idle"
        runCatching {
            dispatchQueued()
            refreshWatcher()
        }.onFailure {
            android.util.Log.e(TAG, "No se pudo retomar el monitoreo", it)
            stopMonitoring("unavailable")
        }
        return true
    }

    private fun persistClose(close: PendingClose): Boolean = runCatching {
        store.transition(close.id, close.from, close.to) ||
            (close.from == "triggered" && store.transition(close.id, "active", close.to)) ||
            store.list("history").none {
                it["id"] == close.id && it["phase"] in setOf("active", "triggered")
            }
    }.onFailure { android.util.Log.e(TAG, "No se pudo guardar el cierre", it) }.getOrDefault(false)

    private fun reconcileClose() {
        val pending = pendingClose ?: return
        if (persistClose(pending)) pendingClose = null
    }

    private fun emit(gps: String, location: Location? = null, alarmId: Long? = null) {
        val target = destination
        val status = if (pendingClose != null) "storage_error" else gps
        TripSession.publish(mapOf(
            "phase" to phase, "gps" to status, "name" to target?.name, "id" to tripId, "alarmId" to alarmId,
            "monitoring" to TripSession.monitoring,
            "destination" to target?.let {
                mapOf("latitude" to it.latitude, "longitude" to it.longitude, "radius" to it.radius)
            },
            "distance" to location?.let { point -> target?.let { distanceMeters(point, it) } },
            "latitude" to location?.latitude, "longitude" to location?.longitude
        ))
    }

    private fun notification(arrival: Boolean): Notification {
        val open = PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }, PendingIntent.FLAG_IMMUTABLE)
        val builder = Notification.Builder(this, if (arrival) ARRIVAL_CHANNEL else CHANNEL)
            .setSmallIcon(R.drawable.geoalarm_status)
            .setContentTitle(if (arrival) "Destino cercano" else "Monitoreo GeoAlarm")
            .setContentText(when {
                arrival -> "Detén la alarma al llegar."
                phase == "triggered" -> "Llegada detectada. Puedes detener la alarma aquí."
                !locations.isProviderEnabled(LocationManager.GPS_PROVIDER) -> "GPS apagado. Activa la ubicación del teléfono."
                fix?.let(::fresh) == true -> "Alarmas programadas"
                else -> "Esperando una ubicación GPS válida"
            })
            .setContentIntent(open)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setCategory(if (arrival) Notification.CATEGORY_ALARM else Notification.CATEGORY_SERVICE)
            .setOnlyAlertOnce(true)
            .setOngoing(true)
        val id = tripId
        val canAcknowledge = phase == "triggered"
        if (id != null && canAcknowledge) {
            val operation = ACKNOWLEDGE_ARRIVAL
            val stop = PendingIntent.getService(this, 0, Intent(this, TripService::class.java).apply {
                action = operation
                data = android.net.Uri.parse("geoalarm://trip/$id")
                putExtra("id", id)
            }, PendingIntent.FLAG_IMMUTABLE)
            builder.addAction(Notification.Action.Builder(
                null, "Detener alarma", stop
            ).build())
        }
        return builder.build()
    }

    private fun keepMonitoringAwake(active: Boolean) {
        if (!active) {
            monitoringWakeLock?.let { if (it.isHeld) it.release() }
            monitoringWakeLock = null
            return
        }
        if (monitoringWakeLock?.isHeld == true) return
        runCatching {
            monitoringWakeLock = getSystemService(PowerManager::class.java)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "GeoAlarm:monitoring")
                .apply {
                    setReferenceCounted(false)
                    acquire()
                }
        }.onFailure { android.util.Log.w(TAG, "No se pudo mantener activo el monitoreo GPS", it) }
    }

    private fun releaseGps() {
        keepMonitoringAwake(false)
        clock.removeCallbacks(heartbeat)
        runCatching { locations.removeUpdates(this) }
        listening = false
        fix = null
        TripSession.monitoring = false
    }

    private fun stopMonitoring(gps: String = "waiting") {
        val wasListening = listening
        releaseGps()
        if (wasListening || gps != "waiting") emit(gps)
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    override fun onDestroy() {
        val hadGps = listening
        releaseGps()
        tripId?.let { AlertPlayback.stop("arrival:$it") }
        notifications.cancel(ARRIVAL_NOTICE)
        if (phase == "active") {
            tripId?.let { id -> runCatching { store.transition(id, "active", "cancelled") } }
            phase = "cancelled"
        }
        if (hadGps || phase != "idle") emit("waiting")
        if (TripSession.service === this) TripSession.service = null
        store.close()
        super.onDestroy()
    }

    private data class PendingClose(val id: Long, val from: String, val to: String)

    companion object {
        private var pendingClose: PendingClose? = null
        private const val TAG = "GeoAlarm"
        private const val CHANNEL = "geoalarm-travel"
        private const val ARRIVAL_CHANNEL = "geoalarm-arrival-v1"
        private const val NOTICE = 405
        private const val ARRIVAL_NOTICE = 406
    }
}
