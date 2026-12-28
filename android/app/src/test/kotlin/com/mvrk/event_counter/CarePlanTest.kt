package com.mvrk.event_counter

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
import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneId
import java.time.temporal.ChronoUnit

class CarePlanTest {
    @get:Rule
    val folder = TemporaryFolder()

    private val berlin = ZoneId.of("Europe/Berlin")
    private val examples = JSONObject(File("../../test/features/care/care_reminders.json").readText())

    private fun time(text: String, zone: ZoneId = berlin): Instant =
        LocalDateTime.parse(text).atZone(zone).toInstant()

    private fun task(again: String = "off", repeat: CareRepeat? = null) =
        CareTaskInfo("Name", "", false, null, again, repeat)

    private fun reminder(at: String, task: String = "a") =
        CareReminder(task, at.filter(Char::isDigit), at)

    private fun plan(vararg at: String, again: String = "off", end: String? = null) =
        CarePlan(mapOf("a" to task(again)), at.map { reminder(it) }, end)

    private fun tick(slot: String, at: Instant, task: String = "a", id: String = "$slot-id") =
        CareTick(id, task, slot, false, at.toEpochMilli())

    private fun CarePlan.Due.slots() = reminders.map { it.slot }

    // What follows "Done"

    @Test
    fun `the next reminder is the same as in the app`() {
        val list = examples.getJSONArray("next")
        for (zone in listOf("Europe/Berlin", "America/New_York", "Asia/Kolkata", "Pacific/Kiritimati")) {
            for (i in 0 until list.length()) {
                val example = list.getJSONObject(i)
                val done = CarePlan.momentOf(example.getString("done"), ZoneId.of(zone))
                val next = CareRepeat.parse(example)!!.next("a", done, ZoneId.of(zone))
                if (example.isNull("slot")) {
                    assertNull("$zone $example", next)
                } else {
                    assertEquals("$zone $example", example.getString("slot"), next!!.slot)
                    assertEquals(
                        "$zone $example",
                        CarePlan.momentOf(example.getString("at"), ZoneId.of(zone)),
                        CarePlan.momentOf(next.at, ZoneId.of(zone))
                    )
                }
            }
        }
    }

    @Test
    fun `a clock time is the same moment as in the app`() {
        val list = examples.getJSONArray("clock")
        for (i in 0 until list.length()) {
            val example = list.getJSONObject(i)
            val moment = CarePlan.momentOf(example.getString("at"), ZoneId.of(example.getString("zone")))
            assertEquals(example.toString(), time(example.getString("moment").dropLast(1), ZoneId.of("UTC")), moment)
        }
    }

    @Test
    fun `only the name of a day is a whole day`() {
        assertTrue(CareReminder("a", "20261228", "2026-12-28T09:00").isWholeDay)
        assertFalse(CareReminder("a", "202612280800", "2026-12-28T08:00").isWholeDay)
        // In 1980, where a phone can be after its battery was empty.
        assertFalse(CareReminder("a", "h5259600", "1980-01-01T12:00Z").isWholeDay)
    }

    @Test
    fun `a rhythm that makes no sense has no next reminder`() {
        fun repeat(every: Long, unit: String, minute: Int = 0) =
            CareRepeat.parse(CareRepeat(every, unit, minute, true, null).toJson())
        assertNull(repeat(0, "days"))
        assertNull(repeat(1, "moons"))
        val now = time("2026-12-28T08:00")
        assertNull(repeat(Long.MAX_VALUE, "hours")!!.next("a", now, berlin))
        assertNull(repeat(Long.MAX_VALUE, "years")!!.next("a", now, berlin))
        assertNull(repeat(1, "days", 1440)!!.next("a", now, berlin))
    }

    @Test
    fun `done counts from the day it was done, and done twice only once`() {
        val plan = CarePlan(
            mapOf("a" to task(repeat = CareRepeat(3, "weeks", 540, false, null)), "b" to task()),
            listOf(CareReminder("a", "20261220", "2026-12-20T09:00"), reminder("2026-12-30T08:00", "b")),
        )
        val now = time("2026-12-28T19:40")
        val after = plan.after(tick("20261220", now), berlin)
        assertEquals(setOf("202612300800", "20270118"), after.reminders.map { it.slot }.toSet())
        assertEquals(after, after.after(tick("20261220", now), berlin))
    }

