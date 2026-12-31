package com.roopesh.togetherwhere.ui

import java.time.format.DateTimeFormatter
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.automirrored.rounded.ReceiptLong
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.Backpack
import androidx.compose.material.icons.rounded.CalendarMonth
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.ConfirmationNumber
import androidx.compose.material.icons.rounded.Flight
import androidx.compose.material.icons.rounded.Group
import androidx.compose.material.icons.rounded.MoreHoriz
import androidx.compose.material.icons.rounded.PersonAdd
import androidx.compose.material.icons.rounded.Photo
import androidx.compose.material.icons.rounded.Place as PlaceIcon
import androidx.compose.material.icons.rounded.Sms
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.navigation.NavHostController
import com.roopesh.togetherwhere.AppViewModel
import com.roopesh.togetherwhere.data.DayPlan
import com.roopesh.togetherwhere.data.Member
import com.roopesh.togetherwhere.data.Place
import com.roopesh.togetherwhere.data.Trip
import com.roopesh.togetherwhere.data.TripSums
import com.roopesh.togetherwhere.data.absolute
import com.roopesh.togetherwhere.data.clock
import com.roopesh.togetherwhere.data.dateRange
import com.roopesh.togetherwhere.data.money
import com.roopesh.togetherwhere.data.plural
import com.roopesh.togetherwhere.data.time
import com.roopesh.togetherwhere.shown
import com.roopesh.togetherwhere.visibleThings
import java.time.LocalDateTime

/**
 * The trip at a glance: a map with the places, and a card you can pull. The card is one list of everything to plan and share, the same at every stage.
 * Until a place is picked it opens full; after that it opens half, over the map.
 */
@Composable
fun TripScreen(app: AppViewModel, nav: NavHostController, trip: Trip) {
    val context = LocalContext.current
    val me = trip.me(app.userId) ?: return
    val friends = trip.friends(app.userId)
    val steps = steps(app, nav, trip, app.sums[trip.id] ?: TripSums(), me)
    val done = steps.count { it.done }
    val next = steps.firstOrNull { !it.done }
    val now = rememberNow(app)
    // Only on a day with something booked
    val plan = DayPlan.of(app.shown(trip, trip.bookings), now)
    // Nothing is hidden while the trip is still being planned: the map has little to show until there's a place
    val planning = trip.place == null && plan == null
    var chatting by rememberSaveable { mutableStateOf(app.demoScreen == "chat") }
    // Chat goes straight to the group once its link is there
    val chat = { trip.chatUrl?.let { openPage(context, it) } ?: run { chatting = true } }
    Box(Modifier.fillMaxSize()) {
        MapPage(
            remember(trip, app.blocked) { tripPins(app, trip) }, zoom = if (trip.place == null) 4.1 else 4.8, near = if (trip.place == null) 7.0 else 9.0,
            tap = { nav.navigate("place/${trip.id}") }, unfolds = !planning,
            start = if (app.demoScreen == "triplow") CardHeight.Low else if (planning || app.demoScreen == "tripfull") CardHeight.Full else CardHeight.Half,
            head = { height ->
                Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(trip.name, Modifier.semantics { heading() }, style = Heading.copy(fontSize = 28.sp, lineHeight = 34.sp), maxLines = 2)
                    Text(plan?.let { soon(it, now, height == CardHeight.Low) } ?: summary(trip, next, done, steps.size, height == CardHeight.Low), style = Body)
                }
            },
        ) {
            if (plan != null) TravelDay(app, plan, friends, now) { nav.navigate("bookings/${trip.id}") }
            Planner(app, nav, trip, steps, friends) { chat() }
        }
        TopButtons {
            RoundButton(Icons.AutoMirrored.Rounded.ArrowBack, "Your trips", { nav.popBackStack() })
            Gap()
            if (plan != null) RoundButton(Icons.Rounded.Sms, "Group chat", { chat() })
            else RoundButton(Icons.Rounded.PersonAdd, "Invite friends", { nav.navigate("people/${trip.id}") })
            TripMenu(app, nav, trip, me, invites = plan != null) { chatting = true }
        }
        if (chatting) ChatSheet(app, nav, trip) { chatting = false }
    }
}

