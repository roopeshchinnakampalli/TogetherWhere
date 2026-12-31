package com.roopesh.togetherwhere.data

import androidx.compose.animation.core.spring
import androidx.compose.foundation.layout.size
import androidx.compose.ui.graphics.drawscope.scale
import com.roopesh.togetherwhere.ui.copy
import com.roopesh.togetherwhere.ui.of
import com.roopesh.togetherwhere.ui.spots
import java.time.Instant
import java.time.LocalDateTime

/** A made-up trip for checking the screens without a server. Debug builds only: start the app with the extra "demo". */
object Demo {
    const val USER = "u-you"
    private val all = listOf("you", "maya", "dev", "sofia", "mia")

    private fun member(id: String, name: String, order: Int, free: List<Int>) = Member(
        id, "u-$id", name, if (order == 1) "organizer" else "member", "$order",
        freeDays = free.map { FreeDay("2027-04-%02d".format(it)) },
    )

    private fun cost(id: String, what: String, cents: Long, by: String, split: List<String>) =
        Cost(id, what, cents, by, by, id, split.zip(evenShares(cents, split.size)) { who, share -> Share(who, share) })

    private fun place(id: String, name: String, by: String, votes: List<String>, region: String, lat: Double, lon: Double, cover: String) =
        Place(id, name, by, id, votes.map(::Vote), "$region, United States", lat, lon, cover)

    val trip = Trip(
        id = "demo", name = "Spring getaway", cover = "countryside", nights = 3, inviteCode = "SPRNG7",
        everyone = listOf(
            member("you", "Ana", 1, listOf(16, 17, 18)),
            member("maya", "Maya", 2, (8..12) + (15..20) + (22..26)).copy(face = Face("fox", "mint")),
            member("dev", "Dev", 3, (9..11) + (14..19) + (23..25)),
            member("sofia", "Sofia", 4, (1..4) + (15..18) + (22..30)),
            member("mia", "Mia", 5, (10..18) + listOf(24, 25)),
        ),
        places = listOf(
            place("1", "Acadia", "maya", listOf("maya", "sofia", "mia"), "Maine", 44.36, -68.24, "lake"),
            place("2", "Outer Banks", "dev", listOf("dev", "mia"), "North Carolina", 35.6, -75.47, "beach"),
            place("3", "Traverse City", "you", listOf("you"), "Michigan", 44.76, -85.62, "countryside"),
        ),
        costs = listOf(
            cost("1", "Van deposit", 25000, "maya", all),
            cost("2", "Planning dinner", 14000, "you", all),
            cost("3", "Park passes", 6000, "dev", all - "maya"),
        ),
        answers = listOf(MatchAnswer("maya", listOf("Hiking", "Good food")), MatchAnswer("dev", listOf("Beach", "Slow days")), MatchAnswer("sofia", listOf("Good food", "City"))),
        photos = listOf(
            PhotoLink("1", "maya", "Beach day", "https://photos.app.goo.gl/x", "1"),
            PhotoLink("2", "you", "Planning dinner", "https://share.icloud.com/photos/x", "2"),
            PhotoLink("3", "dev", "Wild horses", "https://www.dropbox.com/x", "3"),
        ),
        bookings = listOf(
            Booking("1", "maya", BookingKind.Stay, "Nags Head house", "2027-04-15", endDay = "2027-04-18", confirmation = "HMQ4TX", address = "S Virginia Dare Trail, Nags Head, NC", everyone = true),
            Booking("2", "dev", BookingKind.Car, "Van from Norfolk airport", "2027-04-15", "11:30:00", confirmation = "7730182", address = "Norfolk International Airport", everyone = true),
            Booking("3", "you", BookingKind.Flight, "Flight to Norfolk", "2027-04-15", "08:05:00", address = "Norfolk International Airport", everyone = false),
        ),
        packing = listOf("Cooler" to null, "Beach umbrella" to null, "Speaker" to null, "Coffee and filters" to "you", "Sunscreen" to "maya", "Board games" to "dev", "First aid kit" to "sofia")
            .mapIndexed { i, (name, who) -> PackingItem("$i", "maya", name, who, "$i") },
    )

