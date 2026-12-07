package com.geoalarm.geoalarm

import android.Manifest
import android.app.*
import android.content.Intent
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.media.AudioAttributes
import android.media.MediaPlayer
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

internal data class ManualTrip(
    val destination: Destination,
    val sound: Boolean,
    val vibration: Boolean,
)

internal object TripSession {
    var service: TripService? = null
    var monitoring: Boolean = false
        internal set
    var pending: ManualTrip? = null
    var startReply: ((String?) -> Unit)? = null
    var sink: ((Map<String, Any?>) -> Unit)? = null
    var snapshot: Map<String, Any?> = mapOf("phase" to "idle", "gps" to "waiting")
        private set

    fun publish(value: Map<String, Any?>) {
        snapshot = value
        sink?.invoke(value)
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
    private var manualSound = true
    private var manualVibration = true
    private var listening = false
    private var player: MediaPlayer? = null
    private var vibration: Vibrator? = null
    private var alertWakeLock: PowerManager.WakeLock? = null

    private val heartbeat = object : Runnable {
        override fun run() {
            if (!listening) return
            if (checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) != PackageManager.PERMISSION_GRANTED) {
                if (phase == "active") closeTrip("cancelled", "permission") else stopMonitoring("permission")
                return
            }
            val enabled = locations.isProviderEnabled(LocationManager.GPS_PROVIDER)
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
        val reply = if (intent != null && action == null) TripSession.startReply else null
        val manual = if (intent != null && action == null) TripSession.pending else null
        if (intent != null && action == null) {
            TripSession.pending = null
            TripSession.startReply = null
        }

        try {
            reconcileClose()
            if (phase == "idle" && !listening) restoreOpenArrival()
            when {
                action == CANCEL_TRIP || action == ACKNOWLEDGE_ARRIVAL -> {
                    val requested = intent.getLongExtra("id", -1)
                    notificationTransition(action, phase, tripId, requested)?.let { closeTrip(it) }
                    if (phase == "idle" && !listening) refreshWatcher()
                }
                manual != null -> {
                    if (phase != "idle") {
                        reply?.invoke("Ya hay un viaje o una alerta en curso.")
                    } else {
                        startManual(manual)
                        reply?.invoke(null)
                    }
                }
                (action == WATCH_ALARMS || intent == null) && phase == "idle" -> refreshWatcher()
                phase == "idle" && !listening -> stopMonitoring()
            }
        } catch (error: RuntimeException) {
            android.util.Log.e(TAG, "No se pudo iniciar el monitoreo", error)
            if (manual != null && phase == "active") {
                closeTrip("cancelled", "unavailable")
            } else if (phase == "idle") {
                stopMonitoring("unavailable")
            }
            reply?.invoke(error.localizedMessage ?: "Android no pudo iniciar el monitoreo.")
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

    private fun startManual(trip: ManualTrip) {
        // Keep the GPS subscription when the scheduled watcher is already running.
        manualSound = trip.sound
        manualVibration = trip.vibration
        tripId = store.start(trip.destination)
        destination = trip.destination
        phase = "active"
        TripSession.service = this
        startGps()
    }

    private fun refreshWatcher() {
        if (!store.hasScheduledAlarms()) {
            stopMonitoring()
            return
        }
        startGps()
    }

    private fun startGps() {
        startForeground(NOTICE, notification(false))
        if (listening) {
            emit("waiting")
            return
        }
        fix = null
        locations.requestLocationUpdates(LocationManager.GPS_PROVIDER, 1000L, 0f, this)
        listening = true
        TripSession.service = this
        TripSession.monitoring = true
        heartbeat.run()
    }

    override fun onLocationChanged(location: Location) {
        if (!listening || !fresh(location)) return
        if (location.elapsedRealtimeNanos <= (fix?.elapsedRealtimeNanos ?: -1L)) return
        fix = location
        try {
            if (phase == "active") {
                val target = destination ?: return
                val id = tripId ?: return
                if (inside(location, target)) {
                    val saved = runCatching { store.transition(id, "active", "triggered") }
                    if (saved.getOrNull() == false) return
                    saved.onFailure { android.util.Log.e(TAG, "No se pudo guardar la llegada manual", it) }
                    enterArrival(id, target, manualSound, manualVibration, gps = if (saved.isSuccess) "waiting" else "storage_error")
                    return
                }
            } else if (phase == "idle") {
                for (alarm in store.scheduledAlarms()) {
                    if (!inside(location, alarm.destination)) continue
                    val id = store.startScheduled(alarm) ?: continue
                    enterArrival(id, alarm.destination, alarm.sound, alarm.vibration, alarm.id)
                    return
                }
            }
            emit("available", location)
        } catch (error: RuntimeException) {
            android.util.Log.e(TAG, "No se pudo evaluar la llegada", error)
            emit("storage_error")
        }
    }

    private fun inside(location: Location, target: Destination) =
        location.accuracy <= target.radius / 2 && distanceMeters(location, target) <= target.radius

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
        releaseGps()
        emit(gps, alarmId = alarmId)
        // Keep the existing foreground notification as the service anchor. The arrival channel
        // is separate so toggling arrival notifications never suppresses the foreground notice.
        runCatching {
            startForeground(NOTICE, notification(false))
            if (store.settings()["arrivalNotification"] != false) {
                notifications.notify(ARRIVAL_NOTICE, notification(true))
            }
        }.onFailure { android.util.Log.e(TAG, "No se pudo publicar la llegada", it) }
        alert(sound, vibrate)
    }

    override fun onProviderDisabled(provider: String) {
        fix = null
        if (listening) emit("disabled")
    }

    override fun onProviderEnabled(provider: String) {
        if (listening) emit("waiting")
    }

    override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) = Unit

    internal fun cancel(id: Long?): Boolean = tripId == id && phase == "active" && closeTrip("cancelled")
    internal fun acknowledge(id: Long?): Boolean = tripId == id && phase == "triggered" && closeTrip("completed")

    private fun closeTrip(next: String, gps: String = "waiting"): Boolean {
        val id = tripId ?: return false
        val closing = PendingClose(id, phase, next)
        val persisted = persistClose(closing)
        if (!persisted) pendingClose = closing
        phase = next
        releaseGps()
        stopAlert()
        notifications.cancel(ARRIVAL_NOTICE)
        emit(if (persisted) gps else "storage_error")
        tripId = null
        destination = null
        phase = "idle"
        runCatching { refreshWatcher() }.onFailure {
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
                phase == "active" -> "Viaje en curso"
                phase == "triggered" -> "Llegada detectada. Puedes detener la alarma aquí."
                else -> "Alarmas programadas"
            })
            .setContentIntent(open)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setCategory(if (arrival) Notification.CATEGORY_ALARM else Notification.CATEGORY_SERVICE)
            .setOnlyAlertOnce(true)
            .setOngoing(true)
        val id = tripId
        val canAcknowledge = phase == "triggered"
        if (id != null && (canAcknowledge || phase == "active")) {
            val operation = if (canAcknowledge) ACKNOWLEDGE_ARRIVAL else CANCEL_TRIP
            val stop = PendingIntent.getService(this, 0, Intent(this, TripService::class.java).apply {
                action = operation
                data = android.net.Uri.parse("geoalarm://trip/$id")
                putExtra("id", id)
            }, PendingIntent.FLAG_IMMUTABLE)
            builder.addAction(Notification.Action.Builder(
                null, if (canAcknowledge) "Detener alarma" else "Cancelar viaje", stop
            ).build())
        }
        return builder.build()
    }

