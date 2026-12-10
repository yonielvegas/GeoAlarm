package com.geoalarm.geoalarm

import android.content.Context
import androidx.test.platform.app.InstrumentationRegistry
import java.time.LocalDate
import java.util.UUID
import org.junit.After
import org.junit.Assert.*
import org.junit.Test

class TripStoreScheduleTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val databaseName = "schedule-test-${UUID.randomUUID()}.db"
    private var date = LocalDate.of(2026, 12, 7)
    private val destination = Destination("La Espiga", 8.88, -79.78, 300.0)

    private fun open() = TripStore(context, databaseName) { date }

    @Test
    fun bootKeepsFutureSchedulesAndRestoresOnlyEligibleAlarms() {
        val eligibleId = open().use { store ->
            val eligible = store.save("alarms", null, destination, changes = mapOf("enabled" to true))
            val paused = store.save("alarms", null, destination, changes = mapOf("enabled" to true))
            store.setAlarmState(paused, "today")
            store.save("alarms", null, destination, changes = mapOf("enabled" to true, "days" to 2))
            val disabled = store.save("alarms", null, destination)
            store.setAlarmState(disabled, "always")
            store.start(destination)
            eligible
        }

        open().use { store ->
            assertTrue(store.hasScheduledAlarms())
            store.recoverInterrupted()
            assertEquals("cancelled", store.list("history").single()["phase"])
            assertEquals(listOf(eligibleId), store.scheduledAlarms().map { it.id })
            date = date.plusDays(1)
            assertEquals(3, store.scheduledAlarms().size)
        }
    }

    @Test
    fun threeArrivalsRemainEligibleAfterEachAcknowledgmentAndAreDeduplicated() {
        open().use { store ->
            repeat(3) { index ->
                store.save("alarms", null, destination.copy(name = "Destino $index"),
                    changes = mapOf("enabled" to true))
            }
            val alarms = store.scheduledAlarms()
            for ((index, alarm) in alarms.withIndex()) {
                val arrival = checkNotNull(store.startScheduled(alarm))
                alarms.getOrNull(index + 1)?.let { assertNull(store.startScheduled(it)) }
                assertTrue(store.transition(arrival, "triggered", "completed"))
                assertNull(store.startScheduled(alarm))
            }
            assertEquals(3, store.list("history").count { it["phase"] == "completed" })
        }
    }

    @Test
    fun pendingRealArrivalSurvivesBootWithNoEnabledSchedules() {
        val id = open().use { store ->
            val alarmId = store.save("alarms", null, destination, changes = mapOf("enabled" to true))
            val arrival = checkNotNull(store.startScheduled(store.scheduledAlarms().single()))
            store.setAlarmState(alarmId, "always")
            arrival
        }

        open().use { store ->
            store.recoverInterrupted()
            assertFalse(store.hasScheduledAlarms())
            assertTrue(store.hasPendingArrival())
            assertTrue(store.transition(id, "triggered", "completed"))
            assertFalse(store.hasPendingArrival())
        }
    }

    @After
    fun removeTestDatabase() {
        context.deleteDatabase(databaseName)
    }

    @Test
    fun fiveConfirmedAlarmsSurviveReopenAndMonitorRejectsAnOutdatedEdit() {
        val expected = open().use { writer ->
            val rows = (0..4).map { index ->
                writer.saveAlarm(null, destination.copy(name = "Parada $index", radius = 300.0 + index * 100), mapOf(
                    "destinationLabel" to "Ubicación $index",
                    "days" to (1 shl index), "sound" to (index % 2 == 0), "vibration" to (index % 2 != 0),
                ))
            }
            val id = rows.first().getValue("id") as Long
            assertTrue(rows.all { it["enabled"] == true })
            val otherIds = rows.drop(1).map { it.getValue("id") as Long }
            otherIds.forEach { writer.setAlarmState(it, "always") }
            open().use { monitor ->
                val queued = monitor.scheduledAlarms().single()
                val edited = writer.saveAlarm(id, destination.copy(name = "Parada editada", radius = 900.0),
                    mapOf("days" to 65, "sound" to false))
                assertEquals(id, edited["id"])
                assertEquals(true, edited["enabled"])
                assertEquals(65, edited["days"])
                assertNull(monitor.startScheduled(queued))
                val current = monitor.scheduledAlarms().single()
                assertEquals(id, current.id)
                assertEquals("Parada editada", current.destination.name)
                assertEquals(900.0, current.destination.radius, 0.0)
                assertFalse(current.sound)
                assertNotNull(monitor.startScheduled(current))
                assertEquals(edited["name"], writer.list("history").single()["name"])
                writer.list("alarms")
            }
        }
        open().use { store ->
            val persisted = store.list("alarms")
            assertEquals(5, persisted.size)
            assertEquals(expected.toSet(), persisted.toSet())
        }
    }

    @Test
    fun missingIdAndInvalidConfigurationDoNotCreateOrAlterAlarms() {
        open().use { store ->
            val saved = store.saveAlarm(null, destination, mapOf("destinationLabel" to "Parada"))
            val id = saved.getValue("id") as Long
            val missing = runCatching { store.saveAlarm(id + 1, destination, emptyMap<String, Any>()) }
            assertTrue(missing.isFailure)
            val invalid = runCatching {
                store.saveAlarm(id, destination.copy(name = "Cambio"), mapOf("days" to 128))
            }
            assertTrue(invalid.isFailure)
            assertEquals(listOf(saved), store.list("alarms"))
        }
    }

    @Test
    fun newAlarmsRequireIndependentTrimmedNameAndDestination() {
        open().use { store ->
            val invalidInputs = listOf(
                destination.copy(name = "") to mapOf("destinationLabel" to "Parada"),
                destination.copy(name = "  ") to mapOf("destinationLabel" to "  "),
                destination to emptyMap(),
                destination to mapOf("destinationLabel" to null),
                destination to mapOf("destinationLabel" to 123),
                destination to mapOf("destinationLabel" to "  \t "),
            )
            for ((point, fields) in invalidInputs) {
                val error = runCatching { store.saveAlarm(null, point, fields) }.exceptionOrNull()
                assertTrue(error is IllegalArgumentException)
            }
            assertTrue(store.list("alarms").isEmpty())

            val saved = store.saveAlarm(null, destination.copy(name = "  Aviso  "),
                mapOf("destinationLabel" to "  Parada  "))
            assertEquals("Aviso", saved["name"])
            assertEquals("Parada", saved["destinationLabel"])
            assertEquals(true, saved["enabled"])
        }
    }

    @Test
    fun legacyAlarmWithoutDestinationCanBeEditedAndFavorited() {
        open().use { store ->
            val id = store.save("alarms", null, destination, changes = mapOf("enabled" to false))
            val edited = store.saveAlarm(id, destination.copy(name = "Editada"), emptyMap<String, Any>())
            assertEquals(id, edited["id"])
            assertEquals(false, edited["enabled"])
            assertNull(edited["destinationLabel"])
            val favorite = store.setFavorite(id, true)
            assertEquals(true, favorite["favorite"])
            assertEquals("Editada", favorite["name"])
            assertNull(favorite["destinationLabel"])
        }
    }

    @Test
    fun partialUpdatesAndPauseModesPersistAcrossReopen() {
        val id = open().use { store ->
            val alarmId = store.save("alarms", null, destination, changes = mapOf(
                "enabled" to false, "days" to 3, "favorite" to true, "sound" to false, "vibration" to false,
                "destinationLabel" to "Panama Oeste",
            ))
            assertEquals(false, store.list("alarms").single()["enabled"])
            assertFalse(store.hasScheduledAlarms())
            store.setAlarmState(alarmId, "enable")
            assertTrue(store.hasScheduledAlarms())
            assertEquals(alarmId, store.scheduledAlarms().single().id)
            store.setAlarmState(alarmId, "today")
            store.save("alarms", alarmId, destination.copy(radius = 500.0))
            assertTrue(store.hasScheduledAlarms())
            assertTrue(store.scheduledAlarms().isEmpty())
            assertEquals(true, store.settings()["arrivalNotification"])
            store.setSettings(mapOf("arrivalNotification" to false))
            alarmId
        }

        open().use { store ->
            val row = store.list("alarms").single()
            assertEquals(date.toString(), row["pausedDate"])
            assertEquals(false, row["activeToday"])
            assertEquals(true, row["enabled"])
            assertEquals(3, row["days"])
            assertEquals(true, row["favorite"])
            assertEquals(false, row["sound"])
            assertEquals(false, row["vibration"])
            assertEquals("Panama Oeste", row["destinationLabel"])
            assertEquals(500.0, row["radius"])
            assertTrue((row["updatedAt"] as Long) >= (row["createdAt"] as Long))
            assertEquals(false, store.settings()["arrivalNotification"])

            date = date.plusDays(1)
            assertEquals(true, store.list("alarms").single()["activeToday"])
            assertEquals(id, store.scheduledAlarms().single().id)
            date = date.plusDays(1)
            assertTrue(store.scheduledAlarms().isEmpty())
            store.setAlarmState(id, "always")
            date = date.plusDays(5)
            assertFalse(store.hasScheduledAlarms())
            assertTrue(store.scheduledAlarms().isEmpty())
        }
    }

    @Test
    fun claimSurvivesReopenAndCanBeRearmedTheSameDay() {
        open().use { store ->
            val id = store.save("alarms", null, destination, changes = mapOf("enabled" to true))
            val alarm = store.scheduledAlarms().single()
            store.setAlarmState(id, "today")
            assertNull(store.startScheduled(alarm))
            store.setAlarmState(id, "enable")

            val realTrip = store.start(destination)
            assertNull(store.startScheduled(alarm))
            assertTrue(store.transition(realTrip, "active", "cancelled"))
            val trigger = checkNotNull(store.startScheduled(alarm))
            assertEquals("triggered", store.list("history").first()["phase"])
            assertTrue(store.transition(trigger, "triggered", "completed"))
        }

        open().use { store ->
            assertNull(store.startScheduled(store.scheduledAlarms().single()))
            assertEquals(2, store.list("history").size)
            val alarm = store.scheduledAlarms().single()
            assertTrue(alarm.id in store.claimedAlarms())
            store.rearmAlarm(alarm.id)
            assertNotNull(store.startScheduled(alarm))
        }
    }

    @Test
    fun migrationPreservesExistingAlarmsFavoritesAndPreferences() {
        context.openOrCreateDatabase(databaseName, Context.MODE_PRIVATE, null).use { db ->
            val fields = "id INTEGER PRIMARY KEY, name TEXT NOT NULL, latitude REAL NOT NULL, longitude REAL NOT NULL, radius REAL NOT NULL"
            db.execSQL("CREATE TABLE alarms ($fields)")
            db.execSQL("CREATE TABLE favorites ($fields)")
            db.execSQL("CREATE TABLE history ($fields, phase TEXT NOT NULL, startedAt INTEGER NOT NULL, endedAt INTEGER, simulated INTEGER NOT NULL DEFAULT 0)")
            db.execSQL("CREATE TABLE preferences (id INTEGER PRIMARY KEY, sound INTEGER NOT NULL, vibration INTEGER NOT NULL, theme TEXT NOT NULL)")
            db.execSQL("INSERT INTO alarms VALUES (7, 'Destino anterior', 8.9, -79.7, 300)")
            db.execSQL("INSERT INTO favorites VALUES (3, 'Favorito anterior', 9, -79.8, 500)")
            db.execSQL("INSERT INTO preferences VALUES (1, 0, 1, 'dark')")
            db.version = 1
        }

        open().use { store ->
            val alarms = store.list("alarms")
            val alarm = alarms.single { it["id"] == 7L }
            assertEquals(7L, alarm["id"])
            assertEquals("Destino anterior", alarm["name"])
            assertEquals(false, alarm["enabled"])
            assertEquals(127, alarm["days"])
            val migratedFavorite = alarms.single { it["name"] == "Favorito anterior" }
            assertEquals(true, migratedFavorite["favorite"])
            assertEquals(false, migratedFavorite["enabled"])
            assertEquals("Favorito anterior", store.list("favorites").single()["name"])
            assertEquals(3L, store.list("favorites").single()["id"])
            assertEquals(false, store.settings()["sound"])
            assertEquals("dark", store.settings()["theme"])
            assertEquals(true, store.settings()["arrivalNotification"])
            assertTrue(store.save("alarms", null, destination) > 7)
        }
    }

    @Test
    fun v2TonesMigrateAndPersistIndependentlyAcrossReopen() {
        context.openOrCreateDatabase(databaseName, Context.MODE_PRIVATE, null).use { db ->
            db.execSQL("""
                CREATE TABLE alarms (
                    id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, latitude REAL NOT NULL,
                    longitude REAL NOT NULL, radius REAL NOT NULL, enabled INTEGER NOT NULL DEFAULT 0,
                    days INTEGER NOT NULL DEFAULT 127, favorite INTEGER NOT NULL DEFAULT 0,
                    sound INTEGER NOT NULL DEFAULT 1, vibration INTEGER NOT NULL DEFAULT 1,
                    pausedDate TEXT, createdAt INTEGER NOT NULL, updatedAt INTEGER NOT NULL, destinationLabel TEXT
                )
            """.trimIndent())
            db.execSQL("""
                INSERT INTO alarms (id, name, latitude, longitude, radius, enabled, vibration, createdAt, updatedAt)
                VALUES (7, 'Destino anterior', 8.9, -79.7, 300, 1, 0, 100, 100)
            """.trimIndent())
            db.execSQL("""
                CREATE TABLE history (id INTEGER PRIMARY KEY, name TEXT NOT NULL,
                    latitude REAL NOT NULL, longitude REAL NOT NULL, radius REAL NOT NULL,
                    phase TEXT NOT NULL, startedAt INTEGER NOT NULL, endedAt INTEGER,
                    simulated INTEGER NOT NULL DEFAULT 0)
            """.trimIndent())
            db.version = 2
        }

        val firstUri = "content://media/internal/audio/media/12"
        val secondUri = "content://documents/audio/42"
        val secondId = open().use { store ->
            val legacy = store.list("alarms").single()
            assertEquals("Destino anterior", legacy["name"])
            assertEquals(false, legacy["vibration"])
            assertNull(legacy["toneUri"])
            assertNull(legacy["toneTitle"])
            store.save("alarms", 7, destination, changes = mapOf("toneUri" to firstUri, "toneTitle" to "Android"))
            store.save("alarms", 7, destination.copy(radius = 450.0))
            store.save("alarms", null, destination, changes = mapOf(
                "enabled" to true, "toneUri" to secondUri, "toneTitle" to "Archivo", "vibration" to true,
            ))
        }
        open().use { store ->
            val alarms = store.scheduledAlarms().associateBy { it.id }
            assertEquals(firstUri, alarms.getValue(7).toneUri)
            assertFalse(alarms.getValue(7).vibration)
            assertEquals(secondUri, alarms.getValue(secondId).toneUri)
            assertTrue(alarms.getValue(secondId).vibration)
            val rows = store.list("alarms").associateBy { it["id"] }
            assertEquals("Android", rows.getValue(7L)["toneTitle"])
            assertEquals("Archivo", rows.getValue(secondId)["toneTitle"])
            store.save("alarms", secondId, destination, changes = mapOf("toneUri" to null, "toneTitle" to null))
        }
        open().use { store ->
            assertNull(store.scheduledAlarms().single { it.id == secondId }.toneUri)
            assertEquals(firstUri, store.scheduledAlarms().single { it.id == 7L }.toneUri)
        }
    }

    @Test
    fun exitRequiresStableDistanceAndTracksEachAlarmSeparately() {
        val tracker = GeofenceExitTracker()
        assertFalse(tracker.confirmed(1, 140.0, 100.0, 20f, 0))
        assertFalse(tracker.confirmed(1, 160.0, 100.0, 20f, 1000))
        assertFalse(tracker.confirmed(2, 160.0, 100.0, 20f, 3200))
        assertFalse(tracker.confirmed(1, 142.0, 100.0, 20f, 3500))
        assertFalse(tracker.confirmed(1, 160.0, 100.0, 20f, 4200))
        assertTrue(tracker.confirmed(2, 162.0, 100.0, 20f, 6200))
        assertTrue(tracker.confirmed(1, 162.0, 100.0, 20f, 7300))
    }
}
