package com.mvrk.event_counter

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneId

/** The widgets for the reminders that are due, a new event in one line, and habits in a row. */
class DueWidgetTest {
    @get:Rule
    val folder = TemporaryFolder()

    /** What the app sends: due_widget_test.dart checks that. */
    private val example = JSONObject(File("../../test/features/widgets/due_board.json").readText())
    private val zone = ZoneId.of("Asia/Kolkata")
    private fun time(text: String): Instant = LocalDateTime.parse(text).atZone(zone).toInstant()
    private val now = time("2026-12-30T09:41")
    private fun tick(task: String, slot: String, at: Instant = now, skipped: Boolean = false) =
        CareTick("${at.toEpochMilli()}-abcd", task, slot, skipped, at.toEpochMilli())

    private fun DueBoard.words(at: Instant = now) =
        items(at, zone).map { "${it.task.id} ${it.reminder.slot}" }

    private val board get() = DueBoard.parse(example)

    // What is due

    @Test
    fun `the open ones and those of later today are listed, the oldest first`() {
        assertEquals(
            listOf("nails 20261227", "plants 20261230", "pills 202612300800", "walk 202612301800"), board.words()
        )
        val items = board.items(now, zone)
        assertEquals("Cut Bruno's nails", items[0].task.title)
        assertEquals("scissors", items[0].task.picture)
        assertEquals(time("2026-12-30T00:00"), items[1].begin)
        // The names of this folder are hidden.
        assertTrue(items[3].task.isHidden)
        assertEquals("Dad", items[3].task.folder)
        assertNotNull(WidgetBoard(example).on(LocalDate.parse("2026-12-29")))
    }

    @Test
    fun `it is right on the days after, without the app`() {
        assertEquals(
            listOf("nails 20261227", "plants 20261230", "pills 202612302000", "walk 202612301800").sorted(),
            board.words(time("2026-12-31T00:01")).sorted()
        )
        // Something for every week stays open until the next one.
        assertTrue("plants 20270106" in board.words(time("2027-01-06T00:00")))
        assertTrue("plants 20261230" in board.words(time("2027-01-05T23:59")))
    }

    @Test
    fun `after a tick comes the next one, and one that counts from then`() {
        val pills = board.after(listOf(tick("pills", "202612300800")), zone)
        assertTrue("pills 202612302000" in pills.words())
        assertEquals(LocalDate.parse("2026-12-30"), pills.last)
        val nails = board.after(listOf(tick("nails", "20261227")), zone)
        assertFalse(nails.words().any { it.startsWith("nails") })
        // Three weeks from today.
        assertTrue("nails 20270120" in nails.words(time("2027-01-20T00:00")))
        // The same again changes nothing.
        assertEquals(nails.words(), nails.after(listOf(tick("nails", "20261227")), zone).words())
        assertFalse(nails.has("nails", "20261227"))
    }

    @Test
    fun `when all is done, it says what comes next`() {
        val done = board.after(
            listOf(
                tick("nails", "20261227"), tick("plants", "20261230"), tick("pills", "202612300800"),
                tick("pills", "202612302000"), tick("walk", "202612301800")
            ), zone
        )
        assertEquals(emptyList<String>(), done.words())
        assertEquals("pills", done.next(now, zone)!!.task.id)
        assertEquals(time("2026-12-31T08:00"), done.next(now, zone)!!.begin)
    }

    @Test
    fun `a course that is over is not due any more`() {
        val json = JSONObject("""{"tasks":{"a":{"t":"Cough syrup","s":["20261229"],"over":"2026-12-30T00:00"}}}""")
        assertEquals(listOf("a 20261229"), DueBoard.parse(json).words(time("2026-12-29T23:00")))
        assertEquals(emptyList<String>(), DueBoard.parse(json).words(time("2026-12-30T00:00")))
    }

