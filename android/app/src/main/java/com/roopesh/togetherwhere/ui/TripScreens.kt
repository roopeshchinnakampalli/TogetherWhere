package com.roopesh.togetherwhere.ui

import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.automirrored.rounded.ReceiptLong
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.CalendarMonth
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.ConfirmationNumber
import androidx.compose.material.icons.rounded.Flag
import androidx.compose.material.icons.rounded.Group
import androidx.compose.material.icons.rounded.MoreHoriz
import androidx.compose.material.icons.rounded.PersonAdd
import androidx.compose.material.icons.rounded.Place as PlaceIcon
import androidx.compose.material.icons.rounded.Share
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.navigation.NavHostController
import com.roopesh.togetherwhere.AppViewModel
import com.roopesh.togetherwhere.data.Member
import com.roopesh.togetherwhere.data.Place
import com.roopesh.togetherwhere.data.Trip
import com.roopesh.togetherwhere.data.TripSums
import com.roopesh.togetherwhere.data.absolute
import com.roopesh.togetherwhere.data.dateRange
import com.roopesh.togetherwhere.data.money
import com.roopesh.togetherwhere.data.plural
import com.roopesh.togetherwhere.visibleThings

/** The trip at a glance: a map with the places, and a card you can pull. Half open it has the next step, all the way up every stop. */
@Composable
fun TripScreen(app: AppViewModel, nav: NavHostController, trip: Trip) {
    val me = trip.me(app.userId) ?: return
    val stops = stops(app, nav, trip, app.sums[trip.id] ?: TripSums(), me)
    val done = stops.count { it.done }
    val next = stops.firstOrNull { !it.done }
    var chatting by rememberSaveable { mutableStateOf(app.demoScreen == "chat") }
    Box(Modifier.fillMaxSize()) {
        MapPage(
            remember(trip, app.blocked) { tripPins(app, trip) }, zoom = if (trip.place == null) 4.1 else 4.8, tap = { nav.navigate("place/${trip.id}") }, unfolds = true,
            start = when (app.demoScreen) { "triplow" -> CardHeight.Low; "tripfull" -> CardHeight.Full; else -> CardHeight.Half },
            head = { height ->
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(trip.name, style = Heading.copy(fontSize = 28.sp, lineHeight = 34.sp), maxLines = 2)
                Text(
                    if (height == CardHeight.Low) next?.let { "Next: ${it.next}" } ?: "Ready to go"
                    else "${plural(trip.nights, "night")}, " + when (done) {
                        0 -> "${stops.size} stops to go"
                        stops.size -> "every stop done"
                        else -> "$done of ${stops.size} stops done"
                    },
                    style = Body,
                )
            }
            },
        ) { height ->
            ToolTiles(app, nav, trip) { chatting = true }
            when {
                height == CardHeight.Full -> Trail(stops)
                next != null -> NextStop(next)
                else -> Panel {
                    Row(Modifier.padding(16.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
                        Icon(Icons.Rounded.Flag, null, Modifier.size(28.dp), palette.trail)
                        Column {
                            Text("Ready to go", style = Title)
                            Text(listOfNotNull(trip.start?.let { dateRange(it, trip.nights) }, trip.place?.name).joinToString(", "), style = Small.copy(fontSize = 15.sp))
                        }
                    }
                }
            }
        }
        TopButtons {
            RoundButton(Icons.AutoMirrored.Rounded.ArrowBack, "Your trips", { nav.popBackStack() })
            Gap()
            RoundButton(Icons.Rounded.PersonAdd, "Invite friends", { nav.navigate("people/${trip.id}") })
            TripMenu(app, nav, trip, me) { chatting = true }
        }
        if (chatting) ChatSheet(app, nav, trip) { chatting = false }
    }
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
fun ThingsScreen(app: AppViewModel, nav: NavHostController, trip: Trip) = PartScreen(app, nav, trip, { _, me -> ThingsView(app, nav, trip, me) }) {}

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
private fun TripMenu(app: AppViewModel, nav: NavHostController, trip: Trip, me: Member, chat: () -> Unit) {
    var open by remember { mutableStateOf(false) }
    var leaving by remember { mutableStateOf(false) }
    var deleting by remember { mutableStateOf(false) }
    Box {
        RoundButton(Icons.Rounded.MoreHoriz, "More", { open = true })
        DropdownMenu(open, { open = false }) {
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

// Stops

/** One stop on the trail. [button] and [act] are for when it's next. */
private class Stop(
    val icon: ImageVector, val done: Boolean, val title: String, val note: String,
    val people: List<Friend> = emptyList(), val covers: List<Cover> = emptyList(),
    val button: String = "", val buttonIcon: ImageVector? = null, val act: () -> Unit = {}, val open: () -> Unit,
) {
    /** For the lowered card: "see the places" */
    val next get() = button.ifEmpty { title }.replaceFirstChar { it.lowercase() }
}

/** Where the trip is going, or the places in the vote with the one ahead in the trail's color */
private fun tripPins(app: AppViewModel, trip: Trip): List<MapPin> {
    trip.place?.let { return listOfNotNull(it.pin(trip, 76.dp, lead = true)?.copy(named = true)) }
    val ranked = visiblePlaces(app, trip).sortedByDescending { it.votes.size }
    val tied = ranked.size > 1 && ranked[0].votes.size == ranked[1].votes.size
    val lead = ranked.firstOrNull()?.takeIf { !tied && it.votes.isNotEmpty() }
    return ranked.reversed().mapNotNull { it.pin(trip, if (it == lead) 70.dp else 58.dp, it == lead, it.votes.size.takeIf { votes -> votes > 0 })?.copy(named = true) }
}

fun shareInvite(context: Context, trip: Trip) = shareText(context, inviteText(trip))

fun inviteText(trip: Trip) =
    "Join my trip \"${trip.name}\" on Togetherwhere. Get the app, tap \"I have an invite code\" and enter ${trip.inviteCode}."

@Composable
private fun stops(app: AppViewModel, nav: NavHostController, trip: Trip, sums: TripSums, me: Member): List<Stop> {
    val context = LocalContext.current
    val friends = trip.friends(app.userId)
    val go = { page: String -> { nav.navigate("$page/${trip.id}") } }
    return listOf(
        if (trip.peopleSet) Stop(Icons.Rounded.Group, true, "${trip.people.size} people in", "", people = trip.people.map(friends::of), open = go("people"))
        else Stop(
            Icons.Rounded.Group, false, "Invite your friends", "It's just you so far. Send them the code and plan it together.",
            button = "Share invite", buttonIcon = Icons.Rounded.Share, act = { shareInvite(context, trip) }, open = go("people"),
        ),
        datesStop(app, trip, sums, go("dates")),
        placeStop(app, trip, go("place")),
        thingsStop(app, trip, go("things")),
        costsStop(trip, sums, me, go),
    )
}

private fun datesStop(app: AppViewModel, trip: Trip, sums: TripSums, open: () -> Unit): Stop {
    trip.start?.let { return Stop(Icons.Rounded.CalendarMonth, true, dateRange(it, trip.nights), "Dates are set", open = open) }
    val best = sums.bestDates.firstOrNull()?.start
    return Stop(
        Icons.Rounded.CalendarMonth, false, "Pick dates",
        if (best == null) "Mark the days that work for you." else "Best so far: ${dateRange(best, trip.nights)}. ${datesNote(trip, sums, app.userId)}.",
        button = if (best == null) "Mark your days" else "See the calendar", act = open, open = open,
    )
}

private fun placeStop(app: AppViewModel, trip: Trip, open: () -> Unit): Stop {
    trip.place?.let { return Stop(Icons.Rounded.PlaceIcon, true, it.name, "You're going", covers = listOf(Cover.of(it.cover ?: trip.cover)), open = open) }
    val ranked = visiblePlaces(app, trip).sortedByDescending { it.votes.size }
    val most = ranked.firstOrNull()?.votes?.size ?: 0
    val ahead = ranked.filter { it.votes.size == most }
    val tied = most > 0 && ahead.size > 1
    return Stop(
        Icons.Rounded.PlaceIcon, false, if (tied) "Break the tie" else "Pick a place",
        when {
            ranked.isEmpty() -> "Suggest the first one."
            most == 0 -> "${plural(ranked.size, "idea")} so far. Vote for the ones you like."
            !tied -> "${ahead[0].name} is ahead with ${plural(most, "vote")}."
            ahead.size == 2 -> "${ahead[0].name} and ${ahead[1].name} have ${plural(most, "vote")} each."
            else -> "${ahead.size} places have ${plural(most, "vote")} each."
        },
        covers = (if (tied) ahead else ranked).take(2).map { Cover.of(it.cover ?: trip.cover) },
        button = if (ranked.isEmpty()) "Find a place" else if (most == 0 || tied) "Vote" else "See the places", act = open, open = open,
    )
}

private fun thingsStop(app: AppViewModel, trip: Trip, open: () -> Unit): Stop {
    val things = app.visibleThings(trip)
    val wanted = things.count { it.votes.isNotEmpty() }
    return Stop(
        Icons.Rounded.ConfirmationNumber, trip.todoSet, "Things to do",
        when {
            !trip.placeSet -> "After you pick a place"
            wanted > 0 -> "${plural(wanted, "idea")} with someone in"
            things.isEmpty() -> "Find some for your dates."
            else -> "${plural(things.size, "idea")} for your dates. Tap the ones you'd join."
        },
        button = if (things.isEmpty()) "Find things to do" else "See the ideas", act = open, open = open,
    )
}

private fun costsStop(trip: Trip, sums: TripSums, me: Member, go: (String) -> () -> Unit): Stop {
    val icon = Icons.AutoMirrored.Rounded.ReceiptLong
    if (trip.costs.isEmpty()) return Stop(icon, false, "Add costs", "Nothing to split yet", button = "Add a cost", act = go("cost"), open = go("costs"))
    if (!trip.costsShared) return Stop(
        icon, false, "${money(trip.costs.sumOf { it.amountCents }, trip.currency)} so far",
        if (trip.peopleSet) "Not split with anyone yet" else "Split it when your friends join",
        button = "See the costs", act = go("costs"), open = go("costs"),
    )
    val mine = sums.balances.firstOrNull { it.memberId == me.id }?.cents ?: 0
    val count = sums.settlements.size
    return Stop(
        icon, trip.costsSet,
        if (trip.costsSet) "All settled up" else if (mine == 0L) "You're all square" else "${balanceWords(trip, mine)} ${money(mine.absolute(), trip.currency)}",
        if (trip.costsSet || count == 0) "Nobody owes anybody" else "${plural(count, "payment")} ${if (count == 1) "settles" else "settle"} it all",
        button = "Settle up", act = go("settle"), open = go("costs"),
    )
}

// Trail

private val MarkColumn = 46.dp

/** The stops in order on a straight line that ends at a flag. The first one left to do is opened up. It takes any number of stops. */
@Composable
private fun Trail(stops: List<Stop>) {
    val next = stops.indexOfFirst { !it.done }
    Column {
        stops.forEachIndexed { i, stop ->
            Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min), Arrangement.spacedBy(14.dp)) {
                Mark(stop, isNext = i == next, before = if (i == 0) Color.Transparent else if (stops[i - 1].done) palette.trail else palette.track)
                Box(Modifier.weight(1f).padding(vertical = 10.dp)) { if (i == next) NextStop(stop) else StopRow(stop) }
            }
        }
        val ready = next < 0
        Row(Modifier.padding(top = 4.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
            Box(Modifier.width(MarkColumn), Alignment.Center) { Icon(Icons.Rounded.Flag, null, Modifier.size(28.dp), palette.trail) }
            Text("Ready to go", style = RowTitle, color = if (ready) palette.ink else palette.muted)
        }
    }
}

/** The mark, with the line from the stop before and to the one after. It is orange once a stop is behind you. */
@Composable
private fun Mark(stop: Stop, isNext: Boolean, before: Color) {
    val (fill, words) = if (stop.done) palette.trail to palette.onTrail else if (isNext) palette.go to palette.onGo else palette.panel to palette.muted
    Column(Modifier.width(MarkColumn).fillMaxHeight(), Arrangement.spacedBy(4.dp), Alignment.CenterHorizontally) {
        Bar(before, if (isNext) Modifier.height(18.dp) else Modifier.weight(1f))
        Box(Modifier.size(if (isNext) MarkColumn else 38.dp).clip(CircleShape).background(fill), Alignment.Center) {
            Icon(if (stop.done) Icons.Rounded.Check else stop.icon, null, Modifier.size(if (isNext) 23.dp else 20.dp), words)
        }
        Bar(if (stop.done) palette.trail else palette.track, Modifier.weight(1f))
    }
}

@Composable
private fun Bar(color: Color, modifier: Modifier) = Spacer(modifier.width(4.dp).background(color))

@Composable
private fun StopRow(stop: Stop) {
    Row(
        Modifier.fillMaxWidth().clickable(onClick = stop.open).heightIn(min = 48.dp).semantics { if (stop.done) stateDescription = "Done" },
        Arrangement.spacedBy(12.dp), Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f)) {
            Text(stop.title, style = RowTitle)
            if (stop.note.isNotEmpty()) Text(stop.note.removeSuffix("."), style = Small.copy(fontSize = 15.sp))
        }
        StopExtra(stop)
        Icon(Icons.AutoMirrored.Rounded.KeyboardArrowRight, null, tint = palette.muted)
    }
}

@Composable
private fun NextStop(stop: Stop) = Panel {
    Column(Modifier.padding(16.dp), Arrangement.spacedBy(14.dp)) {
        Row(Modifier.fillMaxWidth().clickable(onClick = stop.open), Arrangement.spacedBy(12.dp)) {
            Column(Modifier.weight(1f), Arrangement.spacedBy(4.dp)) {
                Text(stop.title, style = Title)
                Text(stop.note, style = Small.copy(fontSize = 15.sp))
            }
            StopExtra(stop)
        }
        BigButton(stop.button, stop.act, icon = stop.buttonIcon)
    }
}

@Composable
private fun StopExtra(stop: Stop) {
    if (stop.people.isNotEmpty()) Avatars(stop.people, 32.dp, most = 5, ring = palette.sheet)
    if (stop.covers.isNotEmpty()) Row(horizontalArrangement = Arrangement.spacedBy((-14).dp)) {
        stop.covers.forEach { Box(Modifier.clip(RoundedCornerShape(14.dp)).background(palette.sheet).padding(2.dp)) { Thumb(it, 44.dp) } }
    }
}

// Wording and choices the pages share

fun organizerName(trip: Trip, userId: String?) = trip.organizer?.let { if (it.userId == userId) "You" else it.name } ?: "The organizer"

fun datesNote(trip: Trip, sums: TripSums, userId: String?): String {
    val who = organizerName(trip, userId)
    val best = sums.bestDates.firstOrNull()
    return when {
        trip.start != null -> "$who set the dates"
        best == null -> "Tap ${trip.nights + 1} days in a row that work for you"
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
