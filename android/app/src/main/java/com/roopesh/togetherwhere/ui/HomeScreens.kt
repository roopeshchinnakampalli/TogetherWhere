package com.roopesh.togetherwhere.ui

import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.ConfirmationNumber
import androidx.compose.material.icons.rounded.Map
import androidx.compose.material.icons.rounded.MoreHoriz
import androidx.compose.material.icons.rounded.Person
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
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.navigation.NavHostController
import com.roopesh.togetherwhere.AppViewModel
import com.roopesh.togetherwhere.BuildConfig
import com.roopesh.togetherwhere.R
import com.roopesh.togetherwhere.data.Member
import com.roopesh.togetherwhere.data.Trip
import com.roopesh.togetherwhere.data.TripPreview
import com.roopesh.togetherwhere.data.plural
import com.roopesh.togetherwhere.data.soonestFirst
import io.github.jan.supabase.auth.providers.Google
import kotlin.math.min
import kotlinx.coroutines.CancellationException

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

/** What someone types or pastes, which can be a whole invite message with a link in it */
fun cleanCode(text: String): String {
    val link = Regex("togetherwhere(?:\\.com/|://)join/([a-z0-9]{6})(?![a-z0-9])", RegexOption.IGNORE_CASE).find(text)
    return link?.groupValues?.get(1)?.uppercase() ?: text.uppercase().filter { it in 'A'..'Z' || it in '0'..'9' }.take(6)
}

@Composable
fun TripsScreen(app: AppViewModel, nav: NavHostController) {
    KeepFresh(app)
    val trips = app.trips
    val now = rememberNow(app)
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
                } else Text(plural(trips.size, "trip"), Modifier.semantics { heading() }, style = Title)
            },
        ) {
            if (trips.isEmpty()) {
                Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    BigButton("Start a trip", { nav.navigate("create") })
                    BigButton("Join with a code", { nav.navigate("join") }, look = Look.Tint)
                }
            } else {
                trips.soonestFirst(now.toLocalDate()).forEachIndexed { i, trip ->
                    if (i > 0) HorizontalDivider(color = palette.line)
                    TripRow(app, trip, now) { nav.navigate("trip/${trip.id}") }
                }
            }
        }
        TopButtons {
            Text("Trips", Modifier.weight(1f).padding(start = 4.dp).semantics { heading() }, style = Heading)
            // Your own picture and color. A plain person until your name has loaded.
            if (app.name.isEmpty()) RoundButton(Icons.Rounded.Person, "Your account", { nav.navigate("account") })
            else Surface({ nav.navigate("account") }, Modifier.size(48.dp).semantics { contentDescription = "Your account" }, shape = CircleShape, shadowElevation = 4.dp) {
                Avatar(meAs(app.name, app.face), 48.dp, Modifier.clearAndSetSemantics {})
            }
            var adding by remember { mutableStateOf(false) }
            Box {
                RoundButton(Icons.Rounded.Add, "Add a trip", { adding = true })
                DropdownMenu(adding, { adding = false }) {
                    DropdownMenuItem({ Text("Start a trip") }, { adding = false; nav.navigate("create") }, leadingIcon = { Icon(Icons.Rounded.Map, null) })
                    DropdownMenuItem({ Text("Join with a code") }, { adding = false; nav.navigate("join") }, leadingIcon = { Icon(Icons.Rounded.ConfirmationNumber, null) })
                }
            }
        }
    }
}

/** Where every trip is going: a picture once the place is picked, dots while friends are still voting */
private fun tripPins(app: AppViewModel, trips: List<Trip>): List<MapPin> = trips.flatMap { trip ->
    (trip.place?.let(::listOf) ?: visiblePlaces(app, trip)).mapNotNull { place ->
        if (place.lat == null || place.lon == null) null
        else MapPin(place.id, if (trip.place == null) "${place.name}, ${trip.name}" else trip.name, place.lat, place.lon, if (trip.place == null) null else Cover.of(trip.cover), named = trip.place != null)
    }
}

@Composable
fun JoinScreen(app: AppViewModel, nav: NavHostController) {
    val isDemo = app.demoScreen == "join"
    var code by rememberSaveable { mutableStateOf(if (isDemo) "SPRNG7" else "") }
    var found by remember { mutableStateOf(if (isDemo) TripPreview("Spring getaway", "countryside", 3, listOf("Maya", "Dev", "Sofia", "Mia")) else null) }
    var looking by remember { mutableStateOf(false) }
    var wrong by remember { mutableStateOf<String?>(null) }
    // The code couldn't be checked, so it may still be right
    var failed by remember { mutableStateOf(false) }
    var tries by remember { mutableIntStateOf(0) }
    val box = remember { FocusRequester() }
    val focus = LocalFocusManager.current
    LaunchedEffect(Unit) { if (!isDemo && app.pendingCode == null) box.requestFocus() }
    LaunchedEffect(app.pendingCode) { app.pendingCode?.let { code = cleanCode(it); app.pendingCode = null } }
    LaunchedEffect(code, tries) {
        if (isDemo) return@LaunchedEffect
        found = null
        wrong = null
        failed = false
        if (code.length < 6) return@LaunchedEffect
        looking = true
        try {
            found = app.preview(code)
            if (found == null) wrong = "That code doesn't match a trip. Check it with your friend." else focus.clearFocus()
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            wrong = app.explain(e)
            failed = true
        } finally {
            looking = false
        }
    }
    Box(Modifier.fillMaxSize()) {
        PanelPage(plain = true) {
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text("Got a code?", style = Heading)
                Text("Type or paste the 6 characters your friend sent you.", style = Body)
            }
            BasicTextField(
                code, { code = cleanCode(it) },
                Modifier.fillMaxWidth().focusRequester(box).semantics { contentDescription = "Invite code" },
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
            } else if (looking) CircularProgressIndicator(Modifier.align(Alignment.CenterHorizontally))
            else wrong?.let {
                Text(it, style = RowTitle, color = palette.danger)
                if (failed) BigButton("Try again", { tries++ }, look = Look.Tint)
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
        PanelPage(spots = spots(app, trip)) {
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text("Invite friends", style = Heading)
                Text("Send a link to ${trip.name}. Friends can also type this code in the app.", style = Body)
            }
            CodeBoxes(trip.inviteCode, Modifier.clearAndSetSemantics { contentDescription = "Invite code " + trip.inviteCode.toList().joinToString(" ") })
            BigButton("Share invite", { shareInvite(context, trip) }, icon = Icons.Rounded.Share)
            Row(Modifier.fillMaxWidth().offset(y = (-8).dp), Arrangement.SpaceEvenly) {
                TextButton({ if (copy(context, "Invite code", trip.inviteCode)) app.notice = "Code copied" }) { Text("Copy code", fontSize = 16.sp, fontWeight = FontWeight.SemiBold, color = palette.onTint) }
                TextButton({ if (copy(context, "Invite link", inviteLink(trip.inviteCode))) app.notice = "Link copied" }) { Text("Copy link", fontSize = 16.sp, fontWeight = FontWeight.SemiBold, color = palette.onTint) }
            }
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
