package com.roopesh.togetherwhere.ui

import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import android.net.Uri
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.automirrored.rounded.OpenInNew
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.ConfirmationNumber
import androidx.compose.material.icons.rounded.ContentCopy
import androidx.compose.material.icons.rounded.ContentPaste
import androidx.compose.material.icons.rounded.Directions
import androidx.compose.material.icons.rounded.DirectionsCar
import androidx.compose.material.icons.rounded.Edit
import androidx.compose.material.icons.rounded.Flight
import androidx.compose.material.icons.rounded.Hotel
import androidx.compose.material.icons.rounded.Link
import androidx.compose.material.icons.rounded.Lock
import androidx.compose.material.icons.rounded.Photo
import androidx.compose.material.icons.rounded.Sms
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DatePicker
import androidx.compose.material3.DatePickerDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.SelectableDates
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TimePicker
import androidx.compose.material3.rememberDatePickerState
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.material3.rememberTimePickerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.navigation.NavHostController
import com.roopesh.togetherwhere.AppViewModel
import com.roopesh.togetherwhere.addPacking
import com.roopesh.togetherwhere.addPhotos
import com.roopesh.togetherwhere.data.Booking
import com.roopesh.togetherwhere.data.BookingKind
import com.roopesh.togetherwhere.data.Member
import com.roopesh.togetherwhere.data.PackingItem
import com.roopesh.togetherwhere.data.PlaceFinder
import com.roopesh.togetherwhere.data.Trip
import com.roopesh.togetherwhere.data.clock
import com.roopesh.togetherwhere.data.findLink
import com.roopesh.togetherwhere.data.linkService
import com.roopesh.togetherwhere.data.spotKey
import com.roopesh.togetherwhere.data.time
import com.roopesh.togetherwhere.deleteBooking
import com.roopesh.togetherwhere.deletePacking
import com.roopesh.togetherwhere.deletePhotos
import com.roopesh.togetherwhere.saveBooking
import com.roopesh.togetherwhere.setBringing
import com.roopesh.togetherwhere.setChatLink
import com.roopesh.togetherwhere.shown
import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import kotlin.math.min
import kotlinx.serialization.json.add

// Pieces

@Composable
fun Problem(text: String?) {
    if (text != null) Text(text, color = palette.danger, fontWeight = FontWeight.SemiBold)
}

/** A place for a link, with a button that pastes one or clears it. [pastes] is off when the page has a big Paste button of its own. */
@Composable
private fun LinkField(value: String, onChange: (String) -> Unit, label: String, canPaste: Boolean, pastes: Boolean = true) {
    val context = LocalContext.current
    val end: (@Composable () -> Unit)? = when {
        value.isNotEmpty() -> { { IconButton({ onChange("") }) { Icon(Icons.Rounded.Close, "Clear the link", tint = palette.muted) } } }
        canPaste && pastes -> { { TextButton({ pasted(context)?.let { onChange(findLink(it) ?: it) } }, Modifier.padding(end = 4.dp)) { Text("Paste", fontWeight = FontWeight.SemiBold) } } }
        else -> null
    }
    BoxField(value, onChange, label, "Paste or type it", KeyboardCapitalization.None, KeyboardType.Uri, end = end)
    if (value.isNotEmpty() && findLink(value) == null) GroupNote("That isn't a link yet. It starts with https://", palette.danger)
}

/** Whether there is something to paste. Android only says so while the app is in front, so this looks again on every return. */
@Composable
private fun canPaste(empty: Boolean): Boolean {
    val context = LocalContext.current
    val inFront = LocalWindowInfo.current.isWindowFocused
    return remember(inFront, empty) { inFront && hasLinkToPaste(context) }
}

/** A row's symbol, with whoever added the thing on its corner */
@Composable
private fun Badge(icon: ImageVector, friend: Friend) {
    Box(Modifier.padding(end = 4.dp).clearAndSetSemantics {}) {
        RowIcon(icon, 48.dp)
        Avatar(friend, 24.dp, Modifier.align(Alignment.BottomEnd).offset(6.dp, 4.dp), ring = palette.panel)
    }
}

