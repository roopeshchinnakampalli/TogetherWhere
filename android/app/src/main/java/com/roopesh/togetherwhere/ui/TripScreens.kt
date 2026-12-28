package com.roopesh.togetherwhere.ui

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.automirrored.rounded.ReceiptLong
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.CalendarMonth
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.ConfirmationNumber
import androidx.compose.material.icons.rounded.Group
import androidx.compose.material.icons.rounded.Luggage
import androidx.compose.material.icons.rounded.MoreHoriz
import androidx.compose.material.icons.rounded.PersonAdd
import androidx.compose.material.icons.rounded.Place as PlaceIcon
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationBarItemDefaults
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.onPlaced
import androidx.compose.ui.text.font.FontWeight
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
import java.time.LocalDate

private enum class Tab(val label: String, val icon: ImageVector) {
    Trip("Trip", Icons.Rounded.Luggage),
    Dates("Dates", Icons.Rounded.CalendarMonth),
    Place("Place", Icons.Rounded.PlaceIcon),
    Costs("Costs", Icons.AutoMirrored.Rounded.ReceiptLong),
}

private fun tabFor(demo: String?) = when (demo) {
    "picked", "vote", "paused", "ideas", "idea" -> Tab.Place
    "square" -> Tab.Costs
    else -> Tab.entries.firstOrNull { it.name.equals(demo, ignoreCase = true) } ?: Tab.Trip
}

@Composable
fun TripScreen(app: AppViewModel, nav: NavHostController, trip: Trip) {
    var tab by rememberSaveable { mutableStateOf(tabFor(app.demoScreen)) }
    val me = trip.me(app.userId) ?: return
    val sums = app.sums[trip.id] ?: TripSums()
    Column(Modifier.fillMaxSize().background(palette.sheet)) {
        Box(Modifier.weight(1f).consumeWindowInsets(WindowInsets.navigationBars)) {
            when (tab) {
                Tab.Trip -> Overview(app, trip, sums, me) { if (it == null) nav.navigate("people/${trip.id}") else tab = it }
                Tab.Dates -> DatesView(app, trip, sums, me)
                Tab.Place -> PlacesView(app, nav, trip, me)
                Tab.Costs -> CostsView(app, nav, trip, sums, me)
            }
            TopButtons {
                RoundButton(Icons.AutoMirrored.Rounded.ArrowBack, "Your trips", { nav.popBackStack() })
                Gap()
                if (tab == Tab.Trip || tab == Tab.Dates) RoundButton(Icons.Rounded.PersonAdd, "Invite friends", { nav.navigate("people/${trip.id}") })
                if (tab == Tab.Trip) TripMenu(app, nav, trip, me)
                if (tab == Tab.Place && trip.place == null) RoundButton(Icons.Rounded.Add, "Suggest a place", { nav.navigate("suggest/${trip.id}") })
                if (tab == Tab.Costs) RoundButton(Icons.Rounded.Add, "Add a cost", { nav.navigate("cost/${trip.id}") }, main = true)
            }
        }
        NavigationBar(containerColor = if (palette.isDark) palette.card else palette.panel) {
            Tab.entries.forEach {
                NavigationBarItem(
                    tab == it, { tab = it }, { Icon(it.icon, contentDescription = null) }, label = { Text(it.label) },
                    colors = NavigationBarItemDefaults.colors(
                        selectedIconColor = Color.White, indicatorColor = palette.chosen, selectedTextColor = palette.ink,
                        unselectedIconColor = palette.muted, unselectedTextColor = palette.muted,
                    ),
                )
            }
        }
    }
}

@Composable
private fun TripMenu(app: AppViewModel, nav: NavHostController, trip: Trip, me: Member) {
    var open by remember { mutableStateOf(false) }
    var leaving by remember { mutableStateOf(false) }
    var deleting by remember { mutableStateOf(false) }
    Box {
        RoundButton(Icons.Rounded.MoreHoriz, "More", { open = true })
        DropdownMenu(open, { open = false }) {
            if (me.role == "organizer") DropdownMenuItem({ Text("Edit trip") }, { open = false; nav.navigate("edit/${trip.id}") })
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
            me.role == "organizer" -> "${next.name} becomes the organizer. Your votes and free days are deleted, and costs you're part of stay."
            else -> "Your votes and free days are deleted. Costs you're part of stay, so everyone's sums still add up."
        },
        "Leave", { leaving = false },
    ) { app.leave(trip, back) }
    if (deleting) Confirm("Delete ${trip.name}?", "The trip and its costs are deleted for everyone. This can't be undone.", "Delete", { deleting = false }) { app.deleteTrip(trip, back) }
}

