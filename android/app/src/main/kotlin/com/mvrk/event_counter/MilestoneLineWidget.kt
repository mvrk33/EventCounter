package com.mvrk.event_counter

import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit
import java.util.Locale

/** Offered by the phone once widget_line_ready in values/widget_line.xml is true. */
class MilestoneLineWidgetProvider : KindWidgetProvider()

/** The milestones of one event: reached, next and later. See line_widget.dart for what the app sends. */
object MilestoneLineWidget : KindView() {
    override val choice = ChoiceList("event", R.string.widget_choose_event, R.string.line_auto)

    override fun draw(at: WidgetPlace): RemoteViews {
        val chosen = at.choice?.firstOrNull()
        val words = at.context.resources
        val days = at.board?.of(chosen ?: "auto")
        if (days == null) {
            // Chosen while the app did not run. Only the app knows the milestones.
            val event = chosen?.let { WidgetEvent.parse(at.chosen("event", it)) }
            if (event == null || at.isLocked) return at.missing("event", chosen, R.string.widget_event_gone)
            return at.note(
                event.title, words.getString(R.string.line_open), number = event.on(at.today).text,
                color = at.colorOf(event)
            )
        }
        val line = days.on(at.today) ?: return if (at.isLocked) at.lockedNote() else at.openAppNote()
        val event = WidgetEvent.parse(at.board.json.optJSONObject("events")?.optJSONObject(line.optString("e")))
        if (at.isLocked) return at.lockedNote(event?.on(at.today)?.text)
        event ?: return at.note(
            words.getString(R.string.line_none), words.getString(R.string.line_none_detail), "sports_medal",
            tap = at.newEvent()
        )
        val color = at.colorOf(event)
        val stops = LineStop.all(line)
        if (stops.isEmpty()) {
            return at.note(
                event.title, words.getString(R.string.line_not_yet), number = event.on(at.today).text,
                color = color, tap = at.open(event)
            )
        }

        val (fit, scale) = fitText(at.fontScale, { LineFit.of(at.width, at.height, it) }) { it.hasHeading }
        // In sp, of which the phone makes more.
        val sp = scale / at.fontScale
        val passed = ChronoUnit.DAYS.between(event.first, at.today).toInt()
        val count = words.getQuantityString(R.plurals.line_days, passed, passed)
        val views = at.views(R.layout.widget_line)
        at.setCard(views, color)
        views.setViewVisibility(R.id.line_heading, if (fit.hasHeading) View.VISIBLE else View.GONE)
        views.setViewPadding(R.id.line_heading, at.pixels(4f), 0, at.pixels(4f), at.pixels(fit.space))
        val day = if (event.isCalm) count else words.getString(R.string.line_day, passed)
        // Large, it says the same.
        val hasDay = at.width >= 220 * scale && !fit.hasNumber
        at.setLine(views, R.id.line_day, day.takeIf { hasDay }, 13f * sp, at.width / 3)
        at.setName(views, R.id.line_name, event.title, 14.5f, at.width - 28 - if (hasDay) at.width / 3 else 0, scale)
        at.setLine(views, R.id.line_number, count.takeIf { fit.hasNumber }, 36f * sp)

        val shown = LineStop.window(stops, at.today, fit.points)
        val next = shown.indexOfFirst { !it.day.isBefore(at.today) }
        views.setImageViewBitmap(
            R.id.line_points,
            WidgetArt.points(
                at.context, at.width - 28,
                LinePoint.spread(shown.size, reached = if (next < 0) shown.size else next), color,
                // Nobody gets one for a death or a hard time.
                if (event.isCalm) null else at.picture("sports_medal", 22f)
            )
        )
        // Or they would be added to those of the last time.
        views.removeAllViews(R.id.line_cells)
        val room = (at.width - 28) / shown.size - 4
        shown.forEachIndexed { i, stop ->
            val cell = at.views(R.layout.widget_line_cell)
            val below = stop.below(at.today, isNext = i == next)
            at.setLine(cell, R.id.line_label, stop.label.takeIf { fit.hasLabels }, 12f * sp, room)
            at.setLine(cell, R.id.line_when, below.takeIf { fit.hasDates }, 11f * sp, room)
            cell.setContentDescription(R.id.line_cell, "${stop.label}, $below")
            cell.setOnClickPendingIntent(R.id.line_cell, at.openEvent("${event.id}#milestone:${stop.label}"))
            views.addView(R.id.line_cells, cell)
        }
        views.setContentDescription(R.id.widget_root, "${event.title}, $count")
        views.setOnClickPendingIntent(R.id.widget_root, at.open(event))
        return views
    }
}

/** A milestone, such as "1000 days". */
data class LineStop(val label: String, val day: LocalDate) {
    /** What stands below it: "in 3 days" for the next one, "7 Apr", or "2025" if it is in another year. */
    fun below(today: LocalDate, isNext: Boolean): String {
        val left = ChronoUnit.DAYS.between(today, day)
        return when {
            left == 0L -> "today"
            isNext -> if (left == 1L) "in 1 day" else "in $left days"
            day.year == today.year -> day.format(DAY)
            else -> "${day.year}"
        }
    }

    companion object {
        private val DAY: DateTimeFormatter = DateTimeFormatter.ofPattern("d MMM", Locale.ENGLISH)

        fun all(line: org.json.JSONObject): List<LineStop> {
            val all = line.optJSONArray("m") ?: return emptyList()
            return (0 until all.length()).mapNotNull(all::optJSONObject).mapNotNull {
                LineStop(it.optString("l"), WidgetPlan.dayOf(it.optString("d")) ?: return@mapNotNull null)
            }
        }

        /**
         * [count] of [stops]: always the next one, up to two that were reached before it, and later ones.
         * With room for two, the last one that was reached.
         */
        fun window(stops: List<LineStop>, today: LocalDate, count: Int): List<LineStop> {
            val next = stops.indexOfFirst { !it.day.isBefore(today) }.let { if (it < 0) stops.size - 1 else it }
            val before = minOf(next, count / 2, 2)
            val from = minOf(next - before, maxOf(0, stops.size - count)).coerceAtLeast(0)
            return stops.drop(from).take(count)
        }
    }
}

/** What fits in a widget of so many dp, beside the line: that and [points] on it are always there. */
data class LineFit(
    val points: Int, val hasLabels: Boolean, val hasHeading: Boolean, val hasDates: Boolean, val hasNumber: Boolean,
    /** Below the heading. */
    val space: Float,
) {
    companion object {
        private const val LINE = 1.4f

        /** For "1000 days" below a point. */
        private const val CELL = 72

        fun of(width: Int, height: Int, fontScale: Float): LineFit {
            var room = height - 24 - WidgetArt.POINTS
            fun line(size: Float, space: Float, needed: Boolean = true): Boolean {
                val left = room - size * LINE * fontScale - space
                if (!needed || left < 0) return false
                room = left
                return true
            }
            val hasLabels = line(12f, 4f)
            val hasHeading = line(14.5f, 0f, hasLabels)
            val hasDates = line(11f, 0f, hasHeading)
            val hasNumber = line(36f, 8f, hasDates)
            return LineFit(
                ((width - 28) / (CELL * fontScale)).toInt().coerceIn(1, 6),
                hasLabels, hasHeading, hasDates, hasNumber, if (hasHeading) minOf(room / 2, 12f) else 0f
            )
        }
    }
}
