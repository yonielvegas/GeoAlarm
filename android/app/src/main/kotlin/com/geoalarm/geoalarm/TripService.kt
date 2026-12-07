package com.geoalarm.geoalarm

import android.Manifest
import android.app.*
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.RingtoneManager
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
    var pending: Destination? = null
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
    private var player: MediaPlayer? = null
    private var vibration: Vibrator? = null
    private var prefs: Map<String, Any> = emptyMap()

    private val heartbeat = object : Runnable {
        override fun run() {
            if (phase != "active") return
            if (checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) != PackageManager.PERMISSION_GRANTED) {
                closeTrip("cancelled", "permission")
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
        notifications.createNotificationChannel(NotificationChannel(CHANNEL, "Viaje GeoAlarm", NotificationManager.IMPORTANCE_DEFAULT).apply {
            setSound(null, null)
            enableVibration(false)
        })
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val action = intent?.action
        if (action == CANCEL_TRIP || action == ACKNOWLEDGE_ARRIVAL) {
            notificationTransition(action, phase, tripId, intent.getLongExtra("id", -1))?.let { closeTrip(it) }
            if (phase == "idle") stopSelf()
            return START_NOT_STICKY
        }
        if (phase != "idle") return START_NOT_STICKY
        val target = TripSession.pending
        TripSession.pending = null
        val reply = TripSession.startReply
        TripSession.startReply = null
        if (target == null) {
            stopSelf()
            return START_NOT_STICKY
        }
        destination = target
        try {
            startForeground(NOTICE, notification(false))
            prefs = store.settings()
            tripId = store.start(target)
            phase = "active"
            locations.requestLocationUpdates(LocationManager.GPS_PROVIDER, 1000L, 0f, this)
        } catch (error: RuntimeException) {
            val id = tripId
            if (id != null) runCatching { store.transition(id, "active", "cancelled") }
            phase = "cancelled"
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf()
            reply?.invoke(error.localizedMessage ?: "Android no inició el monitoreo.")
            return START_NOT_STICKY
        }
        TripSession.service = this
        notifications.notify(NOTICE, notification(false))
        heartbeat.run()
        reply?.invoke(null)
        return START_NOT_STICKY
    }

    override fun onLocationChanged(location: Location) {
        val target = destination ?: return
        if (phase != "active" || !fresh(location)) return
        if (location.elapsedRealtimeNanos <= (fix?.elapsedRealtimeNanos ?: -1L)) return
        fix = location
        val distance = distanceMeters(location, target)
        if (location.accuracy <= target.radius / 2 && distance <= target.radius) {
            val id = tripId ?: return
            val persisted = runCatching { store.transition(id, "active", "triggered") }
            if (persisted.getOrNull() == false) return
            if (persisted.isFailure) {
                android.util.Log.e("GeoAlarm", "No se pudo registrar la llegada", persisted.exceptionOrNull())
            }
            phase = "triggered"
            releaseGps()
            emit(if (persisted.isSuccess) "waiting" else "storage_error")
            notifications.notify(NOTICE, notification(true))
            alert()
        } else {
            emit("available", location)
        }
    }

    override fun onProviderDisabled(provider: String) {
        fix = null
        if (phase == "active") emit("disabled")
    }

    override fun onProviderEnabled(provider: String) {
        if (phase == "active") emit("waiting")
    }

    override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) = Unit

    internal fun cancel(id: Long?): Boolean = tripId == id && phase == "active" && closeTrip("cancelled")
    internal fun acknowledge(id: Long?): Boolean = tripId == id && phase == "triggered" && closeTrip("completed")

    private fun closeTrip(next: String, gps: String = "waiting"): Boolean {
        val id = tripId ?: return false
        val previous = phase
        val persisted = runCatching {
            store.transition(id, previous, next) ||
                (previous == "triggered" && store.transition(id, "active", next))
        }.getOrDefault(false)
        if (!persisted) android.util.Log.e("GeoAlarm", "No se pudo guardar el cierre del viaje")
        phase = next
        releaseGps()
        stopAlert()
        emit(if (persisted) gps else "storage_error")
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
        return true
    }

    private fun emit(gps: String, location: Location? = null) {
        val target = destination ?: return
        TripSession.publish(mapOf(
            "phase" to phase, "gps" to gps, "name" to target.name, "id" to tripId,
            "destination" to mapOf("latitude" to target.latitude, "longitude" to target.longitude, "radius" to target.radius),
            "distance" to location?.let { distanceMeters(it, target) },
            "latitude" to location?.latitude, "longitude" to location?.longitude
        ))
    }

    private fun notification(arrival: Boolean): Notification {
        val open = PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }, PendingIntent.FLAG_IMMUTABLE)
        val builder = Notification.Builder(this, CHANNEL)
            .setSmallIcon(android.R.drawable.ic_dialog_map)
            .setContentTitle(if (arrival) "Destino cercano" else "Monitoreo GeoAlarm")
            .setContentText(if (arrival) "Abre GeoAlarm para detener la alarma." else "Viaje en curso")
            .setContentIntent(open)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setOnlyAlertOnce(true)
            .setOngoing(true)
        tripId?.let { id ->
            val stop = PendingIntent.getService(this, id.hashCode(), Intent(this, TripService::class.java).apply {
                action = if (arrival) ACKNOWLEDGE_ARRIVAL else CANCEL_TRIP
                putExtra("id", id)
            }, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
            builder.addAction(Notification.Action.Builder(null, if (arrival) "Detener alarma" else "Cancelar viaje", stop).build())
        }
        return builder.build()
    }

    private fun alert() {
        if (prefs["sound"] == true) runCatching {
            val uri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
                ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
            val media = MediaPlayer()
            player = media
            media.setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).build())
            media.setDataSource(this, uri)
            media.isLooping = true
            media.setOnPreparedListener { if (phase == "triggered" && player === it) it.start() }
            media.prepareAsync()
        }
        if (prefs["vibration"] == true) runCatching {
            @Suppress("DEPRECATION")
            val motor = if (Build.VERSION.SDK_INT >= 31) getSystemService(VibratorManager::class.java).defaultVibrator
                else getSystemService(Vibrator::class.java)
            vibration = motor
            motor.vibrate(VibrationEffect.createWaveform(longArrayOf(0, 650, 400), 0))
        }
    }

    private fun releaseGps() {
        clock.removeCallbacks(heartbeat)
        runCatching { locations.removeUpdates(this) }
    }

    private fun stopAlert() {
        player?.release()
        player = null
        vibration?.cancel()
        vibration = null
    }

    override fun onDestroy() {
        releaseGps()
        stopAlert()
        if (phase == "active") {
            tripId?.let { id -> runCatching { store.transition(id, "active", "cancelled") } }
            phase = "cancelled"
            emit("waiting")
        }
        if (TripSession.service === this) TripSession.service = null
        store.close()
        super.onDestroy()
    }

    companion object {
        private const val CHANNEL = "geoalarm-travel"
        private const val NOTICE = 405
    }
}
