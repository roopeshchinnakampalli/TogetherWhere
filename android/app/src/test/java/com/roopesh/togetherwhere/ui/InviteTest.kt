package com.roopesh.togetherwhere.ui

import org.junit.Assert.assertEquals
import org.junit.Test

class InviteTest {
    @Test
    fun `reads a code however it arrives`() {
        assertEquals("ABC234", cleanCode("abc 234"))
        assertEquals("ABC234", cleanCode("ABC-234-XYZ"))
        assertEquals("AUGKFU", cleanCode("Join my trip \"Spring\" on Togetherwhere: https://www.togetherwhere.com/join/AUGKFU"))
        assertEquals("AUGKFU", cleanCode("togetherwhere://join/augkfu"))
        assertEquals("", cleanCode("!!"))
    }
}