    // Showing

    @Test
    fun `shows what is due and then waits for the next one`() {
        val plan = plan("2026-12-28T08:00", "2026-12-28T20:00")
        val early = time("2026-12-28T07:59")
        assertEquals(emptyList<String>(), plan.due(early, berlin).slots())
        assertEquals(time("2026-12-28T08:00"), plan.nextTime(early, berlin))

        val now = time("2026-12-28T08:00")
        val due = plan.due(now, berlin)
        assertEquals(listOf("202612280800"), due.slots())
        assertEquals(emptyList<String>(), due.plan.due(now, berlin).slots())
        assertEquals(time("2026-12-28T20:00"), due.plan.nextTime(now, berlin))
        assertNull(due.plan.due(time("2026-12-28T20:00"), berlin).plan
            .nextTime(time("2026-12-28T20:00"), berlin))
    }

    @Test
    fun `several tasks at the same minute come together`() {
        val plan = CarePlan(
            mapOf("a" to task(), "b" to task()),
            listOf(reminder("2026-12-28T08:00"), reminder("2026-12-28T08:00", "b")),
        )
        assertEquals(2, plan.due(time("2026-12-28T08:00"), berlin).reminders.size)
    }

    @Test
    fun `after a long time off, only the latest of the last 12 hours is shown`() {
        val plan = plan("2026-12-27T20:00", "2026-12-28T08:00", "2026-12-28T20:00")
        assertEquals(listOf("202612280800"), plan.due(time("2026-12-28T19:00"), berlin).slots())
        assertEquals(listOf("202612280800"), plan.due(time("2026-12-28T19:59"), berlin).slots())
        // Nor does "again" bring back one that was too old.
        val now = time("2026-12-28T20:01")
        val old = plan("2026-12-28T08:00", "2026-12-29T08:00", again = "halfHour").due(now, berlin)
        assertEquals(emptyList<String>(), old.slots())
        assertEquals(time("2026-12-29T08:00"), old.plan.nextTime(now, berlin))
    }

    @Test
    fun `one that is not followed soon is shown however late`() {
        // Every month, and the phone was off for a night.
        val monthly = plan("2026-12-01T20:30", "2027-01-01T20:30")
        val on = time("2026-12-02T09:35")
        val due = monthly.due(on, berlin)
        assertEquals(listOf("202612012030"), due.slots())
        assertEquals(emptyList<String>(), due.plan.due(on, berlin).slots())
        assertEquals(1, due.plan.lost(time("2026-12-05T09:00"), berlin).size)
        // The last of a course.
        assertEquals(1, plan("2026-12-28T08:00").due(time("2026-12-30T08:00"), berlin).reminders.size)
    }

    @Test
    fun `asks to open the app if something was done or planned while the clock was ahead`() {
        val repeat = CareRepeat(3, "days", 540, true, null)
        val plan = CarePlan(mapOf("a" to task(repeat = repeat)), listOf(reminder("2026-12-28T09:00")))
        val now = time("2026-12-28T10:00")
        val ahead = time("2027-12-28T09:05")
        val planned = CarePlan(mapOf("a" to task()), listOf(reminder("2027-12-29T08:00")))
            .replacing(CarePlan(), ahead, berlin)
        for (wrong in listOf(plan.after(tick("202612280900", ahead), berlin), planned)) {
            assertFalse(wrong.due(ahead, berlin).isEnd)
            val due = CarePlan.parse(wrong.toJson().toString()).due(now, berlin)
            assertTrue(due.isEnd)
            assertFalse(due.plan.due(now, berlin).isEnd)
            // The new plan of the app has its own end.
            assertFalse(plan.replacing(due.plan, now, berlin).due(now, berlin).isEnd)
        }
        // A clock that was corrected by some hours is nothing special.
        val right = plan.after(tick("202612280900", now + Duration.ofHours(9)), berlin)
        assertFalse(right.due(now, berlin).isEnd)
    }

