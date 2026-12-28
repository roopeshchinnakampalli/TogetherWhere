package com.roopesh.bunchaway.data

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
            member("maya", "Maya", 2, (8..12) + (15..20) + (22..26)),
            member("dev", "Dev", 3, (9..11) + (14..19) + (23..25)),
            member("sofia", "Sofia", 4, (1..4) + (15..18) + (22..30)),
            member("mia", "Mia", 5, (10..18) + listOf(24, 25)),
        ),
        places = listOf(
            place("1", "Acadia", "maya", listOf("maya", "sofia", "mia"), "Maine", 44.36, -68.24, "lake"),
            place("2", "Outer Banks", "dev", listOf("dev", "mia"), "North Carolina", 35.6, -75.47, "beach"),
            place("3", "Shenandoah", "you", listOf("you"), "Virginia", 38.5, -78.52, "mountains"),
        ),
        costs = listOf(
            cost("1", "Van deposit", 25000, "maya", all),
            cost("2", "Planning dinner", 14000, "you", all),
            cost("3", "Park passes", 6000, "dev", all - "maya"),
        ),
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
        payments = (all - "you").map { Payment("p-$it", it, "you", 10000, it, "1") },
    )

    val square = TripSums(balances = all.map { Balance(it, it, 0) })

    val spots = listOf(
        Spot(1, "Cape May", "New Jersey, United States", 38.935, -74.906, "beach"),
        Spot(2, "Cape Mendocino", "California, United States", 40.44, -124.41, "beach"),
        Spot(3, "Cape Meares", "Oregon, United States", 45.49, -123.96, "beach"),
    )
}
