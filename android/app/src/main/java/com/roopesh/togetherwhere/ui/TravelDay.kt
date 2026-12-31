package com.roopesh.togetherwhere.ui

import com.roopesh.togetherwhere.data.plural
import androidx.compose.material.icons.Icons
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.rounded.CalendarMonth
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.ContentCopy
import androidx.compose.material.icons.rounded.Luggage
import androidx.compose.material3.Icon
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.roopesh.togetherwhere.AppViewModel
import com.roopesh.togetherwhere.data.DayPlan
import com.roopesh.togetherwhere.data.Trip
import com.roopesh.togetherwhere.data.TripTime
import com.roopesh.togetherwhere.data.clock
import com.roopesh.togetherwhere.data.dateRange
import com.roopesh.togetherwhere.data.nextThing
import com.roopesh.togetherwhere.data.time
import java.time.LocalDateTime
import kotlin.math.min
import kotlinx.coroutines.delay

/** The time, right as each minute begins. The sample trips can stand still at theirs. */
@Composable
fun rememberNow(app: AppViewModel): LocalDateTime {
    var now by remember { mutableStateOf(app.now()) }
    LaunchedEffect(app.demoScreen) {
        while (true) {
            now = app.now()
            delay(60_000 - System.currentTimeMillis() % 60_000)
        }
    }
    return now
}

/** On a day with bookings, the trip's card counts down to the next one and lists them in order */
@Composable
fun TravelDay(app: AppViewModel, plan: DayPlan, friends: Map<String, Friend>, now: LocalDateTime, open: () -> Unit) {
    val next = plan.next
    if (next?.time != null) {
        val minutes = DayPlan.minutes(next.time, now)
        Surface(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}, shape = RoundedCornerShape(24.dp), color = palette.go, contentColor = palette.onGo) {
            Column(Modifier.padding(18.dp), Arrangement.spacedBy(3.dp)) {
                Text("Next today", style = Small.copy(fontSize = 15.sp), fontWeight = FontWeight.SemiBold, color = palette.onGo)
                Text(next.title, style = Title, color = palette.onGo)
                Text(
                    DayPlan.countdown(minutes), Modifier.semantics { contentDescription = "In ${DayPlan.spoken(minutes)}" },
                    style = Heading.copy(fontSize = 40.sp, lineHeight = 46.sp, letterSpacing = (-1).sp), color = palette.onGo, maxLines = 1,
                )
            }
        }
    }
    Column {
        plan.items.forEachIndexed { i, item ->
            Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min), Arrangement.spacedBy(14.dp)) {
                Mark(plan, i)
                Column(Modifier.weight(1f).padding(vertical = 8.dp), Arrangement.spacedBy(8.dp)) {
                    Column(
                        Modifier.fillMaxWidth().clickable(onClickLabel = "Open the bookings", onClick = open).heightIn(min = 44.dp)
                            .semantics { if (item.done) stateDescription = "Done" },
                    ) {
                        val time = item.time?.let { clock(it.toLocalTime()) }
                        val timeColor = if (item.done) palette.muted else palette.ink
                        // The time goes under the name when large text leaves no room next to it
                        if (LocalDensity.current.fontScale > 1.3f) {
                            Text(item.title, style = RowTitle)
                            time?.let { Text(it, fontSize = 16.sp, fontWeight = FontWeight.SemiBold, color = timeColor) }
                        } else Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
                            Text(item.title, Modifier.weight(1f), style = RowTitle)
                            time?.let { Text(it, fontSize = 16.sp, fontWeight = FontWeight.SemiBold, color = timeColor) }
                        }
                        val friend = friends.of(item.booking.addedBy)
                        Text(if (!item.booking.everyone) "Only you see this" else "${friend.name} added it for everyone", style = Small.copy(fontSize = 15.sp))
                    }
                    if (item.booking.confirmation.isNotEmpty() && !item.done) CodeButton(app, item.booking.confirmation)
                }
            }
        }
    }
}

/** The mark, with the line from the booking before and to the one after */
@Composable
private fun Mark(plan: DayPlan, i: Int) {
    val item = plan.items[i]
    val (fill, words) = if (item.done) palette.trail to palette.onTrail else if (item.id == plan.next?.id) palette.go to palette.onGo else palette.panel to palette.muted
    Column(Modifier.width(38.dp).fillMaxHeight().clearAndSetSemantics {}, Arrangement.spacedBy(4.dp), Alignment.CenterHorizontally) {
        Bar(if (i == 0) Color.Transparent else if (plan.items[i - 1].done) palette.trail else palette.track, Modifier.height(7.dp))
        Box(Modifier.size(38.dp).clip(CircleShape).background(fill), Alignment.Center) {
            Icon(if (item.done) Icons.Rounded.Check else item.booking.kind.icon, null, Modifier.size(20.dp), words)
        }
        Bar(if (i == plan.items.lastIndex) Color.Transparent else if (item.done) palette.trail else palette.track, Modifier.weight(1f))
    }
}