    @Test
    fun `the only one of a task is shown however late, or there would be silence`() {
        val hours = CarePlan(
            mapOf("a" to task(again = "halfHour", repeat = CareRepeat(8, "hours", 0, true, null))),
            listOf(CareReminder("a", "h29998740", "2027-01-14T03:00Z")),
        )
        // The battery was empty for a day.
        val now = Instant.parse("2027-01-15T04:00:00Z")
        val due = hours.due(now, berlin)
        assertEquals(1, due.reminders.size)
        assertEquals(now + Duration.ofMinutes(30), due.plan.nextTime(now, berlin))
        // It is also back after another restart, a day later.
        assertEquals(1, due.plan.lost(now + Duration.ofDays(1), berlin).size)
    }

    @Test
    fun `the only one of a task that is late when planned still comes again`() {
        val now = time("2026-12-28T12:00")
        fun late(again: String) = CarePlan(
            mapOf("a" to task(again = again, repeat = CareRepeat(8, "hours", 0, true, null))),
            listOf(CareReminder("a", "h1", "2026-12-28T04:00Z")),
        ).replacing(CarePlan(), now, berlin)
        assertEquals(emptyList<String>(), late("halfHour").due(now, berlin).slots())
        assertEquals(now + Duration.ofMinutes(30), late("halfHour").nextTime(now, berlin))
        assertNull(late("off").nextTime(now, berlin))
    }

    @Test
    fun `what was shown while the clock was ahead comes at its real time`() {
        val plan = plan("2026-12-28T08:00", "2026-12-29T08:00", "2026-12-30T08:00")
        val ahead = plan.due(time("2026-12-29T15:00"), berlin)
        assertEquals(listOf("202612290800"), ahead.slots())
        val snoozed = ahead.plan.snoozed("a", "202612290800", time("2026-12-29T16:00"))
        for (shown in listOf(ahead.plan, snoozed)) {
            // The clock is right again, with and without a new plan of the app.
            val back = time("2026-12-28T15:01")
            val opened = plan.replacing(shown, back, berlin)
            for (later in listOf(shown, opened)) {
                val same = later.due(back, berlin).plan
                assertEquals(listOf("202612290800"), same.due(time("2026-12-29T08:00"), berlin).slots())
            }
        }
    }

    @Test
    fun `a restart brings back what was shown and not done`() {
        val plan = plan("2026-12-28T08:00", "2026-12-29T08:00").due(time("2026-12-28T08:00"), berlin).plan
        assertEquals(1, plan.lost(time("2026-12-28T19:00"), berlin).size)
        assertEquals(0, plan.lost(time("2026-12-28T21:00"), berlin).size)
        val snoozed = plan.snoozed("a", "202612280800", time("2026-12-28T10:00"))
        assertEquals(0, snoozed.lost(time("2026-12-28T09:30"), berlin).size)
    }

    @Test
    fun `reminds again once after half an hour`() {
        var plan = plan("2026-12-28T08:00", again = "halfHour")
        val now = time("2026-12-28T08:03")
        plan = plan.due(now, berlin).plan
        val again = now + Duration.ofMinutes(30)
        assertEquals(again, plan.nextTime(now, berlin))
        val due = plan.due(again, berlin)
        assertEquals(1, due.reminders.size)
        assertNull(due.plan.nextTime(again, berlin))
    }

    @Test
    fun `reminds again every day until it is done, also over a change of the clock`() {
        var plan = plan("2027-03-25T09:00", again = "daily")
        var now = time("2027-03-25T09:20")
        plan = plan.due(now, berlin).plan
        val days = mutableListOf<LocalDateTime>()
        repeat(30) {
            now = plan.nextTime(now, berlin)!!
            val due = plan.due(now, berlin)
            assertEquals(1, due.reminders.size)
            plan = due.plan
            days += now.atZone(berlin).toLocalDateTime()
        }
        assertEquals((1L..30L).map { LocalDateTime.parse("2027-03-25T09:00").plusDays(it) }, days)
    }

