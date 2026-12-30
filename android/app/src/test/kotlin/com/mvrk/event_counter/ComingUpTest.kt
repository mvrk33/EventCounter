package com.mvrk.event_counter

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate

class ComingUpTest {
    private val today = LocalDate.parse("2026-12-30")

    private fun entry(id: String, day: String, order: Int = 0, repeats: String = "once") = ComingEntry(
        id, LocalDate.parse(day), repeats, title = "Name", about = "about", emoji = "🎂", picture = "ring",
        isMilestone = "#milestone:" in id, order = order,
    )

    private fun rows(
        vararg entries: ComingEntry, on: LocalDate = today, limit: Int = 9,
        card: Pair<String, LocalDate?>? = null, isChosen: Boolean = false,
    ) = ComingUp.rows(WidgetPlan(rows = entries.toList()), on, limit, card, isChosen).map { it.entry.id }

    // What is listed

    @Test
    fun `by day and then in the order of the app, without what is over`() {
        assertEquals(
            listOf("birthday", "a", "b", "#care:c", "trip"),
            rows(
                entry("#care:c", "2027-01-05", order = 5), entry("b", "2027-01-05", order = 2),
                entry("a", "2027-01-05", order = 1), entry("trip", "2027-03-12"), entry("over", "2026-12-29"),
                entry("birthday", "1960-12-30", repeats = "yearly"),
            )
        )
    }

    @Test
    fun `it moves on by itself`() {
        val all = arrayOf(
            entry("w#milestone:1000 days", "2026-12-30"), entry("w#milestone:3 years", "2027-04-04"),
            entry("w#milestone:4 years", "2028-04-04"), entry("bins", "2026-12-30", 1, "weekly"),
            entry("#care:c", "2026-12-30", 2),
        )
        // Of an event only the next milestone, as in the app.
        assertEquals(listOf("w#milestone:1000 days", "bins", "#care:c"), rows(*all))
        assertEquals(listOf("bins", "w#milestone:3 years"), rows(*all, on = today.plusDays(1)))
        val next = ComingUp.rows(WidgetPlan(rows = all.toList()), today.plusDays(1), 9).first()
        assertEquals(LocalDate.parse("2027-01-06"), next.day)
        assertEquals(6 to "days", next.number to next.unit)
    }

    @Test
    fun `it counts in the unit of the app, or in that of the event`() {
        val wedding = entry("w", "2029-08-30")
        val inDays = entry("d", "2029-08-30", 1).copy(unit = "days")
        fun counts(unit: String) = ComingUp.rows(WidgetPlan(rows = listOf(wedding, inDays), unit = unit), today, 9)
            .map { "${it.number} ${it.unit}" }
        assertEquals(listOf("32 months", "974 days"), counts("months"))
        assertEquals(listOf("2 years", "974 days"), counts("years"))
        assertEquals(inDays, ComingEntry.parse(JSONObject(inDays.toJson().toString())))
        assertEquals(wedding, ComingEntry.parse(JSONObject(wedding.toJson().toString())))
    }

    @Test
    fun `what is on the card is not listed again`() {
        val wedding = entry("w", "2024-01-05", repeats = "yearly")
        val milestone = entry("w#milestone:1000 days", "2026-12-31")
        val trip = entry("trip", "2027-01-05", 1)
        val all = arrayOf(wedding, milestone, trip)
        // The next one is the milestone, and the day of the wedding still follows.
        assertEquals(listOf("w", "trip"), rows(*all, card = "w" to milestone.first))
        // A chosen one stays on the card, also if it counts the days since.
        assertEquals(
            listOf("w#milestone:1000 days", "trip"), rows(*all, card = "w" to wedding.first, isChosen = true)
        )
        assertEquals(listOf("w#milestone:1000 days"), rows(*all, limit = 1))
    }

