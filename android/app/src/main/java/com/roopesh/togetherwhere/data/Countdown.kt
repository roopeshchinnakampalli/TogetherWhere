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

/**
 * What's left to do first, in the order of the trip's stops: "vote for a place". Null when everything is done.
 * It uses only what comes with the list of trips, so it's right for trips that weren't opened yet. [short] gives a friend's name.
 */
fun Trip.nextThing(me: Member, places: List<Place>, today: LocalDate, short: (String) -> String): String? {
    // Once it's over only the money matters
    if (time(today) == TripTime.Past) return if (costsShared && !costsSet) moneyLeft(me, short) else null
    if (!peopleSet) return "invite your friends"
    if (!datesSet) {
        if (me.freeDays.isEmpty()) return "mark your days"
        val waiting = waitingFor(me)
        return if (waiting.isEmpty()) "pick dates" else "${if (waiting.size == 1) short(waiting[0].id) else "${waiting.size} friends"} to mark their days"
    }
    if (!placeSet) return if (places.isEmpty()) "find a place" else if (places.any { place -> place.votes.any { it.memberId == me.id } }) "pick a place" else "vote for a place"
    if (!todoSet) return if (thingsToDo.isEmpty()) "find things to do" else "vote on things to do"
    if (costs.isEmpty()) return "add costs"
    if (!costsShared) return "split the costs"
    return if (costsSet) null else moneyLeft(me, short)
}

private fun Trip.moneyLeft(me: Member, short: (String) -> String): String {
    val waiting = payments.filter { it.state == PaymentState.Waiting }
    if (waiting.any { mayConfirm(me, it.to) }) return "confirm a payment"
    // Payments on their way don't need to be made again
    val left = net.toMutableMap()
    waiting.forEach {
        left[it.from] = (left[it.from] ?: 0) + it.amountCents
        left[it.to] = (left[it.to] ?: 0) - it.amountCents
    }
    val mine = left[me.id] ?: 0
    val owing = left.filterValues { it < 0 }.entries
    return when {
        mine < 0 -> "you owe ${money(-mine, currency)}"
        mine > 0 -> owing.singleOrNull()?.takeIf { -it.value == mine }?.let { "${short(it.key)} owes ${money(mine, currency)}" } ?: "you're owed ${money(mine, currency)}"
        owing.isEmpty() -> "a payment to be confirmed"
        else -> "friends to settle up"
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
