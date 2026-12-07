package com.geoalarm.geoalarm

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper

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

internal class TripStore(context: Context) : SQLiteOpenHelper(context, "geoalarm.db", null, 1) {
    override fun onConfigure(db: SQLiteDatabase) {
        db.enableWriteAheadLogging()
    }

    override fun onCreate(db: SQLiteDatabase) {
        val destination = "name TEXT NOT NULL, latitude REAL NOT NULL, longitude REAL NOT NULL, radius REAL NOT NULL"
        db.execSQL("CREATE TABLE alarms (id INTEGER PRIMARY KEY, $destination)")
        db.execSQL("CREATE TABLE favorites (id INTEGER PRIMARY KEY, $destination)")
        db.execSQL("CREATE TABLE history (id INTEGER PRIMARY KEY, $destination, phase TEXT NOT NULL, startedAt INTEGER NOT NULL, endedAt INTEGER, simulated INTEGER NOT NULL DEFAULT 0)")
        db.execSQL("CREATE UNIQUE INDEX one_open_trip ON history ((1)) WHERE phase IN ('active', 'triggered')")
        db.execSQL("CREATE TABLE preferences (id INTEGER PRIMARY KEY CHECK(id = 1), sound INTEGER NOT NULL, vibration INTEGER NOT NULL, theme TEXT NOT NULL)")
        db.execSQL("INSERT INTO preferences VALUES (1, 1, 1, 'system')")
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) = Unit

    fun list(table: String): List<Map<String, Any?>> {
        require(table in setOf("alarms", "favorites", "history"))
        return readableDatabase.query(table, null, null, null, null, null, "id DESC").use { cursor ->
            buildList {
                while (cursor.moveToNext()) {
                    add(cursor.columnNames.withIndex().associate { (index, name) ->
                        name to when (name) {
                            "latitude", "longitude", "radius" -> cursor.getDouble(index)
                            "id", "startedAt", "endedAt" -> if (cursor.isNull(index)) null else cursor.getLong(index)
                            "simulated" -> cursor.getInt(index) != 0
                            else -> cursor.getString(index)
                        }
                    })
                }
            }
        }
    }

    fun save(table: String, id: Long?, destination: Destination, phase: String? = null): Long {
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
        if (id == null) return writableDatabase.insertOrThrow(table, null, values)
        check(writableDatabase.update(table, values, "id = ?", arrayOf(id.toString())) == 1)
        return id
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
        "SELECT sound, vibration, theme FROM preferences WHERE id = 1", null
    ).use {
        check(it.moveToFirst())
        mapOf("sound" to (it.getInt(0) != 0), "vibration" to (it.getInt(1) != 0), "theme" to it.getString(2))
    }

    fun setSettings(changes: Map<*, *>) {
        val values = ContentValues().apply {
            (changes["sound"] as? Boolean)?.let { put("sound", it) }
            (changes["vibration"] as? Boolean)?.let { put("vibration", it) }
            (changes["theme"] as? String)?.let {
                require(it in setOf("system", "light", "dark"))
                put("theme", it)
            }
        }
        if (values.size() > 0) writableDatabase.update("preferences", values, "id = 1", null)
    }
}
