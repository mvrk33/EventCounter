package com.mvrk.event_counter

import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews

/** Offered by the phone once widget_three_ready in values/widget_three.xml is true. */
class ThreeWidgetProvider : KindWidgetProvider()

/** Up to three events, each on its own card. See widget_events.dart for what the app sends. */
object ThreeWidget : KindView() {
    override val choice = ChoiceList("event", R.string.widget_choose_events, R.string.widget_auto_events, most = 3)

    override fun draw(at: WidgetPlace): RemoteViews {
        val ids = at.choice.orEmpty()
        // Null for one that was deleted.
        val events: List<WidgetEvent?> = if (ids.isEmpty()) {
            WidgetEvent.next(at.board, at.plan, at.today) ?: return at.missing("event", null, R.string.widget_event_gone)
        } else ids.map { id ->
            WidgetEvent.parse(at.chosen("event", id)).also {
                if (it == null && !at.isGone("event", id)) return at.missing("event", id, R.string.widget_event_gone)
            }
        }
        if (events.isEmpty()) {
            return if (at.isLocked) at.lockedNote() else at.note(
                at.context.getString(R.string.widget_no_events), at.context.getString(R.string.three_new),
                "calendar", tap = at.newEvent()
            )
        }
        val (fit, scale) = fitText(at.fontScale, { ThreeFit.of(at.width, at.height, it, events.size) }) {
            it.titleLines > 0
        }
        val views = at.views(if (fit.isColumn) R.layout.widget_three_column else R.layout.widget_three)
        // Or they would be added to those of the last time.
        views.removeAllViews(R.id.three_cards)
        events.take(fit.cards).forEach { views.addView(R.id.three_cards, card(at, fit, it, scale)) }
        return views
    }

    private fun card(at: WidgetPlace, fit: ThreeFit, event: WidgetEvent?, scale: Float): RemoteViews {
        val views = at.views(if (fit.isColumn) R.layout.widget_three_line else R.layout.widget_three_card)
        views.setImageViewBitmap(
            R.id.widget_card,
            WaveCard.bitmap(
                at.context, if (event == null || at.isLocked) WidgetPlace.LOCKED else at.colorOf(event),
                fit.width, fit.height
            )
        )
        val room = fit.width - 2 * fit.edge
        views.setViewPadding(R.id.three_words, at.pixels(fit.edge.toFloat()), 0, at.pixels(fit.edge.toFloat()), 0)
        if (event == null) {
            val gone = at.context.getString(R.string.widget_event_gone)
            views.setViewVisibility(R.id.three_picture, View.GONE)
            views.setViewVisibility(R.id.three_number, View.GONE)
            views.setViewVisibility(R.id.three_unit, View.GONE)
            views.setViewVisibility(R.id.three_title, View.VISIBLE)
            views.setTextViewText(R.id.three_title, gone)
            views.setInt(R.id.three_title, "setMaxLines", 2)
            views.setTextViewTextSize(
                R.id.three_title, TypedValue.COMPLEX_UNIT_SP, TextFit.words(gone, 13f, room, at.fontScale)
            )
            views.setContentDescription(R.id.three_card, gone)
            views.setOnClickPendingIntent(R.id.three_card, at.choose())
            return views
        }
        val days = event.on(at.today)
        val number = fit.number(days, scale)
        // In sp, of which the phone makes more.
        val sp = scale / at.fontScale
        val picture = if (!number.hasPicture) null
            else at.picture(if (at.isLocked) "locked" else event.picture, fit.picture)
        views.setViewVisibility(R.id.three_picture, if (picture == null) View.GONE else View.VISIBLE)
        if (picture != null) views.setImageViewBitmap(R.id.three_picture, picture)
        views.setViewVisibility(R.id.three_number, View.VISIBLE)
        views.setTextViewText(R.id.three_number, number.text)
        views.setTextViewTextSize(R.id.three_number, TypedValue.COMPLEX_UNIT_SP, number.size * sp)
        // Among others that are ahead, nobody would know that it is over.
        val unit = if (days.isPast) at.context.getString(R.string.three_since, days.unit) else days.unit
        at.setLine(views, R.id.three_unit, unit.takeIf { fit.hasUnit && !days.isToday }, 12f * sp, room)
        at.setName(views, R.id.three_title, event.title.takeIf { fit.titleLines > 0 }, 13f, room * fit.titleLines, scale)
        views.setInt(R.id.three_title, "setMaxLines", fit.titleLines.coerceAtLeast(1))
        val name = event.title.ifEmpty { at.context.getString(R.string.widget_lock_title) }
        views.setContentDescription(R.id.three_card, "$name, ${days.sentence}")
        views.setOnClickPendingIntent(R.id.three_card, if (at.isLocked) at.openApp() else at.open(event))
        return views
    }
}

/** How [cards] of [width] and [height] dp stand beside or below each other, and what fits on each. */
data class ThreeFit(
    val isColumn: Boolean, val cards: Int, val width: Int, val height: Int,
    /** Around the words, on each side. */
    val edge: Int,
    /** How large the number can be, in sp. */
    val number: Float,
    val hasUnit: Boolean, val titleLines: Int, val picture: Float,
) {
    data class Number(val text: String, val size: Float, val hasPicture: Boolean)

    /** The number alone, or with its unit if that has no line of its own. */
    fun number(days: EventDays, fontScale: Float): Number {
        val text = if (days.isToday || !hasUnit) days.text else "${days.number}"
        fun size(space: Float) =
            minOf(number, (width - 2 * edge - space) / (text.length * 0.6f) / fontScale)
        val beside = size(picture + 4)
        // The number says more than the picture.
        val hasPicture = picture >= 20 && beside >= minOf(number, 22f)
        return Number(text, if (hasPicture) beside else size(0f), hasPicture)
    }

    companion object {
        private const val LINE = 1.4f
        private const val NUMBER_LINE = 1.2f

        /** Between two cards. */
        private const val GAP = 6

        /** A card is not narrower, or lower if they stand below each other. */
        private const val LEAST = 76

        fun of(width: Int, height: Int, fontScale: Float, events: Int): ThreeFit {
            val beside = (width / LEAST).coerceIn(1, 3)
            val below = (height / LEAST).coerceIn(1, 3)
            val isColumn = beside < minOf(events, 3) && below > beside
            val cards = minOf(events, if (isColumn) below else beside)
            val w = if (isColumn) width else width / cards - GAP
            val h = if (isColumn) height / cards - GAP else height
            val edge = if (h < 80) 8 else 12
            val title = 13 * LINE * fontScale + 3
            var room = h - 2f * edge
            val hasTitle = room >= title + 14 * NUMBER_LINE * fontScale
            if (hasTitle) room -= title
            val unit = 12 * LINE * fontScale
            val hasUnit = room >= unit + 24 * NUMBER_LINE * fontScale
            if (hasUnit) room -= unit
            // A second line for a long name.
            val hasMore = hasUnit && room >= title + 32 * NUMBER_LINE * fontScale
            if (hasMore) room -= title
            val number = minOf(if (h >= 200 && w >= 110) 48f else 32f, room / NUMBER_LINE / fontScale)
            return ThreeFit(
                isColumn, cards, w, h, edge, number, hasUnit, if (hasMore) 2 else if (hasTitle) 1 else 0,
                minOf(36f, room)
            )
        }
    }
}