    val sums = TripSums(
        balances = listOf("you" to 4700L, "maya" to 17200L, "dev" to -3300L, "sofia" to -9300L, "mia" to -9300L).map { (id, cents) -> Balance(id, id, cents) },
        settlements = listOf(
            Settlement("mia", "maya", 9300), Settlement("sofia", "maya", 7900),
            Settlement("dev", "you", 3300), Settlement("sofia", "you", 1400),
        ),
        bestDates = listOf(DateOption("2027-04-15", "2027-04-18", listOf("maya", "dev", "sofia", "mia"))),
    )

    /** A trip where everything is decided */
    val lake = Trip(
        id = "lake", name = "Lake weekend", cover = "camping", nights = 2, inviteCode = "LAKE24",
        startDate = "2027-06-11", placeId = "4", everyone = trip.everyone,
        places = listOf(place("4", "Lake Placid", "dev", listOf("you", "maya", "dev", "sofia"), "New York", 44.28, -73.98, "camping")),
        costs = listOf(cost("4", "Cabin", 50000, "you", all)),
        payments = (all - "you").map { Payment("p-$it", it, "you", 10000, it, "1", confirmedAt = "1") },
        answers = listOf(MatchAnswer("you", listOf("Nature", "Good food")), MatchAnswer("maya", listOf("Hiking")), MatchAnswer("dev", listOf("Slow days"))),
        activities = listOf(
            Activity(
                "a1", "4", name = "Walk around Mirror Lake", town = "Lake Placid", duration = "1 to 2 hours", price = "Free",
                why = "A flat path around the lake in the middle of the village, with places to stop for coffee.", onDates = "Open every day of your trip.",
                cover = "lake", fits = listOf("you", "dev"), createdAt = "1", votes = listOf("you", "dev", "sofia").map(::Vote),
            ),
            Activity(
                "a2", "4", name = "Hike a High Peak", town = "Keene", duration = "Most of a day", price = "Free",
                why = "Rocky trails with wide views from the top. Pick an easier one if it's your first.", onDates = "Trailhead parking fills early on weekends, so start before 7.",
                cover = "mountains", fits = listOf("you", "maya"), createdAt = "2", votes = listOf(Vote("maya")),
            ),
            Activity(
                "a4", "4", name = "Visit High Falls Gorge", town = "Wilmington", duration = "About an hour", price = "Check prices",
                why = "Bridges and walkways beside waterfalls on the Ausable River.", onDates = "Check the opening hours for June.",
                cover = "countryside", fits = listOf("you", "mia"), createdAt = "2", votes = listOf("you", "mia").map(::Vote),
            ),
            Activity("a3", "4", "mia", "Campfire and s'mores", createdAt = "3", votes = listOf(Vote("mia"))),
        ),
        bookings = listOf(Booking("4", "you", BookingKind.Stay, "Cabin", "2027-06-11", endDay = "2027-06-13", address = "Saranac Ave, Lake Placid, NY", everyone = true)),
    )

    val square = TripSums(balances = all.map { Balance(it, it, 0) })

    private val matches = listOf(
        PlaceIdea(
            "i1", "s", "Cape May", "New Jersey, United States", "beach", 41000, "The sea is still cold in April.",
            listOf(Reason("A long, walkable beach", listOf("dev")), Reason("Seafood by the harbor", listOf("you", "maya", "sofia")), Reason("Birdwatching at the point", listOf("you", "mia"))), 38.935, -74.906, 1,
        ),
        PlaceIdea(
            "i2", "s", "Hudson Valley", "New York, United States", "countryside", 43000, "Popular trails fill up on weekends.",
            listOf(Reason("Ridge trails above the river", listOf("maya")), Reason("Small towns and quiet inns", listOf("dev", "mia")), Reason("Farm restaurants", listOf("you", "maya", "sofia"))), 41.75, -73.95, 2,
        ),
        PlaceIdea(
            "i3", "s", "Portland", "Maine, United States", "city", 52000, "April nights are cold, so pack layers.",
            listOf(Reason("Oysters and bakeries", listOf("you", "maya", "sofia")), Reason("Lighthouses and island ferries", listOf("you", "mia")), Reason("Beaches a short drive away", listOf("dev"))), 43.657, -70.259, 3,
        ),
    )

    /** The day some screens are looked at: the morning the trip starts, and a few days before another one */
    fun nowFor(screen: String): LocalDateTime? = when {
        screen.startsWith("today") -> LocalDateTime.of(2027, 4, 15, 8, 40)
        screen == "trips" -> LocalDateTime.of(2027, 6, 6, 10, 0)
        else -> null
    }

