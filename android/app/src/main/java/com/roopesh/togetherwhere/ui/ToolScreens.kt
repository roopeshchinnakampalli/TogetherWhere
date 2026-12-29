package com.roopesh.togetherwhere.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.Backpack
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.ConfirmationNumber
import androidx.compose.material.icons.rounded.DirectionsCar
import androidx.compose.material.icons.rounded.Flight
import androidx.compose.material.icons.rounded.Group
import androidx.compose.material.icons.rounded.Hotel
import androidx.compose.material.icons.rounded.Lock
import androidx.compose.material.icons.rounded.MoreHoriz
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
import androidx.compose.material3.SelectableDates
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TimePicker
import androidx.compose.material3.rememberDatePickerState
import androidx.compose.material3.rememberTimePickerState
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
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
import com.roopesh.togetherwhere.data.Trip
import com.roopesh.togetherwhere.data.clock
import com.roopesh.togetherwhere.data.findLink
import com.roopesh.togetherwhere.data.linkService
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

/** Four tiles under the trip's name */
@Composable
fun ToolTiles(app: AppViewModel, nav: NavHostController, trip: Trip) {
    val context = LocalContext.current
    val needed = app.shown(trip, trip.packing).count { it.broughtBy == null }
    Row(horizontalArrangement = Arrangement.spacedBy(9.dp)) {
        // Straight to the group once its link is there
        Tile("Chat", Icons.Rounded.Sms) { trip.chatUrl?.let { openPage(context, it) } ?: nav.navigate("chat/${trip.id}") }
        Tile("Photos", Icons.Rounded.Photo) { nav.navigate("photos/${trip.id}") }
        Tile("Bookings", Icons.Rounded.Flight) { nav.navigate("bookings/${trip.id}") }
        Tile("Packing", Icons.Rounded.Backpack, needed) { nav.navigate("packing/${trip.id}") }
    }
}

@Composable
private fun RowScope.Tile(title: String, icon: ImageVector, count: Int = 0, onClick: () -> Unit) {
    Surface(
        onClick, Modifier.weight(1f).heightIn(min = 72.dp).semantics { if (count > 0) stateDescription = "$count still needed" },
        shape = RoundedCornerShape(20.dp), color = palette.tint, contentColor = palette.onTint,
    ) {
        Box(Modifier.heightIn(min = 72.dp)) {
            Column(Modifier.align(Alignment.Center).padding(horizontal = 2.dp), Arrangement.spacedBy(5.dp), Alignment.CenterHorizontally) {
                Icon(icon, null, Modifier.size(26.dp))
                Text(title, fontSize = 14.sp, lineHeight = 18.sp, fontWeight = FontWeight.SemiBold, color = palette.ink, maxLines = 1)
            }
            if (count > 0) Box(
                Modifier.align(Alignment.TopEnd).padding(5.dp).clip(CircleShape).background(palette.tint).padding(2.dp)
                    .clip(CircleShape).background(palette.hot).widthIn(min = 20.dp).heightIn(min = 20.dp).padding(horizontal = 5.dp).clearAndSetSemantics {},
                Alignment.Center,
            ) { Text("$count", fontSize = 13.sp, lineHeight = 20.sp, fontWeight = FontWeight.Bold, color = palette.onHot) }
        }
    }
}

// Pieces

@Composable
private fun ToolPage(nav: NavHostController, title: String, note: String, close: Boolean = false, content: @Composable ColumnScope.() -> Unit) {
    Box(Modifier.fillMaxSize()) {
        PanelPage {
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(title, style = Heading)
                Text(note, style = Body)
            }
            content()
        }
        TopButtons {
            RoundButton(if (close) Icons.Rounded.Close else Icons.AutoMirrored.Rounded.ArrowBack, if (close) "Close" else "Back", { nav.popBackStack() })
        }
    }
}

@Composable
private fun Labelled(title: String, content: @Composable ColumnScope.() -> Unit) = Column(verticalArrangement = Arrangement.spacedBy(9.dp)) {
    Text(title, style = RowTitle)
    content()
}

@Composable
fun Problem(text: String?) {
    if (text != null) Text(text, color = palette.danger, fontWeight = FontWeight.SemiBold)
}

