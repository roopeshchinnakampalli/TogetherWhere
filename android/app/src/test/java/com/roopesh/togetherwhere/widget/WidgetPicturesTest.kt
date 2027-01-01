package com.roopesh.togetherwhere.widget

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.view.View.MeasureSpec
import android.widget.FrameLayout
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.glance.appwidget.ExperimentalGlanceRemoteViewsApi
import androidx.glance.appwidget.GlanceRemoteViews
import androidx.test.core.app.ApplicationProvider
import com.roopesh.togetherwhere.data.Demo
import com.roopesh.togetherwhere.data.StepIcon
import com.roopesh.togetherwhere.data.Trip
import com.roopesh.togetherwhere.data.TripCard
import com.roopesh.togetherwhere.data.TripGlance
import com.roopesh.togetherwhere.data.thingsToDo
import java.io.File
import java.time.LocalDateTime
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** Draws the widget in every size at every stage of a trip, without a phone. Run with -Ppictures=widget; the files land in build/pictures. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "en-rUS-w411dp-h914dp-xxhdpi")
class WidgetPicturesTest {
    private val context = ApplicationProvider.getApplicationContext<Context>()

    private fun card(trip: Trip) = TripCard.of(trip, Demo.USER, trip.places, trip.thingsToDo, trip.bookings, trip.packing)!!

    private fun stages(): Map<String, TripGlance> {
        fun glance(card: TripCard, time: String) = TripGlance(listOf(card), null, LocalDateTime.parse(time))
        val spring = card(Demo.trip.copy(startDate = "2027-04-15", placeId = "2", cover = "beach"))
        val owing = card(Demo.lake.copy(costs = Demo.lake.costs.map { it.copy(paidBy = "maya") }, payments = emptyList()))
        val long = spring.copy(
            name = "Grandma and Grandpa's 50th anniversary", cover = "city", place = "San Francisco", startDay = "2027-12-28", nights = 9, people = 23, stops = emptyList(),
            before = listOf(TripCard.Step("Settle up with Sofia Montgomery-Castellanos", "See what you owe", StepIcon.Money, "settle")) + spring.before,
        )
        return mapOf(
            "1-planning" to glance(card(Demo.trip), "2027-04-01T09:00"), "2-before" to glance(card(Demo.lake), "2027-06-06T09:00"),
            "3-today" to glance(spring, "2027-04-15T07:40"), "4-during" to glance(spring, "2027-04-16T09:00"), "5-over" to glance(owing, "2027-06-15T09:00"),
            "6-none" to TripGlance(emptyList(), null, LocalDateTime.now()), "7-closed" to TripGlance(null, null, LocalDateTime.now()), "8-long" to glance(long, "2027-06-15T09:00"),
        )
    }

    @OptIn(ExperimentalGlanceRemoteViewsApi::class)
    private fun draw(name: String, glance: TripGlance, real: DpSize) {
        val views = runBlocking { GlanceRemoteViews().compose(context, real) { TripGlanceView(glance) } }.remoteViews
        val scale = context.resources.displayMetrics.density
        val (width, height) = (real.width.value * scale).toInt() to (real.height.value * scale).toInt()
        val parent = FrameLayout(context)
        val view = views.apply(context, parent)
        parent.addView(view)
        parent.measure(MeasureSpec.makeMeasureSpec(width, MeasureSpec.EXACTLY), MeasureSpec.makeMeasureSpec(height, MeasureSpec.EXACTLY))
        parent.layout(0, 0, width, height)
        val picture = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        parent.draw(Canvas(picture))
        File("build/pictures").mkdirs()
        File("build/pictures/widget-$name.png").outputStream().use { assertTrue(picture.compress(Bitmap.CompressFormat.PNG, 100, it)) }
    }

    @Test
    fun everySize() {
        assumeTrue("widget" in System.getProperty("pictures").orEmpty().split(","))
        for ((look, text) in listOf("" to 1f, "dark-" to 1f, "large-" to 2f)) {
            RuntimeEnvironment.setQualifiers(if (look == "dark-") "+night" else "+notnight")
            RuntimeEnvironment.setFontScale(text)
            stages().forEach { (stage, glance) ->
                // As big as they are on a Pixel
                draw("$look$stage-small", glance, DpSize(172.dp, 190.dp))
                draw("$look$stage-medium", glance, DpSize(360.dp, 190.dp))
                draw("$look$stage-large", glance, DpSize(360.dp, 400.dp))
                // The smallest it can be
                if (look == "") draw("least-$stage-small", glance, DpSize(140.dp, 120.dp))
                if (look == "") draw("least-$stage-medium", glance, DpSize(270.dp, 120.dp))
            }
        }
    }
}
