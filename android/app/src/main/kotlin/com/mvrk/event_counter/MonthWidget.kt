package com.mvrk.event_counter

import android.graphics.Bitmap
import android.graphics.Paint
import android.graphics.Typeface
import android.text.SpannableString
import android.text.style.StyleSpan
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.YearMonth
import java.time.format.DateTimeFormatter
import java.time.temporal.TemporalAdjusters
import java.util.Locale

/** Offered by the phone once widget_month_ready in values/widget_month.xml is true. */
class MonthWidgetProvider : KindWidgetProvider()

/** This month with the user's days in it. See month_widget.dart for what the app sends. */
object MonthWidget : KindView() {
    // The app is in English.
    private val NAME = DateTimeFormatter.ofPattern("MMMM yyyy", Locale.ENGLISH)
    private val MONTH = DateTimeFormatter.ofPattern("MMMM", Locale.ENGLISH)
    private val DAY = DateTimeFormatter.ofPattern("d MMMM", Locale.ENGLISH)
    private val ROW = DateTimeFormatter.ofPattern("EEE d MMM", Locale.ENGLISH)

    /** Can be seen on the light card and on the dark one. */
    private const val RING = 0xFF8A817A.toInt()

    /** Hardly seen on the light card. On the dark one it is the edge of a dark mark. */
    private const val EDGE = 0x59FFFFFF

    override fun draw(at: WidgetPlace): RemoteViews {
        if (at.board == null && !at.plan.isKnown || at.board != null && at.board.on(at.today) == null) {
            return at.openAppNote()
        }
        val events = MonthDays.events(at.board, at.plan)
        val weeks = MonthDays.weeks(YearMonth.from(at.today))
        val (month, monthScale) = fitText(at.fontScale, { MonthFit.of(at.width, at.height, it, weeks.size) }) { it.hasGrid }
        // Today alone has room for larger text again.
        val scale = if (month.hasGrid) monthScale else at.fontScale
        val fit = if (month.hasGrid) month else MonthFit.of(at.width, at.height, scale, weeks.size)
        // Some of what comes next can be in the month after.
        val marks = MonthDays.marks(events, weeks.first().first(), maxOf(weeks.last().last(), at.today.plusDays(AHEAD)))
        val next = marks.keys.filter { !it.isBefore(at.today) }.minOrNull()
        val nextText = next?.let {
            at.context.getString(
                R.string.month_next, if (it == at.today) at.context.getString(R.string.month_next_today) else DAY.format(it)
            )
        }
        val views = at.views(if (fit.hasGrid) R.layout.widget_month else R.layout.widget_month_small)
        views.setTextViewText(R.id.month_name, NAME.format(at.today))
        views.setContentDescription(
            R.id.widget_root,
            listOfNotNull(
                at.context.getString(R.string.month_spoken, NAME.format(at.today), DAY.format(at.today)), nextText
            ).joinToString(". ")
        )
        views.setOnClickPendingIntent(R.id.widget_root, at.openApp())
        // In sp, of which the phone makes more.
        val sp = scale / at.fontScale
        if (!fit.hasGrid) {
            at.setLine(views, R.id.month_name, MONTH.format(at.today).takeIf { fit.hasName }, 13f, at.width - 16)
            views.setTextViewText(R.id.month_today, "${at.today.dayOfMonth}")
            views.setTextViewTextSize(R.id.month_today, TypedValue.COMPLEX_UNIT_SP, fit.number / at.fontScale)
            at.setLine(views, R.id.month_next, nextText.takeIf { fit.hasNext }, 12f, at.width - 16)
            return views
        }
        views.setTextViewTextSize(R.id.month_name, TypedValue.COMPLEX_UNIT_SP, MonthFit.NAME * sp)
        // Or they would be added to those of the last time.
        listOf(R.id.month_letters, R.id.month_weeks, R.id.month_list).forEach(views::removeAllViews)
        views.addView(R.id.month_letters, letters(at, sp))
        val thisMonth = YearMonth.from(at.today)
        // Each once, however many days have it: the home screen keeps it once as well.
        val pictures = mutableMapOf<Pair<Int?, Boolean>, Bitmap>()
        for (week in weeks) {
            val row = at.views(R.layout.widget_month_week)
            for (day in week) {
                val own = marks[day].orEmpty()
                val cell = at.views(
                    if (own.isNotEmpty() || YearMonth.from(day) == thisMonth) R.layout.widget_month_day
                    else R.layout.widget_month_other
                )
                val isToday = day == at.today
                val number = SpannableString("${day.dayOfMonth}")
                if (own.isNotEmpty() || isToday) number.setSpan(StyleSpan(Typeface.BOLD), 0, number.length, 0)
                cell.setTextViewText(R.id.month_number, number)
                cell.setTextViewTextSize(R.id.month_number, TypedValue.COMPLEX_UNIT_SP, fit.digits * sp)
                if (own.isNotEmpty() || isToday) {
                    val color = own.firstOrNull()?.let(at::colorOf)
                    cell.setImageViewBitmap(
                        R.id.month_mark, pictures.getOrPut(color to isToday) { mark(at, fit.mark, color, isToday) }
                    )
                    cell.setViewVisibility(R.id.month_mark, View.VISIBLE)
                }
                if (own.isNotEmpty()) {
                    cell.setTextColor(R.id.month_number, -1)
                    cell.setContentDescription(R.id.month_day, spoken(at, day, own))
                    if (!at.isLocked) cell.setOnClickPendingIntent(R.id.month_day, at.open(own.first()))
                }
                row.addView(R.id.month_week, cell)
            }
            views.addView(R.id.month_weeks, row)
        }
        // They are only a name with a day, which the lock takes away.
        val rows = if (at.isLocked) emptyList() else marks.toSortedMap().filterKeys { !it.isBefore(at.today) }
            .flatMap { (day, all) -> all.map { day to it } }.distinctBy { it.second.id }.take(fit.rows)
        for ((day, event) in rows) views.addView(R.id.month_list, row(at, day, event, sp))
        return views
    }

