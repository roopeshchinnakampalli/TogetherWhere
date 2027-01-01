package com.roopesh.togetherwhere.widget

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.RadioButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.glance.GlanceId
import androidx.glance.appwidget.GlanceAppWidgetManager
import androidx.glance.appwidget.state.getAppWidgetState
import androidx.glance.appwidget.state.updateAppWidgetState
import androidx.glance.state.PreferencesGlanceStateDefinition
import androidx.lifecycle.lifecycleScope
import com.roopesh.togetherwhere.data.TripCard
import com.roopesh.togetherwhere.data.TripCards
import com.roopesh.togetherwhere.ui.Heading
import com.roopesh.togetherwhere.ui.RowTitle
import com.roopesh.togetherwhere.ui.Small
import com.roopesh.togetherwhere.ui.TogetherwhereTheme
import com.roopesh.togetherwhere.ui.palette
import kotlinx.coroutines.launch

/** Which trip a widget shows. Left alone, it's the trip that matters most now. */
class PickTripActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val widget = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)
        // Going back leaves the widget as it was
        setResult(Activity.RESULT_CANCELED, Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widget))
        val id = if (widget == AppWidgetManager.INVALID_APPWIDGET_ID) null else runCatching { GlanceAppWidgetManager(this).getGlanceIdBy(widget) }.getOrNull()
        if (id == null) return finish()
        lifecycleScope.launch {
            val cards = TripCards.read(this@PickTripActivity).orEmpty()
            val chosen = getAppWidgetState(this@PickTripActivity, PreferencesGlanceStateDefinition, id)[TripWidget.chosen]
            setContent { TogetherwhereTheme { PickTrip(cards, chosen) { pick(id, widget, it) } } }
        }
    }

    private fun pick(id: GlanceId, widget: Int, trip: String?) {
        lifecycleScope.launch {
            updateAppWidgetState(this@PickTripActivity, id) { if (trip == null) it.remove(TripWidget.chosen) else it[TripWidget.chosen] = trip }
            TripWidget.update(this@PickTripActivity, id)
            setResult(Activity.RESULT_OK, Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widget))
            finish()
        }
    }
}

@Composable
fun PickTrip(cards: List<TripCard>, chosen: String?, pick: (String?) -> Unit) {
    Column(Modifier.fillMaxSize().background(palette.sheet).verticalScroll(rememberScrollState()).safeDrawingPadding().padding(20.dp).selectableGroup()) {
        Text("Choose a trip", Modifier.padding(bottom = 12.dp).semantics { heading() }, style = Heading)
        val current = chosen.takeIf { id -> cards.any { it.id == id } }
        Choice("Your next trip", "Changes by itself as trips come and go", current == null) { pick(null) }
        cards.forEach { Choice(it.name, it.place, it.id == current) { pick(it.id) } }
    }
}

@Composable
private fun Choice(title: String, note: String?, on: Boolean, pick: () -> Unit) {
    Row(
        Modifier.fillMaxWidth().heightIn(min = 64.dp).selectable(on, role = Role.RadioButton, onClick = pick).padding(vertical = 8.dp),
        Arrangement.spacedBy(14.dp), Alignment.CenterVertically,
    ) {
        RadioButton(on, null)
        Column {
            Text(title, style = RowTitle)
            if (note != null) Text(note, style = Small)
        }
    }
}
