package com.roopesh.togetherwhere.data

import java.time.LocalDate
import java.util.Locale
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Test

class ModelsTest {
    @Test
    fun `age limits by country`() {
        assertEquals(13, Home.US.tooYoung(null, 13))
        assertEquals(13, Home.US.tooYoung(0, 12))
        assertEquals(null, Home.US.tooYoung(13, 18))
        assertEquals(null, Home.Other.tooYoung(18, null))
        assertEquals("not shared", null, Home.US.tooYoung(null, null))
        assertEquals(18, Home.India.tooYoung(13, 18))
        assertEquals(18, Home.India.tooYoung(16, 17))
        assertEquals(null, Home.India.tooYoung(18, null))
    }

    @Test
    fun `initials use just enough letters to tell people apart`() {
        assertEquals(listOf("Ma", "D", "Mi", "S"), initials(listOf("Maya", "Dev", "Mia", "Sofia")))
        assertEquals(listOf("Sam", "Sam"), initials(listOf("Sam", "Sam")))
        assertEquals(listOf("A"), initials(listOf("ana")))
    }

    @Test
    fun `amounts are read in cents`() {
        assertEquals(1250L, parseCents("12.5"))
        assertEquals(1250L, parseCents("12,50"))
        assertEquals(5L, parseCents(".05"))
        assertEquals(700L, parseCents("7."))
        listOf("", ".", "0", "0.00", "abc", "-5", "1.234", "1234567").forEach { assertNull(it, parseCents(it)) }
    }

    @Test
    fun `an uneven split loses nothing`() {
        assertEquals(listOf(3334L, 3333L, 3333L), evenShares(10000, 3))
        assertEquals(1L, evenShares(1, 4).sum())
    }

    @Test
    fun `date ranges name the second month only when it changes`() {
        assertEquals("Apr 15 to 18", dateRange(LocalDate.of(2027, 4, 15), 3, Locale.US))
        assertEquals("Apr 29 to May 2", dateRange(LocalDate.of(2027, 4, 29), 3, Locale.US))
    }

    @Test
    fun `a trip counts what is set`() {
        assertEquals(listOf(1, 5), listOf(Demo.trip, Demo.lake).map { it.setCount })
        assertFalse("someone still owes", Demo.lake.copy(payments = Demo.lake.payments.drop(1)).costsSet)
        val mine = Demo.lake.costs.first().let { it.copy(shares = listOf(Share(it.paidBy, it.amountCents))) }
        assertFalse("a cost that's all yours has nothing to settle", Demo.lake.copy(costs = listOf(mine), payments = emptyList()).costsSet)
        assertFalse("no costs yet", Demo.lake.copy(costs = emptyList(), payments = emptyList()).costsSet)
    }
}
