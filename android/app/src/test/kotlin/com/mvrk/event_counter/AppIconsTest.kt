package com.mvrk.event_counter

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class AppIconsTest {
    private val all = listOf("Main", "Ocean", "Coral")

    private fun icons(vararg on: String) = all.associateWith { it in on }

    private fun iconChange(wanted: String?, icons: Map<String, Boolean>) =
        iconChange(wanted, "Main", icons)

    private fun iconRepair(wanted: String?, icons: Map<String, Boolean>) =
        iconRepair(wanted, "Main", icons)

    @Test
    fun `the new one goes on and the old one off`() {
        assertEquals(IconChange("Ocean", listOf("Main")), iconChange("Ocean", icons("Main")))
        assertEquals(IconChange("Main", listOf("Coral")), iconChange("Main", icons("Coral")))
    }

    @Test
    fun `nothing changes if it is on already`() {
        assertEquals(IconChange(null, emptyList()), iconChange("Ocean", icons("Ocean")))
    }

    @Test
    fun `an icon that is gone becomes the default`() {
        assertEquals(IconChange("Main", listOf("Coral")), iconChange("Gone", icons("Coral")))
        assertEquals(IconChange("Main", emptyList()), iconRepair("Gone", icons()))
        assertEquals(IconChange("Main", emptyList()), iconRepair(null, icons()))
    }

    @Test
    fun `an interrupted change is finished`() {
        assertEquals(IconChange(null, listOf("Main")), iconRepair("Ocean", icons("Main", "Ocean")))
        // Chosen again in between.
        assertEquals(
            IconChange("Coral", listOf("Main", "Ocean")), iconRepair("Coral", icons("Main", "Ocean"))
        )
    }

    @Test
    fun `a start does not change the icon`() {
        assertNull(iconRepair("Ocean", icons("Main")))
        assertNull(iconRepair(null, icons("Coral")))
    }

    @Test
    fun `one is on after every step, wherever it stops`() {
        for (wanted in all + "Gone") for (on in 0 until 8) {
            val before = all.filterIndexed { i, _ -> on shr i and 1 == 1 }
            val change = iconChange(wanted, icons(*before.toTypedArray()))
            val now = before.toMutableSet()
            change.turnOn?.let(now::add)
            for (name in change.turnOff) {
                assertEquals(true, now.isNotEmpty())
                now -= name
            }
            assertEquals(setOf(if (wanted in all) wanted else "Main"), now)
        }
    }
}