/** Under the trip's name: how far along it is, or what's next when the card is lowered */
private fun summary(trip: Trip, next: Step?, done: Int, count: Int, lowered: Boolean): String =
    if (lowered) next?.let { "Next: ${it.next}" } ?: "Ready to go"
    else "${trip.length} \u00B7 " + when (done) { 0 -> "$count steps to go"; count -> "every step done"; else -> "$done of $count steps done" }

/** The same on a travel day: the date, or the next booking when the card is lowered */
private fun soon(plan: DayPlan, now: LocalDateTime, lowered: Boolean): String {
    val next = plan.next
    return if (lowered && next?.time != null) "${clock(next.time.toLocalTime())}, ${next.title}" else "Today, ${now.format(DateTimeFormatter.ofPattern("EEEE, MMMM d"))}"
}

/** The pages that a trip's stops open */
@Composable
fun DatesScreen(app: AppViewModel, nav: NavHostController, trip: Trip) = PartScreen(app, nav, trip, { sums, me -> DatesView(app, trip, sums, me) }) {
    RoundButton(Icons.Rounded.PersonAdd, "Invite friends", { nav.navigate("people/${trip.id}") })
}

@Composable
fun PlaceScreen(app: AppViewModel, nav: NavHostController, trip: Trip) = PartScreen(app, nav, trip, { _, me -> PlacesView(app, nav, trip, me) }) {
    if (trip.place == null) RoundButton(Icons.Rounded.Add, "Suggest a place", { nav.navigate("suggest/${trip.id}") })
}

@Composable
fun ThingsScreen(app: AppViewModel, nav: NavHostController, trip: Trip) {
    ThingsView(app, nav, trip, trip.me(app.userId) ?: return)
}

@Composable
fun CostsScreen(app: AppViewModel, nav: NavHostController, trip: Trip) = PartScreen(app, nav, trip, { sums, me -> CostsView(app, nav, trip, sums, me) }) {
    RoundButton(Icons.Rounded.Add, "Add a cost", { nav.navigate("cost/${trip.id}") }, main = true)
}

@Composable
private fun PartScreen(app: AppViewModel, nav: NavHostController, trip: Trip, content: @Composable (TripSums, Member) -> Unit, buttons: @Composable RowScope.() -> Unit) {
    val me = trip.me(app.userId) ?: return
    Box(Modifier.fillMaxSize()) {
        content(app.sums[trip.id] ?: TripSums(), me)
        TopButtons {
            RoundButton(Icons.AutoMirrored.Rounded.ArrowBack, "Back", { nav.popBackStack() })
            Gap()
            buttons()
        }
    }
}

@Composable
private fun TripMenu(app: AppViewModel, nav: NavHostController, trip: Trip, me: Member, invites: Boolean, chat: () -> Unit) {
    var open by remember { mutableStateOf(false) }
    var leaving by remember { mutableStateOf(false) }
    var deleting by remember { mutableStateOf(false) }
    Box {
        RoundButton(Icons.Rounded.MoreHoriz, "More", { open = true })
        DropdownMenu(open, { open = false }) {
            if (invites) DropdownMenuItem({ Text("Invite friends") }, { open = false; nav.navigate("people/${trip.id}") })
            if (me.role == "organizer") DropdownMenuItem({ Text("Edit trip") }, { open = false; nav.navigate("edit/${trip.id}") })
            if (trip.chatUrl != null) DropdownMenuItem({ Text("Change chat link") }, { open = false; chat() })
            DropdownMenuItem({ Text("Leave trip", color = palette.danger) }, { open = false; leaving = true })
            if (me.role == "organizer") DropdownMenuItem({ Text("Delete trip", color = palette.danger) }, { open = false; deleting = true })
        }
    }
    val back = { nav.popBackStack("trips", inclusive = false); Unit }
    val next = trip.people.firstOrNull { it.id != me.id }
    if (leaving) Confirm(
        "Leave ${trip.name}?",
        when {
            next == null -> "You're the only one here, so the trip is deleted."
            me.role == "organizer" -> "${next.name} becomes the organizer. Your votes, free days and private bookings are deleted. Costs you're part of and things you shared stay."
            else -> "Your votes, free days and private bookings are deleted. Costs you're part of and things you shared stay, so everyone's sums still add up."
        },
        "Leave", { leaving = false },
    ) { app.leave(trip, back) }
    if (deleting) Confirm("Delete ${trip.name}?", "The trip and everything in it are deleted for everyone. This can't be undone.", "Delete", { deleting = false }) { app.deleteTrip(trip, back) }
}