    @Test
    fun `the name of a time says when it is`() {
        assertEquals("2026-12-30T08:05", DueBoard.reminderOf("a", "202612300805")!!.at)
        assertEquals("2026-12-30T09:00", DueBoard.reminderOf("a", "20261230")!!.at)
        assertEquals("2025-12-28T00:00:00Z", DueBoard.reminderOf("a", "h29448000")!!.at)
        for (wrong in listOf("", "h", "hello", "2026123", "20261332", "202612309900", "20261230ab00")) {
            assertNull(wrong, DueBoard.reminderOf("a", wrong))
        }
    }

    // Ticks

    private fun files() = CareFiles(folder.root)

    private fun plan() = CarePlan(
        mapOf(
            "pills" to CareTaskInfo("Pills", "", false, null, "halfHour", null),
            "nails" to CareTaskInfo("Nails", "", false, null, "daily", CareRepeat(3, "weeks", 540, false, null)),
        ),
        listOf(
            CareReminder("pills", "202612300800", "2026-12-30T08:00", shown = 1, last = time("2026-12-30T08:00").toEpochMilli()),
            CareReminder("pills", "202612302000", "2026-12-30T20:00"),
            CareReminder("nails", "20261227", "2026-12-27T09:00", shown = 1, last = time("2026-12-30T09:00").toEpochMilli()),
        )
    )

    /** As CareReceiver.refresh does, which stores what the ticks have changed. */
    private fun CareFiles.refresh() = writePlan(readPlan(zone))

    @Test
    fun `a tick counts once, like one of the notification`() {
        val files = files()
        files.writePlan(plan())
        assertTrue(files.addFromWidget(tick("pills", "202612300800"), "{}", zone))
        assertFalse(files.addFromWidget(tick("pills", "202612300800", now.plusSeconds(1)), "{}", zone))
        assertFalse(files.add(tick("pills", "202612300800", now.plusSeconds(2))))
        assertEquals(1, files.readInbox().size)
        // The notification goes, as it is not in the plan any more.
        assertEquals(setOf("nails"), files.readPlan(zone).current(now, zone).keys)
        assertEquals("done", files.readInbox().single().toJson().getString("action"))
    }

    @Test
    fun `it can be taken back, and the plan is as before`() {
        for (task in listOf("pills" to "202612300800", "nails" to "20261227")) {
            val files = CareFiles(folder.newFolder())
            files.writePlan(plan())
            files.addFromWidget(tick(task.first, task.second), "{}", zone)
            files.refresh()
            assertFalse(files.readPlan(zone).reminders.any { it.slot == task.second })
            val undo = files.undo("${now.toEpochMilli()}-wxyz", task.first, task.second, now, zone)
            assertNotNull(undo)
            files.refresh()
            files.refresh()
            // Also that it was shown, or it would ring again.
            assertEquals(plan().reminders.toSet(), files.readPlan(zone).reminders.toSet())
            // The app gets both, the tick first, as it may have saved it already.
            val inbox = files.readInbox()
            assertEquals(listOf("done", "undo"), inbox.map { it.toJson().getString("action") })
            assertTrue(inbox[1].id.substringBefore('-').toLong() > inbox[0].id.substringBefore('-').toLong())
            // Twice does nothing.
            assertNull(files.undo("1-wxyz", task.first, task.second, now, zone))
            assertEquals(emptyList<CareTick>(), files.pending())
        }
    }

    @Test
    fun `after that it can be ticked again`() {
        val files = files()
        files.writePlan(plan())
        files.addFromWidget(tick("nails", "20261227"), "{}", zone)
        files.undo("${now.toEpochMilli()}-wxyz", "nails", "20261227", now, zone)
        assertTrue(files.addFromWidget(tick("nails", "20261227"), "{}", zone))
        files.refresh()
        assertEquals("20270120", files.readPlan(zone).reminders.single { it.task == "nails" }.slot)
        // In the order in which it was done, also if all of it was in the same moment.
        val times = files.readInbox().map { it.id.substringBefore('-').toLong() }
        assertEquals(times.sorted().distinct(), times)
        // The app confirms all of it, and nothing changes.
        files.confirm(files.readInbox().map { it.id }, zone)
        assertEquals(emptyList<CareTick>(), files.readInbox())
        assertEquals("20270120", files.readPlan(zone).reminders.single { it.task == "nails" }.slot)
    }

