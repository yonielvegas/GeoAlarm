package com.geoalarm.geoalarm

import android.Manifest
import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.res.ColorStateList
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.RippleDrawable
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.Gravity
import android.view.HapticFeedbackConstants
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.SeekBar
import android.widget.TextClock
import android.widget.TextView
import kotlin.math.roundToInt

internal data class ArrivalPresentation(val destination: String, val distanceMeters: Double?, val simulated: Boolean = false)

class ArrivalAlarmActivity : Activity() {
    private val clock = Handler(Looper.getMainLooper())
    private var occurrenceId: Long = -1
    private lateinit var destination: TextView
    private lateinit var distance: TextView
    private lateinit var indicator: TextView
    private val refresh = object : Runnable {
        override fun run() {
            if (renderArrival()) clock.postDelayed(this, 1000)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        occurrenceId = intent.getLongExtra(EXTRA_ID, -1)
        if (presentation(occurrenceId) == null) {
            finish()
            return
        }

        if (Build.VERSION.SDK_INT >= 27) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        } else {
            @Suppress("DEPRECATION")
            window.addFlags(WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON)
        }

        setContentView(buildScreen())
        renderArrival()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (!::destination.isInitialized) return
        val requested = intent.getLongExtra(EXTRA_ID, -1)
        if (presentation(requested) == null) return
        setIntent(intent)
        occurrenceId = requested
        renderArrival()
    }

    override fun onResume() {
        super.onResume()
        if (::destination.isInitialized) clock.post(refresh)
    }

    override fun onPause() {
        clock.removeCallbacks(refresh)
        super.onPause()
    }

    private fun presentation(id: Long): ArrivalPresentation? =
        if (id < -1) SimulationArrival.presentation(id) else TripSession.service?.arrivalPresentation(id)

    private fun stopAlarm(view: View) {
        if (occurrenceId < -1) SimulationArrival.stop(this, occurrenceId)
        else TripSession.service?.acknowledge(occurrenceId)
        view.performHapticFeedback(
            if (Build.VERSION.SDK_INT >= 30) HapticFeedbackConstants.CONFIRM
            else HapticFeedbackConstants.VIRTUAL_KEY,
        )
        finish()
    }

    private fun renderArrival(): Boolean {
        val arrival = presentation(occurrenceId)
        if (arrival == null) {
            finish()
            return false
        }
        indicator.text = if (arrival.simulated) "Simulación activa" else getString(R.string.arrival_active)
        if (destination.text.toString() != arrival.destination) destination.text = arrival.destination
        val metres = arrival.distanceMeters
        val description = metres?.let { getString(R.string.arrival_distance, it.roundToInt()) }
        if (distance.text.toString() != description.orEmpty()) distance.text = description.orEmpty()
        distance.visibility = if (description == null) View.GONE else View.VISIBLE
        return true
    }

    private fun buildScreen(): View {
        val scroll = ScrollView(this).apply {
            isFillViewport = true
            fitsSystemWindows = true
            background = GradientDrawable(GradientDrawable.Orientation.TL_BR, intArrayOf(
                Color.rgb(9, 19, 39), Color.rgb(25, 55, 92), Color.rgb(8, 20, 42),
            ))
        }
        val layout = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setPadding(dp(24), dp(24), dp(24), dp(24))
        }
        scroll.addView(layout)

        fun add(view: View, top: Int = 0, width: Int = LinearLayout.LayoutParams.WRAP_CONTENT) {
            layout.addView(view, LinearLayout.LayoutParams(width, LinearLayout.LayoutParams.WRAP_CONTENT).apply {
                topMargin = dp(top)
            })
        }

