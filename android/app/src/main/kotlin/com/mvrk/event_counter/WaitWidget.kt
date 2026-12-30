package com.mvrk.event_counter

import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import org.json.JSONObject
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit
import java.util.Locale

/** Offered by the phone once widget_wait_ready in values/widget_wait.xml is true. */
class WaitWidgetProvider : KindWidgetProvider()

/** The days until a great day: a chosen one, or the next. See wait_widget.dart for what the app sends. */
object WaitWidget : KindView() {
    override val choice = ChoiceList("great", R.string.widget_choose_great, R.string.widget_auto_great)

    override fun draw(at: WidgetPlace): RemoteViews {
        val id = at.choice.orEmpty().firstOrNull()
        val sent = if (id == null) at.board?.of("auto")?.json else at.chosen("great", id)
        // From the list to choose from, there is only the next time.
        val entry = (if (sent?.has("days") == true) WidgetBoard(sent).on(at.today) else sent)
            ?: return at.missing("great", id, R.string.widget_day_over)
        if (entry.optBoolean("over")) {
            return if (at.isLocked) at.lockedNote() else at.goneNote(R.string.widget_day_over)
        }
        val day = WaitDay.parse(entry) ?: return at.note(
            at.context.getString(R.string.wait_none), at.context.getString(R.string.wait_none_detail),
            "sparkles", tap = at.openPage("discover")
        )
        val count = day.on(at.today) ?: return if (at.isLocked) at.lockedNote() else at.openAppNote()
        val number = count.number ?: at.context.getString(
            if (count.isToday) R.string.wait_today else R.string.wait_now
        )
        if (at.isLocked) return at.lockedNote("$number ${count.unit}".trim())
        return draw(at, day, count, number)
    }

    private fun draw(at: WidgetPlace, day: WaitDay, count: WaitCount, number: String): RemoteViews {
        val (fit, scale) = fitText(at.fontScale, { WaitFit.of(at.width, at.height, it, day.title, number) }) {
            it.isWhole
        }
        // In sp, of which the phone makes more.
        val sp = scale / at.fontScale
        val views = at.views(if (fit.isWide) R.layout.widget_wait_wide else R.layout.widget_wait)
        at.setCard(views, WidgetPlace.OPAQUE or day.color)
        val picture = if (fit.picture > 0) at.picture(day.picture, fit.picture) else null
        views.setViewVisibility(R.id.wait_picture, if (picture == null) View.GONE else View.VISIBLE)
        if (picture != null) views.setImageViewBitmap(R.id.wait_picture, picture)
        views.setViewVisibility(R.id.wait_title, if (fit.titleLines > 0) View.VISIBLE else View.GONE)
        views.setTextViewText(R.id.wait_title, day.title)
        views.setInt(R.id.wait_title, "setMaxLines", fit.titleLines.coerceAtLeast(1))
        views.setTextViewTextSize(R.id.wait_title, TypedValue.COMPLEX_UNIT_SP, fit.title * sp)
        // Without a line of its own, the unit stands behind the number.
        val text = if (fit.hasUnit) number else "$number ${count.unit}".trim()
        views.setTextViewText(R.id.wait_number, text)
        views.setTextViewTextSize(
            R.id.wait_number, TypedValue.COMPLEX_UNIT_SP,
            minOf(fit.number, fit.numberRoom / (text.length * WaitFit.DIGIT) / scale) * sp
        )
        at.setLine(views, R.id.wait_unit, count.unit.takeIf { fit.hasUnit && it.isNotEmpty() }, 13f * sp, fit.numberRoom)
        val until = count.until?.let { at.context.getString(R.string.wait_until, it) }
        val expected = count.date?.takeIf { day.isExpected }?.let { at.context.getString(R.string.wait_expected, it) }
        // Not smaller only for that word.
        val date = until ?: expected?.takeIf {
            it.length * TextLines.LETTER * WaitFit.DATE * scale <= fit.words
        } ?: count.date
        at.setLine(views, R.id.wait_date, date.takeIf { fit.hasDate }, WaitFit.DATE * sp, fit.words)
        val time = if (count.unit.isEmpty()) number else "$number ${count.unit}"
        views.setContentDescription(
            R.id.widget_root, listOfNotNull(day.title, time, until ?: expected ?: count.date).joinToString(". ")
        )
        views.setOnClickPendingIntent(R.id.widget_root, at.openPage("great/${day.id}"))
        return views
    }
}

/** What the widget says on one day. [number] is null on the day itself and while it lasts. */
data class WaitCount(
    val number: String?, val unit: String, val isToday: Boolean,
    /** When it is, if that is not said by the [number]. */
    val date: String?,
    /** The last day, once it has begun and if it lasts for more than one. */
    val until: String? = null,
)

