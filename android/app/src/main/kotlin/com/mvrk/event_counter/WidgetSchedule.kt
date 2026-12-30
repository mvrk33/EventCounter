package com.mvrk.event_counter

import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import java.time.DateTimeException
import java.time.LocalDate
import java.time.temporal.ChronoUnit
import java.util.Locale

/** Works out what a widget shows today from the events the app stored for it. */
object WidgetSchedule {

    data class Count(
        val title: String,
        val emoji: String,
        val number: Int,
        val unit: String,
        val direction: String,
        val isToday: Boolean,
        /** Of the event, for opening it. Null if the list is from version 1.6.3 or older. */
        val id: String?,
        /** Of its card in the app, without alpha. Null if the list is from 1.8.1 or older. */
        val color: Int? = null,
        /** The name of its picture. */
        val picture: String? = null,
        val day: LocalDate? = null,
    )

    /**
     * [json] is a list of {d: first date as yyyy-MM-dd, t: title, e: emoji, r: recurrence, i: id,
     * c: colour, p: picture}.
     * Counts to the first day that has not passed, or from the last one. Returns null if there is nothing
     * to count.
     */
    fun countFor(json: String?, unit: String, today: LocalDate): Count? {
        if (json.isNullOrEmpty()) return null
        try {
            val list = JSONArray(json)
            val entries = (0 until list.length()).map(list::getJSONObject)
            val days = entries.map {
                nextDay(LocalDate.parse(it.getString("d")), it.optString("r"), today)
            }
            val index = days.indices.filter { !days[it].isBefore(today) }.minByOrNull { days[it].toEpochDay() }
                ?: days.indices.maxByOrNull { days[it].toEpochDay() }
                ?: return null
            val day = days[index]
            val isPast = day.isBefore(today)
            if (isPast && hasRunOut(entries)) return null

            val (from, to) = if (isPast) day to today else today to day
            val inMarch = isPast && entries[index].optString("r") == "onceMarch"
            val (number, shownUnit) = count(from, to, unit, inMarch)
            return Count(
                title = entries[index].getString("t"),
                emoji = entries[index].getString("e"),
                number = number,
                unit = if (number == 1) shownUnit.removeSuffix("s") else shownUnit,
                direction = if (isPast) "since" else "left",
                isToday = day == today,
                id = entries[index].optString("i").ifEmpty { null },
                color = if (entries[index].has("c")) entries[index].optInt("c") else null,
                picture = entries[index].optString("p").ifEmpty { null },
                day = day,
            )
        } catch (_: JSONException) {
        } catch (_: DateTimeException) {
        }
        return null
    }

    /**
     * The list [json] with a new event, until the app sends its own. While the app is locked, which
     * [isHidden] tells, it has no name.
     */
    fun with(json: String?, entry: JSONObject, isHidden: Boolean): String {
        val list = try {
            JSONArray(json ?: "[]")
        } catch (_: JSONException) {
            JSONArray()
        }
        val shown = JSONObject(entry.toString())
        if (isHidden) {
            shown.put("t", "").put("e", "🔒")
            shown.remove("c")
            shown.remove("p")
        }
        return list.put(shown).toString()
    }

    /**
     * Whether a widget keeps the colour it was given: only one that follows the next or a pinned event
     * and has another than the usual, which could be chosen up to 1.2.0. Others get that of their event.
     */
    fun keepsColour(mode: String?, colour: String) =
        mode != "specific" && !colour.equals("#CC5E6AD2", ignoreCase = true)

    /**
     * The size in sp in which a number of [digits] fits next to each other in a widget that is [width] dp
     * wide, at most [usual]. The smallest widget has room for two in the usual size only.
     */
    fun numberSize(digits: Int, usual: Float, width: Int, fontScale: Float): Float {
        // A bold digit is 0.58 as wide as the text is high.
        val fitting = (width - PADDING) / (digits * 0.6f) / fontScale
        // However small: without room for all digits, the last ones would be missing.
        return fitting.coerceAtMost(usual)
    }

    /**
     * The size in sp in which the longest word of a [label], shown in capitals, fits in one line. Broken
     * into pieces, it would push the number out of a small widget.
     */
    fun labelSize(label: String, usual: Float, width: Int, fontScale: Float): Float {
        val word = label.uppercase(Locale.ROOT).split(" ").maxOf { word ->
            word.sumOf { if (it == 'I') 0.3 else if (it in "MW") 0.9 else 0.68 }
        }
        return ((width - PADDING) / word.toFloat() / fontScale).coerceAtMost(usual)
    }

    /** As how high a widget of [height] dp counts if its text is larger than usual. */
    fun usualHeight(height: Int, fontScale: Float): Float =
        PADDING + (height - PADDING) / fontScale.coerceAtLeast(1f)

    /** On both sides together, in dp. */
    private const val PADDING = 24

    /** The same as EventModel.occurrenceOnOrAfter in the app. */
    fun nextDay(first: LocalDate, recurrence: String, today: LocalDate): LocalDate {
        if (!first.isBefore(today)) return first
        // Always from the first date, so that a 31st comes back after a shorter month.
        fun occurrence(n: Long) = when (recurrence) {
            "weekly" -> first.plusWeeks(n)
            "monthly" -> first.plusMonths(n)
            "yearly" -> first.plusYears(n)
            // From 29 February, which is 1 March in the other years.
            "yearlyMarch" -> first.minusDays(1).plusYears(n).plusDays(1)
            else -> first
        }
        val periods = when (recurrence) {
            "weekly" -> ChronoUnit.WEEKS.between(first, today)
            "monthly" -> calendarMonths(first, today)
            else -> (today.year - first.year).toLong()
        }
        val day = occurrence(periods)
        return if (day.isBefore(today)) occurrence(periods + 1) else day
    }

    /**
     * Versions up to 1.3.0 stored the coming days one by one and without recurrence. An event listed
     * more than once repeats, so it must not count up after the last of them.
     */
    private fun hasRunOut(entries: List<JSONObject>) =
        entries.none { it.has("r") } && entries.distinctBy { it.getString("t") }.size < entries.size

    private fun calendarMonths(from: LocalDate, to: LocalDate): Long =
        (to.year - from.year) * 12L + to.monthValue - from.monthValue

    /**
     * Falls back to a smaller unit while the count in [unit] is still zero, like the app. With [inMarch], a
     * year from 29 February is full on 1 March and not on 28 February.
     */
    fun count(from: LocalDate, to: LocalDate, unit: String, inMarch: Boolean = false): Pair<Int, String> {
        // Like the app, and unlike ChronoUnit: from January 31 to February 28 is a month.
        var months = calendarMonths(from, to)
        val last =
            if (inMarch) from.minusDays(1).plusMonths(months).plusDays(1) else from.plusMonths(months)
        if (last.isAfter(to)) months--
        if (unit == "years" && months >= 12) return (months / 12).toInt() to "years"
        if (unit != "days" && months > 0) return months.toInt() to "months"
        return ChronoUnit.DAYS.between(from, to).toInt() to "days"
    }
}
