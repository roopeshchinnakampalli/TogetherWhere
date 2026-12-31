package com.roopesh.togetherwhere.ui

import androidx.compose.material.icons.Icons
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.activity.compose.BackHandler
import androidx.compose.animation.Crossfade
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.Remove
import androidx.compose.material.icons.rounded.Share
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.RadioButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.navigation.NavHostController
import com.roopesh.togetherwhere.AppViewModel
import com.roopesh.togetherwhere.data.Trip
import com.roopesh.togetherwhere.data.plural
import com.roopesh.togetherwhere.shown
import kotlin.math.min

/** Starts a trip, or edits [trip]. A new trip then shows its invite. */
@Composable
fun TripFormScreen(app: AppViewModel, nav: NavHostController, trip: Trip?) {
    /** The new trip, once it is made */
    var made by rememberSaveable { mutableStateOf(if (app.demoScreen == "ready") "demo" else null) }
    val new = made?.let(app::trip)
    if (new != null) {
        val close = { nav.navigate("trip/${new.id}") { popUpTo("trips") } }
        BackHandler(onBack = close)
        TripReady(new, close)
        return
    }
    var name by rememberSaveable { mutableStateOf(trip?.name ?: if (app.demoScreen == "badword") "Beach week #$@!" else "") }
    var cover by rememberSaveable { mutableStateOf(trip?.cover ?: Cover.Beach.key) }
    var nights by rememberSaveable { mutableIntStateOf(trip?.nights ?: 3) }
    val clean = name.trim()
    val length = if (nights == 0) "Day trip" else plural(nights, "night")
    val people = trip?.people?.size ?: 1
    // A new trip starts with its name, so the keyboard is ready
    val box = remember { FocusRequester() }
    LaunchedEffect(Unit) { if (trip == null && app.demoScreen == null) box.requestFocus() }
    ClearsWordNote(app, name)
    if (app.demoScreen == "badword") LaunchedEffect(Unit) { app.wordRefused = true }

    BarPage(if (trip == null) "New trip" else "Edit trip", { nav.popBackStack() }, close = true, action = {
        BarAction(if (trip == null) "Create" else "Save", clean.isNotEmpty(), app.busy) {
            if (trip == null) app.createTrip(clean, cover, nights, app.usualMoney.code) { made = it } else app.editTrip(trip, clean, cover, nights) { nav.popBackStack() }
        }
    }) {
        // The trip as it will look, taking shape while you type and pick
        val shown = clean.ifEmpty { "Your trip" }
        val summary = "$length \u00B7 ${if (people == 1) "just you so far" else "$people people"}"
        Box(Modifier.fillMaxWidth().height(150.dp).clip(RoundedCornerShape(26.dp)).clearAndSetSemantics { contentDescription = "Preview: $shown, $summary" }) {
            Crossfade(Cover.of(cover), label = "cover") { Picture(it, Modifier.fillMaxSize()) }
            Shade()
            Column(Modifier.align(Alignment.BottomStart).padding(horizontal = 18.dp, vertical = 14.dp)) {
                Text(shown, style = Title.copy(fontSize = 22.sp, lineHeight = 28.sp), color = Color.White.copy(alpha = if (clean.isEmpty()) 0.85f else 1f), maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text(summary, style = Small.copy(fontSize = 15.sp), fontWeight = FontWeight.SemiBold, color = Color.White.copy(alpha = 0.9f))
            }
        }
        Spacer(Modifier.height(4.dp))
        Field(name, { name = it.take(40) }, "Trip name", "Name your trip", focus = box)
        if (app.wordRefused) WordNote()
        GroupTitle("Pick a picture")
        // All ten at once, so none hides off the edge
        Panel {
            Column(Modifier.padding(horizontal = 12.dp, vertical = 14.dp), Arrangement.spacedBy(10.dp)) {
                Cover.entries.chunked(5).forEach { row ->
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        row.forEach { option ->
                            val on = option.key == cover
                            Column(
                                Modifier.weight(1f).selectable(on, remember { MutableInteractionSource() }, indication = null, role = Role.RadioButton) { cover = option.key },
                                Arrangement.spacedBy(4.dp), Alignment.CenterHorizontally,
                            ) {
                                Box(Modifier.fillMaxWidth().aspectRatio(1f).then(if (on) Modifier.border(3.dp, palette.onTint, RoundedCornerShape(18.dp)) else Modifier).padding(5.dp)) {
                                    Picture(option, Modifier.fillMaxSize().clip(RoundedCornerShape(13.dp)))
                                }
                                Text(option.label, fontSize = 12.sp, lineHeight = 16.sp, fontWeight = if (on) FontWeight.Bold else FontWeight.Medium, color = if (on) palette.ink else palette.muted, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            }
                        }
                    }
                }
            }
        }
        Spacer(Modifier.height(4.dp))
        Panel {
            Row(Modifier.padding(start = 16.dp, end = 10.dp, top = 8.dp, bottom = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                Text("How long?", Modifier.weight(1f), style = RowTitle, fontWeight = FontWeight.Medium)
                Surface(shape = CircleShape, color = palette.tint, contentColor = palette.onTint) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        IconButton({ nights-- }, enabled = nights > 0) { Icon(Icons.Rounded.Remove, "One night fewer") }
                        Text(length, Modifier.widthIn(min = 76.dp).semantics { liveRegion = LiveRegionMode.Polite }, style = RowTitle, color = palette.onTint, textAlign = TextAlign.Center)
                        IconButton({ nights++ }, enabled = nights < 30) { Icon(Icons.Rounded.Add, "One night more") }
                    }
                }
            }
        }
        GroupNote(if (nights == 0) "Out and back the same day. You pick the day with your friends later." else "A rough guess is fine. You pick the dates with your friends later.")
        if (trip == null) Text("Next: invite your friends with a code.", Modifier.fillMaxWidth().padding(top = 6.dp), style = Small, textAlign = TextAlign.Center)
    }
}

