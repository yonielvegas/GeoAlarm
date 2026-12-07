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
import android.os.Build

internal const val WATCH_ALARMS = "com.geoalarm.geoalarm.WATCH"

internal fun hasBackgroundLocation(context: Context): Boolean =
    context.checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED &&
        (Build.VERSION.SDK_INT < 29 || context.checkSelfPermission(Manifest.permission.ACCESS_BACKGROUND_LOCATION) == PackageManager.PERMISSION_GRANTED)

class AlarmBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_BOOT_COMPLETED) return
        val configured = runCatching { TripStore(context).use { it.hasScheduledAlarms() } }.getOrDefault(false)
        if (!configured) return
        if (hasBackgroundLocation(context) && runCatching {
            context.startForegroundService(Intent(context, TripService::class.java).setAction(WATCH_ALARMS))
        }.isSuccess) return

        val manager = context.getSystemService(NotificationManager::class.java)
        if (!manager.areNotificationsEnabled()) return
        val channel = "geoalarm-resume"
        manager.createNotificationChannel(NotificationChannel(channel, "Reanudar monitoreo", NotificationManager.IMPORTANCE_DEFAULT))
        val open = PendingIntent.getActivity(context, 0, Intent(context, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
        manager.notify(407, Notification.Builder(context, channel)
            .setSmallIcon(android.R.drawable.ic_dialog_map)
            .setContentTitle("Reanuda tus alarmas")
            .setContentText("Abre GeoAlarm para volver a monitorear tus destinos.")
            .setContentIntent(open)
            .setAutoCancel(true)
            .build())
    }
}
