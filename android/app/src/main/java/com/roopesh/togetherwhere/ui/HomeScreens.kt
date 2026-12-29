package com.roopesh.togetherwhere.ui

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.MoreHoriz
import androidx.compose.material.icons.rounded.Person
import androidx.compose.material.icons.rounded.Remove
import androidx.compose.material.icons.rounded.Share
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.navigation.NavHostController
import com.roopesh.togetherwhere.AppViewModel
import com.roopesh.togetherwhere.BuildConfig
import com.roopesh.togetherwhere.R
import com.roopesh.togetherwhere.data.Member
import com.roopesh.togetherwhere.data.Place
import com.roopesh.togetherwhere.data.Money
import com.roopesh.togetherwhere.data.PayNames
import com.roopesh.togetherwhere.data.Trip
import com.roopesh.togetherwhere.data.TripPreview
import com.roopesh.togetherwhere.data.dateRange
import com.roopesh.togetherwhere.data.initials
import com.roopesh.togetherwhere.data.plural

@Composable
fun Welcome(app: AppViewModel) {
    val context = LocalContext.current
    var askForCode by rememberSaveable { mutableStateOf(false) }
    BoxWithConstraints(Modifier.fillMaxSize().background(palette.land)) {
        var sheet by remember { mutableIntStateOf(0) }
        Gathering(maxWidth, maxHeight - with(LocalDensity.current) { sheet.toDp() }, Modifier.fillMaxSize())
        Surface(Modifier.align(Alignment.BottomCenter).onSizeChanged { sheet = it.height }.fillMaxWidth(), shape = SheetShape, color = palette.sheet, contentColor = palette.ink, shadowElevation = 16.dp) {
            Column(Modifier.navigationBarsPadding().padding(start = 20.dp, end = 20.dp, top = 28.dp, bottom = 16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Text("Get everyone on the same trip", style = Display)
                Text("Agree on dates, pick a place and split the costs with your friends.", Modifier.padding(bottom = 10.dp), style = Body.copy(fontSize = 17.sp, lineHeight = 24.sp))
                GoogleButton(app.busy) { app.signIn(context) }
                BigButton(app.pendingCode?.let { "Invite code $it saved" } ?: "I have an invite code", { askForCode = true }, look = Look.Tint)
                if (BuildConfig.DEBUG) TextButton(app::signInForTesting, Modifier.align(Alignment.CenterHorizontally)) { Text("Test sign-in (debug builds only)") }
            }
        }
    }
    if (askForCode) {
        var code by remember { mutableStateOf(app.pendingCode.orEmpty()) }
        AlertDialog(
            onDismissRequest = { askForCode = false },
            title = { Text("Your invite code") },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
                    Text("Type the 6 characters your friend sent you. You'll see the trip as soon as you sign in.")
                    OutlinedTextField(code, { code = cleanCode(it) }, Modifier.fillMaxWidth(), singleLine = true, label = { Text("Code") })
                }
            },
            confirmButton = {
                TextButton({ app.pendingCode = code.takeIf { it.length == 6 }; askForCode = false }) { Text("Save") }
            },
            dismissButton = { TextButton({ askForCode = false }) { Text("Cancel") } },
        )
    }
}

/** Google asks for this button to be white with a grey line, in dark mode too */
@Composable
private fun GoogleButton(busy: Boolean, onClick: () -> Unit) {
    val words = Color(0xFF1F1F1F)
    Surface(
        onClick, Modifier.fillMaxWidth(), enabled = !busy, shape = RoundedCornerShape(27.dp),
        color = Color.White, contentColor = words, border = BorderStroke(1.dp, Color(0xFF747775)),
    ) {
        Row(Modifier.heightIn(min = 54.dp), horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically) {
            if (busy) CircularProgressIndicator(Modifier.size(22.dp), color = words, strokeWidth = 2.5.dp)
            else {
                Image(painterResource(R.drawable.google_g), null, Modifier.padding(end = 10.dp).size(20.dp))
                Text("Continue with Google", fontSize = 17.sp, fontWeight = FontWeight.SemiBold)
            }
        }
    }
}

private fun cleanCode(text: String) = text.uppercase().filter { it in 'A'..'Z' || it in '0'..'9' }.take(6)