// Steps

/** One step of the plan. [button] says what to do when it's next. */
private class Step(val icon: ImageVector, val done: Boolean, val title: String, val note: String, val button: String = title, val covers: List<Cover> = emptyList(), val open: () -> Unit) {
    /** For the lowered card: "pick a place" */
    val next get() = button.replaceFirstChar { it.lowercase() }
}

/** Where the trip is going, or the places in the vote with the one ahead in the trail's color */
private fun tripPins(app: AppViewModel, trip: Trip): List<MapPin> {
    trip.place?.let { return listOfNotNull(it.pin(trip, 76.dp, lead = true)?.copy(named = true)) }
    val ranked = visiblePlaces(app, trip).sortedByDescending { it.votes.size }
    val tied = ranked.size > 1 && ranked[0].votes.size == ranked[1].votes.size
    val lead = ranked.firstOrNull()?.takeIf { !tied && it.votes.isNotEmpty() }
    return ranked.reversed().mapNotNull { it.pin(trip, if (it == lead) 70.dp else 58.dp, it == lead, it.votes.size.takeIf { votes -> votes > 0 })?.copy(named = true) }
}

/** Where the trip goes, or else the places in the vote, for the strip of map on top of a page */
fun spots(app: AppViewModel, trip: Trip): List<MapPin> = (trip.place?.let(::listOf) ?: visiblePlaces(app, trip)).mapNotNull { it.pin(trip, 48.dp, lead = false) }

fun inviteLink(code: String) = "https://www.togetherwhere.com/join/$code"

fun inviteText(trip: Trip) = "Join my trip \"${trip.name}\" on Togetherwhere: ${inviteLink(trip.inviteCode)}"

fun shareInvite(context: Context, trip: Trip) = shareText(context, inviteText(trip))

private fun steps(app: AppViewModel, nav: NavHostController, trip: Trip, sums: TripSums, me: Member): List<Step> {
    val go = { page: String -> { nav.navigate("$page/${trip.id}") } }
    return listOf(datesStep(app, trip, sums, go("dates")), placeStep(app, trip, go("place")), thingsStep(app, trip, go("things")), costsStep(trip, sums, me, go("costs")))
}

private fun datesStep(app: AppViewModel, trip: Trip, sums: TripSums, open: () -> Unit): Step {
    trip.start?.let { return Step(Icons.Rounded.CalendarMonth, true, dateRange(it, trip.nights), "Dates are set", open = open) }
    val best = sums.bestDates.firstOrNull()?.start
    return Step(
        Icons.Rounded.CalendarMonth, false, "Pick dates",
        if (best == null) "Mark the days that work for you." else "Best so far: ${dateRange(best, trip.nights)}. ${datesNote(trip, sums, app.userId)}.",
        button = if (best == null) "Mark your days" else "See the calendar", open = open,
    )
}

