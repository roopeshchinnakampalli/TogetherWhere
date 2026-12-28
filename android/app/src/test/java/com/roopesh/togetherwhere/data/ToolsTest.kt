package com.roopesh.togetherwhere.data

import java.util.Locale
import kotlinx.serialization.json.Json
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ToolsTest {
    @Test
    fun `links are found in what people paste`() {
        assertEquals("https://chat.whatsapp.com/Abc", findLink("Open this link to join my WhatsApp Group: https://chat.whatsapp.com/Abc"))
        assertEquals("https://t.me/+x", findLink("See photos.Then go: https://t.me/+x"))
        assertEquals("https://photos.app.goo.gl/b3", findLink(" photos.app.goo.gl/b3 "))
        assertEquals("https://a.example/x", findLink("HTTP://a.example/x"))
        listOf("", "hello", "javascript:alert(1)", "whatsapp://send", "https://", "https://localhost").forEach { assertNull(it, findLink(it)) }
        assertEquals("WhatsApp", linkService("https://chat.whatsapp.com/Abc"))
        assertEquals("example.com", linkService("https://www.example.com/x"))
        assertEquals("noticloud.com", linkService("https://noticloud.com/x"))
    }

    @Test
    fun `payment names and links`() {
        assertEquals("maya-r", PayNames.clean(" @maya-r "))
        assertEquals("mayar", PayNames.clean("https://paypal.me/mayar?x=1"))
        assertNull(PayNames.clean(" @ "))
        val maya = PayNames("maya-r", "mayar", "98765@okaxis")
        assertNull(maya.problem)
        assertNotNull(PayNames(venmo = "maya r").problem)
        assertNotNull(PayNames(upi = "maya").problem)
        assertEquals("https://venmo.com/maya-r?txn=pay&amount=18.05&note=Beach%20%26%20sun", maya.venmoLink(1805, "Beach & sun"))
        assertEquals("https://paypal.me/mayar/18.05USD", maya.paypalLink(1805))
        assertFalse(PayNames("maya-r").worksFor("INR"))
        assertTrue(maya.worksFor("INR"))
    }

    @Test
    fun `bookings say when they are`() {
        val (stay, van) = Demo.trip.bookings
        assertEquals("Apr 15 to 18", stay.whenText(Locale.US))
        assertEquals("Apr 15, 11:30 AM", van.whenText(Locale.US).replace('\u202f', ' '))
    }

    @Test
    fun `only friends without days are reminded`() {
        val trip = Demo.trip.copy(everyone = Demo.trip.everyone.map { it.copy(freeDays = emptyList()) })
        assertTrue(Demo.trip.waitingFor(Demo.trip.people[0]).isEmpty())
        assertEquals(listOf("Maya", "Dev", "Sofia", "Mia"), trip.waitingFor(trip.people[0]).map { it.name })
        assertTrue("the dates are set", trip.copy(startDate = "2027-04-15").waitingFor(trip.people[0]).isEmpty())
    }

    /** The shape the database sends */
    @Test
    fun `reads the tools from the server`() {
        val trip = Json { ignoreUnknownKeys = true }.decodeFromString<Trip>(
            """{"id":"t","name":"Test","cover":"lake","nights":2,"currency":"INR","invite_code":"AUGKFU","chat_url":"https://t.me/+x",
            "members":[{"id":"a","name":"Ana","user_id":"u","joined_at":"1","pay":{"venmo":null,"paypal":null,"upi":"ana@okaxis"}},{"id":"b","name":"Former member","user_id":null,"left_at":"2","pay":null}],
            "photos":[{"id":"h","url":"https://photos.app.goo.gl/x","name":"Beach","trip_id":"t","added_by":"a","created_at":"3"}],
            "bookings":[{"id":"b","kind":"flight","name":"Flight","trip_id":"t","added_by":"a","everyone":false,"end_day":null,"start_day":"2030-04-10","start_time":"08:05:00","confirmation":"","created_at":"3"}],
            "packing":[{"id":"g","name":"Cooler","trip_id":"t","added_by":"a","brought_by":null,"created_at":"3"}]}""",
        )
        assertEquals("ana@okaxis", trip.people[0].pay?.upi)
        assertEquals(BookingKind.Flight, trip.bookings[0].kind)
        assertFalse(trip.bookings[0].everyone)
        assertNull(trip.packing[0].broughtBy)
        assertEquals("https://t.me/+x", trip.chatUrl)
    }
}
