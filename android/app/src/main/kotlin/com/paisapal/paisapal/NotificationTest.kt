package com.paisapal.paisapal

import android.content.Context
import android.service.notification.StatusBarNotification
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

/**
 * Step 7 test: keeps payment notifications of all apps, to see what they say.
 * Only the test build's screen turns it on, and it stops by itself after a
 * week. Kept on this phone, out of backups. Never logged.
 */
object NotificationTest {
    private const val MAX = 100
    private const val WEEK = 7L * 24 * 60 * 60 * 1000
    private const val PREFS = "paisapal_platform"
    private const val STARTED = "notification_test_started"

    /** Chats are never read. SMS and RCS come through the SMS app, left out too. */
    private val chats = setOf(
        "com.whatsapp", "com.whatsapp.w4b", "org.telegram.messenger",
        "org.thoughtcrime.securesms", "com.instagram.android", "com.facebook.orca",
        "com.google.android.apps.messaging",
    )

    private fun prefs(context: Context) =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun turnOn(context: Context) =
        prefs(context).edit().putLong(STARTED, System.currentTimeMillis()).apply()

    private fun isOn(context: Context) =
        System.currentTimeMillis() - prefs(context).getLong(STARTED, 0) < WEEK

    fun keep(context: Context, sbn: StatusBarNotification) {
        val app = sbn.packageName
        if (!isOn(context) || app in chats) return
        val (title, text) = PaymentNotifications.read(context, sbn) ?: return

        synchronized(this) {
            val old = load(context)
            // Apps post the same notification again when they update it.
            if (old.any { it.getString("app") == app && it.getString("title") == title && it.getString("text") == text }) return
            save(
                context,
                old + JSONObject()
                    .put("app", app).put("name", PaymentNotifications.appName(context, sbn))
                    .put("title", title).put("text", text)
                    .put("at", sbn.postTime),
            )
        }
    }

    /** Newest first. */
    fun list(context: Context): List<Map<String, Any>> = synchronized(this) {
        load(context).sortedByDescending { it.getLong("at") }.map { o ->
            mapOf(
                "app" to o.getString("app"),
                "name" to o.getString("name"),
                "title" to o.getString("title"),
                "text" to o.getString("text"),
                "at" to o.getLong("at"),
            )
        }
    }

    fun clear(context: Context) {
        synchronized(this) { file(context).delete() }
    }

    private fun file(context: Context) = File(context.noBackupFilesDir, "notification_test.json")

    private fun load(context: Context): List<JSONObject> {
        val file = file(context)
        if (!file.exists()) return emptyList()
        val since = System.currentTimeMillis() - WEEK
        return try {
            val a = JSONArray(file.readText())
            (0 until a.length()).map { a.getJSONObject(it) }.filter { it.getLong("at") > since }
        } catch (_: Exception) {
            emptyList()
        }
    }

    private fun save(context: Context, rows: List<JSONObject>) =
        file(context).writeText(JSONArray(rows.takeLast(MAX)).toString())
}
