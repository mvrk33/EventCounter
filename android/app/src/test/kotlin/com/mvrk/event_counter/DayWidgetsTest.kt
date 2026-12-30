package com.mvrk.event_counter

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.time.LocalDate
import java.time.YearMonth

/** What you wait for, the month, and something special today. */
class DayWidgetsTest {
    /** What the app sends for them: day_widgets_test.dart tests it with the same. */
    private val example = JSONObject(File("../../test/features/widgets/day_boards.json").readText())

    private fun day(text: String) = LocalDate.parse(text)

    private val sizes = listOf(40, 57, 73, 100, 110, 150, 168, 203, 250, 320, 350, 500, 700)
    private val scales = listOf(0.85f, 1f, 1.3f, 2f)

    // What you wait for.

    private fun wait(series: String, on: String): JSONObject? =
        WidgetBoard(example.getJSONObject("wait")).of(series)!!.on(day(on))
    private fun count(series: String, on: String): WaitCount? = wait(series, on)?.let(WaitDay::parse)?.on(day(on))

    @Test
    fun `the days until a river, also without the app`() {
        val river = "pushkaralu-godavari"
        assertEquals(WaitCount("178", "days", false, "26 June 2027"), count(river, "2026-12-30"))
        // Further west, it is still yesterday.
        assertEquals("179", count(river, "2026-12-29")!!.number)
        assertEquals(WaitCount("1", "day", false, "26 June 2027"), count(river, "2027-06-25"))
        assertEquals(WaitCount(null, "", true, "26 June 2027", "7 July"), count(river, "2027-06-26"))
        assertEquals(WaitCount(null, "", false, "26 June 2027", "7 July"), count(river, "2027-07-06"))
        assertNull(count(river, "2027-07-07")!!.until)
        // Then the next time, of which only the month is known.
        assertEquals(WaitCount("2039", "", false, "June 2039"), count(river, "2027-07-08"))
        assertTrue(wait(river, "2039-07-01")!!.optBoolean("over"))
        assertNull(count(river, "2039-07-01"))
    }

    @Test
    fun `of some only the year is known`() {
        assertEquals(WaitCount("2033", "", false, null), count("kumbh-haridwar", "2027-04-21"))
        assertNull(WaitDay.parse(JSONObject("{}")))
        // From the list to choose from: over, before the app has run again.
        assertNull(WaitDay.parse(JSONObject("""{"d":"2027-04-07","e":"2027-04-07"}"""))!!.on(day("2027-04-08")))
    }

    @Test
    fun `the number and the name fit in every size`() {
        for (title in listOf("Holi", "Total eclipse of the Sun", "International Women's Day"))
            for (number in listOf("6", "178", "Today")) for (width in sizes) for (height in sizes) for (scale in scales) {
                val fit = WaitFit.of(width, height, scale, title, number)
                val at = "$title $number $width x $height, $scale: $fit"
                assertTrue(at, fit.numberRoom > 0 && fit.words > 0)
                val name = fit.titleLines * fit.title * 1.4f * scale
                val unit = if (fit.hasUnit) 13 * 1.4f * scale else 0f
                val date = if (fit.hasDate) WaitFit.DATE * 1.4f * scale else 0f
                if (fit.isWide) {
                    assertTrue(at, name + date <= height - 16 + 0.1f)
                    assertTrue(at, fit.words + fit.numberRoom + fit.picture <= width - 34)
                } else if (height > 40) {
                    assertTrue(at, name + unit + date + minOf(fit.number, 24f) * 1.2f * scale <= height - 28 + 0.1f || !fit.hasUnit)
                    assertTrue(at, fit.picture + fit.numberRoom <= width - 28 + 0.1f)
                    assertTrue(at, fit.picture <= height - 28 - name - date + 0.1f)
                }
            }
        // As in the drawing.
        val drawn = WaitFit.of(168, 168, 1f, "Godavari Pushkaralu", "178")
        assertEquals(2, drawn.titleLines)
        assertTrue(drawn.hasUnit && drawn.hasDate && drawn.picture >= 40 && drawn.number >= 34)
        assertTrue(WaitFit.of(350, 100, 1f, "Diwali", "303").isWide)
    }

    // The month.

    private val board = WidgetBoard(example.getJSONObject("month"))

    @Test
    fun `the weeks of a month begin on Monday and are full`() {
        val january = MonthDays.weeks(YearMonth.of(2027, 1))
        assertEquals(day("2026-12-28"), january.first().first())
        assertEquals(day("2027-01-31"), january.last().last())
        assertEquals(5, january.size)
        assertEquals(4, MonthDays.weeks(YearMonth.of(2027, 2)).size)
        assertEquals(6, MonthDays.weeks(YearMonth.of(2027, 5)).size)
        assertTrue(january.all { it.size == 7 })
    }

    @Test
    fun `the days of the user are in every month, also those that come back`() {
        fun marks(month: YearMonth) = MonthDays.weeks(month).flatten().let { days ->
            MonthDays.marks(MonthDays.events(board, WidgetPlan()), days.first(), days.last())
        }
        val january = marks(YearMonth.of(2027, 1))
        assertEquals(
            listOf("2026-12-31", "2027-01-02", "2027-01-05", "2027-01-16").map(::day), january.keys.sorted()
        )
        assertEquals("wedding#milestone:1000 days", january[day("2027-01-02")]!!.single().id)
        assertEquals("Mum's birthday", january[day("2027-01-05")]!!.single().title)
        // What is over stays in its month.
        assertTrue(day("2026-12-04") in marks(YearMonth.of(2026, 12)))
        assertEquals(setOf(day("2028-01-05")), marks(YearMonth.of(2028, 1)).keys)
    }

