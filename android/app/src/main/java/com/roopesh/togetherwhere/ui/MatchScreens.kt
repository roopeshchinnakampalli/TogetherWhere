package com.roopesh.togetherwhere.ui

import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.edit
import androidx.navigation.NavHostController
import com.roopesh.togetherwhere.AppViewModel
import com.roopesh.togetherwhere.addIdeas
import com.roopesh.togetherwhere.data.MOODS
import com.roopesh.togetherwhere.data.MatchStatus
import com.roopesh.togetherwhere.data.Member
import com.roopesh.togetherwhere.data.MyAnswer
import com.roopesh.togetherwhere.data.Place
import com.roopesh.togetherwhere.data.PlaceIdea
import com.roopesh.togetherwhere.data.SearchKind
import com.roopesh.togetherwhere.data.SearchProgress
import com.roopesh.togetherwhere.data.Trip
import com.roopesh.togetherwhere.data.answer
import com.roopesh.togetherwhere.data.answered
import com.roopesh.togetherwhere.data.dateRange
import com.roopesh.togetherwhere.data.lastSearch
import com.roopesh.togetherwhere.data.nameList
import com.roopesh.togetherwhere.data.newestIdeas
import com.roopesh.togetherwhere.data.plural
import com.roopesh.togetherwhere.data.progress
import com.roopesh.togetherwhere.data.roughMoney
import com.roopesh.togetherwhere.deleteAnswer
import com.roopesh.togetherwhere.myAnswer
import com.roopesh.togetherwhere.reportSuggestion
import com.roopesh.togetherwhere.saveAnswer
import com.roopesh.togetherwhere.startSearch
import kotlin.math.min
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.delay

/** Where to begin when the matchmaker opens */
enum class MatchStep { Answer, Consent, Group, Searching, Matches }

fun NavHostController.openMatch(trip: Trip, kind: SearchKind, step: MatchStep, search: String? = null) =
    navigate("match/${trip.id}/$kind/$step" + search?.let { "?search=$it" }.orEmpty())

fun matchStatus(app: AppViewModel, trip: Trip): MatchStatus = app.sums[trip.id]?.match ?: MatchStatus()

private fun searches(count: Int) = plural(count, "search", "searches")

/** The matchmaker's card on the Place page */
@Composable
fun MatchCard(app: AppViewModel, trip: Trip, me: Member, open: (MatchStep) -> Unit) {
    val friends = trip.friends(app.userId)
    val status = matchStatus(app, trip)
    val answered = trip.answered
    val waiting = trip.people - answered.toSet()
    val mine = trip.answer(me.id) != null
    val found = trip.newestIdeas.isNotEmpty()
    val running = trip.lastSearch(SearchKind.Places)?.isRunning() == true
    Panel {
        Column(Modifier.padding(18.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(if (mine || found || status.paused) "Trip matchmaker" else "Can't agree on a place?", style = Title)
                Text(
                    when {
                        running -> "Claude is looking for places that suit you all."
                        found -> "Found places for your group. ${searches(status.placesLeft)} left for this trip."
                        status.paused -> "Matching is taking a break. Your answers are saved, and you can still suggest places yourself."
                        !mine -> "Say what you're each in the mood for, and AI suggests 3 places that suit everyone."
                        waiting.isEmpty() -> "Everyone has answered."
                        else -> "Waiting for ${nameList(waiting.map { friends.of(it).name })}, or go ahead without them."
                    },
                    style = Small.copy(fontSize = 15.sp),
                )
            }
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Avatars(answered.map(friends::of), 28.dp, most = 4, ring = palette.panel)
                Text(if (answered.isEmpty()) "" else "${answered.size} of ${trip.people.size} in", Modifier.weight(1f), style = Small, fontWeight = FontWeight.SemiBold, maxLines = 1)
                when {
                    running -> SmallButton("Watch", { open(MatchStep.Searching) })
                    found -> SmallButton("See them", { open(MatchStep.Matches) })
                    status.paused -> Unit
                    mine -> SmallButton("Continue", { open(MatchStep.Group) })
                    else -> SmallButton("Add yours", { open(MatchStep.Answer) })
                }
            }
        }
    }
}