    private fun alert(sound: Boolean, vibrate: Boolean) {
        val attributes = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).build()
        if (sound || vibrate) runCatching {
            val lock = getSystemService(PowerManager::class.java)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "GeoAlarm:arrival")
            lock.acquire(15_000L)
            alertWakeLock = lock
        }
        if (sound) {
            val uri = android.net.Uri.parse("android.resource://$packageName/${R.raw.geoalarm_pulse}")
            val media = MediaPlayer()
            player = media
            runCatching {
                media.setAudioAttributes(attributes)
                media.setWakeMode(this, PowerManager.PARTIAL_WAKE_LOCK)
                media.setDataSource(this, uri)
                media.isLooping = true
                media.setOnPreparedListener { if (phase == "triggered" && player === it) it.start() }
                media.setOnErrorListener { failed, what, extra ->
                    android.util.Log.e(TAG, "Error de reproducción: $what/$extra")
                    if (player === failed) {
                        player = null
                        failed.release()
                    }
                    true
                }
                media.prepareAsync()
            }.onFailure {
                player = null
                media.release()
                android.util.Log.e(TAG, "No se pudo reproducir la alarma", it)
            }
        }
        if (vibrate) runCatching {
            @Suppress("DEPRECATION")
            val motor = if (Build.VERSION.SDK_INT >= 31) getSystemService(VibratorManager::class.java).defaultVibrator
                else getSystemService(Vibrator::class.java)
            vibration = motor
            motor.vibrate(VibrationEffect.createWaveform(longArrayOf(0, 650, 400), 0), attributes)
        }.onFailure { android.util.Log.e(TAG, "No se pudo iniciar la vibración", it) }
    }

    private fun releaseGps() {
        clock.removeCallbacks(heartbeat)
        runCatching { locations.removeUpdates(this) }
        listening = false
        fix = null
        TripSession.monitoring = false
    }

    private fun stopAlert() {
        player?.release()
        player = null
        vibration?.cancel()
        vibration = null
        alertWakeLock?.let { if (it.isHeld) it.release() }
        alertWakeLock = null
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
        stopAlert()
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