    @Test
    fun `an event of every week has all its days, and none before the first`() {
        val event = WidgetEvent("a", day("2027-01-13"), "weekly")
        val marks = MonthDays.marks(listOf(event), day("2026-12-28"), day("2027-01-31"))
        assertEquals(listOf("2027-01-13", "2027-01-20", "2027-01-27").map(::day), marks.keys.sorted())
        // The 31st, or the last day of the month.
        val monthly = MonthDays.marks(
            listOf(WidgetEvent("b", day("2026-10-31"), "monthly")), day("2027-01-25"), day("2027-03-31")
        )
        assertEquals(listOf("2027-01-31", "2027-02-28", "2027-03-31").map(::day), monthly.keys.sorted())
    }

    @Test
    fun `what was added in a widget is marked, and before the first board all that comes up`() {
        val added = ComingEntry("new", day("2027-01-20"), title = "Dentist")
        val loss = ComingEntry("x#milestone:7 years", day("2027-01-08"), title = "Grandpa passed away", order = 2)
        val thousand = loss.copy(id = "w#milestone:1000 days", title = "Our wedding", about = "1000 days", isMilestone = true)
        fun ids(board: WidgetBoard?, plan: WidgetPlan) = MonthDays.events(board, plan).map { it.id }
        assertTrue("new" in ids(board, WidgetPlan(rows = listOf(added))))
        // The app has left this one out since.
        assertFalse("old" in ids(board, WidgetPlan(rows = listOf(added.copy(id = "old", order = 3)))))
        val plan = WidgetPlan(rows = listOf(added, loss, thousand))
        assertEquals(listOf("new", "w#milestone:1000 days"), ids(null, plan))
        assertEquals("1000 days: Our wedding", MonthDays.events(null, plan).last().title)
        assertTrue(MonthDays.events(null, plan.copy(hidden = true)).all { it.title.isEmpty() && it.color == null })
    }

    @Test
    fun `the month fits in every size, or today alone`() {
        for (width in sizes) for (height in sizes) for (scale in scales) for (weeks in 4..6) {
            val fit = MonthFit.of(width, height, scale, weeks)
            val at = "$width x $height, $scale, $weeks: $fit"
            if (!fit.hasGrid) {
                assertTrue(at, fit.number >= 12 && fit.number * 1.2f <= maxOf(height - 16f, 14.5f) + 0.1f)
                continue
            }
            val room = height - 28 - 26.5f * 1.4f * scale - fit.rows * maxOf(48f, 14 * 1.4f * scale + 8)
            assertTrue(at, fit.mark in fit.digits * scale * 1.2f..(width - 24) / 7f)
            assertTrue(at, fit.mark * weeks <= room + 0.1f)
        }
        // As in the drawing.
        val drawn = MonthFit.of(350, 214, 1f, 5)
        assertEquals(13f, drawn.digits, 0f)
        assertTrue(drawn.hasGrid && drawn.mark >= 24 && drawn.rows == 0)
        assertTrue(MonthFit.of(350, 400, 1f, 5).rows >= 3)
        assertFalse(MonthFit.of(100, 100, 1f, 5).hasGrid)
    }

    // Something special today.

    @Test
    fun `the lines of a text are counted by its words`() {
        assertEquals(1, TextLines.count("Holi", 10f, 100))
        assertEquals(2, TextLines.count("Total eclipse of the Sun", 10f, 100))
        assertEquals(3, TextLines.count("Internationalisation of it", 10f, 60))
    }

    @Test
    fun `the title is never cut off where there is room, and a text is whole or not there`() {
        val text = "Born in Mumbai, he wrote The Jungle Book, born 30 December 1865."
        val more = "Every morning something new"
        for (title in listOf("Onam", "The greatest conjunction in 400 years"))
            for (width in sizes) for (height in sizes) for (scale in scales) {
                val fit = SpecialFit.of(width, height, scale, title, text, more)
                val at = "$title $width x $height, $scale: $fit"
                assertTrue(at, fit.titleLines >= 1 && fit.words > 0)
                val high = (fit.titleLines * fit.title + (if (fit.hasHeading) 12.5f else 0f) +
                    fit.textLines * 12.5f) * 1.4f * scale + if (fit.isTall) fit.picture else 0f
                if (fit.isWhole) assertTrue(at, high <= height - (if (fit.isTall) 28 else 16) + 0.1f || height <= 57)
                if (fit.hasText) assertTrue(at, fit.textLines >= TextLines.count(text, 12.5f * scale, fit.words))
            }
        // As in the drawing.
        val drawn = SpecialFit.of(350, 132, 1f, "You share it with A. P. J. Abdul Kalam", text, more)
        assertTrue(!drawn.isTall && drawn.picture == 54f && drawn.hasHeading && drawn.textLines > 0)
        assertEquals(2, drawn.titleLines)
        assertTrue(SpecialFit.of(110, 110, 1f, "Onam", text, more).isWhole)
    }
}
