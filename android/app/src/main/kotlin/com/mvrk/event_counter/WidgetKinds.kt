package com.mvrk.event_counter

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.widget.RemoteViews

/**
 * The widgets that are drawn from what the app has worked out for the days ahead, see
 * lib/features/widgets/kinds. Each has a file of its own here and there. Those for an event, habits and
 * a new event in a square are older and stand alone.
 *
 * [key] is the name both sides use, also in saved files. It and the class of the [provider] must never
 * change, as home screens keep them. [width] and [height] in dp are what counts until the home screen
 * tells the size.
 */
enum class WidgetKind(
    val key: String,
    val provider: Class<out KindWidgetProvider>,
    val view: KindView,
    val width: Int,
    val height: Int,
) {
    LINE("line", MilestoneLineWidgetProvider::class.java, MilestoneLineWidget, 320, 150),
    MOON("moon", MoonWidgetProvider::class.java, MoonWidget, 150, 150),
    WAIT("wait", WaitWidgetProvider::class.java, WaitWidget, 150, 150),
    DUE("due", DueWidgetProvider::class.java, DueWidget, 320, 150),
    PHOTO("photo", PhotoWidgetProvider::class.java, PhotoWidget, 320, 200),
    THREE("three", ThreeWidgetProvider::class.java, ThreeWidget, 320, 130),
    MONTH("month", MonthWidgetProvider::class.java, MonthWidget, 320, 230),
    SPECIAL("special", SpecialWidgetProvider::class.java, SpecialWidget, 320, 130),
    YEAR("year", YearWidgetProvider::class.java, YearWidget, 150, 150),
    FOLDER("folder", FolderWidgetProvider::class.java, FolderWidget, 150, 150),
    ENTRY("entry", EntryWidgetProvider::class.java, EntryWidget, 320, 64),
    ROW("row", HabitRowWidgetProvider::class.java, HabitRowWidget, 320, 64);

    companion object {
        fun of(key: String?): WidgetKind? = entries.find { it.key == key }

        fun of(provider: Class<*>): WidgetKind? = entries.find { it.provider == provider }
    }
}

/** How one kind is drawn, and what can be chosen for it. It must not touch Android before it is called. */
abstract class KindView {
    /** Null if there is nothing to choose. */
    open val choice: ChoiceList? = null

    /** On a thread of its own, so it may read files. All that a layout can hide has to be set each time. */
    abstract fun draw(at: WidgetPlace): RemoteViews

    /**
     * A second step after the first choice, such as picking a photo. Null if there is none. Its answer
     * comes to [onResult].
     */
    open fun next(context: Context, widget: Int, chosen: List<String>): Intent? = null

    /** Whether the answer of [next] could be used. If not, the user stays on the page. Not on the main thread. */
    open fun onResult(activity: Activity, widget: Int, data: Intent?): Boolean = true

    /** Whether the widget has all it needs if the user goes back from [next] without an answer. */
    open fun isSetUp(context: Context, widget: Int): Boolean = false
}

/**
 * What [WidgetChoiceActivity] offers: the list that the app sends as [list], see widget_choices.dart,
 * after one line for what moves on by itself, [auto]. Up to [most] can be chosen.
 */
class ChoiceList(val list: String, val question: Int, val auto: Int, val most: Int = 1)

/** Everything but the drawing is the same for all kinds, so theirs are empty. */
abstract class KindWidgetProvider : AppWidgetProvider() {
    private val kind get() = WidgetKind.of(javaClass)!!

    /** After it was placed, a restart of the phone and an update. */
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) = later(context) {
        MoreWidgets.draw(it, kind, ids)
        WidgetReceiver.setNewDay(it)
        // If the app is open, it sends at once what a new one needs.
        WidgetReceiver.onChanged?.invoke()
    }

    override fun onAppWidgetOptionsChanged(
        context: Context, manager: AppWidgetManager, id: Int, options: Bundle
    ) = later(context) { MoreWidgets.draw(it, kind, intArrayOf(id)) }

    override fun onDeleted(context: Context, ids: IntArray) = later(context) { MoreWidgets.forget(it, ids) }

    /** Without the last one, there may be no need for the alarm. */
    override fun onDisabled(context: Context) = later(context, WidgetReceiver::setNewDay)

    /** On a new phone, the widgets have other numbers. Android calls [onUpdate] after this. */
    override fun onRestored(context: Context, old: IntArray, new: IntArray) =
        MoreWidgets.move(context, old, new)

    private fun later(context: Context, action: (Context) -> Unit) {
        val app = context.applicationContext
        // Null if it was asked for already, as onRestored and onUpdate can come together.
        val pending: android.content.BroadcastReceiver.PendingResult? = goAsync()
        CareReceiver.work.execute {
            try {
                action(app)
            } catch (e: Exception) {
                android.util.Log.w("EventCounter", "Handling a widget failed", e)
            } finally {
                pending?.finish()
            }
        }
    }
}
