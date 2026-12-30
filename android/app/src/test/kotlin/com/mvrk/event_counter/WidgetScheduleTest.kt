package com.mvrk.event_counter

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.time.LocalDate

class WidgetScheduleTest {
    /** widget_counts_test.dart tests the app with the same examples. */
    private val examples =
        JSONObject(File("../../test/features/events/widget_counts.json").readText()).getJSONArray("counts")

    private val today = LocalDate.of(2026, 12, 28)

    private fun entry(first: String, title: String, repeats: String? = "once"): JSONObject =
        JSONObject().put("d", first).put("t", title).put("e", "").apply { if (repeats != null) put("r", repeats) }

    private fun shown(vararg entries: JSONObject) =
        WidgetSchedule.countFor(JSONArray(entries.toList()).toString(), "days", today)

    @Test
    fun `a widget shows what the app counts`() {
        for (i in 0 until examples.length()) {
            val example = examples.getJSONObject(i)
            val schedule = JSONArray().put(entry(example.getString("first"), "Event", example.getString("repeats")))
            for (unit in listOf("days", "months", "years")) {
                val count = WidgetSchedule.countFor(
                    schedule.toString(), unit, LocalDate.parse(example.getString("today"))
                )!!
                assertEquals("$unit $example", example.getString(unit), "${count.number} ${count.unit}")
                val isPast = example.getString("is") == "since"
                assertEquals("$example", if (isPast) "since" else "left", count.direction)
                assertEquals("$example", example.getString("is") == "today", count.isToday)
            }
        }
    }

    @Test
    fun `a year from 29 February is full on 1 March if that was chosen`() {
        fun count(repeats: String, today: String) = WidgetSchedule.countFor(
            JSONArray().put(entry("2004-02-29", "Event", repeats)).toString(), "years", LocalDate.parse(today)
        )!!.let { "${it.number} ${it.unit} ${it.direction}" }
        assertEquals("23 years since", count("once", "2027-02-28"))
        assertEquals("22 years since", count("onceMarch", "2027-02-28"))
        assertEquals("23 years since", count("onceMarch", "2027-03-01"))
        assertEquals("24 years since", count("onceMarch", "2028-02-29"))
    }

    @Test
    fun `the soonest event is shown, today included`() {
        val trip = entry("2027-01-05", "trip")
        val birthday = entry("1990-12-30", "birthday", "yearly")
        assertEquals("birthday", shown(trip, birthday, entry("2026-12-27", "over"))?.title)
        assertEquals("now", shown(trip, birthday, entry("2026-12-28", "now"))?.title)
    }

    @Test
    fun `a number fits next to each other, however small the widget`() {
        // Roboto Bold: a digit is 0.58 as wide as the text is high.
        fun width(digits: Int, size: Float, scale: Float) = digits * 0.58f * size * scale
        for (width in listOf(40, 57, 80, 110, 172)) for (scale in listOf(1f, 1.3f, 2f)) for (digits in 1..5) {
            val size = WidgetSchedule.numberSize(digits, if (width >= 140) 54f else 38f, width, scale)
            assertTrue("$digits in $width at $scale", width(digits, size, scale) <= width - 24)
        }
        // As before where there is room.
        assertEquals(38f, WidgetSchedule.numberSize(2, 38f, 80, 1f))
        assertEquals(54f, WidgetSchedule.numberSize(3, 54f, 172, 1f))
    }

    @Test
    fun `a word of the label is not broken, however large the text`() {
        // Roboto Bold, the width of a capital letter in parts of the height.
        val words = mapOf("days since" to 2.84f, "months since" to 4.2f, "Nothing pinned" to 4.4f, "Today!" to 3.5f)
        for (width in listOf(57, 80, 110, 172)) for (scale in listOf(1f, 1.3f, 2f)) for ((label, word) in words) {
            val size = WidgetSchedule.labelSize(label, 11f, width, scale)
            assertTrue("$label in $width at $scale", word * size * scale <= (width - 24) * 1.01f)
        }
        assertEquals(11f, WidgetSchedule.labelSize("days since", 11f, 70, 1f))
    }

    @Test
    fun `with larger text, a widget has room for less`() {
        assertEquals(150f, WidgetSchedule.usualHeight(150, 1f))
        assertEquals(150f, WidgetSchedule.usualHeight(150, 0.85f))
        assertEquals(100f, WidgetSchedule.usualHeight(176, 2f))
    }

    @Test
    fun `the event that is shown can be opened, unless the list is an old one`() {
        val trip = entry("2027-01-05", "trip").put("i", "id of trip")
        val birthday = entry("1990-12-30", "birthday", "yearly").put("i", "id of birthday")
        assertEquals("id of birthday", shown(trip, birthday)?.id)
        val later = JSONArray(listOf(trip, birthday)).toString()
        assertEquals("id of trip", WidgetSchedule.countFor(later, "days", LocalDate.of(2026, 12, 31))?.id)
        assertNull(shown(entry("2027-01-05", "trip"))?.id)
    }

    @Test
    fun `the 29 February is where the user wants it in other years`() {
        val born = LocalDate.of(2004, 2, 29)
        fun next(repeats: String, year: Int, month: Int, day: Int) =
            WidgetSchedule.nextDay(born, repeats, LocalDate.of(year, month, day)).toString()
        assertEquals("2027-02-28", next("yearly", 2026, 12, 30))
        assertEquals("2027-03-01", next("yearlyMarch", 2026, 12, 30))
        assertEquals("2027-03-01", next("yearlyMarch", 2027, 3, 1))
        assertEquals("2028-02-29", next("yearlyMarch", 2027, 3, 2))
        assertEquals("2028-02-29", next("yearly", 2027, 3, 1))
    }

    @Test
    fun `if everything is over, the latest is shown`() {
        val count = shown(entry("2020-01-01", "old"), entry("2026-12-20", "recent"))!!
        assertEquals("recent 8 since", "${count.title} ${count.number} ${count.direction}")
    }

    @Test
    fun `nothing is shown without events, for damaged data and for an old list that has run out`() {
        assertNull(shown())
        assertNull(WidgetSchedule.countFor(null, "days", today))
        assertNull(WidgetSchedule.countFor("no list", "days", today))
        assertNull(shown(entry("no day", "x")))
        // Versions up to 1.3.0 listed every time of an event that repeats.
        assertNull(shown(entry("2026-12-01", "gym", null), entry("2026-12-08", "gym", null)))
    }

    @Test
    fun `a new event is counted before the app has run`() {
        val entry = entry("2026-12-29", "party").put("c", 5).put("p", "balloon")
        val before = JSONArray(listOf(entry("2027-01-05", "trip"))).toString()
        val shown = WidgetSchedule.countFor(WidgetSchedule.with(before, entry, false), "days", today)!!
        assertEquals("party", shown.title)
        assertEquals(5 to "balloon", shown.color to shown.picture)
        val hidden = WidgetSchedule.countFor(WidgetSchedule.with(null, entry, true), "days", today)!!
        assertEquals("", hidden.title)
        assertNull(hidden.color)
        assertNull(hidden.picture)
        assertEquals("party", WidgetSchedule.countFor(WidgetSchedule.with("{", entry, false), "days", today)?.title)
    }

    @Test
    fun `only a colour that was chosen stays`() {
        assertFalse(WidgetSchedule.keepsColour("nearest", "#CC5E6AD2"))
        assertFalse(WidgetSchedule.keepsColour("specific", "#FFC42F45"))
        assertTrue(WidgetSchedule.keepsColour("pinned", "#80000000"))
        assertTrue(WidgetSchedule.keepsColour(null, "#FF000000"))
    }
}