/** A row of choices, one of them on */
@Composable
fun <T> Segments(options: List<Triple<T, String, ImageVector?>>, chosen: T, choose: (T) -> Unit) {
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        options.forEach { (value, title, icon) ->
            val on = value == chosen
            val words = if (on) Color.White else palette.ink
            Row(
                Modifier.weight(1f).clip(RoundedCornerShape(18.dp)).background(if (on) palette.chosen else palette.field)
                    .selectable(on, role = Role.RadioButton) { choose(value) }.heightIn(min = 48.dp).padding(horizontal = 4.dp),
                Arrangement.spacedBy(5.dp, Alignment.CenterHorizontally), Alignment.CenterVertically,
            ) {
                if (icon != null) Icon(icon, null, Modifier.size(18.dp), words)
                Text(title, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = words, maxLines = 1)
            }
        }
    }
}

/** A place for a link. Paste shows inside it only while there is something to paste, then a button that clears it. */
@Composable
private fun LinkField(value: String, onChange: (String) -> Unit, label: String) {
    val context = LocalContext.current
    val link = findLink(value)
    // Android only says what was copied while the app is in front, so look again on every return
    val inFront = LocalWindowInfo.current.isWindowFocused
    val canPaste = remember(inFront, value.isEmpty()) { inFront && hasTextToPaste(context) }
    val end: (@Composable () -> Unit)? = when {
        value.isNotEmpty() -> { { IconButton({ onChange("") }) { Icon(Icons.Rounded.Close, "Clear the link", tint = palette.muted) } } }
        canPaste -> { { SmallButton("Paste", { pasted(context)?.let { onChange(findLink(it) ?: it) } }, look = Look.Tint) } }
        else -> null
    }
    Field(value, onChange, label, label, KeyboardCapitalization.None, end)
    // What the link opens, once it is one
    if (link != null) Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        Icon(Icons.Rounded.Check, null, Modifier.size(18.dp), palette.muted)
        Text(linkService(link), style = Small.copy(fontSize = 15.sp))
    }
}

/** A tinted square with an icon, and whoever added the thing on its corner */
@Composable
private fun Badge(icon: ImageVector, friend: Friend, size: Dp, ring: Color) {
    Box(Modifier.clearAndSetSemantics {}) {
        Box(Modifier.size(size).clip(RoundedCornerShape(size * 0.3f)).background(palette.tint), Alignment.Center) { Icon(icon, null, Modifier.size(size * 0.52f), palette.onTint) }
        Avatar(friend, 26.dp, Modifier.align(Alignment.BottomEnd).offset(6.dp, 4.dp), ring = ring)
    }
}

/** What else can be done with something. Each action has a name, and whether it takes something away. */
@Composable
private fun MoreMenu(name: String, actions: List<Triple<String, Boolean, () -> Unit>>) {
    if (actions.isEmpty()) return
    var open by remember { mutableStateOf(false) }
    Box {
        IconButton({ open = true }) { Icon(Icons.Rounded.MoreHoriz, "More for $name", tint = palette.muted) }
        DropdownMenu(open, { open = false }) {
            actions.forEach { (title, removes, act) -> DropdownMenuItem({ Text(title, color = if (removes) palette.danger else palette.ink) }, { open = false; act() }) }
        }
    }
}

// Chat

private val chatApps = listOf("WhatsApp" to "com.whatsapp", "Telegram" to "org.telegram.messenger", "Signal" to "org.thoughtcrime.securesms")