@Composable
fun TripsScreen(app: AppViewModel, nav: NavHostController) {
    KeepFresh(app)
    val trips = app.trips
    Box(Modifier.fillMaxSize().background(palette.land)) {
        if (trips == null) Loading(app) else MapPage(
            remember(trips, app.blocked) { tripPins(app, trips) }, zoom = 4.1,
            tap = { pin -> trips.firstOrNull { trip -> trip.places.any { it.id == pin } }?.let { nav.navigate("trip/${it.id}") } },
            head = {
            if (trips.isEmpty()) {
                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text("Where to first?", style = Heading)
                    Text("Start a trip and invite your friends, or join one with a code.", style = Body)
                }
            } else Text(plural(trips.size, "trip"), style = Title)
            },
        ) {
            if (trips.isEmpty()) {
                Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    BigButton("Start a trip", { nav.navigate("create") })
                    BigButton("Join with a code", { nav.navigate("join") }, look = Look.Tint)
                }
            } else {
                trips.forEachIndexed { i, trip ->
                    if (i > 0) HorizontalDivider(color = palette.line)
                    TripRow(trip) { nav.navigate("trip/${trip.id}") }
                }
                BigButton("Join with a code", { nav.navigate("join") }, look = Look.Tint)
            }
        }
        TopButtons {
            Text("Trips", Modifier.weight(1f).padding(start = 4.dp), style = Heading)
            RoundButton(Icons.Rounded.Person, "Your account", { nav.navigate("account") })
            RoundButton(Icons.Rounded.Add, "Start a trip", { nav.navigate("create") })
        }
    }
}

/** Where every trip is going: a picture once the place is picked, dots while friends are still voting */
private fun tripPins(app: AppViewModel, trips: List<Trip>): List<MapPin> = trips.flatMap { trip ->
    (trip.place?.let(::listOf) ?: visiblePlaces(app, trip)).mapNotNull { place ->
        if (place.lat == null || place.lon == null) null
        else MapPin(place.id, "${place.name}, ${trip.name}", place.lat, place.lon, if (trip.place == null) null else Cover.of(trip.cover))
    }
}

@Composable
private fun TripRow(trip: Trip, onClick: () -> Unit) {
    val note = when {
        trip.placeSet || trip.datesSet -> listOfNotNull(trip.place?.name, trip.start?.let { dateRange(it, trip.nights) }).joinToString(", ")
        trip.places.isEmpty() -> "${plural(trip.nights, "night")}, just getting started"
        else -> "${plural(trip.places.size, "place")} in the running"
    }
    Row(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(23.dp)).clickable(onClick = onClick),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Thumb(Cover.of(trip.cover), 84.dp)
        Column(Modifier.weight(1f)) {
            Text(trip.name, style = Title, maxLines = 2, overflow = TextOverflow.Ellipsis)
            Text(note, style = Small.copy(fontSize = 15.sp), maxLines = 2, overflow = TextOverflow.Ellipsis)
            Row(Modifier.padding(top = 8.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                repeat(Trip.STOPS) { Box(Modifier.weight(1f).height(7.dp).clip(RoundedCornerShape(4.dp)).background(if (it < trip.setCount) palette.trail else palette.notYet)) }
                Text("${trip.setCount} of ${Trip.STOPS} set", Modifier.padding(start = 6.dp, end = 2.dp), style = Small, fontWeight = FontWeight.SemiBold)
            }
        }
    }
}

