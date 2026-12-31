package com.roopesh.togetherwhere.ui

import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import android.app.Activity
import android.util.Log
import androidx.activity.compose.LocalActivity
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.material3.RadioButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.google.android.play.agesignals.AgeSignalsAccessRequest
import com.google.android.play.agesignals.AgeSignalsManagerFactory
import com.google.android.play.agesignals.AgeSignalsRequest
import com.google.android.play.agesignals.ApplicableAgeFeaturesRequest
import com.google.android.play.agesignals.model.AgeSignalsStatus
import com.google.android.play.agesignals.model.ApplicableAgeFeature
import com.roopesh.togetherwhere.AppViewModel
import com.roopesh.togetherwhere.data.Home
import com.roopesh.togetherwhere.data.answer
import io.github.jan.supabase.auth.providers.Google
import kotlin.math.min

/** Asked once after signing in: where someone lives, and whether they're old enough there. */
@Composable
fun AgeScreen(app: AppViewModel) {
    val context = LocalContext.current
    val demo = app.demoScreen
    var home by rememberSaveable { mutableStateOf(if (demo == "ageindia" || demo == "young") Home.India else null) }
    var oldEnough by rememberSaveable { mutableStateOf(if (demo == "ageindia") true else null) }
    var tooYoung by rememberSaveable { mutableStateOf(demo == "young") }
    val byPhone = app.phoneSaysUnder
    val limit = byPhone ?: home?.ageLimit
    if (limit != null && (byPhone != null || tooYoung)) {
        TooYoung(app, limit, inIndia = home == Home.India && byPhone == null) { tooYoung = false }
        return
    }
    BarPage("Before you start", back = null, foot = {
        Text("By continuing, you agree to our terms of use and privacy policy.", Modifier.fillMaxWidth(), style = Small, textAlign = TextAlign.Center)
        Row(Modifier.fillMaxWidth(), Arrangement.Center) {
            TextButton({ openPage(context, "$SITE/terms") }, Modifier.heightIn(min = 48.dp)) { Text("Terms of use") }
            TextButton({ openPage(context, "$SITE/privacy") }, Modifier.heightIn(min = 48.dp)) { Text("Privacy policy") }
        }
        BigButton("Agree and continue", { if (oldEnough == true) home?.let(app::confirmAge) else tooYoung = true }, busy = app.busy, enabled = oldEnough != null)
    }) {
        GroupTitle("Where do you live?")
        Column(Modifier.selectableGroup()) {
            RowGroup(Home.entries) { one -> Choice(one.label, home == one) { if (home != one) { home = one; oldEnough = null } } }
        }
        GroupNote("The age limit depends on where you live.")
        if (limit != null) {
            GroupTitle("How old are you?")
            Column(Modifier.selectableGroup()) {
                RowGroup(listOf(false, true)) { one -> Choice(if (one) "$limit or older" else "Under $limit", oldEnough == one) { oldEnough = one } }
            }
        }
    }
}

@Composable
private fun Choice(title: String, on: Boolean, choose: () -> Unit) =
    GroupRow(title, Modifier.selectable(on, role = Role.RadioButton, onClick = choose), end = { RadioButton(on, null) })

@Composable
private fun TooYoung(app: AppViewModel, limit: Int, inIndia: Boolean, change: () -> Unit) {
    var deleting by rememberSaveable { mutableStateOf(false) }
    val byPhone = app.phoneSaysUnder != null
    BarPage("Before you start", back = null, foot = {
        if (!byPhone) BigButton("Change my answer", change)
        TextButton({ deleting = true }, Modifier.fillMaxWidth().heightIn(min = 48.dp)) { Text("Delete my account", color = palette.danger, fontSize = 16.sp, fontWeight = FontWeight.SemiBold) }
        Text("Costs you shared with friends stay, without your name.", Modifier.fillMaxWidth(), style = Small, textAlign = TextAlign.Center)
    }) {
        Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 96.dp), Arrangement.spacedBy(8.dp), Alignment.CenterHorizontally) {
            Text("You need to be $limit", style = Heading, textAlign = TextAlign.Center)
            Text("${if (inIndia) "In India, " else ""}Togetherwhere is only for people $limit and older. You're welcome back when you're $limit.", style = Body, textAlign = TextAlign.Center)
            if (byPhone) Text("This comes from the age that Google Play has for you.", style = Small, textAlign = TextAlign.Center)
        }
    }
    if (deleting) Confirm("Delete your account?", "This can't be undone.", "Delete", { deleting = false }) { deleting = false; app.deleteAccount() }
}

/** Asks Google Play for an age range where the law says apps must, such as Texas and California. Google Play knows which places those are. */
@Composable
fun PhoneAgeCheck(app: AppViewModel) {
    val activity = LocalActivity.current ?: return
    LaunchedEffect(app.userId) { if (app.demoScreen == null) askGooglePlay(activity, app::phoneSaid) }
}

private fun askGooglePlay(activity: Activity, answer: (Int?, Int?) -> Unit) {
    // A copy that didn't come from Google Play gets an error, and then people go by what they told us
    val failed = { e: Exception -> Log.i("Togetherwhere", "No age range from Google Play: ${e.message}"); Unit }
    val manager = AgeSignalsManagerFactory.create(activity.applicationContext)
    manager.getApplicableAgeFeatures(ApplicableAgeFeaturesRequest.builder().build()).addOnFailureListener(failed).addOnSuccessListener { found ->
        if (ApplicableAgeFeature.MANDATORY_SHARING !in found.features()) return@addOnSuccessListener
        manager.requestAgeSignalsAccess(AgeSignalsAccessRequest.builder().setActivity(activity).build()).addOnFailureListener(failed).addOnSuccessListener { access ->
            if (access.ageSignalsStatus() == AgeSignalsStatus.SHARED) {
                manager.checkAgeSignals(AgeSignalsRequest.builder().build()).addOnFailureListener(failed).addOnSuccessListener { answer(it.ageLower(), it.ageUpper()) }
            }
        }
    }
}
