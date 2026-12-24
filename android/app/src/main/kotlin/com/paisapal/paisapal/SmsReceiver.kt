package com.paisapal.paisapal

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.provider.Telephony

/**
 * Receives every incoming SMS, even when the app is closed, and hands bank
 * messages to Dart for parsing.
 *
 * The message text stays in memory. It is never logged or written here.
 */
class SmsReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION) return
        val parts = Telephony.Sms.Intents.getMessagesFromIntent(intent) ?: return

        // A long SMS arrives in parts. Join them per sender. The time the
        // message was sent (from the SMS itself) lets Dart spot the same
        // message read twice.
        val bodies = LinkedHashMap<String, StringBuilder>()
        val sentAt = HashMap<String, Long>()
        for (part in parts) {
            val sender = part?.displayOriginatingAddress ?: continue
            bodies.getOrPut(sender) { StringBuilder() }.append(part.displayMessageBody ?: "")
            sentAt.putIfAbsent(sender, part.timestampMillis)
        }

        // Banks send from names such as "VM-HDFCBK". Phone numbers are people,
        // unless the debug-only test switch is on.
        val acceptPhone = PlatformSettings.acceptPhoneSenders(context)
        val receivedAt = System.currentTimeMillis()
        val messages = bodies
            .filter { (sender, _) -> acceptPhone || sender.any(Char::isLetter) }
            .map { (sender, body) ->
                mapOf(
                    "sender" to sender,
                    "body" to body.toString(),
                    "sentAt" to (sentAt[sender] ?: receivedAt),
                    "receivedAt" to receivedAt,
                )
            }
        if (messages.isEmpty()) return

        val pending = goAsync()
        SmsDartRunner.run(context.applicationContext, messages) { pending.finish() }
    }
}
