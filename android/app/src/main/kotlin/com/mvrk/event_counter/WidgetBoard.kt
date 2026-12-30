package com.mvrk.event_counter

import org.json.JSONException
import org.json.JSONObject
import java.io.File
import java.time.LocalDate

/**
 * What the app has worked out for one kind of widget. Either the same for all of a kind, or under "of"
 * for each choice:
 *
 * {"days": {"2026-12-30": {...}, "2027-01-02": {...}}, "end": "2027-02-28"}
 * {"of": {"<id>": {"days": ..., "end": ...}}}
 *
 * An entry holds until the day of the next one, and the last until "end". After that nobody knows, and
 * the widget asks to open the app. All else in [json] is for the widget alone.
 */
class WidgetBoard(val json: JSONObject) {
    /** What to show on [day]. Null if that is not known, also if the clock was set back. */
    fun on(day: LocalDate): JSONObject? {
        val days = json.optJSONObject("days") ?: return null
        val end = WidgetPlan.dayOf(json.optString("end")) ?: return null
        if (day.isAfter(end)) return null
        val today = "$day"
        // Written like this, the days are in order.
        return days.keys().asSequence().filter { it <= today }.maxOrNull()?.let(days::optJSONObject)
    }

    /** What belongs to a choice. Null if it is not here: deleted, or chosen since the app has run. */
    fun of(choice: String): WidgetBoard? = json.optJSONObject("of")?.optJSONObject(choice)?.let(::WidgetBoard)

    companion object {
        fun parse(text: String?): WidgetBoard? = try {
            text?.let { WidgetBoard(JSONObject(it)) }
        } catch (_: JSONException) {
            null
        }
    }
}

/**
 * The boards of all kinds in [folder], each in a file, as only those of the widgets on the home screen
 * are read. Beside them are the folders of single widgets, for a photo of their own.
 */
class BoardFiles(private val folder: File) {

    /**
     * Takes over the [boards] of the app. Null for one keeps what is there, and those that are missing go.
     * [isHidden] tells whether the app is locked: what was sent with names is never kept then.
     */
    fun replace(boards: JSONObject, isHidden: Boolean) = locked {
        folder.mkdirs()
        val kept = boards.keys().asSequence().filter(::isName).toSet()
        folder.listFiles { file -> file.isFile }.orEmpty()
            .filter { it.name.removeSuffix(END) !in kept }.forEach { it.delete() }
        for (name in kept) {
            val board = boards.optJSONObject(name)
            if (board == null) {
                if (isHidden && stored(name)?.optBoolean(HIDDEN) == false) file(name).delete()
                continue
            }
            val text = JSONObject().put(HIDDEN, isHidden).put(BOARD, board).toString()
            if (text != file(name).readIfThere()) file(name).replaceWith(text)
        }
    }

    /** Null before the app has sent it. If [isHidden], also if it still has names. */
    fun read(name: String, isHidden: Boolean): WidgetBoard? = locked {
        stored(name)?.takeUnless { isHidden && !it.optBoolean(HIDDEN) }?.optJSONObject(BOARD)?.let(::WidgetBoard)
    }

    /**
     * Changes the board that is there, for what was done in a widget since the app has sent it. Nothing
     * happens if there is none.
     */
    fun change(name: String, change: (JSONObject) -> Unit): Unit = locked {
        val stored = stored(name) ?: return@locked
        change(stored.optJSONObject(BOARD) ?: return@locked)
        file(name).replaceWith("$stored")
    }

    /** For the files of a single widget. It goes with the widget. */
    fun of(widget: Int) = File(folder, "$widget")

    private fun stored(name: String): JSONObject? = try {
        file(name).readIfThere()?.let(::JSONObject)
    } catch (_: JSONException) {
        // Damaged. The app sends a new one when it is opened.
        null
    }

    private fun file(name: String) = File(folder, name + END)

    private fun isName(name: String) = name.isNotEmpty() && name.all { it in 'a'..'z' }

    private fun <T> locked(action: () -> T): T = synchronized(lock) { action() }

    companion object {
        /** What can be chosen, beside the boards of the kinds. */
        const val CHOICES = "choices"
        private const val END = ".json"
        private const val HIDDEN = "hidden"
        private const val BOARD = "board"
        private val lock = Any()
    }
}
