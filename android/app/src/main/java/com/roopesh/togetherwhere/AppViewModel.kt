package com.roopesh.togetherwhere

import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import android.app.Application
import android.content.Context
import android.util.Log
import androidx.compose.foundation.background
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.core.content.edit
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.roopesh.togetherwhere.data.Api
import com.roopesh.togetherwhere.data.AuthService
import com.roopesh.togetherwhere.data.Backend
import com.roopesh.togetherwhere.data.Demo
import com.roopesh.togetherwhere.data.Face
import com.roopesh.togetherwhere.data.FreeDay
import com.roopesh.togetherwhere.data.FriendlyException
import com.roopesh.togetherwhere.data.Home
import com.roopesh.togetherwhere.data.LastTime
import com.roopesh.togetherwhere.data.LastTimeFile
import com.roopesh.togetherwhere.data.Member
import com.roopesh.togetherwhere.data.Money
import com.roopesh.togetherwhere.data.Payment
import com.roopesh.togetherwhere.data.Place
import com.roopesh.togetherwhere.data.Settlement
import com.roopesh.togetherwhere.data.Spot
import com.roopesh.togetherwhere.data.Trip
import com.roopesh.togetherwhere.data.TripCard
import com.roopesh.togetherwhere.data.TripCards
import com.roopesh.togetherwhere.data.TripLink
import com.roopesh.togetherwhere.data.TripPreview
import com.roopesh.togetherwhere.data.TripSums
import com.roopesh.togetherwhere.data.Vote
import com.roopesh.togetherwhere.data.answer
import com.roopesh.togetherwhere.data.answered
import com.roopesh.togetherwhere.data.checkSignIn
import com.roopesh.togetherwhere.data.money
import com.roopesh.togetherwhere.data.time
import com.roopesh.togetherwhere.ui.Loading
import com.roopesh.togetherwhere.ui.WordNote
import com.roopesh.togetherwhere.ui.copy
import com.roopesh.togetherwhere.ui.friends
import com.roopesh.togetherwhere.ui.of
import com.roopesh.togetherwhere.ui.spots
import com.roopesh.togetherwhere.ui.visiblePlaces
import io.github.jan.supabase.auth.auth
import io.github.jan.supabase.auth.status.SessionStatus
import io.github.jan.supabase.exceptions.HttpRequestException
import java.io.IOException
import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

enum class Access { Loading, SignedOut, SignedIn }

class AppViewModel(application: Application) : AndroidViewModel(application) {
    var access by mutableStateOf(Access.Loading)
        private set
    var userId by mutableStateOf<String?>(null)
        private set
    var name by mutableStateOf("")
        private set

    /** The picture and color you picked for yourself */
    var face by mutableStateOf(Face())
        private set

    /** Null until the first load. */
    var trips by mutableStateOf<List<Trip>?>(null)
        private set
    val sums = mutableStateMapOf<String, TripSums>()
    var blocked by mutableStateOf<Set<String>>(emptySet())
        private set

    /** A short message at the top of the screen. */
    var notice by mutableStateOf<String?>(null)

    /** Something typed on the page that is open has a word we don't allow. The page says so under the box, with a WordNote. */
    var wordRefused by mutableStateOf(false)
    var loadFailed by mutableStateOf(false)
        private set
    var busy by mutableStateOf(false)
        private set

    /** A code from an invite link or typed before signing in. */
    var pendingCode by mutableStateOf<String?>(null)

    /** What a tap on the widget asked for */
    var pendingPage by mutableStateOf<TripLink?>(null)

    /** Whether to ask where they live and how old they are */
    var needsAge by mutableStateOf(false)
        private set

    /** Nobody shared a name, so the server calls them "Traveler" until they're asked once what friends should call them */
    var needsName by mutableStateOf(false)
        private set

    /** Whether they said they're 18 or older, which the matchmaker needs */
    var isAdult by mutableStateOf(false)
        private set

    /** The phone says they're under 18, so nothing from the matchmaker is offered */
    val phoneSaysMinor: Boolean get() = range?.let { (from, to) -> Home.India.tooYoung(from, to) } != null

