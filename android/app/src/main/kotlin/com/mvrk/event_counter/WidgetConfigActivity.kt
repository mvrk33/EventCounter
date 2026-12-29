package com.mvrk.event_counter

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.Intent
import android.graphics.Color
import android.graphics.drawable.BitmapDrawable
import android.os.Bundle
import android.view.View
import android.view.ViewGroup
import android.widget.ArrayAdapter
import android.widget.ListView
import android.widget.TextView
import es.antonborri.home_widget.HomeWidgetPlugin
import org.json.JSONArray
import org.json.JSONException
import java.time.LocalDate

/**
 * Lets the user pick what a widget shows, when it is added and later from its menu. Native, so that
 * it opens at once. The events come from a list that the app keeps up to date.
 */
class WidgetConfigActivity : Activity() {

    private class Choice(
        val label: String,
        val detail: String,
        val mode: String,
        val eventId: String? = null,
        val title: String = "",
        val emoji: String = "",
        val color: Int? = null,
        val schedule: String = "[]",
    )

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Backing out leaves the widget as it is, or does not add it.
        setResult(RESULT_CANCELED)

        val widgetId = intent.getIntExtra(
            AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID
        )
        if (widgetId == AppWidgetManager.INVALID_APPWIDGET_ID) {
            finish()
            return
        }
        if (EventCounterWidgetProvider.isAlreadySetUp(this, widgetId)) {
            finishWith(widgetId)
            return
        }

        setTitle(R.string.widget_choose)
        val choices = choices()
        setContentView(ListView(this).apply {
            adapter = object : ArrayAdapter<Choice>(
                this@WidgetConfigActivity, android.R.layout.simple_list_item_2, android.R.id.text1, choices
            ) {
                override fun getView(position: Int, convertView: View?, parent: ViewGroup): View =
                    super.getView(position, convertView, parent).also {
                        val choice = choices[position]
                        it.findViewById<TextView>(android.R.id.text1).apply {
                            val picture = if (choice.emoji.isEmpty()) null
                                else FluentPictures.of(context, choice.emoji, (textSize * 1.4f).toInt())
                            text = if (picture == null) "${choice.emoji} ${choice.label}".trim()
                                else choice.label
                            compoundDrawablePadding = (textSize / 2).toInt()
                            // Rows are used again for other choices.
                            setCompoundDrawablesRelativeWithIntrinsicBounds(
                                picture?.let { image -> BitmapDrawable(resources, image) },
                                null, null, null
                            )
                        }
                        it.findViewById<TextView>(android.R.id.text2).text = choices[position].detail
                    }
            }
            setOnItemClickListener { _, _, position, _ ->
                save(widgetId, choices[position])
                finishWith(widgetId)
            }
        })
    }

    private fun choices(): List<Choice> {
        val data = HomeWidgetPlugin.getData(this)
        val today = LocalDate.now()
        val choices = mutableListOf(
            Choice(
                label = getString(R.string.widget_next_event),
                detail = getString(R.string.widget_next_event_detail),
                mode = "nearest",
                schedule = data.getString("w_schedule", null) ?: "[]",
            )
        )
        choices += Choice(
            label = getString(R.string.widget_list),
            detail = getString(R.string.widget_list_detail),
            mode = EventCounterWidgetProvider.LIST,
            emoji = "📋",
            schedule = data.getString("w_schedule", null) ?: "[]",
        )
        val pinned = data.getString("w_schedule_pinned", null) ?: "[]"
        if (pinned != "[]") {
            choices += Choice(
                label = getString(R.string.widget_pinned_event),
                detail = getString(R.string.widget_pinned_event_detail),
                mode = "pinned",
                schedule = pinned,
            )
        }
        if (data.getBoolean("w_events_hidden", false)) {
            choices[0] = Choice(
                label = choices[0].label,
                detail = getString(R.string.widget_locked),
                mode = "nearest",
                schedule = choices[0].schedule,
            )
            return choices
        }
        try {
            val events = JSONArray(data.getString("w_events", null) ?: "[]")
            for (i in 0 until events.length()) {
                val event = events.getJSONObject(i)
                val schedule = event.getJSONArray("s").toString()
                val count = WidgetSchedule.countFor(schedule, "days", today)
                choices += Choice(
                    label = event.getString("t"),
                    detail = when {
                        count == null -> ""
                        count.isToday -> getString(R.string.widget_today)
                        else -> "${count.number} ${count.unit} ${count.direction}"
                    },
                    mode = "specific",
                    eventId = event.getString("i"),
                    title = event.getString("t"),
                    emoji = event.getString("e"),
                    color = event.getInt("c"),
                    schedule = schedule,
                )
            }
        } catch (_: JSONException) {
            // Only the automatic choices are left.
        }
        return choices
    }

    private fun save(widgetId: Int, choice: Choice) {
        fun key(field: String) = "w_${widgetId}_$field"
        HomeWidgetPlugin.getData(this).edit().apply {
            putString(key("event_mode"), choice.mode)
            if (choice.eventId == null) remove(key("event_id")) else putString(key("event_id"), choice.eventId)
            putString(key("title"), choice.title)
            putString(key("emoji"), choice.emoji)
            putString(key("schedule"), choice.schedule)
            putString(key("count_unit"), "days")
            putBoolean(key("transparent"), false)
            putBoolean(key("show_emoji"), true)
            putBoolean(key("show_title"), true)
            putString(key("text_color"), "#FFFFFFFF")
            val color = choice.color
            putString(
                key("bg_color"),
                if (color == null) EventCounterWidgetProvider.DEFAULT_COLOR
                else String.format("#FF%06X", readable(color) and 0xFFFFFF)
            )
            apply()
        }
    }

    /** The colour of an event, dark enough for white text. The same as in the app. */
    private fun readable(color: Int): Int {
        var red = Color.red(color).toFloat()
        var green = Color.green(color).toFloat()
        var blue = Color.blue(color).toFloat()
        fun rgb() = Color.rgb(red.toInt(), green.toInt(), blue.toInt())
        while (1.05 / (Color.luminance(rgb()) + 0.05) < 4.5) {
            red *= 0.92f
            green *= 0.92f
            blue *= 0.92f
        }
        return rgb()
    }

    private fun finishWith(widgetId: Int) {
        EventCounterWidgetProvider.refresh(this, intArrayOf(widgetId))
        setResult(RESULT_OK, Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId))
        finish()
    }
}
