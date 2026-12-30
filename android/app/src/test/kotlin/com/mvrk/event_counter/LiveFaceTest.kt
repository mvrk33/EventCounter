package com.mvrk.event_counter

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant
import java.time.LocalDate
import java.util.Locale

class LiveFaceTest {
    private val day = LocalDate.parse("2026-12-29")
    private val wedding = LiveLook("Our wedding", 0xA92440, "ring", "two_hearts", "love", false)

    private fun card(
        vararg items: String, done: Int = 0, head: String? = null, look: LiveLook? = wedding, detail: String = "",
        isMilestone: Boolean = false,
    ) = LiveCard(
        "a", setOf(day), "Today: Party", detail, items.mapIndexed { i, text -> LiveItem(text, i < done) },
        look == null, true, 7, look, if (head == null) emptyMap() else mapOf(day to head), isMilestone
    )

    private fun face(card: LiveCard, isDone: Boolean = false) =
        LiveFace.of(LiveView(card, day, isDone, Instant.EPOCH))

    private fun kept(
        date: LocalDate?, from: LocalDate?, card: LiveCard = card(), today: LocalDate = day,
    ) = LiveFace.of(LiveKept(LiveKeep(card, listOfNotNull(date), from, null), today, date, from))

    @Test
    fun `the number is large, and the bar says what it counts`() {
        val face = face(card("Flowers", "Table", "Parents", done = 1, head = "1000 days", isMilestone = true))
        assertEquals("1000 days", face.big)
        assertEquals("Our wedding, today!", face.line)
        assertEquals(listOf("1000", "days, today!", "Our wedding"), listOf(face.huge, face.under, face.third))
        assertEquals("1 of 3 done", face.bar?.words)
        assertEquals("1000 days today!", face.title)
        assertEquals("Our wedding, next: Table", face.text)
        assertEquals("✓ Table", face.nextLabel)
        assertTrue(face.hasMedal)
        val birthday = face(card(head = "Turns 60"))
        assertEquals(listOf("Turns 60", "Our wedding, today!"), listOf(birthday.huge, birthday.under))
        val today = face(card(detail = "At seven"))
        assertEquals(
            listOf("Today", "Our wedding", "Tuesday 29 December · At seven"), listOf(today.huge, today.under, today.third)
        )
        assertEquals("Today: Our wedding", today.title)
    }

    @Test
    fun `without a list there is no bar on the day`() {
        val face = face(card(head = "1000 days"))
        assertNull(face.bar)
        assertNull(face.next)
        assertEquals("Our wedding, Tuesday 29 December", face.text)
        // One that was done before says nothing about today.
        assertNull(face(card("Cake", done = 1)).bar)
    }

    @Test
    fun `what is at the top of the screen has at most seven letters`() {
        fun chip(head: String? = null, done: Int = 0, total: Int = 0, isDone: Boolean = false) =
            face(card(*Array(total) { "$it" }, done = done, head = head), isDone).chip
        assertEquals("1000", chip("1000 days"))
        assertEquals("60", chip("Turns 60"))
        assertEquals("3 years", chip("3 years"))
        assertEquals("100000", chip("100000 days", 1, 3))
        assertEquals("Today", chip())
        assertEquals("3 of 8", chip(done = 3, total = 8))
        assertEquals("10/12", chip(done = 10, total = 12))
        assertEquals("100/120", chip(done = 100, total = 120))
        assertEquals("83%", chip(done = 1000, total = 1200))
        assertEquals("Done", chip("1000 days", 3, 3, isDone = true))
    }

    @Test
    fun `the parts of the bar add up`() {
        for (total in listOf(1, 3, 10, 11, 200)) {
            val bar = face(card(*Array(total) { "$it" })).bar!!
            assertEquals(total, bar.segments.sum())
            assertTrue(bar.segments.size <= 10)
        }
    }

    @Test
    fun `a sad day is quiet`() {
        val calm = LiveLook("Dad's death anniversary", 0x3E485C, "candle", "", "memorial", true)
        val face = face(card("Flowers", head = "3 years", look = calm, isMilestone = true))
        assertFalse(face.hasMedal)
        val ahead = kept(day.plusDays(72), day, card(look = calm))
        assertEquals("In 72 days", ahead.big)
        assertNull(ahead.bar)
        for (one in listOf(face, ahead)) assertFalse(one.toString(), "!" in "$one" || "to go" in "$one")
    }

    @Test
    fun `while the app is locked nothing tells what it is`() {
        val live = face(card(look = null, head = "1000 days"))
        assertTrue(live.isHidden)
        assertFalse("wedding" in "$live" || "1000" in "$live")
        assertEquals("An event is today", live.title)
        // It may be a death, so never "to go", nor a bar that waits for it.
        val ahead = kept(day.plusDays(72), day.plusDays(72 - 365), card(look = null))
        assertEquals("In 72 days", ahead.big)
        assertEquals("An event, Thu 11 Mar", ahead.line)
        assertNull(ahead.bar)
        assertFalse("$ahead", "to go" in "$ahead")
    }

