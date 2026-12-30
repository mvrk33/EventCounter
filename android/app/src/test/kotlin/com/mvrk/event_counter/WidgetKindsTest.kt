package com.mvrk.event_counter

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.time.LocalDate
import javax.xml.parsers.DocumentBuilderFactory

class WidgetKindsTest {
    private fun resource(path: String) = File("src/main/res/$path")

    @Test
    fun `the manifest and the resources have all of them`() {
        val receivers = DocumentBuilderFactory.newInstance().newDocumentBuilder()
            .parse(File("src/main/AndroidManifest.xml")).getElementsByTagName("receiver")
        val all = (0 until receivers.length).map { receivers.item(it).attributes }
            .associateBy { it.getNamedItem("android:name").nodeValue }
        for (kind in WidgetKind.entries) {
            val receiver = all[".${kind.provider.simpleName}"]
            assertNotNull(kind.key, receiver)
            assertEquals("@bool/widget_${kind.key}_ready", receiver!!.getNamedItem("android:enabled").nodeValue)
            assertEquals("@string/widget_${kind.key}", receiver.getNamedItem("android:label").nodeValue)
            assertTrue(resource("drawable-nodpi/widget_preview_${kind.key}.webp").exists())
            assertEquals(
                kind.key, kind.view.choice != null,
                "android:configure" in resource("xml/widget_${kind.key}_info.xml").readText()
            )
            assertSame(kind, WidgetKind.of(kind.key))
            assertSame(kind, WidgetKind.of(kind.provider))
        }
        assertNull(WidgetKind.of("event"))
        assertNull(WidgetKind.of(null as String?))
    }

    private val sizes = listOf(40, 57, 73, 100, 110, 150, 168, 203, 250, 320, 350, 500, 700)
    private val scales = listOf(0.85f, 1f, 1.3f, 2f)

    @Test
    fun `the words of the Moon fit below or beside it in every size`() {
        for (width in sizes) for (height in sizes) for (scale in scales) {
            val fit = MoonFit.of(width, height, scale)
            val at = "$width x $height, $scale: $fit"
            assertTrue(at, fit.moon >= 16 && fit.moon <= width - 24)
            val lines = listOf(fit.hasName to 13.5f, fit.hasNext to 12f, fit.hasHeading to 13f)
                .filter { it.first }.sumOf { (it.second * 1.35f * scale).toDouble() }
            if (!fit.isWide) assertTrue(at, lines + fit.moon <= height - 24 + 0.01 || height == 40)
            else assertTrue(at, fit.words >= 60)
            if (fit.hasNext) assertTrue(at, fit.hasName)
        }
        // As in the drawing.
        val drawn = MoonFit.of(168, 168, 1f)
        assertTrue(drawn.hasHeading && drawn.hasName && drawn.hasNext && drawn.moon >= 66)
        assertTrue(MoonFit.of(350, 64, 1f).isWide)
        assertEquals(false, MoonFit.of(57, 57, 1f).hasName)
    }

    @Test
    fun `the year counts today, and its last dot is for its last day`() {
        assertEquals(YearCount(364, 365), YearCount.of(LocalDate.parse("2026-12-30")))
        assertEquals(1, YearCount.of(LocalDate.parse("2026-12-30")).left)
        assertEquals(YearCount(366, 366), YearCount.of(LocalDate.parse("2028-12-31")))
        assertEquals(1, YearCount(1, 365).filled(98))
        assertEquals(97, YearCount(364, 365).filled(98))
        assertEquals(98, YearCount(365, 365).filled(98))
        assertEquals(200, YearCount(200, 365).filled(365))
    }

    @Test
    fun `the dots of the year fit in every size, one for each day if there is room`() {
        for (width in sizes) for (height in sizes) for (scale in scales) {
            val fit = YearFit.of(365, width, height, scale)
            val dots = fit.dots ?: continue
            val at = "$width x $height, $scale: $fit"
            assertTrue(at, dots.width <= width - 32 + 0.01f)
            val lines = (24 + (if (fit.hasLeft) 12 * 1.35f else 0f) +
                (if (fit.hasHeading) 13.5f * 1.35f else 0f)) * scale
            assertTrue(at, dots.height + 14 + lines <= height - 24 + 0.01f)
            assertTrue(at, dots.dot >= 1.5f)
        }
        val small = YearFit.of(365, 168, 168, 1f)
        assertEquals(98, small.dots!!.count)
        assertEquals(14, small.dots.columns)
        assertTrue(small.hasHeading && small.hasLeft)
        assertEquals(365, YearFit.of(365, 350, 230, 1f).dots!!.count)
        assertNull(YearFit.of(365, 57, 57, 1f).dots)
    }

    @Test
    fun `dots stand in rows`() {
        val grid = DotGrid(5, 3, 10f)
        assertEquals(2, grid.rows)
        for ((i, middle) in listOf(0 to 3.3f, 4 to 13.3f)) {
            assertEquals(middle, grid.at(i).first, 0.01f)
            assertEquals(middle, grid.at(i).second, 0.01f)
        }
        assertEquals(26.6f, grid.width, 0.01f)
        assertEquals(16.6f, grid.height, 0.01f)
    }

    @Test
    fun `the line of points goes most of the way to the next`() {
        val points = LinePoint.spread(4, reached = 2)
        assertEquals(listOf(0.125f, 0.375f, 0.625f, 0.875f), points.map { it.at })
        assertEquals("REACHED REACHED NEXT LATER", points.joinToString(" ") { "${it.state}" })
        val reached = LinePoint.reached(points)
        assertTrue(reached > 0.375f && reached < 0.625f)
        assertEquals(1f, LinePoint.reached(LinePoint.spread(3, 3)), 0f)
        assertEquals(0f, LinePoint.reached(emptyList()), 0f)
        assertTrue(LinePoint.reached(LinePoint.spread(3, 0)) > 0)
    }

    @Test
    fun `text gets smaller, and goes before it cannot be read`() {
        assertEquals(12f, TextFit.line("Full on 2 May", 12f, 136, 1f)!!, 0f)
        assertTrue(TextFit.line("Full on 23 September", 12f, 120, 1f)!! < 12f)
        assertNull(TextFit.line("Full on 23 September", 12f, 60, 1f))
        assertNull(TextFit.line("", 12f, 60, 1f))
        // Enlarged by the phone, it is as wide as the room at most.
        val large = TextFit.line("Full on 23 September", 12f, 136, 2f)!!
        assertTrue(20 * 0.57f * large * 2 <= 136.01f)
        assertTrue(TextFit.words("Open Event Counter", 15f, 33, 1f) < 8f)
        assertEquals(15f, TextFit.words("Open Event Counter", 15f, 200, 1f), 0f)
    }

    @Test
    fun `a note keeps what matters most`() {
        assertEquals(NoteFit(true, true, true), NoteFit.of(350, 150, 1f, hasNumber = true))
        assertEquals(NoteFit(true, false, false), NoteFit.of(57, 57, 1f, hasNumber = false))
        // The days alone.
        assertEquals(NoteFit(false, false, false), NoteFit.of(57, 57, 1f, hasNumber = true))
    }
}
