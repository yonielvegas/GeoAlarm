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
    private lateinit var power: PowerManager
    private lateinit var store: TripStore
    private var tripId: Long? = null
    private var destination: Destination? = null
    private var arrivalLabel: String? = null
    private var phase = "idle"
    private var fix: Location? = null
    private val subscription = GpsSubscription()
    private val listening get() = subscription.active
    private var foreground = false
    private var foregroundText: String? = null
    private var lastReading: GpsReading? = null
    private var lastSampleMs: Long? = null
    private var lastCallbackMs: Long? = null
    private var lastGpsState: String? = null

    internal fun diagnostics(): Map<String, Any?> {
        val reading = lastReading
        return mapOf(
            "serviceRunning" to foreground,
            "gpsSubscribed" to listening,
            "gpsSubscriptions" to subscription.count,
            "gpsHasFix" to (reading != null),
            "gpsRecent" to (listening && fix != null && reading?.isRecent() == true),
            "lastFixAgeMs" to reading?.ageMs(),
            "lastFixAccuracyM" to reading?.accuracyM,
            "gpsState" to lastGpsState,
            "wakeLockHeld" to (monitoringWakeLock?.isHeld == true),
        )
    }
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
                MonitoringLog.record(this@TripService, "permission precise=false")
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
            if (pendingClose != null) runCatching {
                reconcileClose()
                dispatchQueued()
            }.onFailure { MonitoringLog.record(this@TripService, "close_retry_error") }
            emit(gps, current)
            clock.postDelayed(this, 2000)
        }
    }

    override fun onCreate() {
        super.onCreate()
        locations = getSystemService(LocationManager::class.java)
        notifications = getSystemService(NotificationManager::class.java)
        power = getSystemService(PowerManager::class.java)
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
        val source = when (action) {
            RESTORE_ALARMS -> "boot"
            WATCH_ALARMS -> "watch"
            null -> "sticky"
            else -> "notification"
        }
        MonitoringLog.record(this, "start source=$source precise=${hasPreciseLocation(this)} background=${hasBackgroundLocation(this)}")
        try {
            if (action == RESTORE_ALARMS) {
                awaitingBootFix = true
                promote()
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
            MonitoringLog.record(this, "start_failed reason=${BootRecovery.failure(error)}")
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
        enterArrival(id, target, sound = false, vibrate = false, restored = true)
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
        promote()
        if (!subscription.start {
            mapGpsHandoff.startWatcher {
                if (Build.VERSION.SDK_INT >= 31) {
                    val request = LocationRequest.Builder(1_000L)
                        .setQuality(LocationRequest.QUALITY_HIGH_ACCURACY)
                        .setMaxUpdateDelayMillis(0L)
                        .build()
                    locations.requestLocationUpdates(LocationManager.GPS_PROVIDER, request, mainExecutor, this)
                } else {
                    locations.requestLocationUpdates(LocationManager.GPS_PROVIDER, 1_000L, 0f, this)
                }
            }
        }) return
        lastCallbackMs = null
        lastSampleMs = null
        MonitoringLog.record(this, "gps_subscribed count=${subscription.count} requestedIntervalMs=1000")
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
        if (!listening) return
        val now = SystemClock.elapsedRealtime()
        val interval = lastCallbackMs?.let { now - it }
        lastCallbackMs = now
        val reading = GpsReading(location.elapsedRealtimeNanos / 1_000_000L, location.accuracy)
        val valid = fresh(location) && reading.elapsedMs > (lastReading?.elapsedMs ?: -1)
        val previousSample = lastSampleMs
        // Bound write frequency while capturing gaps immediately after a delayed callback.
        if (previousSample == null || now - previousSample >= 30_000 || (interval ?: 0) >= 20_000) {
            lastSampleMs = now
            MonitoringLog.record(this, "gps_sample valid=$valid intervalMs=$interval ageMs=${reading.ageMs(now)} accuracyM=${reading.accuracyM} screenInteractive=${power.isInteractive}")
        }
        if (!valid) return
        if (lastReading == null) MonitoringLog.record(this, "gps_first_fix accuracyM=${reading.accuracyM}")
        lastReading = reading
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
                        MonitoringLog.record(this, "geofence_rearmed")
                    }
                } else if (location.accuracy <= radius / 2 && distance <= radius) {
                    if (queued.putIfAbsent(alarm.id, alarm) == null) {
                        MonitoringLog.record(this, "geofence_entry queued=${queued.size}")
                    }
                }
            }
            dispatchQueued()
            emit("available", location)
        } catch (error: RuntimeException) {
            android.util.Log.e(TAG, "No se pudo evaluar la llegada", error)
            MonitoringLog.record(this, "geofence_evaluation_error")
            emit("storage_error")
        }
    }

    private fun pruneQueue(eligible: Map<Long, ScheduledAlarm>) {
        queued.entries.removeAll { (id, alarm) -> eligible[id] != alarm }
        exitTracker.keep(eligible.keys)
    }

    private fun dispatchQueued() {
        if (phase != "idle" || pendingClose != null) return
        if (queued.isEmpty() || !listening || !hasPreciseLocation(this) ||
            !locations.isProviderEnabled(LocationManager.GPS_PROVIDER)
        ) return
        val current = fix?.takeIf(::fresh)
        while (true) {
            val alarm = nextQueuedAlarm(queued, current?.accuracy) { candidate ->
                distanceMeters(checkNotNull(current), candidate.destination)
            } ?: return
            val id = store.startScheduled(alarm)
            queued.remove(alarm.id)
            if (id == null) continue
            claimed.add(alarm.id)
            enterArrival(id, alarm.destination, alarm.sound, alarm.vibration, alarm.id,
                toneUri = alarm.toneUri, label = alarm.destinationLabel)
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
        toneUri: String? = null,
        label: String? = null,
        restored: Boolean = false,
    ) {
        SimulationArrival.stopCurrent(this)
        tripId = id
        destination = target
        arrivalLabel = label?.takeIf { it.isNotBlank() } ?: target.name
        phase = "triggered"
        TripSession.service = this
        // Publish the urgent notice before refreshing the foreground monitoring notice.
        runCatching {
            if (store.settings()["arrivalNotification"] != false) {
                val urgent = notification(true, fullScreen = !restored)
                notifications.notify(ARRIVAL_NOTICE, urgent)
                val importance = notifications.getNotificationChannel(ARRIVAL_CHANNEL)?.importance
                val fullScreenAttached = urgent.fullScreenIntent != null
                val enabled = notifications.areNotificationsEnabled()
                val interactive = power.isInteractive
                MonitoringLog.record(this, "arrival_notice submitted=true restored=$restored " +
                    "fullScreen=$fullScreenAttached notifications=$enabled " +
                    "channelImportance=$importance interactive=$interactive")
            } else {
                MonitoringLog.record(this, "arrival_notice disabled_by_preference")
            }
        }.onFailure {
            MonitoringLog.record(this, "arrival_notification_error")
            android.util.Log.e(TAG, "No se pudo publicar la llegada", it)
        }
        emit(gps, alarmId = alarmId)
        runCatching { promote() }.onFailure {
            MonitoringLog.record(this, "foreground_notice_error")
            android.util.Log.e(TAG, "No se pudo actualizar el aviso de monitoreo", it)
        }
        val token = "arrival:$id"
        AlertPlayback.start(this, token, sound, vibrate, toneUri) {
            if (phase == "triggered" && tripId == id) {
                val audio = AlertPlayback.status(token)
                MonitoringLog.record(this, "alert state=${audio?.get("audioState")} fallback=${audio?.get("fallback")} vibration=$vibrate volume=${audio?.get("alarmVolume")}")
                TripSession.publish(TripSession.snapshot + ("alertAudio" to audio))
            }
        }
    }

    override fun onProviderDisabled(provider: String) {
        fix = null
        if (listening) emit("disabled")
    }

    override fun onProviderEnabled(provider: String) {
        if (listening) {
            if (awaitingBootFix) BootRecovery.record(this, "gps_subscribed")
            emit("waiting")
        }
    }

    override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) = Unit

    internal fun arrivalPresentation(id: Long): ArrivalPresentation? {
        if (phase != "triggered" || tripId != id) return null
        val target = destination ?: return null
        val current = fix?.takeIf {
            hasPreciseLocation(this) && locations.isProviderEnabled(LocationManager.GPS_PROVIDER) && fresh(it)
        }
        return ArrivalPresentation(arrivalLabel ?: target.name, current?.let { distanceMeters(it, target) })
    }

    internal fun acknowledge(id: Long?): Boolean = tripId == id && phase == "triggered" && closeTrip("completed")

    private fun closeTrip(next: String, gps: String = "waiting"): Boolean {
        val id = tripId ?: return false
        val closing = PendingClose(id, phase, next)
        val persisted = persistClose(closing)
        if (!persisted) pendingClose = closing
        phase = next
        AlertPlayback.stop("arrival:$id")
        MonitoringLog.record(this, "acknowledged persisted=$persisted subscribed=$listening")
        notifications.cancel(ARRIVAL_NOTICE)
        emit(if (persisted) gps else "storage_error")
        tripId = null
        destination = null
        arrivalLabel = null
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
        if (lastGpsState != status) {
            lastGpsState = status
            MonitoringLog.record(this, "gps_state state=$status")
        }
        refreshForegroundNotice()
        TripSession.publish(mapOf(
            "phase" to phase, "gps" to status, "name" to target?.name, "id" to tripId, "alarmId" to alarmId,
            "monitoring" to TripSession.monitoring,
            "alertAudio" to tripId?.takeIf { phase == "triggered" }?.let { AlertPlayback.status("arrival:$it") },
            "destination" to target?.let {
                mapOf("latitude" to it.latitude, "longitude" to it.longitude, "radius" to it.radius)
            },
            "distance" to location?.let { point -> target?.let { distanceMeters(point, it) } },
            "latitude" to location?.latitude, "longitude" to location?.longitude
        ))
    }

    private fun foregroundMessage(): String = when {
        phase == "triggered" -> "Llegada detectada. Puedes detener la alarma aquí."
        !locations.isProviderEnabled(LocationManager.GPS_PROVIDER) -> "GPS apagado. Activa la ubicación del teléfono."
        lastGpsState == "permission" -> "Revisa el permiso de ubicación precisa."
        fix?.let(::fresh) == true -> "Alarmas programadas"
        else -> "Esperando una ubicación GPS válida"
    }

    private fun promote() {
        if (!foreground) {
            startForeground(NOTICE, notification(false))
            foreground = true
            foregroundText = foregroundMessage()
            MonitoringLog.record(this, "foreground_started")
        } else refreshForegroundNotice()
    }

    private fun refreshForegroundNotice() {
        if (!foreground) return
        val message = foregroundMessage()
        if (foregroundText == message) return
        foregroundText = message
        runCatching { notifications.notify(NOTICE, notification(false)) }
            .onFailure { MonitoringLog.record(this, "foreground_notice_error") }
    }

    private fun notification(arrival: Boolean, fullScreen: Boolean = false): Notification {
        val activeArrival = tripId?.takeIf { phase == "triggered" }
        val arrivalScreen = activeArrival?.let { ArrivalAlarmActivity.pendingIntent(this, it) }
        val open = arrivalScreen ?: PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }, PendingIntent.FLAG_IMMUTABLE)
        val builder = Notification.Builder(this, if (arrival) ARRIVAL_CHANNEL else CHANNEL)
            .setSmallIcon(R.drawable.geoalarm_status)
            .setGroup(if (arrival) "geoalarm-urgent-arrival" else "geoalarm-monitoring")
            .setContentTitle(if (arrival) getString(R.string.arrival_nearby) else "Monitoreo GeoAlarm")
            .setContentText(when {
                arrival -> arrivalLabel ?: getString(R.string.arrival_nearby)
                phase == "triggered" -> "Llegada detectada. Puedes detener la alarma aquí."
                else -> foregroundMessage()
            })
            .setContentIntent(open)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setCategory(if (arrival) Notification.CATEGORY_ALARM else Notification.CATEGORY_SERVICE)
            .setPriority(if (arrival) Notification.PRIORITY_HIGH else Notification.PRIORITY_DEFAULT)
            .setOnlyAlertOnce(true)
            .setOngoing(true)
        if (fullScreen && activeArrival != null) ArrivalAlarmActivity.attachPresentation(this, builder, activeArrival)
        val id = activeArrival
        if (id != null) {
            val operation = ACKNOWLEDGE_ARRIVAL
            val stop = PendingIntent.getService(this, 0, Intent(this, TripService::class.java).apply {
                action = operation
                data = android.net.Uri.parse("geoalarm://trip/$id")
                putExtra("id", id)
            }, PendingIntent.FLAG_IMMUTABLE)
            builder.addAction(Notification.Action.Builder(
                null, getString(R.string.arrival_stop), stop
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
            monitoringWakeLock = power
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "GeoAlarm:monitoring")
                .apply {
                    setReferenceCounted(false)
                    acquire()
                }
        }.onFailure {
            MonitoringLog.record(this, "wakelock_error")
            android.util.Log.w(TAG, "No se pudo mantener activo el monitoreo GPS", it)
        }
    }

    private fun releaseGps() {
        keepMonitoringAwake(false)
        clock.removeCallbacks(heartbeat)
        if (listening) MonitoringLog.record(this, "gps_unsubscribed")
        runCatching { subscription.stop { mapGpsHandoff.stopWatcher { locations.removeUpdates(this) } } }
            .onFailure { MonitoringLog.record(this, "gps_unsubscribe_error") }
        fix = null
        TripSession.monitoring = false
    }

    private fun stopMonitoring(gps: String = "waiting") {
        val wasListening = listening
        releaseGps()
        if (wasListening || gps != "waiting") emit(gps)
        foreground = false
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        MonitoringLog.record(this, "task_removed subscribed=$listening")
        super.onTaskRemoved(rootIntent)
    }

    override fun onDestroy() {
        val hadGps = listening
        foreground = false
        MonitoringLog.record(this, "service_destroyed subscribed=$hadGps")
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
