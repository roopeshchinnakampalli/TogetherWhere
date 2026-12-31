package com.roopesh.togetherwhere.data

import androidx.compose.foundation.layout.size
import com.roopesh.togetherwhere.ui.copy
import com.roopesh.togetherwhere.ui.of
import java.math.BigDecimal
import java.math.RoundingMode
import java.text.NumberFormat
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Currency
import java.util.Locale
import kotlin.math.abs
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.add

@Serializable
data class Trip(
    val id: String,
    val name: String,
    val cover: String,
    val nights: Int,
    val currency: String = "USD",
    @SerialName("invite_code") val inviteCode: String,
    @SerialName("start_date") val startDate: String? = null,
    @SerialName("place_id") val placeId: String? = null,
    @SerialName("members") val everyone: List<Member> = emptyList(),
    val places: List<Place> = emptyList(),
    val costs: List<Cost> = emptyList(),
    val payments: List<Payment> = emptyList(),
    val answers: List<MatchAnswer> = emptyList(),
    val searches: List<MatchSearch> = emptyList(),
    val ideas: List<PlaceIdea> = emptyList(),
    val activities: List<Activity> = emptyList(),
    /** Where the group chats, once someone has added it */
    @SerialName("chat_url") val chatUrl: String? = null,
    val photos: List<PhotoLink> = emptyList(),
    val bookings: List<Booking> = emptyList(),
    val packing: List<PackingItem> = emptyList(),
) {
    /** The people on the trip now, longest-standing first. [everyone] also has those who left. */
    val people: List<Member> get() = everyone.filter { it.leftAt == null }.sortedWith(compareBy({ it.joinedAt }, { it.id }))
    val organizer: Member? get() = people.firstOrNull { it.role == "organizer" }
    val start: LocalDate? get() = startDate?.let(LocalDate::parse)
    val place: Place? get() = places.firstOrNull { it.id == placeId }

    // What's decided: who's coming, the dates, the place, what to do there and the costs
    val peopleSet: Boolean get() = people.size > 1
    val datesSet: Boolean get() = startDate != null
    val placeSet: Boolean get() = place != null

    /** Someone is in for at least one thing */
    val todoSet: Boolean get() = placeSet && thingsToDo.any { it.votes.isNotEmpty() }

    /** More than one person paid or shares a cost. A cost that's all yours has nothing to settle. */
    val costsShared: Boolean get() = costs.flatMap { cost -> cost.shares.map { it.memberId } + cost.paidBy }.distinct().size > 1
    /** People split costs, and nobody owes anybody */
    val costsSet: Boolean get() = costsShared && net.values.all { it == 0L }

    /** What each person is owed, or owes when it's below zero. Only confirmed payments count. */
    val net: Map<String, Long> get() {
        val net = mutableMapOf<String, Long>()
        fun add(who: String, cents: Long) { net[who] = (net[who] ?: 0) + cents }
        costs.forEach { cost ->
            add(cost.paidBy, cost.amountCents)
            cost.shares.forEach { add(it.memberId, -it.cents) }
        }
        payments.filter { it.state == PaymentState.Confirmed }.forEach { add(it.from, it.amountCents); add(it.to, -it.amountCents) }
        return net
    }
    val setCount: Int get() = listOf(peopleSet, datesSet, placeSet, todoSet, costsSet).count { it }

    /** "3 nights", or "Day trip" when nobody stays over */
    val length: String get() = if (nights == 0) "Day trip" else plural(nights, "night")

    /** Picking a place gives the trip that place's picture, so a beach trip shows a beach. The cover can still be changed afterwards. */
    fun picking(place: Place?): Trip = copy(placeId = place?.id, cover = place?.cover ?: cover)

    /** Who can say that a payment arrived: the person it's for, or the organizer once that person has left */
    fun mayConfirm(me: Member, to: String): Boolean = me.id == to || me.role == "organizer" && member(to)?.leftAt != null

    fun me(userId: String?): Member? = people.firstOrNull { it.userId == userId }
    fun member(id: String): Member? = everyone.firstOrNull { it.id == id }

    companion object { const val STOPS = 5 }
}

@Serializable
data class Member(
    val id: String,
    @SerialName("user_id") val userId: String? = null,
    val name: String,
    val role: String = "member",
    @SerialName("joined_at") val joinedAt: String = "",
    @SerialName("left_at") val leftAt: String? = null,
    @SerialName("free_days") val freeDays: List<FreeDay> = emptyList(),
    /** Empty for deleted accounts, and until someone picks one */
    val face: Face? = null,
) {
    fun isFree(day: LocalDate): Boolean = freeDays.any { it.day == day.toString() }
}

@Serializable
data class FreeDay(val day: String)

@Serializable
data class Place(
    val id: String,
    val name: String,
    @SerialName("suggested_by") val suggestedBy: String,
    @SerialName("created_at") val createdAt: String = "",
    val votes: List<Vote> = emptyList(),
    // Only places picked from the search have these
    val region: String? = null,
    val lat: Double? = null,
    val lon: Double? = null,
    val cover: String? = null,
    // From the matchmaker, with a rough price for each person
    @SerialName("cost_cents") val costCents: Long? = null,
    val matched: Boolean = false,
)

/** A place from the search */
@Serializable
data class Spot(val id: Long, val name: String, val region: String, val lat: Double, val lon: Double, val cover: String)