// Overview

private sealed interface Extra {
    data object None : Extra
    data object People : Extra
    data class Days(val start: LocalDate) : Extra
    data class Photo(val cover: Cover) : Extra
}

/** One stop on the trail */
private class Stop(val icon: ImageVector, val done: Boolean, val title: String, val note: String, val extra: Extra, val open: () -> Unit)

/** [open] shows a tab, or the people on the trip when it's null. */
@Composable
private fun Overview(app: AppViewModel, trip: Trip, sums: TripSums, me: Member, open: (Tab?) -> Unit) {
    val stops = stops(app, trip, sums, me, open)
    val left = stops.count { !it.done }
    Box(Modifier.fillMaxSize()) {
        Terrain(Modifier.fillMaxSize())
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).statusBarsPadding().padding(start = 16.dp, end = 16.dp, top = 68.dp, bottom = 24.dp)) {
            Text(trip.name, style = Display)
            Text("${plural(trip.nights, "night")}, ${if (left == 0) "every stop done" else "${plural(left, "stop")} to go"}", fontSize = 17.sp, fontWeight = FontWeight.Medium, color = palette.ink)
            Trail(stops, trip, app.userId, Modifier.padding(top = 34.dp))
        }
    }
}

private fun stops(app: AppViewModel, trip: Trip, sums: TripSums, me: Member, open: (Tab?) -> Unit): List<Stop> {
    val people = trip.people.size
    val start = trip.start ?: sums.bestDates.firstOrNull()?.start
    val ranked = visiblePlaces(app, trip).sortedByDescending { it.votes.size }
    val top = trip.place ?: ranked.firstOrNull()
    val tied = trip.place == null && ranked.size > 1 && ranked[0].votes.size == ranked[1].votes.size
    val mine = sums.balances.firstOrNull { it.memberId == me.id }?.cents ?: 0
    val count = sums.settlements.size
    val things = app.visibleThings(trip)
    val wanted = things.count { it.votes.isNotEmpty() }
    return listOf(
        Stop(
            Icons.Rounded.Group, trip.peopleSet, if (people == 1) "Just you so far" else "$people people in",
            if (people == 1) "Invite your friends" else "Invite more anytime", Extra.People,
        ) { open(null) },
        Stop(
            Icons.Rounded.CalendarMonth, trip.datesSet, start?.let { dateRange(it, trip.nights) } ?: "No dates yet",
            if (trip.datesSet) "Dates are set" else datesNote(trip, sums, app.userId), start?.let(Extra::Days) ?: Extra.None,
        ) { open(Tab.Dates) },
        Stop(
            Icons.Rounded.PlaceIcon, trip.placeSet, if (top == null) "No place yet" else if (tied) "Tied vote" else top.name,
            if (trip.placeSet) "You're going" else if (top == null) "Suggest the first one" else if (tied) "Break the tie" else "Ahead with ${plural(top.votes.size, "vote")}",
            if (top == null) Extra.None else Extra.Photo(Cover.of(top.cover ?: trip.cover)),
        ) { open(Tab.Place) },
        Stop(
            Icons.Rounded.ConfirmationNumber, trip.todoSet, "Things to do",
            if (!trip.placeSet) "After you pick a place" else if (wanted > 0) "${plural(wanted, "idea")} with someone in" else if (things.isEmpty()) "Find some for your dates" else "Tap the ones you'd join",
            Extra.None,
        ) { open(Tab.Place) },
        Stop(
            Icons.AutoMirrored.Rounded.ReceiptLong, trip.costsSet,
            if (trip.costs.isEmpty()) "No costs yet" else if (trip.costsSet) "All settled up" else if (mine == 0L) "You're all square" else "${balanceWords(trip, mine)} ${money(mine.absolute(), trip.currency)}",
            if (trip.costs.isEmpty()) "Add the first one" else if (trip.costsSet || count == 0) "Nobody owes anybody" else "${plural(count, "payment")} ${if (count == 1) "settles" else "settle"} it all",
            Extra.None,
        ) { open(Tab.Costs) },
    )
}

