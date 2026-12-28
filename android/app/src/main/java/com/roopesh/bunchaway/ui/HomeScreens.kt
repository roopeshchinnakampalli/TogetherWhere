package com.roopesh.bunchaway.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.navigation.NavHostController
import com.roopesh.bunchaway.AppViewModel
import com.roopesh.bunchaway.data.Place
import com.roopesh.bunchaway.data.initials

@Composable
fun AccountScreen(app: AppViewModel, nav: NavHostController) {
    var name by remember(app.name) { mutableStateOf(app.name) }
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
                Field(name, { name = it.take(40) }, "Your name", "Your name", words = KeyboardCapitalization.Words)
                Text("Your friends see this name on every trip.", style = Small.copy(fontSize = 15.sp))
                if (name.isNotBlank() && name.trim() != app.name) BigButton("Save name", { app.rename(name.trim()) }, busy = app.busy)
            }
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
            Text("Map data from Natural Earth, drawn with MapLibre. Place names from GeoNames (CC BY 4.0).", style = Small)
        }
        TopButtons { RoundButton(Icons.AutoMirrored.Rounded.ArrowBack, "Back to trips", { nav.popBackStack() }) }
    }
    if (deleting) Confirm(
        "Delete your account?",
        "Your name, votes and free days are deleted right away and can't be brought back. Costs you're part of stay, under \"Former member\", so your friends' sums still add up.",
        "Delete account", { deleting = false }, app::deleteAccount,
    )
}
