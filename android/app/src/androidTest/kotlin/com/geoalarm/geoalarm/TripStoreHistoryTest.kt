package com.geoalarm.geoalarm

import android.content.Context
import androidx.test.platform.app.InstrumentationRegistry
import java.util.UUID
import org.junit.After
import org.junit.Assert.*
import org.junit.Test

class TripStoreHistoryTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val name = "history-test-${UUID.randomUUID()}.db"
    private val destination = Destination("Estación", 8.9, -79.7, 350.0)

    @After
    fun removeDatabase() {
        context.deleteDatabase(name)
    }

    @Test
    fun scheduledSnapshotSurvivesAcknowledgementEditsDeletionAndReopen() {
        val snapshot = TripStore(context, name).use { store ->
            val id = store.save("alarms", null, destination, changes = mapOf("enabled" to true))
            val historyId = checkNotNull(store.startScheduled(store.scheduledAlarms().single()))
            val row = store.list("history").single()
            assertEquals(historyId, row["id"])
            assertEquals(row["startedAt"], row["triggeredAt"])
            assertTrue(row["triggeredAt"] is Long)
            assertTrue(store.transition(historyId, "triggered", "completed"))
            store.save("alarms", id, Destination("Nuevo nombre", 9.0, -79.0, 800.0))
            store.delete("alarms", id)
            row
        }
        TripStore(context, name).use { store ->
            assertTrue(store.list("alarms").isEmpty())
            val row = store.list("history").single()
            assertEquals("completed", row["phase"])
            for (field in listOf("name", "latitude", "longitude", "radius", "triggeredAt")) {
                assertEquals(snapshot[field], row[field])
            }
        }
    }

    @Test
    fun migrationKeepsLegacyTimestampsUnknownAndRecordsNewTransitions() {
        context.openOrCreateDatabase(name, Context.MODE_PRIVATE, null).use { db ->
            db.execSQL("""
                CREATE TABLE history (id INTEGER PRIMARY KEY, name TEXT NOT NULL,
                    latitude REAL NOT NULL, longitude REAL NOT NULL, radius REAL NOT NULL,
                    phase TEXT NOT NULL, startedAt INTEGER NOT NULL, endedAt INTEGER,
                    simulated INTEGER NOT NULL DEFAULT 0)
            """.trimIndent())
            db.execSQL("INSERT INTO history VALUES (1, 'Anterior', 8.9, -79.7, 350, 'completed', 10, 20, 0)")
            db.version = 3
        }
        TripStore(context, name).use { store ->
            val legacy = store.list("history").single()
            assertTrue(legacy.containsKey("triggeredAt"))
            assertNull(legacy["triggeredAt"])
            assertEquals(10L, legacy["startedAt"])
            assertEquals(350.0, legacy["radius"])
            val tripId = store.start(destination)
            assertTrue(store.transition(tripId, "active", "triggered"))
            assertTrue(store.list("history").first()["triggeredAt"] is Long)
        }
    }
}