    private fun letters(at: WidgetPlace, sp: Float) = at.views(R.layout.widget_month_names).also { row ->
        for (letter in "MTWTFSS") {
            row.addView(R.id.month_week, at.views(R.layout.widget_month_letter).apply {
                setTextViewText(R.id.month_letter, "$letter")
                setTextViewTextSize(R.id.month_letter, TypedValue.COMPLEX_UNIT_SP, MonthFit.LETTER * sp)
            })
        }
    }

    private fun row(at: WidgetPlace, day: LocalDate, event: WidgetEvent, sp: Float): RemoteViews {
        val row = at.views(R.layout.widget_month_row)
        row.setImageViewBitmap(R.id.month_row_mark, mark(at, 12f, at.colorOf(event), false))
        val date = if (day == at.today) at.context.getString(R.string.wait_today) else ROW.format(day)
        row.setTextViewText(R.id.month_row_title, event.title)
        row.setTextViewTextSize(R.id.month_row_title, TypedValue.COMPLEX_UNIT_SP, MonthFit.ROW * sp)
        row.setTextViewText(R.id.month_row_date, date)
        row.setTextViewTextSize(R.id.month_row_date, TypedValue.COMPLEX_UNIT_SP, 12.5f * sp)
        row.setContentDescription(R.id.month_row, "${event.title}, $date")
        row.setOnClickPendingIntent(R.id.month_row, at.open(event))
        return row
    }

    private fun spoken(at: WidgetPlace, day: LocalDate, events: List<WidgetEvent>) =
        "${DAY.format(day)}: " + if (at.isLocked) at.context.getString(R.string.month_marked)
            else events.joinToString { it.title }

    /** Filled if the day is one of the user's, with a ring around today. */
    private fun mark(at: WidgetPlace, size: Float, color: Int?, isToday: Boolean): Bitmap =
        WidgetArt.bitmap(at.context, size, size) {
            val middle = size / 2
            fun ring(radius: Float, color: Int, width: Float) = drawCircle(
                middle, middle, radius - width / 2, WidgetArt.paint(color).apply {
                    style = Paint.Style.STROKE
                    strokeWidth = width
                }
            )
            val radius = if (isToday) middle - 3 else middle
            if (color != null) {
                drawCircle(middle, middle, radius, WidgetArt.paint(color))
                ring(radius, EDGE, 1f)
            }
            if (isToday) ring(middle, RING, 1.6f)
        }

    /** So many days the list below the month looks ahead at least. */
    private const val AHEAD = 60L
}

