package com.mvrk.event_counter

import android.app.PendingIntent
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.Typeface
import android.os.Build
import android.text.SpannableString
import android.text.Spanned
import android.text.style.StrikethroughSpan
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import kotlin.math.roundToInt

/** The pictures of a notification. All are small: Android refuses one that needs a lot of memory. */
class LivePictures(private val context: Context, private val look: LiveLook?) {
    private val density = context.resources.displayMetrics.density

    val color: Int = 0xFF000000.toInt() or (look?.color ?: WidgetPlan.DEFAULT_ACCENT)

    /** Behind the list of an opened card. */
    val deepColor: Int = Color.rgb(
        (Color.red(color) * 0.73f).toInt(), (Color.green(color) * 0.73f).toInt(), (Color.blue(color) * 0.73f).toInt()
    )

    /** One that tells nothing if the app is locked. */
    private val name = look?.picture?.ifEmpty { null } ?: "spiral_calendar"

    private fun fluent(name: String, size: Float): Bitmap? =
        FluentPictures.named(context, name, size.roundToInt().coerceAtLeast(1))

    fun picture(dp: Int): Bitmap? = fluent(name, dp * density)

    fun medal(dp: Int): Bitmap? = fluent(MEDAL, dp * density)

    /** The colour with the waves of the cards in the app, [height] dp high and as wide as a phone. */
    fun ground(height: Int, hasLamps: Boolean): Bitmap {
        val scale = minOf(density, 2f)
        val bitmap = Bitmap.createBitmap((WIDTH * scale).toInt(), (height * scale).toInt(), Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val beyond = (30 * scale).toInt()
        // Larger than the picture, as its round corners are not those of the notification.
        WaveCard(color, scale)
            .apply { setBounds(-beyond, -beyond, bitmap.width + beyond, bitmap.height + beyond) }
            .draw(canvas)
        if (hasLamps && look?.scene in FEASTS) {
            canvas.scale(scale, scale)
            lamps(canvas)
        }
        return bitmap
    }

    private fun lamps(canvas: Canvas) {
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = 1f
            color = 0x66000000
        }
        canvas.drawPath(Path().apply {
            moveTo(0f, 1f)
            quadTo(WIDTH / 2f, 15f, WIDTH.toFloat(), 1f)
        }, paint)
        paint.style = Paint.Style.FILL
        for (i in 0..7) {
            val part = (i + 0.5f) / 8
            val x = WIDTH * part
            // On the string.
            val y = 1 + 28 * part * (1 - part) + 2
            paint.color = 0x40FFD45E
            canvas.drawCircle(x, y, 5f, paint)
            paint.color = 0xFFFFE9A8.toInt()
            canvas.drawCircle(x, y, 2f, paint)
        }
    }

