package com.mvrk.event_counter

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.media.ExifInterface
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import android.util.Log
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import java.io.File
import java.time.LocalDate

/** Offered by the phone once widget_photo_ready in values/widget_photo.xml is true. */
class PhotoWidgetProvider : KindWidgetProvider()

/** One event on a photo of the user, which only this widget has. See widget_events.dart. */
object PhotoWidget : KindView() {
    override val choice = ChoiceList("event", R.string.photo_question, R.string.widget_auto_event)

    override fun draw(at: WidgetPlace): RemoteViews {
        val chosen = at.choice?.firstOrNull()
        val files = PhotoFiles(MoreWidgets.files(at.context).of(at.id))
        val event = if (chosen != null) {
            files.setGone(at.isGone("event", chosen), at.today)
            WidgetEvent.parse(at.chosen("event", chosen))
                ?: return at.missing("event", chosen, R.string.widget_event_gone)
        } else {
            val next = WidgetEvent.next(at.board, at.plan, at.today)
                ?: return at.missing("event", null, R.string.widget_event_gone)
            next.firstOrNull() ?: return if (at.isLocked) at.lockedNote() else at.note(
                at.context.getString(R.string.widget_no_events), at.context.getString(R.string.photo_new),
                "calendar", tap = at.newEvent()
            )
        }
        val days = event.on(at.today)
        if (at.isLocked) return at.lockedNote(days.text)
        val photo = files.read()
            ?: return at.note(
                // Some home screens do not ask when it is added.
                at.context.getString(if (at.choice == null) R.string.photo_none else R.string.widget_photo_gone),
                at.context.getString(R.string.photo_pick), "camera", days.text, at.colorOf(event), at.choose()
            )

        val (fit, scale) = fitText(
            at.fontScale, { PhotoFit.of(at.width, at.height, it, days, event.title.length) }
        ) { it.titleLines > 0 }
        // In sp, of which the phone makes more.
        val sp = scale / at.fontScale
        val views = at.views(R.layout.widget_photo)
        views.setImageViewBitmap(
            R.id.widget_card, WidgetArt.photo(at.context, photo, at.width, at.height, fit.words)
        )
        views.setTextViewText(R.id.photo_number, fit.text)
        views.setTextViewTextSize(R.id.photo_number, TypedValue.COMPLEX_UNIT_SP, fit.number * sp)
        views.setViewVisibility(R.id.photo_unit, if (fit.hasUnit) View.VISIBLE else View.GONE)
        views.setTextViewText(R.id.photo_unit, days.unit)
        views.setTextViewTextSize(R.id.photo_unit, TypedValue.COMPLEX_UNIT_SP, 14f * sp)
        at.setName(
            views, R.id.photo_title, event.title.takeIf { fit.titleLines > 0 }, 16f,
            (at.width - 2 * PhotoFit.EDGE) * fit.titleLines, scale
        )
        views.setInt(R.id.photo_title, "setMaxLines", fit.titleLines.coerceAtLeast(1))
        views.setViewVisibility(R.id.photo_change, if (fit.hasButton) View.VISIBLE else View.GONE)
        views.setImageViewBitmap(R.id.photo_change, at.picture("camera", 22f))
        views.setOnClickPendingIntent(R.id.photo_change, at.choose())
        views.setContentDescription(R.id.widget_root, "${event.title}, ${days.sentence}")
        views.setOnClickPendingIntent(R.id.widget_root, at.open(event))
        return views
    }

    override fun next(context: Context, widget: Int, chosen: List<String>): Intent =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) Intent(MediaStore.ACTION_PICK_IMAGES).setType("image/*")
        else Intent(Intent.ACTION_GET_CONTENT).addCategory(Intent.CATEGORY_OPENABLE).setType("image/*")

    override fun onResult(activity: Activity, widget: Int, data: Intent?): Boolean {
        val photo = data?.data ?: return false
        return PhotoFiles(MoreWidgets.files(activity).of(widget)).save(activity, photo)
    }

    /** Whoever only wants another event goes back from the photos. */
    override fun isSetUp(context: Context, widget: Int) = PhotoFiles(MoreWidgets.files(context).of(widget)).hasPhoto
}

/** The photo of a widget in its own [folder], which is in no backup and goes with the widget. */
class PhotoFiles(private val folder: File) {
    private val photo = File(folder, "photo.jpg")

    /** Has the day on which the event was first missing. */
    private val gone = File(folder, "gone")

    val hasPhoto get() = photo.exists()

    fun read(): Bitmap? = if (hasPhoto) photo.inputStream().use(BitmapFactory::decodeStream) else null

