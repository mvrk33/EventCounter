package com.mvrk.event_counter

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.time.LocalDate

class WidgetEventTest {
    /** What the app sends for them: event_widgets_test.dart tests it with the same. */
    private val example = JSONObject(File("../../test/features/widgets/event_boards.json").readText())
    private val today = LocalDate.parse("2026-12-30")

    private fun day(text: String) = LocalDate.parse(text)
    private fun event(id: String, first: String, repeats: String = "once", unit: String = "days") =
        WidgetEvent(id, day(first), repeats, unit = unit, title = id)

    @Test
    fun `days are counted without the app, on every day`() {
        val goa = event("goa", "2027-03-12")
        assertEquals("72 days", goa.on(today).text)
        assertEquals("in 72 days", goa.on(today).sentence)
        assertEquals("1 day", goa.on(day("2027-03-11")).text)
        assertEquals("Today", goa.on(day("2027-03-12")).text)
        assertEquals("1 day ago", goa.on(day("2027-03-13")).sentence)
        // Comes back.
        assertEquals("in 6 days", event("mum", "1990-01-05", "yearly").on(today).sentence)
        assertEquals("2 months", event("goa", "2027-03-12", unit = "months").on(today).text)
    }

    @Test
    fun `a wedding counts up if the user wants it, and still comes back`() {
        val wedding = event("wedding", "2024-04-07", "yearly").copy(isUp = true)
        assertEquals("997 days ago", wedding.on(today).sentence)
        assertEquals("in 98 days", WidgetEvent.ahead(listOf(wedding), today).single().on(today).sentence)
    }

    @Test
    fun `what comes next moves on, with what was added in a widget`() {
        val board = WidgetBoard(example.getJSONObject("three"))
        fun plan(vararg rows: ComingEntry) = WidgetPlan(rows = rows.toList())
        fun next(on: LocalDate, plan: WidgetPlan = plan()) = WidgetEvent.next(board, plan, on)!!.map { it.id }
        assertEquals(listOf("mum", "trip", "wedding"), next(today))
        assertEquals(listOf("trip", "wedding", "mum"), next(day("2027-01-06")))
        val added = ComingEntry("new", day("2027-01-01"), title = "Dentist")
        assertEquals("new", next(today, plan(added)).first())
        // The app left this one out, or has it already. Reminders and milestones are no events.
        assertEquals(
            3, next(today, plan(added.copy(order = 3), added.copy(id = "trip"), added.copy(id = "#care:x"),
                added.copy(id = "wedding#milestone:1000 days"))).size
        )
        // Before there is a board.
        assertEquals(listOf("new"), WidgetEvent.next(null, plan(added.copy(order = 3)), today)!!.map { it.id })
        assertNull(WidgetEvent.next(null, WidgetPlan(isKnown = false), today))
        // Added since the app was locked.
        assertEquals("", WidgetEvent.next(null, plan(added).copy(hidden = true), today)!!.single().title)
    }

    @Test
    fun `it reads what the app sends`() {
        val events = WidgetEvent.all(example.getJSONObject("three").getJSONArray("next"))
        val trip = events.single { it.id == "trip" }
        assertEquals("Goa trip", trip.title)
        assertEquals("desert_island", trip.picture)
        assertEquals("yearly", events.single { it.id == "mum" }.repeats)
        assertNull(WidgetEvent.parse(JSONObject()))
        assertNull(WidgetEvent.parse(null))
    }

    // Line of milestones.

    private val line = WidgetBoard(example.getJSONObject("line"))
    private fun stops(on: LocalDate) = LineStop.all(line.of("wedding")!!.on(on)!!)

    @Test
    fun `the line is that of the drawing`() {
        val shown = LineStop.window(stops(today), today, 4)
        assertEquals(listOf("500 days", "2 years", "1000 days", "3 years"), shown.map { it.label })
        assertEquals(
            listOf("2025", "7 Apr", "in 3 days", "2027"),
            shown.mapIndexed { i, stop -> stop.below(today, isNext = i == 2) }
        )
        assertEquals("today", shown[2].below(day("2027-01-02"), isNext = true))
        assertEquals("in 1 day", shown[2].below(day("2027-01-01"), isNext = true))
    }

    @Test
    fun `it moves on after the day of a milestone, without the app`() {
        fun next(on: LocalDate) = stops(on).first { !it.day.isBefore(on) }.label
        assertEquals("1000 days", next(day("2027-01-02")))
        assertEquals("3 years", next(day("2027-01-03")))
        assertNull(line.of("wedding")!!.on(day("2029-01-01")))
    }

