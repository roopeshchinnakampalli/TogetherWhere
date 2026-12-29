package com.roopesh.togetherwhere.ui

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.util.Log
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.automirrored.rounded.OpenInNew
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.ConfirmationNumber
import androidx.compose.material.icons.rounded.Place as PlaceIcon
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextOverflow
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
import com.roopesh.togetherwhere.data.plural
import com.roopesh.togetherwhere.data.roughMoney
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
    MapPage(pins, head = {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Column(Modifier.weight(1f)) {
                Text("${place.name} it is", style = Heading)
                place.region?.let { Text(it, style = Body) }
            }
            if (me.role == "organizer") SmallButton("Change", { app.setPlace(trip, null) }, look = Look.Tint)
        }
    }) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            if (place.votes.isNotEmpty()) Avatars(place.votes.map { friends.of(it.memberId) }, 36.dp, ring = palette.sheet)
            Text(if (place.votes.isEmpty()) "${organizerName(trip, app.userId)} picked the place" else "${place.votes.size} of ${trip.people.size} voted for it", style = Body)
        }
        BigButton("Things to do", { nav.navigate("things/${trip.id}") }, icon = Icons.Rounded.ConfirmationNumber)
        BigButton("Open in Google Maps", { openMaps(context, place.name, place.region) }, look = Look.Tint, icon = Icons.AutoMirrored.Rounded.OpenInNew)
    }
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
    MapPage(pins, zoom = 4.1, head = {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Column(Modifier.weight(1f)) {
                Text("Where to?", style = Heading)
                Text(
                    when {
                        ranked.isEmpty() -> "No places yet. Suggest the first one."
                        lead != null -> "${lead.name} is ahead" + if (iOrganize) "" else ". ${organizerName(trip, app.userId)} picks the final place."
                        tied && ranked[0].votes.isNotEmpty() -> "It's a tie. Vote for every place you like."
                        else -> "Vote for every place you like."
                    },
                    style = Small.copy(fontSize = 15.sp),
                )
            }
            if (iOrganize && lead != null) SmallButton(if (lead.name.length > 12) "Pick this" else "Pick ${lead.name}", { app.setPlace(trip, lead) })
        }
    }) {
        MatchCard(app, trip, me) { nav.openMatch(trip, SearchKind.Places, it) }
        ranked.forEach { place -> key(place.id) { PlaceRow(app, trip, place, me) } }
        if (ranked.isEmpty()) BigButton("Suggest a place", { nav.navigate("suggest/${trip.id}") })
    }
}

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
                if (iOrganize) DropdownMenuItem({ Text("Make this the place") }, { menu = false; app.setPlace(trip, place) })
                if (iOrganize || by.isMe) DropdownMenuItem({ Text("Remove suggestion", color = palette.danger) }, { menu = false; app.deletePlace(trip, place) })
            }
        }
        SmallButton(
            if (voted) "Voted" else "Vote", { app.toggleVote(trip, place, me) },
            Modifier.semantics { contentDescription = if (voted) "Remove your vote for ${place.name}" else "Vote for ${place.name}" },
            look = if (voted) Look.Hot else Look.Tint,
        )
    }
}

