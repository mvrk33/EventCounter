package com.mvrk.event_counter

import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import java.io.File
import java.time.DateTimeException
import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneId

/** A habit as the widget shows it. It has no name while the app is locked. */
data class WidgetHabit(
    val id: String,
    val title: String = "",
    val emoji: String = "",
    /** Of assets/fluent. Empty if there is none for the emoji. */
    val picture: String = "",
    val color: Int = 0x0F7A55,
    val done: Set<LocalDate> = emptySet(),
    /** When a day was last ticked or taken back, in milliseconds. */
    val log: Map<LocalDate, Long> = emptyMap(),
) {
    fun toJson(): JSONObject = JSONObject()
        .put("id", id).put("title", title).put("emoji", emoji).put("picture", picture)
        .put("color", color)
        .put("done", JSONArray(done.map { it.toString() }))
        .put("log", JSONObject().also { all -> log.forEach { (day, at) -> all.put("$day", at) } })

    companion object {
        fun parse(json: JSONObject): WidgetHabit? {
            val done = json.optJSONArray("done") ?: JSONArray()
            val log = json.optJSONObject("log") ?: JSONObject()
            return WidgetHabit(
                id = json.optString("id").ifEmpty { return null },
                title = json.optString("title"),
                emoji = json.optString("emoji"),
                picture = json.optString("picture"),
                color = json.optInt("color", 0x0F7A55),
                done = (0 until done.length()).mapNotNull { WidgetPlan.dayOf(done.optString(it)) }.toSet(),
                log = log.keys().asSequence()
                    .mapNotNull { key -> WidgetPlan.dayOf(key)?.let { it to log.optLong(key) } }.toMap(),
            )
        }
    }
}

/** What the widgets need of the app, which is not running: the habits and the colours. */
data class WidgetPlan(
    val habits: List<WidgetHabit> = emptyList(),
    val hidden: Boolean = false,
    /** Dark enough for white words. */
    val accent: Int = DEFAULT_ACCENT,
    /** Of the accent the user chose, for the colours of a new event. */
    val hue: Int? = null,
    val strength: Int? = null,
    /** What is coming up, counted in "days", "months" or "years", or in a smaller unit while that is zero. */
    val rows: List<ComingEntry> = emptyList(),
    val unit: String = "days",
    /** False until the app has sent one. */
    val isKnown: Boolean = true,
) {
    /**
     * What to save when [habit] was ticked for [day], or that was taken back. Null if it is so already,
     * as after a second quick tap, or while the names are hidden. Also if the widget still showed the day
     * before [today]: who taps then means today, and must not take back what was done yesterday.
     */
    fun tick(
        id: String, habit: String, day: LocalDate, today: LocalDate, done: Boolean, now: Instant
    ): JSONObject? {
        if (day != today) return null
        val known = habits.find { it.id == habit } ?: return null
        if (hidden || (day in known.done) == done) return null
        // Later than what it follows, also if the clock was set back.
        val at = maxOf(now.toEpochMilli(), (known.log[day] ?: 0) + 1)
        return JSONObject().put("id", id).put("kind", HABIT)
            .put("habit", habit).put("day", "$day").put("done", done).put("at", at)
    }

    /** With an [entry] of the inbox that the app has not taken over yet. */
    fun after(entry: JSONObject): WidgetPlan {
        entry.optJSONObject("entry")?.let(ComingEntry::parse)?.let { event ->
            return if (rows.any { it.id == event.id }) this else copy(rows = rows + event)
        }
        if (entry.optString("kind") != HABIT) return this
        val day = dayOf(entry.optString("day")) ?: return this
        val at = entry.optLong("at")
        return copy(habits = habits.map {
            if (it.id != entry.optString("habit") || (it.log[day] ?: 0) >= at) it
            else it.copy(
                done = if (entry.optBoolean("done")) it.done + day else it.done - day,
                log = it.log + (day to at),
            )
        })
    }

    fun toJson(): JSONObject = JSONObject()
        .put("habits", JSONArray().also { all -> habits.forEach { all.put(it.toJson()) } })
        .put("hidden", hidden).put("accent", accent).putOpt("hue", hue).putOpt("strength", strength)
        .put("rows", JSONArray().also { all -> rows.forEach { all.put(it.toJson()) } }).put("unit", unit)

    companion object {
        const val HABIT = "habit"
        const val EVENT = "event"
        const val DEFAULT_ACCENT = 0xB4400F

        /** Throws a [JSONException] if it is not a plan. */
        fun parse(json: String): WidgetPlan {
            val plan = JSONObject(json)
            val habits = plan.getJSONArray("habits")
            val rows = plan.optJSONArray("rows") ?: JSONArray()
            fun number(key: String) = if (plan.has(key)) plan.optInt(key) else null
            return WidgetPlan(
                habits = (0 until habits.length())
                    .mapNotNull { habits.optJSONObject(it)?.let(WidgetHabit::parse) },
                hidden = plan.optBoolean("hidden"),
                accent = plan.optInt("accent", DEFAULT_ACCENT),
                hue = number("hue"),
                strength = number("strength"),
                rows = (0 until rows.length())
                    .mapNotNull { rows.optJSONObject(it)?.let(ComingEntry::parse) },
                unit = plan.optString("unit", "days"),
            )
        }

        /**
         * Whether a widget for habits of [height] dp has room for the heading above lines of [row] dp, and
         * for how many of those, with text [fontScale] times as large as usual.
         */
        fun habitRoom(height: Int, row: Int, fontScale: Float): Pair<Boolean, Int> {
            val heading = (14 + 20 * fontScale).toInt()
            val hasHeading = height - EDGES - heading >= row
            return hasHeading to maxOf(1, (height - EDGES - if (hasHeading) heading else 0) / row)
        }

        private const val EDGES = 12

        fun dayOf(text: String?): LocalDate? = try {
            text?.let(LocalDate::parse)
        } catch (_: DateTimeException) {
            null
        }

        /**
         * How many habits to list in a widget with room for [room] lines, and how many the last line
         * then speaks of instead.
         */
        fun fit(count: Int, room: Int): Pair<Int, Int> = when {
            count <= room -> count to 0
            // With a single line, a habit is worth more than the hint that there are others.
            room < 2 -> 1 to 0
            else -> room - 1 to count - room + 1
        }
    }
}