private fun placeStep(app: AppViewModel, trip: Trip, open: () -> Unit): Step {
    trip.place?.let { return Step(Icons.Rounded.PlaceIcon, true, it.name, "You're going", covers = listOf(Cover.of(it.cover ?: trip.cover)), open = open) }
    val ranked = visiblePlaces(app, trip).sortedByDescending { it.votes.size }
    val most = ranked.firstOrNull()?.votes?.size ?: 0
    val ahead = ranked.filter { it.votes.size == most }
    val tied = most > 0 && ahead.size > 1
    return Step(
        Icons.Rounded.PlaceIcon, false, if (tied) "Break the tie" else "Pick a place",
        when {
            ranked.isEmpty() -> "Suggest the first one."
            most == 0 -> "${plural(ranked.size, "idea")} so far. Vote for the ones you like."
            !tied -> "${ahead[0].name} is ahead with ${plural(most, "vote")}."
            ahead.size == 2 -> "${ahead[0].name} and ${ahead[1].name} have ${plural(most, "vote")} each."
            else -> "${ahead.size} places have ${plural(most, "vote")} each."
        },
        button = if (ranked.isEmpty()) "Find a place" else if (most == 0 || tied) "Vote" else "See the places",
        covers = (if (tied) ahead else ranked).take(2).map { Cover.of(it.cover ?: trip.cover) }, open = open,
    )
}

private fun thingsStep(app: AppViewModel, trip: Trip, open: () -> Unit): Step {
    val things = app.visibleThings(trip)
    val wanted = things.count { it.votes.isNotEmpty() }
    return Step(
        Icons.Rounded.ConfirmationNumber, trip.todoSet, "Things to do",
        when {
            !trip.placeSet -> "After you pick a place"
            wanted > 0 -> "${plural(wanted, "idea")} with someone in"
            things.isEmpty() -> "Find some for your dates."
            else -> "${plural(things.size, "idea")} for your dates. Tap the ones you'd join."
        },
        button = if (things.isEmpty()) "Find things to do" else "See the ideas", open = open,
    )
}

private fun costsStep(trip: Trip, sums: TripSums, me: Member, open: () -> Unit): Step {
    val icon = Icons.AutoMirrored.Rounded.ReceiptLong
    if (trip.costs.isEmpty()) return Step(icon, false, "Add costs", "Nothing to split yet", button = "Add a cost", open = open)
    if (!trip.costsShared) return Step(
        icon, false, "${money(trip.costs.sumOf { it.amountCents }, trip.currency)} so far",
        if (trip.peopleSet) "Not split with anyone yet" else "Split it when your friends join", button = "See the costs", open = open,
    )
    val mine = sums.balances.firstOrNull { it.memberId == me.id }?.cents ?: 0
    val count = sums.settlements.size
    return Step(
        icon, trip.costsSet,
        if (trip.costsSet) "All settled up" else if (mine == 0L) "You're all square" else "${balanceWords(trip, mine)} ${money(mine.absolute(), trip.currency)}",
        when {
            trip.costsSet -> "Nobody owes anybody"
            count == 0 -> "Waiting for a payment to be confirmed"
            else -> "${plural(count, "payment")} ${if (count == 1) "settles" else "settle"} it all"
        },
        button = "Settle up", open = open,
    )
}

