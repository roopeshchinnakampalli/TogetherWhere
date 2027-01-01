package com.roopesh.togetherwhere.widget

import android.content.Intent
import android.os.Build
import androidx.annotation.ColorRes
import androidx.annotation.DrawableRes
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.net.toUri
import androidx.glance.ColorFilter
import androidx.glance.GlanceModifier
import androidx.glance.Image
import androidx.glance.ImageProvider
import androidx.glance.LocalContext
import androidx.glance.LocalSize
import androidx.glance.action.clickable
import androidx.glance.appwidget.action.actionStartActivity
import androidx.glance.appwidget.appWidgetBackground
import androidx.glance.appwidget.cornerRadius
import androidx.glance.background
import androidx.glance.layout.Alignment
import androidx.glance.layout.Box
import androidx.glance.layout.Column
import androidx.glance.layout.ColumnScope
import androidx.glance.layout.ContentScale
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxHeight
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.size
import androidx.glance.layout.width
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider
import com.roopesh.togetherwhere.MainActivity
import com.roopesh.togetherwhere.R
import com.roopesh.togetherwhere.data.StepIcon
import com.roopesh.togetherwhere.data.TripCard
import com.roopesh.togetherwhere.data.TripGlance
import com.roopesh.togetherwhere.data.TripGlance.Moment
import com.roopesh.togetherwhere.data.TripLink
import com.roopesh.togetherwhere.data.dateRange
import com.roopesh.togetherwhere.data.plural
import com.roopesh.togetherwhere.ui.Cover
import java.time.format.DateTimeFormatter

// The widget in Android's three usual sizes

private val White = ColorProvider(Color.White)
private val Ink = color(R.color.widget_ink)
private val Muted = color(R.color.widget_muted)
private val OnTint = color(R.color.widget_on_tint)

private fun color(@ColorRes id: Int) = ColorProvider(id)

/** Follows the phone's text size, up to where the words still fit. What's big already stays as it is. */
@Composable
private fun size(points: Float): TextUnit = (points * minOf(1f, (if (points > 20) 1f else if (isShort) 1.1f else 1.3f) / LocalContext.current.resources.configuration.fontScale)).sp

private val isShort: Boolean @Composable get() = LocalSize.current.height < TripWidget.Small.height

@Composable
private fun Words(text: String, size: Float, color: ColorProvider = Ink, strong: Boolean = false, lines: Int = 1) {
    if (text.isNotEmpty()) Text(text, style = TextStyle(color, size(size), if (strong) FontWeight.Bold else FontWeight.Normal), maxLines = if (isShort) 1 else lines)
}

@Composable
private fun GlanceModifier.opens(link: TripLink?): GlanceModifier {
    val app = Intent(LocalContext.current, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    return clickable(actionStartActivity(if (link == null) app else app.setAction(Intent.ACTION_VIEW).setData(link.url.toUri())))
}

/** What the whole widget opens. Rows in the larger sizes open their own page. */
private val TripGlance.link: TripLink? get() {
    val trip = card ?: return if (moment == Moment.NoTrip) TripLink(null) else null
    return when (moment) {
        is Moment.Next -> TripLink(trip.id, "bookings")
        Moment.Planning, Moment.Over -> TripLink(trip.id, step?.page ?: TripLink.TRIP)
        else -> TripLink(trip.id)
    }
}

/** The big number or word, and what it counts */
private val TripGlance.big: Pair<String, String> get() {
    val nights = card?.nights ?: 0
    return when (val now = moment) {
        is Moment.Before -> "${now.days}" to if (now.days == 1) "day to go" else "days to go"
        is Moment.During -> if (nights == 0) "Today" to "Day trip" else "Day ${now.day}" to "of ${nights + 1}"
        is Moment.Next -> now.stop.clock.orEmpty() to now.stop.title
        Moment.Over -> "Over" to card?.last?.format(DateTimeFormatter.ofPattern("MMM d")).orEmpty()
        Moment.Planning -> if (nights == 0) "1" to "day" else "$nights" to if (nights == 1) "night" else "nights"
        Moment.Closed, Moment.NoTrip -> "" to ""
    }
}

/** "Lake Placid, Jun 11 to 13" */
private val TripCard.note: String get() {
    val day = start ?: return "${place ?: "No dates yet"}, ${plural(people, "person", "people")}"
    return listOfNotNull(place, dateRange(day, nights)).joinToString(", ")
}

@Composable
fun TripGlanceView(glance: TripGlance) {
    val size = LocalSize.current
    val card = glance.card
    Box(GlanceModifier.fillMaxSize().appWidgetBackground().round(android.R.dimen.system_app_widget_background_radius).background(R.color.widget_card).opens(glance.link)) {
        when {
            glance.moment == Moment.Closed -> Ask(StepIcon.Trip, "See your trip here", "Open the app first")
            card == null -> OnColor("No trip yet", "Where to?", "Start a trip", if (isShort) 22f else 26f)
            size.width < TripWidget.Medium.width -> Small(glance, card)
            size.height < TripWidget.Large.height -> Medium(glance, card)
            else -> Large(glance, card)
        }
    }
}

/** The phone's own corners, from Android 12 */
private fun GlanceModifier.round(radius: Int): GlanceModifier = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) cornerRadius(radius) else this