/** Finds a place and shows where it is before it joins the vote. */
@Composable
fun SuggestScreen(app: AppViewModel, nav: NavHostController, trip: Trip) {
    val context = LocalContext.current
    val focus = LocalFocusManager.current
    val box = remember { FocusRequester() }
    val isDemo = app.demoScreen == "suggest"
    var query by rememberSaveable { mutableStateOf(if (isDemo) "Cape M" else "") }
    var found by remember { mutableStateOf<List<Spot>>(emptyList()) }
    var chosen by remember { mutableStateOf(if (isDemo) Demo.spots[0] else null) }
    var problem by remember { mutableStateOf<String?>(null) }
    var searched by remember { mutableStateOf("") }
    var typing by remember { mutableStateOf(false) }
    val clean = query.trim()
    val spot = chosen

    LaunchedEffect(Unit) { if (!isDemo) box.requestFocus() }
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

    val pins = remember(spot) { listOfNotNull(spot?.let { MapPin("${it.id}", it.name, it.lat, it.lon, Cover.of(it.cover), size = 62.dp, lead = true) }) }
    var covered by remember { mutableStateOf(0.dp) }
    val density = LocalDensity.current
    Box(Modifier.fillMaxSize().imePadding()) {
        WorldMap(pins, Modifier.fillMaxSize(), top = 120.dp, bottom = if (spot == null) 0.dp else covered, zoom = 5.4)
        if (spot != null && !typing) Surface(
            Modifier.align(Alignment.BottomCenter).fillMaxWidth().onSizeChanged { covered = with(density) { it.height.toDp() } },
            shape = SheetShape, color = palette.sheet, contentColor = palette.ink, shadowElevation = 16.dp,
        ) {
            Column(Modifier.navigationBarsPadding().padding(start = 20.dp, end = 20.dp, top = 24.dp, bottom = 16.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Column(Modifier.weight(1f)) {
                        Text(spot.name, style = Heading)
                        if (spot.region.isNotEmpty()) Text(spot.region, style = Small.copy(fontSize = 15.sp))
                    }
                    SmallButton("Google Maps", { openMaps(context, spot.name, spot.region.ifEmpty { null }) }, look = Look.Tint)
                }
                BigButton("Suggest ${spot.name}", { app.addPlace(trip, spot.name, spot); nav.popBackStack() })
            }
        }
        Column(Modifier.statusBarsPadding().padding(horizontal = 16.dp, vertical = 8.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                RoundButton(Icons.AutoMirrored.Rounded.ArrowBack, "Back to places", { nav.popBackStack() })
                Surface(Modifier.weight(1f).height(48.dp), shape = RoundedCornerShape(24.dp), color = palette.card, contentColor = palette.ink, shadowElevation = 4.dp) {
                    Row(Modifier.padding(start = 16.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(9.dp)) {
                        Icon(Icons.Rounded.Search, null)
                        BasicTextField(
                            query, { query = it.take(60) },
                            Modifier.weight(1f).focusRequester(box).onFocusChanged { typing = it.isFocused }.semantics { contentDescription = "Suggest a place" },
                            singleLine = true,
                            textStyle = RowTitle.copy(fontWeight = FontWeight.Medium),
                            cursorBrush = SolidColor(palette.go),
                            keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Words, autoCorrectEnabled = false, imeAction = ImeAction.Search),
                            decorationBox = { field ->
                                Box(contentAlignment = Alignment.CenterStart) {
                                    if (query.isEmpty()) Text("Suggest a place", style = RowTitle, fontWeight = FontWeight.Medium, color = palette.muted)
                                    field()
                                }
                            },
                        )
                        if (query.isNotEmpty()) IconButton({ query = ""; box.requestFocus() }) { Icon(Icons.Rounded.Close, "Clear", tint = palette.muted) }
                    }
                }
            }
            if (clean.isNotEmpty() && (spot == null || typing)) Surface(Modifier.fillMaxWidth(), shape = RoundedCornerShape(24.dp), color = palette.card, contentColor = palette.ink, shadowElevation = 6.dp) {
                Column(Modifier.verticalScroll(rememberScrollState()).padding(8.dp)) {
                    found.forEach { option ->
                        val on = option == spot
                        Row(
                            Modifier.fillMaxWidth().clip(RoundedCornerShape(18.dp)).background(if (on) palette.tint else Color.Transparent)
                                .clickable { chosen = option; focus.clearFocus() }.heightIn(min = 56.dp).padding(horizontal = 14.dp),
                            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(13.dp),
                        ) {
                            Icon(Icons.Rounded.PlaceIcon, null, tint = if (on) palette.trail else palette.muted)
                            Column {
                                Text(option.name, style = RowTitle)
                                if (option.region.isNotEmpty()) Text(option.region, style = Small)
                            }
                        }
                    }
                    problem?.let { Text(it, Modifier.padding(14.dp), style = Small) }
                    // Any name can win the vote. Only a place from the list can be shown on the map.
                    Text(
                        (if (found.isEmpty() && searched == clean) "Add" else "Not listed? Add") + " \u201C$clean\u201D without a pin",
                        Modifier.fillMaxWidth().clip(RoundedCornerShape(18.dp)).clickable { app.addPlace(trip, clean); nav.popBackStack() }.padding(horizontal = 14.dp, vertical = 14.dp),
                        fontSize = 16.sp, fontWeight = FontWeight.SemiBold, color = palette.onTint,
                    )
                }
            }
        }
    }
}