/** Your answer, your permission, who else is in, the search and what it found. */
@Composable
fun MatchScreen(app: AppViewModel, nav: NavHostController, trip: Trip, kind: SearchKind, start: MatchStep, started: String? = null) {
    val me = trip.me(app.userId) ?: return
    var step by rememberSaveable { mutableStateOf(start) }
    var watching by rememberSaveable { mutableStateOf(started ?: trip.lastSearch(kind)?.id) }
    var moods by rememberSaveable { mutableStateOf(emptyList<String>()) }
    var from by rememberSaveable { mutableStateOf("") }
    var avoid by rememberSaveable { mutableStateOf("") }
    var loaded by rememberSaveable { mutableStateOf(false) }
    val agreed = trip.answer(me.id) != null
    val close = { nav.popBackStack(); Unit }
    val search = { app.startSearch(trip, kind) { watching = it; step = MatchStep.Searching } }

    LaunchedEffect(Unit) {
        if (loaded) return@LaunchedEffect
        try {
            app.myAnswer(trip)?.let { moods = it.moods; from = it.from; avoid = it.avoid }
            loaded = true
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            app.notice = app.explain(e)
        }
    }

    BackHandler(step == MatchStep.Consent) { step = MatchStep.Answer }
    Box(Modifier.fillMaxSize().background(palette.sheet)) {
        when (step) {
            MatchStep.Answer -> AnswerPage(
                app, trip, agreed, agreed && app.isAdult, !agreed || loaded, moods, from, avoid,
                { moods = it }, { from = it.take(60) }, { avoid = it.take(200) }, close,
            ) {
                // Someone who agreed before the matchmaker was only for adults is asked once more
                if (agreed && app.isAdult) app.saveAnswer(trip, MyAnswer(moods, from.trim(), avoid.trim())) { step = MatchStep.Group } else step = MatchStep.Consent
            }
            MatchStep.Consent -> ConsentPage(
                app, !agreed || loaded, moods, from.trim(), avoid.trim(), { close(); app.notice = "Nothing was shared" },
            ) {
                app.saveAnswer(trip, MyAnswer(moods, from.trim(), avoid.trim())) { if (kind == SearchKind.Places) step = MatchStep.Group else search() }
            }
            MatchStep.Group -> GroupPage(app, trip, { step = MatchStep.Answer }) { if (app.isAdult) search() else step = MatchStep.Consent }
            MatchStep.Searching -> SearchingPage(app, trip, kind, watching) { worked ->
                if (!worked) app.notice = "That search didn't work, and it didn't count. Try again."
                if (kind == SearchKind.Places) step = if (worked) MatchStep.Matches else MatchStep.Group else close()
            }
            MatchStep.Matches -> MatchesPage(app, trip, me, { step = MatchStep.Group }, close)
        }
        TopButtons {
            if (step == MatchStep.Consent) RoundButton(Icons.AutoMirrored.Rounded.ArrowBack, "Back to your answer", { step = MatchStep.Answer })
            else RoundButton(Icons.Rounded.Close, "Close", close)
        }
    }
}