// Parts

@Composable
private fun Icon(icon: StepIcon, size: Dp = 36.dp, strong: Boolean = false) = Box(
    GlanceModifier.size(size).cornerRadius(size / 2).background(if (strong) R.color.widget_go else R.color.widget_tint), Alignment.Center,
) { Image(ImageProvider(icon.picture), null, GlanceModifier.size(size * 0.55f), colorFilter = ColorFilter.tint(if (strong) White else OnTint)) }

@get:DrawableRes
private val StepIcon.picture: Int get() = when (this) {
    StepIcon.Days -> R.drawable.widget_days
    StepIcon.Place -> R.drawable.widget_place
    StepIcon.Things -> R.drawable.widget_things
    StepIcon.Money -> R.drawable.widget_money
    StepIcon.Packing -> R.drawable.widget_packing
    StepIcon.People -> R.drawable.widget_people
    StepIcon.Done -> R.drawable.widget_done
    StepIcon.Photos -> R.drawable.widget_photos
    StepIcon.Flight -> R.drawable.widget_flight
    StepIcon.Car -> R.drawable.widget_car
    StepIcon.Stay -> R.drawable.widget_stay
    StepIcon.Trip -> R.drawable.widget_trip
}

/** Words on the trip's picture, or on blue without a [cover] */
@Composable
private fun Panel(cover: String?, modifier: GlanceModifier, padding: Dp = 14.dp, content: @Composable ColumnScope.() -> Unit) = Box(modifier.background(R.color.widget_go)) {
    if (cover != null) {
        Image(ImageProvider(Cover.of(cover).image), null, GlanceModifier.fillMaxSize(), ContentScale.Crop)
        Image(ImageProvider(R.drawable.widget_shade), null, GlanceModifier.fillMaxSize(), ContentScale.FillBounds)
    }
    Column(GlanceModifier.fillMaxSize().padding(padding), content = content)
}

/** A name at the top and one big thing at the bottom */
@Composable
private fun OnColor(top: String, big: String, under: String, size: Float, cover: String? = null, lines: Int = 1) = Panel(cover, GlanceModifier.fillMaxSize(), if (isShort) 12.dp else 16.dp) {
    Words(top, 15f, White, strong = true, lines = 2)
    Spacer(GlanceModifier.defaultWeight())
    Words(big, size, White, strong = true)
    Words(under, 15f, White, strong = true, lines = lines)
}

@Composable
private fun Ask(icon: StepIcon, title: String, note: String) = Column(GlanceModifier.fillMaxSize().padding(if (isShort) 12.dp else 16.dp)) {
    Icon(icon, if (isShort) 34.dp else 40.dp, strong = true)
    Spacer(GlanceModifier.defaultWeight())
    Words(title, 17f, strong = true, lines = 3)
    Words(note, 13f, Muted)
}

