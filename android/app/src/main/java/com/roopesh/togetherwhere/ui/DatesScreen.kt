package com.roopesh.togetherwhere.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowLeft
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.rounded.Event
import androidx.compose.material3.DatePicker
import androidx.compose.material3.DatePickerDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.SelectableDates
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberDatePickerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.roopesh.togetherwhere.AppViewModel
import com.roopesh.togetherwhere.data.Member
import com.roopesh.togetherwhere.data.Trip
import com.roopesh.togetherwhere.data.TripSums
import com.roopesh.togetherwhere.data.dateRange
import com.roopesh.togetherwhere.data.nameList
import com.roopesh.togetherwhere.data.plural
import com.roopesh.togetherwhere.data.reminder
import com.roopesh.togetherwhere.data.waitingFor
import java.time.DayOfWeek
import java.time.Instant
import java.time.LocalDate
import java.time.YearMonth
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import java.time.format.TextStyle as DayStyle
import java.time.temporal.WeekFields
import java.util.Locale

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun DatesView(app: AppViewModel, trip: Trip, sums: TripSums, me: Member) {
    val friends = trip.friends(app.userId)
    val people = trip.people.map(friends::of)
    val iOrganize = me.role == "organizer"
    val best = sums.bestDates.firstOrNull()
    val start = trip.start ?: best?.start
    val end = start?.plusDays(trip.nights.toLong())
    val today = LocalDate.now()
    // Opens on the month that matters, then stays where the person leaves it
    var picked by rememberSaveable { mutableStateOf<String?>(null) }
    val month = picked?.let(YearMonth::parse) ?: YearMonth.from(start ?: today)
    var choosing by remember { mutableStateOf(false) }

    PanelPage {
        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text("When are you free?", style = Heading)
            Text("Tap the days that work for you.", style = Body)
        }
        FlowRow(horizontalArrangement = Arrangement.spacedBy(14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            people.forEach {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Box(Modifier.size(12.dp).clip(RoundedCornerShape(3.dp)).background(it.color))
                    Text(it.name, style = Small, color = palette.ink)
                }
            }
        }
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(month.format(DateTimeFormatter.ofPattern("MMMM yyyy")), Modifier.weight(1f), style = Title)
            IconButton({ picked = "${month.minusMonths(1)}" }, enabled = month > YearMonth.from(today)) { Icon(Icons.AutoMirrored.Rounded.KeyboardArrowLeft, "Earlier month") }
            IconButton({ picked = "${month.plusMonths(1)}" }) { Icon(Icons.AutoMirrored.Rounded.KeyboardArrowRight, "Later month") }
        }
        Calendar(month, start, end) { day, inTrip, shape ->
            val mine = me.isFree(day)
            val free = people.filter { trip.member(it.id)?.isFree(day) == true }
            val past = day < today
            Column(
                Modifier.fillMaxWidth().height(56.dp).clip(shape)
                    .background(if (inTrip) palette.chosen else Color.Transparent)
                    .toggleable(mine, enabled = !past, role = Role.Checkbox) { app.toggleDay(trip, me, day) }
                    .semantics {
                        contentDescription = day.format(DateTimeFormatter.ofPattern("MMMM d")) + ", ${free.size} of ${people.size} free" + if (mine) ", including you" else ""
                    }
                    .padding(start = 6.dp, end = 6.dp, top = 6.dp, bottom = 8.dp)
                    .alpha(if (past) 0.4f else 1f),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.SpaceBetween,
            ) {
                Text("${day.dayOfMonth}", fontSize = 17.sp, fontWeight = FontWeight.SemiBold, color = if (inTrip) Color.White else palette.ink)
                Strap(people, { it in free }, Modifier.fillMaxWidth().height(10.dp), off = if (inTrip) Color.White.copy(alpha = 0.28f) else palette.notYet, gap = 1.dp)
            }
        }
        Row(Modifier.padding(top = 6.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Column(Modifier.weight(1f)) {
                Text(start?.let { dateRange(it, trip.nights) } ?: "No match yet", style = Title)
                val note = datesNote(trip, sums, app.userId)
                Text(if (iOrganize || trip.start != null) note else "$note. ${organizerName(trip, app.userId)} sets the dates.", style = Small)
            }
            if (iOrganize) SmallButton(if (trip.start == null) "Set dates" else "Change", { choosing = true })
        }
        val context = LocalContext.current
        if (trip.start != null) BigButton("Add to calendar", { if (!addToCalendar(context, trip)) app.notice = "This phone has no calendar app" }, icon = Icons.Rounded.Event)
        // A ready-written message for the friends who haven't marked any day
        val waiting = trip.waitingFor(me).map(friends::of)
        if (waiting.isNotEmpty()) Panel {
            Row(Modifier.padding(12.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
                Avatars(waiting, 34.dp, Modifier.clearAndSetSemantics {}, most = 3, ring = palette.panel)
                val names = waiting.map { it.name }
                Text("Waiting for ${if (names.size > 3) plural(names.size, "friend") else nameList(names)}", Modifier.weight(1f), fontSize = 16.sp, fontWeight = FontWeight.SemiBold)
                SmallButton("Remind", { shareText(context, trip.reminder(names)) }, look = Look.Tint)
            }
        }
    }
    if (choosing) ChooseDates(app, trip, sums) { choosing = false }
}