    /** The sample trips, changed to suit the screen being looked at */
    fun tripsFor(screen: String): List<Trip> {
        var spring = trip
        if (screen in listOf("group", "searching", "matches", "vote", "paused")) spring = spring.copy(answers = spring.answers + MatchAnswer("you", listOf("Good food", "Nature")))
        if (screen in listOf("searching", "matches", "vote")) spring = spring.copy(
            answers = spring.answers + MatchAnswer("mia", listOf("Nature", "Slow days")),
            searches = listOf(MatchSearch("s", SearchKind.Places, null, if (screen == "searching") "running" else "done", Instant.now().toString())),
        )
        if (screen == "matches") spring = spring.copy(ideas = matches)
        if (screen == "vote") spring = spring.copy(
            ideas = matches.mapIndexed { i, idea -> idea.copy(placeId = "m$i") },
            places = spring.places + matches.zip(listOf(listOf("dev"), listOf("you", "maya", "sofia", "dev"), listOf("sofia"))).mapIndexed { i, (idea, votes) ->
                Place("m$i", idea.name, "you", "9", votes.map(::Vote), idea.region, idea.lat, idea.lon, idea.cover, idea.costCents, matched = true)
            },
        )
        // Only you so far, with two places tied
        if (screen == "new") spring = spring.copy(
            everyone = spring.everyone.take(1).map { it.copy(freeDays = emptyList()) },
            places = spring.places.drop(1).map { it.copy(votes = listOf(Vote("you"))) }, costs = emptyList(), answers = emptyList(), packing = emptyList(),
        )
        if (screen == "nophotos") spring = spring.copy(photos = emptyList())
        if (screen == "remind") spring = spring.copy(everyone = spring.everyone.map { if (it.id in listOf("sofia", "mia")) it.copy(freeDays = emptyList()) else it })
        if (screen == "rupees") spring = spring.copy(currency = "INR")
        // Payments that wait for an answer: Dev's to you, yours to Maya, and one Maya didn't get
        if (screen == "payask") spring = spring.copy(payments = listOf(Payment("p1", "dev", "you", 3300, "dev", "1"), Payment("p2", "maya", "you", 1200, "maya", "1", confirmedAt = "1", cash = true)))
        if (screen == "paywait") spring = spring.copy(payments = listOf(Payment("p1", "you", "maya", 1800, "you", "1")))
        if (screen == "paydeclined") spring = spring.copy(payments = listOf(Payment("p1", "you", "maya", 1800, "you", "1", declinedAt = "1")))
        if (screen.startsWith("today")) spring = spring.copy(startDate = "2027-04-15", placeId = "2")
        // One a few days away with a friend who still owes, one without dates, one far off
        if (screen == "trips") return listOf(
            spring, lake.copy(payments = lake.payments.filter { it.from != "sofia" }),
            Trip(id = "lights", name = "Holiday lights", cover = "city", nights = 2, inviteCode = "LIGHT8", startDate = "2027-12-10", everyone = trip.everyone),
        )
        return listOf(spring, if (screen == "picked") lake.copy(activities = emptyList()) else lake)
    }

    private fun owing(scale: Long) = listOf(Settlement("you", "maya", 1800 * scale), Settlement("dev", "you", 950 * scale), Settlement("mia", "sofia", 420 * scale))

    fun sumsFor(screen: String): TripSums = when (screen) {
        "new" -> TripSums()
        "remind" -> sums.copy(bestDates = listOf(DateOption("2027-04-15", "2027-04-18", listOf("maya", "dev"))))
        "pay" -> sums.copy(settlements = owing(1))
        "rupees" -> sums.copy(settlements = owing(100))
        "payask" -> sums.copy(settlements = listOf(Settlement("sofia", "you", 1400), Settlement("mia", "sofia", 420)))
        "paywait" -> sums.copy(settlements = listOf(Settlement("mia", "sofia", 420)))
        "paydeclined" -> sums.copy(settlements = listOf(Settlement("you", "maya", 1800), Settlement("mia", "sofia", 420)))
        else -> sums
    }.copy(match = MatchStatus(paused = screen == "paused", placesLeft = if (screen in listOf("searching", "matches", "vote")) 2 else 3))

    val spots = listOf(
        Spot(1, "Cape May", "New Jersey, United States", 38.935, -74.906, "beach"),
        Spot(2, "Cape Mendocino", "California, United States", 40.44, -124.41, "beach"),
        Spot(3, "Cape Meares", "Oregon, United States", 45.49, -123.96, "beach"),
    )
}