    @Test
    fun `the next one is always on the line`() {
        val all = (1..6).map { LineStop("$it", today.plusDays(it * 10L - 25)) }
        fun shown(count: Int, on: LocalDate = today) = LineStop.window(all, on, count).joinToString("") { it.label }
        assertEquals("3", shown(1))
        assertEquals("23", shown(2))
        assertEquals("234", shown(3))
        assertEquals("1234", shown(4))
        assertEquals("123456", shown(6))
        assertEquals("1234", shown(4, today.minusDays(100)))
        assertEquals("3456", shown(4, today.plusDays(30)))
        assertEquals("", LineStop.window(emptyList(), today, 4).joinToString())
    }

    // What fits.

    private val sizes = listOf(40, 57, 73, 100, 110, 150, 168, 203, 250, 320, 350, 500, 700)
    private val scales = listOf(0.85f, 1f, 1.3f, 2f)
    private fun each(check: (Int, Int, Float, String) -> Unit) {
        for (width in sizes) for (height in sizes) for (scale in scales) {
            check(width, height, scale, "$width x $height, $scale")
        }
    }

    @Test
    fun `the words of the line fit in every size`() {
        each { width, height, scale, at ->
            val fit = LineFit.of(width, height, scale)
            val lines = (if (fit.hasLabels) 12 * 1.35f else 0f) + (if (fit.hasHeading) 14.5f * 1.35f else 0f) +
                (if (fit.hasDates) 11 * 1.35f else 0f) + (if (fit.hasNumber) 36 * 1.35f else 0f) + fit.space / scale
            assertTrue("$at: $fit", !fit.hasLabels || lines * scale + 34 <= height - 24)
            if (fit.points > 1) assertTrue("$at: $fit", (width - 28) / fit.points >= 72 * scale - 1)
        }
        assertEquals(LineFit(4, true, true, true, false, 12f), LineFit.of(350, 150, 1f))
        assertTrue(LineFit.of(350, 100, 1f).hasHeading)
        assertEquals(4, LineFit.of(320, 150, 1f).points)
    }

    @Test
    fun `days and name fit on a photo, which is dark behind them`() {
        for (days in listOf(event("a", "2027-01-01"), event("a", "2024-04-07"), event("a", "2026-12-30"), event("a", "1980-01-01"))) {
            each { width, height, scale, at ->
                val fit = PhotoFit.of(width, height, scale, days.on(today), 40)
                val text = "$at, ${days.first}: $fit"
                assertTrue(text, fit.number > 0)
                assertTrue(text, fit.words <= height - PhotoFit.EDGE + 0.1f)
                val unit = if (fit.hasUnit) days.on(today).unit.length * 14 * 0.57f * scale + 8 else 0f
                assertTrue(text, fit.text.length * 0.6f * fit.number * scale + unit <= width - 27.9f)
                assertTrue(text, !fit.hasButton || fit.words + 48 <= height)
            }
        }
        val drawn = PhotoFit.of(350, 190, 1f, event("a", "2024-04-07").on(today), 11)
        assertTrue(drawn.hasUnit && drawn.titleLines == 1 && drawn.hasButton)
        assertEquals("997", drawn.text)
        assertEquals(40f, drawn.number, 0f)
    }

    @Test
    fun `a photo is kept small, and not longer than needed`() {
        assertEquals(PhotoCut(0, 0, 4000, 3000, 0.24f, 4), PhotoCut.of(4000, 3000))
        // A panorama loses its ends, and what is small stays so.
        assertEquals(PhotoCut(4000, 0, 4000, 2000, 0.36f, 2), PhotoCut.of(12000, 2000))
        assertEquals(PhotoCut(0, 100, 100, 200, 1f, 1), PhotoCut.of(100, 400))
        for ((w, h) in listOf(1 to 1, 1 to 9000, 6000 to 8000, 719 to 721)) {
            val cut = PhotoCut.of(w, h)
            assertTrue("$cut", minOf(cut.width, cut.height) * cut.scale <= 720.5f && cut.width > 0 && cut.height > 0)
        }
    }

    @Test
    fun `the photo goes the day after its event, unless that comes back`() {
        val folder = File(System.getProperty("java.io.tmpdir"), "photo${System.nanoTime()}").apply { mkdirs() }
        try {
            val files = PhotoFiles(folder)
            files.setGone(true, today)
            assertTrue(folder.list()!!.isEmpty())
            File(folder, "photo.jpg").writeText("x")
            files.setGone(true, today)
            files.setGone(true, today)
            assertTrue(files.hasPhoto)
            // It was undone.
            files.setGone(false, today)
            files.setGone(true, today.plusDays(1))
            assertTrue(files.hasPhoto)
            files.setGone(true, today.plusDays(2))
            assertFalse(files.hasPhoto)
            assertTrue(folder.list()!!.isEmpty())
        } finally {
            folder.deleteRecursively()
        }
    }