    @Test
    fun `it counts in days or in the largest unit`() {
        fun count(day: String, unit: String) =
            ComingUp.rows(WidgetPlan(rows = listOf(entry("a", day)), unit = unit), today, 1).single()
                .let { "${it.number} ${it.unit}" }
        assertEquals("1 day", count("2026-12-31", "days"))
        assertEquals("72 days", count("2027-03-12", "days"))
        assertEquals("2 months", count("2027-03-12", "years"))
        assertEquals("1 year", count("2027-12-30", "years"))
        assertEquals("6 days", count("2027-01-05", "years"))
        assertTrue(ComingUp.rows(WidgetPlan(rows = listOf(entry("a", "2026-12-30"))), today, 1).single().isToday)
    }

    @Test
    fun `while the app is locked there are no names`() {
        val plan = WidgetPlan(rows = listOf(entry("a", "2027-01-05")), hidden = true)
        // Also not of one that was added in a widget.
        val item = JSONObject().put("id", "b").put("entry", entry("b", "2027-01-06").toJson())
        val rows = ComingUp.rows(plan.after(item), today, 9)
        assertEquals(listOf("a", "b"), rows.map { it.entry.id })
        for (row in rows) {
            assertEquals("", row.entry.title + row.entry.about + row.entry.emoji + row.entry.picture)
        }
        // Once, if the app has it as well.
        assertEquals(1, WidgetPlan(rows = listOf(entry("b", "2027-01-06"))).after(item).rows.size)
    }

    @Test
    fun `turns 60 is only true once`() {
        val birthday = entry("b", "1967-01-05", repeats = "yearly")
            .copy(about = "turns 60", aboutDay = LocalDate.parse("2027-01-05"))
        fun about(on: LocalDate) = ComingUp.rows(WidgetPlan(rows = listOf(birthday)), on, 1).single().entry.about
        assertEquals("turns 60", about(today))
        assertEquals("", about(LocalDate.parse("2027-01-06")))
    }

    // How much fits

    private fun layout(width: Int, height: Int, scale: Float = 1f, list: Boolean = false, may: Boolean = true) =
        EventLayout.of(width, height, scale, list, may).let { "${it.place} ${it.rows}" }

    @Test
    fun `small it is the card, and larger there are rows below or beside it`() {
        assertEquals("CARD 0", layout(60, 60))
        assertEquals("CARD 0", layout(120, 400))
        assertEquals("CARD 0", layout(172, 172))
        assertEquals("CARD 0", layout(300, 180))
        assertEquals("ABOVE 1", layout(300, 190))
        assertEquals("ABOVE 2", layout(300, 270))
        assertEquals("ABOVE 6", layout(360, 500))
        assertEquals("BESIDE 2", layout(360, 130))
        assertEquals("BESIDE 2", layout(420, 130))
        assertEquals("BESIDE 3", layout(360, 190))
        // Large text needs more room.
        assertEquals("ABOVE 1", layout(300, 270, scale = 2f))
        assertEquals("CARD 0", layout(360, 130, scale = 2f))
    }

    @Test
    fun `two cells wide there are rows as well, smaller ones`() {
        for (width in listOf(160, 172, 239)) assertEquals("ABOVE 4", layout(width, 350))
        assertEquals("ABOVE 1", layout(172, 190))
        assertTrue(EventLayout.of(172, 350, 1f, isList = false, mayList = true).isCompact)
        assertFalse(EventLayout.of(300, 350, 1f, isList = false, mayList = true).isCompact)
        // The list beside a card is narrower than the widget.
        assertTrue(EventLayout.of(360, 130, 1f, isList = false, mayList = true).isCompact)
        assertFalse(EventLayout.of(420, 130, 1f, isList = false, mayList = true).isCompact)
    }

