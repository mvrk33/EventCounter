package com.mvrk.event_counter

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapShader
import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.Shader
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sqrt
import kotlin.random.Random

/** Pictures for widgets, which cannot draw by themselves. All in dp. */
object WidgetArt {
    const val RADIUS = 24f

    /** So much is sent to the home screen at most, as in [WaveCard]. */
    private const val MAX_PIXELS = 360_000f

    /** A clear picture of [width] and [height] dp, on which [draw] draws in dp. */
    fun bitmap(context: Context, width: Float, height: Float, draw: Canvas.() -> Unit): Bitmap {
        val density = context.resources.displayMetrics.density
        val w = width.coerceIn(1f, 900f)
        val h = height.coerceIn(1f, 900f)
        val scale = min(density, sqrt(MAX_PIXELS / (w * h)))
        val bitmap = Bitmap.createBitmap(
            ceil(w * scale).toInt(), ceil(h * scale).toInt(), Bitmap.Config.ARGB_8888
        )
        // Or it would be shown in another size.
        bitmap.density = (scale * 160).toInt()
        Canvas(bitmap).apply {
            // It is drawn in pixels.
            setDensity(Bitmap.DENSITY_NONE)
            scale(scale, scale)
            draw()
        }
        return bitmap
    }

    fun paint(color: Int) = Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = color }

    /** The night of the app with small stars, always the same for a [seed]. */
    fun night(context: Context, width: Int, height: Int, seed: Int): Bitmap =
        bitmap(context, width.toFloat(), height.toFloat()) {
            val w = width.toFloat()
            val h = height.toFloat()
            val radius = min(RADIUS, min(w, h) / 2)
            drawRoundRect(RectF(0f, 0f, w, h), radius, radius, paint(0xFF0C1233.toInt()).apply {
                shader = LinearGradient(0f, 0f, 0f, h, 0xFF0C1233.toInt(), 0xFF26295C.toInt(), Shader.TileMode.CLAMP)
            })
            val random = Random(seed)
            repeat((w * h / 1000).toInt().coerceIn(8, 60)) {
                // Away from the edge, where the corners are.
                val x = 5 + random.nextFloat() * (w - 10)
                val y = 5 + random.nextFloat() * (h - 10)
                val alpha = 90 + random.nextInt(130)
                drawCircle(x, y, 0.5f + random.nextFloat() * 0.8f, paint(alpha shl 24 or 0xFFFFFF))
            }
        }

    /** The Moon as MoonPainter in night_sky.dart draws it: while it grows, its right side is lit. */
    fun moon(context: Context, size: Float, lit: Float, isWaxing: Boolean): Bitmap =
        bitmap(context, size, size) {
            scale(size / 100, size / 100)
            drawCircle(50f, 50f, 50f, paint(0xFF2B3563.toInt()))
            save()
            if (!isWaxing) scale(-1f, 1f, 50f, 50f)
            val half = 50 * abs(1 - 2 * lit)
            drawPath(Path().apply {
                addArc(RectF(0f, 0f, 100f, 100f), -90f, 180f)
                arcTo(RectF(50 - half, 0f, 50 + half, 100f), 90f, if (lit < 0.5f) -180f else 180f)
                close()
            }, paint(0xFFFFF3CF.toInt()))
            restore()
            val shade = paint(0x22000000)
            drawCircle(34f, 38f, 8f, shade)
            drawCircle(62f, 64f, 11f, shade)
            drawCircle(60f, 28f, 5f, shade)
        }

    /** Rows of dots, the first [filled] of them bright. */
    fun dots(context: Context, grid: DotGrid, filled: Int, color: Int = -1): Bitmap =
        bitmap(context, grid.width, grid.height) {
            val full = paint(color)
            val rest = paint(color).apply { alpha = 77 }
            for (i in 0 until grid.count) {
                val (x, y) = grid.at(i)
                drawCircle(x, y, grid.dot / 2, if (i < filled) full else rest)
            }
        }

    /**
     * A line with points on it, [width] dp long and [POINTS] high: reached ones have a tick in [color],
     * that of the card, the next one a [medal] on white or only a ring, and later ones are empty.
     */
    fun points(context: Context, width: Int, points: List<LinePoint>, color: Int, medal: Bitmap?): Bitmap =
        bitmap(context, width.toFloat(), POINTS) {
            val middle = POINTS / 2
            fun line(from: Float, to: Float, alpha: Int) = drawRoundRect(
                RectF(from, middle - 2, to, middle + 2), 2f, 2f, paint(alpha shl 24 or 0xFFFFFF)
            )
            line(0f, width.toFloat(), 0x59)
            // Up to today, which is between two points.
            line(0f, LinePoint.reached(points) * width, 0xFF)
            for (point in points) {
                val x = point.at * width
                when (point.state) {
                    LinePoint.State.REACHED -> {
                        drawCircle(x, middle, 10f, paint(-1))
                        drawPath(Path().apply {
                            moveTo(x - 4.6f, middle + 0.4f)
                            lineTo(x - 1.4f, middle + 3.6f)
                            lineTo(x + 4.8f, middle - 3.2f)
                        }, paint(color).apply {
                            style = Paint.Style.STROKE
                            strokeWidth = 2f
                            strokeCap = Paint.Cap.ROUND
                            strokeJoin = Paint.Join.ROUND
                        })
                    }
                    LinePoint.State.NEXT -> {
                        drawCircle(x, middle, if (medal == null) 11f else 17f, paint(-1))
                        if (medal == null) drawCircle(x, middle, 7f, paint(color))
                        else drawBitmap(
                            medal, null, RectF(x - 11, middle - 11, x + 11, middle + 11),
                            Paint(Paint.FILTER_BITMAP_FLAG)
                        )
                    }
                    LinePoint.State.LATER -> {
                        drawCircle(x, middle, 8f, paint(color))
                        drawCircle(x, middle, 6.75f, paint(0xA6FFFFFF.toInt()).apply {
                            style = Paint.Style.STROKE
                            strokeWidth = 2.5f
                        })
                    }
                }
            }
        }

    const val POINTS = 34f

    /**
     * The middle of [photo] on a whole card. Its lowest [words] dp are dark enough for white words, also if
     * the photo is white there.
     */
    fun photo(context: Context, photo: Bitmap, width: Int, height: Int, words: Float): Bitmap =
        bitmap(context, width.toFloat(), height.toFloat()) {
            val w = width.toFloat()
            val h = height.toFloat()
            val card = RectF(0f, 0f, w, h)
            val radius = min(RADIUS, min(w, h) / 2)
            val size = max(w / photo.width, h / photo.height)
            drawRoundRect(card, radius, radius, Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG).apply {
                shader = BitmapShader(photo, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP).apply {
                    setLocalMatrix(Matrix().apply {
                        setScale(size, size)
                        // Of a tall one rather the upper part, where the faces are.
                        postTranslate((w - photo.width * size) / 2, (h - photo.height * size) * 0.4f)
                    })
                }
            })
            drawRoundRect(card, radius, radius, Paint(Paint.ANTI_ALIAS_FLAG).apply {
                val top = (h - words).coerceAtLeast(0f)
                shader = LinearGradient(
                    0f, top - 44, 0f, h, intArrayOf(0, 0x99000000.toInt(), 0xB8000000.toInt()),
                    floatArrayOf(0f, 44 / (h - top + 44), 1f), Shader.TileMode.CLAMP
                )
            })
        }
}

