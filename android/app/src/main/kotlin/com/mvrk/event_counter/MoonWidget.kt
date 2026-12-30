package com.mvrk.event_counter

import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews

class MoonWidgetProvider : KindWidgetProvider()

/** The Moon as it is tonight, and when it is full. See moon_widget.dart for what the app sends. */
object MoonWidget : KindView() {

    override fun draw(at: WidgetPlace): RemoteViews {
        val tonight = at.board?.on(at.today) ?: return at.openAppNote()
        val name = tonight.optString("name")
        val next = tonight.optString("next")
        val fit = MoonFit.of(at.width, at.height, at.fontScale)
        val views = at.views(if (fit.isWide) R.layout.widget_moon_wide else R.layout.widget_moon)
        at.setNight(views, seed = 5)
        views.setImageViewBitmap(
            R.id.moon_picture,
            WidgetArt.moon(
                at.context, fit.moon, tonight.optDouble("lit").toFloat(), tonight.optBoolean("waxing")
            )
        )
        views.setViewVisibility(R.id.moon_heading, if (fit.hasHeading) View.VISIBLE else View.GONE)
        views.setTextViewTextSize(R.id.moon_heading, TypedValue.COMPLEX_UNIT_SP, 13f)
        at.setLine(views, R.id.moon_name, name.takeIf { fit.hasName }, if (fit.isWide) 17f else 13.5f, fit.words)
        at.setLine(views, R.id.moon_next, next.takeIf { fit.hasNext }, if (fit.isWide) 13f else 12f, fit.words)
        views.setContentDescription(R.id.widget_root, at.context.getString(R.string.moon_spoken, name, next))
        views.setOnClickPendingIntent(R.id.widget_root, at.openPage("sky"))
        return views
    }
}

/** What fits in a widget of so many dp: always the Moon, [moon] dp wide, and [words] dp for the words. */
data class MoonFit(
    val isWide: Boolean, val moon: Float, val words: Int,
    val hasName: Boolean, val hasNext: Boolean, val hasHeading: Boolean,
) {
    companion object {
        private const val LINE = 1.4f
        private const val SMALLEST = 34f

        fun of(width: Int, height: Int, fontScale: Float): MoonFit {
            if (width >= 180 && width >= height * 1.4f) {
                val moon = (height - 16f).coerceIn(SMALLEST, 104f)
                val room = height - 16f
                val name = 17 * LINE * fontScale
                val next = name + 13 * LINE * fontScale
                return MoonFit(
                    true, moon, (width - 46 - moon).toInt(), room >= name, room >= next,
                    room >= next + 13 * LINE * fontScale
                )
            }
            var room = height - 24f
            /** Takes the room for a line of [size] sp away from the Moon, if it stays large enough. */
            fun line(size: Float, space: Float, needed: Boolean): Boolean {
                val left = room - size * LINE * fontScale - space
                if (!needed || width < 100 || left < SMALLEST) return false
                room = left
                return true
            }
            val hasName = line(13.5f, 6f, true)
            val hasNext = line(12f, 0f, hasName)
            // Only beside a Moon that is still large.
            val hasHeading = room >= 80 && line(13f, 4f, hasNext)
            return MoonFit(
                false, minOf(room, width - 24f, 130f).coerceAtLeast(16f), width - 24, hasName, hasNext, hasHeading
            )
        }
    }
}
