package com.roopesh.togetherwhere.ui

import java.io.File
import kotlinx.serialization.json.Json
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class WorldMapTest {
    @Test
    fun `the map frames every place`() {
        val one = frame(listOf(44.36 to -68.24), 300f, 400f, 4.6)
        assertEquals(44.36, one.lat, 0.001)
        assertEquals(-68.24, one.lon, 0.001)
        assertEquals(4.6, one.zoom, 0.0)

        // Half the world across 256 dp is zoom 0
        assertEquals(0.0, frame(listOf(0.0 to -90.0, 0.0 to 90.0), 256f, 400f, 4.6).zoom, 0.001)

        // Places close together don't zoom in further than asked
        assertEquals(4.1, frame(listOf(44.0 to -68.0, 44.1 to -68.1), 300f, 400f, 4.1).zoom, 0.0)
    }

    @Test
    fun `the map style gets every color`() {
        val source = File("src/main/assets/style.json").readText()
        for (colors in listOf(LightPalette, DarkPalette)) {
            val style = mapStyle(source, "pmtiles://file:///world.pmtiles", colors)
            Json.parseToJsonElement(style)
            assertFalse("a color is missing", Regex("""\{[a-z]+\}""").containsMatchIn(style))
        }
        assertTrue(mapStyle(source, "", LightPalette).contains("#7CCDF0"))
    }
}
