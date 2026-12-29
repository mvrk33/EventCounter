package com.mvrk.event_counter

import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneId

class WidgetPlanTest {
    @get:Rule
    val folder = TemporaryFolder()

    /** widget_sync_test.dart tests the app with the same. */
    private val example = JSONObject(File("../../test/features/widgets/widget_plan.json").readText())
    private val berlin = ZoneId.of("Europe/Berlin")
    private val day = LocalDate.parse("2026-12-30")
    private val now = Instant.ofEpochMilli(5000)

    private fun plan(vararg habits: WidgetHabit, hidden: Boolean = false) =
        WidgetPlan(habits.toList(), hidden)

    private fun WidgetPlan.isDone(on: LocalDate = day) = on in habits.first().done

    @Test
    fun `it reads what the app sends, and the app reads its ticks`() {
        val plan = WidgetPlan.parse(example.getJSONObject("plan").toString())
        assertEquals(
            WidgetPlan(
                listOf(
                    WidgetHabit(
                        "a", "Read", "📚", "books", 6972354,
                        setOf(day.minusDays(2), day.minusDays(1)), mapOf(day.minusDays(1) to 1000L)
                    )
                ), false, 11812879, 210, 80,
                listOf(
                    ComingEntry(
                        "w#milestone:1000 days", day, "once", "Our wedding", "1000 days", day, "💍", "ring",
                        11084864, isMilestone = true, order = 0
                    )
                )
            ), plan
        )
        assertEquals(plan, WidgetPlan.parse(plan.toJson().toString()))
        val tick = plan.tick("1", "a", day, day, true, now)!!
        val expected = example.getJSONObject("tick")
        assertEquals(expected.keys().asSequence().toSet(), tick.keys().asSequence().toSet())
        for (key in expected.keys()) assertEquals(key, "${expected.get(key)}", "${tick.get(key)}")
    }

    @Test
    fun `a tick counts once, and the next tap takes it back`() {
        val open = plan(WidgetHabit("a"))
        val done = open.after(open.tick("1", "a", day, day, true, now)!!)
        assertTrue(done.isDone())
        // The same tap twice.
        assertNull(done.tick("2", "a", day, day, true, now))
        val undo = done.tick("3", "a", day, day, false, now)!!
        // At the same moment, but after it.
        assertEquals(5001, undo.getLong("at"))
        assertFalse(done.after(undo).isDone())
        assertNull(open.tick("4", "gone", day, day, true, now))
        assertNull(plan(WidgetHabit("a"), hidden = true).tick("5", "a", day, day, true, now))
    }

    @Test
    fun `an old tick does not undo what was done later in the app`() {
        val plan = plan(WidgetHabit("a", log = mapOf(day to 9000L)))
        val old = plan(WidgetHabit("a")).tick("1", "a", day, day, true, now)!!
        assertFalse(plan.after(old).isDone())
        // With the clock set back, a new tap still counts.
        assertTrue(plan.after(plan.tick("2", "a", day, day, true, now)!!).isDone())
    }

    @Test
    fun `a new day begins without ticks`() {
        val open = plan(WidgetHabit("a"))
        val done = open.after(open.tick("1", "a", day, day, true, now)!!)
        assertFalse(done.isDone(day.plusDays(1)))
        assertTrue(done.isDone())
    }

    @Test
    fun `a tap on the day before changes nothing`() {
        // Drawn before midnight, with a tick that the tap would take back.
        val plan = plan(WidgetHabit("a", done = setOf(day)))
        assertNull(plan.tick("1", "a", day, day.plusDays(1), false, now))
        assertNull(plan(WidgetHabit("a")).tick("2", "a", day, day.plusDays(1), true, now))
        // The same after a flight to the west.
        assertNull(plan.tick("3", "a", day, day.minusDays(1), false, now))
        assertTrue(plan.tick("4", "a", day.plusDays(1), day.plusDays(1), true, now) != null)
    }

    @Test
    fun `as many habits are listed as there is room for`() {
        assertEquals(3 to 0, WidgetPlan.fit(3, 3))
        assertEquals(2 to 2, WidgetPlan.fit(4, 3))
        assertEquals(1 to 0, WidgetPlan.fit(4, 1))
        assertEquals(1 to 0, WidgetPlan.fit(4, 0))
        assertEquals(0 to 0, WidgetPlan.fit(0, 0))
    }

    @Test
    fun `nothing is lost between a tap and the app`() {
        val files = WidgetFiles(folder.root)
        assertFalse(files.readPlan().isKnown)
        files.replacePlan(example.getJSONObject("plan").toString())
        files.add(files.readPlan().tick("1", "a", day, day, true, now)!!)
        files.add(JSONObject().put("id", "e").put("kind", "event"))
        // The app sends a plan that does not know of it yet.
        files.replacePlan(example.getJSONObject("plan").toString())
        assertTrue(WidgetFiles(folder.root).readPlan().isDone())
        files.confirm(listOf("1"))
        assertTrue(files.readPlan().isDone())
        assertEquals(listOf("e"), files.readInbox().map { it.getString("id") })
        assertThrows(JSONException::class.java) { files.replacePlan("{}") }
        assertTrue(files.readPlan().isDone())
        // Damaged files must not stop it.
        File(folder.root, "widget_plan.json").writeText("{")
        File(folder.root, "widget_inbox.jsonl").appendText("{\"id\":")
        assertFalse(files.readPlan().isKnown)
        assertEquals(1, files.readInbox().size)
    }

    // Reminders of new events

    private fun entry(vararg reminders: Pair<String, String>) = JSONObject().put("id", "e").put(
        "reminders", JSONArray(reminders.map { (at, day) ->
            JSONObject().put("id", 7).put("at", at).put("day", day).put("title", "Trip").put("body", "On")
        })
    )

    private fun time(text: String) = LocalDateTime.parse(text).atZone(berlin).toInstant()

    @Test
    fun `a new event is reminded of once until the app knows it`() {
        val trip = entry("2027-01-04T09:00" to "2027-01-05", "2027-01-05T09:00" to "2027-01-05")
        val before = QuickReminders.step(listOf(trip), time("2027-01-01T12:00"), berlin)
        assertEquals(0, before.show.size)
        assertEquals(time("2027-01-04T09:00"), before.nextTime)
        val first = QuickReminders.step(before.entries, before.nextTime!!, berlin)
        assertEquals(1, first.show.size)
        assertEquals(time("2027-01-05T09:00"), first.nextTime)
        // The phone was off until the evening.
        val second = QuickReminders.step(first.entries, time("2027-01-05T20:00"), berlin)
        assertEquals(1, second.show.size)
        assertEquals(0, QuickReminders.step(second.entries, time("2027-01-05T20:01"), berlin).show.size)
    }

    @Test
    fun `a day that has passed is not reminded of`() {
        val trip = entry("2027-01-05T09:00" to "2027-01-05", "nonsense" to "x")
        val step = QuickReminders.step(listOf(trip, JSONObject()), time("2027-01-06T08:00"), berlin)
        assertEquals(0, step.show.size)
        assertNull(step.nextTime)
    }
}
