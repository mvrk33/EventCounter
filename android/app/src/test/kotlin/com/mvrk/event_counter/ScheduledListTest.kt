package com.mvrk.event_counter

import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Test
import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneId

class ScheduledListTest {
    private val india = ZoneId.of("Asia/Kolkata")
    private val california = ZoneId.of("America/Los_Angeles")

    private fun time(text: String, zone: ZoneId = india): Instant =
        LocalDateTime.parse(text).atZone(zone).toInstant()

    private fun item(
        at: String, zone: String, payload: String? = null, isDaily: Boolean = false, id: Int = 1,
        mode: String = "exactAllowWhileIdle",
    ): JSONObject = JSONObject().put("id", id).put("title", "\uD83C\uDF82 Mum / Dad").put("scheduledDateTime", at)
        .put("timeZoneName", zone).put("scheduleMode", mode).put("calledAt", 1798000000000)
        .putOpt("payload", payload).also { if (isDaily) it.put("matchDateTimeComponents", "Time") }

    private fun corrected(
        item: JSONObject, now: Instant, zone: ZoneId = india, canBeExact: Boolean = true,
    ): JSONObject? = JSONArray(
        ScheduledList.corrected("[$item]", now, zone, canBeExact).json
    ).optJSONObject(0)

    private val saturday = item("2027-01-02T09:00:00", "Asia/Kolkata", "2027-01-02|2027-01-02T03:30:00.000Z|Mum")

    @Test
    fun `what is right stays as it is`() {
        val later = item("2027-01-03T09:00:00", "Asia/Kolkata", "2027-01-05|x|Dentist", id = 2)
        val list = "[$saturday,$later]"
        val result = ScheduledList.corrected(list, time("2027-01-01T12:00:00"), india, true)
        assertEquals(JSONArray(list).toString(), result.json)
        assertEquals(emptyList<Int>(), result.dropped)
    }

    @Test
    fun `after the phone was off, a reminder comes late but not after the day itself`() {
        // On the day before, about the next day, which is still to come.
        val before = item("2027-01-01T09:00:00", "Asia/Kolkata", "2027-01-02|x|Mum")
        assertEquals(before.toString(), corrected(before, time("2027-01-02T07:00:00")).toString())
        assertEquals(saturday.toString(), corrected(saturday, time("2027-01-02T21:00:00")).toString())
        val result = ScheduledList.corrected("[$saturday]", time("2027-01-03T00:01:00"), india, true)
        assertEquals("[]", result.json)
        assertEquals(listOf(1), result.dropped)
    }

    @Test
    fun `an old one that says today is only for that day`() {
        val old = item("2027-01-02T03:30:00", "Etc/UTC", "2027-01-02T03:30:00.000Z|Mum")
        assertEquals(old.toString(), corrected(old, time("2027-01-02T21:00:00")).toString())
        assertEquals(null, corrected(old, time("2027-01-03T07:00:00")))
        // Its time in another place is not known.
        assertEquals("Etc/UTC", corrected(old, time("2027-01-01T07:00:00"), california)!!.getString("timeZoneName"))
    }

    @Test
    fun `times follow the clock to another time zone`() {
        val moved = corrected(saturday, time("2027-01-01T12:00:00"), california)!!
        assertEquals("America/Los_Angeles", moved.getString("timeZoneName"))
        assertEquals("2027-01-02T09:00:00", moved.getString("scheduledDateTime"))
        val daily = item("2027-01-02T20:00:00", "Asia/Kolkata", "daily", isDaily = true)
        assertEquals("America/Los_Angeles",
            corrected(daily, time("2027-01-01T12:00:00"), california)!!.getString("timeZoneName"))
    }

    @Test
    fun `a daily one that was missed waits for its next time`() {
        val daily = item("2027-01-02T20:00:00", "Asia/Kolkata", "daily", isDaily = true)
        fun next(now: String) = corrected(daily, time(now))!!.getString("scheduledDateTime")
        assertEquals("2027-01-02T20:00:00", next("2027-01-02T21:59:00"))
        assertEquals("2027-01-05T20:00:00", next("2027-01-05T07:00:00"))
        assertEquals("2027-01-06T20:00:00", next("2027-01-05T20:01:00"))
    }

    @Test
    fun `a day can be left out, and the days after it stay`() {
        val daily = item("2027-01-02T20:00:00", "Asia/Kolkata", "daily", isDaily = true)
        val other = item("2027-01-02T08:00:00", "Asia/Kolkata", "daily", isDaily = true, id = 2)
        val day = LocalDate.of(2027, 1, 2)
        fun without(day: LocalDate, id: Int = 1) = ScheduledList.without("[$saturday,$daily,$other]", id, day, india)
        // Not the reminder of an event, whatever its number.
        val result = without(day)!!
        val list = JSONArray(result.json)
        assertEquals(saturday.toString(), list.get(0).toString())
        assertEquals("2027-01-03T20:00:00", list.getJSONObject(1).getString("scheduledDateTime"))
        assertEquals(other.toString(), list.get(2).toString())
        assertEquals(time("2027-01-03T20:00:00"), result.time)
        assertEquals(true, result.isExact)
        // Its time that day is over, or it was left out already.
        assertEquals(null, without(LocalDate.of(2027, 1, 1)))
        assertEquals(null, ScheduledList.without(result.json, 1, day, india))
        assertEquals(null, without(day, id = 3))
        // A restart does not bring it back.
        val restarted = ScheduledList.corrected(result.json, time("2027-01-02T12:00:00"), india, true)
        assertEquals("2027-01-03T20:00:00",
            JSONArray(restarted.json).getJSONObject(1).getString("scheduledDateTime"))
    }

    @Test
    fun `alarms are exact exactly if that is allowed`() {
        val now = time("2027-01-01T12:00:00")
        assertEquals("inexactAllowWhileIdle",
            corrected(saturday, now, canBeExact = false)!!.getString("scheduleMode"))
        val inexact = item("2027-01-02T09:00:00", "Asia/Kolkata", "2027-01-02|x|", mode = "inexactAllowWhileIdle")
        assertEquals("exactAllowWhileIdle", corrected(inexact, now)!!.getString("scheduleMode"))
    }

    @Test
    fun `leaves alone what it does not know`() {
        val now = time("2027-01-05T12:00:00")
        for (item in listOf("""{"id":1,"repeatInterval":"Daily"}""", """{"scheduledDateTime":"soon","timeZoneName":"Mars"}""", "7")) {
            assertEquals(JSONArray("[$item]").toString(), ScheduledList.corrected("[$item]", now, india, true).json)
        }
        assertThrows(JSONException::class.java) { ScheduledList.corrected("{", now, india, true) }
    }
}