/** Buttons that stay at the bottom while the page scrolls */
@Composable
private fun WithFooter(footer: @Composable ColumnScope.() -> Unit, page: @Composable () -> Unit) {
    Column(Modifier.fillMaxSize().imePadding()) {
        Box(Modifier.weight(1f).consumeWindowInsets(WindowInsets.navigationBars)) { page() }
        Column(
            Modifier.fillMaxWidth().background(palette.sheet).navigationBarsPadding().padding(start = 20.dp, end = 20.dp, top = 12.dp, bottom = 12.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp), horizontalAlignment = Alignment.CenterHorizontally, content = footer,
        )
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun AnswerPage(
    app: AppViewModel, trip: Trip, agreed: Boolean, allowed: Boolean, ready: Boolean, moods: List<String>, from: String, avoid: String,
    setMoods: (List<String>) -> Unit, setFrom: (String) -> Unit, setAvoid: (String) -> Unit, close: () -> Unit, next: () -> Unit,
) {
    var problem by remember { mutableStateOf<String?>(null) }
    var forgetting by remember { mutableStateOf(false) }
    WithFooter({
        problem?.let { Text(it, color = palette.danger, fontWeight = FontWeight.SemiBold) }
        BigButton(if (allowed) "Save" else "Continue", {
            problem = if (moods.isEmpty()) "Pick at least one mood." else if (from.isBlank()) "Say where you would leave from." else null
            if (problem == null) next()
        }, busy = app.busy || !ready)
    }) {
        PanelPage(plain = true) {
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text("What are you up for?", style = Heading)
                Text("Your friends see your moods. Only you see the rest.", style = Body)
            }
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text("In the mood for (up to 3)", style = RowTitle)
                FlowRow(horizontalArrangement = Arrangement.spacedBy(9.dp), verticalArrangement = Arrangement.spacedBy(9.dp)) {
                    MOODS.forEach { mood ->
                        val on = mood in moods
                        SmallButton(mood, { problem = null; setMoods(if (on) moods - mood else (moods + mood).takeLast(3)) }, Modifier.semantics { selected = on }, if (on) Look.Go else Look.Tint)
                    }
                }
            }
            Column(verticalArrangement = Arrangement.spacedBy(9.dp)) {
                Text("Leaving from", style = RowTitle)
                Field(from, { problem = null; setFrom(it) }, "Leaving from", "Your city", KeyboardCapitalization.Words)
            }
            Column(verticalArrangement = Arrangement.spacedBy(9.dp)) {
                Text("Anything to avoid? (optional)", style = RowTitle)
                Field(avoid, setAvoid, "Anything to avoid", "Long drives, camping")
            }
            if (agreed) TextButton({ forgetting = true }) { Text("Delete my answer and stop sharing", color = palette.danger, fontSize = 16.sp, fontWeight = FontWeight.SemiBold) }
        }
    }
    if (forgetting) Confirm("Delete your answer?", "It won't be shared with Claude again, and suggestions stop mentioning you.", "Delete", { forgetting = false }) {
        app.deleteAnswer(trip, close)
    }
}

@Composable
private fun ConsentPage(app: AppViewModel, ready: Boolean, moods: List<String>, from: String, avoid: String, refuse: () -> Unit, agree: () -> Unit) {
    // They say they're 18 or older. Never on by itself.
    var adult by rememberSaveable { mutableStateOf(false) }
    val choices: @Composable ColumnScope.() -> Unit = {
        // Beside the button that waits for it, so that it's in view whenever the button is
        if (!app.isAdult) Row(
            Modifier.fillMaxWidth().toggleable(adult, role = Role.Switch) { adult = it }.heightIn(min = 48.dp).padding(horizontal = 6.dp),
            Arrangement.spacedBy(12.dp), Alignment.CenterVertically,
        ) {
            Column(Modifier.weight(1f)) {
                Text("I'm 18 or older", style = RowTitle)
                Text("Matching with AI is only for adults.", style = Small.copy(fontSize = 15.sp))
            }
            Switch(adult, null)
        }
        BigButton("Agree and share", agree, busy = app.busy, enabled = (app.isAdult || adult) && ready)
        BigButton("Don't share", { if (!app.busy) refuse() }, look = Look.Tint)
    }
    // With large text they'd fill the screen and hide what is being agreed to, so they come at the end of the page instead
    val large = LocalDensity.current.fontScale > 1.3f
    WithFooter({ if (!large) choices() }) {
        PanelPage(plain = true) {
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text("Share with Claude?", style = Heading)
                Text("Claude is an AI made by Anthropic, a separate company. Togetherwhere sends it your answer when someone on this trip starts a search, so it can suggest places and things to do.", style = Body)
            }
            Panel {
                Column(Modifier.padding(18.dp)) {
                    Text("What is sent", Modifier.padding(bottom = 4.dp), style = Title)
                    val rows = listOf("Mood" to nameList(moods), "Leaving from" to from, "To avoid" to avoid.ifEmpty { "Nothing added" }, "Trip" to "Dates, group size and chosen place")
                    rows.forEachIndexed { i, (what, value) ->
                        if (i > 0) HorizontalDivider(color = palette.line)
                        Row(Modifier.padding(vertical = 11.dp).semantics(mergeDescendants = true) {}, horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                            Text(what, Modifier.width(104.dp), style = Body)
                            Text(value, Modifier.weight(1f), style = Body, color = palette.ink, fontWeight = FontWeight.Medium)
                        }
                    }
                }
            }
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text("What isn't sent", style = Title)
                Text("Your name, email, costs and votes. You can delete your answer at any time.", style = Body)
            }
            if (large) choices()
        }
    }
}

