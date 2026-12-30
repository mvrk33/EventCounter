package com.mvrk.event_counter

import android.graphics.Bitmap
import android.graphics.RectF
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import androidx.core.graphics.ColorUtils
import org.json.JSONObject

/** Offered by the phone once widget_folder_ready in values/widget_folder.xml is true. */
class FolderWidgetProvider : KindWidgetProvider()

/** A folder with what comes next in it. See folder_widget.dart for what the app sends. */
object FolderWidget : KindView() {
    override val choice = ChoiceList("folder", R.string.widget_choose_folder, R.string.widget_auto_folder)

    override fun draw(at: WidgetPlace): RemoteViews {
        val chosen = at.choice?.firstOrNull()
        val folder: JSONObject = (
            if (chosen != null) at.chosen("folder", chosen)
            else at.board?.of("auto")?.json ?: at.firstOf("folder")
        ) ?: return if (chosen == null && at.board?.json?.has("of") == true && !at.isLocked) at.note(
            at.context.getString(R.string.folder_none), at.context.getString(R.string.folder_none_detail),
            "file_folder"
        ) else at.missing("folder", chosen, R.string.widget_folder_gone)

        val events = WidgetEvent.ahead(WidgetEvent.all(folder.optJSONArray("next")), at.today)
        if (at.isLocked) return at.lockedNote(events.firstOrNull()?.on(at.today)?.text)
        val name = folder.optString("t")
        val color = WidgetPlace.OPAQUE or folder.optInt("c", WidgetPlan.DEFAULT_ACCENT)
        val (fit, scale) = fitText(at.fontScale, { FolderFit.of(at.width, at.height, it, events.size) }) {
            it.rows >= events.size.coerceIn(1, 2)
        }
        // In sp, of which the phone makes more.
        val sp = scale / at.fontScale
        val views = at.views(R.layout.widget_folder)
        views.setImageViewBitmap(R.id.widget_card, card(at, color, fit.tab))
        views.setViewPadding(
            R.id.folder_words, at.pixels(14f), at.pixels(12f + fit.tab), at.pixels(14f), at.pixels(12f)
        )
        at.setName(views, R.id.folder_name, name, 18f, at.width - 28 - if (fit.isLarge) 40 else 0, scale)
        val image = fit.picture?.let { size ->
            at.picture(folder.optString("p"), size) ?: at.picture("file_folder", size)
        }
        for ((view, isHere) in listOf(R.id.folder_picture to !fit.isLarge, R.id.folder_picture_top to fit.isLarge)) {
            views.setViewVisibility(view, if (isHere && image != null) View.VISIBLE else View.GONE)
            if (isHere && image != null) views.setImageViewBitmap(view, image)
        }
        // Or they would be added to those of the last time.
        views.removeAllViews(R.id.folder_rows)
        val shown = events.take(fit.rows)
        val room = at.width - 28
        val size = FolderFit.size(shown.map { "${it.title}, ${it.on(at.today).sentence}" }, room, scale)
        for (event in shown) {
            if (fit.isLarge) {
                views.addView(R.id.folder_rows, row(at, event, sp))
                continue
            }
            val line = at.views(R.layout.widget_folder_line)
            line.setTextViewText(
                R.id.folder_line, FolderFit.line(event.title, event.on(at.today).sentence, size, room, scale)
            )
            line.setTextViewTextSize(R.id.folder_line, TypedValue.COMPLEX_UNIT_SP, size * sp)
            views.addView(R.id.folder_rows, line)
        }
        val empty = at.context.getString(R.string.folder_empty).takeIf { events.isEmpty() && fit.rows > 0 }
        at.setName(views, R.id.folder_empty, empty, 13f, room, scale)
        val next = events.take(3).map { "${it.title}, ${it.on(at.today).sentence}" }
        views.setContentDescription(
            R.id.widget_root, (listOf(name) + next.ifEmpty { listOf(at.context.getString(R.string.folder_empty)) })
                .joinToString(". ")
        )
        views.setOnClickPendingIntent(R.id.widget_root, at.openPage("folder/${folder.optString("i")}"))
        return views
    }

