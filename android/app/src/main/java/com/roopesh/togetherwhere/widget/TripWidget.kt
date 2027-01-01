package com.roopesh.togetherwhere.widget

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.core.content.getSystemService
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.glance.GlanceId
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.provideContent
import androidx.glance.appwidget.updateAll
import androidx.glance.currentState
import com.roopesh.togetherwhere.data.TripCard
import com.roopesh.togetherwhere.data.TripCards
import com.roopesh.togetherwhere.data.TripGlance
import java.time.LocalDateTime
import java.time.ZoneId
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch

/** The home screen widget: where the trip is, and what's next */
object TripWidget : GlanceAppWidget() {
    // Two rows are hardly 120 high on some phones
    val SmallShort = DpSize(110.dp, 110.dp)
    val Small = DpSize(110.dp, 160.dp)
    val MediumShort = DpSize(250.dp, 110.dp)
    val Medium = DpSize(250.dp, 160.dp)
    val Large = DpSize(250.dp, 280.dp)

    override val sizeMode = SizeMode.Responsive(setOf(SmallShort, Small, MediumShort, Medium, Large))

    /** The trip someone picked for this widget. Without one it shows the trip that matters most now. */
    val chosen = stringPreferencesKey("trip")

    /** The trips, and when they were looked at. A widget that is on the screen hears about changes through this. */
    private class Look(val cards: List<TripCard>?, val now: LocalDateTime)
    private val look = MutableStateFlow<Look?>(null)

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        lookAgain(context)
        provideContent {
            val look by look.collectAsState()
            look?.let { TripGlanceView(TripGlance(it.cards, currentState(chosen), it.now)) }
        }
    }

    private suspend fun lookAgain(context: Context) {
        val now = LocalDateTime.now()
        val cards = TripCards.read(context)
        look.value = Look(cards, now)
        // At the next midnight or booking, or when the phone wakes up after it
        val next = TripGlance.nextChange(cards, now) ?: return
        val clock = PendingIntent.getBroadcast(context, 0, Intent(context, TripClock::class.java), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        context.getSystemService<AlarmManager>()?.set(AlarmManager.RTC, next.plusSeconds(1).atZone(ZoneId.systemDefault()).toInstant().toEpochMilli(), clock)
    }

    /** Draws every widget on the home screen again. Does nothing when there is none. */
    suspend fun draw(context: Context) {
        lookAgain(context)
        updateAll(context)
    }
}

class TripWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget get() = TripWidget
}

/** Draws the widget again when a day or a booking starts, and when the phone's time or language changes */
class TripClock : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val result = goAsync()
        CoroutineScope(Dispatchers.Default).launch {
            try {
                TripWidget.draw(context.applicationContext)
            } finally {
                result.finish()
            }
        }
    }
}
