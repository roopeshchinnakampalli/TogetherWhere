package com.roopesh.togetherwhere.data

import com.roopesh.togetherwhere.data.TripGlance.Moment
import java.time.LocalDateTime
import java.util.Locale
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Before
import org.junit.Test

class TripCardTest {
    @Before
    fun words() = Locale.setDefault(Locale.US)

    private fun card(trip: Trip) = TripCard.of(trip, Demo.USER, trip.places, trip.thingsToDo, trip.bookings, trip.packing)!!
    private fun at(time: String) = LocalDateTime.parse(time)
    private val spring = Demo.trip.copy(startDate = "2027-04-15", placeId = "2")

    @Test
    fun whatItSaysAsATripGoesOn() {
        assertEquals(Moment.Planning, TripGlance(listOf(card(Demo.trip)), null, at("2027-04-01T09:00")).moment)
        assertEquals(listOf("Pick dates", "Packing", "5 people in"), card(Demo.trip).before.map { it.title })
        fun glance(time: String) = TripGlance(listOf(card(spring)), null, at("2027-04-$time"))
        fun rows(time: String, most: Int = 3) = glance(time).rows(most).map { it.title }

        assertEquals(Moment.Before(5), glance("10T09:00").moment)
        assertEquals("the first booking is next", listOf("Find things to do", "Packing", "Flight to Norfolk"), rows("10T09:00"))
        assertEquals("Flight to Norfolk", (glance("15T07:40").moment as Moment.Next).stop.title)
        assertEquals(listOf("Flight to Norfolk", "Van from Norfolk airport", "Check in to Nags Head house"), rows("15T07:40"))
        assertEquals("the flight has left", listOf("2", "1"), glance("15T08:05").today.map { it.id })
        assertEquals("nothing left to count down to", Moment.During(1), glance("15T12:00").moment)
        assertEquals(listOf("Check in to Nags Head house"), rows("15T12:00", 1))
        assertEquals(listOf("Find things to do"), rows("16T09:00", 1))
        assertEquals(Moment.During(4), glance("18T09:00").moment)
        assertEquals(listOf("Check out of Nags Head house"), rows("18T09:00", 1))
        assertEquals(Moment.Over, glance("19T09:00").moment)
        assertEquals("settle", glance("19T09:00").step?.page)
    }

    @Test
    fun whichTripItShows() {
        fun trip(id: String, start: String?, owes: Boolean = false) =
            TripCard(id, id, "lake", startDay = start, nights = 2, people = 2, after = if (owes) listOf(TripCard.Step("Settle up", "", StepIcon.Money, "settle")) else emptyList())
        val ended = trip("ended", "2027-05-25", owes = true)
        val near = trip("near", "2027-06-05")
        val far = trip("far", "2027-09-01")
        val someday = trip("someday", null)
        val old = trip("old", "2027-01-01")
        fun shown(vararg cards: TripCard, chosen: String? = null) = TripGlance(cards.toList(), chosen, at("2027-06-01T09:00")).card?.id
        assertEquals("you leave this week", "near", shown(ended, far, near, someday))
        assertEquals("money from a trip that just ended", "ended", shown(far, someday, ended))
        assertEquals("far", shown(someday, far, old))
        assertEquals("someday", shown(old, someday))
        assertEquals("far", shown(near, far, chosen = "far"))
        assertEquals("near", shown(near, far, chosen = "deleted"))
        assertEquals(Moment.NoTrip, TripGlance(listOf(old), null, at("2027-06-01T09:00")).moment)
        assertEquals(Moment.NoTrip, TripGlance(emptyList(), null, at("2027-06-01T09:00")).moment)
        assertEquals(Moment.Closed, TripGlance(null, null, at("2027-06-01T09:00")).moment)
    }

    @Test
    fun noAmountsOrCodes() {
        val owed = card(Demo.lake.copy(payments = Demo.lake.payments.filter { it.from != "sofia" }))
        assertEquals("Sofia owes you", owed.after.first().title)
        val owing = card(Demo.lake.copy(costs = Demo.lake.costs.map { it.copy(paidBy = "maya") }, payments = emptyList()))
        assertEquals("Settle up with Maya", owing.after.first().title)
        val words = Backend.json.encodeToString(listOf(owed, owing, card(spring)))
        listOf("HMQ4TX", "7730182", "100", "250", "S Virginia Dare", "$").forEach { assertFalse(it, it in words) }
    }

    @Test
    fun whenItChanges() {
        val cards = listOf(card(spring))
        assertEquals(at("2027-04-15T00:00"), TripGlance.nextChange(cards, at("2027-04-14T20:00")))
        assertEquals(at("2027-04-15T08:05"), TripGlance.nextChange(cards, at("2027-04-15T00:00")))
        assertEquals(at("2027-04-15T11:30"), TripGlance.nextChange(cards, at("2027-04-15T08:05")))
        assertEquals(at("2027-04-16T00:00"), TripGlance.nextChange(cards, at("2027-04-15T11:30")))
        assertNull(TripGlance.nextChange(emptyList(), at("2027-04-15T11:30")))
    }

    @Test
    fun aTapOpensItsPage() {
        val id = "0b6e1c1e-0000-4000-8000-000000000001"
        listOf(TripLink(id), TripLink(id, "packing"), TripLink(null)).forEach { assertEquals(it, TripLink.read(it.url)) }
        assertEquals("a page this version doesn't have", TripLink(id), TripLink.read("togetherwhere://trip/$id/karaoke"))
        listOf("togetherwhere://join/ABC234", "togetherwhere://trip/demo/trip", "https://www.togetherwhere.com/join/ABC234").forEach { assertNull(it, TripLink.read(it)) }
    }
}