/** A great day from [start] to [end]. */
data class WaitDay(
    val start: LocalDate,
    val end: LocalDate,
    /** If only the year or the month is known: "2029", and "August 2029" in [period]. */
    val year: String? = null,
    val period: String? = null,
    /** Empty while the app is locked, as is all that follows. */
    val id: String = "",
    val title: String = "",
    val picture: String = "",
    val color: Int = WidgetPlan.DEFAULT_ACCENT,
    /** Whether the date was worked out, and not announced. */
    val isExpected: Boolean = false,
) {
    /** Null once it is over. */
    fun on(today: LocalDate): WaitCount? = when {
        today.isAfter(end) -> null
        year != null -> WaitCount(year, "", false, period)
        today.isBefore(start) -> {
            val days = ChronoUnit.DAYS.between(today, start)
            WaitCount("$days", if (days == 1L) "day" else "days", false, DATE.format(start))
        }
        else -> WaitCount(
            null, "", today == start, DATE.format(start),
            if (end.isAfter(today)) UNTIL.format(end) else null
        )
    }

    companion object {
        // The app is in English.
        private val DATE = DateTimeFormatter.ofPattern("d MMMM yyyy", Locale.ENGLISH)
        private val UNTIL = DateTimeFormatter.ofPattern("d MMMM", Locale.ENGLISH)

        /** Null if there is no day in [json]. */
        fun parse(json: JSONObject): WaitDay? {
            val start = WidgetPlan.dayOf(json.optString("d")) ?: return null
            return WaitDay(
                start = start,
                end = WidgetPlan.dayOf(json.optString("e")) ?: start,
                year = json.optString("y").ifEmpty { null },
                period = json.optString("w").ifEmpty { null },
                id = json.optString("i"),
                title = json.optString("t"),
                picture = json.optString("p"),
                color = json.optInt("c", WidgetPlan.DEFAULT_ACCENT),
                isExpected = json.optBoolean("x"),
            )
        }
    }
}

/** What fits in a widget of so many dp. All text is in sp, as large as it is with the scale it was asked for. */
data class WaitFit(
    val isWide: Boolean, val titleLines: Int, val title: Float,
    val number: Float, val numberRoom: Int, val hasUnit: Boolean, val hasDate: Boolean,
    /** 0 if there is no room for it. */
    val picture: Float,
    /** The room for the title and the date in dp. */
    val words: Int,
    /** Whether the whole title is there. */
    val isWhole: Boolean,
) {
    companion object {
        /** So wide is a bold one, for each sp. */
        const val DIGIT = 0.62f
        const val DATE = 12.5f
        private const val LINE = 1.4f
        private const val NUMBER_LINE = 1.2f

        fun of(width: Int, height: Int, fontScale: Float, title: String, number: String): WaitFit =
            if (width >= 220 && width >= height * 1.8f) wide(width, height, fontScale, title, number)
            else square(width, height, fontScale, title, number)

        private fun wide(width: Int, height: Int, scale: Float, title: String, number: String): WaitFit {
            val room = height - 16f
            val size = minOf(if (height >= 110) 40f else 34f, room / NUMBER_LINE / scale)
            // The unit needs as much at least.
            val count = maxOf(number.length * DIGIT * size, 4 * TextLines.LETTER * 13f).times(scale)
                .coerceAtMost(width - 47f)
            val picture = minOf(room, if (height >= 110) 64f else 48f)
            // The number, and then the name, before the picture.
            val hasPicture = width - 46 - count - picture - 14 >= 90 * scale
            val words = (width - 46 - count - if (hasPicture) picture + 14 else 0f).toInt().coerceAtLeast(1)
            val line = 16 * LINE * scale
            val lines = TextLines.count(title, 16f * scale, words)
            val titleLines = if (words < 60) 0 else minOf(lines, 2, (room / line).toInt())
            return WaitFit(
                true, titleLines, TextFit.words(title, 16f, words, scale), size,
                count.toInt() + 1, room >= size * NUMBER_LINE * scale + 13 * LINE * scale,
                titleLines > 0 && room >= titleLines * line + DATE * LINE * scale,
                if (hasPicture) picture else 0f, words, titleLines == lines
            )
        }

        private fun square(width: Int, height: Int, scale: Float, title: String, number: String): WaitFit {
            val words = width - 28
            val size = if (width >= 230 && height >= 230) 18f else 14f
            val line = size * LINE * scale
            var room = height - 28f
            fun take(needed: Float, least: Float): Boolean = (room - needed >= least).also { if (it) room -= needed }
            val small = 24 * NUMBER_LINE * scale
            var titleLines = if (width >= 90 && take(line + 4, small)) 1 else 0
            // Two lines for a long name are worth more than the date.
            val lines = TextLines.count(title, size * scale, words)
            if (titleLines == 1 && lines > 1 && take(line, small)) titleLines = 2
            val hasUnit = take(13 * LINE * scale, small)
            val hasDate = titleLines > 0 && take(DATE * LINE * scale + 3, 30 * NUMBER_LINE * scale)
            val largest = if (width >= 230 && height >= 230) 72f else 38f
            val figure = minOf(largest, room / NUMBER_LINE / scale)
            // It stands beside the number and its unit.
            val beside = room + if (hasUnit) 13 * LINE * scale else 0f
            val picture = minOf(beside, words - 6 - number.length * DIGIT * minOf(figure, 38f) * scale, words * 0.42f)
                .coerceAtMost(110f)
            val hasPicture = hasUnit && picture >= 26
            return WaitFit(
                false, titleLines, TextFit.words(title, size, words.coerceAtLeast(1), scale), figure,
                (words - if (hasPicture) picture + 4 else 0f).toInt().coerceAtLeast(1), hasUnit, hasDate,
                if (hasPicture) picture else 0f, words, titleLines == lines
            )
        }
    }
}

/** How many lines a text needs, worked out without the phone. */
object TextLines {
    /** As in [TextFit], for each dp of its size. */
    const val LETTER = 0.57f

    /** Of [text] that is [size] dp high, in [room] dp. Words stay whole if they can. */
    fun count(text: String, size: Float, room: Int): Int {
        val most = (room / (size * LETTER)).toInt().coerceAtLeast(1)
        var lines = 1
        var used = 0
        for (word in text.split(" ")) {
            val needed = if (used == 0) word.length else used + 1 + word.length
            if (needed <= most) {
                used = needed
                continue
            }
            if (used > 0) lines++
            // One that is too long for a line is broken.
            lines += (word.length - 1).coerceAtLeast(0) / most
            used = if (word.isEmpty()) 0 else (word.length - 1) % most + 1
        }
        return lines
    }
}