@Composable
private fun Chevron() = Icon(Icons.AutoMirrored.Rounded.KeyboardArrowRight, null, tint = palette.muted)

/** A row that shows what else can be done with it when it's held. Each action has a name, and whether it takes something away. */
@Composable
private fun WithMenu(actions: List<Triple<String, Boolean, () -> Unit>>, row: @Composable (hold: (() -> Unit)?) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Box {
        row(if (actions.isEmpty()) null else { { open = true } })
        DropdownMenu(open, { open = false }) {
            actions.forEach { (title, removes, act) -> DropdownMenuItem({ Text(title, color = if (removes) palette.danger else palette.ink) }, { open = false; act() }) }
        }
    }
}

// Chat

/** An app a group can chat in, and where its invite link is */
private class ChatApp(val name: String, val id: String, val how: String)

private val chatApps = listOf(
    ChatApp("WhatsApp", "com.whatsapp", "In WhatsApp, open the group's info, choose Invite via link, then Copy link."),
    ChatApp("Telegram", "org.telegram.messenger", "In Telegram, open the group's info, then copy its invite link."),
    ChatApp("Signal", "org.thoughtcrime.securesms", "In Signal, open the group's settings, turn on Group link, then copy it."),
    ChatApp("Another app", "", "In your group's app, look for the group's invite link and copy it."),
)

/** Picks the app the group chats in */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ChatSheet(app: AppViewModel, nav: NavHostController, trip: Trip, close: () -> Unit) {
    val context = LocalContext.current
    ModalBottomSheet(close, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true), containerColor = palette.sheet, contentColor = palette.ink) {
        Column(Modifier.verticalScroll(rememberScrollState()).padding(start = 16.dp, end = 16.dp, bottom = 24.dp), Arrangement.spacedBy(10.dp)) {
            Text("Group chat", Modifier.padding(horizontal = 16.dp), style = Small.copy(fontSize = 15.sp))
            Text("Where does your group chat?", Modifier.padding(start = 16.dp, end = 16.dp, bottom = 6.dp).semantics { heading() }, style = Title.copy(fontSize = 22.sp, lineHeight = 28.sp))
            RowGroup(chatApps, 68.dp) { one ->
                GroupRow(one.name, start = { ServiceIcon(one.name, Icons.Rounded.Link) }, end = { Chevron() }) { close(); nav.navigate("chat/${trip.id}/${one.name}") }
            }
            GroupTitle("No group link needed")
            RowGroup(listOf(Unit)) {
                GroupRow("Messages", notes = listOf("Start a new group text"), start = { RowIcon(Icons.Rounded.Sms) }, end = { Chevron() }) {
                    if (!startGroupText(context, inviteText(trip))) app.notice = "This phone can't send texts"
                }
            }
            if (trip.chatUrl != null) TextButton({ app.setChatLink(trip, null, close) }) { Text("Remove the chat link", color = palette.danger) }
        }
    }
}