@Composable
private fun Bar(color: Color, modifier: Modifier) = Spacer(modifier.width(4.dp).background(color))

/** A confirmation number that is copied with a tap */
@Composable
private fun CodeButton(app: AppViewModel, code: String) {
    val context = LocalContext.current
    Surface(
        { if (copy(context, "Confirmation number", code)) app.notice = "Confirmation number copied" },
        Modifier.semantics { contentDescription = "Copy confirmation number $code" }, shape = CircleShape, color = palette.tint, contentColor = palette.onTint,
    ) {
        Row(Modifier.heightIn(min = 44.dp).padding(horizontal = 16.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
            Text(code, fontSize = 16.sp, fontWeight = FontWeight.SemiBold, fontFamily = FontFamily.Monospace, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Icon(Icons.Rounded.ContentCopy, null, Modifier.size(17.dp))
        }
    }
}

/** One trip in the list: how long until it starts, and the one thing to do next */
@Composable
fun TripRow(app: AppViewModel, trip: Trip, now: LocalDateTime, onClick: () -> Unit) {
    val today = now.toLocalDate()
    val time = trip.time(today)
    val note = when {
        trip.placeSet || trip.datesSet -> listOfNotNull(trip.place?.name, trip.start?.let { dateRange(it, trip.nights) }).joinToString(", ")
        trip.places.isEmpty() -> "${trip.length}, just getting started"
        else -> "${plural(trip.places.size, "place")} in the running"
    }
    val friends = trip.friends(app.userId)
    val next = trip.me(app.userId)?.let { me -> trip.nextThing(me, visiblePlaces(app, trip), today, friends::shortName) }
    // Very large text needs the whole width
    val large = LocalDensity.current.fontScale > 1.5f
    val words: @Composable (Modifier) -> Unit = { modifier ->
        Column(modifier) {
            Text(trip.name, style = Title, maxLines = 2, overflow = TextOverflow.Ellipsis)
            Text(note, style = Small.copy(fontSize = 15.sp), maxLines = 2, overflow = TextOverflow.Ellipsis)
            (next?.let { "Next: $it" } ?: "Ready to go".takeIf { time != TripTime.Past })?.let {
                Text(it, Modifier.padding(top = 4.dp), style = Small.copy(fontSize = 15.sp), fontWeight = FontWeight.SemiBold, color = palette.onTint, maxLines = 2, overflow = TextOverflow.Ellipsis)
            }
        }
    }
    val row = Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).clickable(onClick = onClick)
    if (large) Column(row, Arrangement.spacedBy(6.dp)) {
        Count(time, Modifier)
        words(Modifier)
    } else Row(row, Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
        Count(time, Modifier.width(66.dp))
        words(Modifier.weight(1f))
        Thumb(Cover.of(trip.cover), 56.dp)
    }
}

@Composable
private fun Count(time: TripTime, modifier: Modifier) = when (time) {
    is TripTime.Before -> {
        val soon = time.days <= 7
        Column(modifier.clearAndSetSemantics { contentDescription = "In ${plural(time.days, "day")}" }, horizontalAlignment = Alignment.CenterHorizontally) {
            Text("${time.days}", style = Heading, color = if (soon) palette.onHot else palette.ink, maxLines = 1)
            Text(if (time.days == 1) "day" else "days", style = Small, fontWeight = FontWeight.SemiBold, color = if (soon) palette.onHot else palette.muted)
        }
    }
    is TripTime.During -> Sign(Icons.Rounded.Luggage, if (time.day == 1) "Today" else "Day ${time.day}", palette.onHot, modifier)
    TripTime.Undated -> Sign(Icons.Rounded.CalendarMonth, "No dates", palette.muted, modifier)
    TripTime.Past -> Sign(Icons.Rounded.Check, "Over", palette.muted, modifier)
}

@Composable
private fun Sign(icon: ImageVector, words: String, color: Color, modifier: Modifier) = Column(modifier, Arrangement.spacedBy(4.dp), Alignment.CenterHorizontally) {
    Icon(icon, null, Modifier.size(26.dp), color)
    Text(words, style = Small, fontWeight = FontWeight.SemiBold, color = color, maxLines = 1)
}
