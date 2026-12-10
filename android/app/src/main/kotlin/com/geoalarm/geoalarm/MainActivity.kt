package com.geoalarm.geoalarm

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.location.Geocoder
import android.location.LocationManager
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.OpenableColumns
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private lateinit var store: TripStore
    private var tonePicker: MethodChannel.Result? = null
    private val searchWorker = Executors.newSingleThreadExecutor()
    private val toneWorker = Executors.newSingleThreadExecutor()
    private val handler = Handler(Looper.getMainLooper())
    private var mapLocations: MapLocationStream? = null
    private var locationRequest: CurrentLocationRequest? = null
    private var permissionCallback: (() -> Unit)? = null
    private var eventListener: ((Map<String, Any?>) -> Unit)? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        store = TripStore(applicationContext)
        if (TripSession.service == null) store.recoverInterrupted()
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(messenger, "geoalarm/native").setMethodCallHandler(::handle)
        val locations = MapLocationStream(getSystemService(LocationManager::class.java), handler, ::hasPreciseLocation)
        mapLocations = locations
        EventChannel(messenger, "geoalarm/map_location").setStreamHandler(locations)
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

    private fun monitoringStatus(): Map<String, Any?> {
        val notifications = getSystemService(android.app.NotificationManager::class.java).areNotificationsEnabled()
        val gps = getSystemService(LocationManager::class.java).isProviderEnabled(LocationManager.GPS_PROVIDER)
        val power = getSystemService(android.os.PowerManager::class.java)
        val precise = hasPreciseLocation()
        val background = hasBackgroundLocation(this)
        val live = TripSession.service?.diagnostics().orEmpty()
        val usableFix = live["gpsRecent"] == true && precise && gps
        return live + mapOf(
            "serviceRunning" to (live["serviceRunning"] == true),
            "gpsSubscribed" to (live["gpsSubscribed"] == true),
            "gpsHasFix" to (live["gpsHasFix"] == true),
            "gpsRecent" to usableFix,
            "running" to TripSession.monitoring,
            "ready" to (usableFix && background && notifications),
            "location" to precise,
            "gps" to gps,
            "notifications" to notifications,
            "fullScreenAllowed" to ArrivalAlarmActivity.fullScreenAllowed(this),
            "arrivalChannelHigh" to getSystemService(android.app.NotificationManager::class.java)
                .getNotificationChannel("geoalarm-arrival-v1")?.let {
                    it.importance >= android.app.NotificationManager.IMPORTANCE_HIGH
                },
            "background" to background,
            "eligibleAlarms" to runCatching { store.scheduledAlarms().size }.getOrNull(),
            "batteryExempt" to power.isIgnoringBatteryOptimizations(packageName),
            "batterySaver" to power.isPowerSaveMode,
            "honor" to listOf(Build.MANUFACTURER, Build.BRAND).any { it.equals("HONOR", ignoreCase = true) },
            "recovery" to BootRecovery.status(this),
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
                    val id = call.argument<Number>("id")?.toLong()
                    val args = (call.arguments as? Map<*, *>).orEmpty().filterKeys {
                        it !in setOf("enabled", "pausedDate")
                    }
                    if (kind != "alarms") {
                        result.success(store.save(kind, id, destination(call), call.argument<String>("phase"), args))
                    } else {
                        val row = if (id != null && args.keys == setOf("kind", "id", "favorite")) {
                            store.setFavorite(id, requireNotNull(call.argument<Boolean>("favorite")))
                        } else {
                            store.saveAlarm(id, destination(call), args)
                        }
                        val refresh = runCatching { syncMonitor() }
                        refresh.onFailure { android.util.Log.w("GeoAlarm", "No se pudo sincronizar el monitoreo", it) }
                        result.success(if (refresh.isFailure) row + ("monitorSyncFailed" to true) else row)
                    }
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
                "exportMonitoringLog" -> result.success(MonitoringLog.export(this))
                "openFullScreenSettings" -> {
                    val opened = Build.VERSION.SDK_INT >= 34 && runCatching {
                        startActivity(Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT,
                            android.net.Uri.fromParts("package", packageName, null)))
                    }.isSuccess
                    result.success(opened)
                }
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
                "requestMapLocationPermission" -> withLocation(result) { result.success(null) }
                "locate" -> withLocation(result) { locate(result) }
                "pickAndroidTone" -> pickTone(ANDROID_TONE, result, Intent(RingtoneManager.ACTION_RINGTONE_PICKER)
                    .putExtra(RingtoneManager.EXTRA_RINGTONE_TYPE, RingtoneManager.TYPE_ALARM)
                    .putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_DEFAULT, false)
                    .putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_SILENT, false)
                    .putExtra(RingtoneManager.EXTRA_RINGTONE_EXISTING_URI, call.argument<String>("toneUri")?.let(Uri::parse)))
                "pickAudioDocument" -> pickTone(AUDIO_DOCUMENT, result, Intent(Intent.ACTION_OPEN_DOCUMENT)
                    .addCategory(Intent.CATEGORY_OPENABLE)
                    .setType("audio/*")
                    .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION))
                "startTonePreview" -> result.success(AlertPlayback.start(
                    this, "tone", sound = true, vibration = false, toneUri = call.argument<String>("toneUri"),
                ))
                "alertPlaybackStatus" -> {
                    val token = call.argument<String>("token")
                    require(token == "tone" || token == "preview")
                    result.success(AlertPlayback.status(token))
                }
                "stopTonePreview" -> {
                    AlertPlayback.stop("tone")
                    result.success(null)
                }
                "startSimulationArrival" -> {
                    val prefs = store.settings()
                    result.success(SimulationArrival.start(
                        this,
                        requireNotNull(call.argument<String>("name")).trim().takeIf { it.isNotEmpty() }
                            ?: "Destino simulado",
                        call.argument<Number>("distance")?.toDouble()?.takeIf { it.isFinite() && it >= 0 },
                        call.argument<Boolean>("sound") ?: (prefs["sound"] != false),
                        call.argument<Boolean>("vibration") ?: (prefs["vibration"] != false),
                        call.argument<String>("toneUri"),
                    ))
                }
                "simulationArrivalStatus" -> result.success(SimulationArrival.status(
                    requireNotNull(call.argument<Number>("id")).toLong(),
                ))
                "stopSimulationArrival" -> {
                    SimulationArrival.stop(this, requireNotNull(call.argument<Number>("id")).toLong())
                    result.success(null)
                }
                "startAlertPreview" -> {
                    val prefs = store.settings()
                    val sound = call.argument<Boolean>("sound") ?: (prefs["sound"] != false)
                    val vibration = call.argument<Boolean>("vibration") ?: (prefs["vibration"] != false)
                    result.success(AlertPlayback.start(this, "preview", sound, vibration, call.argument<String>("toneUri")))
                }
                "stopAlertPreview" -> {
                    AlertPlayback.stop("preview")
                    result.success(null)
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
                if (allowed()) action() else result.error("notification_permission", "Habilita las notificaciones para supervisar las alarmas.", null)
            }
        } else {
            result.error("notification_permission", "Habilita las notificaciones para supervisar las alarmas.", null)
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

    private fun locate(result: MethodChannel.Result) {
        if (locationRequest != null) {
            result.error("location_busy", "Ya se está buscando tu ubicación.", null)
            return
        }
        val manager = getSystemService(LocationManager::class.java)
        val request = CurrentLocationRequest(manager, handler) { location, error ->
            locationRequest = null
            if (location == null) {
                val message = if (error == "gps_disabled") "Activa la ubicación GPS del teléfono."
                    else "No se obtuvo una ubicación reciente. Intenta en un lugar con mejor señal."
                result.error(error ?: "gps_unavailable", message, null)
            } else {
                result.success(mapOf("latitude" to location.latitude, "longitude" to location.longitude,
                    "validForMs" to (15_000L - (android.os.SystemClock.elapsedRealtimeNanos() -
                        location.elapsedRealtimeNanos) / 1_000_000L).coerceIn(1, 15_000)))
            }
        }
        locationRequest = request
        runCatching { request.start() }.onFailure {
            request.close()
            locationRequest = null
            result.error("gps_unavailable", "Android no pudo iniciar la búsqueda de ubicación.", null)
        }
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
    private fun pickTone(request: Int, result: MethodChannel.Result, intent: Intent) {
        check(tonePicker == null) { "Ya hay un selector de audio abierto." }
        AlertPlayback.stop("tone")
        @Suppress("DEPRECATION")
        startActivityForResult(intent, request)
        tonePicker = result
    }

    @Deprecated("Uses the activity result API provided by FlutterActivity")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != ANDROID_TONE && requestCode != AUDIO_DOCUMENT) return
        val result = tonePicker ?: return
        @Suppress("DEPRECATION")
        val uri = if (resultCode != RESULT_OK || data == null) null
            else if (requestCode == AUDIO_DOCUMENT) data.data
            else data.getParcelableExtra<Uri>(RingtoneManager.EXTRA_RINGTONE_PICKED_URI)
        if (uri == null) {
            tonePicker = null
            result.success(null)
            return
        }
        toneWorker.execute {
            val selection = runCatching { readToneSelection(uri, requestCode == AUDIO_DOCUMENT) }
            handler.post {
                if (tonePicker !== result) return@post
                tonePicker = null
                selection.fold(result::success) {
                    result.error("tone_selection", "El audio no está disponible para GeoAlarm.", null)
                }
            }
        }
    }

    private fun readToneSelection(uri: Uri, document: Boolean): Map<String, String> {
        require(uri.scheme == "content")
        val title = if (document) {
            contentResolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
            runCatching {
                contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                    ?.use { if (it.moveToFirst()) it.getString(0) else null }
            }.getOrNull() ?: "Archivo de audio"
        } else {
            val ringtone = RingtoneManager.getRingtone(applicationContext, uri)
            try {
                ringtone?.getTitle(applicationContext) ?: "Tono de Android"
            } finally {
                ringtone?.stop()
            }
        }
        return mapOf("toneUri" to uri.toString(), "toneTitle" to title)
    }

    private companion object {
        const val ANDROID_TONE = 4310
        const val AUDIO_DOCUMENT = 4311
    }

    override fun onDestroy() {
        mapLocations?.close()
        tonePicker?.success(null)
        tonePicker = null
        AlertPlayback.stop("tone")
        locationRequest?.close()
        AlertPlayback.stop("preview")
        if (TripSession.sink === eventListener) TripSession.sink = null
        searchWorker.shutdownNow()
        toneWorker.shutdownNow()
        if (::store.isInitialized) store.close()
        super.onDestroy()
    }
}