/** Starts a trip, or edits [trip]. */
@Composable
fun TripFormScreen(app: AppViewModel, nav: NavHostController, trip: Trip?) {
    var name by rememberSaveable { mutableStateOf(trip?.name.orEmpty()) }
    var cover by rememberSaveable { mutableStateOf(trip?.cover ?: Cover.Beach.key) }
    var nights by rememberSaveable { mutableIntStateOf(trip?.nights ?: 3) }
    var currency by rememberSaveable { mutableStateOf(trip?.currency ?: Money.usual.code) }
    var missing by remember { mutableStateOf(false) }
    Box(Modifier.fillMaxSize()) {
        PanelPage(Cover.of(cover)) {
            Text(if (trip == null) "Start a trip" else "Edit trip", style = Heading)
            Column(verticalArrangement = Arrangement.spacedBy(9.dp)) {
                Text("Name your trip", style = RowTitle)
                Field(name, { name = it.take(40); missing = false }, "Trip name", "Beach week")
                if (missing) Text("Give your trip a name first", color = palette.danger, fontWeight = FontWeight.SemiBold)
            }
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text("Cover", style = RowTitle)
                LazyRow(Modifier.bleed(20.dp), contentPadding = PaddingValues(horizontal = 14.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    items(Cover.entries) { option ->
                        val on = option.key == cover
                        Column(
                            Modifier.clip(RoundedCornerShape(26.dp)).selectable(on, role = Role.RadioButton) { cover = option.key },
                            horizontalAlignment = Alignment.CenterHorizontally,
                        ) {
                            Box(Modifier.then(if (on) Modifier.border(3.dp, palette.trail, RoundedCornerShape(26.dp)) else Modifier).padding(6.dp)) { Thumb(option, 76.dp) }
                            Text(option.label, Modifier.padding(4.dp), fontSize = 14.sp, fontWeight = if (on) FontWeight.Bold else FontWeight.Medium, color = if (on) palette.ink else palette.muted)
                        }
                    }
                }
            }
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("Nights", Modifier.weight(1f), style = RowTitle)
                Surface(shape = RoundedCornerShape(24.dp), color = palette.tint, contentColor = palette.onTint) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        IconButton({ nights-- }, enabled = nights > 1) { Icon(Icons.Rounded.Remove, "One night fewer") }
                        Text("$nights", Modifier.widthIn(min = 34.dp), style = Title, color = palette.onTint, textAlign = TextAlign.Center)
                        IconButton({ nights++ }, enabled = nights < 30) { Icon(Icons.Rounded.Add, "One night more") }
                    }
                }
            }
            // Nothing is converted, so it's fixed once there are costs
            if (trip == null || (trip.costs.isEmpty() && trip.payments.isEmpty())) Column(verticalArrangement = Arrangement.spacedBy(9.dp)) {
                Text("Split costs in", style = RowTitle)
                Segments(Money.entries.map { Triple(it.code, it.label, null) }, currency) { currency = it }
            }
            BigButton(if (trip == null) "Create trip" else "Save changes", {
                when {
                    name.isBlank() -> missing = true
                    trip == null -> app.createTrip(name.trim(), cover, nights, currency) { id ->
                        nav.navigate("trip/$id") { popUpTo("trips") }
                        nav.navigate("people/$id")
                    }
                    else -> app.editTrip(trip, name.trim(), cover, nights, currency) { nav.popBackStack() }
                }
            }, busy = app.busy)
        }
        TopButtons { RoundButton(Icons.Rounded.Close, "Close", { nav.popBackStack() }) }
    }
}

@Composable
private fun PayField(title: String, hint: String, value: String, onChange: (String) -> Unit) = Column(verticalArrangement = Arrangement.spacedBy(9.dp)) {
    Text(title, style = RowTitle)
    Field(value, onChange, title, hint, KeyboardCapitalization.None)
}

/** Lets a row of pictures run to the edges of the screen, past the padding around it */
private fun Modifier.bleed(by: Dp) = layout { measurable, constraints ->
    val extra = by.roundToPx() * 2
    val wide = measurable.measure(constraints.copy(minWidth = constraints.maxWidth + extra, maxWidth = constraints.maxWidth + extra))
    layout(constraints.maxWidth, wide.height) { wide.place(-extra / 2, 0) }
}

@Composable
fun JoinScreen(app: AppViewModel, nav: NavHostController) {
    var code by rememberSaveable { mutableStateOf("") }
    var found by remember { mutableStateOf<TripPreview?>(null) }
    var checked by remember { mutableStateOf("") }
    LaunchedEffect(app.pendingCode) { app.pendingCode?.let { code = cleanCode(it); app.pendingCode = null } }
    LaunchedEffect(code, app.busy) {
        if (code.length < 6) {
            found = null
            checked = ""
        } else if (checked != code && !app.busy) {
            val asked = code
            checked = asked
            app.preview(asked) { if (code == asked) found = it }
        }
    }
    if (app.demoScreen == "join") LaunchedEffect(Unit) {
        code = "SPRNG7"
        checked = code
        found = TripPreview("Spring getaway", "countryside", 3, listOf("Maya", "Dev", "Sofia", "Mia"))
    }
    Box(Modifier.fillMaxSize()) {
        PanelPage {
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text("Got a code?", style = Heading)
                Text("Type the 6 characters your friend sent you.", style = Body)
            }
            BasicTextField(
                code, { code = cleanCode(it) },
                Modifier.fillMaxWidth().semantics { contentDescription = "Invite code" },
                singleLine = true,
                keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Characters, autoCorrectEnabled = false),
                decorationBox = { field ->
                    // The real text field sits invisibly behind the boxes
                    Box {
                        Box(Modifier.matchParentSize().alpha(0f)) { field() }
                        CodeBoxes(code)
                    }
                },
            )
            val trip = found
            if (trip != null) {
                Panel {
                    Column {
                        Picture(Cover.of(trip.cover), Modifier.fillMaxWidth().height(150.dp))
                        Column(Modifier.padding(18.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                            Text(trip.name, style = Title.copy(fontSize = 24.sp, lineHeight = 29.sp))
                            Text(alreadyIn(trip.memberNames), style = Small.copy(fontSize = 15.sp))
                        }
                    }
                }
                BigButton("Join trip", { app.join(code) { id -> nav.navigate("trip/$id") { popUpTo("trips") } } }, busy = app.busy)
            } else if (code.length == 6) {
                if (app.busy) CircularProgressIndicator(Modifier.align(Alignment.CenterHorizontally))
                else if (checked == code) Text("That code doesn't match a trip. Check it with your friend.", color = palette.danger, fontWeight = FontWeight.SemiBold)
            }
        }
        TopButtons { RoundButton(Icons.Rounded.Close, "Close", { nav.popBackStack() }) }
    }
}