@Composable
fun ChatScreen(app: AppViewModel, nav: NavHostController, trip: Trip) {
    val context = LocalContext.current
    var text by rememberSaveable { mutableStateOf(trip.chatUrl.orEmpty()) }
    var missing by remember { mutableStateOf(false) }
    val done: () -> Unit = { nav.popBackStack() }
    ToolPage(nav, "Group chat", "Add your group's link once. After that, Chat opens the group for everyone.") {
        ChatStep(1, "Make a group", "Or use one you already have.") {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                chatApps.forEach { (name, id) ->
                    Surface({ openApp(context, id) }, Modifier.weight(1f).semantics { contentDescription = "Open $name" }, shape = CircleShape, color = palette.tint, contentColor = palette.onTint) {
                        Box(Modifier.heightIn(min = 44.dp), Alignment.Center) { Text(name, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, maxLines = 1) }
                    }
                }
            }
        }
        ChatStep(2, "Copy its invite link", "Look in the group's info.") {}
        ChatStep(3, "Paste the link here", null) {
            LinkField(text, { text = it; missing = false }, "Group link")
            Problem("That isn't a link yet. It starts with https://".takeIf { missing })
        }
        BigButton("Save for everyone", { findLink(text)?.let { app.setChatLink(trip, it, done) } ?: run { missing = true } }, busy = app.busy)
        if (trip.chatUrl != null) PanelRow("Remove the link", { app.setChatLink(trip, null, done) }, palette.danger)
        Surface({ if (!startGroupText(context, inviteText(trip))) app.notice = "This phone can't send texts" }, shape = RoundedCornerShape(24.dp), color = palette.panel, contentColor = palette.ink) {
            Row(Modifier.fillMaxWidth().padding(16.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
                Icon(Icons.Rounded.Sms, null, tint = palette.muted)
                Column(Modifier.weight(1f)) {
                    Text("Start a group text instead", style = RowTitle)
                    Text("You add your friends in Messages.", style = Small.copy(fontSize = 15.sp))
                }
                Icon(Icons.AutoMirrored.Rounded.KeyboardArrowRight, null, tint = palette.muted)
            }
        }
    }
}

@Composable
private fun ChatStep(number: Int, title: String, note: String?, content: @Composable ColumnScope.() -> Unit) {
    Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
        Box(Modifier.size(32.dp).clip(CircleShape).background(palette.panel).clearAndSetSemantics {}, Alignment.Center) { Text("$number", fontSize = 16.sp, fontWeight = FontWeight.Bold) }
        Column(Modifier.weight(1f).padding(top = 5.dp), Arrangement.spacedBy(10.dp)) {
            Column {
                Text(title, style = RowTitle)
                if (note != null) Text(note, style = Small.copy(fontSize = 15.sp))
            }
            content()
        }
    }
}

// Photos

@Composable
fun PhotosScreen(app: AppViewModel, nav: NavHostController, trip: Trip) {
    val context = LocalContext.current
    val me = trip.me(app.userId) ?: return
    val friends = trip.friends(app.userId)
    val albums = app.shown(trip, trip.photos).sortedWith(compareBy({ it.createdAt }, { it.id }))
    val add = { nav.navigate("addphoto/${trip.id}") }
    ToolPage(nav, "Photos", if (albums.isEmpty()) "Everyone's albums from this trip, in one place." else "Tap an album to open it.") {
        if (albums.isEmpty()) Panel {
            Column(Modifier.padding(24.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                Box(Modifier.size(76.dp).clip(RoundedCornerShape(24.dp)).background(palette.tint), Alignment.Center) { Icon(Icons.Rounded.Photo, null, Modifier.size(40.dp), palette.onTint) }
                Text("No albums yet", Modifier.padding(top = 16.dp, bottom = 4.dp), style = Title)
                Text("Make a shared album in Google Photos, iCloud or anywhere else, then add its link here.", style = Body, textAlign = TextAlign.Center)
                BigButton("Add photo link", add, Modifier.padding(top = 20.dp), icon = Icons.Rounded.Add)
            }
        } else {
            albums.forEach { album ->
                key(album.id) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Row(
                            Modifier.weight(1f).clickable(onClickLabel = "Open the album") { openPage(context, album.url) },
                            Arrangement.spacedBy(16.dp), Alignment.CenterVertically,
                        ) {
                            Badge(Icons.Rounded.Photo, friends.of(album.addedBy), 58.dp, palette.sheet)
                            Column {
                                Text(album.name, style = RowTitle, maxLines = 2, overflow = TextOverflow.Ellipsis)
                                Text("${friends.of(album.addedBy).name}, on ${linkService(album.url)}", style = Small.copy(fontSize = 15.sp))
                            }
                        }
                        MoreMenu(album.name, listOfNotNull(
                            Triple("Copy link", false) { if (copy(context, "Album link", album.url)) app.notice = "Link copied" },
                            if (album.addedBy == me.id || me.role == "organizer") Triple("Remove", true) { app.deletePhotos(trip, album) } else null,
                        ))
                    }
                }
            }
            BigButton("Add photo link", add, look = Look.Tint, icon = Icons.Rounded.Add)
        }
        Text("Photos stay in their own albums. Togetherwhere only keeps the links.", style = Small)
    }
}

