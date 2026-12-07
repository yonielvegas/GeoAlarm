package com.geoalarm.geoalarm

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.MediaPlayer
import android.os.Build
import android.os.PowerManager
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager

internal object AlertPlayback {
    private var owner: String? = null
    private var player: MediaPlayer? = null
    private var motor: Vibrator? = null

    fun start(context: Context, token: String, sound: Boolean, vibration: Boolean): Map<String, Any> {
        check(token != "preview" || owner == null || owner == "preview") {
            "Detén la alarma de llegada antes de iniciar una prueba."
        }
        owner?.let(::stop)
        owner = token
        val attributes = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ALARM)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        val alarmVolume = context.getSystemService(AudioManager::class.java)
            .getStreamVolume(AudioManager.STREAM_ALARM)

        val playing = sound && runCatching {
            val media = MediaPlayer()
            player = media
            checkNotNull(context.resources.openRawResourceFd(R.raw.geoalarm_pulse)).use {
                media.setDataSource(it.fileDescriptor, it.startOffset, it.length)
            }
            media.setAudioAttributes(attributes)
            media.setWakeMode(context.applicationContext, PowerManager.PARTIAL_WAKE_LOCK)
            media.isLooping = true
            media.prepare()
            media.start()
            media.isPlaying
        }.onFailure {
            player?.release()
            player = null
            android.util.Log.e("GeoAlarm", "No se pudo reproducir el tono", it)
        }.getOrDefault(false)

        val haptic = vibration && runCatching {
            @Suppress("DEPRECATION")
            val vibrator = if (Build.VERSION.SDK_INT >= 31) {
                context.getSystemService(VibratorManager::class.java).defaultVibrator
            } else context.getSystemService(Vibrator::class.java)
            if (!vibrator.hasVibrator()) return@runCatching false
            motor = vibrator
            val pattern = VibrationEffect.createWaveform(longArrayOf(0, 650, 400), 0)
            if (Build.VERSION.SDK_INT >= 33) {
                vibrator.vibrate(pattern, VibrationAttributes.createForUsage(VibrationAttributes.USAGE_ALARM))
            } else {
                @Suppress("DEPRECATION")
                vibrator.vibrate(pattern, attributes)
            }
            true
        }.onFailure { android.util.Log.e("GeoAlarm", "No se pudo vibrar", it) }.getOrDefault(false)

        return mapOf("playing" to playing, "vibrationRequested" to haptic, "alarmVolume" to alarmVolume,
            "soundEnabled" to sound, "vibrationEnabled" to vibration)
    }

    fun stop(token: String) {
        if (owner != token) return
        owner = null
        runCatching { player?.release() }
        player = null
        runCatching { motor?.cancel() }
        motor = null
    }
}
