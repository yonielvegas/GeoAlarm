package com.geoalarm.geoalarm

import android.content.Intent
import android.view.View
import android.view.ViewGroup
import android.widget.TextClock
import androidx.test.platform.app.InstrumentationRegistry
import java.io.File
import org.junit.Assert.*
import org.junit.Test

class ArrivalClockLayoutTest {
    @Test
    fun clockAndDateFitTheirOwnRows() {
        val runner = InstrumentationRegistry.getInstrumentation()
        val context = runner.targetContext
        val store = TripStore(context)
        val theme = InstrumentationRegistry.getArguments().getString("theme") ?: "dark"
        var id = -1L
        val previous = store.settings()["theme"]
        try {
            store.setSettings(mapOf("theme" to theme))
            runner.runOnMainSync {
                val session = SimulationArrival.start(context, "Puente de las Américas", 84.0, false, false, null)
                id = session.getValue("id") as Long
            }
            val activity = runner.startActivitySync(
                Intent(context, ArrivalAlarmActivity::class.java)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    .putExtra("occurrenceId", id),
            )
            try {
                runner.waitForIdleSync()
                val screenshot = runner.uiAutomation.takeScreenshot()
                if (screenshot != null) {
                    File(context.getExternalFilesDir(null), "geo40-$theme.png").outputStream().use {
                        screenshot.compress(android.graphics.Bitmap.CompressFormat.PNG, 100, it)
                    }
                    screenshot.recycle()
                }
                runner.runOnMainSync {
                    val clocks = collectClocks(activity.findViewById(android.R.id.content))
                    assertEquals(2, clocks.size)
                    val (hour, date) = clocks
                    val positions = listOf(hour, date).map { clock ->
                        IntArray(2).apply { clock.getLocationOnScreen(this) }
                    }
                    val gap = positions[1][1] - positions[0][1] - hour.height
                    val hourLine = hour.layout
                    val dateLine = date.layout
                    val metrics = hour.paint.fontMetricsInt
                    android.util.Log.i("Geo40", "hour=${hour.text} px=${hour.textSize} " +
                        "height=${hour.height} metrics=${metrics.bottom - metrics.top} " +
                        "layout=${hourLine.height} date=${date.height} gap=$gap")
                    assertEquals(1, hourLine.lineCount)
                    assertEquals(0, hourLine.getEllipsisCount(0))
                    assertTrue("Hora con ancho insuficiente", hourLine.getLineWidth(0) <= hour.width + 1)
                    assertTrue("Hora recortada por altura", hourLine.height <= hour.height)
                    assertTrue("Altura menor que métricas", hour.height >= metrics.bottom - metrics.top)
                    assertTrue("Fecha recortada", dateLine.height <= date.height)
                    val minimumGap = (8 * hour.resources.displayMetrics.density).toInt()
                    assertTrue("Separación entre hora y fecha de $gap px", gap >= minimumGap)
                }
            } finally {
                runner.runOnMainSync { activity.finish() }
            }
        } finally {
            runner.runOnMainSync { SimulationArrival.stop(context, id) }
            store.setSettings(mapOf("theme" to previous))
            store.close()
        }
    }

    private fun collectClocks(view: View): List<TextClock> = when (view) {
        is TextClock -> listOf(view)
        is ViewGroup -> (0 until view.childCount).flatMap { collectClocks(view.getChildAt(it)) }
        else -> emptyList()
    }
}