@Composable
fun AddPhotosScreen(app: AppViewModel, nav: NavHostController, trip: Trip) {
    val me = trip.me(app.userId) ?: return
    var text by rememberSaveable { mutableStateOf("") }
    var name by rememberSaveable { mutableStateOf("") }
    var problem by remember { mutableStateOf<String?>(null) }
    if (app.demoScreen == "addphoto") LaunchedEffect(Unit) { text = "https://photos.app.goo.gl/b3Lk9"; name = "Beach day" }
    ToolPage(nav, "Add photo link", "It shows up for everyone on the trip.", close = true) {
        Labelled("Album link") { LinkField(text, { text = it; problem = null }, "Album link") }
        Labelled("Name") { Field(name, { name = it.take(60); problem = null }, "Name", "Beach day") }
        Problem(problem)
        BigButton("Add for everyone", {
            val link = findLink(text)
            when {
                link == null -> problem = "Paste the album's link first."
                name.isBlank() -> problem = "Give the album a name."
                else -> app.addPhotos(trip, me, name.trim(), link) { nav.popBackStack() }
            }
        }, busy = app.busy)
        Text("Check that link sharing is on in the album, so your friends can open it. Anyone who gets the link can see the photos.", style = Small)
    }
}

// Bookings

private val BookingKind.icon: ImageVector get() = when (this) {
    BookingKind.Stay -> Icons.Rounded.Hotel
    BookingKind.Flight -> Icons.Rounded.Flight
    BookingKind.Car -> Icons.Rounded.DirectionsCar
    BookingKind.Other -> Icons.Rounded.ConfirmationNumber
}

@Composable
fun BookingsScreen(app: AppViewModel, nav: NavHostController, trip: Trip) {
    val me = trip.me(app.userId) ?: return
    val friends = trip.friends(app.userId)
    val bookings = app.shown(trip, trip.bookings).sortedWith(compareBy({ it.startDay }, { it.startTime.orEmpty() }, { it.id }))
    ToolPage(nav, "Bookings", if (bookings.isEmpty()) "Keep stays, flights and cars here, for everyone or just for you." else "Everything you've booked, in one place.") {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) { bookings.forEach { key(it.id) { BookingRow(app, nav, trip, it, friends, me) } } }
        BigButton("Add booking", { nav.navigate("booking/${trip.id}") }, look = if (bookings.isEmpty()) Look.Go else Look.Tint, icon = Icons.Rounded.Add)
    }
}