    @Test
    fun `the last one of a course goes when the app calls the course finished`() {
        val last = time("2027-01-10T09:00")
        val over = time("2027-01-11T00:00")
        val byCalendar = plan("2027-01-10T09:00", again = "daily").let {
            it.copy(tasks = mapOf("a" to it.tasks["a"]!!.copy(over = "2027-01-11T00:00")))
        }
        val fromDone = CarePlan(
            mapOf("a" to task("daily", CareRepeat(1, "days", 540, false, "2027-01-10"))),
            listOf(CareReminder("a", "20270110", "2027-01-10T09:00")),
        )
        for (plan in listOf(byCalendar, fromDone)) {
            val shown = plan.due(last, berlin)
            assertEquals(1, shown.reminders.size)
            // Its notification is taken away then, and it does not come again.
            assertEquals(over, shown.plan.nextTime(last, berlin))
            assertEquals(1, shown.plan.current(over.minusMillis(1), berlin).size)
            assertEquals(0, shown.plan.current(over, berlin).size)
            assertEquals(0, shown.plan.due(time("2027-01-11T09:00"), berlin).reminders.size)
            assertNull(shown.plan.nextTime(over, berlin))
            assertEquals(0, shown.plan.lost(over, berlin).size)
        }
    }

    @Test
    fun `the wait for the last time ends as in the app`() {
        val list = examples.getJSONArray("over")
        for (i in 0 until list.length()) {
            val example = list.getJSONObject(i)
            val due = example.getString("due")
            val slot = due.filter(Char::isDigit).let { if (example.getBoolean("hasTime")) it else it.take(8) }
            assertEquals(
                example.toString(),
                if (example.isNull("over")) null else time(example.getString("over")),
                CareRepeat.parse(example)!!.over(CareReminder("a", slot, due), berlin)
            )
        }
    }

    @Test
    fun `a notification names the day, as it can stay for longer`() {
        val today = LocalDate.of(2026, 12, 29)
        assertEquals("Tuesday 29 December", reminder("2026-12-29T08:00").dayText(berlin, today))
        assertEquals("Friday 1 January 2027", reminder("2027-01-01T08:00").dayText(berlin, today))
        // A moment, which is the day before in New York.
        val hours = CareReminder("a", "h1", "2026-12-29T03:00Z")
        assertEquals("Monday 28 December", hours.dayText(ZoneId.of("America/New_York"), today))
    }

    @Test
    fun `in an hour comes again, and then as usual`() {
        val at = time("2026-12-28T08:00")
        var plan = plan("2026-12-28T08:00", again = "halfHour").due(at, berlin).plan
        val later = at + Duration.ofHours(1)
        plan = plan.snoozed("a", "202612280800", later)
        assertEquals(later, plan.nextTime(at, berlin))
        assertEquals(0, plan.due(at + Duration.ofMinutes(40), berlin).reminders.size)
        val due = plan.due(later, berlin)
        assertEquals(1, due.reminders.size)
        assertEquals(later + Duration.ofMinutes(30), due.plan.nextTime(later, berlin))
    }

    @Test
    fun `done removes what was missed before it, and nothing later`() {
        val plan = plan("2026-12-27T20:00", "2026-12-28T08:00", "2026-12-28T20:00", again = "daily")
        val after = plan.after(tick("202612280800", time("2026-12-28T09:00")), berlin)
        assertEquals(listOf("202612282000"), after.reminders.map { it.slot })
    }

    @Test
    fun `clock times follow the zone and moments do not`() {
        val plan = CarePlan(
            mapOf("a" to task(), "b" to task()),
            listOf(reminder("2026-12-28T08:00"), CareReminder("b", "h29974800", "2026-12-28T20:00Z")),
        )
        val newYork = ZoneId.of("America/New_York")
        val night = time("2026-12-28T00:00")
        assertEquals(time("2026-12-28T08:00", newYork), plan.nextTime(night, newYork))
        // Shown in Berlin, and again when it is 8:00 in New York.
        val shown = plan.due(time("2026-12-28T08:00"), berlin).plan
        assertEquals(1, shown.due(time("2026-12-28T08:00", newYork), newYork).reminders.size)
        for (zone in listOf(berlin, newYork)) {
            val evening = Instant.parse("2026-12-28T19:59:00Z")
            assertEquals(Instant.parse("2026-12-28T20:00:00Z"), plan.nextTime(evening, zone))
        }
    }

