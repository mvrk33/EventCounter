package com.mvrk.event_counter

import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import android.util.Log

/** What to turn on, before anything else is turned off. Null if it is on already. */
data class IconChange(val turnOn: String?, val turnOff: List<String>)

/**
 * The way to [wanted], or to [default] if this version has no such icon. [icons] says of each whether
 * it is on.
 */
fun iconChange(wanted: String?, default: String, icons: Map<String, Boolean>): IconChange {
    val next = if (wanted in icons) wanted!! else default
    return IconChange(
        turnOn = next.takeIf { icons[it] != true },
        turnOff = icons.filter { (name, isOn) -> isOn && name != next }.keys.toList(),
    )
}

/** What is left to do at a start: something only if a change was interrupted or an icon is gone. */
fun iconRepair(wanted: String?, default: String, icons: Map<String, Boolean>): IconChange? =
    if (icons.count { it.value } == 1) null else iconChange(wanted, default, icons)

/**
 * Changes the icon of the app. Each is an alias of [AppActivity] in the manifest. The new one is
 * turned on before the others are turned off, so at any moment there is one to open the app with.
 * Android keeps which are on, also when the app is updated.
 */
object AppIcons {
    private const val WANTED = "wanted"
    private val PLACE = AppActivity::class.java.name.substringBeforeLast('.')

    private fun settings(context: Context) =
        context.getSharedPreferences("app_icon", Context.MODE_PRIVATE)

    /** Remembers the [alias] to change to when the user leaves the app: see [change]. */
    fun choose(context: Context, alias: String) =
        settings(context).edit().putString(WANTED, "$PLACE.$alias").apply()

    /** The alias that is on, which then stays: nothing else is waiting to be changed to. */
    fun keepCurrent(context: Context): String? {
        val now = try {
            icons(context).filterValues { it }.keys.singleOrNull()
        } catch (e: Exception) {
            Log.w("EventCounter", "Reading the icon failed", e)
            null
        }
        return now?.substringAfterLast('.')?.also { choose(context, it) }
    }

    /**
     * Not while the app is on the screen, as some home screens close it or are drawn anew. Before the
     * app has ever asked for an icon, everything stays as it is.
     */
    fun change(context: Context) = work(context) { wanted, icons ->
        if (wanted == null) null else iconChange(wanted, DEFAULT, icons)
    }

    fun repair(context: Context) = work(context) { wanted, icons ->
        iconRepair(wanted, DEFAULT, icons)
    }

    /** The one that is on in a new installation. */
    private val DEFAULT = "$PLACE.MainActivity"

    @Synchronized
    private fun work(
        context: Context, plan: (wanted: String?, icons: Map<String, Boolean>) -> IconChange?,
    ) {
        try {
            val packages = context.packageManager
            val change = plan(settings(context).getString(WANTED, null), icons(context)) ?: return
            fun set(name: String, state: Int) = packages.setComponentEnabledSetting(
                ComponentName(context, name), state, PackageManager.DONT_KILL_APP
            )
            change.turnOn?.let { set(it, PackageManager.COMPONENT_ENABLED_STATE_ENABLED) }
            // Not reached if that failed.
            change.turnOff.forEach { set(it, PackageManager.COMPONENT_ENABLED_STATE_DISABLED) }
        } catch (e: Exception) {
            // The next start or leaving tries again.
            Log.w("EventCounter", "Changing the icon failed", e)
        }
    }

    /** All icons in the manifest, and whether they are on. */
    private fun icons(context: Context): Map<String, Boolean> {
        val packages = context.packageManager
        val all = packages.getPackageInfo(
            context.packageName,
            PackageManager.GET_ACTIVITIES or PackageManager.MATCH_DISABLED_COMPONENTS,
        ).activities.orEmpty()
        return all.filter { it.targetActivity == AppActivity::class.java.name }.associate {
            val state = packages.getComponentEnabledSetting(ComponentName(context, it.name))
            it.name to when (state) {
                PackageManager.COMPONENT_ENABLED_STATE_DEFAULT -> it.enabled
                else -> state == PackageManager.COMPONENT_ENABLED_STATE_ENABLED
            }
        }
    }
}