@Composable
private fun StepRow(card: TripCard, step: TripCard.Step, modifier: GlanceModifier, label: String? = null) =
    Row(modifier.fillMaxWidth().opens(TripLink(card.id, step.page)), verticalAlignment = Alignment.CenterVertically) {
        Icon(step.icon)
        Spacer(GlanceModifier.width(10.dp))
        Column {
            if (label != null) Words(label, 12f, Muted)
            Words(step.title, 15f, if (label == null) Ink else OnTint, strong = true)
            if (label == null) Words(step.note, 13f, Muted)
        }
    }

// Sizes

@Composable
private fun Small(glance: TripGlance, card: TripCard) {
    val (big, under) = glance.big
    val step = glance.step
    when (glance.moment) {
        is Moment.Next -> OnColor("Next today", big, under, 26f, lines = 2)
        Moment.Planning -> Ask(step?.icon ?: StepIcon.Days, step?.title.orEmpty(), card.name)
        Moment.Over -> if (step != null) Ask(step.icon, step.title, card.name) else OnColor(card.name, big, under, 34f, card.cover)
        is Moment.During -> OnColor(card.place ?: card.name, big, under, 34f, card.cover)
        else -> OnColor(card.name, big, under, if (isShort) 36f else 48f, card.cover)
    }
}

@Composable
private fun Medium(glance: TripGlance, card: TripCard) = Row(GlanceModifier.fillMaxSize().padding(10.dp)) {
    val (big, under) = glance.big
    val isNext = glance.moment is Moment.Next
    Panel(card.cover.takeIf { !isNext }, GlanceModifier.width(116.dp).fillMaxHeight().cornerRadius(18.dp), 12.dp) {
        if (isNext) Words("Next today", 13f, White, strong = true)
        Spacer(GlanceModifier.defaultWeight())
        Words(big, if (big.length > 4) 20.5f else if (isShort) 34f else 44f, White, strong = true)
        Words(under, 14f, White, strong = true, lines = if (isNext) 2 else 1)
    }
    Spacer(GlanceModifier.width(14.dp))
    Column(GlanceModifier.defaultWeight().fillMaxHeight().padding(vertical = 4.dp)) {
        // What comes after the next booking, or the trip and the one thing to do
        val rows = if (isNext) glance.rows(3).drop(1) else emptyList()
        if (isNext) rows.forEach { StepRow(card, it, GlanceModifier.defaultWeight()) } else {
            Words(card.name, 17f, strong = true, lines = 2)
            Words(card.note, 14f, Muted, lines = 2)
            Spacer(GlanceModifier.defaultWeight())
            glance.rows(1).firstOrNull()?.let {
                StepRow(card, it, GlanceModifier, if (glance.moment is Moment.During) "Today" else if (it.icon == StepIcon.Done) "All set" else "Next")
            }
        }
    }
}

@Composable
private fun Large(glance: TripGlance, card: TripCard) = Column(GlanceModifier.fillMaxSize().padding(10.dp)) {
    val (big, under) = glance.big
    Panel(card.cover, GlanceModifier.fillMaxWidth().height(124.dp).cornerRadius(18.dp)) {
        Spacer(GlanceModifier.defaultWeight())
        Row(GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.Bottom) {
            Column(GlanceModifier.defaultWeight()) {
                Words(card.name, 20f, White, strong = true, lines = 2)
                Words(card.note, 14f, White)
            }
            Spacer(GlanceModifier.width(10.dp))
            Column(horizontalAlignment = Alignment.End) {
                Words(big, if (big.length < 4) 42f else 24f, White, strong = true)
                Words(if (glance.moment is Moment.Next) "Next today" else under, 14f, White, strong = true)
            }
        }
    }
    Column(GlanceModifier.fillMaxWidth().defaultWeight().padding(horizontal = 6.dp)) {
        val rows = glance.rows()
        rows.forEach { StepRow(card, it, if (rows.size < 3) GlanceModifier.height(76.dp) else GlanceModifier.defaultWeight()) }
    }
}