    @Test
    fun `three cards stand beside or below each other, with a name where it fits`() {
        each { width, height, scale, at ->
            for (events in 1..3) {
                val fit = ThreeFit.of(width, height, scale, events)
                val text = "$at, $events: $fit"
                assertTrue(text, fit.cards in 1..events)
                assertTrue(text, fit.width * (if (fit.isColumn) 1 else fit.cards) <= width)
                assertTrue(text, fit.height * (if (fit.isColumn) fit.cards else 1) <= height)
                assertTrue(text, fit.number > 0)
                val words = (fit.number * 1.2f + (if (fit.hasUnit) 12 * 1.4f else 0f) + fit.titleLines * 13 * 1.4f) * scale
                assertTrue(text, words <= fit.height - 2 * fit.edge + 0.1f)
                for (first in listOf("2027-01-02", "2024-04-07", "2026-12-30")) {
                    val number = fit.number(event("a", first).on(today), scale)
                    val room = fit.width - 2 * fit.edge - if (number.hasPicture) fit.picture + 4 else 0f
                    assertTrue("$text, $number", number.size > 0 && number.text.length * 0.6f * number.size * scale <= room + 0.1f)
                }
            }
        }
        // As in the drawing.
        val drawn = ThreeFit.of(350, 124, 1f, 3)
        assertTrue(!drawn.isColumn && drawn.cards == 3 && drawn.hasUnit && drawn.titleLines >= 1)
        assertEquals(ThreeFit.Number("72", 32f, true), drawn.number(event("a", "2027-03-12").on(today), 1f))
        assertTrue(ThreeFit.of(150, 300, 1f, 3).let { it.isColumn && it.cards == 3 })
        // Low, the unit is beside the number.
        assertEquals("72 days", ThreeFit.of(350, 60, 1f, 3).number(event("a", "2027-03-12").on(today), 1f).text)
    }

    @Test
    fun `a folder has lines, or rows for a finger if it is large`() {
        each { width, height, scale, at ->
            for (events in listOf(0, 1, 2, 9)) {
                val fit = FolderFit.of(width, height, scale, events)
                val name = 18 * 1.4f * scale + 4
                val rows = fit.rows * if (fit.isLarge) maxOf(48f, 14 + 21 * scale) else 13 * 1.4f * scale + 3
                val below = if (fit.isLarge) 0f else fit.picture ?: 0f
                if (fit.rows > 0) assertTrue("$at, $events: $fit", fit.tab + 24 + name + rows + below <= height + 0.1f)
            }
        }
        val drawn = FolderFit.of(168, 168, 1f, 2)
        assertEquals(2, drawn.rows)
        assertTrue(drawn.picture!! >= 40 && !drawn.isLarge && drawn.tab == 16)
        assertTrue(FolderFit.of(350, 300, 1f, 5).isLarge)
    }

    @Test
    fun `a long name is cut, but never its days`() {
        fun line(name: String, days: String, room: Int, scale: Float): Pair<String, Float> {
            val size = FolderFit.size(listOf("$name, $days"), room, scale)
            return FolderFit.line(name, days, size, room, scale) to size
        }
        assertEquals("Mum, in 6 days" to 13f, line("Mum", "in 6 days", 140, 1f))
        assertEquals("Mum, in 6 days", line("Mum", "in 6 days", 82, 1f).first)
        for (scale in scales) for (room in listOf(72, 82, 140, 300)) {
            val (text, size) = line("The birthday of my grandmother in Hyderabad", "in 80 days", room, scale)
            assertTrue("$text $size", text.endsWith("in 80 days"))
            assertTrue("$text $size, $scale, $room", text.length * 0.57f * size * scale <= room + 0.5f)
        }
        // All lines of a folder have the same size.
        assertEquals(13f, FolderFit.size(emptyList(), 140, 1f), 0f)
    }

    @Test
    fun `large text gets smaller before a name goes`() {
        fun three(scale: Float) = fitText(scale, { ThreeFit.of(350, 60, it, 3) }) { it.titleLines > 0 }
        assertTrue(three(2f).first.titleLines > 0 && three(2f).second < 2f)
        assertEquals(1f, three(1f).second, 0f)
        assertEquals(2f, fitText(2f, { ThreeFit.of(350, 200, it, 3) }) { it.titleLines > 0 }.second, 0f)
        // Nothing helps: the smallest.
        assertEquals(1f, fitText(2f, { it }) { false }.second, 0f)
    }
}
