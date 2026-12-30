package com.mvrk.event_counter

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.os.Build
import android.os.Bundle
import android.util.Log
import es.antonborri.home_widget.HomeWidgetPlugin
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import java.io.File
import java.time.LocalDate

/** Finds the widgets of [WidgetKind] on the home screen, draws them, and keeps what was chosen for each. */
object MoreWidgets {
    fun files(context: Context) = BoardFiles(File(context.noBackupFilesDir, "widgets"))

    fun isAny(context: Context) =
        WidgetKind.entries.any { WidgetReceiver.idsOf(context, it.provider).isNotEmpty() }

    /** Those on the home screen, for the app: it works nothing out for the others. */
    fun placed(context: Context): List<Map<String, Any>> = WidgetKind.entries.flatMap { kind ->
        WidgetReceiver.idsOf(context, kind.provider).map {
            mapOf("kind" to kind.key, "choice" to choiceOf(context, it).orEmpty())
        }
    }

    fun drawAll(context: Context) = WidgetKind.entries.forEach { draw(context, it) }

    /** Does nothing if there is none of this [kind]. Not on the main thread. */
    fun draw(
        context: Context, kind: WidgetKind, ids: IntArray = WidgetReceiver.idsOf(context, kind.provider)
    ) {
        if (ids.isEmpty()) return
        val plan = WidgetReceiver.files(context).readPlan()
        val board = files(context).read(kind.key, plan.hidden)
        val manager = AppWidgetManager.getInstance(context)
        for (id in ids) {
            val options = manager.getAppWidgetOptions(id)
            // In portrait a widget has the minimum width and the maximum height.
            fun size(key: String, usual: Int) = options.getInt(key).let { if (it > 0) it else usual }
            val place = WidgetPlace(
                context, kind, id,
                size(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, kind.width),
                size(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, kind.height),
                LocalDate.now(), plan, board, choiceOf(context, id)
            )
            try {
                manager.updateAppWidget(id, kind.view.draw(place))
            } catch (e: Exception) {
                // The others are drawn all the same.
                Log.w("EventCounter", "Drawing the widget ${kind.key} failed", e)
            }
        }
    }

    /**
     * What was chosen for a widget: ids of the list of its [ChoiceList]. Empty for what moves on by
     * itself, and null if nobody was asked, as by home screens that do not open the page for it.
     */
    fun choiceOf(context: Context, widget: Int): List<String>? =
        parseChoice(HomeWidgetPlugin.getData(context).getString(key(widget), null))

    fun choose(context: Context, widget: Int, chosen: List<String>) =
        HomeWidgetPlugin.getData(context).edit().putString(key(widget), "${JSONArray(chosen)}").apply()

    fun forget(context: Context, widgets: IntArray) {
        val editor = HomeWidgetPlugin.getData(context).edit()
        widgets.forEach {
            editor.remove(key(it))
            files(context).of(it).deleteRecursively()
        }
        editor.apply()
    }

    fun move(context: Context, old: IntArray, new: IntArray) {
        val data = HomeWidgetPlugin.getData(context)
        val changes = WidgetMove.kindChanges(data.all, old.zip(new), System.currentTimeMillis())
        val editor = data.edit()
        changes.forEach { (key, value) -> editor.putAny(key, value) }
        editor.apply()
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return
        // Or the home screen may ask to set them up again.
        val done = Bundle().apply { putBoolean(AppWidgetManager.OPTION_APPWIDGET_RESTORE_COMPLETED, true) }
        val manager = AppWidgetManager.getInstance(context)
        new.forEach { manager.updateAppWidgetOptions(it, done) }
    }

    /** Beside the values of the widgets for events, so that [WidgetMove] keeps all numbers apart. */
    private fun key(widget: Int) = "w_${widget}_choice"

    private fun SharedPreferences.Editor.putAny(key: String, value: Any?) {
        when (value) {
            null -> remove(key)
            is Boolean -> putBoolean(key, value)
            is Int -> putInt(key, value)
            is Long -> putLong(key, value)
            is String -> putString(key, value)
        }
    }

    fun parseChoice(text: String?): List<String>? = try {
        text?.let(::JSONArray)?.let { all -> (0 until all.length()).map(all::getString) }
    } catch (_: JSONException) {
        null
    }

    /** The boards in what the app sends, see widget_sync.dart. Without any, all stay. */
    fun takeOver(context: Context, json: String) {
        val sent = JSONObject(json)
        files(context).replace(sent.optJSONObject("boards") ?: return, sent.optBoolean("hidden"))
    }
}
