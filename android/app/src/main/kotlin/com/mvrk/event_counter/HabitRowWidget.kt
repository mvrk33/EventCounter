package com.mvrk.event_counter

import android.graphics.Bitmap
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import java.time.LocalDate

/** Offered by the phone once widget_row_ready in values/widget_row.xml is true. */
class HabitRowWidgetProvider : KindWidgetProvider()

/**
 * The habits of today as circles, in one slim row or in some if there is room. What the app sends for the
 * larger widget with habits is enough, and a tap does the same as there, see [WidgetReceiver].
 */
object HabitRowWidget : KindView() {
    private const val GREEN = 0xFF0F7A55.toInt()

    /** Of a habit that is not done yet, on the coloured card. */
    private const val OPEN = 0x2EFFFFFF

    override fun draw(at: WidgetPlace): RemoteViews {
        val habits = at.plan.habits
        val words = at.context
        if (!at.plan.isKnown) return at.openAppNote()
        val done = habits.count { at.today in it.done }
        if (at.isLocked) {
            return at.lockedNote(
                if (habits.isEmpty()) null else words.getString(R.string.row_count, done, habits.size),
                at.openPage("habits")
            )
        }
        if (habits.isEmpty()) {
            return at.note(words.getString(R.string.habit_none), picture = "sparkles", tap = at.openPage("habits"))
        }
        val count = if (done == habits.size) words.getString(R.string.row_all_done)
            else words.getString(R.string.row_count, done, habits.size)
        val spoken = words.getString(R.string.habit_heading, done, habits.size)
        val fit = HabitRowFit.of(at.width, at.height, at.fontScale, habits.size, count.length)
        val views = at.views(R.layout.widget_row)
        at.setCard(views)
        views.setContentDescription(R.id.widget_root, spoken)
        views.setOnClickPendingIntent(R.id.widget_root, at.openPage("habits"))
        at.setLine(views, R.id.row_heading, spoken.takeIf { fit.hasHeading }, 15f, at.width - 32)
        at.setLine(views, R.id.row_count, count.takeIf { fit.hasCount }, 15f, fit.count)
        // Or they would be added to those of the last time.
        views.removeAllViews(R.id.row_lines)
        val shown = HabitRowFit.choose(habits, fit.shown, at.today, System.currentTimeMillis())
        val more = habits.size - shown.size
        val hasMore = more > 0 && shown.size < fit.lines * fit.columns
        val cells = shown.map { cell(at, fit, it) } + if (hasMore) listOf(more(at, fit, more)) else emptyList()
        for (line in cells.chunked(fit.columns)) {
            val row = at.views(R.layout.widget_row_line)
            row.removeAllViews(R.id.row_line)
            line.forEach { row.addView(R.id.row_line, it) }
            views.addView(R.id.row_lines, row)
        }
        return views
    }

    private fun cell(at: WidgetPlace, fit: HabitRowFit, habit: WidgetHabit): RemoteViews {
        val isDone = at.today in habit.done
        val picture = if (isDone) null else at.picture(habit.picture, fit.circle * 0.57f)
        val views = cell(at, fit, circle(at, fit.circle, isDone, picture))
        // As the phone writes it, if there is no picture.
        views.setTextViewText(R.id.row_sign, if (isDone || picture != null) "" else habit.emoji)
        views.setTextViewTextSize(R.id.row_sign, TypedValue.COMPLEX_UNIT_DIP, fit.circle * 0.48f)
        views.setTextViewText(R.id.row_name, habit.title)
        views.setContentDescription(
            R.id.row_cell, at.context.getString(if (isDone) R.string.habit_is_done else R.string.habit_is_open, habit.title)
        )
        views.setOnClickPendingIntent(
            R.id.row_cell, HabitWidgetProvider.tick(at.context, habit.id, at.today, !isDone)
        )
        return views
    }

    /** In the last place, if there are others. It opens all of them. */
    private fun more(at: WidgetPlace, fit: HabitRowFit, count: Int): RemoteViews {
        val views = cell(at, fit, circle(at, fit.circle, false, null))
        val text = at.context.getString(R.string.row_more, count)
        views.setTextViewText(R.id.row_sign, text)
        views.setTextViewTextSize(
            R.id.row_sign, TypedValue.COMPLEX_UNIT_DIP, minOf(15f, fit.circle * 0.8f / (text.length * 0.6f))
        )
        views.setTextViewText(R.id.row_name, "")
        views.setContentDescription(
            R.id.row_cell, at.context.resources.getQuantityString(R.plurals.habit_more, count, count)
        )
        views.setOnClickPendingIntent(R.id.row_cell, at.openPage("habits"))
        return views
    }

    private fun cell(at: WidgetPlace, fit: HabitRowFit, circle: Bitmap) = at.views(R.layout.widget_row_cell).apply {
        setImageViewBitmap(R.id.row_circle, circle)
        val side = at.pixels((fit.pitch - fit.circle) / 2)
        setViewPadding(R.id.row_circle, side, 0, side, 0)
        setViewVisibility(R.id.row_name, if (fit.hasNames) View.VISIBLE else View.GONE)
    }

