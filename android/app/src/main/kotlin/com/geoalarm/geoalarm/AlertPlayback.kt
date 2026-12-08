package com.geoalarm.geoalarm

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.net.Uri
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

    private var focusRequest: AudioFocusRequest? = null
    private var audioManager: AudioManager? = null

    fun start(
        context: Context,
        token: String,
        sound: Boolean,
        vibration: Boolean,
        toneUri: String? = null,
    ): Map<String, Any> {
        check(token.startsWith("arrival:") || owner?.startsWith("arrival:") != true) {
            "Detén la alarma de llegada antes de iniciar una prueba."
        }
        owner?.let(::stop)
        owner = token
        val attributes = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ALARM)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        val audio = context.getSystemService(AudioManager::class.java)
        val alarmVolume = audio.getStreamVolume(AudioManager.STREAM_ALARM)
        var fallback = false
        if (sound && requestFocus(audio, attributes)) {
            val app = context.applicationContext
            if (toneUri != null) play(app, attributes, toneUri)
            if (player == null) {
                fallback = toneUri != null
                play(app, attributes, null)
            }
            if (player == null) releaseAudio()
        }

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

        return mapOf("playing" to (player != null), "vibrationRequested" to haptic, "alarmVolume" to alarmVolume,
            "soundEnabled" to sound, "vibrationEnabled" to vibration, "fallback" to fallback)
    }

    private fun requestFocus(audio: AudioManager, attributes: AudioAttributes): Boolean {
        lateinit var request: AudioFocusRequest
        request = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
            .setAudioAttributes(attributes)
            .setWillPauseWhenDucked(true)
            .setOnAudioFocusChangeListener { change ->
                if (focusRequest === request) {
                    runCatching {
                        when (change) {
                            AudioManager.AUDIOFOCUS_LOSS -> releaseAudio()
                            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT,
                            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK -> player?.pause()
                            AudioManager.AUDIOFOCUS_GAIN -> player?.start()
                            else -> Unit
                        }
                    }.onFailure { releaseAudio() }
                }
            }
            .build()
        if (audio.requestAudioFocus(request) != AudioManager.AUDIOFOCUS_REQUEST_GRANTED) return false
        audioManager = audio
        focusRequest = request
        return true
    }

    private fun play(context: Context, attributes: AudioAttributes, toneUri: String?) {
        val media = MediaPlayer()
        try {
            if (toneUri == null) {
                checkNotNull(context.resources.openRawResourceFd(R.raw.geoalarm_pulse)).use {
                    media.setDataSource(it.fileDescriptor, it.startOffset, it.length)
                }
            } else {
                val uri = Uri.parse(toneUri)
                require(uri.scheme == "content")
                // Open directly so an inaccessible URI cannot be silently substituted by MediaPlayer.
                checkNotNull(context.contentResolver.openAssetFileDescriptor(uri, "r")).use {
                    media.setDataSource(it)
                }
            }
            media.setAudioAttributes(attributes)
            media.setWakeMode(context, PowerManager.PARTIAL_WAKE_LOCK)
            media.isLooping = true
            media.setOnErrorListener { failed, _, _ ->
                if (player === failed) {
                    player = null
                    failed.release()
                    if (toneUri != null) play(context, attributes, null)
                    if (player == null) releaseAudio()
                }
                true
            }
            media.prepare()
            media.start()
            player = media
        } catch (error: Exception) {
            media.release()
            android.util.Log.w("GeoAlarm", "No se pudo reproducir el tono solicitado", error)
        }
    }

    private fun releaseAudio() {
        runCatching { player?.release() }
        player = null
        val request = focusRequest
        focusRequest = null
        if (request != null) audioManager?.abandonAudioFocusRequest(request)
        audioManager = null
    }

    fun stop(token: String) {
        if (owner != token) return
        owner = null
        releaseAudio()
        runCatching { motor?.cancel() }
        motor = null
    }
}
