package com.roopesh.togetherwhere.data

import android.content.Context
import android.util.Log
import com.roopesh.togetherwhere.ui.friends
import com.roopesh.togetherwhere.ui.shortName
import com.roopesh.togetherwhere.widget.TripWidget
import java.io.File
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.LocalTime
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit
import java.util.UUID
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.serialization.Serializable

/** The pictures the widget uses */
enum class StepIcon { Days, Place, Things, Money, Packing, People, Done, Photos, Flight, Car, Stay, Trip }

/**
 * One trip as the widget shows it. The app works these out and keeps them, so the widget needs no network.
 * Amounts and confirmation codes are left out, because other people can see a phone's screen.
 */
@Serializable
data class TripCard(
    val id: String,
    val name: String,
    val cover: String,
    val place: String? = null,
    val startDay: String? = null,
    val nights: Int,
    val people: Int,
    /** What to do before the trip, during it and once it's over. The first is the one thing to do next. */
    val before: List<Step> = emptyList(),
    val during: List<Step> = emptyList(),
    val after: List<Step> = emptyList(),
    val stops: List<Stop> = emptyList(),
) {
    /** Something to do, and the page of the trip it's on */
    @Serializable
    data class Step(val title: String, val note: String, val icon: StepIcon, val page: String)

    /** Something that's booked on one day */
    @Serializable
    data class Stop(
        val id: String,
        val title: String,
        val icon: StepIcon,
        val day: String,
        /** "08:05:00", as printed on the booking. A stay has none. */
        val time: String? = null,
        /** Checking out, which comes first that day */
        val leaves: Boolean = false,
    ) {
        val start: LocalDateTime? get() = time?.let { LocalDate.parse(day).atTime(LocalTime.parse(it)) }
        val clock: String? get() = time?.let { clock(LocalTime.parse(it)) }
        internal val order: LocalDateTime get() = start ?: LocalDate.parse(day).let { if (leaves) it.atStartOfDay() else it.plusDays(1).atStartOfDay() }
    }

    val start: LocalDate? get() = startDay?.let(LocalDate::parse)
    val last: LocalDate? get() = start?.plusDays(nights.toLong())

    companion object {
        fun of(trip: Trip, userId: String?, places: List<Place>, things: List<Activity>, bookings: List<Booking>, packing: List<PackingItem>): TripCard? {
            val me = trip.me(userId) ?: return null
            val friends = trip.friends(userId)
            /** As it is on a day before the trip, or after it */
            fun next(on: LocalDate) = trip.nextStep(me, places, on, friends::shortName)?.let { step(it, places.size, things.size) }

            val needed = packing.count { it.broughtBy == null }
            val toDo = if (things.isEmpty()) Step("Find things to do", "For your dates", StepIcon.Things, "things") else Step("See things to do", "${plural(things.size, "idea")} so far", StepIcon.Things, "things")
            val photos = Step("Photos", "Share an album with everyone", StepIcon.Photos, "photos")
            val first = next(trip.start?.minusDays(1) ?: LocalDate.MIN)
            return TripCard(
                trip.id, trip.name, trip.cover, trip.place?.name, trip.startDate, trip.nights, trip.people.size,
                before = listOfNotNull(
                    first ?: Step("Ready to go", "Everything is planned", StepIcon.Done, TripLink.TRIP),
                    Step("Packing", "${plural(needed, "thing")} nobody is bringing yet", StepIcon.Packing, "packing").takeIf { needed > 0 },
                    toDo.takeIf { trip.placeSet && first?.page != "things" },
                    Step("${trip.people.size} people in", "See who's coming", StepIcon.People, "people").takeIf { trip.peopleSet },
                ),
                during = listOfNotNull(toDo.takeIf { trip.placeSet }, Step("Add a cost", "Split what you paid", StepIcon.Money, "costs"), photos),
                after = trip.start?.let { next(it.plusDays(trip.nights + 1L)) }?.let { listOf(it, photos) }.orEmpty(),
                stops = bookings.flatMap { booking ->
                    val stay = booking.kind == BookingKind.Stay
                    val icon = when (booking.kind) {
                        BookingKind.Stay -> StepIcon.Stay
                        BookingKind.Flight -> StepIcon.Flight
                        BookingKind.Car -> StepIcon.Car
                        BookingKind.Other -> StepIcon.Things
                    }
                    listOfNotNull(
                        Stop(booking.id, if (stay) "Check in to ${booking.name}" else booking.name, icon, booking.startDay, booking.startTime),
                        booking.endDay?.takeIf { stay && it != booking.startDay }?.let { Stop("${booking.id}-out", "Check out of ${booking.name}", icon, it, leaves = true) },
                    )
                },
            )
        }

        /** The same next thing as on the Trips page, without the amount */
        private fun step(next: NextStep, places: Int, things: Int): Step = when (next) {
            NextStep.Invite -> Step("Invite your friends", "It's just you so far", StepIcon.People, "people")
            NextStep.MarkDays -> Step("Mark your days", "So friends see what works for you", StepIcon.Days, "dates")
            is NextStep.WaitForDays -> Step("Waiting for ${next.who}", "To mark their days", StepIcon.Days, "dates")
            NextStep.PickDates -> Step("Pick dates", "Everyone marked their days", StepIcon.Days, "dates")
            NextStep.FindPlace -> Step("Find a place", "Suggest the first one", StepIcon.Place, "place")
            NextStep.PickPlace -> Step("Pick a place", "${plural(places, "place")} in the running", StepIcon.Place, "place")
            NextStep.VotePlace -> Step("Vote for a place", "${plural(places, "place")} in the running", StepIcon.Place, "place")
            NextStep.FindThings -> Step("Find things to do", "For your dates", StepIcon.Things, "things")
            NextStep.VoteThings -> Step("Vote on things to do", "${plural(things, "idea")} so far", StepIcon.Things, "things")
            NextStep.AddCosts -> Step("Add costs", "Nothing to split yet", StepIcon.Money, "costs")
            NextStep.SplitCosts -> Step("Split the costs", "Not split with anyone yet", StepIcon.Money, "costs")
            NextStep.ConfirmPayment -> Step("Confirm a payment", "A friend says they paid you", StepIcon.Money, "settle")
            is NextStep.Owe -> Step(if (next.who == null) "Settle up" else "Settle up with ${next.who}", "See what you owe", StepIcon.Money, "settle")
            is NextStep.Owed -> Step(if (next.who == null) "Friends owe you" else "${next.who} owes you", "See what's left", StepIcon.Money, "settle")
            NextStep.WaitForConfirming -> Step("Payment on its way", "Waiting to be confirmed", StepIcon.Money, "settle")
            NextStep.WaitForFriends -> Step("Friends are settling up", "You're all square", StepIcon.Money, "settle")
        }
    }
}