/** One page whose big button is always the next thing to do: open the app, paste the link, add it */
@Composable
fun ChatLinkScreen(app: AppViewModel, nav: NavHostController, trip: Trip, name: String) {
    val context = LocalContext.current
    val chat = chatApps.firstOrNull { it.name == name } ?: chatApps.last()
    var text by rememberSaveable { mutableStateOf(if (app.demoScreen == "chatadd") "https://chat.whatsapp.com/Kd82h" else "") }
    val link = findLink(text)
    val copied = canPaste(text.isEmpty()) || app.demoScreen == "chatpaste"
    BarPage(chat.name, { nav.popBackStack() }, foot = {
        when {
            text.isNotEmpty() -> BigButton("Add for everyone", { link?.let { app.setChatLink(trip, it) { nav.popBackStack() } } }, busy = app.busy, enabled = link != null)
            copied -> {
                if (chat.id.isNotEmpty()) TextButton({ openApp(context, chat.id) }, Modifier.fillMaxWidth().heightIn(min = 48.dp)) { Text("Open ${chat.name} again", fontSize = 16.sp, fontWeight = FontWeight.SemiBold) }
                BigButton("Paste", { pasted(context)?.let { text = findLink(it) ?: it } }, icon = Icons.Rounded.ContentPaste)
            }
            chat.id.isNotEmpty() -> BigButton("Open ${chat.name}", { openApp(context, chat.id) }, icon = Icons.AutoMirrored.Rounded.OpenInNew)
        }
    }) {
        Column(Modifier.fillMaxWidth().padding(start = 14.dp, end = 14.dp, top = 24.dp, bottom = 14.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            ServiceIcon(chat.name, Icons.Rounded.Link, 76.dp)
            Text(if (link != null) "Ready to add" else if (copied) "Link copied" else "Copy your group's link", Modifier.padding(top = 18.dp, bottom = 6.dp), style = Title.copy(fontSize = 24.sp, lineHeight = 30.sp), textAlign = TextAlign.Center)
            Text(
                if (link != null) "Everyone on the trip can then open the group from Chat." else if (copied) "Paste it to add your group." else chat.how,
                style = Body.copy(fontSize = 17.sp, lineHeight = 23.sp), textAlign = TextAlign.Center,
            )
        }
        LinkField(text, { text = it }, "Group link", copied, pastes = false)
    }
}

// Photos

@Composable
fun PhotosScreen(app: AppViewModel, nav: NavHostController, trip: Trip) {
    val context = LocalContext.current
    val me = trip.me(app.userId) ?: return
    val friends = trip.friends(app.userId)
    val albums = app.shown(trip, trip.photos).sortedWith(compareBy({ it.createdAt }, { it.id }))
    BarPage("Photos", { nav.popBackStack() }, fab = "Add photo link" to { nav.navigate("addphoto/${trip.id}") }) {
        if (albums.isEmpty()) EmptyPage(Icons.Rounded.Photo, "No albums yet", "Make a shared album in Google Photos, iCloud or anywhere else, then add its link here.")
        else {
            RowGroup(albums, 78.dp) { album ->
                val service = linkService(album.url)
                val who = friends.of(album.addedBy)
                WithMenu(listOfNotNull(
                    Triple("Copy link", false) { if (copy(context, "Album link", album.url)) app.notice = "Link copied" },
                    if (album.addedBy == me.id || me.role == "organizer") Triple("Remove", true) { app.deletePhotos(trip, album) } else null,
                )) { hold ->
                    GroupRow(
                        album.name, notes = listOf("${who.name}, on $service"), start = { ServiceIcon(service, Icons.Rounded.Photo, 48.dp) },
                        end = { Row(verticalAlignment = Alignment.CenterVertically) { Avatar(who, 28.dp, Modifier.clearAndSetSemantics {}); Chevron() } }, hold = hold, clickLabel = "Open the album",
                    ) { openPage(context, album.url) }
                }
            }
            GroupNote("Hold yours to remove it. Photos stay in their own albums.")
        }
    }
}

@Composable
fun AddPhotosScreen(app: AppViewModel, nav: NavHostController, trip: Trip) {
    val me = trip.me(app.userId) ?: return
    var text by rememberSaveable { mutableStateOf("") }
    var name by rememberSaveable { mutableStateOf("") }
    if (app.demoScreen == "addphoto") LaunchedEffect(Unit) { text = "https://photos.app.goo.gl/b3Lk9"; name = "Beach day" }
    ClearsWordNote(app, name)
    val link = findLink(text)
    BarPage("Add photo link", { nav.popBackStack() }, close = true, action = {
        BarAction("Add", link != null && name.isNotBlank(), app.busy) { if (link != null) app.addPhotos(trip, me, name.trim(), link) { nav.popBackStack() } }
    }) {
        if (link != null) Row(Modifier.padding(vertical = 8.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
            ServiceIcon(linkService(link), Icons.Rounded.Photo)
            Text(linkService(link), style = RowTitle)
        }
        LinkField(text, { text = it }, "Album link", canPaste(text.isEmpty()))
        BoxField(name, { name = it.take(60) }, "Name", "Beach day")
        if (app.wordRefused) WordNote()
        else GroupNote("Turn on link sharing in the album so your friends can open it. Anyone with the link can see the photos.")
    }
}

// Bookings

val BookingKind.icon: ImageVector get() = when (this) {
    BookingKind.Stay -> Icons.Rounded.Hotel
    BookingKind.Flight -> Icons.Rounded.Flight
    BookingKind.Car -> Icons.Rounded.DirectionsCar
    BookingKind.Other -> Icons.Rounded.ConfirmationNumber
}

/** The bookings on a map, with a card that lists them or shows the one that was tapped */
@Composable
fun BookingsScreen(app: AppViewModel, nav: NavHostController, trip: Trip) {
    val context = LocalContext.current
    val me = trip.me(app.userId) ?: return
    val friends = trip.friends(app.userId)
    val bookings = app.shown(trip, trip.bookings).sortedWith(compareBy({ it.startDay }, { it.startTime.orEmpty() }, { it.id }))
    var open by rememberSaveable { mutableStateOf(if (app.demoScreen == "house") bookings.first { it.kind == BookingKind.Stay }.id else null) }
    val booking = bookings.firstOrNull { it.id == open }
    val streets = hasStreets()
    LaunchedEffect(bookings.mapNotNull { it.spotKey }, streets) {
        if (app.demoScreen != null) return@LaunchedEffect PlaceFinder.useSamples()
        // Our own map has no streets to show them on
        if (streets) bookings.forEach { one -> one.spotKey?.let { PlaceFinder.find(context, it, one.address.orEmpty(), trip.place) } }
    }
    // One pin for each address, with a symbol for every booking there
    val pins = if (!streets) emptyList() else bookings.groupBy { it.spotKey }.mapNotNull { (key, here) ->
        val spot = key?.let(PlaceFinder.spots::get) ?: return@mapNotNull null
        val stay = here.firstOrNull { it.kind == BookingKind.Stay }
        val name = stay?.name ?: here[0].address.orEmpty().substringBefore(',')
        MapPin(key, name, spot.lat, spot.lon, null, size = if (key == booking?.spotKey) 62.dp else 48.dp, lead = stay != null, named = true, icons = here.map { it.kind.icon }.distinct())
    }
    val add = { nav.navigate("booking/${trip.id}") }
    BackHandler(booking != null) { open = null }
    Box(Modifier.fillMaxSize()) {
        MapPage(
            pins.ifEmpty { spots(app, trip) }, near = if (pins.isEmpty()) 9.0 else 12.0, focus = booking?.spotKey,
            tap = { key -> bookings.firstOrNull { it.spotKey == key }?.let { open = it.id } },
            head = {
                if (booking != null) ClosableHead(booking.name, "${booking.kind.label}, ${booking.whenText()}") { open = null }
                else Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text("Bookings", Modifier.semantics { heading() }, style = Heading)
                    Text("Stays, flights and cars, for everyone or just for you.", style = Body)
                }
            },
        ) {
            if (booking != null) BookingDetail(app, nav, trip, booking, me, friends) { open = null }
            else if (bookings.isEmpty()) {
                Text("Add where you stay and how you get there. With an address, a booking shows on the map.", style = Body)
                BigButton("Add booking", add, icon = Icons.Rounded.Add)
            } else RowGroup(bookings, 82.dp) { one ->
                GroupRow(
                    one.name, notes = listOfNotNull(one.whenText(), "Confirmation ${one.confirmation}".takeIf { one.confirmation.isNotEmpty() }, "Only you see this".takeIf { !one.everyone }),
                    start = { Badge(one.kind.icon, friends.of(one.addedBy)) }, end = { Chevron() }, clickLabel = "Show it",
                ) { open = one.id }
            }
        }
        TopButtons {
            RoundButton(Icons.AutoMirrored.Rounded.ArrowBack, "Back", { if (booking != null) open = null else nav.popBackStack() })
            Gap()
            if (booking == null) RoundButton(Icons.Rounded.Add, "Add booking", add)
        }
    }
}

@Composable
private fun BookingDetail(app: AppViewModel, nav: NavHostController, trip: Trip, booking: Booking, me: Member, friends: Map<String, Friend>, close: () -> Unit) {
    val context = LocalContext.current
    val mine = booking.addedBy == me.id
    val address = booking.address?.trim().orEmpty()
    val facts = listOf("Address" to address, "Confirmation" to booking.confirmation).filter { it.second.isNotEmpty() }
    if (facts.isNotEmpty()) RowGroup(facts) { (title, value) ->
        Row(Modifier.fillMaxWidth().padding(start = 16.dp, end = 6.dp, top = 8.dp, bottom = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f), Arrangement.spacedBy(2.dp)) {
                Text(title, style = Small)
                SelectionContainer { Text(value, style = RowTitle, fontWeight = FontWeight.Medium) }
            }
            IconButton({ if (copy(context, title, value)) app.notice = "$title copied" }) { Icon(Icons.Rounded.ContentCopy, "Copy ${title.lowercase()}", tint = palette.onTint) }
        }
    }
    if (address.isNotEmpty()) Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        BigButton("Directions", { openDirections(context, address) }, icon = Icons.Rounded.Directions)
        Text("Directions open in Google Maps.", style = Small)
    }
    if (mine) BigButton("Edit booking", { nav.navigate("booking/${trip.id}?booking=${booking.id}") }, look = Look.Tint, icon = Icons.Rounded.Edit)
    Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
        if (!booking.everyone) Icon(Icons.Rounded.Lock, null, Modifier.size(16.dp), palette.muted)
        Text(if (!booking.everyone) "Only you see this." else if (mine) "Everyone on the trip sees this." else "Added by ${friends.of(booking.addedBy).name}.", Modifier.weight(1f), style = Small)
        if (!mine && me.role == "organizer") TextButton({ app.deleteBooking(trip, booking); close() }) { Text("Remove", color = palette.danger, fontWeight = FontWeight.SemiBold) }
    }
}

