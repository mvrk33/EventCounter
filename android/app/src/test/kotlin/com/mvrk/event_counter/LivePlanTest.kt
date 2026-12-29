package com.mvrk.event_counter

import org.json.JSONException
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

class LivePlanTest {
    @get:Rule
    val folder = TemporaryFolder()

    private val berlin = ZoneId.of("Europe/Berlin")
    private val day = LocalDate.parse("2026-12-29")
    private val noon = time("2026-12-29T12:00")

    private fun time(text: String, zone: ZoneId = berlin): Instant =
        LocalDateTime.parse(text).atZone(zone).toInstant()

    private fun card(
        vararg items: String, id: String = "a", done: Set<String> = emptySet(), auto: Boolean = false,
        days: Set<LocalDate> = setOf(day), hidden: Boolean = false,
    ) = LiveCard(id, days, "Today: Party", "", items.map { LiveItem(it, it in done) }, hidden, auto, 7)

    private fun LivePlan.at(
        now: Instant = noon, zone: ZoneId = berlin, canShow: Boolean = true, canRest: Boolean = canShow,
    ) = step(now, zone, canShow, canRest)

    private fun LivePlan.Step.events() = show.map { it.card.id }

    private fun tick(item: String, at: Instant = noon, event: String = "a", id: String = "$item-id") =
        LiveTick(id, event, item, at.toEpochMilli())

    // When it comes and goes

    @Test
    fun `it shows only what was started, and until midnight`() {
        val plan = LivePlan(listOf(card(), card(id = "b")))
        assertEquals(emptyList<String>(), plan.at().events())
        assertNull(plan.at().nextTime)
        val step = plan.started("a", day).at()
        assertEquals(listOf("a"), step.events())
        assertEquals(time("2026-12-30T00:00"), step.show.single().until)
        assertEquals(time("2026-12-30T00:00"), step.nextTime)
        assertEquals(emptyList<String>(), step.plan.at(time("2026-12-30T00:00")).events())
        assertNull(step.plan.at(time("2026-12-30T00:00")).nextTime)
        // Several, each its own.
        assertEquals(listOf("a", "b"), step.plan.started("b", day).at().events())
        assertEquals(plan, plan.started("gone", day))
        assertEquals(plan, plan.started("a", day.plusDays(1)))
    }

    @Test
    fun `it comes by itself on its day if the event asks for it`() {
        val plan = LivePlan(listOf(card(auto = true, days = setOf(day, day.plusDays(7)))))
        val before = plan.at(time("2026-12-28T12:00"))
        assertEquals(emptyList<String>(), before.events())
        assertEquals(time("2026-12-29T00:00"), before.nextTime)
        val step = before.plan.at(before.nextTime!!)
        assertEquals(listOf("a"), step.events())
        // And again the next time, also if this one was ended.
        val ended = step.plan.ended("a", day).at()
        assertEquals(emptyList<String>(), ended.events())
        assertEquals(time("2027-01-05T00:00"), ended.nextTime)
        assertEquals(listOf("a"), ended.plan.at(ended.nextTime!!).events())
    }

    @Test
    fun `once ended it stays away that day, unless it is asked for`() {
        val plan = LivePlan(listOf(card(auto = true)))
        var ended = plan.at().plan.ended("a", day)
        for (again in 1..2) {
            val step = ended.at(noon.plusSeconds(again * 60L))
            assertEquals(emptyList<String>(), step.events())
            ended = step.plan
        }
        // Another zone has the day before, and then it is this day again.
        ended = ended.at(noon, ZoneId.of("Pacific/Pago_Pago")).plan
        assertEquals(emptyList<String>(), ended.at().events())
        assertEquals(listOf("a"), ended.started("a", day).at().events())
        // The end of the day before says nothing about this one.
        assertEquals(listOf("a"), plan.ended("a", day.minusDays(1)).at().events())
    }

    @Test
    fun `one that is missing is shown again, unless the user put it away`() {
        val plan = LivePlan(listOf(card())).started("a", day).at().plan
        // After a forced stop or a restart, and once it is allowed again.
        assertEquals(listOf("a"), plan.at(noon.plusSeconds(3600)).events())
        val blocked = plan.at(noon.plusSeconds(60), canShow = false)
        assertEquals(emptyList<String>(), blocked.events())
        assertEquals(listOf("a"), blocked.plan.at(noon.plusSeconds(120)).events())
        val swiped = plan.ended("a", day)
        assertEquals(emptyList<String>(), swiped.at(noon.plusSeconds(3600)).events())
        assertEquals(emptyList<String>(), swiped.at(canShow = false).plan.at().events())
    }

    // The ordinary notification

    private val rest = LiveRest("a", 7, "Party", "Tuesday 5 January 2027", 0)
    private val repeating = card(auto = true, days = setOf(day, day.plusDays(7)))
        .copy(rests = mapOf(day to rest, day.plusDays(7) to rest.copy(text = "Tuesday 12 January 2027")))