@Composable
private fun BookingRow(app: AppViewModel, nav: NavHostController, trip: Trip, booking: Booking, friends: Map<String, Friend>, me: Member) {
    val context = LocalContext.current
    val mine = booking.addedBy == me.id
    Panel {
        Row(
            (if (mine) Modifier.clickable(onClickLabel = "Change it") { nav.navigate("booking/${trip.id}?booking=${booking.id}") } else Modifier).padding(start = 14.dp, end = if (mine) 14.dp else 4.dp, top = 14.dp, bottom = 14.dp),
            Arrangement.spacedBy(16.dp), Alignment.CenterVertically,
        ) {
            Badge(booking.kind.icon, friends.of(booking.addedBy), 54.dp, palette.panel)
            Column(Modifier.weight(1f)) {
                Text(booking.name, style = RowTitle, maxLines = 2, overflow = TextOverflow.Ellipsis)
                Text(booking.whenText(), style = Small.copy(fontSize = 15.sp))
                if (booking.confirmation.isNotEmpty()) Row(horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                    Text("Confirmation", style = Small.copy(fontSize = 15.sp))
                    Text(booking.confirmation, style = Small.copy(fontSize = 15.sp), fontWeight = FontWeight.SemiBold, color = palette.ink)
                }
                if (!booking.everyone) Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                    Icon(Icons.Rounded.Lock, null, Modifier.size(15.dp), palette.muted)
                    Text("Only you see this", style = Small.copy(fontSize = 15.sp))
                }
            }
            if (mine) Icon(Icons.AutoMirrored.Rounded.KeyboardArrowRight, null, tint = palette.muted)
            else MoreMenu(booking.name, listOfNotNull(
                if (booking.confirmation.isEmpty()) null
                else Triple("Copy confirmation number", false) { if (copy(context, "Confirmation number", booking.confirmation)) app.notice = "Confirmation number copied" },
                if (me.role == "organizer") Triple("Remove", true) { app.deleteBooking(trip, booking) } else null,
            ))
        }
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
    var everyone by rememberSaveable { mutableStateOf(old?.everyone ?: true) }
    // Once someone has said who sees it, the kind no longer changes that
    var saidWho by rememberSaveable { mutableStateOf(old != null) }
    var problem by remember { mutableStateOf<String?>(null) }
    ToolPage(nav, if (old == null) "Add booking" else "Edit booking", "Copy it from your confirmation email.", close = true) {
        Segments(BookingKind.entries.map { Triple(it, it.label, it.icon.takeIf { _ -> it != BookingKind.Other }) }, kind) {
            kind = it
            if (!saidWho) everyone = it != BookingKind.Flight
        }
        Labelled("What") { Field(name, { name = it.take(60); problem = null }, "What", kind.example) }
        Panel {
            Column(Modifier.padding(start = 18.dp, end = 8.dp, top = 4.dp, bottom = 4.dp)) {
                if (kind == BookingKind.Stay) {
                    DayRow("Check in", start) { start = it; if (end < it) end = it }
                    DayRow("Check out", end, first = start) { end = it }
                } else {
                    DayRow("Day", start) { start = it }
                    TimeRow("Time", time) { time = it }
                }
            }
        }
        Labelled("Confirmation number") { Field(confirmation, { confirmation = it.take(40) }, "Confirmation number", "Optional", KeyboardCapitalization.Characters) }
        Labelled("Who can see it") {
            Segments(listOf(Triple(true, "Everyone", Icons.Rounded.Group), Triple(false, "Only me", Icons.Rounded.Lock)), everyone) { everyone = it; saidWho = true }
        }
        Problem(problem)
        BigButton(if (old == null) "Add booking" else "Save changes", {
            val stay = kind == BookingKind.Stay
            if (name.isBlank()) problem = "Say what it is first."
            else app.saveBooking(
                trip, Booking(old?.id.orEmpty(), me.id, kind, name.trim(), start, time.takeIf { !stay }, maxOf(start, end).takeIf { stay }, confirmation.trim(), everyone),
            ) { nav.popBackStack() }
        }, busy = app.busy)
        if (old != null) PanelRow("Remove booking", { app.deleteBooking(trip, old); nav.popBackStack() }, palette.danger)
        Text("A confirmation number can be enough to change a booking. Leave out passport and card numbers.", style = Small)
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
    ToolPage(nav, "Who brings what", if (items.isEmpty()) "List what the group needs. Friends tap the things they can bring." else "Tap the things you can bring.") {
        listOf("Still needed" to needed, "Taken care of" to taken).forEach { (title, list) ->
            if (list.isNotEmpty()) Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(title, fontSize = 16.sp, fontWeight = FontWeight.SemiBold, color = palette.muted)
                list.forEach { key(it.id) { PackingRow(app, trip, it, friends, me) } }
            }
        }
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Box(Modifier.weight(1f)) { Field(new, { new = it.take(60) }, "Add something", "Add something") }
            RoundButton(Icons.Rounded.Add, "Add", { if (new.isNotBlank()) { app.addPacking(trip, me, new.trim()); new = "" } })
        }
    }
}

@Composable
private fun PackingRow(app: AppViewModel, trip: Trip, item: PackingItem, friends: Map<String, Friend>, me: Member) {
    Row(Modifier.fillMaxWidth().heightIn(min = 46.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
        val who = item.broughtBy?.let(friends::of)
        if (who != null) Avatar(who, 34.dp, Modifier.clearAndSetSemantics {})
        Text(item.name, Modifier.weight(1f), style = RowTitle)
        if (who != null) Text(who.name, style = Small.copy(fontSize = 15.sp))
        else SmallButton("I'll bring it", { app.setBringing(trip, item, me) }, Modifier.semantics { contentDescription = "I'll bring: ${item.name}" }, look = Look.Tint)
        MoreMenu(item.name, listOfNotNull(
            if (item.broughtBy == me.id) Triple("I can't bring it", false) { app.setBringing(trip, item, null) } else null,
            if (item.addedBy == me.id || me.role == "organizer") Triple("Remove", true) { app.deletePacking(trip, item) } else null,
        ))
    }
}
