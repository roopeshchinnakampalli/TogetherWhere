package com.roopesh.togetherwhere.ui

import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.util.Log
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.automirrored.rounded.OpenInNew
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.ConfirmationNumber
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.net.toUri
import androidx.navigation.NavHostController
import com.roopesh.togetherwhere.AppViewModel
import com.roopesh.togetherwhere.data.Demo
import com.roopesh.togetherwhere.data.Member
import com.roopesh.togetherwhere.data.Place
import com.roopesh.togetherwhere.data.SearchKind
import com.roopesh.togetherwhere.data.Spot
import com.roopesh.togetherwhere.data.Trip
import com.roopesh.togetherwhere.data.answer
import com.roopesh.togetherwhere.data.lastSearch
import com.roopesh.togetherwhere.data.newestIdeas
import com.roopesh.togetherwhere.data.plural
import com.roopesh.togetherwhere.data.roughMoney
import io.github.jan.supabase.auth.providers.Google
import kotlin.math.min
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.delay

/** Opens Google Maps, or the browser, at a place. Its name works better than a dot in the middle of it. */
fun openMaps(context: Context, name: String, region: String?) {
    val query = Uri.encode(listOfNotNull(name, region).joinToString(", "))
    try {
        context.startActivity(Intent(Intent.ACTION_VIEW, "https://www.google.com/maps/search/?api=1&query=$query".toUri()))
    } catch (e: ActivityNotFoundException) {
        Log.w("Togetherwhere", "Nothing can open Maps", e)
    }
}

/** Google Maps with the way to a place */
fun openDirections(context: Context, to: String) = openPage(context, "https://www.google.com/maps/dir/?api=1&destination=${Uri.encode(to)}")

fun Place.pin(trip: Trip, size: Dp, lead: Boolean, number: Int? = null): MapPin? =
    if (lat == null || lon == null) null else MapPin(id, name, lat, lon, Cover.of(cover ?: trip.cover), number, size, lead)

@Composable
fun PlacesView(app: AppViewModel, nav: NavHostController, trip: Trip, me: Member) {
    val place = trip.place
    if (place != null) Picked(app, nav, trip, place, me) else Voting(app, nav, trip, me)
}

@Composable
private fun Picked(app: AppViewModel, nav: NavHostController, trip: Trip, place: Place, me: Member) {
    val context = LocalContext.current
    val friends = trip.friends(app.userId)
    val pins = remember(place, trip.cover) { listOfNotNull(place.pin(trip, 78.dp, lead = true)) }
    var reopening by remember { mutableStateOf(false) }
    MapPage(pins, near = 9.0, head = {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Column(Modifier.weight(1f)) {
                Text("${place.name} it is", style = Heading)
                place.region?.let { Text(it, style = Body) }
            }
            if (me.role == "organizer") SmallButton("Change", { reopening = true }, look = Look.Tint)
        }
    }) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            if (place.votes.isNotEmpty()) Avatars(place.votes.map { friends.of(it.memberId) }, 36.dp, ring = palette.sheet)
            Text(if (place.votes.isEmpty()) "${organizerName(trip, app.userId)} picked the place" else "${place.votes.size} of ${trip.people.size} voted for it", style = Body)
        }
        BigButton("Things to do", { nav.navigate("things/${trip.id}") }, icon = Icons.Rounded.ConfirmationNumber)
        BigButton("Open in Google Maps", { openMaps(context, place.name, place.region) }, look = Look.Tint, icon = Icons.AutoMirrored.Rounded.OpenInNew)
    }
    if (reopening) Confirm("Change the place?", "The vote opens again for everyone, with the votes it had.", "Go back to the vote", { reopening = false }, deletes = false) { app.setPlace(trip, null) }
}