    /** The age limit, when the phone says that someone is under it */
    var phoneSaysUnder by mutableStateOf<Int?>(null)
        private set
    private var home by mutableStateOf<Home?>(null)
    val usualMoney: Money get() = Money.usual(home)

    // The range isn't kept, only used while the app is open
    private var range by mutableStateOf<Pair<Int?, Int?>?>(null)

    // A reload that started before a change was made would undo it on screen, so it's dropped.
    private var changes = 0
    private var saving = 0
    private var isDemo = false

    // True once the server has said who you are, since the app was opened. Until then it can be from last time.
    private var knowsMe = false
    private var knowsHome = false

    /** The first load is on its way, so nothing else has to ask for the same */
    private var opening = false
    private val lastTime = LastTimeFile(application.noBackupFilesDir)
    private val asked = application.getSharedPreferences("asked", Context.MODE_PRIVATE)

    init {
        if (!Backend.isConfigured) {
            access = Access.SignedOut
        } else {
            viewModelScope.launch {
                Backend.client.auth.sessionStatus.collect { status ->
                    if (isDemo) return@collect
                    when (status) {
                        is SessionStatus.Authenticated -> {
                            val id = Backend.userId
                            if (id != userId) clear()
                            userId = id
                            if (id != null && trips == null && !opening) open(id)
                            access = Access.SignedIn
                        }
                        is SessionStatus.NotAuthenticated -> {
                            clear()
                            access = Access.SignedOut
                            lastTime.forget()
                            TripCards.forget(application)
                        }
                        // Offline with a saved sign-in: stay in, and let the next request try again.
                        is SessionStatus.RefreshFailure -> if (access == Access.Loading) access = Access.SignedIn
                        SessionStatus.Initializing -> Unit
                    }
                }
            }
        }
    }

    /** Shows the sample trips, opened on [screen]. Debug builds only. */
    var demoScreen by mutableStateOf<String?>(null)
        private set

    fun showDemo(screen: String) {
        isDemo = true
        userId = Demo.USER
        name = "Ana"
        trips = if (screen == "first") emptyList() else Demo.tripsFor(screen)
        sums[Demo.trip.id] = Demo.sumsFor(screen)
        sums[Demo.lake.id] = Demo.square
        demoScreen = screen
        needsAge = screen in setOf("age", "ageindia", "young")
        needsName = screen == "name"
        access = Access.SignedIn
        if (screen == "widget") viewModelScope.launch { keepCards() }
    }

    /** The time now. The sample trips can set their own. */
    fun now(): LocalDateTime = demoScreen?.let(Demo::nowFor) ?: LocalDateTime.now()

    /** What was there last time shows at once, and what's new takes its place a moment later */
    private suspend fun open(id: String) {
        opening = true
        viewModelScope.launch {
            load()
            if (id == userId) opening = false
        }
        val (last, lastTrips) = lastTime.read(id) ?: return
        if (id != userId || trips != null) return
        name = last.name
        face = last.face
        blocked = last.blocked
        home = last.home
        trips = lastTrips
    }

    private fun clear() {
        userId = null
        name = ""
        face = Face()
        trips = null
        sums.clear()
        blocked = emptySet()
        loadFailed = false
        needsAge = false
        home = null
        range = null
        phoneSaysUnder = null
        needsName = false
        isAdult = false
        knowsMe = false
        knowsHome = false
        opening = false
        answer = null
    }

    fun trip(id: String): Trip? = trips?.firstOrNull { it.id == id }

    // Signing in and out

    fun signIn(activity: Context) = work { AuthService.signInWithGoogle(activity) }
    fun signInForTesting() = work { AuthService.signInForTesting() }
    fun signOut() = work { AuthService.signOut() }

    fun confirmAge(home: Home) {
        if (isDemo) needsAge = false
        work {
            Api.confirmAge(home)
            this.home = home
            knowsHome = true
            needsAge = false
            if (home == Home.India) isAdult = true
            checkRange()
        }
    }

    /** Their answer to the matchmaker goes with it, so that one tap does both */
    internal suspend fun confirmAdult() {
        if (isAdult) return
        Api.confirmAdult()
        isAdult = true
    }