    @Test
    fun `the ordinary one is back on the next day, once and with the next date`() {
        val midnight = time("2026-12-30T00:00")
        val live = LivePlan(listOf(repeating)).at().plan
        for (plan in listOf(live, live.ended("a", day), live.at(canShow = false).plan)) {
            val evening = plan.at(time("2026-12-29T22:00"))
            assertEquals(emptyList<LiveRest>(), evening.rests)
            assertEquals(midnight, evening.nextTime)
            val back = evening.plan.at(midnight)
            assertEquals(emptyList<String>(), back.events())
            assertEquals(listOf(rest), back.rests)
            // Not again on any other day, as the user may have put it away.
            for (later in listOf("2026-12-30T00:01", "2027-01-04T12:00")) {
                assertEquals(emptyList<LiveRest>(), back.plan.at(time(later)).rests)
            }
            val next = back.plan.at(time("2027-01-05T00:00"))
            assertEquals(listOf("a"), next.events())
            assertEquals(emptyList<LiveRest>(), next.rests)
            assertEquals("Tuesday 12 January 2027", next.plan.at(time("2027-01-06T00:00")).rests.single().text)
        }
    }

    @Test
    fun `the ordinary one is back after days without the phone, or once it is allowed`() {
        val live = LivePlan(listOf(repeating)).at().plan
        assertEquals(listOf(rest), live.at(time("2027-01-03T12:00")).rests)
        val blocked = live.at(time("2026-12-30T00:00"), canShow = false)
        assertEquals(emptyList<LiveRest>(), blocked.rests)
        assertEquals(listOf(rest), blocked.plan.at(time("2026-12-30T10:00")).rests)
    }

    @Test
    fun `it only comes back if it had to go`() {
        val tomorrow = time("2026-12-30T00:00")
        // The day of a milestone, on which nothing was started.
        val milestone = LivePlan(listOf(repeating.copy(auto = false, days = setOf(day))))
        assertEquals(emptyList<LiveRest>(), milestone.at().plan.at(tomorrow).rests)
        assertEquals(listOf(rest), milestone.started("a", day).at().plan.at(tomorrow).rests)
        // An event without one.
        val none = LivePlan(listOf(card())).started("a", day).at()
        assertEquals(emptyList<LiveRest>(), none.plan.at(tomorrow).rests)
    }

    @Test
    fun `it goes with its event, and does not return by itself`() {
        val plan = LivePlan(listOf(card(auto = true))).at().plan
        for (cards in listOf(emptyList(), listOf(card(auto = true, days = setOf(day.plusDays(3)))))) {
            val moved = plan.copy(cards = cards).at()
            assertEquals(emptyList<String>(), moved.events())
            assertEquals(emptyList<String>(), moved.plan.copy(cards = plan.cards).at().events())
        }
    }

    @Test
    fun `switching it off for an event ends only what came by itself`() {
        val plan = LivePlan(listOf(card(auto = true))).at().plan
        val off = plan.copy(cards = listOf(card())).at()
        assertEquals(emptyList<String>(), off.events())
        assertEquals(listOf("a"), off.plan.copy(cards = plan.cards).at().events())
        val asked = LivePlan(listOf(card())).started("a", day).at().plan
        assertEquals(listOf("a"), asked.at().events())
    }

    @Test
    fun `without permission nothing starts, and it can still come later`() {
        val plan = LivePlan(listOf(card(auto = true))).at(canShow = false)
        assertEquals(emptyList<String>(), plan.events())
        assertEquals(listOf("a"), plan.plan.at().events())
    }

    @Test
    fun `it follows the clock to another zone`() {
        val plan = LivePlan(listOf(card())).started("a", day).at().plan
        val evening = time("2026-12-29T23:00")
        // It is the 30th in Tokyo already.
        assertEquals(emptyList<String>(), plan.at(evening, ZoneId.of("Asia/Tokyo")).events())
        val newYork = ZoneId.of("America/New_York")
        assertEquals(
            time("2026-12-30T00:00", newYork), plan.at(evening, newYork).show.single().until
        )
        // Back on the day before, it waits for its day.
        val morning = time("2026-12-29T01:00")
        val west = plan.at(morning, newYork)
        assertEquals(emptyList<String>(), west.events())
        assertEquals(time("2026-12-29T00:00", newYork), west.nextTime)
        assertEquals(
            listOf("a"), west.plan.at(west.nextTime!!, newYork).events()
        )
    }

    // The checklist

    @Test
    fun `done moves on to the next item, and all done stays for a short while`() {
        var plan = LivePlan(listOf(card("Cake", "Candles"))).started("a", day).at().plan
        assertEquals("Cake", plan.at().show.single().next)
        plan = plan.after(tick("Cake"))
        assertEquals("Candles", plan.at().show.single().next)
        plan = plan.after(tick("Candles"))
        val all = plan.at()
        assertTrue(all.show.single().isDone)
        assertNull(all.show.single().next)
        assertEquals(noon + LivePlan.DONE_TIME, all.nextTime)
        // Still that time after it was drawn again.
        assertEquals(all.nextTime, all.plan.at(noon.plusSeconds(60)).nextTime)
        // Taken back in the app.
        val open = all.plan.copy(cards = plan.cards.map { card("Cake", "Candles", done = setOf("Cake")) })
            .at(noon.plusSeconds(60))
        assertEquals("Candles", open.show.single().next)
        assertEquals(time("2026-12-30T00:00"), open.nextTime)
        assertEquals(emptyList<String>(), all.plan.at(all.nextTime!!).events())
        // Not longer than the day.
        val late = plan.at(time("2026-12-29T23:58"))
        assertEquals(time("2026-12-30T00:00"), late.nextTime)
    }

