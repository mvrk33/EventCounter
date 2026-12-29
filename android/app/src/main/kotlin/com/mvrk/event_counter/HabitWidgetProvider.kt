package com.mvrk.event_counter

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.net.Uri
import android.os.Bundle
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import androidx.core.graphics.ColorUtils
import java.time.LocalDate

/** The habits of today, to tick without opening the app. */
class HabitWidgetProvider : AppWidgetProvider() {

    /** In the background, as it reads files. That also sets the alarm for the new day. */
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) =
        refreshLater(context)

    override fun onAppWidgetOptionsChanged(
        context: Context, manager: AppWidgetManager, id: Int, options: Bundle
    ) = refreshLater(context)

    override fun onDisabled(context: Context) = refreshLater(context)

    private fun refreshLater(context: Context) =
        context.sendBroadcast(Intent(context, WidgetReceiver::class.java))

    companion object {
        private const val ROW = 52

        /** Returns whether there are any such widgets. */
        fun drawAll(context: Context): Boolean {
            val ids = WidgetReceiver.idsOf(context, HabitWidgetProvider::class.java)
            if (ids.isEmpty()) return false
            val plan = WidgetReceiver.files(context).readPlan()
            val manager = AppWidgetManager.getInstance(context)
            for (id in ids) manager.updateAppWidget(id, draw(context, manager, id, plan))
            return true
        }

        private fun draw(context: Context, manager: AppWidgetManager, id: Int, plan: WidgetPlan): RemoteViews {
            val today = LocalDate.now()
            val views = RemoteViews(context.packageName, R.layout.habit_widget)
            views.removeAllViews(R.id.habit_rows)
            views.setOnClickPendingIntent(R.id.habit_root, WidgetReceiver.openApp(context))
            val done = plan.habits.count { today in it.done }
            val note = when {
                !plan.isKnown -> context.getString(R.string.habit_open)
                plan.habits.isEmpty() -> context.getString(R.string.habit_none)
                // Only how many, as nothing else may be seen while the app is locked.
                plan.hidden -> context.getString(R.string.habit_count, done, plan.habits.size)
                else -> null
            }
            views.setViewVisibility(R.id.habit_note, if (note == null) View.GONE else View.VISIBLE)
            views.setTextViewText(R.id.habit_note, note)
            views.setViewVisibility(R.id.habit_heading, View.GONE)
            if (note != null) return views

            val height = manager.getAppWidgetOptions(id)
                .getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 180).let { if (it > 0) it else 180 }
            val fontScale = context.resources.configuration.fontScale
            val row = maxOf(ROW, (28 * fontScale).toInt() + 14)
            val (hasHeading, room) = WidgetPlan.habitRoom(height, row, fontScale)
            views.setViewVisibility(R.id.habit_heading, if (hasHeading) View.VISIBLE else View.GONE)
            views.setTextViewText(
                R.id.habit_heading, context.getString(R.string.habit_heading, done, plan.habits.size)
            )
            val (count, more) = WidgetPlan.fit(plan.habits.size, room)
            for (habit in plan.habits.take(count)) {
                views.addView(R.id.habit_rows, row(context, habit, today))
            }
            if (more > 0) {
                views.addView(
                    R.id.habit_rows, RemoteViews(context.packageName, R.layout.habit_widget_more).apply {
                        setTextViewText(
                            R.id.habit_more,
                            context.resources.getQuantityString(R.plurals.habit_more, more, more)
                        )
                    }
                )
            }
            return views
        }

        private fun row(context: Context, habit: WidgetHabit, today: LocalDate): RemoteViews {
            val isDone = today in habit.done
            val views = RemoteViews(context.packageName, R.layout.habit_widget_row)
            val pixels = TypedValue.applyDimension(
                TypedValue.COMPLEX_UNIT_DIP, 34f, context.resources.displayMetrics
            ).toInt()
            val picture = FluentPictures.named(context, habit.picture, pixels)
            views.setImageViewBitmap(R.id.habit_picture, picture)
            views.setViewVisibility(R.id.habit_picture, if (picture == null) View.GONE else View.VISIBLE)
            views.setTextViewText(R.id.habit_emoji, habit.emoji)
            views.setViewVisibility(R.id.habit_emoji, if (picture == null) View.VISIBLE else View.GONE)
            views.setTextViewText(R.id.habit_title, habit.title)
            val colour = 0xFF000000.toInt() or habit.color
            // The colours are made for white words, so an empty ring would be hard to see at night.
            val atNight = if (isDone) colour else ColorUtils.blendARGB(colour, Color.WHITE, 0.5f)
            for ((ring, shown) in listOf(R.id.habit_ring to colour, R.id.habit_ring_night to atNight)) {
                views.setImageViewResource(
                    ring, if (isDone) R.drawable.habit_done else R.drawable.habit_ring
                )
                views.setInt(ring, "setColorFilter", shown)
            }
            views.setViewVisibility(R.id.habit_check, if (isDone) View.VISIBLE else View.GONE)
            views.setContentDescription(
                R.id.habit_row, context.getString(
                    if (isDone) R.string.habit_is_done else R.string.habit_is_open, habit.title
                )
            )
            views.setOnClickPendingIntent(R.id.habit_row, tick(context, habit.id, today, !isDone))
            return views
        }

        /** The address holds all of it, as Android does not tell intents apart by extras. */
        private fun tick(context: Context, habit: String, day: LocalDate, done: Boolean): PendingIntent =
            PendingIntent.getBroadcast(
                context, 0,
                Intent(context, WidgetReceiver::class.java)
                    .setAction(WidgetReceiver.ACTION_TICK)
                    .setData(Uri.fromParts("habit", "$habit/$day/$done", null))
                    .putExtra(WidgetReceiver.EXTRA_HABIT, habit)
                    .putExtra(WidgetReceiver.EXTRA_DAY, "$day")
                    .putExtra(WidgetReceiver.EXTRA_DONE, done)
                    .addFlags(Intent.FLAG_RECEIVER_FOREGROUND),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
    }
}
