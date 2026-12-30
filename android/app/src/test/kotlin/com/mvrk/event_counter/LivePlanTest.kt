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
        now: Instant = noon, zone: ZoneId = berlin, canShow: Boolean = true, canKeep: Boolean = canShow,
    ) = step(now, zone, canShow, canKeep)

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

    private val next = day.plusDays(7)
    private val repeating = LivePlan(
        listOf(card(auto = true, days = setOf(day, next))),
        listOf(LiveKeep(card("Cake", days = emptySet()), listOf(day, next), day.minusDays(7), null)),
    )

    private fun LivePlan.Step.left() = keeps.map { (it.date!!.toEpochDay() - it.today.toEpochDay()).toInt() }

    @Test
    fun `the ordinary one counts the days, and is away on the day itself`() {
        val before = repeating.at(time("2026-12-28T12:00"))
        assertEquals(listOf(1), before.left())
        assertEquals(day.minusDays(7), before.keeps.single().from)
        assertEquals(time("2026-12-29T00:00"), before.nextTime)
        val live = before.plan.at().plan
        for (plan in listOf(live, live.ended("a", day), live.at(canShow = false, canKeep = true).plan)) {
            val evening = plan.at(time("2026-12-29T22:00"))
            assertEquals(emptyList<Int>(), evening.left())
            assertEquals(time("2026-12-30T00:00"), evening.nextTime)
            val back = evening.plan.at(evening.nextTime!!)
            assertEquals(emptyList<String>(), back.events())
            assertEquals(listOf(6), back.left())
            // Every day, and also after days without the phone.
            assertEquals(time("2026-12-31T00:00"), back.nextTime)
            assertEquals(listOf(2), back.plan.at(time("2027-01-03T12:00")).left())
            assertEquals(day, back.keeps.single().from)
        }
        // Not allowed.
        assertEquals(emptyList<Int>(), repeating.at(time("2026-12-28T12:00"), canShow = false).left())
        // Too long without the app.
        assertEquals(emptyList<Int>(), repeating.at(time("2027-02-01T12:00")).left())
    }

    @Test
    fun `an ordinary one that is swiped away stays away until its day is over`() {
        val evening = time("2026-12-30T20:00")
        val shown = repeating.at(evening).keeps.single()
        val away = repeating.putAway("a", shown.key)
        assertEquals(emptyList<Int>(), away.at(evening).left())
        // Also after the app has sent the same again, and on the days after.
        val sent = away.with(repeating.cards, repeating.keeps)
        assertEquals(emptyList<Int>(), sent.at(time("2027-01-02T12:00")).left())
        val third = next.plusDays(7)
        val later = sent.with(repeating.cards, repeating.keeps.map { it.copy(dates = listOf(next, third)) })
        assertEquals(listOf(6), later.at(time("2027-01-06T12:00")).left())
        // Switched off and on again.
        val again = away.with(emptyList(), emptyList()).with(repeating.cards, repeating.keeps)
        assertEquals(listOf(6), again.at(evening).left())
        assertEquals(repeating, repeating.putAway("gone", "since"))
    }

    @Test
    fun `it gives way to one that was started on another day, such as that of a milestone`() {
        val milestone = LivePlan(
            listOf(card()), listOf(LiveKeep(card(days = emptySet()), listOf(next), day, null))
        )
        assertEquals(listOf(7), milestone.at().left())
        val started = milestone.started("a", day).at()
        assertEquals(emptyList<Int>(), started.left())
        assertEquals(emptyList<Int>(), started.plan.ended("a", day).at().left())
        assertEquals(listOf(6), started.plan.at(time("2026-12-30T00:00")).left())
    }

    @Test
    fun `after a day that comes once, it says since when`() {
        val once = LivePlan(keeps = listOf(LiveKeep(card(days = emptySet()), listOf(day), null, day)))
        val kept = once.at(time("2027-01-08T12:00")).keeps.single()
        assertNull(kept.date)
        assertEquals(day, kept.from)
        assertEquals("since", kept.key)
    }

    @Test
    fun `an ordinary one can be ticked too, but not twice by one quick double tap`() {
        val files = LiveFiles(folder.root)
        val keep = LiveKeep(card("Cake", "Candles", days = emptySet()), listOf(next), day, null)
        files.writePlan(LivePlan(keeps = listOf(keep)))
        assertTrue(files.add(tick("Cake")))
        assertFalse(files.add(tick("Candles", noon.plusMillis(300))))
        assertEquals(listOf(true, false), files.readPlan().at().keeps.single().keep.card.items.map { it.done })
        assertTrue(files.add(tick("Candles", noon.plusSeconds(3))))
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
        assertNull(LiveFace.of(view).bar)
        assertEquals(time("2026-12-30T00:00"), view.until)
        // Locking the app, which takes the items away, does not finish it either.
        val locked = LivePlan(listOf(card("Cake"))).started("a", day).at().plan
            .copy(cards = listOf(card(hidden = true))).at().show.single()
        assertFalse(locked.isDone)
        assertNull(locked.next)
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
            listOf(
                card("Cake", done = setOf("Cake")), card(id = "b", auto = true, hidden = true),
                card().copy(
                    look = LiveLook("Party", 0xB53A80, "balloon", "", "concert", true),
                    heads = mapOf(day to "3 years"), isMilestone = true
                )
            ),
            repeating.keeps + LiveKeep(card(id = "b", days = emptySet()), emptyList(), null, day),
            listOf(LiveState("a", day, true, true, true, 6, 7), LiveState("b", day)),
            listOf(LiveTouched("a", "since", 5)),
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
        val plan = LivePlan.parse(json)
        val look = LiveLook("Mum's birthday", 0xB53A80, "birthday_cake", "balloon", "birthday", false)
        val items = listOf(LiveItem("Cake", true), LiveItem("Candles", false))
        assertEquals(
            LiveCard(
                "a", setOf(day), "Today: Mum's birthday", "Table at seven", items, false, true, 500001,
                look, mapOf(day to "Turns 66")
            ), plan.cards.single()
        )
        assertEquals(
            LiveKeep(
                LiveCard("a", emptySet(), "", "", items, false, false, 500001, look),
                listOf(day, day.plusYears(1), day.plusYears(2)), day.minusYears(1), null
            ), plan.keeps.single()
        )
        // As an older version left it. Nothing of it may stop the live ones.
        val old = """{"cards": [{"id": "a", "days": ["$day"], "title": "Today: Party", "old": 7,
            "rests": {"$day": {"title": "Party", "text": "x", "progress": 1}}}],
            "states": [{"event": "a", "day": "$day", "rested": true}]}"""
        assertEquals("Party", LiveFace.of(LivePlan.parse(old).at().show.single()).line)
    }
}