@Composable
private fun GroupPage(app: AppViewModel, trip: Trip, edit: () -> Unit, search: () -> Unit) {
    val context = LocalContext.current
    val friends = trip.friends(app.userId)
    val status = matchStatus(app, trip)
    val answered = trip.answered
    val waiting = trip.people - answered.toSet()
    val best = app.sums[trip.id]?.bestDates?.firstOrNull()?.start
    val trail = palette.trail
    WithFooter({
        if (status.placesLeft > 0 && !status.paused) BigButton(
            when (waiting.size) { 0 -> "Find 3 places"; 1 -> "Find places without ${friends.of(waiting[0]).name}"; else -> "Find places without them" },
            search, busy = app.busy,
        )
        Text(if (status.paused) "Matching is taking a break. Try again tomorrow." else "${searches(status.placesLeft)} left for this trip", style = Small)
    }) {
        PanelPage(plain = true) {
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(if (waiting.isNotEmpty()) "${answered.size} of ${trip.people.size} are in" else if (answered.size == 1) "You're in" else "Everyone is in", style = Heading)
                Text("The more answers, the better the match.", style = Body)
            }
            Column {
                trip.people.forEach { person ->
                    val friend = friends.of(person)
                    val theirs = trip.answer(person.id)
                    Row(
                        Modifier.fillMaxWidth().heightIn(min = 72.dp).drawBehind {
                            // The trail to the next stop: solid once they have answered, dotted while we wait
                            val dots = if (theirs != null) null else PathEffect.dashPathEffect(floatArrayOf(0.5.dp.toPx(), 13.dp.toPx()))
                            drawLine(trail, Offset(23.dp.toPx(), size.height / 2), Offset(23.dp.toPx(), size.height * 1.5f), 6.dp.toPx(), StrokeCap.Round, dots)
                        },
                        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp),
                    ) {
                        Box(Modifier.background(palette.sheet, CircleShape)) { Avatar(friend, 46.dp, faded = theirs == null) }
                        Column(Modifier.weight(1f)) {
                            Text(friend.name, style = RowTitle)
                            Text(theirs?.let { nameList(it.moods) } ?: "No answer yet", style = Small)
                        }
                        if (friend.isMe) SmallButton("Edit", edit, look = Look.Tint)
                        else if (theirs == null) SmallButton("Remind", {
                            val text = "Tell Togetherwhere what you're in the mood for, so it can find a place for ${trip.name}. Open the trip, then Place."
                            shareText(context, text)
                        }, Modifier.semantics { contentDescription = "Remind ${friend.name}" }, Look.Tint)
                    }
                }
                Row(Modifier.heightIn(min = 72.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                    Box(Modifier.width(46.dp).background(palette.sheet)) { TripFlag() }
                    Column {
                        Text("3 places to vote on", style = RowTitle)
                        val start = trip.start ?: best
                        Text(
                            if (start == null && trip.nights == 0) "For a day trip, with no date yet" else if (start == null) "For ${plural(trip.nights, "night")}, with no dates yet" else "For ${dateRange(start, trip.nights)}" + if (trip.start == null) ", your best dates so far" else "",
                            style = Small,
                        )
                    }
                }
            }
            if (trip.lastSearch(SearchKind.Places)?.status == "failed") Text("The last search didn't work, and it didn't count. Try again.", style = Small)
        }
    }
}