    @Test
    fun `a reminder that does not ring is not in the plan, and can be ticked all the same`() {
        val files = files()
        files.writePlan(plan())
        assertTrue(files.addFromWidget(tick("plants", "20261230"), "{}", zone))
        assertFalse("plants 20261230" in board.after(files.pending(), zone).words())
        assertNotNull(files.undo("9-wxyz", "plants", "20261230", now, zone))
        assertTrue("plants 20261230" in board.after(files.pending(), zone).words())
        assertEquals(plan().reminders.toSet(), files.readPlan(zone).reminders.toSet())
    }

    @Test
    fun `what the app has saved stays done until it sends what is due`() {
        val boards = BoardFiles(folder.newFolder())
        boards.replace(JSONObject().put("due", example), false)
        val saved = tick("pills", "202612300800")
        boards.change("due") { it.put(DueBoard.TICKS, org.json.JSONArray(listOf(saved.toJson()))) }
        fun shown() = DueBoard.parse(boards.read("due", false)!!.json).words()
        assertTrue("pills 202612302000" in shown())
        // Also then it can be taken back.
        val undo = CareUndo(saved, emptyList(), "${example.getJSONObject("tasks").getJSONObject("pills")}")
        assertEquals(undo, CareUndo.parse("${undo.toJson()}"))
        boards.change("due") { DueActions.restore(it, undo) }
        assertTrue("pills 202612300800" in shown())
        // Not for a kind that is not there.
        boards.change("month") { it.put("a", 1) }
        assertNull(boards.read("month", false))
    }

    @Test
    fun `for a moment a tick stays where it was`() {
        val shown = "${example.getJSONObject("tasks").getJSONObject("nails")}"
        val done = CareUndo(tick("nails", "20261227"), emptyList(), shown)
        val left = board.after(listOf(done.tick), zone).items(now, zone)
        val items = DueBoard.withDone(left, listOf(done), zone)
        assertEquals("nails", items.first().task.id)
        assertEquals("Cut Bruno's nails", items.first().task.title)
        assertEquals(listOf(true, false, false, false), items.map { it.isDone })
        // Of its task nothing else, so that a second tap does not tick the next one.
        val pills = CareUndo(
            tick("pills", "202612300800"), emptyList(), "${example.getJSONObject("tasks").getJSONObject("pills")}"
        )
        val rest = board.after(listOf(pills.tick), zone).items(now, zone)
        assertEquals(1, DueBoard.withDone(rest, listOf(pills), zone).count { it.task.id == "pills" })

        assertTrue(DueActions.isNow(done.tick, now.plusSeconds(3)))
        assertFalse(DueActions.isNow(done.tick, now.plusSeconds(7)))
        assertFalse(DueActions.isNow(done.tick, now.minusSeconds(3600)))
    }

    @Test
    fun `while the app is locked, only how many are due is known`() {
        val hidden = JSONObject("$example")
        val tasks = hidden.getJSONObject("tasks")
        for (id in tasks.keys()) for (key in listOf("t", "e", "p", "c", "f")) tasks.getJSONObject(id).remove(key)
        val items = DueBoard.parse(hidden).items(now, zone)
        assertEquals(4, items.size)
        assertTrue(items.all { it.task.isHidden && it.task.title.isEmpty() && it.task.folder.isEmpty() })
    }

    // What fits

    private val sizes = listOf(40, 57, 73, 100, 110, 150, 168, 203, 250, 320, 350, 500, 700)
    private val scales = listOf(0.85f, 1f, 1.3f, 2f)