/** Adds a booking, or changes the one with this id */
@Composable
fun BookingScreen(app: AppViewModel, nav: NavHostController, trip: Trip, id: String?) {
    val me = trip.me(app.userId) ?: return
    // As it was when the page opened: a reload shouldn't change what someone is typing
    val old = remember { trip.bookings.firstOrNull { it.id == id } }
    val first = remember { old?.startDay ?: trip.startDate ?: app.sums[trip.id]?.bestDates?.firstOrNull()?.startDate ?: "${LocalDate.now()}" }
    var kind by rememberSaveable { mutableStateOf(old?.kind ?: BookingKind.Stay) }
    var name by rememberSaveable { mutableStateOf(old?.name.orEmpty()) }
    var start by rememberSaveable { mutableStateOf(first) }
    var end by rememberSaveable { mutableStateOf(old?.endDay ?: if (old == null) "${LocalDate.parse(first).plusDays(trip.nights.toLong())}" else first) }
    var time by rememberSaveable { mutableStateOf(old?.startTime ?: "12:00:00") }
    var confirmation by rememberSaveable { mutableStateOf(old?.confirmation.orEmpty()) }
    var address by rememberSaveable { mutableStateOf(old?.address.orEmpty()) }
    var everyone by rememberSaveable { mutableStateOf(old?.everyone ?: true) }
    ClearsWordNote(app, name, address, "$everyone")
    // Once someone has said who sees it, the kind no longer changes that
    var saidWho by rememberSaveable { mutableStateOf(old != null) }
    var choosing by remember { mutableStateOf(false) }
    val stay = kind == BookingKind.Stay
    BarPage(if (old == null) "Add booking" else "Edit booking", { nav.popBackStack() }, close = true, action = {
        BarAction(if (old == null) "Add" else "Save", name.isNotBlank(), app.busy) {
            app.saveBooking(
                trip,
                Booking(
                    old?.id.orEmpty(), me.id, kind, name.trim(), start, time.takeIf { !stay }, maxOf(start, end).takeIf { stay }, confirmation.trim(),
                    address.trim().takeIf { it.isNotEmpty() || old?.address != null }, everyone,
                ),
            ) { nav.popBackStack() }
        }
    }) {
        Panel {
            Column(Modifier.padding(start = 16.dp, end = 8.dp, top = 4.dp, bottom = 4.dp)) {
                Box {
                    PickRow("Kind", kind.label) { choosing = true }
                    DropdownMenu(choosing, { choosing = false }) {
                        BookingKind.entries.forEach { one ->
                            DropdownMenuItem({ Text(one.label) }, { choosing = false; kind = one; if (!saidWho) everyone = one != BookingKind.Flight }, leadingIcon = { Icon(one.icon, null) })
                        }
                    }
                }
                if (stay) {
                    DayRow("Check in", start) { start = it; if (end < it) end = it }
                    DayRow("Check out", end, first = start) { end = it }
                } else {
                    DayRow("Day", start) { start = it }
                    TimeRow("Time", time) { time = it }
                }
            }
        }
        BoxField(name, { name = it.take(60) }, "Name", kind.example)
        BoxField(address, { address = it.take(200) }, "Address or airport (optional)", words = KeyboardCapitalization.Words)
        BoxField(confirmation, { confirmation = it.take(40) }, "Confirmation number (optional)", words = KeyboardCapitalization.Characters)
        if (app.wordRefused) WordNote()
        else GroupNote("With an address or an airport, it shows on the map with directions. Use the confirmation number from your email, and leave out passport and card numbers.")
        Panel {
            Row(
                Modifier.toggleable(!everyone, role = Role.Switch) { everyone = !it; saidWho = true }.heightIn(min = 56.dp).padding(horizontal = 16.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text("Only I can see it", Modifier.weight(1f), style = RowTitle, fontWeight = FontWeight.Medium)
                Switch(!everyone, null)
            }
        }
        GroupNote(if (everyone) "Everyone on the trip can see it." else "Turn this off to share it with everyone on the trip.")
        if (old != null) TextButton({ app.deleteBooking(trip, old); nav.popBackStack() }) { Text("Remove booking", color = palette.danger, fontWeight = FontWeight.SemiBold) }
    }
}

@Composable
private fun PickRow(title: String, value: String, onClick: () -> Unit) {
    Row(Modifier.fillMaxWidth().clickable(onClick = onClick).heightIn(min = 50.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(title, Modifier.weight(1f), style = RowTitle)
        Box(Modifier.clip(RoundedCornerShape(12.dp)).background(palette.tint).padding(horizontal = 12.dp, vertical = 7.dp)) { Text(value, style = RowTitle, color = palette.onTint) }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun DayRow(title: String, day: String, first: String? = null, pick: (String) -> Unit) {
    var open by remember { mutableStateOf(false) }
    PickRow(title, LocalDate.parse(day).format(DateTimeFormatter.ofPattern("MMM d, yyyy"))) { open = true }
    if (open) {
        fun millis(day: String) = LocalDate.parse(day).atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli()
        val state = rememberDatePickerState(millis(day), selectableDates = object : SelectableDates {
            override fun isSelectableDate(utcTimeMillis: Long) = first == null || utcTimeMillis >= millis(first)
        })
        DatePickerDialog(
            { open = false },
            confirmButton = {
                TextButton({ state.selectedDateMillis?.let { pick("${Instant.ofEpochMilli(it).atZone(ZoneOffset.UTC).toLocalDate()}") }; open = false }) { Text("Done") }
            },
            dismissButton = { TextButton({ open = false }) { Text("Cancel") } },
        ) { DatePicker(state) }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun TimeRow(title: String, time: String, pick: (String) -> Unit) {
    var open by remember { mutableStateOf(false) }
    val now = LocalTime.parse(time)
    PickRow(title, clock(now)) { open = true }
    if (open) {
        val state = rememberTimePickerState(now.hour, now.minute)
        AlertDialog(
            onDismissRequest = { open = false },
            text = { Box(Modifier.fillMaxWidth(), Alignment.Center) { TimePicker(state) } },
            confirmButton = { TextButton({ pick(LocalTime.of(state.hour, state.minute).format(DateTimeFormatter.ISO_LOCAL_TIME)); open = false }) { Text("Done") } },
            dismissButton = { TextButton({ open = false }) { Text("Cancel") } },
        )
    }
}

// Who brings what

@Composable
fun PackingScreen(app: AppViewModel, nav: NavHostController, trip: Trip) {
    val me = trip.me(app.userId) ?: return
    val friends = trip.friends(app.userId)
    val items = app.shown(trip, trip.packing).sortedWith(compareBy({ it.createdAt }, { it.id }))
    val (needed, taken) = items.partition { it.broughtBy == null }
    var new by rememberSaveable { mutableStateOf("") }
    // Put back in the box because of a word in it
    var refused by remember { mutableStateOf("") }
    val add = {
        val clean = new.trim()
        if (clean.isNotEmpty()) {
            app.addPacking(trip, me, clean) {
                app.wordRefused = true
                if (new.isEmpty()) { refused = clean; new = clean }
            }
            new = ""
        }
    }
    DisposableEffect(Unit) { onDispose { app.wordRefused = false } }
    BarPage("Packing", { nav.popBackStack() }) {
        if (needed.isNotEmpty()) {
            GroupTitle("Still needed")
            RowGroup(needed) { PackingRow(app, trip, it, friends, me) }
        }
        BoxField(new, { new = it.take(60); if (new != refused) { app.wordRefused = false; refused = "" } }, "Add something", done = add, end = if (new.isBlank()) null else { { IconButton(add) { Icon(Icons.Rounded.Add, "Add", tint = palette.onTint) } } })
        if (app.wordRefused) WordNote() else if (items.isEmpty()) GroupNote("List what the group needs. Friends tap the things they can bring.")
        if (taken.isNotEmpty()) {
            GroupTitle("Taken care of")
            RowGroup(taken, 62.dp) { PackingRow(app, trip, it, friends, me) }
            GroupNote("Hold something to change or remove it.")
        }
    }
}

@Composable
private fun PackingRow(app: AppViewModel, trip: Trip, item: PackingItem, friends: Map<String, Friend>, me: Member) {
    val who = item.broughtBy?.let(friends::of)
    WithMenu(listOfNotNull(
        if (item.broughtBy == me.id) Triple("I can't bring it", false) { app.setBringing(trip, item, null) } else null,
        if (item.addedBy == me.id || me.role == "organizer") Triple("Remove", true) { app.deletePacking(trip, item) } else null,
    )) { hold ->
        GroupRow(
            item.name, start = if (who == null) null else { { Avatar(who, 32.dp, Modifier.clearAndSetSemantics {}) } }, hold = hold,
            end = {
                if (who != null) Text(who.name, style = Body)
                else SmallButton("I'll bring it", { app.setBringing(trip, item, me) }, Modifier.semantics { contentDescription = "I'll bring: ${item.name}" }, look = Look.Tint)
            },
        )
    }
}