    /** The front of a folder, and its darker back that looks out above it on the left. */
    private fun card(at: WidgetPlace, color: Int, tab: Int): Bitmap =
        if (tab == 0) WaveCard.bitmap(at.context, color, at.width, at.height)
        else WidgetArt.bitmap(at.context, at.width.toFloat(), at.height.toFloat()) {
            val back = WidgetArt.paint(ColorUtils.blendARGB(color, 0xFF000000.toInt(), 0.36f))
            drawRoundRect(RectF(0f, 0f, at.width * 0.46f, tab + 34f), 20f, 20f, back)
            translate(0f, tab.toFloat())
            WaveCard(color, 1f).apply { setBounds(0, 0, at.width, at.height - tab) }.draw(this)
        }

    private fun row(at: WidgetPlace, event: WidgetEvent, sp: Float): RemoteViews {
        val views = at.views(R.layout.widget_folder_row)
        val image = at.picture(event.picture, 28f)
        views.setViewVisibility(R.id.folder_row_picture, if (image == null) View.GONE else View.VISIBLE)
        if (image != null) views.setImageViewBitmap(R.id.folder_row_picture, image)
        // As the phone writes it, if there is no picture.
        views.setViewVisibility(R.id.folder_row_emoji, if (image == null) View.VISIBLE else View.GONE)
        views.setTextViewText(R.id.folder_row_emoji, event.emoji)
        val sentence = event.on(at.today).sentence
        views.setTextViewText(R.id.folder_row_title, event.title)
        views.setTextViewText(R.id.folder_row_when, sentence)
        views.setTextViewTextSize(R.id.folder_row_title, TypedValue.COMPLEX_UNIT_SP, 15f * sp)
        views.setTextViewTextSize(R.id.folder_row_when, TypedValue.COMPLEX_UNIT_SP, 13f * sp)
        views.setContentDescription(R.id.folder_row, "${event.title}, $sentence")
        views.setOnClickPendingIntent(R.id.folder_row, at.open(event))
        return views
    }
}

/**
 * What fits in a folder of so many dp: its name is always there. A large one has rows with pictures that
 * can be tapped, a small one lines of text above the [picture] of the folder.
 */
data class FolderFit(val tab: Int, val isLarge: Boolean, val rows: Int, val picture: Float?) {
    companion object {
        private const val LINE = 1.4f
        private const val MOST = 8

        /** Of a line in a small one, in sp, and of the smallest that can be read, in dp. */
        private const val TEXT = 13f
        private const val SMALLEST = 10f
        private const val LETTER = 0.57f

        fun of(width: Int, height: Int, fontScale: Float, events: Int): FolderFit {
            val tab = if (height >= 100) 16 else 0
            val room = height - tab - 24 - 18 * LINE * fontScale - 4
            val row = maxOf(48f, 14 + 15 * LINE * fontScale)
            val large = (room / row).toInt()
            if (width >= 240 * fontScale.coerceAtLeast(1f) && large >= 2) {
                return FolderFit(tab, true, minOf(large, MOST), 28f)
            }
            val line = TEXT * LINE * fontScale + 3
            // The line that says that nothing comes up is there as well.
            val lines = minOf((room / line).toInt(), maxOf(events, 1), MOST).coerceAtLeast(0)
            // Rather the picture than a third line.
            for (count in lines downTo minOf(lines, 2)) {
                val left = room - count * line - 4
                if (count > 0 && left >= 28 && width >= 100) return FolderFit(tab, false, count, minOf(left, 48f))
            }
            return FolderFit(tab, false, lines, null)
        }

        /** How large, in sp, the [lines] can be so that all fit in [room] dp, or most of them if some are long. */
        fun size(lines: List<String>, room: Int, fontScale: Float): Float {
            val longest = lines.maxOfOrNull { it.length } ?: return TEXT
            return (room / (longest * LETTER) / fontScale).coerceIn(minOf(TEXT, SMALLEST / fontScale), TEXT)
        }

        /** "Mum, in 6 days". If that is too long, the name is cut, never the days. */
        fun line(name: String, days: String, size: Float, room: Int, fontScale: Float): String {
            val letters = (room / (size * LETTER * fontScale) + 0.01f).toInt()
            if (name.length + days.length + 2 <= letters) return "$name, $days"
            val left = letters - days.length - 3
            return if (left < 2) days else "${name.take(left).trimEnd()}\u2026, $days"
        }
    }
}