    /**
     * The photo goes with the event, but not before the next day: deleting an event can be undone.
     * Meanwhile, nobody sees it.
     */
    fun setGone(isGone: Boolean, today: LocalDate) {
        if (!isGone) gone.delete()
        else if (!hasPhoto) return
        else if (!gone.exists()) gone.writeText("$today")
        else if (gone.readText() != "$today") {
            photo.delete()
            gone.delete()
        }
    }

    /** Keeps a small copy of the picture at [uri], as its address stops working. False if it cannot be read. */
    fun save(context: Context, uri: Uri): Boolean = try {
        val small = small(context, uri)
        val new = File(folder, "photo.new")
        folder.mkdirs()
        new.outputStream().use { small.compress(Bitmap.CompressFormat.JPEG, 85, it) } && new.renameTo(photo)
    } catch (e: Exception) {
        Log.w("EventCounter", "Reading a photo failed", e)
        false
    } catch (e: OutOfMemoryError) {
        Log.w("EventCounter", "A photo is too large", e)
        false
    }

    private fun small(context: Context, uri: Uri): Bitmap {
        fun <T> read(action: (java.io.InputStream) -> T): T =
            checkNotNull(context.contentResolver.openInputStream(uri)).use(action)

        val options = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        read { BitmapFactory.decodeStream(it, null, options) }
        options.inSampleSize = PhotoCut.of(options.outWidth, options.outHeight).sample
        options.inJustDecodeBounds = false
        val whole = checkNotNull(read { BitmapFactory.decodeStream(it, null, options) })
        val turn = try {
            read { ExifInterface(it).getAttributeInt(ExifInterface.TAG_ORIENTATION, 1) }
        } catch (_: Exception) {
            // Not every kind of picture has it.
            1
        }
        val cut = PhotoCut.of(whole.width, whole.height)
        return Bitmap.createBitmap(whole, cut.left, cut.top, cut.width, cut.height, Matrix().apply {
            setScale(cut.scale, cut.scale)
            // As the camera was held.
            if (turn in listOf(2, 4, 5, 7)) postScale(-1f, 1f)
            postRotate(
                when (turn) {
                    3, 4 -> 180f
                    5, 8 -> 270f
                    6, 7 -> 90f
                    else -> 0f
                }
            )
        }, true)
    }
}

/** Which part of a picture is kept: its middle, not longer than a wide widget needs, and made smaller. */
data class PhotoCut(val left: Int, val top: Int, val width: Int, val height: Int, val scale: Float, val sample: Int) {
    companion object {
        /** Of the shorter side, in pixels. No widget shows more, see [WidgetArt]. */
        private const val SIDE = 720

        fun of(width: Int, height: Int): PhotoCut {
            require(width > 0 && height > 0) { "Not a picture" }
            val w = minOf(width, height * 2)
            val h = minOf(height, width * 2)
            val short = minOf(w, h)
            var sample = 1
            while (short / (sample * 2) >= SIDE) sample *= 2
            return PhotoCut((width - w) / 2, (height - h) / 2, w, h, minOf(1f, SIDE / short.toFloat()), sample)
        }
    }
}

/** What fits on a photo of so many dp. [text] is always there, and [words] is how high all of it is. */
data class PhotoFit(
    val text: String, val number: Float, val hasUnit: Boolean, val titleLines: Int, val words: Float,
    val hasButton: Boolean,
) {
    companion object {
        /** On each side, as in widget_photo.xml. */
        const val EDGE = 14
        private const val DIGIT = 0.6f
        private const val NUMBER_LINE = 1.2f

        /** That of the button, large enough for a finger. */
        private const val BUTTON = 48

        fun of(width: Int, height: Int, fontScale: Float, days: EventDays, letters: Int): PhotoFit {
            val number = if (days.isToday) days.text else "${days.number}"
            val room = height - 2f * EDGE
            val title = 16 * 1.4f * fontScale
            val isLong = letters * 16 * 0.57f * fontScale > width - 2 * EDGE
            val lines = when {
                // Where something of the photo is still to be seen above.
                isLong && height >= 180 && room >= 2 * title + 40 * NUMBER_LINE * fontScale -> 2
                room >= title + 18 * NUMBER_LINE * fontScale -> 1
                else -> 0
            }
            val high = (room - title * lines) / NUMBER_LINE / fontScale
            val usual = if (height >= 280 && width >= 280) 56f else 40f
            fun size(space: Float) =
                minOf(usual, high, (width - 2 * EDGE - space) / (number.length * DIGIT) / fontScale)
            // With the space before it.
            val unit = size(days.unit.length * 14 * 0.57f * fontScale + 8)
            val hasUnit = !days.isToday && unit >= 18
            val shown = if (hasUnit) unit else size(0f)
            val words = EDGE + shown * NUMBER_LINE * fontScale + title * lines
            return PhotoFit(
                number, shown, hasUnit, lines, words, width >= 180 && height >= words + BUTTON
            )
        }
    }
}