/** A trip as one list in two groups, like the phone's settings: what to decide, then what the group shares */
@Composable
private fun Planner(app: AppViewModel, nav: NavHostController, trip: Trip, steps: List<Step>, friends: Map<String, Friend>, chat: () -> Unit) {
    val next = steps.firstOrNull { !it.done }
    val needed = app.shown(trip, trip.packing).count { it.broughtBy == null }
    val here = trip.people.map(friends::of)
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        GroupTitle("Plan the trip")
        RowGroup(steps, 66.dp) { step ->
            val note = step.note.removeSuffix(".")
            PlanRow(
                if (step.done) Icons.Rounded.Check else step.icon, step.title, if (step == next) "Next: ${note.replaceFirstChar { it.lowercase() }}" else note, step.open,
                fill = if (step.done) palette.trail else if (step == next) palette.go else palette.tint,
                words = if (step.done) palette.onTrail else if (step == next) palette.onGo else palette.onTint, done = step.done,
            ) {
                if (step.covers.isNotEmpty()) Row(horizontalArrangement = Arrangement.spacedBy((-14).dp)) {
                    step.covers.forEach { Box(Modifier.clip(RoundedCornerShape(14.dp)).background(palette.panel).padding(2.dp)) { Thumb(it, 44.dp) } }
                }
            }
        }
        GroupTitle("For the group")
        val go = { page: String -> { nav.navigate("$page/${trip.id}") } }
        RowGroup(Shared.entries, 66.dp) { item ->
            when (item) {
                // Your own picture too, even while it's just you
                Shared.People -> PlanRow(Icons.Rounded.Group, "People", if (trip.peopleSet) "${here.size} people in" else "Just you so far. Invite friends", go("people")) { Avatars(here, 30.dp, most = 4, ring = palette.panel) }
                Shared.Chat -> PlanRow(Icons.Rounded.Sms, "Group chat", if (trip.chatUrl == null) "Add your WhatsApp or other group" else "Open the group", chat)
                Shared.Photos -> PlanRow(Icons.Rounded.Photo, "Photos", if (trip.photos.isEmpty()) "Share album links" else plural(trip.photos.size, "album"), go("photos"))
                Shared.Bookings -> PlanRow(Icons.Rounded.Flight, "Bookings", if (trip.bookings.isEmpty()) "Flights, stays and cars" else plural(app.shown(trip, trip.bookings).size, "booking"), go("bookings"))
                Shared.Packing -> PlanRow(Icons.Rounded.Backpack, "Packing", if (needed > 0) "$needed still needed" else "Who brings what", go("packing"))
            }
        }
    }
}

private enum class Shared { People, Chat, Photos, Bookings, Packing }

@Composable
private fun PlanRow(
    icon: ImageVector, title: String, note: String, open: () -> Unit, fill: Color = palette.tint, words: Color = palette.onTint, done: Boolean = false, extra: @Composable () -> Unit = {},
) = GroupRow(
    title, Modifier.semantics(mergeDescendants = true) { if (done) stateDescription = "Done" }, listOf(note),
    start = { Box(Modifier.size(36.dp).clip(RoundedCornerShape(11.dp)).background(fill), Alignment.Center) { Icon(icon, null, Modifier.size(20.dp), words) } },
    end = {
        Row(verticalAlignment = Alignment.CenterVertically) {
            extra()
            Icon(Icons.AutoMirrored.Rounded.KeyboardArrowRight, null, tint = palette.muted)
        }
    }, onClick = open,
)

// Wording and choices the pages share

fun organizerName(trip: Trip, userId: String?) = trip.organizer?.let { if (it.userId == userId) "You" else it.name } ?: "The organizer"

fun datesNote(trip: Trip, sums: TripSums, userId: String?): String {
    val who = organizerName(trip, userId)
    val best = sums.bestDates.firstOrNull()
    return when {
        trip.start != null -> "$who set the dates"
        best == null -> if (trip.nights == 0) "Tap every day that works for you" else "Tap ${trip.nights + 1} days in a row that work for you"
        best.freeMembers.size == trip.people.size -> if (trip.people.size == 1) "You're free the whole time" else "Everyone is free"
        else -> "${best.freeMembers.size} of ${trip.people.size} free the whole time"
    }
}

fun balanceWords(trip: Trip, cents: Long) = when {
    cents > 0 -> "You're owed"
    cents < 0 -> "You owe"
    trip.costs.isEmpty() -> "No costs yet"
    else -> "You're all square"
}

/** Places from people you blocked are hidden, unless the organizer picked one. */
fun visiblePlaces(app: AppViewModel, trip: Trip): List<Place> =
    trip.places.filter { it.id == trip.placeId || trip.member(it.suggestedBy)?.userId !in app.blocked }.sortedWith(compareBy({ it.createdAt }, { it.id }))