/** The days of a month, and which of them are the user's. */
object MonthDays {
    /** The weeks of [month] from Monday to Sunday, with the days before and after that fill them. */
    fun weeks(month: YearMonth): List<List<LocalDate>> {
        val first = month.atDay(1).with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY))
        val last = month.atEndOfMonth().with(TemporalAdjusters.nextOrSame(DayOfWeek.SUNDAY))
        return generateSequence(first) { it.plusDays(1) }.takeWhile { !it.isAfter(last) }.toList().chunked(7)
    }

    /**
     * Those of the [board], with what was added in a widget since the app has run, or only those of the
     * [plan] if there is no board yet.
     */
    fun events(board: WidgetBoard?, plan: WidgetPlan): List<WidgetEvent> {
        val sent = board?.json?.optJSONArray("marks")?.let(WidgetEvent::all)
        val known = sent.orEmpty().map { it.id }.toSet()
        return sent.orEmpty() + plan.rows
            .filter { it.id !in known && (sent == null || it.order == Int.MAX_VALUE) }
            // Nobody counts the days since a death to a round number.
            .filter { it.isMilestone || it.id == it.event }
            .map {
                if (plan.hidden) WidgetEvent(it.id, it.first, it.repeats)
                else WidgetEvent(
                    it.id, it.first, it.repeats, color = it.color,
                    title = if (it.isMilestone && it.about.isNotEmpty()) "${it.about}: ${it.title}" else it.title
                )
            }
    }

    /** On which days from [from] to [to] there are some of [events], also those that come back. */
    fun marks(events: List<WidgetEvent>, from: LocalDate, to: LocalDate): Map<LocalDate, List<WidgetEvent>> {
        val found = mutableMapOf<LocalDate, MutableList<WidgetEvent>>()
        for (event in events) {
            var day = WidgetSchedule.nextDay(event.first, event.repeats, from)
            while (!day.isBefore(from) && !day.isAfter(to)) {
                found.getOrPut(day) { mutableListOf() }.add(event)
                // The same day again if it does not come back.
                val next = WidgetSchedule.nextDay(event.first, event.repeats, day.plusDays(1))
                if (!next.isAfter(day)) break
                day = next
            }
        }
        return found
    }
}

/** What fits in a widget of so many dp: the month, or only today. */
data class MonthFit(
    val hasGrid: Boolean,
    /** How large the numbers of the days are, in sp of the scale it was asked for, and their marks in dp. */
    val digits: Float = 0f, val mark: Float = 0f,
    /** How many of the next days have a line below the month. */
    val rows: Int = 0,
    /** Without the month: today in dp, and what else there is room for. */
    val number: Float = 0f, val hasName: Boolean = false, val hasNext: Boolean = false,
) {
    companion object {
        const val NAME = 15f
        const val LETTER = 11.5f
        const val ROW = 14f
        private const val LINE = 1.4f

        fun of(width: Int, height: Int, fontScale: Float, weeks: Int): MonthFit {
            val cell = (width - 24) / 7f
            val room = height - 24 - 4 - (NAME + LETTER) * LINE * fontScale
            for (digits in listOf(13f, 11.5f, 10f)) {
                val size = digits * fontScale
                // Two of them side by side, each a bit more than half as wide as it is high.
                if (cell < size * 1.4f || room / weeks < size * 1.35f) continue
                val row = maxOf(48f, ROW * LINE * fontScale + 8)
                val month = weeks * maxOf(26f, size * 1.9f)
                val rows = if (width < 200) 0 else ((room - month) / row).toInt().coerceIn(0, 6)
                val high = (room - rows * row) / weeks
                return MonthFit(true, digits, minOf(high - 1, cell - 1, maxOf(24f, size * 1.9f)), rows)
            }
            val left = height - 16f
            val name = 13 * LINE * fontScale
            val next = 12 * LINE * fontScale
            val hasName = width >= 70 && left >= name + 26
            val hasNext = hasName && width >= 90 && left >= name + next + 28
            val number = left - (if (hasName) name else 0f) - if (hasNext) next else 0f
            return MonthFit(
                false, number = minOf(number / 1.2f, (width - 16) / 1.25f, 56f).coerceAtLeast(12f),
                hasName = hasName, hasNext = hasNext
            )
        }
    }
}
