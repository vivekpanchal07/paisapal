package com.paisapal.paisapal

import android.app.Notification
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.provider.Settings
import android.provider.Telephony
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification

/**
 * Reads payment notifications of the apps chosen in Settings, and hands them
 * to Dart like a bank SMS. Android gives access to every notification; all
 * others are skipped here. Nothing is logged.
 */
class PaymentNotificationService : NotificationListenerService() {
    /** Also called after a restart: picks up what is still in the shade. */
    override fun onListenerConnected() {
        try {
            handle(activeNotifications.orEmpty().toList())
        } catch (_: Exception) {
            // Tried again at the next notification.
        }
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) = handle(listOf(sbn))

    private fun handle(all: List<StatusBarNotification>) {
        val messages = all.sortedBy { it.postTime }.mapNotNull { sbn ->
            try {
                NotificationTest.keep(this, sbn)
                PaymentNotifications.message(this, sbn)
            } catch (_: Exception) {
                // One odd notification must not stop the rest. Not logged,
                // because an error could include its text.
                null
            }
        }
        if (messages.isNotEmpty()) SmsDartRunner.run(applicationContext, messages) {}
    }
}

object PaymentNotifications {
    private const val PREFS = "paisapal_platform"
    private const val APPS = "notification_apps"
    private const val SINCE = "notification_since"

    /** Also in lib/domain/payment_apps.dart. */
    private const val GMAIL = "com.google.android.gm"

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

    private fun prefs(context: Context) =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun hasAccess(context: Context): Boolean {
        val mine = ComponentName(context, PaymentNotificationService::class.java)
        return Settings.Secure.getString(context.contentResolver, "enabled_notification_listeners")
            .orEmpty().split(':')
            .any { ComponentName.unflattenFromString(it) == mine }
    }

    fun openAccess(context: Context) {
        context.startActivity(
            Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        )
    }

    /** Null until the user has seen the list of apps. */
    fun chosen(context: Context): List<String>? =
        prefs(context).getStringSet(APPS, null)?.toList()

    fun choose(context: Context, apps: List<String>) {
        val prefs = prefs(context)
        prefs.edit().apply {
            putStringSet(APPS, apps.toSet())
            // Notifications from before that are left alone.
            if (!prefs.contains(SINCE)) putLong(SINCE, System.currentTimeMillis())
        }.apply()
    }

    /** Of [apps], the ones on this phone. Each is also in the manifest's queries. */
    fun installed(context: Context, apps: List<String>): List<String> = apps.filter {
        try {
            context.packageManager.getApplicationInfo(it, 0).enabled
        } catch (_: Exception) {
            false
        }
    }

    /** What Dart needs, or null when it is not a payment of a chosen app. */
    fun message(context: Context, sbn: StatusBarNotification): Map<String, Any>? {
        if (sbn.packageName !in chosen(context).orEmpty()) return null
        val isGmail = sbn.packageName == GMAIL
        // Gmail shows an unread email again later. The email's own time stays
        // the same, so it is not taken for a second payment.
        val mailTime = sbn.notification.`when`
        val at = if (isGmail && mailTime in 1..sbn.postTime) mailTime else sbn.postTime
        if (at < prefs(context).getLong(SINCE, Long.MAX_VALUE)) return null
        val (title, text) = read(context, sbn) ?: return null
        if (isGmail) {
            // Dart checks that the sender is a bank, and drops the rest.
            return mapOf(
                "sender" to sbn.packageName,
                "title" to title,
                "body" to text,
                "sentAt" to at,
                "receivedAt" to at,
                "app" to sbn.packageName,
            )
        }
        val name = appName(context, sbn)
        // The full stop keeps the parser from reading the title and the text
        // as one sentence.
        val head = when {
            title.isBlank() || title.trim().equals(name, ignoreCase = true) -> ""
            title.trim().last().isLetterOrDigit() -> "${title.trim()}.\n"
            else -> "${title.trim()}\n"
        }
        return mapOf(
            "sender" to sbn.packageName,
            "body" to head + text.trim(),
            "sentAt" to at,
            "receivedAt" to at,
            "app" to sbn.packageName,
        )
    }

    /** Title and text of a notification about a payment, else null. */
    fun read(context: Context, sbn: StatusBarNotification): Pair<String, String>? {
        if (sbn.packageName == context.packageName) return null
        if (sbn.packageName == Telephony.Sms.getDefaultSmsPackage(context)) return null
        val n = sbn.notification
        if (n.flags and Notification.FLAG_GROUP_SUMMARY != 0) return null
        val extras = n.extras
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString().orEmpty()
        val text = (
            extras.getCharSequence(Notification.EXTRA_BIG_TEXT)
                ?: extras.getCharSequence(Notification.EXTRA_TEXT)
                ?: extras.getCharSequenceArray(Notification.EXTRA_TEXT_LINES)?.joinToString("\n")
        )?.toString().orEmpty()
        val all = "$title\n$text"
        if (!amount.containsMatchIn(all) || !payment.containsMatchIn(all)) return null
        if (otp.containsMatchIn(all)) return null
        return title to text
    }

    fun appName(context: Context, sbn: StatusBarNotification): String {
        @Suppress("DEPRECATION")
        val info = sbn.notification.extras.getParcelable<ApplicationInfo>("android.appInfo")
        return info?.loadLabel(context.packageManager)?.toString() ?: sbn.packageName
    }
}
