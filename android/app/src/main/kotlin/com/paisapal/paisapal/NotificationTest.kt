package com.paisapal.paisapal

import android.app.Notification
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.provider.Settings
import android.provider.Telephony
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

/**
 * Step 7 test: keeps payment notifications of other apps, to see what they
 * say. Off in the manifest; only the test build's screen turns it on. Kept on
 * this phone, out of backups, for a week. Never logged.
 */
class NotificationTestService : NotificationListenerService() {
    override fun onNotificationPosted(sbn: StatusBarNotification) {
        try {
            NotificationTest.keep(this, sbn)
        } catch (_: Exception) {
            // One odd notification must not stop the rest. Nothing is logged,
            // because an error could include its text.
        }
    }
}

object NotificationTest {
    private const val MAX = 100
    private const val WEEK = 7L * 24 * 60 * 60 * 1000

    /** Chats are never read. SMS and RCS come through the SMS app, left out too. */
    private val chats = setOf(
        "com.whatsapp", "com.whatsapp.w4b", "org.telegram.messenger",
        "org.thoughtcrime.securesms", "com.instagram.android", "com.facebook.orca",
        "com.google.android.apps.messaging",
    )
    private val amount = Regex("(₹|\\b(rs|inr)\\b\\.?)\\s*\\d", RegexOption.IGNORE_CASE)
    private val payment = Regex(
        "\\b(paid|pay(ing|ment)|sent|received|debit(ed)?|credit(ed)?|spent|purchase|" +
            "withdrawn|transfer(red)?|refund(ed)?|txn|transaction)\\b",
        RegexOption.IGNORE_CASE,
    )

    /** A code next to the word, not a footer like "never share your OTP". */
    private const val CODE_WORD = "\\b(otp|one[- ]time password|passcode|verification code)\\b"
    private val otp = Regex(
        "$CODE_WORD.{0,40}\\b\\d{4,8}\\b|\\b\\d{4,8}\\b.{0,40}$CODE_WORD",
        setOf(RegexOption.IGNORE_CASE, RegexOption.DOT_MATCHES_ALL),
    )

    private fun component(context: Context) =
        ComponentName(context, NotificationTestService::class.java)

    /** Makes the service show up under "Notification access". */
    fun turnOn(context: Context) = context.packageManager.setComponentEnabledSetting(
        component(context),
        PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
        PackageManager.DONT_KILL_APP,
    )

    fun hasAccess(context: Context): Boolean =
        Settings.Secure.getString(context.contentResolver, "enabled_notification_listeners")
            .orEmpty().split(':')
            .any { ComponentName.unflattenFromString(it) == component(context) }

    fun openAccess(context: Context) {
        context.startActivity(
            Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        )
    }

    fun keep(context: Context, sbn: StatusBarNotification) {
        val n = sbn.notification
        val app = sbn.packageName
        if (app == context.packageName || app in chats) return
        if (app == Telephony.Sms.getDefaultSmsPackage(context)) return
        if (n.flags and Notification.FLAG_GROUP_SUMMARY != 0) return

        val extras = n.extras
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString().orEmpty()
        val text = (
            extras.getCharSequence(Notification.EXTRA_BIG_TEXT)
                ?: extras.getCharSequence(Notification.EXTRA_TEXT)
                ?: extras.getCharSequenceArray(Notification.EXTRA_TEXT_LINES)?.joinToString("\n")
        )?.toString().orEmpty()
        val all = "$title\n$text"
        if (!amount.containsMatchIn(all) || !payment.containsMatchIn(all)) return
        if (otp.containsMatchIn(all)) return

        @Suppress("DEPRECATION")
        val info = extras.getParcelable<ApplicationInfo>("android.appInfo")
        val name = info?.loadLabel(context.packageManager)?.toString() ?: app

        synchronized(this) {
            val old = load(context)
            // Apps post the same notification again when they update it.
            if (old.any { it.getString("app") == app && it.getString("title") == title && it.getString("text") == text }) return
            save(
                context,
                old + JSONObject()
                    .put("app", app).put("name", name)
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