    @Test
    fun `a small row has the date only if all of it fits`() {
        val row = ComingUp.rows(WidgetPlan(rows = listOf(entry("a", "2027-01-05"))), today, 1).single()
        assertEquals("about, Tue 5 Jan", row.detail("Tue 5 Jan", isCompact = false, room = 0, size = 13f))
        assertEquals("Tue 5 Jan", row.detail("Tue 5 Jan", isCompact = true, room = 60, size = 12f))
        assertEquals(null, row.detail("Tue 5 Jan 2029", isCompact = true, room = 60, size = 12f))
        assertEquals(null, row.detail("Tue 5 Jan", isCompact = true, room = 60, size = 24f))
    }

    @Test
    fun `the year is only shown if it could be another one`() {
        fun hasYear(day: String, on: String = "2026-12-30") =
            ComingUp.rows(WidgetPlan(rows = listOf(entry("a", day))), LocalDate.parse(on), 1).single().hasYear
        assertFalse(hasYear("2026-12-30"))
        assertFalse(hasYear("2027-01-05"))
        assertFalse(hasYear("2027-03-12"))
        assertFalse(hasYear("2026-12-31", on = "2026-01-01"))
        // As quietDate: 329 days ahead, and 330.
        assertFalse(hasYear("2027-11-24"))
        assertTrue(hasYear("2027-11-25"))
        assertTrue(hasYear("2028-04-04"))
    }

    // The card

    @Test
    fun `the unit is always below the number, and the plus goes first`() {
        // As they are drawn: a line of the number, its unit, and the name.
        fun needed(number: Float, scale: Float, lines: Int) = (number * 1.2f + (13 + 15 * lines) * 1.35f) * scale
        for (height in 100..400 step 4) for (scale in listOf(1f, 1.15f, 1.3f)) for (lines in 1..2) {
            val number = minOf(48f, CardFit.number(height, scale, lines))
            assertTrue("$height $scale", needed(number, scale, lines) <= height - 24 + 0.01f)
            if (CardFit.hasPlus(300, height, scale, number)) {
                assertTrue("$height $scale", needed(number, scale, 0) <= height - 24 - 48 + 0.01f)
            }
        }
        // The card above a list, also for large text.
        for (scale in listOf(1f, CardFit.MAX_SCALE)) {
            val number = minOf(48f, CardFit.number(EventLayout.CARD_HEIGHT, scale, 1))
            assertTrue("$number", number >= 24f)
            assertFalse(CardFit.hasPlus(360, EventLayout.CARD_HEIGHT, scale, number))
        }
        assertTrue(CardFit.hasPlus(300, 180, 1f, 48f))
        assertFalse(CardFit.hasPlus(180, 180, 1f, 48f))
    }

    @Test
    fun `only the list has the whole height`() {
        assertEquals("LIST 4", layout(300, 270, list = true))
        assertEquals("LIST 1", layout(300, 60, list = true))
        // Too small for words.
        assertEquals("CARD 0", layout(60, 270, list = true))
        assertEquals("LIST 4", layout(300, 270, list = true, may = false))
    }

    @Test
    fun `one from an older version looks as before until it is made larger`() {
        assertEquals("CARD 0", layout(360, 220, may = false))
        assertFalse(EventLayout.isLarger("360x220", "360x220"))
        assertFalse(EventLayout.isLarger("372x214", "360x220"))
        assertFalse(EventLayout.isLarger("180x110", "360x220"))
        assertTrue(EventLayout.isLarger("360x330", "360x220"))
        assertTrue(EventLayout.isLarger("180x110", "0x0"))
        // Its size is not known yet.
        assertFalse(EventLayout.isLarger("360x220", null))
        assertFalse(EventLayout.isLarger("0x0", "0x0"))
    }

    @Test
    fun `the heading of the habits gives way to the first of them`() {
        assertEquals(false to 1, WidgetPlan.habitRoom(56, 52, 1f))
        assertEquals(true to 1, WidgetPlan.habitRoom(110, 52, 1f))
        assertEquals(true to 3, WidgetPlan.habitRoom(210, 52, 1f))
        assertEquals(false to 1, WidgetPlan.habitRoom(0, 52, 1f))
    }
}
