package com.geoalarm.geoalarm

import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import java.time.LocalDate

internal data class Destination(val name: String, val latitude: Double, val longitude: Double, val radius: Double) {
    init {
        require(name.isNotBlank() && latitude in -90.0..90.0 && longitude in -180.0..180.0 && radius in 100.0..5000.0)
    }

    fun values() = ContentValues().apply {
        put("name", name)
        put("latitude", latitude)
        put("longitude", longitude)
        put("radius", radius)
    }
}

internal class TripStore(
    context: Context,
    databaseName: String = "geoalarm.db",
    private val today: () -> LocalDate = { LocalDate.now() },
) : SQLiteOpenHelper(context, databaseName, null, 4) {
    private val destinationColumns =
        "name TEXT NOT NULL, latitude REAL NOT NULL, longitude REAL NOT NULL, radius REAL NOT NULL"

    override fun onConfigure(db: SQLiteDatabase) {
        db.enableWriteAheadLogging()
    }

    override fun onCreate(db: SQLiteDatabase) {
        val destination = destinationColumns
        createAlarmTables(db)
        addAlarmTones(db)
        db.execSQL("CREATE TABLE favorites (id INTEGER PRIMARY KEY, $destination)")
        db.execSQL("CREATE TABLE history (id INTEGER PRIMARY KEY, $destination, phase TEXT NOT NULL, startedAt INTEGER NOT NULL, endedAt INTEGER, triggeredAt INTEGER, simulated INTEGER NOT NULL DEFAULT 0)")
        db.execSQL("CREATE UNIQUE INDEX one_open_trip ON history ((1)) WHERE phase IN ('active', 'triggered')")
        db.execSQL("CREATE TABLE preferences (id INTEGER PRIMARY KEY CHECK(id = 1), sound INTEGER NOT NULL, vibration INTEGER NOT NULL, theme TEXT NOT NULL, arrivalNotification INTEGER NOT NULL DEFAULT 1)")
        db.execSQL("INSERT INTO preferences (id, sound, vibration, theme) VALUES (1, 1, 1, 'system')")
    }

    private fun createAlarmTables(db: SQLiteDatabase) {
        db.execSQL("""
            CREATE TABLE alarms (
                id INTEGER PRIMARY KEY AUTOINCREMENT, $destinationColumns,
                enabled INTEGER NOT NULL DEFAULT 0,
                days INTEGER NOT NULL DEFAULT ${AlarmSchedule.ALL_DAYS} CHECK(days BETWEEN 0 AND 127),
                favorite INTEGER NOT NULL DEFAULT 0,
                sound INTEGER NOT NULL DEFAULT 1,
                vibration INTEGER NOT NULL DEFAULT 1,
                pausedDate TEXT, createdAt INTEGER NOT NULL, updatedAt INTEGER NOT NULL,
                destinationLabel TEXT
            )
        """.trimIndent())
        db.execSQL("""
            CREATE TABLE alarm_claims (
                alarmId INTEGER NOT NULL, localDate TEXT NOT NULL, PRIMARY KEY (alarmId, localDate)
            )
        """.trimIndent())
    }

    private fun addAlarmTones(db: SQLiteDatabase) {
        db.execSQL("ALTER TABLE alarms ADD COLUMN toneUri TEXT")
        db.execSQL("ALTER TABLE alarms ADD COLUMN toneTitle TEXT")
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
        if (oldVersion < 2) {
            db.execSQL("ALTER TABLE alarms RENAME TO alarms_v1")
            createAlarmTables(db)
            val now = System.currentTimeMillis()
            db.execSQL("""
                INSERT INTO alarms (id, name, latitude, longitude, radius, createdAt, updatedAt)
                SELECT id, name, latitude, longitude, radius, ?, ? FROM alarms_v1
            """.trimIndent(), arrayOf(now, now))
            db.execSQL("DROP TABLE alarms_v1")
            db.execSQL("""
                UPDATE alarms SET favorite = 1
                WHERE EXISTS (SELECT 1 FROM favorites WHERE
                    favorites.latitude = alarms.latitude AND favorites.longitude = alarms.longitude)
            """.trimIndent())
            db.execSQL("""
                INSERT INTO alarms (name, latitude, longitude, radius, favorite, createdAt, updatedAt)
                SELECT f.name, f.latitude, f.longitude, f.radius, 1, ?, ?
                FROM favorites f
                WHERE f.id = (SELECT MIN(other.id) FROM favorites other
                    WHERE other.latitude = f.latitude AND other.longitude = f.longitude)
                  AND NOT EXISTS (SELECT 1 FROM alarms
                    WHERE alarms.latitude = f.latitude AND alarms.longitude = f.longitude)
            """.trimIndent(), arrayOf(now, now))
            db.execSQL("ALTER TABLE preferences ADD COLUMN arrivalNotification INTEGER NOT NULL DEFAULT 1")
        }
        if (oldVersion < 3 && newVersion >= 3) addAlarmTones(db)
        if (oldVersion < 4 && newVersion >= 4) {
            // Older rows don't distinguish a recorded trigger from the start of a trip.
            db.execSQL("ALTER TABLE history ADD COLUMN triggeredAt INTEGER")
        }
    }

    private fun Cursor.flag(name: String): Boolean = getInt(getColumnIndexOrThrow(name)) != 0

    private fun Cursor.activeOn(date: LocalDate): Boolean = AlarmSchedule.isActive(
        flag("enabled"), getInt(getColumnIndexOrThrow("days")),
        getString(getColumnIndexOrThrow("pausedDate")), date,
    )

    private fun Cursor.scheduledAlarm() = ScheduledAlarm(
        getLong(getColumnIndexOrThrow("id")),
        Destination(
            getString(getColumnIndexOrThrow("name")),
            getDouble(getColumnIndexOrThrow("latitude")),
            getDouble(getColumnIndexOrThrow("longitude")),
            getDouble(getColumnIndexOrThrow("radius")),
        ),
        flag("sound"), flag("vibration"),
        getString(getColumnIndexOrThrow("toneUri")),
        getString(getColumnIndexOrThrow("destinationLabel")),
    )

    private fun Cursor.row(table: String, date: LocalDate): Map<String, Any?> {
        val fields = columnNames.withIndex().associate { (index, name) ->
            name to when (name) {
                "latitude", "longitude", "radius" -> getDouble(index)
                "id", "startedAt", "endedAt", "triggeredAt", "createdAt", "updatedAt" -> if (isNull(index)) null else getLong(index)
                "days" -> getInt(index)
                "simulated", "enabled", "favorite", "sound", "vibration" -> getInt(index) != 0
                else -> getString(index)
            }
        }
        return if (table == "alarms") fields + ("activeToday" to activeOn(date)) else fields
    }

    fun list(table: String): List<Map<String, Any?>> {
        require(table in setOf("alarms", "favorites", "history"))
        val date = today()
        return readableDatabase.query(table, null, null, null, null, null, "id DESC").use { cursor ->
            buildList {
                while (cursor.moveToNext()) add(cursor.row(table, date))
            }
        }
    }

    fun saveAlarm(id: Long?, destination: Destination, changes: Map<*, *>): Map<String, Any?> =
        writeConfirmedAlarm {
            if (id == null) {
                val name = destination.name.trim()
                val label = (changes["destinationLabel"] as? String)?.trim()
                require(name.isNotEmpty()) { "Introduce el nombre de la alarma" }
                require(!label.isNullOrEmpty()) { "Introduce el destino" }
                save("alarms", null, destination.copy(name = name), changes = changes + ("destinationLabel" to label))
            } else {
                save("alarms", id, destination, changes = changes)
            }
        }

    fun setFavorite(id: Long, favorite: Boolean): Map<String, Any?> = writeConfirmedAlarm {
        val values = ContentValues().apply {
            put("favorite", favorite)
            put("updatedAt", System.currentTimeMillis())
        }
        check(writableDatabase.update("alarms", values, "id = ?", arrayOf(id.toString())) == 1)
        id
    }

    private fun writeConfirmedAlarm(write: () -> Long): Map<String, Any?> {
        val db = writableDatabase
        db.beginTransaction()
        try {
            val id = write()
            val row = db.query("alarms", null, "id = ?", arrayOf(id.toString()), null, null, null)
                .use { cursor ->
                    check(cursor.moveToFirst())
                    cursor.row("alarms", today())
                }
            db.setTransactionSuccessful()
            return row
        } finally {
            db.endTransaction()
        }
    }

    fun save(
        table: String,
        id: Long?,
        destination: Destination,
        phase: String? = null,
        changes: Map<*, *> = emptyMap<Any, Any>(),
    ): Long {
        val values = destination.values()
        if (table == "history") {
            require(id == null && phase in setOf("completed", "cancelled"))
            values.put("phase", phase)
            values.put("startedAt", System.currentTimeMillis())
            values.put("endedAt", System.currentTimeMillis())
            values.put("simulated", 1)
        } else {
            require(table in setOf("alarms", "favorites"))
        }
        if (table == "alarms") {
            val now = System.currentTimeMillis()
            if (id == null) {
                values.put("createdAt", now)
                values.put("enabled", true)
            } else {
                values.remove("latitude")
                values.remove("longitude")
            }
            values.put("updatedAt", now)
            for (field in listOf("enabled", "favorite", "sound", "vibration")) {
                if (changes.containsKey(field)) {
                    val value = changes[field]
                    require(value is Boolean) { "$field must be a Boolean" }
                    values.put(field, value)
                }
            }
            if (changes.containsKey("days")) {
                val days = changes["days"]
                require(days is Int && days in 0..AlarmSchedule.ALL_DAYS) { "Invalid days mask" }
                values.put("days", days)
            }
            if (changes.containsKey("pausedDate")) {
                val date = changes["pausedDate"]
                require(date == null || date is String)
                values.put("pausedDate", (date as String?)?.let { LocalDate.parse(it).toString() })
            }
            for (field in listOf("toneUri", "toneTitle")) {
                if (changes.containsKey(field)) {
                    val value = changes[field]
                    require(value == null || value is String) { "$field must be a String or null" }
                    values.put(field, value as String?)
                }
            }
            if (changes.containsKey("destinationLabel")) {
                val label = changes["destinationLabel"]
                require(label == null || label is String)
                values.put("destinationLabel", label as String?)
            }
        }
        if (id == null) return writableDatabase.insertOrThrow(table, null, values)
        check(writableDatabase.update(table, values, "id = ?", arrayOf(id.toString())) == 1)
        return id
    }

    fun setAlarmState(id: Long, mode: String) {
        val values = ContentValues().apply {
            put("updatedAt", System.currentTimeMillis())
            when (mode) {
                "enable" -> {
                    put("enabled", true)
                    putNull("pausedDate")
                }
                "today" -> put("pausedDate", today().toString())
                "always" -> {
                    put("enabled", false)
                    putNull("pausedDate")
                }
                else -> throw IllegalArgumentException("Unknown alarm state mode: $mode")
            }
        }
        check(writableDatabase.update("alarms", values, "id = ?", arrayOf(id.toString())) == 1)
    }

    fun hasScheduledAlarms(): Boolean = readableDatabase.rawQuery(
        "SELECT 1 FROM alarms WHERE enabled = 1 AND days <> 0 LIMIT 1", null,
    ).use { it.moveToFirst() }

    fun hasPendingArrival(): Boolean = readableDatabase.rawQuery(
        "SELECT 1 FROM history WHERE phase = 'triggered' AND simulated = 0 LIMIT 1", null,
    ).use { it.moveToFirst() }

    fun scheduledAlarms(): List<ScheduledAlarm> {
        val date = today()
        return readableDatabase.query("alarms", null, "enabled = 1", null, null, null, "id").use { cursor ->
            buildList {
                while (cursor.moveToNext()) {
                    if (cursor.activeOn(date)) add(cursor.scheduledAlarm())
                }
            }
        }
    }

    fun claimedAlarms(): Set<Long> = readableDatabase.rawQuery(
        "SELECT DISTINCT alarmId FROM alarm_claims", null
    ).use { cursor -> buildSet { while (cursor.moveToNext()) add(cursor.getLong(0)) } }

    fun rearmAlarm(id: Long) {
        writableDatabase.delete("alarm_claims", "alarmId = ?", arrayOf(id.toString()))
    }

    fun startScheduled(alarm: ScheduledAlarm): Long? {
        val db = writableDatabase
        db.beginTransaction()
        try {
            val date = today()
            val current = db.query("alarms", null, "id = ?", arrayOf(alarm.id.toString()), null, null, null)
                .use { cursor ->
                    if (cursor.moveToFirst() && cursor.activeOn(date)) cursor.scheduledAlarm() else null
                }
            if (current != alarm) return null
            val tripOpen = db.rawQuery(
                "SELECT 1 FROM history WHERE simulated = 0 AND phase IN ('active', 'triggered') LIMIT 1", null,
            ).use { it.moveToFirst() }
            if (tripOpen) return null

            val alreadyInside = db.rawQuery(
                "SELECT 1 FROM alarm_claims WHERE alarmId = ? LIMIT 1", arrayOf(alarm.id.toString())
            ).use { it.moveToFirst() }
            if (alreadyInside) return null
            val claim = ContentValues().apply {
                put("alarmId", alarm.id)
                put("localDate", date.toString())
            }
            if (db.insertWithOnConflict("alarm_claims", null, claim, SQLiteDatabase.CONFLICT_IGNORE) == -1L) {
                return null
            }
            val tripId = db.insertOrThrow("history", null, alarm.destination.values().apply {
                val triggeredAt = System.currentTimeMillis()
                put("phase", "triggered")
                put("startedAt", triggeredAt)
                put("triggeredAt", triggeredAt)
            })
            db.setTransactionSuccessful()
            return tripId
        } finally {
            db.endTransaction()
        }
    }

    fun delete(table: String, id: Long) {
        require(table in setOf("alarms", "favorites"))
        writableDatabase.delete(table, "id = ?", arrayOf(id.toString()))
    }

    fun start(destination: Destination): Long = writableDatabase.insertOrThrow("history", null, destination.values().apply {
        put("phase", "active")
        put("startedAt", System.currentTimeMillis())
    })

    fun transition(id: Long, from: String, to: String): Boolean {
        val values = ContentValues().apply {
            put("phase", to)
            if (to == "triggered" && from != "triggered") put("triggeredAt", System.currentTimeMillis())
            if (to == "cancelled" || to == "completed") put("endedAt", System.currentTimeMillis())
        }
        return writableDatabase.update("history", values, "id = ? AND phase = ?", arrayOf(id.toString(), from)) == 1
    }

    fun recoverInterrupted() {
        writableDatabase.execSQL(
            "UPDATE history SET phase = 'cancelled', endedAt = ? WHERE phase = 'active'",
            arrayOf(System.currentTimeMillis())
        )
    }

    fun settings(): Map<String, Any> = readableDatabase.rawQuery(
        "SELECT sound, vibration, theme, arrivalNotification FROM preferences WHERE id = 1", null
    ).use {
        check(it.moveToFirst())
        mapOf(
            "sound" to (it.getInt(0) != 0),
            "vibration" to (it.getInt(1) != 0),
            "theme" to it.getString(2),
            "arrivalNotification" to (it.getInt(3) != 0),
        )
    }

    fun setSettings(changes: Map<*, *>) {
        val values = ContentValues().apply {
            (changes["sound"] as? Boolean)?.let { put("sound", it) }
            (changes["vibration"] as? Boolean)?.let { put("vibration", it) }
            (changes["arrivalNotification"] as? Boolean)?.let { put("arrivalNotification", it) }
            (changes["theme"] as? String)?.let {
                require(it in setOf("system", "light", "dark"))
                put("theme", it)
            }
        }
        if (values.size() > 0) writableDatabase.update("preferences", values, "id = 1", null)
    }
}
