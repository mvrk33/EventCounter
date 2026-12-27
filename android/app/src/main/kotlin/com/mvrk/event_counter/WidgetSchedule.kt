package com.mvrk.event_counter

import org.json.JSONArray
import org.json.JSONException
import java.time.DateTimeException
import java.time.LocalDate
import java.time.temporal.ChronoUnit

/** Works out what a widget shows today from the days the app stored for it. */
object WidgetSchedule {

    data class Count(
        val title: String,
        val emoji: String,
        val number: Int,
        val unit: String,
        val direction: String,
        val isToday: Boolean,
    )

    /**
     * [json] is a list of {d: yyyy-MM-dd, t: title, e: emoji}, soonest first. Counts to the first
     * day that has not passed, or from the last one. Returns null if there is nothing to count.
     */
    fun countFor(json: String?, unit: String, today: LocalDate): Count? {
        if (json.isNullOrEmpty()) return null
        try {
            val entries = JSONArray(json)
            for (i in 0 until entries.length()) {
                val entry = entries.getJSONObject(i)
                val day = LocalDate.parse(entry.getString("d"))
                if (day.isBefore(today) && i < entries.length() - 1) continue

                val isPast = day.isBefore(today)
                val (from, to) = if (isPast) day to today else today to day
                val (number, shownUnit) = count(from, to, unit)
                return Count(
                    title = entry.getString("t"),
                    emoji = entry.getString("e"),
                    number = number,
                    unit = if (number == 1) shownUnit.removeSuffix("s") else shownUnit,
                    direction = if (isPast) "since" else "left",
                    isToday = day == today,
                )
            }
        } catch (_: JSONException) {
        } catch (_: DateTimeException) {
        }
        return null
    }

    /** Falls back to a smaller unit while the count in [unit] is still zero, like the app. */
    private fun count(from: LocalDate, to: LocalDate, unit: String): Pair<Int, String> {
        if (unit == "years") {
            val years = ChronoUnit.YEARS.between(from, to).toInt()
            if (years > 0) return years to "years"
        }
        if (unit != "days") {
            val months = ChronoUnit.MONTHS.between(from, to).toInt()
            if (months > 0) return months to "months"
        }
        return ChronoUnit.DAYS.between(from, to).toInt() to "days"
    }
}