@Composable
private fun Voting(app: AppViewModel, nav: NavHostController, trip: Trip, me: Member) {
    val iOrganize = me.role == "organizer"
    val ranked = visiblePlaces(app, trip).sortedByDescending { it.votes.size }
    val tied = ranked.size > 1 && ranked[0].votes.size == ranked[1].votes.size
    val lead = ranked.firstOrNull()?.takeIf { !tied && it.votes.isNotEmpty() }
    // The leader is drawn last, so it's on top
    val pins = remember(ranked, trip.cover) {
        ranked.reversed().mapNotNull { it.pin(trip, if (it == lead) 70.dp else 56.dp, it == lead, it.votes.size.takeIf { votes -> votes > 0 }) }
    }
    var choosing by remember { mutableStateOf(app.demoScreen == "pick") }
    val picks = if (iOrganize) "You pick the final place." else "${organizerName(trip, app.userId)} picks the final place."
    // Always in view for the one who decides, tie or not, so that nobody has to find it
    val foot: (@Composable () -> Unit)? = if (!iOrganize || ranked.isEmpty()) null else { {
        Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(8.dp), Alignment.CenterHorizontally) {
            Text("You're the organizer. Pick when the group has voted.", style = Small, textAlign = TextAlign.Center)
            BigButton("Pick the final place", { choosing = true })
        }
    } }
    MapPage(pins, zoom = 4.1, near = 7.0, foot = foot, head = {
        Column {
            Text("Where to?", Modifier.semantics { heading() }, style = Heading)
            Text(
                when {
                    ranked.isEmpty() -> "No places yet. Suggest the first one."
                    lead != null -> "${lead.name} is ahead. $picks"
                    tied && ranked[0].votes.isNotEmpty() -> "It's a tie. $picks"
                    else -> "Vote for every place you like. $picks"
                },
                style = Small.copy(fontSize = 15.sp),
            )
        }
    }) {
        if (!app.phoneSaysMinor) MatchCard(app, trip, me) { nav.openMatch(trip, SearchKind.Places, it) }
        ranked.forEach { place -> key(place.id) { PlaceRow(app, trip, place, me) } }
        if (ranked.isEmpty()) BigButton("Suggest a place", { nav.navigate("suggest/${trip.id}") })
    }
    if (choosing) PickSheet(trip, ranked, tied, { choosing = false }) { app.setPlace(trip, it) }
}

/** The places in the vote, most votes first, for the organizer to end the vote with one of them */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun PickSheet(trip: Trip, places: List<Place>, tied: Boolean, close: () -> Unit, pick: (Place) -> Unit) {
    ModalBottomSheet(close, containerColor = palette.sheet, contentColor = palette.ink) {
        Column(Modifier.verticalScroll(rememberScrollState()).navigationBarsPadding().padding(start = 20.dp, end = 20.dp, bottom = 20.dp)) {
            Text("Pick the final place", Modifier.semantics { heading() }, style = Title)
            Text("This ends the vote for everyone. You can change it later.", Modifier.padding(top = 2.dp, bottom = 6.dp), style = Small.copy(fontSize = 15.sp))
            places.forEachIndexed { i, place ->
                if (i > 0) HorizontalDivider(color = palette.line)
                Row(Modifier.heightIn(min = 72.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
                    Thumb(Cover.of(place.cover ?: trip.cover), 48.dp)
                    Column(Modifier.weight(1f)) {
                        Text(place.name, style = RowTitle, maxLines = 2, overflow = TextOverflow.Ellipsis)
                        val votes = if (place.votes.isEmpty()) "No votes yet" else plural(place.votes.size, "vote")
                        Text(if (tied && place.votes.isNotEmpty() && place.votes.size == places[0].votes.size) "$votes, tied" else votes, style = Small)
                    }
                    SmallButton("Pick", { pick(place); close() }, Modifier.semantics { contentDescription = "Pick ${place.name}" })
                }
            }
        }
    }
}

/** What goes with a place when it leaves the vote */
val Place.removeNote: String get() = if (votes.isEmpty()) "It leaves the vote for everyone." else "It leaves the vote for everyone, with its ${plural(votes.size, "vote")}."

private fun source(trip: Trip, place: Place, by: Friend): String = when {
    place.matched -> place.costCents?.let { "Matched, about ${roughMoney(it, trip.currency)} each" } ?: "From the matchmaker"
    by.isMe -> "Your suggestion"
    else -> "${by.name}'s suggestion"
}

@Composable
private fun PlaceRow(app: AppViewModel, trip: Trip, place: Place, me: Member) {
    val context = LocalContext.current
    val friends = trip.friends(app.userId)
    val iOrganize = me.role == "organizer"
    val voted = place.votes.any { it.memberId == me.id }
    val by = friends.of(place.suggestedBy)
    var menu by remember { mutableStateOf(false) }
    // Everyone sees these right away, so they are asked about first
    var picking by remember { mutableStateOf(false) }
    var removing by remember { mutableStateOf(false) }
    if (picking) Confirm("Go to ${place.name}?", "This ends the vote for everyone on the trip. You can change it later.", "Pick this place", { picking = false }, deletes = false) { app.setPlace(trip, place) }
    if (removing) Confirm("Remove ${place.name}?", place.removeNote, "Remove", { removing = false }) { app.deletePlace(trip, place) }
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(13.dp)) {
        Box(Modifier.weight(1f)) {
            Row(
                Modifier.fillMaxWidth().clip(RoundedCornerShape(17.dp)).clickable(onClickLabel = "Show more options") { menu = true },
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(13.dp),
            ) {
                Thumb(Cover.of(place.cover ?: trip.cover), 62.dp)
                Column(verticalArrangement = Arrangement.spacedBy(5.dp)) {
                    Text(place.name, style = RowTitle, maxLines = 2, overflow = TextOverflow.Ellipsis)
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        if (place.votes.isNotEmpty()) Avatars(place.votes.map { friends.of(it.memberId) }, 24.dp, most = 4, ring = palette.sheet)
                        Text(if (place.votes.isNotEmpty()) plural(place.votes.size, "vote") else source(trip, place, by), style = Small)
                    }
                }
            }
            DropdownMenu(menu, { menu = false }) {
                DropdownMenuItem({ Text("Open in Google Maps") }, { menu = false; openMaps(context, place.name, place.region) })
                if (iOrganize) DropdownMenuItem({ Text("Make this the place") }, { menu = false; picking = true })
                if (iOrganize || by.isMe) DropdownMenuItem({ Text("Remove suggestion", color = palette.danger) }, { menu = false; removing = true })
            }
        }
        SmallButton(
            if (voted) "Voted" else "Vote", { app.toggleVote(trip, place, me) },
            Modifier.semantics { contentDescription = if (voted) "Remove your vote for ${place.name}" else "Vote for ${place.name}" },
            look = if (voted) Look.Hot else Look.Tint,
        )
    }
}