/** A reminder of an event that the app does not know of yet. */
data class QuickReminder(
    /** The one the app will give it, so that it is never shown twice. */
    val id: Int,
    val at: String,
    val day: LocalDate,
    val title: String,
    val body: String,
)

/** Reminds of new events until the app has taken them over and does it itself. */
object QuickReminders {
    class Step(val show: List<QuickReminder>, val entries: List<JSONObject>, val nextTime: Instant?)

    /** What to show [now], and the [entries] without what has come. */
    fun step(entries: List<JSONObject>, now: Instant, zone: ZoneId): Step {
        val today = now.atZone(zone).toLocalDate()
        val show = mutableListOf<QuickReminder>()
        val times = mutableListOf<Instant>()
        val after = entries.map { entry ->
            val list = entry.optJSONArray("reminders") ?: return@map entry
            val kept = JSONArray()
            for (i in 0 until list.length()) {
                val json = list.optJSONObject(i) ?: continue
                val reminder = parse(json) ?: continue
                val at = LocalDateTime.parse(reminder.at).atZone(zone).toInstant()
                if (at.isAfter(now)) {
                    kept.put(json)
                    times += at
                } else if (!reminder.day.isBefore(today)) {
                    show += reminder
                }
            }
            JSONObject(entry.toString()).put("reminders", kept)
        }
        return Step(show, after, times.minOrNull())
    }

    private fun parse(json: JSONObject): QuickReminder? = try {
        LocalDateTime.parse(json.getString("at"))
        QuickReminder(
            json.getInt("id"), json.getString("at"), LocalDate.parse(json.getString("day")),
            json.getString("title"), json.getString("body")
        )
    } catch (_: JSONException) {
        null
    } catch (_: DateTimeException) {
        null
    }
}

/**
 * The only owner of the plan and the inbox of the widgets in [folder]. The inbox has what was done in
 * them, one entry in a line, until the app has saved it.
 */
class WidgetFiles(folder: File) {
    private val planFile = File(folder, "widget_plan.json")
    private val inboxFile = File(folder, "widget_inbox.jsonl")

    fun <T> locked(action: WidgetFiles.() -> T): T = synchronized(lock) { action() }

    /** With what is in the inbox. */
    fun readPlan(): WidgetPlan = locked { readInbox().fold(storedPlan(), WidgetPlan::after) }

    private fun storedPlan(): WidgetPlan = try {
        planFile.readIfThere()?.let(WidgetPlan::parse)
    } catch (_: JSONException) {
        // Damaged. The app sends a new one when it is opened.
        null
    } ?: WidgetPlan(isKnown = false)

    fun replacePlan(json: String) = locked {
        planFile.replaceWith(WidgetPlan.parse(json).toJson().toString())
    }

    fun readInbox(): List<JSONObject> = locked {
        inboxFile.readIfThere()?.lines()?.filter { it.isNotEmpty() }?.mapNotNull {
            try {
                JSONObject(it)
            } catch (_: JSONException) {
                null
            }
        } ?: emptyList()
    }

    fun add(entry: JSONObject) = locked { writeInbox(readInbox() + entry) }

    fun writeInbox(entries: List<JSONObject>) = locked {
        if (entries.isNotEmpty() || inboxFile.exists()) {
            inboxFile.replaceWith(entries.joinToString("") { "$it\n" })
        }
    }

    /** Removes what the app has saved, and nothing else. */
    fun confirm(ids: Collection<String>) = locked {
        val entries = readInbox()
        val (saved, left) = entries.partition { it.optString("id") in ids }
        // First, or a habit would be shown as before until the next plan comes.
        val plan = storedPlan()
        if (plan.isKnown && saved.isNotEmpty()) {
            planFile.replaceWith(saved.fold(plan, WidgetPlan::after).toJson().toString())
        }
        writeInbox(left)
    }

    companion object {
        private val lock = Any()
    }
}