/** Darkens the bottom of a picture so that white words on it are easy to read */
@Composable
private fun Shade() = Box(Modifier.fillMaxSize().background(Brush.verticalGradient(0.3f to Color.Transparent, 1f to Color.Black.copy(alpha = 0.7f))))

/** Right after a trip is made, one screen with one job: send the invite. It also says what comes next. */
@Composable
private fun TripReady(trip: Trip, close: () -> Unit) {
    val context = LocalContext.current
    Column(Modifier.fillMaxSize().background(palette.sheet).verticalScroll(rememberScrollState())) {
        Box(Modifier.fillMaxWidth().height(260.dp)) {
            Picture(Cover.of(trip.cover), Modifier.fillMaxSize())
            Shade()
            Column(Modifier.align(Alignment.BottomStart).padding(horizontal = 24.dp, vertical = 18.dp).semantics(mergeDescendants = true) { heading() }) {
                Text("Your trip is ready", style = Small.copy(fontSize = 15.sp), fontWeight = FontWeight.SemiBold, color = Color.White)
                Text(trip.name, style = Heading, color = Color.White, maxLines = 2, overflow = TextOverflow.Ellipsis)
            }
        }
        Column(Modifier.navigationBarsPadding().padding(horizontal = 24.dp, vertical = 22.dp), Arrangement.spacedBy(14.dp)) {
            Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Text("First, bring your friends in", style = Title)
                Text("Send them this code. They join with it and you plan together.", style = Small.copy(fontSize = 15.sp))
            }
            CodeBoxes(trip.inviteCode, Modifier.clearAndSetSemantics { contentDescription = "Invite code " + trip.inviteCode.toList().joinToString(" ") })
            BigButton("Share invite", { shareInvite(context, trip) }, icon = Icons.Rounded.Share)
            Text("Then, together", Modifier.padding(top = 10.dp).semantics { heading() }, fontSize = 14.sp, fontWeight = FontWeight.SemiBold, color = palette.onTint)
            NumberedStep(1, "Pick dates", "that work for everyone")
            NumberedStep(2, "Pick a place", "by voting")
            NumberedStep(3, "Plan and split", "things to do and costs")
            TextButton(close, Modifier.fillMaxWidth().heightIn(min = 50.dp)) { Text("Go to the trip", fontSize = 17.sp, fontWeight = FontWeight.SemiBold, color = palette.onTint) }
        }
    }
}

@Composable
private fun NumberedStep(number: Int, title: String, rest: String) = Row(Modifier.semantics(mergeDescendants = true) {}, Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
    Box(Modifier.size(30.dp).clip(CircleShape).background(palette.tint), Alignment.Center) { Text("$number", fontSize = 15.sp, fontWeight = FontWeight.Bold, color = palette.onTint) }
    Text(buildAnnotatedString {
        withStyle(SpanStyle(fontWeight = FontWeight.SemiBold, color = palette.ink)) { append(title) }
        append(" $rest")
    }, style = Body)
}
