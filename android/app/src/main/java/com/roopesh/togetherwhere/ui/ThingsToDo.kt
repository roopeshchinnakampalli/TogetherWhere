package com.roopesh.togetherwhere.ui

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.util.Log
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.FavoriteBorder
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.net.toUri
import androidx.navigation.NavHostController
import com.roopesh.togetherwhere.AppViewModel
import com.roopesh.togetherwhere.addActivity
import com.roopesh.togetherwhere.data.Activity
import com.roopesh.togetherwhere.data.Member
import com.roopesh.togetherwhere.data.SearchKind
import com.roopesh.togetherwhere.data.Trip
import com.roopesh.togetherwhere.data.answer
import com.roopesh.togetherwhere.data.lastSearch
import com.roopesh.togetherwhere.data.nameList
import com.roopesh.togetherwhere.data.plural
import com.roopesh.togetherwhere.deleteActivity
import com.roopesh.togetherwhere.reportSuggestion
import com.roopesh.togetherwhere.startSearch
import com.roopesh.togetherwhere.toggleJoined
import com.roopesh.togetherwhere.visibleThings

private fun openPage(context: Context, link: String) {
    try {
        context.startActivity(Intent(Intent.ACTION_VIEW, link.toUri()))
    } catch (e: ActivityNotFoundException) {
        Log.w("Togetherwhere", "Nothing can open a web page", e)
    }
}

/** Things to do at the place that was picked */
@Composable
fun ThingsView(app: AppViewModel, nav: NavHostController, trip: Trip, me: Member) = PanelPage {
    val place = trip.place
    Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Text("Things to do", style = Heading)
        Text(if (place == null) "Pick a place first, then find things to do there." else "In ${place.name}. Tap the heart on anything you'd join.", style = Body)
    }
    if (place == null) BigButton("Pick a place", { nav.navigate("place/${trip.id}") }) else ThingsToDo(app, nav, trip, me)
}

@Composable
private fun ThingsToDo(app: AppViewModel, nav: NavHostController, trip: Trip, me: Member) {
    val things = app.visibleThings(trip)
    val status = matchStatus(app, trip)
    val running = trip.lastSearch(SearchKind.Activities)?.isRunning() == true
    val canFind = running || (status.activitiesLeft > 0 && !status.paused)
    var own by rememberSaveable { mutableStateOf("") }
    var open by rememberSaveable { mutableStateOf(if (app.demoScreen == "idea") things.first().id else null) }
    val find = {
        when {
            running -> nav.openMatch(trip, SearchKind.Activities, MatchStep.Searching)
            trip.answer(me.id) == null -> nav.openMatch(trip, SearchKind.Activities, MatchStep.Answer)
            else -> app.startSearch(trip, SearchKind.Activities) { nav.openMatch(trip, SearchKind.Activities, MatchStep.Searching, it) }
        }
    }

    if (things.isEmpty()) Panel {
        Column(Modifier.padding(18.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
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
        }
    }
    things.forEach { thing -> key(thing.id) { ThingRow(app, trip, thing, me) { open = thing.id } } }
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Box(Modifier.weight(1f)) { Field(own, { own = it.take(60) }, "Add your own idea", "Add your own idea") }
        RoundButton(Icons.Rounded.Add, "Add this idea", { if (own.isNotBlank()) { app.addActivity(trip, own.trim()); own = "" } })
    }
    if (things.isNotEmpty() && canFind) BigButton(if (running) "Claude is looking" else "Find more ideas", find, look = Look.Tint, busy = app.busy)
    if (things.any { it.addedBy == null }) Text(
        (if (status.paused) "" else "${plural(status.activitiesLeft, "search", "searches")} left for this place. ") + "Some ideas are suggested by AI, so check times and prices before you go.",
        style = Small,
    )
    things.firstOrNull { it.id == open }?.let { ThingSheet(app, trip, it, me) { open = null } }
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
                if (thing.town.isNotEmpty()) Text(thing.town, style = Small)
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
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun ThingSheet(app: AppViewModel, trip: Trip, thing: Activity, me: Member, close: () -> Unit) {
    val context = LocalContext.current
    val friends = trip.friends(app.userId)
    val joined = thing.votes.any { it.memberId == me.id }
    ModalBottomSheet(close, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true), containerColor = palette.sheet, contentColor = palette.ink) {
        Column(Modifier.verticalScroll(rememberScrollState()).navigationBarsPadding().padding(start = 20.dp, end = 20.dp, bottom = 20.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
            Picture(Cover.of(thing.cover), Modifier.fillMaxWidth().height(170.dp).clip(RoundedCornerShape(24.dp)))
            Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Text(thing.name, style = Heading.copy(fontSize = 26.sp, lineHeight = 31.sp))
                Text(listOf(thing.town, thing.summary(friends)).filter { it.isNotEmpty() }.joinToString(". "), style = Body)
            }
            if (thing.why.isNotEmpty()) Text(thing.why, style = Body, color = palette.ink)
            if (thing.onDates.isNotEmpty()) Panel {
                Column(Modifier.padding(18.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text("On your dates", style = RowTitle)
                    Text(thing.onDates, style = Body)
                }
            }
            if (thing.fits.isNotEmpty()) Row(Modifier.semantics(mergeDescendants = true) {}, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Avatars(thing.fits.map(friends::of), 32.dp, ring = palette.sheet)
                Text("A good fit for ${nameList(thing.fits.map { friends.of(it).name })}", style = Small.copy(fontSize = 15.sp))
            }
            BigButton(
                if (joined) "You're in" else "I'm in", { app.toggleJoined(trip, thing, me) },
                look = if (joined) Look.Hot else Look.Go, icon = if (joined) Icons.Rounded.Favorite else Icons.Rounded.FavoriteBorder,
            )
            Row(verticalAlignment = Alignment.CenterVertically) {
                LinkButton("Maps", palette.onTint, "Open in Google Maps") { openMaps(context, thing.name, listOfNotNull(thing.town.ifEmpty { trip.place?.name }, trip.place?.region).joinToString(", ")) }
                thing.website?.let { link -> LinkButton("Website", palette.onTint) { openPage(context, link) } }
                Spacer(Modifier.weight(1f))
                if (thing.addedBy == null) LinkButton("Report", palette.muted) { close(); app.reportSuggestion(thing.id) }
                if (thing.addedBy == me.id || me.role == "organizer") LinkButton("Remove", palette.danger) { close(); app.deleteActivity(trip, thing) }
            }
            if (thing.addedBy == null) Text("Suggested by AI. Check times and prices before you go.", style = Small)
        }
    }
}

@Composable
private fun LinkButton(text: String, color: Color, label: String = text, onClick: () -> Unit) {
    TextButton(onClick, Modifier.semantics { contentDescription = label }) { Text(text, color = color, fontSize = 15.sp, fontWeight = FontWeight.SemiBold) }
}
