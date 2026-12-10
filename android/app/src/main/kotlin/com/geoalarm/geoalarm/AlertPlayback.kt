package com.geoalarm.geoalarm

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.net.Uri
import android.os.Build
import android.os.CancellationSignal
import android.os.Handler
import android.os.Looper
import android.os.OperationCanceledException
import android.os.PowerManager
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.util.Log
import java.util.concurrent.Executors
import java.util.concurrent.Future
import java.util.concurrent.SynchronousQueue
import java.util.concurrent.ThreadPoolExecutor
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean

internal object AlertPlayback {
    private const val PREPARE_TIMEOUT_MS = 3_000L
    private const val FOCUS_TIMEOUT_MS = 15_000L
    private val main = Handler(Looper.getMainLooper())
    // A provider that ignores cancellation must not block the bundled tone or accumulate open requests.
    private val documents = ThreadPoolExecutor(0, 2, 30, TimeUnit.SECONDS, SynchronousQueue())
    private val local = Executors.newSingleThreadExecutor()
    private val cancellations = Executors.newFixedThreadPool(2)
    private val releases = Executors.newFixedThreadPool(2)
    private val attributes = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_ALARM)
        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
        .build()

    private class Attempt(val uri: String?) {
        val cancellation = CancellationSignal()
        val cancelled = AtomicBoolean()
        var job: Future<*>? = null
        var timeout: Runnable? = null
        var player: MediaPlayer? = null
        var prepared = false
    }

    private class Session(
        val context: Context,
        val token: String,
        val toneUri: String?,
        val sound: Boolean,
        val vibration: Boolean,
        val onChange: () -> Unit,
    ) {
        val audio = context.getSystemService(AudioManager::class.java)
        val volume = audio.getStreamVolume(AudioManager.STREAM_ALARM)
        var state = if (sound) "preparing" else "disabled"
        var fallback = false
        var motor: Vibrator? = null
        var focus: AudioFocusRequest? = null
        var hasFocus = false
        var focusTimeout: Runnable? = null
        var attempt: Attempt? = null

        fun status() = mapOf(
            "audioState" to state, "playing" to (state == "playing"),
            "soundEnabled" to sound, "alarmVolume" to volume, "fallback" to fallback,
            "vibrationEnabled" to vibration, "vibrationRequested" to (motor != null),
        )
    }

    // The Activity, service, focus listener and MediaPlayer callbacks use the main looper.
    private var active: Session? = null

    fun start(
        context: Context,
        token: String,
        sound: Boolean,
        vibration: Boolean,
        toneUri: String? = null,
        onChange: () -> Unit = {},
    ): Map<String, Any> {
        check(token.startsWith("arrival:") || active?.token?.startsWith("arrival:") != true) {
            "Detén la alarma de llegada antes de iniciar una prueba."
        }
        active?.let { stop(it.token) }
        val session = Session(context.applicationContext, token, toneUri, sound, vibration, onChange)
        active = session
        if (vibration) session.motor = vibrate(session.context)
        if (sound) requestFocus(session)
        return session.status()
    }

    fun status(token: String): Map<String, Any>? = active?.takeIf { it.token == token }?.status()

    fun stop(token: String) {
        val session = active?.takeIf { it.token == token } ?: return
        active = null
        releaseAudio(session)
        runCatching { session.motor?.cancel() }
    }

    private fun update(session: Session, state: String) {
        session.state = state
        session.onChange()
    }

    private fun vibrate(context: Context): Vibrator? = runCatching {
        @Suppress("DEPRECATION")
        val device = if (Build.VERSION.SDK_INT >= 31) {
            context.getSystemService(VibratorManager::class.java).defaultVibrator
        } else context.getSystemService(Vibrator::class.java)
        if (!device.hasVibrator()) return@runCatching null
        val pattern = VibrationEffect.createWaveform(longArrayOf(0, 650, 400), 0)
        if (Build.VERSION.SDK_INT >= 33) {
            device.vibrate(pattern, VibrationAttributes.createForUsage(VibrationAttributes.USAGE_ALARM))
        } else {
            @Suppress("DEPRECATION")
            device.vibrate(pattern, attributes)
        }
        device
    }.onFailure { Log.e("GeoAlarm", "No se pudo vibrar", it) }.getOrNull()

    private fun requestFocus(session: Session) {
        val request = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
            .setAudioAttributes(attributes)
            .setAcceptsDelayedFocusGain(true)
            .setWillPauseWhenDucked(true)
            .setOnAudioFocusChangeListener({ change ->
                if (active === session && session.focus != null) onFocusChange(session, change)
            }, main)
            .build()
        session.focus = request
        val granted = runCatching { session.audio.requestAudioFocus(request) }
            .getOrDefault(AudioManager.AUDIOFOCUS_REQUEST_FAILED)
        when (granted) {
            AudioManager.AUDIOFOCUS_REQUEST_GRANTED -> onFocusChange(session, AudioManager.AUDIOFOCUS_GAIN)
            AudioManager.AUDIOFOCUS_REQUEST_DELAYED -> waitForFocus(session)
            else -> finishAudio(session, "focusDenied")
        }
    }

    private fun onFocusChange(session: Session, change: Int) {
        when (change) {
            AudioManager.AUDIOFOCUS_GAIN -> {
                clearFocusTimeout(session)
                session.hasFocus = true
                val attempt = session.attempt
                if (attempt == null) {
                    prepare(session, session.toneUri)
                } else if (attempt.prepared) {
                    play(session, attempt)
                } else {
                    update(session, "preparing")
                }
            }
            AudioManager.AUDIOFOCUS_LOSS -> finishAudio(session, "focusDenied")
            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT,
            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK -> {
                session.hasFocus = false
                if (session.state == "playing") {
                    runCatching { session.attempt?.player?.pause() }
                        .onFailure { finishAudio(session, "failed"); return }
                }
                waitForFocus(session)
            }
        }
    }

    private fun waitForFocus(session: Session) {
        clearFocusTimeout(session)
        val timeout = Runnable { finishAudio(session, "focusDenied") }
        session.focusTimeout = timeout
        main.postDelayed(timeout, FOCUS_TIMEOUT_MS)
        update(session, "focusDelayed")
    }

    private fun clearFocusTimeout(session: Session) {
        session.focusTimeout?.let(main::removeCallbacks)
        session.focusTimeout = null
    }

    private fun prepare(session: Session, uri: String?) {
        val attempt = Attempt(uri)
        session.attempt = attempt
        val timeout = Runnable { failedAttempt(session, attempt) }
        attempt.timeout = timeout
        main.postDelayed(timeout, PREPARE_TIMEOUT_MS)
        update(session, if (session.hasFocus) "preparing" else "focusDelayed")
        try {
            val worker = if (uri == null) local else documents
            attempt.job = worker.submit { openSource(session, attempt) }
        } catch (error: RuntimeException) {
            failedAttempt(session, attempt, error)
        }
    }

    private fun openSource(session: Session, attempt: Attempt) {
        var media: MediaPlayer? = null
        try {
            if (attempt.cancelled.get()) return
            val opened = MediaPlayer()
            media = opened
            val context = session.context
            val uri = attempt.uri
            val fd = if (uri == null) {
                context.resources.openRawResourceFd(R.raw.geoalarm_pulse)
            } else {
                val parsed = Uri.parse(uri)
                require(parsed.scheme == "content")
                context.contentResolver.openAssetFileDescriptor(parsed, "r", attempt.cancellation)
            }
            checkNotNull(fd).use {
                if (attempt.cancelled.get()) throw OperationCanceledException()
                opened.setDataSource(it)
            }
            if (attempt.cancelled.get()) throw OperationCanceledException()
            main.post { prepareOpened(session, attempt, opened) }
        } catch (error: Exception) {
            runCatching { media?.release() }
            main.post { failedAttempt(session, attempt, error) }
        }
    }

    private fun prepareOpened(session: Session, attempt: Attempt, media: MediaPlayer) {
        if (!current(session, attempt)) {
            releases.execute { runCatching { media.release() } }
            return
        }
        attempt.player = media
        runCatching {
            media.setAudioAttributes(attributes)
            media.setWakeMode(session.context, PowerManager.PARTIAL_WAKE_LOCK)
            media.isLooping = true
            media.setOnErrorListener { _, what, extra ->
                failedAttempt(session, attempt, IllegalStateException("MediaPlayer: $what/$extra"))
                true
            }
            media.setOnPreparedListener {
                if (current(session, attempt)) {
                    attempt.timeout?.let(main::removeCallbacks)
                    attempt.timeout = null
                    attempt.prepared = true
                    if (session.hasFocus) play(session, attempt)
                }
            }
            media.prepareAsync()
        }.onFailure { failedAttempt(session, attempt, it) }
    }

    private fun play(session: Session, attempt: Attempt) {
        runCatching { checkNotNull(attempt.player).start() }
            .onSuccess { update(session, "playing") }
            .onFailure { failedAttempt(session, attempt, it) }
    }

    private fun current(session: Session, attempt: Attempt) =
        active === session && session.attempt === attempt

    private fun failedAttempt(session: Session, attempt: Attempt, error: Throwable? = null) {
        if (!current(session, attempt)) return
        Log.w("GeoAlarm", "El tono no se pudo abrir o preparar a tiempo", error)
        cancelAttempt(session)
        if (attempt.uri == null) {
            finishAudio(session, "failed")
        } else {
            session.fallback = true
            prepare(session, null)
        }
    }

    private fun cancelAttempt(session: Session) {
        val attempt = session.attempt ?: return
        session.attempt = null
        attempt.cancelled.set(true)
        attempt.timeout?.let(main::removeCallbacks)
        if (attempt.job?.cancel(true) == true && attempt.uri != null) {
            cancellations.execute { runCatching { attempt.cancellation.cancel() } }
        }
        attempt.player?.let { media ->
            if (attempt.prepared) runCatching { media.release() }
            else releases.execute { runCatching { media.release() } }
        }
    }

    private fun finishAudio(session: Session, state: String) {
        releaseAudio(session)
        update(session, state)
    }

    private fun releaseAudio(session: Session) {
        cancelAttempt(session)
        clearFocusTimeout(session)
        val request = session.focus
        session.focus = null
        session.hasFocus = false
        if (request != null) runCatching { session.audio.abandonAudioFocusRequest(request) }
    }
}