    private fun circle(at: WidgetPlace, size: Float, isDone: Boolean, picture: Bitmap?): Bitmap =
        WidgetArt.bitmap(at.context, size, size) {
            val middle = size / 2
            drawCircle(middle, middle, middle, WidgetArt.paint(if (isDone) -1 else OPEN))
            if (isDone) {
                val unit = size / 42
                drawPath(Path().apply {
                    moveTo(middle - 6.5f * unit, middle + 0.5f * unit)
                    lineTo(middle - 2 * unit, middle + 5 * unit)
                    lineTo(middle + 7 * unit, middle - 4.5f * unit)
                }, WidgetArt.paint(GREEN).apply {
                    style = Paint.Style.STROKE
                    strokeWidth = 2.2f * unit
                    strokeCap = Paint.Cap.ROUND
                    strokeJoin = Paint.Join.ROUND
                })
            } else if (picture != null) {
                val half = size * 0.285f
                drawBitmap(
                    picture, null, RectF(middle - half, middle - half, middle + half, middle + half),
                    Paint(Paint.FILTER_BITMAP_FLAG)
                )
            }
        }
}

/**
 * How the habits stand in a widget of so many dp: [lines] of [columns] circles, [pitch] dp from one to the
 * next. [shown] of them have a place, and if that is not all, one more place says how many there are.
 */
data class HabitRowFit(
    val lines: Int, val columns: Int, val pitch: Float, val circle: Float, val shown: Int,
    val hasHeading: Boolean, val hasNames: Boolean,
    /** "2 of 5" at the end of a single line, and its room. */
    val hasCount: Boolean, val count: Int,
) {
    companion object {
        /** What a finger needs. */
        private const val TOUCH = 48f
        private const val EDGES = 20
        private const val MOST = 40

        /** [letters] is how long the count is. */
        fun of(width: Int, height: Int, fontScale: Float, habits: Int, letters: Int): HabitRowFit {
            val inner = width - EDGES
            val heading = 12 + 15 * 1.4f * fontScale
            if (height - heading < 2 * TOUCH || inner < 2 * TOUCH) return single(inner, height, fontScale, habits, letters)
            // A few in a large widget are larger, and have names.
            val name = 4 + 12 * 1.3f * fontScale
            val room = height - heading - 6
            for (pitch in listOf(76f, 64f)) {
                val columns = (inner / pitch).toInt()
                val high = TOUCH + 6 + name
                val lines = (room / high).toInt()
                if (columns * lines < habits || pitch < 60 * fontScale) continue
                val needed = (habits + columns - 1) / columns
                return HabitRowFit(
                    needed, columns, inner.toFloat() / columns, minOf(56f, room / needed - name - 6), habits,
                    hasHeading = true, hasNames = true, hasCount = false, count = 0
                )
            }
            val columns = (inner / TOUCH).toInt()
            val most = (room / TOUCH).toInt()
            val places = minOf(columns * most, MOST)
            val lines = minOf(most, (minOf(habits, places) + columns - 1) / columns)
            return HabitRowFit(
                lines, columns, inner.toFloat() / columns, 42f, shown(habits, places),
                hasHeading = true, hasNames = false, hasCount = false, count = 0
            )
        }

        private fun single(inner: Int, height: Int, fontScale: Float, habits: Int, letters: Int): HabitRowFit {
            // As large as the user wants it, but never more than a third.
            val count = minOf(letters * 0.6f * 15 * fontScale, inner / 3f)
            val beside = ((inner - count - 10) / TOUCH).toInt()
            val alone = (inner / TOUCH).toInt().coerceAtLeast(1)
            val hasCount = beside >= minOf(habits, 3)
            val places = if (hasCount) beside else alone
            val room = if (hasCount) inner - count - 10 else inner.toFloat()
            val columns = minOf(habits, places)
            val pitch = if (hasCount) minOf(room / columns, 54f) else room / columns
            return HabitRowFit(
                1, columns, pitch, minOf(if (columns == 1) 56f else 42f, height - 10f, pitch - 6), shown(habits, places),
                hasHeading = false, hasNames = false, hasCount = hasCount, count = count.toInt() + 1
            )
        }

        /**
         * The [count] of [habits] that have a place, in their order. Without room for all, those that are done
         * give theirs to others, but not at once: nothing may move below the finger.
         */
        fun choose(habits: List<WidgetHabit>, count: Int, today: LocalDate, now: Long): List<WidgetHabit> {
            fun isSettled(habit: WidgetHabit) =
                today in habit.done && now - (habit.log[today] ?: 0) !in 0 until JUST_NOW
            return habits.withIndex().sortedBy { isSettled(it.value) }.take(count)
                .sortedBy { it.index }.map { it.value }
        }

        /** In milliseconds. */
        private const val JUST_NOW = 10_000L

        /** With a single place, a habit is worth more than the hint that there are others. */
        private fun shown(habits: Int, places: Int) =
            if (habits <= places) habits else maxOf(1, places - 1)
    }
}