    @Test
    fun `a time that the clock skips or shows twice comes once`() {
        val spring = plan("2027-03-28T02:30")
        assertEquals(time("2027-03-28T03:30"), spring.nextTime(time("2027-03-28T01:00"), berlin))
        val autumn = plan("2027-10-31T02:30")
        val first = Instant.parse("2027-10-31T00:30:00Z")
        assertEquals(first, autumn.nextTime(time("2027-10-31T01:00"), berlin))
        val shown = autumn.due(first, berlin).plan
        assertEquals(0, shown.due(first + Duration.ofHours(1), berlin).reminders.size)
    }

    @Test
    fun `the end asks once to open the app, however late`() {
        val plan = plan("2026-12-28T08:00", end = "2026-12-29T09:00")
        assertFalse(plan.due(time("2026-12-29T08:59"), berlin).isEnd)
        assertEquals(time("2026-12-29T09:00"), plan.nextTime(time("2026-12-28T08:00"), berlin))
        val due = plan.due(time("2027-05-01T00:00"), berlin)
        assertTrue(due.isEnd)
        assertFalse(due.plan.due(time("2027-05-02T00:00"), berlin).isEnd)
        assertNull(due.plan.nextTime(time("2027-05-01T00:00"), berlin))
    }

    // A new plan

    @Test
    fun `a new plan does not show again what was shown`() {
        val now = time("2026-12-28T08:05")
        val old = plan("2026-12-28T08:00", again = "halfHour").due(now, berlin).plan
        val new = plan("2026-12-28T08:00", "2026-12-29T08:00", again = "halfHour").replacing(old, now, berlin)
        assertEquals(0, new.due(now, berlin).reminders.size)
        assertEquals(now + Duration.ofMinutes(30), new.nextTime(now, berlin))
    }

    @Test
    fun `a new plan shows what is late, but not what was late from the start`() {
        val now = time("2026-12-28T08:05")
        val plan = plan("2026-12-28T08:00")
        assertEquals(1, plan.replacing(plan, now, berlin).due(now, berlin).reminders.size)
        val new = plan.replacing(CarePlan(), now, berlin)
        assertEquals(0, new.due(now, berlin).reminders.size)
        assertNull(new.nextTime(now, berlin))
        // It counts as the one that is open, so a notification of it stays.
        assertEquals(setOf("a"), new.current(now, berlin).keys)
        val daily = plan("2026-12-28T08:00", again = "daily").replacing(CarePlan(), now, berlin)
        assertEquals(time("2026-12-29T08:00"), daily.nextTime(now, berlin))
    }

    @Test
    fun `reads the plan of the app`() {
        val plan = CarePlan.parse(examples.getJSONObject("plan").toString())
        assertEquals(setOf("vitamins", "nails", "drops"), plan.tasks.keys)
        assertEquals(
            CareTaskInfo("Vitamin D", "💊", false, null, "halfHour", null, "2027-01-07T08:00"),
            plan.tasks["vitamins"]
        )
        assertEquals(
            CareTaskInfo("", "", true, "Health", "daily", CareRepeat(3, "weeks", 540, false, "2027-12-31")),
            plan.tasks["nails"]
        )
        assertEquals(4, plan.reminders.size)
        assertEquals("2027-02-26T09:00", plan.end)
        assertEquals(plan, CarePlan.parse(plan.toJson().toString()))
        val used = plan.due(time("2026-12-28T08:00"), berlin).plan
            .snoozed("vitamins", "202612280800", time("2026-12-28T09:00"))
        assertEquals(used, CarePlan.parse(used.toJson().toString()))
    }

    @Test
    fun `leaves out what it cannot read`() {
        val plan = CarePlan.parse(
            """{"tasks": {"a": {"title": "A"}, "b": 5}, "end": "soon", "reminders": [7, {},
                {"task": "a", "slot": "1", "at": "2026-12-28T25:00"},
                {"task": "b", "slot": "2", "at": "2026-12-28T08:00"},
                {"task": "a", "slot": "3", "at": "2026-12-28T08:00"},
                {"task": "a", "slot": "3", "at": "2026-12-28T08:00"}]}"""
        )
        assertEquals(listOf("3"), plan.reminders.map { it.slot })
        assertNull(plan.end)
        assertThrows(JSONException::class.java) { CarePlan.parse("nonsense") }
    }