/** Keeps the cards in a folder that the phone doesn't back up, and draws the widget again when something on it changed */
object TripCards {
    private val line = Mutex()

    private fun file(context: Context) = File(context.noBackupFilesDir, "widget.json")

    /** Null when nobody is signed in, or the app wasn't opened yet */
    suspend fun read(context: Context): List<TripCard>? = withContext(Dispatchers.IO) { line.withLock { quietly { readNow(context) } } }

    private fun readNow(context: Context): List<TripCard>? = file(context).takeIf { it.exists() }?.let { Backend.json.decodeFromString(it.readText()) }

    suspend fun keep(context: Context, cards: List<TripCard>) {
        val changed = withContext(Dispatchers.IO) {
            line.withLock {
                if (quietly { readNow(context) } == cards) return@withLock false
                quietly {
                    val next = File(file(context).path + ".new")
                    next.writeText(Backend.json.encodeToString(cards))
                    next.renameTo(file(context))
                } == true
            }
        }
        if (changed) TripWidget.draw(context)
    }

    suspend fun forget(context: Context) {
        if (withContext(Dispatchers.IO) { line.withLock { file(context).delete() } }) TripWidget.draw(context)
    }

    private fun <T> quietly(work: () -> T): T? = try {
        work()
    } catch (e: CancellationException) {
        throw e
    } catch (e: Exception) {
        Log.w("Togetherwhere", "The widget's trips", e)
        null
    }
}

/** What a tap on the widget opens: togetherwhere://trip/ID/PAGE, or togetherwhere://new to start a trip */
data class TripLink(val trip: String?, val page: String = TRIP) {
    val url: String get() = if (trip == null) "togetherwhere://new" else "togetherwhere://trip/$trip/$page"