/** A month of days. The trip's days join up into one band. */
@Composable
private fun Calendar(month: YearMonth, start: LocalDate?, end: LocalDate?, cell: @Composable (LocalDate, Boolean, RoundedCornerShape) -> Unit) {
    val firstDay: DayOfWeek = WeekFields.of(Locale.getDefault()).firstDayOfWeek
    val week = List(7) { firstDay.plus(it.toLong()) }
    val blanks = week.indexOf(month.atDay(1).dayOfWeek)
    val cells = List<LocalDate?>(blanks) { null } + List(month.lengthOfMonth()) { month.atDay(it + 1) }
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Row {
            week.forEach { Text(it.getDisplayName(DayStyle.SHORT, Locale.getDefault()), Modifier.weight(1f), fontSize = 13.sp, color = palette.muted, textAlign = TextAlign.Center) }
        }
        cells.chunked(7).forEach { row ->
            Row {
                for (i in 0..6) {
                    val day = row.getOrNull(i)
                    Box(Modifier.weight(1f)) {
                        if (day != null) {
                            val inTrip = start != null && end != null && day in start..end
                            val left = if (!inTrip || day == start || i == 0) 14.dp else 0.dp
                            val right = if (!inTrip || day == end || i == 6) 14.dp else 0.dp
                            cell(day, inTrip, RoundedCornerShape(topStart = left, bottomStart = left, topEnd = right, bottomEnd = right))
                        }
                    }
                }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun ChooseDates(app: AppViewModel, trip: Trip, sums: TripSums, close: () -> Unit) {
    var calendar by remember { mutableStateOf(false) }
    val set = { day: LocalDate? -> app.setStart(trip, day); close() }
    if (!calendar) {
        ModalBottomSheet(close, containerColor = palette.sheet) {
            Column(Modifier.verticalScroll(rememberScrollState()).navigationBarsPadding().padding(horizontal = 20.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text("Set the dates", style = Title)
                Text(if (sums.bestDates.isEmpty()) "Nobody has marked ${trip.nights + 1} days in a row yet. You can still pick any day." else "These suit the most people.", style = Body)
                sums.bestDates.forEach { option ->
                    Surface({ set(option.start) }, Modifier.fillMaxWidth(), shape = RoundedCornerShape(20.dp), color = if (option.startDate == trip.startDate) palette.tint else palette.panel) {
                        Column(Modifier.padding(16.dp)) {
                            Text(dateRange(option.start, trip.nights), style = RowTitle)
                            Text("${option.freeMembers.size} of ${trip.people.size} free the whole time", style = Small)
                        }
                    }
                }
                BigButton("Pick another first day", { calendar = true }, Modifier.padding(top = 6.dp))
                if (trip.start != null) TextButton({ set(null) }, Modifier.align(Alignment.CenterHorizontally)) { Text("Clear the dates", color = palette.danger) }
                Spacer(Modifier.height(12.dp))
            }
        }
    } else {
        val today = LocalDate.now().atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli()
        val state = rememberDatePickerState(
            initialSelectedDateMillis = (trip.start ?: sums.bestDates.firstOrNull()?.start)?.atStartOfDay(ZoneOffset.UTC)?.toInstant()?.toEpochMilli(),
            selectableDates = object : SelectableDates {
                override fun isSelectableDate(utcTimeMillis: Long) = utcTimeMillis >= today
            },
        )
        DatePickerDialog(
            onDismissRequest = close,
            confirmButton = {
                TextButton({ state.selectedDateMillis?.let { set(Instant.ofEpochMilli(it).atZone(ZoneOffset.UTC).toLocalDate()) } }, enabled = state.selectedDateMillis != null) { Text("Set dates") }
            },
            dismissButton = { TextButton(close) { Text("Cancel") } },
        ) { DatePicker(state) }
    }
}
