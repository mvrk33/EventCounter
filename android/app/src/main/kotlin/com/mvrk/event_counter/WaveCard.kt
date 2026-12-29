package com.mvrk.event_counter

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.ColorFilter
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PixelFormat
import android.graphics.RectF
import android.graphics.drawable.Drawable
import kotlin.math.min
import kotlin.math.sqrt

/** The coloured card of the app with its fine waves, as WavePainter in look_parts.dart draws them. */
class WaveCard(
    private val color: Int,
    private val density: Float,
    private val hasWaves: Boolean = true,
    private val corners: Corners = Corners.ALL,
) : Drawable() {

    /** Which are round. The others lie against the rest of a larger widget. */
    enum class Corners { ALL, TOP, LEFT }

    override fun draw(canvas: Canvas) {
        val width = bounds.width() / density
        val height = bounds.height() / density
        val saved = canvas.save()
        canvas.translate(bounds.left.toFloat(), bounds.top.toFloat())
        canvas.scale(density, density)
        val radius = min(RADIUS, min(width, height) / 2)
        val card = RectF(0f, 0f, width, height)
        // From the upper left one on, with the clock, each with two numbers.
        val round = when (corners) {
            Corners.ALL -> listOf(radius, radius, radius, radius)
            Corners.TOP -> listOf(radius, radius, 0f, 0f)
            Corners.LEFT -> listOf(radius, 0f, 0f, radius)
        }.flatMap { listOf(it, it) }.toFloatArray()
        val shape = Path().apply { addRoundRect(card, round, Path.Direction.CW) }
        canvas.drawPath(shape, Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = this@WaveCard.color
        })
        if (hasWaves) {
            canvas.clipPath(shape)
            val line = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = 0x1AFFFFFF
                style = Paint.Style.STROKE
                strokeWidth = 1.2f
            }
            val w = width / 380
            var y = -60f
            while (y < height + 60) {
                canvas.drawPath(Path().apply {
                    moveTo(-20 * w, y + 60)
                    cubicTo(80 * w, y + 10, 200 * w, y + 120, 400 * w, y + 30)
                }, line)
                y += 9
            }
        }
        canvas.restoreToCount(saved)
    }

    override fun setAlpha(alpha: Int) = Unit
    override fun setColorFilter(filter: ColorFilter?) = Unit

    @Deprecated("Deprecated in Java")
    override fun getOpacity() = PixelFormat.TRANSLUCENT

    companion object {
        private const val RADIUS = 24f

        /** So much is sent to the home screen at most. It refuses widgets that need a lot of memory. */
        private const val MAX_PIXELS = 360_000f

        /** For a widget of [width] and [height] dp, which cannot draw by itself. */
        fun bitmap(
            context: Context, color: Int, width: Int, height: Int, hasWaves: Boolean = true,
            corners: Corners = Corners.ALL,
        ): Bitmap {
            val density = context.resources.displayMetrics.density
            val w = width.coerceIn(40, 800)
            val h = height.coerceIn(40, 800)
            val scale = min(density, sqrt(MAX_PIXELS / (w * h)))
            val bitmap = Bitmap.createBitmap(
                (w * scale).toInt(), (h * scale).toInt(), Bitmap.Config.ARGB_8888
            )
            WaveCard(color, scale, hasWaves, corners).apply { setBounds(0, 0, bitmap.width, bitmap.height) }
                .draw(Canvas(bitmap))
            return bitmap
        }
    }
}