/** An invite code, one character to a box */
@Composable
fun CodeBoxes(code: String, modifier: Modifier = Modifier) {
    Row(modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(7.dp)) {
        repeat(6) { i ->
            Box(Modifier.weight(1f).height(62.dp).clip(RoundedCornerShape(16.dp)).background(palette.field), contentAlignment = Alignment.Center) {
                Text(code.getOrNull(i)?.toString().orEmpty(), style = Heading.copy(fontSize = 28.sp))
            }
        }
    }
}

fun alreadyIn(names: List<String>): String = when {
    names.isEmpty() -> ""
    names.size == 1 -> "${names[0]} is already in"
    names.size <= 4 -> names.dropLast(1).joinToString(", ") + " and ${names.last()} are already in"
    else -> names.take(3).joinToString(", ") + " and ${names.size - 3} more are already in"
}

@Composable
fun PeopleScreen(app: AppViewModel, nav: NavHostController, trip: Trip) {
    val context = LocalContext.current
    val friends = trip.friends(app.userId)
    val people = trip.people
    val iOrganize = trip.organizer?.userId == app.userId
    var reporting by remember { mutableStateOf<Member?>(null) }
    var blocking by remember { mutableStateOf<Member?>(null) }
    var removing by remember { mutableStateOf<Member?>(null) }
    Box(Modifier.fillMaxSize()) {
        PanelPage {
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text("Invite friends", style = Heading)
                Text("Send this code for ${trip.name}.", style = Body)
            }
            CodeBoxes(trip.inviteCode, Modifier.clearAndSetSemantics { contentDescription = "Invite code " + trip.inviteCode.toList().joinToString(" ") })
            BigButton("Share invite", { shareInvite(context, trip) }, icon = Icons.Rounded.Share)
            Column(Modifier.padding(top = 8.dp)) {
                Text(if (people.size == 1) "Just you so far" else "${people.size} people", style = Title)
                people.forEach { member ->
                    val friend = friends.of(member)
                    val isBlocked = member.userId in app.blocked
                    Row(Modifier.heightIn(min = 66.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                        Avatar(friend, 46.dp)
                        Column(Modifier.weight(1f)) {
                            Text(friend.name, style = RowTitle, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            Text(if (isBlocked) "Blocked" else if (member.role == "organizer") "Organizer, sets the dates and place" else "Joined", style = Small)
                        }
                        if (!friend.isMe) {
                            var open by remember { mutableStateOf(false) }
                            Box {
                                IconButton({ open = true }) { Icon(Icons.Rounded.MoreHoriz, "More options for ${friend.name}", tint = palette.muted) }
                                DropdownMenu(open, { open = false }) {
                                    DropdownMenuItem({ Text("Report ${friend.name}") }, { open = false; reporting = member })
                                    if (isBlocked) DropdownMenuItem({ Text("Unblock ${friend.name}") }, { open = false; member.userId?.let(app::unblock) })
                                    else DropdownMenuItem({ Text("Block ${friend.name}", color = palette.danger) }, { open = false; blocking = member })
                                    if (iOrganize) DropdownMenuItem({ Text("Remove from trip", color = palette.danger) }, { open = false; removing = member })
                                }
                            }
                        }
                    }
                }
            }
        }
        TopButtons { RoundButton(Icons.AutoMirrored.Rounded.ArrowBack, "Back to trip", { nav.popBackStack() }) }
    }
    reporting?.let { member ->
        var reason by remember { mutableStateOf("") }
        AlertDialog(
            onDismissRequest = { reporting = null },
            title = { Text("Report ${member.name}") },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
                    Text("Reports go to the Togetherwhere team. ${member.name} isn't told.")
                    OutlinedTextField(reason, { reason = it.take(1000) }, Modifier.fillMaxWidth(), label = { Text("What happened?") }, minLines = 3)
                }
            },
            confirmButton = { TextButton({ app.report(trip, member, reason.trim()); reporting = null }, enabled = reason.isNotBlank()) { Text("Send report") } },
            dismissButton = { TextButton({ reporting = null }) { Text("Cancel") } },
        )
    }
    blocking?.let { member ->
        Confirm("Block ${member.name}?", "You won't see the places they suggest, and they can't join trips you organize. They aren't told.", "Block", { blocking = null }) { app.block(member) }
    }
    removing?.let { member ->
        Confirm("Remove ${member.name}?", "They lose access to this trip and can't rejoin with the code. Costs they're part of stay in the sums.", "Remove", { removing = null }) { app.removeMember(trip, member) }
    }
}

