package com.roopesh.togetherwhere.data

import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.items
import androidx.compose.runtime.key
import com.roopesh.togetherwhere.ui.friends
import com.roopesh.togetherwhere.ui.of
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.LocalTime
import java.time.temporal.ChronoUnit

// How long until a trip, the one thing to do next, and what's booked today

/** Where today is compared with a trip's dates */
sealed interface TripTime {
    data object Undated : TripTime
    data class Before(val days: Int) : TripTime
    data class During(val day: Int) : TripTime
    data object Past : TripTime
}

fun Trip.time(today: LocalDate): TripTime {
    val days = ChronoUnit.DAYS.between(today, start ?: return TripTime.Undated).toInt()
    return if (days > 0) TripTime.Before(days) else if (-days <= nights) TripTime.During(1 - days) else TripTime.Past
}

/** The one thing to do next on a trip */
sealed interface NextStep {
    data object Invite : NextStep
    data object MarkDays : NextStep
    data class WaitForDays(val who: String) : NextStep
    data object PickDates : NextStep
    data object FindPlace : NextStep
    data object PickPlace : NextStep
    data object VotePlace : NextStep
    data object FindThings : NextStep
    data object VoteThings : NextStep
    data object AddCosts : NextStep
    data object SplitCosts : NextStep
    data object ConfirmPayment : NextStep
    /** [who] is null when it's more than one person */
    data class Owe(val cents: Long, val who: String?) : NextStep
    data class Owed(val cents: Long, val who: String?) : NextStep
    data object WaitForConfirming : NextStep
    data object WaitForFriends : NextStep

    /** As it reads after "Next:" */
    fun words(currency: String): String = when (this) {
        Invite -> "invite your friends"
        MarkDays -> "mark your days"
        is WaitForDays -> "$who to mark their days"
        PickDates -> "pick dates"
        FindPlace -> "find a place"
        PickPlace -> "pick a place"
        VotePlace -> "vote for a place"
        FindThings -> "find things to do"
        VoteThings -> "vote on things to do"
        AddCosts -> "add costs"
        SplitCosts -> "split the costs"
        ConfirmPayment -> "confirm a payment"
        is Owe -> "you owe ${money(cents, currency)}"
        is Owed -> if (who == null) "you're owed ${money(cents, currency)}" else "$who owes ${money(cents, currency)}"
        WaitForConfirming -> "a payment to be confirmed"
        WaitForFriends -> "friends to settle up"
    }
}

/** What's next in words: "vote for a place" */
fun Trip.nextThing(me: Member, places: List<Place>, today: LocalDate, short: (String) -> String): String? = nextStep(me, places, today, short)?.words(currency)

/**
 * What's left to do first, in the order of the trip's stops. Null when everything is done.
 * It uses only what comes with the list of trips, so it's right for trips that weren't opened yet. [short] gives a friend's name.
 */
fun Trip.nextStep(me: Member, places: List<Place>, today: LocalDate, short: (String) -> String): NextStep? {
    // Once it's over only the money matters
    if (time(today) == TripTime.Past) return if (costsShared && !costsSet) moneyLeft(me, short) else null
    if (!peopleSet) return NextStep.Invite
    if (!datesSet) {
        if (me.freeDays.isEmpty()) return NextStep.MarkDays
        val waiting = waitingFor(me)
        return if (waiting.isEmpty()) NextStep.PickDates else NextStep.WaitForDays(if (waiting.size == 1) short(waiting[0].id) else "${waiting.size} friends")
    }
    if (!placeSet) return if (places.isEmpty()) NextStep.FindPlace else if (places.any { place -> place.votes.any { it.memberId == me.id } }) NextStep.PickPlace else NextStep.VotePlace
    if (!todoSet) return if (thingsToDo.isEmpty()) NextStep.FindThings else NextStep.VoteThings
    if (costs.isEmpty()) return NextStep.AddCosts
    if (!costsShared) return NextStep.SplitCosts
    return if (costsSet) null else moneyLeft(me, short)
}