        layout.addView(ImageView(this).apply {
            setImageResource(R.mipmap.ic_launcher)
            importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
        }, LinearLayout.LayoutParams(dp(60), dp(60)))
        add(label(19f, bold = true).apply { setText(R.string.arrival_brand) }, 10)
        add(TextClock(this).apply {
            textSize = 52f
            setTextColor(Color.WHITE)
            format12Hour = "h:mm a"
            format24Hour = "HH:mm"
            gravity = Gravity.CENTER
        }, 12)
        indicator = label(16f, bold = true).apply {
            setText(R.string.arrival_active)
            setPadding(dp(14), dp(7), dp(14), dp(7))
            background = pill(Color.rgb(43, 76, 116))
        }
        add(indicator, 18)
        add(label(15f).apply {
            setText(R.string.arrival_nearby)
            setTextColor(Color.rgb(181, 207, 236))
        }, 18)
        destination = label(30f, bold = true)
        add(destination, 6)
        distance = label(18f)
        add(distance, 6)
        add(label(17f, bold = true).apply { text = "Desliza para detener" }, 26)
        add(SeekBar(this).apply {
            max = 100
            splitTrack = false
            minHeight = dp(56)
            contentDescription = "Desliza para detener"
            progressTintList = ColorStateList.valueOf(Color.rgb(153, 207, 252))
            thumbTintList = progressTintList
            background = pill(Color.rgb(43, 76, 116))
            setPadding(dp(24), 0, dp(24), 0)
            var gestureId: Long? = null
            var released = false
            setOnTouchListener { slider, event ->
                when (event.actionMasked) {
                    MotionEvent.ACTION_DOWN -> {
                        val offset = if (slider.layoutDirection == View.LAYOUT_DIRECTION_RTL) {
                            slider.width - event.x
                        } else event.x
                        gestureId = occurrenceId.takeIf { offset <= slider.width * .25f }
                        released = false
                    }
                    MotionEvent.ACTION_UP -> released = true
                    MotionEvent.ACTION_CANCEL -> released = false
                }
                false
            }
            setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
                override fun onStartTrackingTouch(bar: SeekBar) = Unit
                override fun onProgressChanged(bar: SeekBar, progress: Int, fromUser: Boolean) = Unit
                override fun onStopTrackingTouch(bar: SeekBar) {
                    if (gestureId == occurrenceId && released && bar.progress >= 95) {
                        stopAlarm(bar)
                    } else {
                        bar.setProgress(0, true)
                    }
                    gestureId = null
                }
            })
        }, 6, LinearLayout.LayoutParams.MATCH_PARENT)
        add(Button(this).apply {
            text = "Detener sin deslizar"
            isAllCaps = false
            setTextColor(Color.rgb(181, 207, 236))
            minHeight = dp(48)
            background = RippleDrawable(ColorStateList.valueOf(0x3375b1e8),
                pill(Color.TRANSPARENT), pill(Color.WHITE))
            setOnClickListener { stopAlarm(this) }
        }, 6)
        return scroll
    }

    private fun label(size: Float, bold: Boolean = false) = TextView(this).apply {
        textSize = size
        gravity = Gravity.CENTER
        setTextColor(Color.WHITE)
        if (bold) setTypeface(typeface, Typeface.BOLD)
    }

    private fun pill(color: Int) = GradientDrawable().apply {
        setColor(color)
        cornerRadius = dp(24).toFloat()
    }

    private fun dp(value: Int) = (resources.displayMetrics.density * value).roundToInt()

    companion object {
        private const val EXTRA_ID = "occurrenceId"

        internal fun fullScreenAllowed(context: Context): Boolean = when {
            Build.VERSION.SDK_INT >= 34 ->
                context.getSystemService(NotificationManager::class.java).canUseFullScreenIntent()
            Build.VERSION.SDK_INT >= 29 ->
                context.checkSelfPermission(Manifest.permission.USE_FULL_SCREEN_INTENT) ==
                    PackageManager.PERMISSION_GRANTED
            else -> true
        }

        internal fun ensureChannel(manager: NotificationManager) {
            manager.createNotificationChannel(
                NotificationChannel("geoalarm-arrival-v1", "Llegadas GeoAlarm", NotificationManager.IMPORTANCE_HIGH).apply {
                    setSound(null, null)
                    enableVibration(false)
                },
            )
        }

        internal fun attachPresentation(context: Context, builder: Notification.Builder, id: Long) {
            val screen = pendingIntent(context, id)
            // Keep urgent arrivals separate from foreground monitoring in Android's notification groups.
            builder.setGroup("geoalarm-urgent-arrival")
                .setGroupAlertBehavior(Notification.GROUP_ALERT_ALL)
                .setContentIntent(screen)
            if (fullScreenAllowed(context)) builder.setFullScreenIntent(screen, true)
        }

        internal fun pendingIntent(context: Context, occurrenceId: Long): PendingIntent =
            PendingIntent.getActivity(context, 0, Intent(context, ArrivalAlarmActivity::class.java).apply {
                data = Uri.parse("geoalarm://arrival/$occurrenceId")
                putExtra(EXTRA_ID, occurrenceId)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            }, PendingIntent.FLAG_IMMUTABLE)
    }
}
