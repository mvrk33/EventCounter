package com.mvrk.event_counter

import org.json.JSONObject
import java.time.LocalDate
import java.time.temporal.ChronoUnit

/** Something that comes up, as the app sends it. It may repeat. */
data class ComingEntry(
    /** As in the app: of an event, a milestone of one, or a reminder. */
    val id: String,
    val first: LocalDate,
    val repeats: String = "once",
    /** Empty while the app is locked. */
    val title: String = "",
    /** What stands before the date, such as "1000 days". */
    val about: String = "",
    /** The day for which that is so. Null for any. */
    val aboutDay: LocalDate? = null,
    val emoji: String = "",
    val picture: String = "",
    /** Dark enough for white words. */
    val color: Int = WidgetPlan.DEFAULT_ACCENT,
    val isMilestone: Boolean = false,
    /** Which comes first on the same day. One that was added in a widget has no place yet. */
    val order: Int = Int.MAX_VALUE,
    /** What it is counted in, if that is not the unit of all, see [WidgetPlan.unit]. */
    val unit: String? = null,
) {
    /** The event that is saved. */
    val event get() = id.substringBefore(MILESTONE)
    val isReminder get() = id.startsWith(REMINDER)

    fun toJson(): JSONObject = JSONObject()
        .put("i", id).put("d", "$first").put("r", repeats).put("t", title).put("a", about)
        .putOpt("u", aboutDay?.toString())
        .put("e", emoji).put("p", picture).put("c", color).put("m", isMilestone).put("n", order)
        .putOpt("k", unit)

    companion object {
        /** See milestones.dart and look_board.dart. */
        private const val MILESTONE = "#milestone:"
        const val REMINDER = "#care:"

        fun parse(json: JSONObject): ComingEntry? = ComingEntry(
            id = json.optString("i").ifEmpty { return null },
            first = WidgetPlan.dayOf(json.optString("d")) ?: return null,
            repeats = json.optString("r"),
            title = json.optString("t"),
            about = json.optString("a"),
            aboutDay = WidgetPlan.dayOf(json.optString("u")),
            emoji = json.optString("e"),
            picture = json.optString("p"),
            color = json.optInt("c", WidgetPlan.DEFAULT_ACCENT),
            isMilestone = json.optBoolean("m"),
            order = json.optInt("n", Int.MAX_VALUE),
            unit = json.optString("k").ifEmpty { null },
        )
    }
}

/** One line of the list, with "5" and "days" of its count. */
data class ComingRow(
    val entry: ComingEntry, val day: LocalDate, val isToday: Boolean, val number: Int, val unit: String,
    /** Whether the date could be of another year without it, as quietDate in the app decides. */
    val hasYear: Boolean = false,
) {
    /**
     * What stands below the name, if it is [date]. In a narrow list only the date, and nothing if that is
     * wider than [room] dp in text of [size] dp: a part of it says less than the name alone.
     */
    fun detail(date: String, isCompact: Boolean, room: Int, size: Float): String? = when {
        !isCompact -> if (entry.about.isEmpty()) date else "${entry.about}, $date"
        // A letter is about half as wide as the text is high.
        date.length * size * 0.52f <= room -> date
        else -> null
    }
}

object ComingUp {
    /**
     * The first [limit] of what comes up from [today] on, in the order of the app: by day, and then by
     * [ComingEntry.order]. Of each event only the next milestone. [card] is the event on the card above
     * the list, with its day, and [isChosen] whether the user chose it: then only its milestones are
     * listed.
     */
    fun rows(
        plan: WidgetPlan, today: LocalDate, limit: Int,
        card: Pair<String, LocalDate?>? = null, isChosen: Boolean = false,
    ): List<ComingRow> = plan.rows
        .map { it to WidgetSchedule.nextDay(it.first, it.repeats, today) }
        .filter { (_, day) -> !day.isBefore(today) }
        .sortedWith(compareBy({ it.second }, { it.first.order }))
        .distinctBy { (entry, _) -> (if (entry.isMilestone) entry.event else entry.id) to entry.isMilestone }
        .filterNot { (entry, day) ->
            card != null && entry.event == card.first &&
                (day == card.second || isChosen && !entry.isMilestone)
        }
        .take(limit)
        .map { (entry, day) ->
            val (number, unit) = WidgetSchedule.count(today, day, entry.unit ?: plan.unit)
            ComingRow(
                // Also one that was added in a widget since the app was locked.
                if (plan.hidden) entry.copy(title = "", about = "", emoji = "", picture = "")
                else if (entry.aboutDay == null || entry.aboutDay == day) entry
                else entry.copy(about = ""),
                day, day == today, number, if (number == 1) unit.removeSuffix("s") else unit,
                hasYear = day.year != today.year && ChronoUnit.DAYS.between(today, day) !in 1..329
            )
        }
}