    fun phoneSaid(from: Int?, to: Int?) {
        range = from to to
        checkRange()
    }

    private fun checkRange() {
        phoneSaysUnder = range?.let { (from, to) -> (home ?: Home.Other).tooYoung(from, to) }
    }

    fun deleteAccount() = work { Api.deleteAccount() }

    // Loading

    suspend fun refresh(openTrip: String? = null) {
        if (openTrip == null && opening) return
        load(openTrip)
    }

    /** Everything is asked for together, so that opening the app waits for the slowest answer and not for all of them in a row */
    private suspend fun load(openTrip: String? = null) {
        val id = userId ?: return
        if (isDemo) return
        val before = changes
        try {
            Backend.client.checkSignIn()
            coroutineScope {
                val all = async { Api.trips() }
                val me = if (knowsMe) null else async { Api.profile(id) }
                val blocks = if (knowsMe) null else async { Api.blocked() }
                // On its own, so that a problem with it never hides the trips
                val checks = if (knowsHome || needsAge) null else async { ageChecks(id) }
                val answer = all.await()
                val loaded = withContext(Dispatchers.Default) { Backend.json.decodeFromString<List<Trip>>(answer) }
                val worked = openTrip?.takeIf { trip -> loaded.any { it.id == trip } }?.let { Api.sums(it) }
                val profile = me?.await()
                val nobody = blocks?.await()
                val ages = checks?.await()
                if (id != userId) return@coroutineScope
                if (profile != null && nobody != null) {
                    name = profile.displayName
                    face = profile.face
                    blocked = nobody
                    knowsMe = true
                    needsName = profile.displayName == NO_NAME && !asked.getBoolean(id, false)
                }
                if (ages != null) {
                    home = ages.firstOrNull()?.home
                    isAdult = ages.firstOrNull()?.adultAt != null
                    needsAge = ages.isEmpty()
                    knowsHome = true
                    checkRange()
                }
                if (before == changes && saving == 0) {
                    trips = loaded
                    if (openTrip != null && worked != null) sums[openTrip] = worked
                    this@AppViewModel.answer = answer
                    keep()
                }
                loadFailed = false
            }
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            Log.w("Togetherwhere", "Refresh failed", e)
            if (id == userId) loadFailed = true
        }
    }

    private suspend fun ageChecks(id: String): List<Api.AgeCheck>? =
        try {
            Api.ageChecks(id)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            Log.w("Togetherwhere", "Couldn't check the age answer", e)
            null
        }

    /** The trips as the server sent them */
    private var answer: String? = null

    /** For the next time the app opens. Not before the age question is answered, because the trips would show first then. */
    private suspend fun keep() {
        if (!knowsMe || needsAge) return
        lastTime.keep(LastTime(userId ?: return, name, face, blocked, home ?: return, answer ?: return))
        keepCards()
    }

    /** What the home screen widget shows */
    private suspend fun keepCards() {
        val cards = trips.orEmpty().mapNotNull { TripCard.of(it, userId, visiblePlaces(this, it), visibleThings(it), shown(it, it.bookings), shown(it, it.packing)) }
        TripCards.keep(getApplication(), cards)
    }

    fun retry() {
        viewModelScope.launch { refresh() }
    }

    // Trips

    fun createTrip(name: String, cover: String, nights: Int, currency: String, done: (String) -> Unit) = work {
        val id = Api.createTrip(name, cover, nights, currency).id
        refresh(id)
        done(id)
    }

    fun editTrip(trip: Trip, name: String, cover: String, nights: Int, done: () -> Unit) = work {
        Api.editTrip(trip.id, name, cover, nights)
        refresh(trip.id)
        done()
    }

    suspend fun preview(code: String): TripPreview? = Api.preview(code)

    fun join(code: String, done: (String) -> Unit) = work {
        val id = Api.join(code).id
        pendingCode = null
        refresh(id)
        done(id)
        notice = "You're in"
    }

    fun leave(trip: Trip, done: () -> Unit) = work {
        Api.leave(trip.id)
        done()
        refresh()
    }

    fun deleteTrip(trip: Trip, done: () -> Unit) = work {
        Api.deleteTrip(trip.id)
        done()
        refresh()
    }