    @Test
    fun `a card of an older version says the same as before`() {
        fun old(title: String) = face(LiveCard("a", setOf(day), title, "", emptyList(), false, true, 7))
        val milestone = old("Our wedding: 1000 days today")
        assertEquals("1000 days today", milestone.title)
        assertEquals(
            listOf("1000", "days, today", "Our wedding"), listOf(milestone.huge, milestone.under, milestone.third)
        )
        assertEquals(listOf("Trip: Rome", "3 years"), old("Trip: Rome: 3 years today").let { listOf(it.third, it.big) })
        assertEquals("Today: Party", old("Today: Party").title)
        assertEquals("Today: Exam: 5 days today", old("Today: Exam: 5 days today").title)
    }

    @Test
    fun `the days before count down and say so`() {
        val ahead = kept(day.plusDays(72), day.plusDays(72 - 365))
        assertEquals("72 days to go", ahead.big)
        assertEquals("Our wedding, Thu 11 Mar", ahead.line)
        assertEquals(listOf("72", "days to go"), listOf(ahead.huge, ahead.under))
        assertEquals("293 of 365 days", ahead.bar?.words)
        assertEquals("Tomorrow", kept(day.plusDays(1), null).big)
        assertEquals("Our wedding, 1 May 2028", kept(LocalDate.parse("2028-05-01"), day).line)
        // A list says more than the time.
        assertEquals("1 of 2 done", kept(day.plusDays(9), day.minusDays(9), card("A", "B", done = 1)).bar?.words)
        // It began after its day, or today.
        assertNull(kept(day.plusDays(9), day.plusDays(1)).bar)
        assertNull(kept(day.plusDays(9), day).bar)
        val since = kept(null, LocalDate.parse("2024-04-04"))
        assertEquals("999 days", since.big)
        assertEquals("Our wedding, since 4 Apr 2024", since.line)
        assertEquals(listOf("999", "days since 4 Apr 2024", "Our wedding"), listOf(since.huge, since.under, since.third))
        assertEquals("1 day", kept(null, day.minusDays(1)).big)
    }

    @Test
    fun `it has the same words and digits on every phone`() {
        val before = Locale.getDefault()
        try {
            Locale.setDefault(Locale.forLanguageTag("ar-EG-u-nu-arab"))
            assertEquals("Our wedding, Thu 11 Mar", kept(day.plusDays(72), day).line)
            assertEquals("1 of 3 done", face(card("A", "B", "C", done = 1)).bar?.words)
        } finally {
            Locale.setDefault(before)
        }
    }

    @Test
    fun `a long list shows what comes next`() {
        val items = Array(9) { "$it" }
        fun shown(done: Int, most: Int = 4) = face(card(*items, done = done)).shown(most).joinToString("") { it.text }
        assertEquals("0123", shown(0))
        assertEquals("2345", shown(3))
        assertEquals("5678", shown(8))
        assertEquals("3", shown(4, most = 1))
        assertEquals(2, face(card("A", "B")).shown(4).size)
    }

    @Test
    fun `the large words fit beside the picture on a narrow phone`() {
        // As wide as they are in Roboto Bold of 1 dp.
        val words = mapOf(
            "1000" to 2.3f, "Today" to 2.68f, "Turns 60" to 3.98f, "Tomorrow" to 4.53f, "In 72 days" to 4.61f
        )
        assertEquals(120f, LiveRoom.wordsWidth(320, 1f, true), 0f)
        assertEquals(128f, LiveRoom.wordsWidth(360, 1f, true), 0f)
        for (isFramed in listOf(true, false)) for (screen in listOf(320, 349, 350, 360, 411)) {
            for ((text, width) in words) {
                // At the usual size without being made smaller.
                val size = LiveRoom.hugeSize(text, 1f, isFramed)
                val room = LiveRoom.wordsWidth(screen, 1f, isFramed)
                assertTrue("$text $screen $isFramed", size * width <= room)
                assertEquals(size, LiveRoom.fit(size, size * width, room), 0f)
            }
        }
        for (scale in listOf(1.3f, 2f)) for ((text, width) in words) {
            val size = LiveRoom.hugeSize(text, scale, true)
            val room = LiveRoom.wordsWidth(320, scale, true)
            assertTrue(LiveRoom.fit(size, size * width, room) * width <= room + 0.01f)
        }
        assertEquals(20f, LiveRoom.fit(40f, 200f, 100f), 0f)
    }

    @Test
    fun `it stays within the height that Android gives`() {
        for (isFramed in listOf(true, false)) {
            assertEquals(4, LiveRoom.rows(1f, isFramed))
            assertTrue(LiveRoom.hasBar(1f, isFramed))
            for (scale in listOf(0.85f, 1f, 1.15f, 1.3f, 1.5f, 2f)) {
                val folded = LiveRoom.foldedScale(scale, isFramed)
                val lines = (if (isFramed) 16f + 12.5f else 20f + 14f) * folded * 1.2f +
                    if (LiveRoom.hasBar(scale, isFramed)) 11.5f * folded * 1.2f else 0f
                assertTrue("$scale $isFramed $lines", lines <= if (isFramed) 49f else 64f)
                assertTrue(LiveRoom.rows(scale, isFramed) in 1..4)
            }
        }
    }
}
