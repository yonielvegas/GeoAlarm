package com.geoalarm.geoalarm

import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.Uri

/** Process-local. A simulated arrival owns no alarm or history row. */
internal object SimulationArrival {
    private const val NOTICE = 407
    private const val CHANNEL = "geoalarm-arrival-v1"
    private var nextId = -2L
    private data class Session(val id: Long, val presentation: ArrivalPresentation) {
        val token get() = "simulation:$id"
    }
    private var current: Session? = null

    fun start(context: Context, name: String, distance: Double?, sound: Boolean,
        vibration: Boolean, tone: String?): Map<String, Any> {
        check(TripSession.snapshot["phase"] != "triggered") { "Hay una llegada real activa." }
        stopCurrent(context)
        val session = Session(nextId--, ArrivalPresentation(name, distance, simulated = true))
        val audio = AlertPlayback.start(context, session.token, sound, vibration, tone)
        current = session
        val manager = context.getSystemService(NotificationManager::class.java)
        ArrivalAlarmActivity.ensureChannel(manager)
        val stop = PendingIntent.getBroadcast(context, 0,
            Intent(context, StopSimulationArrivalReceiver::class.java)
                .setData(Uri.parse("geoalarm://simulation/stop/${session.id}"))
                .putExtra("id", session.id), PendingIntent.FLAG_IMMUTABLE)
        val builder = Notification.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.geoalarm_status)
            .setContentTitle("Simulación GeoAlarm")
            .setContentText(name)
            .setCategory(Notification.CATEGORY_ALARM)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setOnlyAlertOnce(true)
            .setOngoing(true)
            .addAction(Notification.Action.Builder(null, context.getString(R.string.arrival_stop), stop).build())
        ArrivalAlarmActivity.attachPresentation(context, builder, session.id)
        runCatching { manager.notify(NOTICE, builder.build()) }
        return audio + ("id" to session.id)
    }

    fun presentation(id: Long): ArrivalPresentation? = current?.takeIf { it.id == id }?.presentation

    fun status(id: Long): Map<String, Any>? {
        val session = current?.takeIf { it.id == id } ?: return null
        return AlertPlayback.status(session.token) ?: emptyMap()
    }

    fun stopCurrent(context: Context) {
        current?.let { stop(context, it.id) }
    }

    fun stop(context: Context, id: Long) {
        val session = current?.takeIf { it.id == id } ?: return
        current = null
        AlertPlayback.stop(session.token)
        context.getSystemService(NotificationManager::class.java).cancel(NOTICE)
    }
}

class StopSimulationArrivalReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        SimulationArrival.stop(context, intent.getLongExtra("id", -1))
    }
}
