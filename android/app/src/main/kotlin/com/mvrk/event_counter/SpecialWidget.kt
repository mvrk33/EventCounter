package com.mvrk.event_counter

import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews

/** Offered by the phone once widget_special_ready in values/widget_special.xml is true. */
class SpecialWidgetProvider : KindWidgetProvider()

/**
 * What is special about today, see special_widget.dart. It is about the day and nothing of the user, so it
 * is the same while the app is locked.
 */
object SpecialWidget : KindView() {

    override fun draw(at: WidgetPlace): RemoteViews {
        val fact = at.board?.on(at.today) ?: return at.openAppNote()
        val title = fact.optString("t")
        val text = fact.optString("d")
        val more = at.context.getString(R.string.special_more)
        val (fit, scale) = fitText(at.fontScale, { SpecialFit.of(at.width, at.height, it, title, text, more) }) {
            it.isWhole
        }
        // In sp, of which the phone makes more.
        val sp = scale / at.fontScale
        val views = at.views(if (fit.isTall) R.layout.widget_special_tall else R.layout.widget_special)
        at.setNight(views, seed = 21)
        val picture = if (fit.picture > 0) at.picture(fact.optString("p"), fit.picture) else null
        views.setViewVisibility(R.id.special_picture, if (picture == null) View.GONE else View.VISIBLE)
        if (picture != null) views.setImageViewBitmap(R.id.special_picture, picture)
        val heading = fact.optString("h")
        at.setLine(views, R.id.special_heading, heading.takeIf { fit.hasHeading }, SpecialFit.SMALL * sp, fit.words)
        views.setTextViewText(R.id.special_title, title)
        views.setInt(R.id.special_title, "setMaxLines", fit.titleLines)
        views.setTextViewTextSize(R.id.special_title, TypedValue.COMPLEX_UNIT_SP, fit.title * sp)
        views.setViewVisibility(R.id.special_text, if (fit.textLines > 0) View.VISIBLE else View.GONE)
        // A part of a sentence says less than nothing.
        views.setTextViewText(R.id.special_text, if (fit.hasText) text else more)
        views.setInt(R.id.special_text, "setMaxLines", fit.textLines.coerceAtLeast(1))
        views.setTextViewTextSize(R.id.special_text, TypedValue.COMPLEX_UNIT_SP, SpecialFit.SMALL * sp)
        views.setContentDescription(
            R.id.widget_root, listOf(heading, title, text).filter { it.isNotEmpty() }.joinToString(". ")
        )
        val great = fact.optString("g")
        views.setOnClickPendingIntent(
            R.id.widget_root, at.openPage(if (great.isEmpty() || at.isLocked) "today" else "great/$great")
        )
        return views
    }
}

/** What fits in a widget of so many dp: always the title, in full if it [isWhole]. */
data class SpecialFit(
    /** The picture above the words, and not beside them. */
    val isTall: Boolean,
    /** 0 if there is no room for it. */
    val picture: Float,
    /** The room for the words in dp. */
    val words: Int,
    val title: Float, val titleLines: Int, val isWhole: Boolean, val hasHeading: Boolean,
    /** 0 without a text. It is what belongs to the title if it [hasText], or else one line for all days. */
    val textLines: Int, val hasText: Boolean,
) {
    companion object {
        const val SMALL = 12.5f
        private const val LINE = 1.4f

        fun of(width: Int, height: Int, fontScale: Float, title: String, text: String, more: String): SpecialFit {
            val isTall = height >= 70 && (width < 200 || height >= width * 0.8f)
            val isLarge = width >= 200 && height >= 170
            val size = if (isLarge) 20f else 16.5f
            if (isTall) {
                val words = width - 28
                val room = height - 28f
                val fit = words(words, room, size, fontScale, title, text, more)
                val left = room - fit.second - 6
                return fit.first.copy(isTall = true, picture = if (left < 24) 0f else minOf(left, words * 0.6f, 96f))
            }
            val room = height - 16f
            val picture = minOf(room, if (isLarge) 72f else 54f)
            // Narrow or with large text, the words need all of it.
            val beside = (width - 48 - picture).toInt()
            val best = words(beside, room, size, fontScale, title, text, more).first
            val hasPicture = beside >= 110 && best.isWhole
            return if (hasPicture) best.copy(picture = picture)
                else words(width - 32, room, size, fontScale, title, text, more).first
        }

        /** The words alone, and how high they are. */
        private fun words(
            words: Int, room: Float, usual: Float, scale: Float, title: String, text: String, more: String,
        ): Pair<SpecialFit, Float> {
            // A long word is not broken.
            val whole = minOf(TextFit.words(title, usual, words, scale), room / LINE / scale)
            // In a single line it is smaller, before it is cut off.
            val size = if (room >= 2 * whole * LINE * scale) whole else TextFit.line(title, whole, words, scale) ?: whole
            val line = size * LINE * scale
            val needed = TextLines.count(title, size * scale, words)
            val lines = needed.coerceAtMost(minOf(4, (room / line).toInt())).coerceAtLeast(1)
            var used = lines * line
            fun take(height: Float): Boolean = (used + height <= room).also { if (it) used += height }
            val small = SMALL * LINE * scale
            val isWhole = lines == needed && used <= room
            val hasHeading = isWhole && take(small + 2)
            val textLines = if (text.isEmpty()) 0 else TextLines.count(text, SMALL * scale, words)
            val hasText = hasHeading && textLines in 1..6 && take(textLines * small + 5)
            val hasMore = !hasText && hasHeading && TextLines.count(more, SMALL * scale, words) == 1 && take(small + 5)
            return SpecialFit(
                false, 0f, words, size, lines, isWhole, hasHeading,
                if (hasText) textLines else if (hasMore) 1 else 0, hasText
            ) to used
        }
    }
}
