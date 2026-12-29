package com.mvrk.event_counter

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import org.json.JSONObject

/** The pictures of the app for its emojis, from its own files: also while the app does not run. */
object FluentPictures {
    private const val FOLDER = "flutter_assets/assets/fluent"

    /** The mark for colour, and the tones of skin: there is one picture for all. */
    private val marks = Regex("\uFE0F|\uD83C[\uDFFB-\uDFFF]")

    private var names: JSONObject? = null

    /** The picture for [emoji], [size] pixels wide. Null if only the phone can show it. */
    fun of(context: Context, emoji: String, size: Int): Bitmap? = try {
        val known = names ?: context.assets.open("$FOLDER/names.json").use {
            JSONObject(it.reader().readText())
        }.also { names = it }
        named(context, known.optString(emoji.replace(marks, "")), size)
    } catch (_: Exception) {
        // The emoji itself is shown.
        null
    }

    /** The picture with this [name]. Null if there is none, as for one of a newer version. */
    fun named(context: Context, name: String, size: Int): Bitmap? = try {
        if (name.isEmpty()) null
        else context.assets.open("$FOLDER/$name.webp").use(BitmapFactory::decodeStream)?.let {
            Bitmap.createScaledBitmap(it, size, size, true).apply {
                density = context.resources.displayMetrics.densityDpi
            }
        }
    } catch (_: Exception) {
        null
    }
}