/** Places many groups go to, to tap when nothing comes to mind. A tap looks the name up like typing it would. */
private val starters = listOf(
    Triple("Cape May", "New Jersey", Cover.Beach), Triple("Asheville", "North Carolina", Cover.Mountains), Triple("Lake Placid", "New York", Cover.Lake),
    Triple("Nashville", "Tennessee", Cover.City), Triple("Sedona", "Arizona", Cover.Desert), Triple("Key West", "Florida", Cover.Island),
)

/** Finds a place for the vote: ideas and a search first, then a look at the place before it's suggested. */
@Composable
fun SuggestScreen(app: AppViewModel, nav: NavHostController, trip: Trip) {
    val box = remember { FocusRequester() }
    val demo = app.demoScreen
    var query by rememberSaveable { mutableStateOf(if (demo == "suggest" || demo == "suggested") "Cape M" else "") }
    var found by remember { mutableStateOf<List<Spot>>(emptyList()) }
    var chosen by remember { mutableStateOf(if (demo == "suggested") Demo.spots[0] else null) }
    var problem by remember { mutableStateOf<String?>(null) }
    var searched by remember { mutableStateOf("") }
    val clean = query.trim()

    LaunchedEffect(Unit) { if (demo == null) box.requestFocus() }
    ClearsWordNote(app, query)
    LaunchedEffect(clean) {
        if (clean.length < 2) {
            found = emptyList()
            problem = null
            return@LaunchedEffect
        }
        delay(250)   // wait for a pause in the typing
        try {
            found = app.searchSpots(clean)
            problem = null
            searched = clean
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            found = emptyList()
            problem = app.explain(e)
        }
    }

    chosen?.let { spot ->
        BackHandler { chosen = null }
        SpotPage(spot, { chosen = null }) { app.addPlace(trip, spot); nav.popBackStack() }
        return
    }
    BarPage("Suggest a place", { nav.popBackStack() }, close = true) {
        Field(
            query, { query = it.take(60) }, "Search for a place", "City, park, beach, region", KeyboardCapitalization.Words, focus = box,
            start = { Icon(Icons.Rounded.Search, null, tint = palette.muted) },
            end = if (query.isEmpty()) null else { { IconButton({ query = ""; box.requestFocus() }) { Icon(Icons.Rounded.Close, "Clear", tint = palette.muted) } } },
        )
        if (clean.length > 1) Column {
            found.forEach { spot ->
                Row(Modifier.fillMaxWidth().clickable { chosen = spot }.heightIn(min = 68.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
                    Thumb(Cover.of(spot.cover), 48.dp)
                    Column(Modifier.weight(1f)) {
                        Text(typed(spot.name, clean), style = RowTitle, fontWeight = FontWeight.Normal)
                        if (spot.region.isNotEmpty()) Text(spot.region, style = Small)
                    }
                    Icon(Icons.AutoMirrored.Rounded.KeyboardArrowRight, null, tint = palette.muted)
                }
                HorizontalDivider(color = palette.line)
            }
            problem?.let { Text(it, Modifier.padding(vertical = 14.dp), style = Small.copy(fontSize = 15.sp)) }
            // Any name can win the vote. Only a place from the list can be shown on the map.
            Text(
                (if (found.isEmpty() && searched == clean) "Add" else "Not listed? Add") + " \u201C$clean\u201D as typed",
                Modifier.fillMaxWidth().clickable(enabled = !app.busy) { app.addPlace(trip, clean) { nav.popBackStack() } }.padding(vertical = 16.dp),
                fontSize = 16.sp, fontWeight = FontWeight.SemiBold, color = palette.onTint,
            )
            if (app.wordRefused) WordNote()
        } else {
            GroupTitle("Ideas to start with")
            Row(Modifier.horizontalScroll(rememberScrollState()), Arrangement.spacedBy(12.dp)) {
                starters.forEach { (name, region, cover) ->
                    Column(Modifier.width(136.dp).clickable(onClickLabel = "Look it up") { query = name }) {
                        Picture(cover, Modifier.fillMaxWidth().height(112.dp).clip(RoundedCornerShape(20.dp)))
                        Text(name, Modifier.padding(top = 6.dp), fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
                        Text(region, style = Small)
                    }
                }
            }
            val me = trip.me(app.userId)
            if (me != null && !matchStatus(app, trip).paused && !app.phoneSaysMinor) Panel(Modifier.padding(top = 10.dp)) {
                GroupRow(
                    "Can't think of one?", notes = listOf("Let the matchmaker find places for you all"),
                    start = { Box(Modifier.size(40.dp).clip(CircleShape).background(palette.go), Alignment.Center) { Icon(Icons.Rounded.AutoAwesome, null, Modifier.size(22.dp), palette.onGo) } },
                    end = { Icon(Icons.AutoMirrored.Rounded.KeyboardArrowRight, null, tint = palette.muted) },
                ) {
                    nav.popBackStack()
                    nav.openMatch(trip, SearchKind.Places, when {
                        trip.lastSearch(SearchKind.Places)?.isRunning() == true -> MatchStep.Searching
                        trip.newestIdeas.isNotEmpty() -> MatchStep.Matches
                        trip.answer(me.id) == null -> MatchStep.Answer
                        else -> MatchStep.Group
                    })
                }
            }
        }
    }
}

/** The name, with the letters that were typed in bold */
private fun typed(name: String, start: String) = buildAnnotatedString {
    val bold = if (name.startsWith(start, ignoreCase = true)) start.length else 0
    withStyle(SpanStyle(fontWeight = FontWeight.Bold)) { append(name.take(bold)) }
    append(name.drop(bold))
}

/** One place from the search: what it looks like, where it is, and the button that puts it in the vote */
@Composable
private fun SpotPage(spot: Spot, back: () -> Unit, suggest: () -> Unit) {
    val context = LocalContext.current
    BarPage("", back, foot = { BigButton("Suggest ${spot.name}", suggest) }) {
        Picture(Cover.of(spot.cover), Modifier.fillMaxWidth().height(210.dp).clip(RoundedCornerShape(26.dp)))
        Column(Modifier.padding(top = 6.dp, bottom = 6.dp)) {
            Text(spot.name, Modifier.semantics { heading() }, style = Heading)
            if (spot.region.isNotEmpty()) Text(spot.region, style = Body)
        }
        // Where it is. A picture to look at: moving around is what Maps is for.
        Box(Modifier.fillMaxWidth().height(220.dp).clip(RoundedCornerShape(26.dp))) {
            WorldMap(remember(spot) { listOf(MapPin("${spot.id}", spot.name, spot.lat, spot.lon, Cover.of(spot.cover), size = 48.dp, lead = true)) }, Modifier.fillMaxSize().clearAndSetSemantics {}, zoom = 5.4, near = 6.5)
            Box(Modifier.fillMaxSize().pointerInput(Unit) {})
            Surface({ openMaps(context, spot.name, spot.region.ifEmpty { null }) }, Modifier.align(Alignment.BottomEnd).padding(10.dp), shape = CircleShape, color = palette.sheet, contentColor = palette.onTint) {
                Text("Open in Google Maps", Modifier.padding(horizontal = 14.dp, vertical = 12.dp), fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
            }
        }
        GroupNote("Everyone in the trip can vote on it.")
    }
}