/** The stops, with a trail that winds from one to the next and ends at a flag. It takes any number of stops. */
@Composable
private fun Trail(stops: List<Stop>, trip: Trip, userId: String?, modifier: Modifier = Modifier) {
    val colors = palette
    val allDone = stops.all { it.done }
    val firstLeft = stops.indexOfFirst { !it.done }
    // How many points of the trail are behind you
    val walked = if (firstLeft < 0) stops.size + 2 else firstLeft + 1
    val marks = remember { mutableStateMapOf<Int, Offset>() }
    var area by remember { mutableStateOf<LayoutCoordinates?>(null) }
    fun Modifier.mark(i: Int, x: Float = 0.5f, y: Float = 0.5f) = onGloballyPositioned { spot ->
        area?.takeIf { it.isAttached }?.let { marks[i] = it.localPositionOf(spot, Offset(spot.size.width * x, spot.size.height * y)) }
    }
    Column(
        modifier.fillMaxWidth().onPlaced { area = it }.drawBehind {
            val points = listOf(Offset(size.width / 2, (-24).dp.toPx())) + (0..stops.size).mapNotNull { marks[it] }
            fun line(count: Int) = Path().apply {
                points.take(count).forEachIndexed { i, point ->
                    if (i == 0) return@forEachIndexed moveTo(point.x, point.y)
                    val before = points[i - 1]
                    val half = (point.y - before.y) / 2
                    cubicTo(before.x, before.y + half, point.x, point.y - half, point.x, point.y)
                }
            }
            val dots = PathEffect.dashPathEffect(floatArrayOf(0.5.dp.toPx(), 14.dp.toPx()))
            drawPath(line(points.size), colors.road, style = Stroke(15.dp.toPx(), cap = StrokeCap.Round))
            drawPath(line(points.size), colors.trail, style = Stroke(7.dp.toPx(), cap = StrokeCap.Round, pathEffect = dots))
            if (walked > 1) drawPath(line(walked), colors.trail, style = Stroke(7.dp.toPx(), cap = StrokeCap.Round))
        },
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        stops.forEachIndexed { i, stop ->
            Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween, Alignment.CenterVertically) {
                if (i % 2 == 1) Mark(stop, Modifier.mark(i))
                StopCard(stop, trip, userId, Modifier.weight(1f, fill = false).widthIn(max = 270.dp))
                if (i % 2 == 0) Mark(stop, Modifier.mark(i))
            }
        }
        Row(Modifier.fillMaxWidth().padding(top = 6.dp), Arrangement.spacedBy(6.dp, Alignment.CenterHorizontally), Alignment.CenterVertically) {
            TripFlag(Modifier.mark(stops.size, 0.22f, 0.96f))
            if (allDone) Text("Ready to go", style = RowTitle)
        }
    }
}

@Composable
private fun Mark(stop: Stop, modifier: Modifier) {
    val (fill, line, words) = if (stop.done) Triple(palette.trail, palette.card, palette.onTrail) else Triple(palette.card, palette.trail, palette.ink)
    Surface(modifier.size(52.dp), shape = CircleShape, color = fill, contentColor = words, border = BorderStroke(4.dp, line), shadowElevation = 4.dp) {
        Box(contentAlignment = Alignment.Center) { Icon(if (stop.done) Icons.Rounded.Check else stop.icon, if (stop.done) "Done" else null, Modifier.size(24.dp)) }
    }
}

@Composable
private fun StopCard(stop: Stop, trip: Trip, userId: String?, modifier: Modifier) {
    val friends = trip.friends(userId)
    val people = trip.people.map(friends::of)
    Surface(stop.open, modifier, shape = RoundedCornerShape(24.dp), color = palette.card, contentColor = palette.ink, shadowElevation = 6.dp) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 14.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
            if (stop.extra is Extra.Photo) Thumb(stop.extra.cover, 76.dp)
            Column(Modifier.weight(1f)) {
                Text(stop.title, style = Title)
                Text(stop.note, Modifier.padding(top = 2.dp), style = Small.copy(fontSize = 15.sp))
                if (stop.extra is Extra.People) Avatars(people, 32.dp, Modifier.padding(top = 10.dp))
                if (stop.extra is Extra.Days) Row(Modifier.padding(top = 10.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    val days = (0..minOf(trip.nights, 3)).map { stop.extra.start.plusDays(it.toLong()) }
                    // Dates can be set before anyone marks a free day
                    val marked = trip.people.any { person -> days.any(person::isFree) }
                    for (day in days) {
                        Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) {
                            Text("${day.dayOfMonth}", style = RowTitle)
                            if (marked) Strap(people, { trip.member(it.id)?.isFree(day) == true }, Modifier.padding(top = 4.dp).fillMaxWidth().height(8.dp), gap = 1.dp)
                        }
                    }
                }
            }
        }
    }
}

// Wording and choices the tabs share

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