    // The files

    private val now = Instant.now().truncatedTo(ChronoUnit.MILLIS)
    private fun soon(minutes: Long) =
        (now + Duration.ofMinutes(minutes)).truncatedTo(ChronoUnit.MINUTES).toString()

    private fun json(vararg slots: Pair<String, Long>, repeat: CareRepeat? = null) = CarePlan(
        mapOf("a" to task(repeat = repeat)), slots.map { (slot, at) -> CareReminder("a", slot, soon(at)) }
    ).toJson().toString()

    @Test
    fun `without files there is nothing to do, and none are made`() {
        val files = CareFiles(folder.root)
        assertEquals(CarePlan(), files.readPlan(berlin))
        assertEquals(emptyList<CareTick>(), files.readInbox())
        files.writePlan(CarePlan())
        assertEquals(0, folder.root.list()!!.size)
    }

    @Test
    fun `a tick stays until exactly this one is confirmed`() {
        val files = CareFiles(folder.root)
        files.replacePlan(json("1" to 5, "2" to 10, "3" to 15), now, berlin)
        val first = tick("1", now)
        val second = tick("2", now)
        assertTrue(files.add(first))
        assertFalse(files.add(first.copy(id = "again")))
        val read = files.readInbox()
        assertTrue(files.add(second))
        files.confirm(read.map { it.id }, berlin)
        assertEquals(listOf(second), CareFiles(folder.root).readInbox())
        // Neither comes back, although the app has not sent a new plan.
        assertEquals(listOf("3"), files.readPlan(berlin).reminders.map { it.slot })
        files.confirm(listOf(second.id), berlin)
        assertEquals(listOf("3"), files.readPlan(berlin).reminders.map { it.slot })
    }

    @Test
    fun `a plan made before the inbox was read does not bring back what was done`() {
        val files = CareFiles(folder.root)
        val repeat = CareRepeat(3, "weeks", 540, false, null)
        val old = json("1" to -5, repeat = repeat)
        files.replacePlan(old, now, berlin)
        files.add(tick("1", now))
        files.replacePlan(old, now, berlin)
        val slot = repeat.next("a", now, berlin)!!.slot
        assertEquals(listOf(slot), files.readPlan(berlin).reminders.map { it.slot })
    }

    @Test
    fun `damaged files lose only what cannot be read`() {
        val files = CareFiles(folder.root)
        files.replacePlan(json("1" to 5), now, berlin)
        files.add(tick("7", now))
        val inbox = File(folder.root, "care_inbox.jsonl")
        inbox.writeText("{\"id\":\n\u0000\u0000\n${inbox.readText()}[]\n")
        assertEquals(listOf("7"), files.readInbox().map { it.slot })
        assertTrue(files.add(tick("8", now)))
        assertEquals(listOf("7", "8"), files.readInbox().map { it.slot })

        for (text in listOf("", "{", "[]", "\u0000\u0000", "{\"tasks\":{}}")) {
            File(folder.root, "care_plan.json").writeText(text)
            val due = files.readPlan(berlin).due(now, berlin)
            assertTrue("Asks to open the app after: $text", due.isEnd)
            files.writePlan(due.plan)
            assertFalse(files.readPlan(berlin).due(now, berlin).isEnd)
        }
        files.replacePlan(json("9" to 5), now, berlin)
        assertEquals(listOf("9"), files.readPlan(berlin).reminders.map { it.slot })
    }

    @Test
    fun `a plan that is none leaves the old one alone`() {
        val files = CareFiles(folder.root)
        files.replacePlan(json("1" to 5), now, berlin)
        assertThrows(JSONException::class.java) { files.replacePlan("nonsense", now, berlin) }
        assertEquals(1, files.readPlan(berlin).reminders.size)
    }

    @Test
    fun `ticks from several threads all arrive`() {
        (0 until 8).map { thread ->
            kotlin.concurrent.thread {
                repeat(10) { CareFiles(folder.root).add(tick("$thread-$it", now)) }
            }
        }.forEach(Thread::join)
        assertEquals(80, CareFiles(folder.root).readInbox().size)
    }
}