/** A point on a line of [WidgetArt.points], [at] 0 for its start to 1 for its end. */
data class LinePoint(val at: Float, val state: State) {
    enum class State { REACHED, NEXT, LATER }

    companion object {
        /** [count] points, each in the middle of its part of the line, so that words fit below them. */
        fun spread(count: Int, reached: Int): List<LinePoint> = (0 until count).map {
            LinePoint(
                (it + 0.5f) / count,
                if (it < reached) State.REACHED else if (it == reached) State.NEXT else State.LATER
            )
        }

        /** How far the bright part of the line goes: most of the way to the next, never quite to it. */
        fun reached(points: List<LinePoint>): Float {
            val next = points.find { it.state == State.NEXT } ?: return if (
                points.isNotEmpty() && points.all { it.state == State.REACHED }) 1f else 0f
            val last = points.lastOrNull { it.state == State.REACHED }?.at ?: 0f
            return last + (next.at - last) * 0.7f
        }
    }
}

/** [count] dots in rows of [columns], [pitch] dp from one to the next. */
data class DotGrid(val count: Int, val columns: Int, val pitch: Float) {
    val rows get() = (count + columns - 1) / columns

    /** How wide one is. */
    val dot get() = pitch * 0.66f
    val width get() = columns * pitch - (pitch - dot)
    val height get() = rows * pitch - (pitch - dot)

    /** The middle of a dot. */
    fun at(i: Int) = (i % columns) * pitch + dot / 2 to (i / columns) * pitch + dot / 2

    companion object {
        /** As large as possible in [width] and [height] dp, up to [largest] dp from one to the next. */
        fun of(count: Int, width: Float, height: Float, largest: Float = 14f): DotGrid = (1..count)
            .map { columns ->
                val rows = (count + columns - 1) / columns
                // Behind the last one there is no space.
                DotGrid(count, columns, min(min(width / (columns - 0.34f), height / (rows - 0.34f)), largest))
            }
            // Of several with the same size, the one that fills the width.
            .maxWith(compareBy({ it.pitch }, { it.columns.toFloat() * it.pitch }))
    }
}
