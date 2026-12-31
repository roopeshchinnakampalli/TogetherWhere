package com.roopesh.togetherwhere.ui

import com.roopesh.togetherwhere.data.plural
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Directions
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.FavoriteBorder
import androidx.compose.material.icons.rounded.Place as PlaceIcon
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.navigation.NavHostController
import com.roopesh.togetherwhere.AppViewModel
import com.roopesh.togetherwhere.addActivity
import com.roopesh.togetherwhere.data.Activity
import com.roopesh.togetherwhere.data.BookingKind
import com.roopesh.togetherwhere.data.IdeaSpot
import com.roopesh.togetherwhere.data.Member
import com.roopesh.togetherwhere.data.PlaceFinder
import com.roopesh.togetherwhere.data.SearchKind
import com.roopesh.togetherwhere.data.Trip
import com.roopesh.togetherwhere.data.answer
import com.roopesh.togetherwhere.data.lastSearch
import com.roopesh.togetherwhere.data.nameList
import com.roopesh.togetherwhere.data.spotKey
import com.roopesh.togetherwhere.deleteActivity
import com.roopesh.togetherwhere.reportSuggestion
import com.roopesh.togetherwhere.shown
import com.roopesh.togetherwhere.startSearch
import com.roopesh.togetherwhere.toggleJoined
import com.roopesh.togetherwhere.visibleThings
import kotlinx.serialization.json.add

/** Things to do at the place that was picked: on a map, with a card that lists them or shows the one that was tapped */
@Composable
fun ThingsView(app: AppViewModel, nav: NavHostController, trip: Trip, me: Member) {
    val place = trip.place
    if (place == null) {
        Box(Modifier.fillMaxSize()) {
            PanelPage(spots = spots(app, trip)) {
                Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text("Things to do", style = Heading)
                    Text("Pick a place first, then find things to do there.", style = Body)
                }
                BigButton("Pick a place", { nav.navigate("place/${trip.id}") })
            }
            TopButtons { RoundButton(Icons.AutoMirrored.Rounded.ArrowBack, "Back", { nav.popBackStack() }) }
        }
        return
    }
    val context = LocalContext.current
    val friends = trip.friends(app.userId)
    val things = app.visibleThings(trip)
    var open by rememberSaveable { mutableStateOf(if (app.demoScreen == "idea") things.first().id else null) }
    val thing = things.firstOrNull { it.id == open }
    var adding by remember { mutableStateOf(false) }
    // What was typed is there again the next time, if the server didn't take it
    var own by rememberSaveable { mutableStateOf("") }
    val stay = app.shown(trip, trip.bookings).firstOrNull { it.kind == BookingKind.Stay && it.spotKey != null }
    val streets = hasStreets()
    LaunchedEffect(things.map { it.id }, stay?.spotKey, streets) {
        if (app.demoScreen != null) return@LaunchedEffect PlaceFinder.useSamples()
        // Our own map has no streets to show them on
        if (!streets) return@LaunchedEffect
        stay?.spotKey?.let { PlaceFinder.find(context, it, stay.address.orEmpty(), place) }
        // The ideas that AI suggested. Own ideas have no town, and no pin.
        things.filter { it.town.isNotEmpty() }.take(12).forEach { idea ->
            PlaceFinder.find(context, "idea:${idea.id}", listOfNotNull(IdeaSpot.place(idea.name), idea.town, place.region).filter { it.isNotEmpty() }.joinToString(), place, within = 80) {
                IdeaSpot.matches(idea.name, it, idea.town)
            }
        }
    }
    val pins = if (!streets) emptyList() else things.mapNotNull { idea ->
        PlaceFinder.spots["idea:${idea.id}"]?.let {
            MapPin(idea.id, idea.name, it.lat, it.lon, Cover.of(idea.cover), idea.votes.size.takeIf { votes -> votes > 0 }, if (idea.id == open) 66.dp else 48.dp, idea.votes.any { vote -> vote.memberId == me.id })
        }
    } + listOfNotNull(stay?.spotKey?.let(PlaceFinder.spots::get)?.let { MapPin("stay", stay.name, it.lat, it.lon, null, size = 44.dp, named = true, icons = listOf(stay.kind.icon)) })
    BackHandler(thing != null) { open = null }
    Box(Modifier.fillMaxSize()) {
        MapPage(
            pins.ifEmpty { listOfNotNull(place.pin(trip, 70.dp, lead = true)) }, near = if (pins.isEmpty()) 9.0 else 12.0, focus = open, tap = { id -> if (things.any { it.id == id }) open = id },
            head = {
                if (thing != null) ClosableHead(thing.name, listOf(thing.town, thing.summary(friends)).filter { it.isNotEmpty() }.joinToString(". ")) { open = null }
                else Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text("Things to do", Modifier.semantics { heading() }, style = Heading)
                    Text(if (pins.isEmpty() || things.isEmpty()) "In ${place.name}." else "In ${place.name}. Orange pins are the ones you're in for.", style = Body)
                }
            },
        ) { if (thing != null) ThingDetail(app, trip, thing, me) { open = null } else ThingsToDo(app, nav, trip, me, things, { adding = true }) { open = it } }
        TopButtons {
            RoundButton(Icons.AutoMirrored.Rounded.ArrowBack, "Back", { if (thing != null) open = null else nav.popBackStack() })
            Gap()
            if (thing == null) RoundButton(Icons.Rounded.Add, "Add your own idea", { adding = true })
        }
    }
    if (adding) AlertDialog(
        onDismissRequest = { adding = false },
        title = { Text("Add your own idea") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
                Text("Everyone on the trip sees it and can say they're in.")
                BoxField(own, { own = it.take(60) }, "Your idea", "Sunset picnic")
            }
        },
        confirmButton = {
            TextButton({
                val typed = own.trim()
                own = ""
                adding = false
                app.addActivity(trip, typed) { if (own.isEmpty()) own = typed; app.notice = AppViewModel.BLOCKED_WORD }
            }, enabled = own.isNotBlank()) { Text("Add") }
        },
        dismissButton = { TextButton({ adding = false }) { Text("Cancel") } },
    )
}