@Serializable
data class Vote(@SerialName("member_id") val memberId: String)

@Serializable
data class Cost(
    val id: String,
    val what: String,
    @SerialName("amount_cents") val amountCents: Long,
    @SerialName("paid_by") val paidBy: String,
    @SerialName("added_by") val addedBy: String,
    @SerialName("created_at") val createdAt: String = "",
    val shares: List<Share> = emptyList(),
)

@Serializable
data class Share(@SerialName("member_id") val memberId: String, @SerialName("share_cents") val cents: Long)

@Serializable
data class Payment(
    val id: String,
    @SerialName("from_member") val from: String,
    @SerialName("to_member") val to: String,
    @SerialName("amount_cents") val amountCents: Long,
    @SerialName("recorded_by") val recordedBy: String,
    @SerialName("created_at") val createdAt: String = "",
    @SerialName("confirmed_at") val confirmedAt: String? = null,
    @SerialName("declined_at") val declinedAt: String? = null,
    /** Handed over in person */
    val cash: Boolean = false,
) {
    /** Only a confirmed payment changes what people owe. The person who was owed confirms it. */
    val state: PaymentState get() = if (confirmedAt != null) PaymentState.Confirmed else if (declinedAt != null) PaymentState.Declined else PaymentState.Waiting
}

enum class PaymentState { Waiting, Confirmed, Declined }

@Serializable
data class Balance(@SerialName("member_id") val memberId: String, val name: String, @SerialName("net_cents") val cents: Long)

@Serializable
data class Settlement(
    @SerialName("from_member") val from: String,
    @SerialName("to_member") val to: String,
    @SerialName("amount_cents") val amountCents: Long,
)

@Serializable
data class DateOption(
    @SerialName("start_date") val startDate: String,
    @SerialName("end_date") val endDate: String,
    @SerialName("free_members") val freeMembers: List<String>,
) {
    val start: LocalDate get() = LocalDate.parse(startDate)
}

@Serializable
data class TripPreview(
    val name: String,
    val cover: String,
    val nights: Int,
    @SerialName("member_names") val memberNames: List<String> = emptyList(),
)

@Serializable
data class Profile(
    val id: String,
    @SerialName("display_name") val displayName: String,
    val avatar: String? = null,
    @SerialName("avatar_color") val avatarColor: String? = null,
) {
    val face: Face get() = Face(avatar, avatarColor)
}

@Serializable
data class Block(@SerialName("blocked_id") val blockedId: String)

/** Where someone lives, which decides how old they need to be */
enum class Home(val code: String, val label: String, val ageLimit: Int) {
    US("US", "United States", 13), India("IN", "India", 18), Other("other", "Somewhere else", 13);

    /** The age limit that a range from the phone falls under, or null if it doesn't rule them out */
    fun tooYoung(from: Int?, to: Int?): Int? = when {
        from != null && from >= ageLimit -> null
        // For someone under 13, Apple's range ends at 13 and Google's at 12
        to != null && to <= ageLimit -> ageLimit
        else -> null
    }
}

/** What the database works out for one trip. */
data class TripSums(
    val balances: List<Balance> = emptyList(),
    val settlements: List<Settlement> = emptyList(),
    val bestDates: List<DateOption> = emptyList(),
    val match: MatchStatus = MatchStatus(),
)

// Wording and sums shared by the screens

fun plural(count: Int, word: String, many: String = word + "s"): String = "$count " + if (count == 1) word else many

fun money(cents: Long, currency: String): String =
    NumberFormat.getCurrencyInstance().apply {
        this.currency = Currency.getInstance(currency)
        minimumFractionDigits = 2
        maximumFractionDigits = 2
    }.format(BigDecimal.valueOf(cents, 2))

/** "12.5" or "12,50" in cents, or null when it isn't an amount between one cent and 999,999.99. */
fun parseCents(text: String): Long? {
    val clean = text.trim().replace(',', '.')
    if (!Regex("""\d{0,6}(\.\d{0,2})?""").matches(clean)) return null
    val amount = clean.toBigDecimalOrNull() ?: return null
    return amount.setScale(2, RoundingMode.UNNECESSARY).unscaledValue().toLong().takeIf { it > 0 }
}

/** An even split. Leftover cents go to the first people, one each, exactly as the database does it. */
fun evenShares(cents: Long, count: Int): List<Long> =
    List(count) { cents / count + if (it < cents % count) 1 else 0 }

fun dateRange(start: LocalDate, nights: Int, locale: Locale = Locale.getDefault()): String {
    val end = start.plusDays(nights.toLong())
    val day = DateTimeFormatter.ofPattern("MMM d", locale)
    // A day trip is one day
    return if (nights <= 0) start.format(day) else if (start.month == end.month) "${start.format(day)} to ${end.dayOfMonth}" else "${start.format(day)} to ${end.format(day)}"
}

/**
 * Just enough letters of each name to tell people apart: Maya and Mia are "Ma" and "Mi", not both "M".
 * Stops at three letters, which is what fits in a circle.
 */
fun initials(names: List<String>): List<String> = names.mapIndexed { i, name ->
    val others = names.filterIndexed { j, _ -> j != i }
    val length = (1..3).firstOrNull { n -> others.none { it.take(n).equals(name.take(n), ignoreCase = true) } } ?: 3
    name.take(length).trim().replaceFirstChar { it.uppercase() }
}

fun Long.absolute(): Long = abs(this)
