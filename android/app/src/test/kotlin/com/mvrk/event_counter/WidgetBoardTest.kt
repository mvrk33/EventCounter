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
import java.time.LocalDate

class WidgetBoardTest {
    @get:Rule
    val folder = TemporaryFolder()

    /** widget_kinds_test.dart tests the app with the same. */
    private val example = JSONObject(File("../../test/features/widgets/widget_boards.json").readText())
    private val today = LocalDate.parse(example.getString("today"))
    private val files by lazy { BoardFiles(File(folder.root, "widgets")) }

    private fun day(text: String) = LocalDate.parse(text)
    private fun boards(vararg all: Pair<String, Any?>) = JSONObject().apply {
        all.forEach { (key, value) -> put(key, value ?: JSONObject.NULL) }
    }

    @Test
    fun `it shows the right night without the app, until it knows no more`() {
        files.replace(example.getJSONObject("boards"), isHidden = false)
        val moon = files.read("moon", isHidden = false)!!
        assertEquals(0.52, moon.on(today)!!.getDouble("lit"), 0.0)
        assertEquals(0.41, moon.on(today.plusDays(1))!!.getDouble("lit"), 0.0)
        assertNull(moon.on(today.plusDays(2)))
        // The clock was set back.
        assertNull(moon.on(today.minusDays(1)))
    }

    @Test
    fun `an entry holds until the next one`() {
        val board = WidgetBoard.parse(
            """{"days": {"2027-02-01": {"n": 2}, "2026-12-30": {"n": 1}}, "end": "2027-02-10"}"""
        )!!
        assertEquals(1, board.on(day("2027-01-31"))!!.getInt("n"))
        assertEquals(2, board.on(day("2027-02-01"))!!.getInt("n"))
        assertEquals(2, board.on(day("2027-02-10"))!!.getInt("n"))
        assertNull(board.on(day("2027-02-11")))
        assertNull(WidgetBoard.parse("""{"days": {"2026-12-30": {}}}""")!!.on(today))
        assertNull(WidgetBoard.parse("nothing"))
    }

    @Test
    fun `each choice has its own, and a deleted one has none`() {
        val board = WidgetBoard.parse(
            """{"of": {"a": {"days": {"2026-12-30": {"n": 1}}, "end": "2026-12-31"}}}"""
        )!!
        assertEquals(1, board.of("a")!!.on(today)!!.getInt("n"))
        assertNull(board.of("b"))
        assertNull(WidgetBoard.parse("{}")!!.of("a"))
    }

    @Test
    fun `what the app does not send any more goes, and null keeps it`() {
        val board = JSONObject().put("x", 1)
        files.replace(boards("moon" to board, "wait" to board, "../plan" to board), isHidden = false)
        assertNotNull(files.read("wait", isHidden = false))
        files.of(7).mkdirs()
        val photo = File(files.of(7), "photo.jpg").apply { writeText("x") }
        files.replace(boards("moon" to null), isHidden = false)
        assertNotNull(files.read("moon", isHidden = false))
        assertNull(files.read("wait", isHidden = false))
        // That of a single widget is not from the app.
        assertTrue(photo.exists())
        assertEquals(listOf("moon.json"), files.of(7).parentFile!!.list()!!.filter { it != "7" })
        assertFalse(File(folder.root, "plan.json").exists())
    }

    @Test
    fun `names go when the app is locked, also if the app keeps the board`() {
        val board = JSONObject().put("name", "Our wedding")
        files.replace(boards("line" to board), isHidden = false)
        // The plan says so a moment before the boards come.
        assertNull(files.read("line", isHidden = true))
        files.replace(boards("line" to null), isHidden = true)
        assertNull(files.read("line", isHidden = false))
        assertTrue(File(folder.root, "widgets").list()!!.isEmpty())

        files.replace(boards("line" to JSONObject().put("days", 3)), isHidden = true)
        files.replace(boards("line" to null), isHidden = true)
        assertNotNull(files.read("line", isHidden = true))
    }

    @Test
    fun `a damaged file counts as none`() {
        files.replace(boards("moon" to JSONObject()), isHidden = false)
        File(folder.root, "widgets/moon.json").writeText("{\"hidden\":")
        assertNull(files.read("moon", isHidden = false))
        files.replace(boards("moon" to JSONObject()), isHidden = false)
        assertNotNull(files.read("moon", isHidden = false))
    }

    @Test
    fun `what can be chosen`() {
        files.replace(example.getJSONObject("boards"), isHidden = false)
        val board = files.read(BoardFiles.CHOICES, isHidden = false)
        assertEquals(
            listOf(
                WidgetChoice("trip", "Goa", "2 January 2027", "airplane", "✈️"),
                WidgetChoice("past", "Marathon", "1 May 2026", "trophy", "🏆")
            ), WidgetChoice.all(board, "event")
        )
        assertTrue(WidgetChoice.all(board, "folder").isEmpty())
        assertTrue(WidgetChoice.all(null, "event").isEmpty())
    }

    @Test
    fun `a choice of several goes without the first line, and has an end`() {
        assertEquals(setOf(0), WidgetChoice.after(0, setOf(0, 2, 3), 3))
        assertEquals(setOf(2), WidgetChoice.after(2, setOf(0, 2), 3))
        assertEquals(setOf(0), WidgetChoice.after(2, emptySet(), 3))
        assertEquals(setOf(1, 2, 3), WidgetChoice.after(4, setOf(1, 2, 3, 4), 3))
    }

    @Test
    fun `not chosen is not the same as moving on by itself`() {
        assertNull(MoreWidgets.parseChoice(null))
        assertNull(MoreWidgets.parseChoice("a"))
        assertEquals(emptyList<String>(), MoreWidgets.parseChoice("[]"))
        assertEquals(listOf("a", "b"), MoreWidgets.parseChoice("[\"a\",\"b\"]"))
    }
}
