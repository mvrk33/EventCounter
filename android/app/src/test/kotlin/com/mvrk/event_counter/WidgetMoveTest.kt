package com.mvrk.event_counter

import org.junit.Assert.assertEquals
import org.junit.Test

class WidgetMoveTest {
    private fun Map<String, Any?>.moved(vararg moves: Pair<Int, Int>, now: Long = 5) = toMutableMap().also {
        WidgetMove.changes(this, moves.toList(), now).forEach { (key, value) ->
            if (value == null) it.remove(key) else it[key] = value
        }
    }

    private val old = mapOf(
        "known_widget_ids" to "5,7",
        "w_title" to "next", "w_schedule" to "[]",
        "w_5_event_id" to "birthday", "w_5_transparent" to true,
        "w_7_event_id" to "trip",
        "w_55_event_id" to "other",
    )

    @Test
    fun `a widget keeps its event under its new number`() {
        assertEquals(
            old - setOf("w_5_event_id", "w_5_transparent") + mapOf(
                "known_widget_ids" to "7,12", "w_12_event_id" to "birthday", "w_12_transparent" to true,
            ),
            old.moved(5 to 12)
        )
        assertEquals(old, old.moved(5 to 5, 7 to 7))
    }

    @Test
    fun `numbers may overlap, told together or for each size`() {
        val expected = old - setOf("w_5_event_id", "w_5_transparent", "w_7_event_id") + mapOf(
            "w_5_event_id" to "trip", "w_7_event_id" to "birthday", "w_7_transparent" to true,
        )
        fun Map<String, Any?>.sorted() =
            this + ("known_widget_ids" to (this["known_widget_ids"] as String).split(",").sorted())
        assertEquals(expected.sorted(), old.moved(5 to 7, 7 to 5).sorted())
        assertEquals(expected.sorted(), old.moved(5 to 7).moved(7 to 5).sorted())
        assertEquals(expected.sorted(), old.moved(7 to 5).moved(5 to 7).sorted())
    }

    @Test
    fun `a widget without settings does not take those of another`() {
        val plain = mapOf("known_widget_ids" to "5,7", "w_5_event_id" to "birthday")
        assertEquals(
            mapOf("known_widget_ids" to "7,9", "w_7_event_id" to "birthday"),
            plain.moved(5 to 7).moved(7 to 9)
        )
    }

    @Test
    fun `what was put aside on another phone long ago does not count`() {
        val moved = old.moved(5 to 7)
        assertEquals("birthday", moved.moved(7 to 20, now = 1_000_000_000)["w_20_event_id"])
    }

    @Test
    fun `a kind has its choice beside those for events, and is not one of them`() {
        var data = mapOf<String, Any?>(
            "known_widget_ids" to "7", "w_7_title" to "Goa", "w_3_choice" to "[\"a\"]"
        )
        fun apply(changes: Map<String, Any?>) {
            data = (data + changes).filterValues { it != null }
        }
        // The new number of the kind is the old one of the event, whose turn comes next.
        apply(WidgetMove.kindChanges(data, listOf(3 to 7), 1000))
        assertEquals("[\"a\"]", data["w_7_choice"])
        apply(WidgetMove.changes(data, listOf(7 to 3), 1001))
        assertEquals("Goa", data["w_3_title"])
        assertEquals("[\"a\"]", data["w_7_choice"])
        assertEquals("3", data["known_widget_ids"])
        assertEquals(setOf("w_7_choice", "w_3_title", "known_widget_ids"), data.keys)

        // And the other way round.
        data = mapOf("known_widget_ids" to "7", "w_7_title" to "Goa", "w_3_choice" to "[]")
        apply(WidgetMove.changes(data, listOf(7 to 3), 1000))
        apply(WidgetMove.kindChanges(data, listOf(3 to 7), 1001))
        assertEquals(mapOf("known_widget_ids" to "3", "w_3_title" to "Goa", "w_7_choice" to "[]"), data)
    }
}
