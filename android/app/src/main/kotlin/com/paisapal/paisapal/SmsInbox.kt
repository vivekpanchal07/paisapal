package com.paisapal.paisapal

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.os.Handler
import android.os.Looper
import android.provider.Telephony
import io.flutter.plugin.common.MethodChannel
import kotlin.concurrent.thread

/**
 * Reads bank SMS from the phone's inbox, to find payments the receiver
 * missed. The message text goes only to Dart. It is never logged.
 */
object SmsInbox {
    private const val PREFS = "paisapal_platform"
    private const val LAST_CHECK = "sms_last_check"

    fun canReceive(context: Context) = has(context, Manifest.permission.RECEIVE_SMS)

    fun canRead(context: Context) = has(context, Manifest.permission.READ_SMS)

    private fun has(context: Context, permission: String) =
        context.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    /** Null before the first check. */
    fun lastCheck(context: Context): Long? =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getLong(LAST_CHECK, 0L).takeIf { it > 0 }

    fun setLastCheck(context: Context, at: Long) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit().putLong(LAST_CHECK, at).apply()
    }

    /** Answers with the messages received from [from] to [until], oldest first. */
    fun read(context: Context, from: Long, until: Long, result: MethodChannel.Result) {
        val main = Handler(Looper.getMainLooper())
        thread(name = "sms-inbox") {
            try {
                val messages = query(context, from, until)
                main.post { result.success(messages) }
            } catch (_: Exception) {
                // No details: an error could include message text.
                main.post { result.error("sms_inbox", "Could not read the inbox.", null) }
            }
        }
    }

    private fun query(context: Context, from: Long, until: Long): List<Map<String, Any>> {
        val acceptPhone = PlatformSettings.acceptPhoneSenders(context)
        val messages = mutableListOf<Map<String, Any>>()
        val cursor = context.contentResolver.query(
            Telephony.Sms.Inbox.CONTENT_URI,
            arrayOf(
                Telephony.Sms.ADDRESS,
                Telephony.Sms.BODY,
                Telephony.Sms.DATE,
                Telephony.Sms.DATE_SENT,
            ),
            "${Telephony.Sms.DATE} >= ? AND ${Telephony.Sms.DATE} <= ?",
            arrayOf(from.toString(), until.toString()),
            "${Telephony.Sms.DATE} ASC",
        ) ?: throw IllegalStateException()
        cursor.use {
            while (it.moveToNext()) {
                val sender = it.getString(0) ?: continue
                val body = it.getString(1) ?: continue
                // The same rule as SmsReceiver: phone numbers are people.
                if (!acceptPhone && !sender.any(Char::isLetter)) continue
                val receivedAt = it.getLong(2)
                messages.add(
                    mapOf(
                        "sender" to sender,
                        "body" to body,
                        "sentAt" to (it.getLong(3).takeIf { sent -> sent > 0 } ?: receivedAt),
                        "receivedAt" to receivedAt,
                    ),
                )
            }
        }
        return messages
    }
}