    /** The large picture with a small one beside it, or the couple of a wedding. [width] by [height] dp. */
    fun scene(width: Int, height: Int, hasMedal: Boolean): Bitmap {
        val w = width * density
        val h = height * density
        val bitmap = Bitmap.createBitmap(w.toInt(), h.toInt(), Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
        val couple = if (look?.scene != "love") null
        else BitmapFactory.decodeResource(context.resources, R.drawable.live_arch, BitmapFactory.Options().apply {
            inScaled = false
        })
        if (couple != null) {
            val high = minOf(h * 0.88f, w * couple.height / couple.width)
            val wide = high * couple.width / couple.height
            canvas.drawBitmap(couple, null, RectF(w - wide, h - high, w, h), paint)
        } else {
            val side = minOf(h * 0.8f, w * 0.8f)
            fluent(name, side)?.let { canvas.drawBitmap(it, w - side, h - side - h * 0.06f, paint) }
        }
        val small = if (hasMedal) MEDAL else if (couple == null) look?.beside.orEmpty() else ""
        if (small.isNotEmpty()) {
            val side = minOf(h, w) * 0.3f
            fluent(small, side)?.let { canvas.drawBitmap(it, 0f, h * 0.18f, paint) }
        }
        return bitmap
    }

    /** For Android 16: the picture on a white circle, which moves along the bar. */
    fun tracker(): Bitmap {
        val side = 32 * density
        val bitmap = Bitmap.createBitmap(side.toInt(), side.toInt(), Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
        paint.color = color
        canvas.drawCircle(side / 2, side / 2, side / 2, paint)
        paint.color = Color.WHITE
        canvas.drawCircle(side / 2, side / 2, side / 2 - 2 * density, paint)
        val picture = side * 0.64f
        fluent(name, picture)?.let { canvas.drawBitmap(it, (side - picture) / 2, (side - picture) / 2, paint) }
        return bitmap
    }

    /** For Android 16: the picture, or the medal, on a light tile of the colour. */
    fun tile(hasMedal: Boolean): Bitmap {
        val side = 48 * density
        val bitmap = Bitmap.createBitmap(side.toInt(), side.toInt(), Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        fun light(part: Int) = (255 - (255 - part) * 0.18f).toInt()
        canvas.drawColor(Color.rgb(light(Color.red(color)), light(Color.green(color)), light(Color.blue(color))))
        val picture = side * 0.74f
        fluent(if (hasMedal) MEDAL else name, picture)
            ?.let { canvas.drawBitmap(it, (side - picture) / 2, (side - picture) / 2, null) }
        return bitmap
    }

    /** White on nothing, for the top of the screen. The coloured pictures would be a blot there. */
    val smallIcon: Int get() = when (look?.scene) {
        "love", "romance" -> R.drawable.live_ring
        "birthday" -> R.drawable.live_cake
        "flight" -> R.drawable.live_plane
        else -> R.drawable.ic_notification
    }

    private companion object {
        const val WIDTH = 360
        const val MEDAL = "sports_medal"

        /** Which have lamps in the app too. */
        val FEASTS = setOf("birthday", "love", "romance", "concert")
    }
}

/**
 * The coloured card of a live or an ordinary notification. Up to Android 11 it is all there is. From 12 on
 * Android puts every such card into a frame of its own, in its own colour and with its own buttons:
 * colouring that as well is only for calls, media and apps that keep running.
 */
class LiveCardViews(private val context: Context, private val face: LiveFace, private val pictures: LivePictures) {
    private val fontScale = context.resources.configuration.fontScale
    private val density = context.resources.displayMetrics.density

    /** Held upright, as the card stays when the phone is turned. */
    private val screen = context.resources.configuration.smallestScreenWidthDp.let { if (it > 0) it else 360 }
    private val medal = if (face.hasMedal) pictures.medal(28) else null

    fun folded(): RemoteViews = RemoteViews(context.packageName, R.layout.live_folded).apply {
        val scale = LiveRoom.foldedScale(fontScale, isFramed)
        val hasBar = face.bar != null && LiveRoom.hasBar(fontScale, isFramed)
        setImageViewBitmap(R.id.live_ground, pictures.ground(if (isFramed) 48 else 64, hasLamps = false))
        setPicture(R.id.live_picture, pictures.picture(46))
        setPicture(R.id.live_medal, medal)
        setWords(R.id.live_big, face.big, (if (isFramed) 16f else 20f) * scale)
        setWords(
            R.id.live_line, if (hasBar) face.line else face.lineWithCount, (if (isFramed) 12.5f else 14f) * scale
        )
        setViewVisibility(R.id.live_progress, if (hasBar) View.VISIBLE else View.GONE)
        if (hasBar) {
            setProgressBar(R.id.live_bar, face.bar.total, face.bar.done, false)
            setWords(R.id.live_count, face.bar.words, 11.5f * scale)
        }
        // In one go, and also what had no room.
        setContentDescription(R.id.live_card, listOfNotNull(face.big, face.line, face.bar?.words).joinToString(". "))
    }

    /** With the buttons [next], [share] and [end], unless Android has its own. */
    fun opened(next: PendingIntent?, share: PendingIntent?, end: PendingIntent?): RemoteViews =
        RemoteViews(context.packageName, R.layout.live_opened).apply {
            val scale = LiveRoom.openedScale(fontScale)
            val sceneWidth = LiveRoom.sceneWidth(screen, isFramed)
            setImageViewBitmap(R.id.live_ground, pictures.ground(110, hasLamps = true))
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                setViewLayoutWidth(R.id.live_picture, sceneWidth.toFloat(), TypedValue.COMPLEX_UNIT_DIP)
            }
            setPicture(
                R.id.live_picture,
                if (LiveRoom.hasPicture(fontScale)) pictures.scene(sceneWidth, 100, face.hasMedal) else null
            )
            setWords(R.id.live_big, face.huge, hugeSize())
            setWords(R.id.live_line, face.under, 15f * scale)
            // The frame leaves less of the width, and more of the height.
            setInt(R.id.live_line, "setMaxLines", if (isFramed) 2 else 1)
            val rows = face.shown(LiveRoom.rows(fontScale, isFramed))
            val bar = face.bar
            // The bar only without a list, or with one that is cut short.
            val third = listOf(face.third, bar?.words.orEmpty().takeIf { rows.size < face.items.size || rows.isEmpty() })
                .filterNot { it.isNullOrEmpty() }.joinToString(" · ")
            setWords(R.id.live_third, third, 13f * scale)
            setViewVisibility(R.id.live_third, if (third.isEmpty()) View.GONE else View.VISIBLE)
            // Android can put this into a card that is there already.
            removeAllViews(R.id.live_items)
            setInt(R.id.live_items, "setBackgroundColor", pictures.deepColor)
            setInt(R.id.live_buttons, "setBackgroundColor", pictures.deepColor)
            for (item in rows) addView(R.id.live_items, row(item, scale))
            setViewVisibility(R.id.live_items, if (rows.isEmpty()) View.GONE else View.VISIBLE)
            val buttons = listOf(R.id.live_next to next, R.id.live_share to share, R.id.live_end to end)
            for ((id, intent) in buttons) {
                setViewVisibility(id, if (intent == null) View.GONE else View.VISIBLE)
                setTextViewTextSize(id, TypedValue.COMPLEX_UNIT_DIP, 14f * minOf(scale, 1.2f))
                if (intent != null) setOnClickPendingIntent(id, intent)
            }
            if (next != null) {
                setTextViewText(R.id.live_next, face.next)
                setContentDescription(R.id.live_next, context.getString(R.string.live_tick, face.next))
            }
            setViewVisibility(
                R.id.live_buttons, if (buttons.all { it.second == null }) View.GONE else View.VISIBLE
            )
        }

    /** So that the number is never cut off. */
    private fun hugeSize(): Float {
        val size = LiveRoom.hugeSize(face.huge, fontScale, isFramed)
        val paint = Paint().apply {
            typeface = Typeface.DEFAULT_BOLD
            textSize = size * density
        }
        return LiveRoom.fit(
            size, paint.measureText(face.huge) / density, LiveRoom.wordsWidth(screen, fontScale, isFramed) - 1
        )
    }

    private fun row(item: LiveItem, scale: Float) = RemoteViews(context.packageName, R.layout.live_item).apply {
        setImageViewResource(R.id.live_mark, if (item.done) R.drawable.live_checked else R.drawable.live_open)
        setTextViewText(R.id.live_text, SpannableString(item.text).apply {
            if (item.done) setSpan(StrikethroughSpan(), 0, length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        })
        setTextViewTextSize(R.id.live_text, TypedValue.COMPLEX_UNIT_DIP, 14f * scale)
        setContentDescription(
            R.id.live_text,
            context.getString(if (item.done) R.string.live_ticked else R.string.live_not_ticked, item.text)
        )
    }

    private fun RemoteViews.setPicture(id: Int, bitmap: Bitmap?) {
        setViewVisibility(id, if (bitmap == null) View.GONE else View.VISIBLE)
        if (bitmap != null) setImageViewBitmap(id, bitmap)
    }

    private fun RemoteViews.setWords(id: Int, text: String, size: Float) {
        setTextViewText(id, text)
        setTextViewTextSize(id, TypedValue.COMPLEX_UNIT_DIP, size)
    }

    companion object {
        /** Whether Android draws a frame around the card. */
        val isFramed = Build.VERSION.SDK_INT >= Build.VERSION_CODES.S
    }
}