private fun Trip.moneyLeft(me: Member, short: (String) -> String): NextStep {
    val waiting = payments.filter { it.state == PaymentState.Waiting }
    if (waiting.any { mayConfirm(me, it.to) }) return NextStep.ConfirmPayment
    // Payments on their way don't need to be made again
    val left = net.toMutableMap()
    waiting.forEach {
        left[it.from] = (left[it.from] ?: 0) + it.amountCents
        left[it.to] = (left[it.to] ?: 0) - it.amountCents
    }
    val mine = left[me.id] ?: 0
    val owing = left.filterValues { it < 0 }.entries
    return when {
        mine < 0 -> NextStep.Owe(-mine, left.filterValues { it > 0 }.keys.singleOrNull()?.let(short))
        mine > 0 -> NextStep.Owed(mine, owing.singleOrNull()?.takeIf { -it.value == mine }?.let { short(it.key) })
        owing.isEmpty() -> NextStep.WaitForConfirming
        else -> NextStep.WaitForFriends
    }
}

/** The soonest trip first, then the ones without dates, then the ones that are over */
fun List<Trip>.soonestFirst(today: LocalDate): List<Trip> {
    val groups = groupBy { when (it.time(today)) { is TripTime.Before, is TripTime.During -> 0; TripTime.Undated -> 1; TripTime.Past -> 2 } }
    return groups[0].orEmpty().sortedBy { it.startDate } + groups[1].orEmpty() + groups[2].orEmpty().sortedByDescending { it.startDate }
}

/** What's booked on one day, in order. [next] is the first one still ahead that has a time. */
data class DayPlan(val items: List<Item>, val next: Item?) {
    data class Item(
        val booking: Booking,
        val checksOut: Boolean,
        /** Null when the booking has no time, as with a stay */
        val time: LocalDateTime?,
        val done: Boolean,
    ) {
        val id: String get() = booking.id + if (checksOut) "-out" else ""
        val title: String get() = if (booking.kind != BookingKind.Stay) booking.name else if (checksOut) "Check out of ${booking.name}" else "Check in to ${booking.name}"
    }

    companion object {
        /** Null when nothing is booked on that day */
        fun of(bookings: List<Booking>, now: LocalDateTime): DayPlan? {
            val today = "${now.toLocalDate()}"
            val found = bookings.flatMap { booking ->
                val time = booking.startTime?.let { now.toLocalDate().atTime(LocalTime.parse(it)) }
                listOfNotNull(
                    if (booking.startDay == today) Item(booking, false, time, time != null && time <= now) else null,
                    if (booking.kind == BookingKind.Stay && booking.endDay == today && booking.startDay != today) Item(booking, true, null, false) else null,
                )
            }
            if (found.isEmpty()) return null
            // You leave a stay in the morning, and reach the next one at the end of the day
            val items = found.sortedWith(compareBy({ it.time ?: if (it.checksOut) LocalDateTime.MIN else LocalDateTime.MAX }, { it.id }))
            return DayPlan(items, items.firstOrNull { it.time != null && !it.done })
        }

        /** Whole minutes until a time, so that it says 1 until the minute it starts */
        fun minutes(to: LocalDateTime, from: LocalDateTime): Int = ((ChronoUnit.SECONDS.between(from, to) + 59) / 60).toInt().coerceAtLeast(0)

        /** "2 h 50 min" */
        fun countdown(minutes: Int): String {
            val (hours, rest) = minutes / 60 to minutes % 60
            return if (hours == 0) "$rest min" else if (rest == 0) "$hours h" else "$hours h $rest min"
        }

        /** The same in full, for TalkBack */
        fun spoken(minutes: Int): String {
            val (hours, rest) = minutes / 60 to minutes % 60
            return listOfNotNull(if (hours > 0) plural(hours, "hour") else null, if (rest > 0 || hours == 0) plural(rest, "minute") else null).joinToString(" ")
        }
    }
}