    // Dates

    fun toggleDay(trip: Trip, me: Member, day: LocalDate) {
        val free = !me.isFree(day)
        val days = if (free) me.freeDays + FreeDay("$day") else me.freeDays.filterNot { it.day == "$day" }
        change(trip.id, { t -> t.copy(everyone = t.everyone.map { if (it.id == me.id) it.copy(freeDays = days) else it }) }) {
            Api.setFree(trip.id, me.id, "$day", free)
        }
    }

    fun setStart(trip: Trip, day: LocalDate?) =
        change(trip.id, { it.copy(startDate = day?.toString()) }) { Api.setStart(trip.id, day?.toString()) }

    // Places

    suspend fun searchSpots(query: String): List<Spot> =
        if (isDemo) Demo.spots.filter { it.name.startsWith(query, ignoreCase = true) } else Api.searchSpots(query)

    fun addPlace(trip: Trip, spot: Spot) = change(trip.id) { Api.addPlace(trip.id, spot.name, spot.id) }

    /** A name that isn't on our list. The server checks its words, so this waits for the answer. */
    fun addPlace(trip: Trip, typed: String, done: () -> Unit) = work {
        Api.addPlace(trip.id, typed, null)
        refresh(trip.id)
        done()
    }

    fun deletePlace(trip: Trip, place: Place) =
        change(trip.id, { t -> t.copy(places = t.places - place, placeId = t.placeId.takeIf { it != place.id }) }) { Api.deletePlace(place.id) }

    fun toggleVote(trip: Trip, place: Place, me: Member) {
        val on = place.votes.none { it.memberId == me.id }
        val votes = if (on) place.votes + Vote(me.id) else place.votes.filterNot { it.memberId == me.id }
        change(trip.id, { t -> t.copy(places = t.places.map { if (it.id == place.id) it.copy(votes = votes) else it }) }) {
            Api.setVote(trip.id, place.id, me.id, on)
        }
    }

    fun setPlace(trip: Trip, place: Place?) =
        change(trip.id, { it.picking(place) }) { Api.setPlace(trip.id, place?.id, place?.cover) }

    // Costs

    fun addCost(trip: Trip, what: String, cents: Long, paidBy: String, split: List<String>, done: () -> Unit) = work {
        Api.addCost(trip.id, what, cents, paidBy, split)
        refresh(trip.id)
        done()
        notice = "Cost added"
    }

    fun deleteCost(trip: Trip, costId: String) = change(trip.id) { Api.deleteCost(costId) }

    /** Waits for the other person when you paid, and counts at once when you're the one who got the money */
    fun markPaid(trip: Trip, payment: Settlement, me: Member, cash: Boolean = false) {
        // What's owed goes from the list at once, so a second tap can't record it twice
        val now = sums[trip.id] ?: return
        if (payment !in now.settlements) return
        if (!isDemo) sums[trip.id] = now.copy(settlements = now.settlements - payment)
        change(trip.id) { Api.addPayment(trip.id, payment, me.id, cash) }
    }

    /** The person who was owed says whether the money arrived */
    fun answerPayment(trip: Trip, payment: Payment, arrived: Boolean) {
        val now = "${Instant.now()}"
        val answered = payment.copy(confirmedAt = now.takeIf { arrived }, declinedAt = now.takeIf { !arrived })
        change(trip.id, { t -> t.copy(payments = t.payments.map { if (it.id == payment.id) answered else it }) }) { Api.answerPayment(payment.id, arrived) }
    }

    fun undoPayment(trip: Trip, payment: Payment) =
        change(trip.id, { t -> t.copy(payments = t.payments.filterNot { it.id == payment.id }) }) { Api.deletePayment(payment.id) }

    // People

    /** Their answer to "What should friends call you?", asked once */
    fun chooseName(newName: String) {
        if (isDemo) {
            name = newName
            needsName = false
        }
        work {
            val id = userId ?: return@work
            Api.rename(id, newName)
            asked.edit { putBoolean(id, true) }
            name = newName
            needsName = false
            keep()
        }
    }