/** The top of a card that shows one thing, with a button back to the list */
@Composable
fun ClosableHead(title: String, note: String, close: () -> Unit) = Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
    Column(Modifier.weight(1f), Arrangement.spacedBy(2.dp)) {
        Text(title, Modifier.semantics { heading() }, style = Title.copy(fontSize = 23.sp, lineHeight = 28.sp))
        Text(note, style = Body)
    }
    Surface(close, Modifier.size(44.dp), shape = CircleShape, color = palette.field, contentColor = palette.muted) { Box(contentAlignment = Alignment.Center) { Icon(Icons.Rounded.Close, "Close") } }
}

@Composable
private fun ThingsToDo(app: AppViewModel, nav: NavHostController, trip: Trip, me: Member, things: List<Activity>, add: () -> Unit, open: (String) -> Unit) {
    val status = matchStatus(app, trip)
    val running = trip.lastSearch(SearchKind.Activities)?.isRunning() == true
    val canFind = !app.phoneSaysMinor && (running || (status.activitiesLeft > 0 && !status.paused))
    val find = {
        when {
            running -> nav.openMatch(trip, SearchKind.Activities, MatchStep.Searching)
            trip.answer(me.id) == null -> nav.openMatch(trip, SearchKind.Activities, MatchStep.Answer)
            !app.isAdult -> nav.openMatch(trip, SearchKind.Activities, MatchStep.Consent)
            else -> app.startSearch(trip, SearchKind.Activities) { nav.openMatch(trip, SearchKind.Activities, MatchStep.Searching, it) }
        }
    }
    if (things.isEmpty()) {
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text("What will you do there?", style = Title)
            Text(
                when {
                    running -> "Claude is looking for things that suit you all."
                    canFind -> "AI suggests things that fit your moods and are open on your dates. Everyone taps the ones they'd join."
                    status.paused -> "AI suggestions are taking a break. You can still add your own ideas."
                    else -> "Add your own ideas, and everyone taps the ones they'd join."
                },
                style = Small.copy(fontSize = 15.sp),
            )
        }
        if (canFind) BigButton(if (running) "Watch" else "Find things to do", find, busy = app.busy)
        BigButton("Add your own idea", add, look = Look.Tint, icon = Icons.Rounded.Add)
        return
    }
    things.forEach { thing -> key(thing.id) { ThingRow(app, trip, thing, me) { open(thing.id) } } }
    if (canFind) BigButton(if (running) "Claude is looking" else "Find more ideas", find, look = Look.Tint, busy = app.busy)
    if (things.any { it.addedBy == null }) Text(
        (if (status.paused) "" else "${plural(status.activitiesLeft, "search", "searches")} left for this place. ") + "Some ideas are suggested by AI, so check times and prices before you go.",
        style = Small,
    )
}

/** "2 to 3 hours, $25 each", or whose idea it was */
private fun Activity.summary(friends: Map<String, Friend>): String {
    if (addedBy != null) return friends.of(addedBy).let { if (it.isMe) "Your idea" else "${it.name}'s idea" }
    return listOf(duration, price.replaceFirstChar { it.lowercase() }).filter { it.isNotEmpty() }.joinToString(", ")
}

