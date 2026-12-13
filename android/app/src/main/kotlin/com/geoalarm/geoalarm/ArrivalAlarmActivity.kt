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
import android.content.res.Configuration
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.LayerDrawable
import android.graphics.drawable.RippleDrawable
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.text.Layout
import android.text.TextPaint
import android.util.TypedValue
import android.view.Gravity
import android.view.HapticFeedbackConstants
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.FrameLayout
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
    private val palette by lazy {
        val setting = runCatching { TripStore(this).use { it.settings()["theme"] } }.getOrNull()
        val dark = when (setting) {
            "light" -> false
            "dark" -> true
            else -> resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK ==
                Configuration.UI_MODE_NIGHT_YES
        }
        if (dark) AlarmPalette(
            0xFF101820.toInt(), 0xFF172431.toInt(), 0xFF24384D.toInt(),
            0xFF425469.toInt(), 0xFFF0F4F8.toInt(), 0xFFB4C0CF.toInt(), 0xFF326DAE.toInt(), true,
        ) else AlarmPalette(
            0xFFEEF2F7.toInt(), 0xFFDFE8F3.toInt(), 0xFFD4E3F4.toInt(),
            0xFFBDCEE2.toInt(), 0xFF172334.toInt(), 0xFF52647A.toInt(), 0xFF2563A6.toInt(), false,
        )
    }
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

        @Suppress("DEPRECATION")
        window.decorView.systemUiVisibility = if (!palette.lightSystemIcons) {
            View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR or View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR
        } else 0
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
                palette.background, palette.backgroundEnd,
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

        add(LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
            addView(ImageView(context).apply {
                setImageResource(R.mipmap.ic_launcher)
                importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
            }, LinearLayout.LayoutParams(dp(40), dp(40)))
            addView(label(23f, bold = true).apply { setText(R.string.arrival_brand) },
                LinearLayout.LayoutParams(-2, -2).apply { marginStart = dp(8) })
        })
        add(ArrivalTimeClock(this).apply {
            maxLines = 1
            setTextColor(palette.foreground)
            format12Hour = "h:mm a"
            format24Hour = "HH:mm"
            gravity = Gravity.CENTER
        }, 20, LinearLayout.LayoutParams.MATCH_PARENT)
        add(TextClock(this).apply {
            val datePattern = android.text.format.DateFormat.getBestDateTimePattern(
                resources.configuration.locales[0], "EEEEdMMMM",
            )
            format12Hour = datePattern
            format24Hour = datePattern
            textSize = 16f
            setTextColor(palette.secondary)
            gravity = Gravity.CENTER
        }, 8)
        indicator = label(16f, bold = true).apply {
            setText(R.string.arrival_active)
            setPadding(dp(14), dp(7), dp(14), dp(7))
            background = pill(palette.surface, border = true)
        }
        add(indicator, 18)
        add(label(15f).apply {
            setText(R.string.arrival_nearby)
            setTextColor(palette.secondary)
        }, 18)
        destination = label(30f, bold = true)
        add(destination, 6)
        distance = label(18f)
        add(distance, 6)
        val slider = FrameLayout(this).apply {
            background = pill(palette.surface, radius = 36, border = true)
            elevation = dp(3).toFloat()
        }
        slider.addView(SeekBar(this).apply {
            max = 100
            splitTrack = false
            minHeight = dp(72)
            contentDescription = "Desliza para detener"
            val thumbSize = dp(60)
            thumb = LayerDrawable(arrayOf(
                pill(palette.action, radius = 30).apply { setSize(thumbSize, thumbSize) },
                requireNotNull(context.getDrawable(R.drawable.arrival_slider_chevron)),
            )).apply {
                setLayerSize(1, dp(28), dp(28))
                setLayerGravity(1, Gravity.CENTER)
            }
            thumbOffset = thumbSize / 2
            progressTintList = ColorStateList.valueOf(Color.TRANSPARENT)
            progressBackgroundTintList = progressTintList
            setPadding(dp(36), 0, dp(36), 0)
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
        }, FrameLayout.LayoutParams(FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT))
        slider.addView(label(16f, bold = true).apply {
            text = "Desliza para detener"
            importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
        }, FrameLayout.LayoutParams(FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.WRAP_CONTENT,
            Gravity.CENTER_VERTICAL).apply {
            marginStart = dp(76)
            marginEnd = dp(12)
        })
        slider.getChildAt(0).bringToFront()
        slider.minimumHeight = dp(72)
        add(slider, 26, LinearLayout.LayoutParams.MATCH_PARENT)
        add(Button(this).apply {
            text = "Detener sin deslizar"
            isAllCaps = false
            setTextColor(palette.secondary)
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
        setTextColor(palette.foreground)
        if (bold) setTypeface(typeface, Typeface.BOLD)
    }

    private fun pill(color: Int, radius: Int = 24, border: Boolean = false) = GradientDrawable().apply {
        setColor(color)
        cornerRadius = dp(radius).toFloat()
        if (border) setStroke(dp(1), palette.border)
    }

    private data class AlarmPalette(
        val background: Int, val backgroundEnd: Int, val surface: Int, val border: Int,
        val foreground: Int, val secondary: Int, val action: Int, val lightSystemIcons: Boolean,
    )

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


private class ArrivalTimeClock(context: Context) : TextClock(context) {
    private val measurePaint = TextPaint()

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        val preferred = TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_SP, 64f, resources.displayMetrics,
        )
        val available = MeasureSpec.getSize(widthMeasureSpec) -
            compoundPaddingLeft - compoundPaddingRight
        val target = if (available > 1 && MeasureSpec.getMode(widthMeasureSpec) != MeasureSpec.UNSPECIFIED) {
            measurePaint.set(paint)
            measurePaint.textSize = preferred
            val desired = Layout.getDesiredWidth(text, measurePaint)
            if (desired > available - 1) preferred * (available - 1) / desired else preferred
        } else {
            preferred
        }

        // Measure WRAP_CONTENT only after the visible time has its final text size.
        if (textSize != target) setTextSize(TypedValue.COMPLEX_UNIT_PX, target)
        super.onMeasure(widthMeasureSpec, heightMeasureSpec)
    }

    override fun onTextChanged(text: CharSequence?, start: Int, lengthBefore: Int, lengthAfter: Int) {
        super.onTextChanged(text, start, lengthBefore, lengthAfter)
        requestLayout()
    }
}