@Composable
private fun SearchingPage(app: AppViewModel, trip: Trip, kind: SearchKind, search: String?, over: (Boolean) -> Unit) {
    val friends = trip.friends(app.userId)
    val progress = trip.progress(search)
    LaunchedEffect(progress) {
        if (progress != SearchProgress.Looking) return@LaunchedEffect over(progress == SearchProgress.Worked)
        // Faster than the usual 15 seconds, because someone is watching
        while (true) {
            delay(4_000)
            app.refresh(trip.id)
        }
    }
    Box(Modifier.fillMaxSize()) {
        Terrain(Modifier.fillMaxSize())
        Column(
            Modifier.align(Alignment.Center).padding(horizontal = 28.dp).padding(bottom = 60.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp), horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Avatars(trip.answered.map(friends::of), 48.dp, ring = palette.land)
            Text(
                if (kind == SearchKind.Places) "Finding places for the ${trip.answered.size} of you" else "Finding things to do in ${trip.place?.name ?: "your place"}",
                style = Heading, textAlign = TextAlign.Center,
            )
            Text(
                if (kind == SearchKind.Places) "Checking moods, travel from each city and what it's like there." else "Checking what's open, what it costs and what each of you likes.",
                style = Body, color = palette.ink, textAlign = TextAlign.Center,
            )
            Text("This can take a couple of minutes. You can close this and come back.", style = Body, color = palette.ink, textAlign = TextAlign.Center)
            CircularProgressIndicator(Modifier.padding(top = 8.dp), color = palette.trail)
        }
    }
}

@Composable
private fun MatchesPage(app: AppViewModel, trip: Trip, me: Member, again: () -> Unit, close: () -> Unit) {
    val ideas = trip.newestIdeas
    val status = matchStatus(app, trip)
    val pins = remember(ideas) {
        ideas.mapNotNull { if (it.lat == null || it.lon == null) null else MapPin(it.id, it.name, it.lat, it.lon, Cover.of(it.cover), null, 58.dp, it.placeId != null, named = true) }
    }
    WithFooter({
        if (ideas.all { it.placeId == null }) BigButton("Add all ${ideas.size} to the vote", { app.addIdeas(trip, ideas) }) else BigButton("Go to the vote", close)
    }) {
        MapPage(pins, zoom = 5.0, near = 7.0, head = {
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text("${plural(ideas.size, "place")} for you all", style = Heading)
                Text(if (trip.answered.size == trip.people.size) "Picked from everyone's answers." else "From ${trip.answered.size} of ${trip.people.size} answers.", style = Body)
            }
        }) {
            ideas.forEach { IdeaCard(app, trip, me, it) }
            if (status.placesLeft > 0 && !status.paused) BigButton("Look for others", again, look = Look.Tint)
            Text("Suggested by AI. Check prices before you book.", style = Small)
        }
    }
}

@Composable
private fun IdeaCard(app: AppViewModel, trip: Trip, me: Member, idea: PlaceIdea) {
    val friends = trip.friends(app.userId)
    val place = trip.places.firstOrNull { it.id == idea.placeId }
    var removing by remember { mutableStateOf(false) }
    if (removing && place != null) Confirm("Take ${place.name} out of the vote?", place.removeNote, "Take it out", { removing = false }) { app.deletePlace(trip, place) }
    Panel {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(13.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(13.dp)) {
                Thumb(Cover.of(idea.cover), 70.dp)
                Column(Modifier.weight(1f)) {
                    Text(idea.name, style = Title)
                    Text(idea.region, style = Small)
                }
                idea.costCents?.let {
                    Column(horizontalAlignment = Alignment.End) {
                        Text(roughMoney(it, trip.currency), style = Title)
                        Text("each, roughly", style = Small)
                    }
                }
            }
            idea.reasons.forEach { reason ->
                Row(Modifier.semantics(mergeDescendants = true) {}, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Avatars(reason.members.map(friends::of), 30.dp, most = 4, ring = palette.panel)
                    Text(reason.text, style = Body, color = palette.ink)
                }
            }
            Text("Worth knowing: ${idea.know}", style = Small.copy(fontSize = 15.sp))
            Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween, Alignment.CenterVertically) {
                if (place == null) {
                    SmallButton("Add to vote", { app.addIdeas(trip, listOf(idea)) }, Modifier.semantics { contentDescription = "Add ${idea.name} to the vote" })
                } else {
                    val mine = me.role == "organizer" || place.suggestedBy == me.id
                    SmallButton("In the vote", { if (mine) removing = true }, Modifier.semantics { if (mine) contentDescription = "Take ${idea.name} out of the vote" }, Look.Hot)
                }
                TextButton({ app.reportSuggestion(idea.id) }, Modifier.semantics { contentDescription = "Report the ${idea.name} suggestion" }) {
                    Text("Report", color = palette.muted, fontWeight = FontWeight.SemiBold)
                }
            }
        }
    }
}