@Composable
private fun ThingRow(app: AppViewModel, trip: Trip, thing: Activity, me: Member, show: () -> Unit) {
    val friends = trip.friends(app.userId)
    val joined = thing.votes.any { it.memberId == me.id }
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Row(
            Modifier.weight(1f).clip(RoundedCornerShape(18.dp)).clickable(onClickLabel = "Show more about it", onClick = show),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(13.dp),
        ) {
            Thumb(Cover.of(thing.cover), 66.dp)
            Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Text(thing.name, style = RowTitle, maxLines = 2, overflow = TextOverflow.Ellipsis)
                Text(thing.summary(friends), style = Small)
                if (thing.town.isNotEmpty()) Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(3.dp)) {
                    Icon(Icons.Rounded.PlaceIcon, null, Modifier.size(15.dp), palette.muted)
                    Text(thing.town, style = Small)
                }
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    if (thing.votes.isNotEmpty()) Avatars(thing.votes.map { friends.of(it.memberId) }, 24.dp, most = 4, ring = palette.sheet)
                    Text(if (thing.votes.isEmpty()) "Nobody in yet" else "${thing.votes.size} in", style = Small, fontWeight = FontWeight.SemiBold)
                }
            }
        }
        Surface(
            { app.toggleJoined(trip, thing, me) }, Modifier.size(48.dp), shape = CircleShape,
            color = if (joined) palette.hot else palette.tint, contentColor = if (joined) palette.onHot else palette.onTint,
        ) {
            Box(contentAlignment = Alignment.Center) {
                Icon(if (joined) Icons.Rounded.Favorite else Icons.Rounded.FavoriteBorder, if (joined) "You're in for ${thing.name}" else "Say you're in for ${thing.name}")
            }
        }
    }
}

/** One idea up close */
@Composable
private fun ThingDetail(app: AppViewModel, trip: Trip, thing: Activity, me: Member, close: () -> Unit) {
    val context = LocalContext.current
    val friends = trip.friends(app.userId)
    val joined = thing.votes.any { it.memberId == me.id }
    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        BigButton(
            if (joined) "You're in" else "I'm in", { app.toggleJoined(trip, thing, me) }, Modifier.weight(1f),
            look = if (joined) Look.Hot else Look.Go, icon = if (joined) Icons.Rounded.Favorite else Icons.Rounded.FavoriteBorder,
        )
        BigButton("Directions", {
            openDirections(context, listOfNotNull(IdeaSpot.place(thing.name), thing.town.ifEmpty { trip.place?.name }, trip.place?.region).joinToString())
        }, Modifier.weight(1f), look = Look.Tint, icon = Icons.Rounded.Directions)
    }
    Text("Directions open in Google Maps.", Modifier.offset(y = (-10).dp), style = Small)
    if (thing.votes.isNotEmpty()) People(thing.votes.map { friends.of(it.memberId) }, "In so far:")
    if (thing.why.isNotEmpty()) Text(thing.why, style = Body, color = palette.ink)
    if (thing.onDates.isNotEmpty()) Panel {
        Column(Modifier.padding(18.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text("On your dates", style = RowTitle)
            Text(thing.onDates, style = Body)
        }
    }
    if (thing.fits.isNotEmpty()) People(thing.fits.map(friends::of), "A good fit for")
    Row(verticalAlignment = Alignment.CenterVertically) {
        thing.website?.let { link -> LinkButton("Website", palette.onTint) { openPage(context, link) } }
        Spacer(Modifier.weight(1f))
        if (thing.addedBy == null) LinkButton("Report", palette.muted) { close(); app.reportSuggestion(thing.id) }
        if (thing.addedBy == me.id || me.role == "organizer") LinkButton("Remove", palette.danger) { close(); app.deleteActivity(trip, thing) }
    }
    if (thing.addedBy == null) Text("Suggested by AI. Check times and prices before you go.", style = Small)
}

@Composable
private fun People(friends: List<Friend>, words: String) = Row(Modifier.semantics(mergeDescendants = true) {}, Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
    Avatars(friends, 32.dp, Modifier.clearAndSetSemantics {}, ring = palette.sheet)
    Text("$words ${nameList(friends.map { it.name })}", style = Small.copy(fontSize = 15.sp))
}

@Composable
private fun LinkButton(text: String, color: Color, onClick: () -> Unit) {
    TextButton(onClick) { Text(text, color = color, fontSize = 15.sp, fontWeight = FontWeight.SemiBold) }
}
