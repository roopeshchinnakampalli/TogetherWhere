package com.roopesh.togetherwhere.data

import androidx.compose.foundation.layout.size
import androidx.compose.runtime.key
import com.roopesh.togetherwhere.ui.of
import java.math.BigDecimal
import java.text.NumberFormat
import java.time.Instant
import java.util.Currency
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

// The trip matchmaker and things to do. Claude does the suggesting on our server, never from the app.

val MOODS = listOf("Beach", "Hiking", "Good food", "City", "Slow days", "Nightlife", "Nature", "Adventure")

/** What someone is in the mood for. Their city and what they avoid stay out of this: only they can read those. */
@Serializable
data class MatchAnswer(@SerialName("member_id") val memberId: String, val moods: List<String>)

/** Your own answer, in full */
@Serializable
data class MyAnswer(val moods: List<String> = emptyList(), @SerialName("leaving_from") val from: String = "", val avoid: String = "")

@Serializable
enum class SearchKind(val key: String) {
    @SerialName("places") Places("places"),
    @SerialName("activities") Activities("activities"),
}

@Serializable
data class MatchSearch(
    val id: String,
    val kind: SearchKind,
    @SerialName("place_id") val placeId: String? = null,
    val status: String,
    @SerialName("created_at") val createdAt: String,
) {
    /** The server gives up after five minutes, even when it couldn't say so */
    fun isRunning(now: Instant = Instant.now()): Boolean =
        status == "running" && Instant.parse(createdAt.take(19) + "Z").plusSeconds(300) > now
}

@Serializable
data class PlaceIdea(
    val id: String,
    @SerialName("search_id") val searchId: String,
    val name: String,
    val region: String,
    val cover: String,
    @SerialName("cost_cents") val costCents: Long? = null,
    val know: String,
    val reasons: List<Reason> = emptyList(),
    val lat: Double? = null,
    val lon: Double? = null,
    val position: Int,
    /** Set once it's in the vote */
    @SerialName("place_id") val placeId: String? = null,
)

@Serializable
data class Reason(val text: String, val members: List<String>)

/** Something to do at a place */
@Serializable
data class Activity(
    val id: String,
    @SerialName("place_id") val placeId: String,
    /** Empty when AI suggested it */
    @SerialName("added_by") val addedBy: String? = null,
    val name: String,
    val town: String = "",
    val duration: String = "",
    val price: String = "",
    val why: String = "",
    @SerialName("on_dates") val onDates: String = "",
    val website: String? = null,
    val cover: String = "camping",
    val fits: List<String> = emptyList(),
    @SerialName("created_at") val createdAt: String,
    val votes: List<Vote> = emptyList(),
)

@Serializable
data class MatchStatus(
    val paused: Boolean = false,
    @SerialName("places_left") val placesLeft: Int = 3,
    @SerialName("activities_left") val activitiesLeft: Int = 2,
)

/** The people here now who have answered */
val Trip.answered: List<Member> get() = people.filter { answer(it.id) != null }

fun Trip.answer(memberId: String): MatchAnswer? = answers.firstOrNull { it.memberId == memberId }

/** The newest search of this kind. For things to do, only searches for the place that is picked now. */
fun Trip.lastSearch(kind: SearchKind): MatchSearch? =
    searches.filter { it.kind == kind && (kind == SearchKind.Places || it.placeId == placeId) }.maxByOrNull { it.createdAt }

enum class SearchProgress { Looking, Worked, Failed }

/** How one search is going. A search this trip doesn't list yet has only just started, so it is never taken for a failed one. */
fun Trip.progress(searchId: String?): SearchProgress {
    val search = searches.firstOrNull { it.id == searchId }
    return when {
        search == null || search.isRunning() -> SearchProgress.Looking
        search.status == "done" -> SearchProgress.Worked
        else -> SearchProgress.Failed
    }
}

/** The three places from the newest search that worked */
val Trip.newestIdeas: List<PlaceIdea> get() {
    val done = searches.filter { it.kind == SearchKind.Places && it.status == "done" }.maxByOrNull { it.createdAt }
    return ideas.filter { it.searchId == done?.id }.sortedBy { it.position }
}

/** Things to do at the place that was picked, the ones most people want first */
val Trip.thingsToDo: List<Activity> get() =
    activities.filter { it.placeId == placeId }.sortedWith(compareBy({ -it.votes.size }, { it.createdAt }, { it.id }))

/** "$410", for amounts that are rough anyway */
fun roughMoney(cents: Long, currency: String): String =
    NumberFormat.getCurrencyInstance().apply {
        this.currency = Currency.getInstance(currency)
        maximumFractionDigits = 0
    }.format(BigDecimal.valueOf(cents, 2))

/** "Maya, Dev and you" */
fun nameList(names: List<String>): String {
    val all = names.map { if (it == "You") "you" else it }
    return if (all.size < 2) all.joinToString() else all.dropLast(1).joinToString(", ") + " and " + all.last()
}
