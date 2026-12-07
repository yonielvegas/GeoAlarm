package com.geoalarm.geoalarm

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.location.Geocoder
import android.location.LocationManager
import android.os.Build
import android.os.CancellationSignal
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private lateinit var store: TripStore
    private val searchWorker = Executors.newSingleThreadExecutor()
    private val handler = Handler(Looper.getMainLooper())
    private var permissionCallback: (() -> Unit)? = null
    private var eventListener: ((Map<String, Any?>) -> Unit)? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        store = TripStore(applicationContext)
        if (TripSession.service == null && TripSession.pending == null) store.recoverInterrupted()
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(messenger, "geoalarm/native").setMethodCallHandler(::handle)
        EventChannel(messenger, "geoalarm/trip").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                val listener: (Map<String, Any?>) -> Unit = { events.success(it) }
                eventListener = listener
                TripSession.sink = listener
                events.success(snapshot())
            }

            override fun onCancel(arguments: Any?) {
                if (TripSession.sink === eventListener) TripSession.sink = null
                eventListener = null
            }
        })
    }

    override fun onPostResume() {
        super.onPostResume()
        if (::store.isInitialized) runCatching { syncMonitor() }
    }

    private fun syncMonitor() {
        val watch = Intent(this, TripService::class.java).setAction(WATCH_ALARMS)
        if (TripSession.service != null) {
            startService(watch)
        } else if (store.hasScheduledAlarms() && hasPreciseLocation()) {
            startForegroundService(watch)
        }
    }

    private fun hasPreciseLocation() =
        checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED

    private fun monitoringStatus(): Map<String, Boolean> {
        val notifications = getSystemService(android.app.NotificationManager::class.java)
        return mapOf(
            "running" to TripSession.monitoring,
            "location" to hasPreciseLocation(),
            "gps" to getSystemService(LocationManager::class.java).isProviderEnabled(LocationManager.GPS_PROVIDER),
            "notifications" to notifications.areNotificationsEnabled(),
            "background" to hasBackgroundLocation(this)
        )
    }

    private fun snapshot(): Map<String, Any?> {
        if (TripSession.snapshot["phase"] != "idle") return TripSession.snapshot
        val arrival = store.list("history").firstOrNull { it["phase"] == "triggered" }
        return if (arrival == null) TripSession.snapshot else mapOf(
            "phase" to "triggered", "gps" to "waiting", "name" to arrival["name"], "id" to arrival["id"], "destination" to arrival
        )
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "snapshot" -> result.success(snapshot())
                "list" -> result.success(store.list(requireNotNull(call.argument<String>("kind"))))
                "save" -> {
                    val kind = requireNotNull(call.argument<String>("kind"))
                    val args = (call.arguments as? Map<*, *>).orEmpty().filterKeys {
                        it !in setOf("enabled", "pausedDate")
                    }
                    val id = store.save(kind, call.argument<Number>("id")?.toLong(), destination(call),
                        call.argument<String>("phase"), args)
                    if (kind == "alarms") syncMonitor()
                    result.success(id)
                }
                "delete" -> {
                    store.delete(requireNotNull(call.argument<String>("kind")), requireNotNull(call.argument<Number>("id")).toLong())
                    syncMonitor()
                    result.success(null)
                }
                "setAlarmState" -> {
                    val id = requireNotNull(call.argument<Number>("id")).toLong()
                    val mode = requireNotNull(call.argument<String>("mode"))
                    val update = {
                        runCatching {
                            store.setAlarmState(id, mode)
                            syncMonitor()
                        }.fold({ result.success(monitoringStatus()) }, {
                            result.error("schedule_update", "No se pudo actualizar el monitoreo. Revisa los permisos y vuelve a abrir GeoAlarm.", null)
                        })
                    }
                    if (mode == "enable") withLocation(result) { withNotifications(result, update) } else update()
                }
                "monitoringStatus" -> result.success(monitoringStatus())
                "openNotificationSettings" -> {
                    startActivity(Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                        .putExtra(Settings.EXTRA_APP_PACKAGE, packageName))
                    result.success(null)
                }
                "openBackgroundSettings" -> {
                    if (Build.VERSION.SDK_INT == 29 && hasPreciseLocation() && !hasBackgroundLocation(this)) {
                        requestOnce(result, arrayOf(Manifest.permission.ACCESS_BACKGROUND_LOCATION)) {
                            result.success(monitoringStatus())
                        }
                    } else {
                        startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, android.net.Uri.parse("package:$packageName")))
                        result.success(null)
                    }
                }
                "settings" -> result.success(store.settings())
                "saveSettings" -> {
                    store.setSettings(call.arguments as Map<*, *>)
                    result.success(store.settings())
                }
                "locate" -> withLocation(result) { locate(result) }
                "start" -> {
                    val target = destination(call)
                    val id = call.argument<Number>("id")?.toLong()
                    withLocation(result) { withNotifications(result) { start(target, id, result) } }
                }
                "cancel" -> {
                    TripSession.service?.cancel(call.argument<Number>("id")?.toLong())
                    result.success(snapshot())
                }
                "acknowledge" -> {
                    val id = call.argument<Number>("id")?.toLong()
                    if (TripSession.service?.acknowledge(id) != true) {
                        val open = store.list("history").firstOrNull { it["phase"] == "triggered" }
                        if (open != null && open["id"] == id && store.transition(open.getValue("id") as Long, "triggered", "completed")) {
                            TripSession.publish(mapOf("phase" to "completed", "gps" to "waiting", "name" to open["name"]))
                        }
                    }
                    result.success(snapshot())
                }
                "search" -> search(
                    requireNotNull(call.argument<String>("query")).trim(),
                    call.argument<Number>("latitude")?.toDouble(), call.argument<Number>("longitude")?.toDouble(), result
                )
                "openSettings" -> {
                    startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, android.net.Uri.parse("package:$packageName")))
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (error: RuntimeException) {
            result.error("invalid_operation", error.localizedMessage ?: "Operación inválida.", null)
        }
    }

    private fun destination(call: MethodCall) = Destination(
        requireNotNull(call.argument<String>("name")).trim(),
        requireNotNull(call.argument<Number>("latitude")).toDouble(),
        requireNotNull(call.argument<Number>("longitude")).toDouble(),
        requireNotNull(call.argument<Number>("radius")).toDouble()
    )

    private fun withLocation(result: MethodChannel.Result, action: () -> Unit) {
        val hasPrecise = { checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED }
        if (hasPrecise()) {
            action()
            return
        }
        requestOnce(result, arrayOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION)) {
            if (hasPrecise()) action() else result.error("location_permission", "Activa el permiso de ubicación precisa en Ajustes.", null)
        }
    }

    private fun withNotifications(result: MethodChannel.Result, action: () -> Unit) {
        val allowed = { getSystemService(android.app.NotificationManager::class.java).areNotificationsEnabled() }
        if (allowed()) {
            action()
        } else if (Build.VERSION.SDK_INT >= 33 && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
            requestOnce(result, arrayOf(Manifest.permission.POST_NOTIFICATIONS)) {
                if (allowed()) action() else result.error("notification_permission", "Habilita las notificaciones para iniciar el viaje.", null)
            }
        } else {
            result.error("notification_permission", "Habilita las notificaciones para iniciar el viaje.", null)
        }
    }

    private fun requestOnce(result: MethodChannel.Result, permissions: Array<String>, after: () -> Unit) {
        if (permissionCallback != null) {
            result.error("permission_busy", "Hay un permiso pendiente.", null)
            return
        }
        permissionCallback = after
        requestPermissions(permissions, 201)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 201) {
            val callback = permissionCallback
            permissionCallback = null
            callback?.invoke()
        }
    }

    private fun start(target: Destination, alarmId: Long?, result: MethodChannel.Result) {
        if (TripSession.pending != null || snapshot()["phase"] in setOf("active", "triggered")) {
            result.error("trip_busy", "Primero termina el viaje actual.", null)
            return
        }
        if (!getSystemService(LocationManager::class.java).isProviderEnabled(LocationManager.GPS_PROVIDER)) {
            result.error("gps_disabled", "Activa la ubicación del teléfono.", null)
            return
        }
        try {
            if (TripSession.service == null) store.recoverInterrupted()
        } catch (error: RuntimeException) {
            result.error("storage_error", "No se pudo guardar el viaje. Revisa el almacenamiento.", null)
            return
        }
        val trip = try {
            if (alarmId == null) {
                val prefs = store.settings()
                ManualTrip(target, prefs["sound"] != false, prefs["vibration"] != false)
            } else {
                val alarm = store.scheduledAlarms().firstOrNull { it.id == alarmId }
                if (alarm == null) {
                    result.error("alarm_inactive", "La alarma no está activa hoy.", null)
                    return
                }
                ManualTrip(alarm.destination, alarm.sound, alarm.vibration)
            }
        } catch (error: RuntimeException) {
            result.error("storage_error", "No se pudo leer la configuración de la alarma.", null)
            return
        }
        TripSession.pending = trip
        val reply: (String?) -> Unit = { error ->
            if (error == null) result.success(snapshot()) else result.error("start_failed", error, null)
        }
        TripSession.startReply = reply
        try {
            startForegroundService(Intent(this, TripService::class.java))
        } catch (error: RuntimeException) {
            TripSession.pending = null
            TripSession.startReply = null
            result.error("start_failed", error.localizedMessage ?: "No se pudo iniciar el servicio.", null)
            return
        }
        handler.postDelayed({
            if (TripSession.startReply === reply) {
                TripSession.pending = null
                TripSession.startReply = null
                result.error("start_timeout", "Android no confirmó el inicio.", null)
            }
        }, 8000)
    }

    private fun locate(result: MethodChannel.Result) {
        val manager = getSystemService(LocationManager::class.java)
        if (!manager.isProviderEnabled(LocationManager.GPS_PROVIDER)) {
            result.error("gps_disabled", "Activa la ubicación del teléfono.", null)
            return
        }
        val cancellation = CancellationSignal()
        var done = false
        val finish: (android.location.Location?) -> Unit = { location ->
            if (!done) {
                done = true
                if (location != null && fresh(location)) {
                    result.success(mapOf("latitude" to location.latitude, "longitude" to location.longitude, "validForMs" to (20000L - (android.os.SystemClock.elapsedRealtimeNanos() - location.elapsedRealtimeNanos) / 1000000L).coerceIn(0, 20000)))
                } else {
                    result.error("gps_unavailable", "Aún no hay una ubicación GPS reciente.", null)
                }
            }
        }
        if (Build.VERSION.SDK_INT >= 30) {
            manager.getCurrentLocation(LocationManager.GPS_PROVIDER, cancellation, mainExecutor) { finish(it) }
        } else {
            val listener = object : android.location.LocationListener {
                override fun onLocationChanged(location: android.location.Location) {
                    manager.removeUpdates(this)
                    finish(location)
                }
                override fun onProviderEnabled(provider: String) = Unit
                override fun onProviderDisabled(provider: String) = Unit
                override fun onStatusChanged(provider: String?, status: Int, extras: android.os.Bundle?) = Unit
            }
            cancellation.setOnCancelListener { manager.removeUpdates(listener) }
            manager.requestLocationUpdates(LocationManager.GPS_PROVIDER, 1000, 0f, listener)
        }
        handler.postDelayed({
            cancellation.cancel()
            finish(null)
        }, 15000)
    }

    private fun search(query: String, latitude: Double?, longitude: Double?, result: MethodChannel.Result) {
        if (query.length !in 2..200 || !Geocoder.isPresent()) {
            result.error("search_unavailable", "Escribe al menos dos caracteres o elige el destino en el mapa.", null)
            return
        }

        var completed = false
        fun deliver(rows: List<Map<String, Any>>?) {
            if (completed) return
            completed = true
            if (rows != null) result.success(rows)
            else result.error("search_failed", "El buscador no respondió. Puedes elegir el destino en el mapa.", null)
        }

        handler.postDelayed({ deliver(null) }, 12000)
        val lastKnown = if ((latitude == null || longitude == null) && hasPreciseLocation()) {
            runCatching {
                getSystemService(LocationManager::class.java).getLastKnownLocation(LocationManager.GPS_PROVIDER)
                    ?.takeIf { android.os.SystemClock.elapsedRealtimeNanos() - it.elapsedRealtimeNanos in 0L..300_000_000_000L }
            }.getOrNull()
        } else null
        searchWorker.execute {
            val rows = runCatching { PanamaSearch(applicationContext).find(query, latitude ?: lastKnown?.latitude, longitude ?: lastKnown?.longitude) }.getOrNull()
            handler.post { deliver(rows) }
        }
    }
    override fun onDestroy() {
        if (TripSession.sink === eventListener) TripSession.sink = null
        searchWorker.shutdownNow()
        if (::store.isInitialized) store.close()
        super.onDestroy()
    }
}