@Composable
fun AccountScreen(app: AppViewModel, nav: NavHostController) {
    val context = LocalContext.current
    var name by remember(app.name) { mutableStateOf(app.name) }
    var venmo by remember(app.pay) { mutableStateOf(app.pay.venmo.orEmpty()) }
    var paypal by remember(app.pay) { mutableStateOf(app.pay.paypal.orEmpty()) }
    var upi by remember(app.pay) { mutableStateOf(app.pay.upi.orEmpty()) }
    var problem by remember { mutableStateOf<String?>(null) }
    val typed = PayNames(PayNames.clean(venmo), PayNames.clean(paypal), PayNames.clean(upi))
    // Venmo and PayPal are for dollars and UPI is for rupees. People see what fits where they are, their trips, and what they've filled in.
    val shows = { money: Money -> money == Money.usual || app.pay.worksFor(money.code) || app.trips.orEmpty().any { it.currency == money.code } }
    var deleting by remember { mutableStateOf(false) }
    val blockedPeople = app.trips.orEmpty().flatMap { it.everyone }.filter { it.userId in app.blocked }.distinctBy { it.userId }
    Box(Modifier.fillMaxSize()) {
        PanelPage {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                Avatar(Friend("", app.name, initials(listOf(app.name)).first(), Sunny, true), 62.dp)
                Text("Your account", style = Heading)
            }
            Column(verticalArrangement = Arrangement.spacedBy(9.dp)) {
                Text("Your name", style = RowTitle)
                Field(name, { name = it.take(40) }, "Your name", "Your name", KeyboardCapitalization.Words)
                Text("Your friends see this name on every trip.", style = Small.copy(fontSize = 15.sp))
            }
            Column(Modifier.padding(top = 4.dp), Arrangement.spacedBy(14.dp)) {
                Column {
                    Text("How friends pay you", style = Title)
                    Text("Optional. Only people on your trips see it.", style = Small.copy(fontSize = 15.sp))
                }
                if (shows(Money.Rupees)) PayField("UPI ID", "name@bank", upi) { upi = it; problem = null }
                if (shows(Money.Dollars)) {
                    PayField("Venmo username", "@username", venmo) { venmo = it; problem = null }
                    PayField("PayPal.Me name", "yourname", paypal) { paypal = it; problem = null }
                }
                Problem(problem)
            }
            if (name.isNotBlank() && (name.trim() != app.name || typed != app.pay)) BigButton("Save", {
                problem = typed.problem
                if (problem == null) app.saveAccount(name.trim(), typed)
            }, busy = app.busy)
            if (blockedPeople.isNotEmpty()) Panel {
                Column(Modifier.padding(start = 18.dp, end = 8.dp, top = 16.dp, bottom = 6.dp)) {
                    Text("Blocked people", style = RowTitle)
                    blockedPeople.forEach { person ->
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text(person.name, Modifier.weight(1f))
                            TextButton({ person.userId?.let(app::unblock) }) { Text("Unblock") }
                        }
                    }
                }
            }
            PanelRow("Sign out", app::signOut)
            PanelRow("Delete account", { deleting = true }, palette.danger)
            PanelRow("Privacy policy", { openPage(context, "https://www.togetherwhere.com/privacy") })
            Text("Map data from Natural Earth, drawn with MapLibre. Place names from GeoNames (CC BY 4.0).", style = Small)
        }
        TopButtons { RoundButton(Icons.AutoMirrored.Rounded.ArrowBack, "Back to trips", { nav.popBackStack() }) }
    }
    if (deleting) Confirm(
        "Delete your account?",
        "Your name, votes, free days, private bookings and payment names are deleted right away and can't be brought back. Costs you're part of and things you shared stay, under \"Former member\", so your friends' sums still add up.",
        "Delete account", { deleting = false }, app::deleteAccount,
    )
}