    fun saveAccount(newName: String, newFace: Face) {
        // Sample data has no server, so it only shows the change
        if (isDemo) {
            name = newName
            face = newFace
        }
        work {
            val id = userId ?: return@work
            Api.saveProfile(id, newName, newFace)
            name = newName
            face = newFace
            refresh()
            notice = "Saved"
        }
    }

    fun removeMember(trip: Trip, member: Member) = change(trip.id) {
        Api.removeMember(member.id)
        notice = "${member.name} was removed"
    }

    fun block(member: Member) = work {
        val id = member.userId ?: return@work
        Api.block(id)
        blocked = blocked + id
        keep()
        notice = "${member.name} is blocked"
    }

    fun unblock(blockedId: String) = work {
        Api.unblock(blockedId)
        blocked = blocked - blockedId
        keep()
    }

    fun report(trip: Trip, member: Member, reason: String) = work {
        Api.report(member.userId ?: return@work, trip.id, reason)
        notice = "Report sent"
    }

    // Plumbing

    /** One thing at a time, with the button waiting for it. */
    /** [then] runs once the work is over and went well, so that it can start more work */
    internal fun work(then: (() -> Unit)? = null, block: suspend () -> Unit) {
        if (busy || isDemo) return
        busy = true
        viewModelScope.launch {
            var worked = false
            try {
                block()
                worked = true
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                Log.w("Togetherwhere", "Request failed", e)
                // A word we don't allow is said under the box it was typed in, and anything else at the top
                if (isBlockedWord(e)) wordRefused = true else notice = explain(e)
            } finally {
                busy = false
            }
            if (worked) then?.invoke()
        }
    }

    /** Shows [preview] at once, saves in the background, then loads what the server has. */
    internal fun change(tripId: String, preview: (Trip) -> Trip = { it }, save: suspend () -> Unit) {
        trips = trips?.map { if (it.id == tripId) preview(it) else it }
        if (isDemo) return
        changes++
        saving++
        viewModelScope.launch {
            try {
                save()
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                Log.w("Togetherwhere", "Save failed", e)
                notice = explain(e)
            } finally {
                saving--
            }
            if (saving == 0) refresh(tripId)
        }
    }

    fun isBlockedWord(e: Exception): Boolean = "blocked_word" in e.message.orEmpty()

    fun explain(e: Exception): String {
        val text = e.message.orEmpty()
        return when {
            e is FriendlyException -> text
            isBlockedWord(e) -> BLOCKED_WORD
            "invalid_code" in text -> "That code doesn't match a trip. Check it with your friend."
            "trip_full" in text -> "That trip is full. Trips hold up to 50 people."
            "too_many_places" in text -> "This trip already has 50 places. Remove one first."
            "answer_first" in text -> "Say what you're in the mood for first."
            "matchmaker_paused" in text -> "Matching is taking a break. Try again tomorrow."
            "already_searching" in text -> "Someone else just started a search. It's on its way."
            "no_searches_left" in text -> "This trip has used all its searches."
            "too_many_today" in text -> "That's a lot of searches for one day. Try again tomorrow."
            "no_place" in text -> "Pick a place first."
            "too_many_activities" in text -> "This trip already has 100 things to do. Remove one first."
            "already_settled" in text -> "That's already marked paid, or the costs just changed."
            "not_your_payment" in text -> "Only the person who was paid can confirm it."
            "already_answered" in text -> "That payment was already answered."
            "adults_only" in text -> "Matching is only for people 18 or older."
            "too_many_items" in text -> "This list is full at 100. Remove something first."
            "has_costs" in text -> "This trip already has costs, so its currency can't change."
            "not_in_trip" in text -> "Someone in that split just left the trip. Check who's in and try again."
            "not_a_member" in text || "not_allowed" in text -> "You can't do that on this trip anymore."
            e is HttpRequestException || e is IOException -> "You're offline. Check your connection and try again."
            else -> "That didn't work. Try again."
        }
    }

    companion object {
        /** What the server calls someone whose name wasn't shared */
        private const val NO_NAME = "Traveler"
        const val BLOCKED_WORD = "That has a word we don't allow. Try different words."
    }
}