    @Test
    fun `reminders fit in every size`() {
        for (width in sizes) for (height in sizes) for (scale in scales) for (count in listOf(1, 2, 5, 30)) {
            val fit = DueFit.of(width, height, scale, count)
            val at = "$width x $height, $scale, $count: $fit"
            assertTrue(at, fit.rows in 1..count)
            val heading = if (fit.hasHeading) 10 + 14 * 1.4f * scale else 0f
            if (fit.rows > 1 || fit.hasHeading) assertTrue(at, heading + fit.rows * 48 <= height - 2 + 0.01f)
            if (fit.tile != null) assertTrue(at, fit.tile <= height - 8)
        }
        // As in the drawing.
        assertEquals(DueFit(true, 2, true, 38f), DueFit.of(350, 132, 1f, 2))
        assertEquals(DueFit(false, 1, true, null), DueFit.of(150, 40, 1f, 2))
        // All rows have words of the same size.
        assertEquals(14f, DueFit.size(listOf("Pills", "Nails"), 14f, 11f, 200), 0f)
        assertEquals(11f, DueFit.size(listOf("Pills", "Water the plants on the balcony"), 14f, 11f, 120), 0f)
    }

    @Test
    fun `the line for a new event says what it is in every size with room for words`() {
        for (width in sizes) for (height in sizes) for (scale in scales) {
            val fit = EntryFit.of(width, height, scale, 20)
            val at = "$width x $height, $scale: $fit"
            assertTrue(at, fit.plus >= 18 && fit.plus <= height - 12 && fit.plus <= width - 20)
            if (fit.hasTitle) assertTrue(at, fit.hasExample)
            if (fit.hasExample) assertTrue(at, fit.hasWords)
            if (fit.hasWords) assertTrue(at, fit.room >= 9 * 6)
        }
        val drawn = EntryFit.of(350, 64, 1f, 20)
        assertTrue(drawn.hasExample && !drawn.hasTitle && drawn.plus == 44f && drawn.picture == 28f)
        assertTrue(EntryFit.of(350, 110, 1f, 20).hasTitle)
        assertFalse(EntryFit.of(100, 40, 1f, 20).hasWords)
    }

    @Test
    fun `habits fit in every size, and can be hit with a finger`() {
        for (width in sizes) for (height in sizes) for (scale in scales) for (count in listOf(1, 3, 5, 9, 60)) {
            val fit = HabitRowFit.of(width, height, scale, count, 6)
            val at = "$width x $height, $scale, $count: $fit"
            assertTrue(at, fit.shown in 1..count)
            assertTrue(at, fit.columns >= 1 && fit.lines >= 1)
            assertTrue(at, fit.shown <= fit.lines * fit.columns)
            val words = if (fit.hasCount) fit.count + 10 else 0
            assertTrue(at, fit.columns * fit.pitch <= width - 20 - words + 1.01f)
            assertTrue(at, fit.pitch >= 48 || width < 68)
            assertTrue(at, fit.circle in 14f..fit.pitch)
            assertTrue(at, fit.lines == 1 || fit.lines * 48 <= height)
            // If some are missing, there is a place that says so, or only a single one at all.
            if (fit.shown < count) assertTrue(at, fit.shown < fit.lines * fit.columns || fit.lines * fit.columns == 1)
        }
        val drawn = HabitRowFit.of(350, 64, 1f, 5, 6)
        assertEquals(5, drawn.shown)
        assertTrue(drawn.hasCount && drawn.pitch > 53 && drawn.circle == 42f)
        assertTrue(HabitRowFit.of(350, 230, 1f, 5, 6).hasNames)
    }

    @Test
    fun `without room for all, habits that are done give their place to others, but not at once`() {
        val today = LocalDate.parse("2026-12-30")
        val time = now.toEpochMilli()
        fun habit(id: String, done: Long?) = WidgetHabit(
            id, done = if (done == null) emptySet() else setOf(today), log = if (done == null) emptyMap() else mapOf(today to done)
        )
        val habits = listOf(habit("a", time - 60_000), habit("b", null), habit("c", time - 500), habit("d", null))
        fun ids(count: Int) = HabitRowFit.choose(habits, count, today, time).map { it.id }.joinToString("")
        assertEquals("b", ids(1))
        assertEquals("bc", ids(2))
        assertEquals("bcd", ids(3))
        assertEquals("abcd", ids(4))
        assertEquals("bd", HabitRowFit.choose(habits, 2, today, time + 60_000).map { it.id }.joinToString(""))
    }
}
