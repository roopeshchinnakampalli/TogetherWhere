package com.roopesh.togetherwhere.ui

import androidx.compose.ui.semantics.onClick
import androidx.compose.material.icons.Icons
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.automirrored.rounded.OpenInNew
import androidx.compose.material.icons.rounded.Person
import androidx.compose.material.icons.rounded.Share
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.RadioButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.navigation.NavHostController
import com.roopesh.togetherwhere.AppViewModel
import com.roopesh.togetherwhere.data.Face
import kotlin.math.max
import kotlin.math.min

/** Your account, in groups of rows like the phone's own settings */
@Composable
fun AccountScreen(app: AppViewModel, nav: NavHostController) {
    val context = LocalContext.current
    var name by rememberSaveable(app.name) { mutableStateOf(app.name) }
    var face by remember(app.face) { mutableStateOf(app.face) }
    var choosing by remember { mutableStateOf(app.demoScreen == "look") }
    var deleting by remember { mutableStateOf(false) }
    val clean = name.trim()
    val changed = clean.isNotEmpty() && (clean != app.name || face != app.face)
    val blockedPeople = app.trips.orEmpty().flatMap { it.everyone }.filter { it.userId in app.blocked }.distinctBy { it.userId }
    ClearsWordNote(app, name)
    BarPage("Your account", { nav.popBackStack() }, action = { BarAction("Save", changed, app.busy) { app.saveAccount(clean, face) } }) {
        Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
            Avatar(meAs(clean.ifEmpty { app.name }, face), 84.dp, Modifier.clearAndSetSemantics {})
            TextButton({ choosing = true }, Modifier.semantics { contentDescription = "Change your picture" }) { Text("Change", fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = palette.onTint) }
        }
        Field(name, { name = it.take(40) }, "Your name", "Your name", KeyboardCapitalization.Words, start = { Text("Name", Modifier.clearAndSetSemantics {}, style = Body.copy(fontSize = 17.sp)) })
        if (app.wordRefused) WordNote() else GroupNote("Your friends see this name and picture on every trip.")
        if (blockedPeople.isNotEmpty()) {
            GroupTitle("Blocked people")
            RowGroup(blockedPeople) { person ->
                GroupRow(person.name, end = { TextButton({ person.userId?.let(app::unblock) }) { Text("Unblock", fontSize = 16.sp, fontWeight = FontWeight.SemiBold, color = palette.onTint) } })
            }
        }
        Spacer(Modifier.height(4.dp))
        // Shares the app itself. Inviting someone to a trip is on the trip.
        RowGroup(listOf(Unit)) {
            GroupRow("Invite friends", start = { RowIcon(Icons.Rounded.Share, 32.dp) }) {
                shareText(context, "Plan our next trip with me on Togetherwhere. We pick the dates and the place together and split the costs. $SITE")
            }
        }
        GroupNote("Send friends a link to get Togetherwhere.")
        Spacer(Modifier.height(4.dp))
        RowGroup(listOf("Help" to "help", "Terms of use" to "terms", "Privacy policy" to "privacy")) { (title, page) ->
            GroupRow(title, end = { Icon(Icons.AutoMirrored.Rounded.OpenInNew, "Opens the website", Modifier.size(18.dp), palette.muted) }) { openPage(context, "$SITE/$page") }
        }
        Spacer(Modifier.height(4.dp))
        RowGroup(listOf(false, true)) { deletes ->
            Text(
                if (deletes) "Delete account" else "Sign out",
                Modifier.fillMaxWidth().clickable { if (deletes) deleting = true else app.signOut() }.heightIn(min = 56.dp).padding(horizontal = 16.dp, vertical = 17.dp),
                style = RowTitle, fontWeight = FontWeight.Medium, color = if (deletes) palette.danger else palette.onTint,
            )
        }
        GroupNote("Map data from Natural Earth, drawn with MapLibre. Place names from GeoNames (CC BY 4.0).")
    }
    if (choosing) FacePicker(face, clean.ifEmpty { app.name }, { choosing = false }) { face = it }
    if (deleting) Confirm(
        "Delete your account?",
        "Your name, votes, free days and private bookings are deleted right away and can't be brought back. Costs you're part of and things you shared stay, under \"Former member\", so your friends' sums still add up.",
        "Delete account", { deleting = false },
    ) { app.deleteAccount() }
}

const val SITE = "https://www.togetherwhere.com"