/** How a widget for events is divided, by its size in dp. */
data class EventLayout(val place: Place, val rows: Int, val isCompact: Boolean = false) {
    enum class Place {
        /** Only the card, or the number if it is small. */
        CARD,

        /** The card above the list, or beside it. */
        ABOVE, BESIDE,

        /** Only the list. */
        LIST,
    }

    companion object {
        const val CARD_HEIGHT = 128

        /** A list that is not as wide has smaller rows. */
        private const val WIDE = 240

        /** Of a row with two lines, [fontScale] times as large as usual. */
        private fun rowHeight(isCompact: Boolean, fontScale: Float) =
            if (isCompact) maxOf(52, (14 + 38 * fontScale).toInt())
            else maxOf(60, (16 + 42 * fontScale).toInt())

        /** Of [width] for the list beside a card, see event_list_beside.xml. */
        fun besideWidth(width: Int) = width * 3 / 5

        /**
         * [isList] if the user wants only the list. [mayList] is false for a widget from before there was
         * one, as long as it has the size it had.
         */
        fun of(width: Int, height: Int, fontScale: Float, isList: Boolean, mayList: Boolean): EventLayout {
            val isCompact = width < WIDE
            val row = rowHeight(isCompact, fontScale)
            val hasRoom = width >= 150
            if (isList && hasRoom && height >= row) return EventLayout(Place.LIST, height / row, isCompact)
            if (isList || !mayList || !hasRoom) return EventLayout(Place.CARD, 0)
            val below = maxOf(0, height - CARD_HEIGHT) / row
            val isNarrow = besideWidth(width) < WIDE
            val beside = if (width >= 320 && height >= 100) height / rowHeight(isNarrow, fontScale) else 0
            return when {
                below >= 2 -> EventLayout(Place.ABOVE, below, isCompact)
                // Two rows beside it are better than one below.
                beside >= 2 -> EventLayout(Place.BESIDE, beside, isNarrow)
                below == 1 -> EventLayout(Place.ABOVE, 1, isCompact)
                else -> EventLayout(Place.CARD, 0)
            }
        }

        /** Whether [size] is clearly larger than [before], both as "180x110". Home screens round a little. */
        fun isLarger(size: String, before: String?): Boolean {
            fun parts(text: String?) = text?.split("x")?.mapNotNull { it.toIntOrNull() }?.takeIf { it.size == 2 }
            val now = parts(size) ?: return false
            val then = parts(before) ?: return false
            return now.zip(then).any { (a, b) -> a - b >= 30 }
        }
    }
}

/** What fits on the card of an event, in dp and sp. The unit below the number must never be cut off. */
object CardFit {
    /** Of its text, on a card that does not grow with it. */
    const val MAX_SCALE = 1.3f
    private const val EDGES = 24
    private const val PLUS = 48

    /** The room of a line, for text that is as high as one. */
    private const val LINE = 1.35f
    private const val NUMBER_LINE = 1.2f
    private const val LABEL = 13f
    private const val TITLE = 15f

    /** The largest number, in sp, above its unit and a name of [titleLines] on a card of [height]. */
    fun number(height: Int, fontScale: Float, titleLines: Int): Float =
        (height - EDGES - (LABEL + TITLE * titleLines) * LINE * fontScale) / NUMBER_LINE / fontScale

    /** Whether there is room for the plus under a [number] of so many sp and its unit. */
    fun hasPlus(width: Int, height: Int, fontScale: Float, number: Float) = width >= 220 &&
        height - EDGES - PLUS >= (number * NUMBER_LINE + LABEL * LINE) * fontScale
}
