package com.mvrk.event_counter

import android.graphics.Bitmap
import android.graphics.Paint
import android.graphics.RectF
import android.view.View
import android.widget.RemoteViews

/** Offered by the phone once widget_entry_ready in values/widget_entry.xml is true. */
class EntryWidgetProvider : KindWidgetProvider()

/** A line that looks like a field. A tap opens the small sheet for a new event over the home screen. */
object EntryWidget : KindView() {
    /** Can be seen on the dark card, and hardly on the light one. */
    private const val EDGE = 0x40FFFFFF

    override fun draw(at: WidgetPlace): RemoteViews {
        val example = at.context.getString(R.string.entry_example)
        val fit = EntryFit.of(at.width, at.height, at.fontScale, example.length)
        val views = at.views(R.layout.widget_entry)
        val picture = fit.picture?.let { at.picture("sparkles", it) }
        views.setViewVisibility(R.id.entry_picture, if (picture == null) View.GONE else View.VISIBLE)
        if (picture != null) views.setImageViewBitmap(R.id.entry_picture, picture)
        val name = at.context.getString(R.string.new_event)
        at.setLine(views, R.id.entry_title, name.takeIf { fit.hasTitle }, 16f, fit.room)
        // Without room for the example, at least what it is.
        val hint = if (fit.hasExample) example else name.takeUnless { fit.hasTitle }
        at.setLine(views, R.id.entry_hint, hint, 15.5f, fit.room)
        // Without any words, the plus is in the middle.
        views.setViewVisibility(R.id.entry_words, if (fit.hasWords) View.VISIBLE else View.GONE)
        views.setViewPadding(R.id.entry_line, 0, 0, if (fit.hasWords) at.pixels(10f) else 0, 0)
        views.setImageViewBitmap(R.id.entry_plus, plus(at, fit.plus))
        views.setContentDescription(R.id.widget_root, at.context.getString(R.string.entry_spoken))
        views.setOnClickPendingIntent(R.id.widget_root, at.newEvent())
        return views
    }

    private fun plus(at: WidgetPlace, size: Float): Bitmap = WidgetArt.bitmap(at.context, size, size) {
        val radius = size * 0.4f
        drawRoundRect(RectF(0f, 0f, size, size), radius, radius, WidgetArt.paint(at.accent))
        drawRoundRect(RectF(0.5f, 0.5f, size - 0.5f, size - 0.5f), radius, radius, WidgetArt.paint(EDGE).apply {
            style = Paint.Style.STROKE
            strokeWidth = 1f
        })
        val sign = WidgetArt.paint(-1).apply {
            strokeWidth = 2.2f
            strokeCap = Paint.Cap.ROUND
        }
        val middle = size / 2
        drawLine(middle - 7, middle, middle + 7, middle, sign)
        drawLine(middle, middle - 7, middle, middle + 7, sign)
    }
}

/** What fits in a line of so many dp, with [room] dp for the words. */
data class EntryFit(
    val picture: Float?, val hasWords: Boolean, val hasTitle: Boolean, val hasExample: Boolean, val plus: Float, val room: Int,
) {
    companion object {
        private const val LETTER = 0.57f
        private const val LINE = 1.4f

        /** The letters of "New event". */
        private const val SHORT = 9

        /** [example] is how many letters it has. */
        fun of(width: Int, height: Int, fontScale: Float, example: Int): EntryFit {
            val isHigh = height >= 24 + (16 + 15.5f) * LINE * fontScale
            val plus = minOf(if (height >= 100) 52f else 44f, height - 12f, width * 0.45f)
            val picture = (if (height >= 100) 36f else 28f).takeIf { width >= 230 && height >= 40 }
            val room = (width - 24 - plus - 10 - if (picture == null) 0f else 16 + picture).toInt()
            // Rather a little smaller than not at all.
            val hasExample = room >= example * LETTER * minOf(15.5f * fontScale, maxOf(12f, 12f * fontScale))
            val hasWords = room >= SHORT * LETTER * maxOf(11f, minOf(12f * fontScale, 14f))
            return EntryFit(picture, hasWords, isHigh && hasExample, hasExample, plus, room)
        }
    }
}
