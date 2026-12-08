package com.geoalarm.geoalarm

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.location.LocationManager
import android.os.Build
import android.os.UserManager
import android.util.Log

internal const val WATCH_ALARMS = "com.geoalarm.geoalarm.WATCH"
internal const val RESTORE_ALARMS = "com.geoalarm.geoalarm.RESTORE"

internal fun hasPreciseLocation(context: Context): Boolean =
    context.checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED

internal fun hasBackgroundLocation(context: Context): Boolean =
    hasPreciseLocation(context) && (Build.VERSION.SDK_INT < 29 ||
        context.checkSelfPermission(Manifest.permission.ACCESS_BACKGROUND_LOCATION) == PackageManager.PERMISSION_GRANTED)

internal object BootRecovery {
    private const val NOTICE = 407
    private const val CHANNEL = "geoalarm-resume"

    private fun preferences(context: Context) = context.getSharedPreferences("boot_recovery", Context.MODE_PRIVATE)

    fun status(context: Context): String? = preferences(context).getString("status", null)

    fun record(context: Context, status: String) {
        Log.i("GeoAlarmRecovery", status)
        MonitoringLog.record(context, "recovery status=$status")
        preferences(context).edit().putString("status", status).apply()
    }

    fun failure(error: RuntimeException, gpsEnabled: Boolean = true): String = when {
        error is SecurityException && !gpsEnabled -> "gps_disabled"
        error is SecurityException -> "security_rejected"
        Build.VERSION.SDK_INT >= 31 && error is android.app.ForegroundServiceStartNotAllowedException -> "start_rejected"
        else -> "start_error"
    }

    fun clearNotice(context: Context) {
        context.getSystemService(NotificationManager::class.java).cancel(NOTICE)
    }

    fun block(context: Context, reason: String) {
        record(context, reason)
        val manager = context.getSystemService(NotificationManager::class.java)
        if (!manager.areNotificationsEnabled()) {
            MonitoringLog.record(context, "recovery_notice_disabled")
            return
        }
        val message = when (reason) {
            "precise_required" -> "Abre GeoAlarm y concede el permiso de ubicación precisa."
            "background_required" -> "Abre GeoAlarm y selecciona Permitir siempre en Ubicación."
            "gps_disabled" -> "Activa la ubicación del teléfono y abre GeoAlarm."
            "storage_error" -> "No se pudieron leer las alarmas. Abre GeoAlarm y revisa tu lista."
            "security_rejected" -> "Android rechazó el acceso a ubicación. Revisa los permisos y abre GeoAlarm."
            else -> "Android no inició el monitoreo. Abre GeoAlarm para reintentarlo."
        }
        val destination = Intent(context, MainActivity::class.java)
        manager.createNotificationChannel(NotificationChannel(CHANNEL, "Reanudar monitoreo", NotificationManager.IMPORTANCE_DEFAULT))
        val open = PendingIntent.getActivity(context, 407, destination, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        manager.notify(NOTICE, Notification.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.geoalarm_status)
            .setContentTitle("Monitoreo pendiente")
            .setContentText(message)
            .setStyle(Notification.BigTextStyle().bigText(message))
            .setContentIntent(open)
            .setAutoCancel(true)
            .build())
    }
}

class AlarmBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_BOOT_COMPLETED) return
        // BOOT_COMPLETED is delivered after the first unlock. The database uses credential storage.
        if (!context.getSystemService(UserManager::class.java).isUserUnlocked) {
            Log.i("GeoAlarmRecovery", "waiting_unlock")
            return
        }
        BootRecovery.record(context, "boot_received")
        val configured = try {
            TripStore(context).use { it.hasScheduledAlarms() || it.hasPendingArrival() }
        } catch (error: RuntimeException) {
            BootRecovery.block(context, "storage_error")
            return
        }
        if (!configured) {
            BootRecovery.record(context, "no_schedules")
            return
        }
        val manager = context.getSystemService(LocationManager::class.java)
        val precise = hasPreciseLocation(context)
        val background = hasBackgroundLocation(context)
        val gps = manager.isProviderEnabled(LocationManager.GPS_PROVIDER)
        val notifications = context.getSystemService(NotificationManager::class.java).areNotificationsEnabled()
        MonitoringLog.record(context, "boot_permissions api=${Build.VERSION.SDK_INT} precise=$precise background=$background gps=$gps notifications=$notifications")
        val blocker = when {
            !precise -> "precise_required"
            !background -> "background_required"
            else -> null
        }
        if (blocker != null) {
            BootRecovery.block(context, blocker)
            return
        }

        BootRecovery.record(context, "start_requested")
        try {
            context.startForegroundService(Intent(context, TripService::class.java).setAction(RESTORE_ALARMS))
        } catch (error: RuntimeException) {
            BootRecovery.block(context, BootRecovery.failure(error, gpsEnabled = gps))
        }
    }
}
