package com.paisapal.paisapal

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.net.Uri
import android.os.Build
import android.provider.Settings

object PlatformSettings {
    private const val PREFS = "paisapal_platform"
    private const val ACCEPT_PHONE = "accept_phone_senders"

    fun isDebuggable(context: Context): Boolean =
        (context.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0

    /** Test switch: also read SMS from phone numbers. Always off in release builds. */
    fun acceptPhoneSenders(context: Context): Boolean =
        isDebuggable(context) &&
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean(ACCEPT_PHONE, false)

    fun setAcceptPhoneSenders(context: Context, value: Boolean) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit().putBoolean(ACCEPT_PHONE, value && isDebuggable(context)).apply()
    }

    /** Phone makers that stop apps from starting in the background by default. */
    private val autoStartScreens = mapOf(
        "xiaomi" to listOf(
            ComponentName("com.miui.securitycenter", "com.miui.permcenter.autostart.AutoStartManagementActivity"),
        ),
        "oppo" to listOf(
            ComponentName("com.coloros.safecenter", "com.coloros.safecenter.permission.startup.StartupAppListActivity"),
            ComponentName("com.coloros.safecenter", "com.coloros.safecenter.startupapp.StartupAppListActivity"),
            ComponentName("com.oppo.safe", "com.oppo.safe.permission.startup.StartupAppListActivity"),
        ),
        "vivo" to listOf(
            ComponentName("com.vivo.permissionmanager", "com.vivo.permissionmanager.activity.BgStartUpManagerActivity"),
            ComponentName("com.iqoo.secure", "com.iqoo.secure.ui.phoneoptimize.AddWhiteListActivity"),
        ),
    ).let { it + mapOf("redmi" to it.getValue("xiaomi"), "poco" to it.getValue("xiaomi"), "realme" to it.getValue("oppo"), "oneplus" to it.getValue("oppo")) }

    fun manufacturer(): String = Build.MANUFACTURER.lowercase()

    fun hasAutoStartScreen(): Boolean = autoStartScreens.containsKey(manufacturer())

    /** Opens the maker's auto-start screen, or the app's settings when there is none. */
    fun openAutoStart(context: Context): Boolean {
        for (component in autoStartScreens[manufacturer()].orEmpty()) {
            try {
                context.startActivity(
                    Intent().setComponent(component).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                )
                return true
            } catch (_: Exception) {
                // This model uses a different screen. Try the next one.
            }
        }
        openAppDetails(context)
        return false
    }

    fun openAppDetails(context: Context) {
        context.startActivity(
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                .setData(Uri.fromParts("package", context.packageName, null))
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        )
    }
}
