package com.mvrk.event_counter

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import androidx.core.graphics.ColorUtils
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Locale

/** Draws what is coming up in the widget for events, below or beside its card. */
class ComingUpViews(private val context: Context, private val plan: WidgetPlan) {
    private val today = LocalDate.now()

    /** For a widget of [width] dp. [onCard] is the event on the [card] with its day, which the list leaves out. */
    fun draw(
        layout: EventLayout, width: Int, card: RemoteViews?, onCard: Pair<String, LocalDate?>?, isChosen: Boolean,
    ): RemoteViews {
        val views = RemoteViews(
            context.packageName,
            if (layout.place == EventLayout.Place.BESIDE) R.layout.event_list_beside
            else R.layout.event_list_widget
        )
        // Or they would be added to those of the last time.
        views.removeAllViews(R.id.list_card)
        views.removeAllViews(R.id.list_rows)
        views.setViewVisibility(R.id.list_card, if (card == null) View.GONE else View.VISIBLE)
        if (card != null) views.addView(R.id.list_card, card)
        val rows = ComingUp.rows(plan, today, layout.rows, onCard.takeIf { card != null }, isChosen)
        // For the words of a small row, between its tile and the number.
        val room = (if (layout.place == EventLayout.Place.BESIDE) EventLayout.besideWidth(width) else width) - 112
        rows.forEachIndexed { i, row -> views.addView(R.id.list_rows, draw(row, i > 0, layout.isCompact, room)) }
        views.setViewVisibility(R.id.list_empty, if (rows.isEmpty()) View.VISIBLE else View.GONE)
        views.setOnClickPendingIntent(R.id.list_root, WidgetReceiver.openApp(context))
        return views
    }

    private fun draw(row: ComingRow, hasLine: Boolean, isCompact: Boolean, room: Int): RemoteViews {
        val entry = row.entry
        val views = RemoteViews(
            context.packageName, if (isCompact) R.layout.event_list_row_small else R.layout.event_list_row
        )
        val picture = FluentPictures.named(context, if (plan.hidden) "locked" else entry.picture, pixels(30))
        views.setViewVisibility(R.id.row_line, if (hasLine) View.VISIBLE else View.GONE)
        views.setViewVisibility(R.id.row_picture, if (picture == null) View.GONE else View.VISIBLE)
        if (picture != null) views.setImageViewBitmap(R.id.row_picture, picture)
        // As the phone writes it, if there is no picture.
        views.setViewVisibility(R.id.row_emoji, if (picture == null) View.VISIBLE else View.GONE)
        views.setTextViewText(R.id.row_emoji, entry.emoji)

        val colour = 0xFF000000.toInt() or entry.color
        // On the dark card, it has to be lighter to be read.
        val atNight = ColorUtils.blendARGB(colour, Color.WHITE, 0.55f)
        for ((tile, shown) in listOf(R.id.row_tile to colour, R.id.row_tile_night to atNight)) {
            views.setInt(tile, "setColorFilter", shown)
            views.setInt(tile, "setImageAlpha", 42)
        }

        val title = entry.title.ifEmpty {
            context.getString(
                if (entry.isReminder) R.string.care_hidden
                else if (entry.isMilestone) R.string.list_hidden_milestone
                else R.string.live_rest_hidden
            )
        }
        views.setTextViewText(R.id.row_title, title)
        val date = row.day.format(if (row.hasYear) DAY_AND_YEAR else DAY)
        val fontScale = context.resources.configuration.fontScale
        val medalSize = if (entry.isMilestone) 19 else 0
        val detail = row.detail(date, isCompact, room - medalSize, 12 * fontScale)
        val medal = if (entry.isMilestone && detail != null) FluentPictures.named(context, "sports_medal", pixels(16)) else null
        views.setViewVisibility(R.id.row_medal, if (medal == null) View.GONE else View.VISIBLE)
        if (medal != null) views.setImageViewBitmap(R.id.row_medal, medal)
        views.setViewVisibility(R.id.row_detail, if (detail == null) View.GONE else View.VISIBLE)
        views.setTextViewText(R.id.row_detail, detail)

        views.setViewVisibility(R.id.row_count, if (row.isToday) View.GONE else View.VISIBLE)
        views.setViewVisibility(R.id.row_today, if (row.isToday) View.VISIBLE else View.GONE)
        views.setInt(R.id.row_today_ground, "setColorFilter", colour)
        for ((number, shown) in listOf(R.id.row_number to colour, R.id.row_number_night to atNight)) {
            views.setTextViewText(number, "${row.number}")
            views.setTextColor(number, shown)
        }
        views.setTextViewText(R.id.row_unit, row.unit)
        val count = if (row.isToday) context.getString(R.string.live_today) else "${row.number} ${row.unit}"
        views.setContentDescription(R.id.row_root, listOf(title, entry.about, date, count).filter { it.isNotEmpty() }.joinToString(", "))
        views.setOnClickPendingIntent(R.id.row_root, open(entry))
        return views
    }

    private fun pixels(dp: Int) = TypedValue.applyDimension(
        TypedValue.COMPLEX_UNIT_DIP, dp.toFloat(), context.resources.displayMetrics
    ).toInt()

    /** The action holds the entry, as Android does not tell intents apart by extras. */
    private fun open(entry: ComingEntry): PendingIntent = PendingIntent.getActivity(
        context, 0,
        Intent(context, AppActivity::class.java)
            .setAction("com.mvrk.event_counter.OPEN_ROW:${entry.id}")
            .apply {
                if (entry.isReminder) {
                    putExtra(CareNotifications.EXTRA_TASK, entry.id.removePrefix(ComingEntry.REMINDER))
                } else putExtra(EventCounterWidgetProvider.EXTRA_EVENT, entry.id)
            }
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
    )

    private companion object {
        val DAY: DateTimeFormatter = DateTimeFormatter.ofPattern("EEE d MMM", Locale.ENGLISH)
        val DAY_AND_YEAR: DateTimeFormatter = DateTimeFormatter.ofPattern("EEE d MMM y", Locale.ENGLISH)
    }
}