    @Test
    fun `a list that was done before counts as none`() {
        val step = LivePlan(listOf(card("Cake", done = setOf("Cake")))).started("a", day).at()
        val view = step.show.single()
        assertFalse(view.isDone)
        assertNull(view.count)
        assertEquals(time("2026-12-30T00:00"), view.until)
        // Locking the app, which takes the items away, does not finish it either.
        val locked = LivePlan(listOf(card("Cake"))).started("a", day).at().plan
            .copy(cards = listOf(card(hidden = true))).at().show.single()
        assertFalse(locked.isDone)
        assertNull(locked.next)
    }

    @Test
    fun `the count fits at the top of the screen`() {
        fun count(done: Int, total: Int): String? {
            val items = (1..total).map { "$it" }
            val view = LiveView(
                card(*items.toTypedArray(), done = items.take(done).toSet()), day, false, noon
            )
            assertEquals(total, view.segments.sum())
            return view.count
        }
        assertEquals("3 of 8", count(3, 8))
        assertEquals("9 of 12", count(9, 12))
        assertEquals("10/12", count(10, 12))
        assertEquals("100/120", count(100, 120))
        assertEquals("83%", count(1000, 1200))
        assertNull(count(0, 0))
    }

    @Test
    fun `a tick counts once, and only for what is still there`() {
        val files = LiveFiles(folder.root)
        files.writePlan(LivePlan(listOf(card("Cake", "Candles", "Music"))).started("a", day).at().plan)
        assertTrue(files.add(tick("Cake")))
        // The same button again, and the one that took its place under the finger.
        assertFalse(files.add(tick("Cake", noon.plusSeconds(5), id = "again")))
        assertFalse(files.add(tick("Candles", noon.plusMillis(300))))
        assertTrue(files.add(tick("Candles", noon.plusSeconds(2))))
        assertFalse(files.add(tick("Renamed", noon.plusSeconds(9))))
        assertFalse(files.add(tick("Music", noon.plusSeconds(9), event = "gone")))
        assertEquals(listOf("Cake", "Candles"), files.readInbox().map { it.item })
    }

    // The files

    @Test
    fun `nothing is lost between a tick and the app`() {
        val files = LiveFiles(folder.root)
        files.writePlan(LivePlan(listOf(card("Cake", "Candles", "Music"))).started("a", day).at().plan)
        files.add(tick("Cake"))
        val read = files.readInbox()
        // One more comes while the app saves, and then a plan that does not know of it.
        files.add(tick("Candles", noon.plusSeconds(3)))
        files.confirm(read.map { it.id })
        assertEquals(listOf("Candles"), files.readInbox().map { it.item })
        files.replaceCards(
            LivePlan(listOf(card("Cake", "Candles", "Music", done = setOf("Cake")))).toJson().toString()
        )
        // A new process reads the same.
        val plan = LiveFiles(folder.root).readPlan()
        assertEquals("Music", plan.at(noon.plusSeconds(9)).show.single().next)
        // The app knows best about what was confirmed.
        files.confirm(listOf("Candles-id"))
        files.replaceCards(LivePlan(listOf(card("Cake", "Candles"))).toJson().toString())
        assertEquals("Cake", files.readPlan().at(noon.plusSeconds(9)).show.single().next)
    }

    @Test
    fun `the plan survives being written and read`() {
        val plan = LivePlan(
            listOf(repeating, card("Cake", done = setOf("Cake")), card(id = "b", auto = true, hidden = true)),
            listOf(LiveState("a", day, true, true, true, 6, 7, true), LiveState("b", day)),
        )
        assertEquals(plan, LivePlan.parse(plan.toJson().toString()))
        val files = LiveFiles(folder.root)
        assertEquals(LivePlan(), files.readPlan())
        files.writePlan(plan)
        assertEquals(plan, files.readPlan())
        // A bad one from the app changes nothing.
        assertThrows(JSONException::class.java) { files.replaceCards("{}") }
        assertEquals(plan, files.readPlan())
        File(folder.root, "live_plan.json").writeText("{")
        assertEquals(LivePlan(), files.readPlan())
    }

    @Test
    fun `it reads what the app sends`() {
        val json = File("../../test/features/live/live_cards.json").readText()
        val card = LivePlan.parse(json).cards.single()
        assertEquals(
            LiveCard(
                "a", setOf(day), "Today: Mum's birthday", "Table at seven",
                listOf(LiveItem("Cake", true), LiveItem("Candles", false)), false, true, 500001,
                mapOf(day to LiveRest("a", 500001, "🎂 Mum's birthday", "Since Tuesday 29 December 2026", 100))
            ), card
        )
    }
}