/** A little picture and a color to stand for you. Tapping the chosen picture again goes back to your letter. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun FacePicker(face: Face, name: String, close: () -> Unit, change: (Face) -> Unit) {
    ModalBottomSheet(close, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true), containerColor = palette.sheet, contentColor = palette.ink) { FaceChoices(face, name, close, change) }
}

@Composable
fun FaceChoices(face: Face, name: String, close: () -> Unit, change: (Face) -> Unit) {
    // The title, Done and the colors stay put while the pictures scroll between them
    Column(Modifier.heightIn(max = 620.dp).background(palette.sheet).navigationBarsPadding(), horizontalAlignment = Alignment.CenterHorizontally) {
        Row(Modifier.fillMaxWidth().padding(start = 20.dp, end = 8.dp, bottom = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            Text("Pick a picture", Modifier.weight(1f).semantics { heading() }, style = Title)
            TextButton(close) { Text("Done", fontSize = 16.sp, fontWeight = FontWeight.SemiBold, color = palette.onTint) }
        }
        // How you'll look, changing with every tap
        Avatar(meAs(name, face), 72.dp, Modifier.padding(bottom = 12.dp).clearAndSetSemantics { contentDescription = "Preview" })
        Column(Modifier.weight(1f, fill = false).verticalScroll(rememberScrollState()).padding(horizontal = 20.dp, vertical = 6.dp), Arrangement.spacedBy(8.dp)) {
            Face.pictures.chunked(6).forEach { row ->
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    row.forEach { picture ->
                        val chosen = face.picture == picture.id
                        Box(
                            Modifier.weight(1f).height(48.dp).clip(RoundedCornerShape(14.dp)).background(if (chosen) palette.tint else Color.Transparent)
                                .selectable(chosen, role = Role.RadioButton) { change(face.copy(picture = if (chosen) null else picture.id)) }.clearAndSetSemantics {
                                    contentDescription = picture.name
                                    selected = chosen
                                    onClick { change(face.copy(picture = if (chosen) null else picture.id)); true }
                                },
                            Alignment.Center,
                        ) { Text(picture.emoji, fontSize = with(LocalDensity.current) { 30.dp.toSp() }, lineHeight = with(LocalDensity.current) { 40.dp.toSp() }) }
                    }
                }
            }
        }
        HorizontalDivider(color = palette.line)
        Row(Modifier.padding(horizontal = 14.dp, vertical = 4.dp)) {
            Face.colors.forEach { color ->
                val chosen = (face.color ?: "sun") == color.id
                Box(
                    Modifier.weight(1f).height(56.dp).selectable(chosen, remember { MutableInteractionSource() }, indication = null, role = Role.RadioButton) { change(face.copy(color = color.id)) }
                        .semantics { contentDescription = color.name },
                    Alignment.Center,
                ) { Box(Modifier.size(46.dp).then(if (chosen) Modifier.border(3.dp, palette.onTint, CircleShape) else Modifier).padding(5.dp).clip(CircleShape).background(Color(color.argb))) }
            }
        }
    }
}

/** Asked once after signing in when no name was shared: what friends should call you */
@Composable
fun NameScreen(app: AppViewModel) {
    var name by rememberSaveable { mutableStateOf("") }
    val clean = name.trim()
    val box = remember { FocusRequester() }
    // With very large text the keyboard would push the question off the screen, so it waits for a tap
    val large = LocalDensity.current.fontScale > 1.5f
    LaunchedEffect(Unit) { if (!large && app.demoScreen == null) box.requestFocus() }
    ClearsWordNote(app, name)
    Column(
        Modifier.fillMaxSize().background(palette.sheet).imePadding().verticalScroll(rememberScrollState()).statusBarsPadding().navigationBarsPadding().padding(horizontal = 24.dp, vertical = 48.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        // Their letter as soon as there is one
        if (clean.isEmpty()) Box(Modifier.size(84.dp).clip(CircleShape).background(Sunny), Alignment.Center) { Icon(Icons.Rounded.Person, null, Modifier.size(46.dp), OnFriend) }
        else Avatar(meAs(clean, app.face), 84.dp, Modifier.clearAndSetSemantics {})
        Text("What should friends call you?", Modifier.padding(top = 24.dp).semantics { heading() }, style = Heading, textAlign = TextAlign.Center)
        Text("Your name shows on trips you join, so friends know who is who.", Modifier.padding(top = 10.dp, bottom = 28.dp), style = Body, textAlign = TextAlign.Center)
        Field(name, { name = it.take(40) }, "Your name", "Your name", KeyboardCapitalization.Words, focus = box)
        Box(Modifier.fillMaxWidth().padding(top = 10.dp)) { if (app.wordRefused) WordNote() else GroupNote("You can change it later in Your account.") }
        BigButton("Continue", { app.chooseName(clean) }, Modifier.padding(top = 28.dp), busy = app.busy, enabled = clean.isNotEmpty())
    }
}