    companion object {
        const val TRIP = "trip"
        private val pages = setOf(TRIP, "people", "dates", "place", "things", "costs", "settle", "bookings", "packing", "photos")

        fun read(url: String): TripLink? {
            if (url == TripLink(null).url) return TripLink(null)
            val (id, page) = Regex("togetherwhere://trip/([0-9a-fA-F-]{36})/([a-z]+)").matchEntire(url)?.destructured ?: return null
            return runCatching { TripLink("${UUID.fromString(id)}", if (page in pages) page else TRIP) }.getOrNull()
        }
    }
}

/** What the widget says at one moment */
class TripGlance(cards: List<TripCard>?, chosen: String? = null, now: LocalDateTime) {
    sealed interface Moment {
        /** Nothing to read: signed out, or the app wasn't opened yet */
        data object Closed : Moment
        data object NoTrip : Moment
        data object Planning : Moment
        data class Before(val days: Int) : Moment
        data class During(val day: Int) : Moment
        data object Over : Moment
        /** The next thing today that has a time, whether or not the trip itself has started */
        data class Next(val stop: TripCard.Stop) : Moment
    }

    private val day = now.toLocalDate()
    val card: TripCard? = cards?.let { all -> all.firstOrNull { it.id == chosen } ?: pick(all, day) }
    private val stops = card?.stops.orEmpty().sortedWith(compareBy({ it.order }, { it.id }))

    /** What's booked today, in order, and what isn't over yet */
    val today: List<TripCard.Stop> = stops.filter { stop -> stop.day == "$day" && stop.start.let { it == null || it > now } }

    val moment: Moment = run {
        val start = card?.start
        val next = today.firstOrNull { it.time != null }
        if (cards == null) Moment.Closed
        else if (card == null) Moment.NoTrip
        else if (next != null) Moment.Next(next)
        else if (start == null) Moment.Planning
        else {
            val days = ChronoUnit.DAYS.between(day, start).toInt()
            if (days > 0) Moment.Before(days) else if (-days <= card.nights) Moment.During(1 - days) else Moment.Over
        }
    }

    private val steps: List<TripCard.Step> = when (moment) {
        Moment.Over -> card?.after
        is Moment.During -> card?.during
        is Moment.Next -> if (card?.start?.let { it <= day } == true) card.during else card?.before
        else -> card?.before
    }.orEmpty()

    /** The one thing to do next */
    val step: TripCard.Step? get() = steps.firstOrNull()

    /** The large widget's list */
    fun rows(most: Int = 3): List<TripCard.Step> {
        fun step(stop: TripCard.Stop, note: String) = TripCard.Step(stop.title, note, stop.icon, "bookings")
        return when (moment) {
            is Moment.During, is Moment.Next -> today.map { step(it, it.clock ?: "Today") } + steps
            Moment.Over -> steps
            else -> {
                // The next booking goes second, or last when there's packing to do
                val next = stops.firstOrNull { it.day > "$day" } ?: return steps.take(most)
                val date = LocalDate.parse(next.day).format(DateTimeFormatter.ofPattern("EEEE, MMM d"))
                val at = minOf(steps.size, if (steps.getOrNull(1)?.page == "packing") 2 else 1)
                steps.take(at) + step(next, listOfNotNull(date, next.clock).joinToString(", ")) + steps.drop(at)
            }
        }.take(most)
    }

    companion object {
        /** The trip you're on or about to leave for, then money from one that just ended, then the soonest, then one still being planned */
        private fun pick(cards: List<TripCard>, day: LocalDate): TripCard? {
            fun rank(card: TripCard): Int? {
                val start = card.start ?: return 3
                val last = card.last ?: return 3
                if (last < day) return if (card.after.isEmpty()) null else if (ChronoUnit.DAYS.between(last, day) <= 14) 1 else 4
                return if (ChronoUnit.DAYS.between(day, start) <= 7) 0 else 2
            }
            return cards.filter { rank(it) != null }.minWithOrNull(compareBy({ rank(it) }, { it.startDay.orEmpty() }))
        }

        /** When it says something else: the next midnight, or a booking before that */
        fun nextChange(cards: List<TripCard>?, now: LocalDateTime): LocalDateTime? {
            if (cards.isNullOrEmpty()) return null
            val midnight = now.toLocalDate().plusDays(1).atStartOfDay()
            return cards.flatMap { it.stops }.mapNotNull { it.start }.filter { it > now && it < midnight }.minOrNull() ?: midnight
        }
    }
}
