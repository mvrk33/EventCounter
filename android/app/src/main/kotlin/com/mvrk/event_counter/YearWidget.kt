package com.mvrk.event_counter

import android.view.View
import android.widget.RemoteViews
import java.time.LocalDate

class YearWidgetProvider : KindWidgetProvider()

/** How much of the year has passed. It needs nothing from the app but the accent. */
object YearWidget : KindView() {

    override fun draw(at: WidgetPlace): RemoteViews {
        val year = YearCount.of(at.today)
        val fit = YearFit.of(year.days, at.width, at.height, at.fontScale)
        val words = at.context.resources
        val number = words.getQuantityString(R.plurals.year_days, year.day, year.day)
        val left = if (year.left == 0) words.getString(R.string.year_last)
            else words.getString(R.string.year_left, year.left)
        val views = at.views(R.layout.widget_year)
        at.setCard(views)
        val room = at.width - 32
        at.setLine(views, R.id.year_heading, words.getString(R.string.year_this).takeIf { fit.hasHeading }, 13.5f, room)
        views.setViewVisibility(R.id.year_dots, if (fit.dots == null) View.GONE else View.VISIBLE)
        if (fit.dots != null) {
            views.setImageViewBitmap(
                R.id.year_dots, WidgetArt.dots(at.context, fit.dots, year.filled(fit.dots.count))
            )
        }
        // The smallest one has only room for the number.
        val isTiny = at.width < 100
        at.setLine(views, R.id.year_number, if (isTiny) "${year.day}" else number, 20f, room)
        at.setLine(
            views, R.id.year_left,
            if (!fit.hasLeft) null else if (isTiny) words.getString(R.string.year_of, year.days) else left,
            12f, room
        )
        views.setContentDescription(
            R.id.widget_root, words.getString(R.string.year_spoken, year.day, year.days, at.today.year, left)
        )
        views.setOnClickPendingIntent(R.id.widget_root, at.openApp())
        return views
    }
}

/** Today is the [day]th of [days]. */
data class YearCount(val day: Int, val days: Int) {
    val left get() = days - day

    /** How many of [dots] are bright. The last one only on the last day, and the first from the first. */
    fun filled(dots: Int) = (day * dots / days).coerceAtLeast(1)

    companion object {
        fun of(today: LocalDate) = YearCount(today.dayOfYear, today.lengthOfYear())
    }
}

/** What fits in a widget of so many dp. [dots] is null if there is no room for them. */
data class YearFit(val hasHeading: Boolean, val dots: DotGrid?, val hasLeft: Boolean) {
    companion object {
        private const val LINE = 1.4f

        /** Smaller than this from one to the next, a dot for each day is only a pattern. */
        private const val DAY = 7f

        /** In a small one, as many as in the drawing: one for less than four days. */
        private const val FEW = 98

        fun of(days: Int, width: Int, height: Int, fontScale: Float): YearFit {
            val number = 24 * fontScale
            val line = 12 * LINE * fontScale
            var room = height - 24 - number
            val hasLeft = room >= line
            if (hasLeft) room -= line
            // With the space above and below.
            room -= 14
            val hasDots = width >= 100 && room >= 40
            val hasHeading = hasDots && room >= 40 + 14 * LINE * fontScale
            if (hasHeading) room -= 14 * LINE * fontScale
            if (!hasDots) return YearFit(false, null, hasLeft)
            val all = DotGrid.of(days, width - 32f, room)
            return YearFit(hasHeading, if (all.pitch >= DAY) all else DotGrid.of(FEW, width - 32f, room), hasLeft)
        }
    }
}
