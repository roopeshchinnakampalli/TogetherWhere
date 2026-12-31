package com.roopesh.togetherwhere.data

import androidx.compose.runtime.key
import com.roopesh.togetherwhere.ui.Picture
import java.net.URI
import java.time.LocalDate
import java.time.LocalTime
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.time.temporal.ChronoUnit
import java.util.Locale
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.put

// The trip's tools: the group's chat link, photo albums, bookings and who brings what, and the pictures people pick for themselves

/** Something a friend added. It's hidden from people who blocked them. */
interface Added { val addedBy: String }

@Serializable
data class PhotoLink(
    val id: String,
    @SerialName("added_by") override val addedBy: String,
    val name: String,
    val url: String,
    @SerialName("created_at") val createdAt: String = "",
) : Added

@Serializable
enum class BookingKind(val key: String, val label: String, val example: String) {
    @SerialName("stay") Stay("stay", "Stay", "Cabin by the lake"),
    @SerialName("flight") Flight("flight", "Flight", "Flight there"),
    @SerialName("car") Car("car", "Car", "Van from the airport"),
    @SerialName("other") Other("other", "Other", "Concert tickets"),
}

@Serializable
data class Booking(
    /** Empty until it's saved */
    val id: String = "",
    @SerialName("added_by") override val addedBy: String,
    val kind: BookingKind,
    val name: String,
    @SerialName("start_day") val startDay: String,
    /** "08:05:00", as printed on the booking, wherever that is */
    @SerialName("start_time") val startTime: String? = null,
    @SerialName("end_day") val endDay: String? = null,
    val confirmation: String = "",
    /** Where it is, as typed: a street address, or an airport */
    val address: String? = null,
    /** False when only the person who added it can see it */
    val everyone: Boolean,
) : Added {
    /** "Apr 15 to 18" or "Apr 15, 8:05 AM" */
    fun whenText(locale: Locale = Locale.getDefault()): String {
        val start = LocalDate.parse(startDay)
        if (endDay != null) return dateRange(start, ChronoUnit.DAYS.between(start, LocalDate.parse(endDay)).toInt(), locale)
        val day = start.format(DateTimeFormatter.ofPattern("MMM d", locale))
        return if (startTime == null) day else "$day, ${clock(LocalTime.parse(startTime), locale)}"
    }
}

fun clock(time: LocalTime, locale: Locale = Locale.getDefault()): String = time.format(DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT).withLocale(locale))

@Serializable
data class PackingItem(
    val id: String,
    @SerialName("added_by") override val addedBy: String,
    val name: String,
    /** Empty while nobody has said they'll bring it */
    @SerialName("brought_by") val broughtBy: String? = null,
    @SerialName("created_at") val createdAt: String = "",
) : Added

// Money

/** The app is for the US and India */
enum class Money(val code: String) {
    Dollars("USD"), Rupees("INR");

    companion object {
        /** What a new trip splits its costs in: by where the person said they live, or by the phone's region if that's somewhere else or not known yet */
        fun usual(home: Home?, region: String = Locale.getDefault().country): Money = when (home) {
            Home.India -> Rupees
            Home.US -> Dollars
            else -> if (region == "IN") Rupees else Dollars
        }
    }
}

// People

/** The little picture and the color someone picked for themselves. Kept as words, so that both apps draw the same thing. */
@Serializable
data class Face(@SerialName("avatar") val picture: String? = null, @SerialName("avatar_color") val color: String? = null) {
    class Picture(val id: String, val emoji: String, val name: String)
    class Shade(val id: String, val argb: Long, val name: String)

    /** Null for a word that a newer app might have saved */
    val emoji: String? get() = pictures.firstOrNull { it.id == picture }?.emoji
    val argb: Long? get() = colors.firstOrNull { it.id == color }?.argb

    companion object {
        /** The same as on the iPhone. The database only checks that these are short words, so more can be added in both. */
        val pictures = listOf(
            Picture("fox", "🦊", "Fox"), Picture("panda", "🐼", "Panda"), Picture("owl", "🦉", "Owl"), Picture("turtle", "🐢", "Turtle"),
            Picture("butterfly", "🦋", "Butterfly"), Picture("octopus", "🐙", "Octopus"), Picture("cactus", "🌵", "Cactus"), Picture("melon", "🍉", "Watermelon"),
            Picture("mountain", "🏔️", "Mountain"), Picture("surfer", "🏄", "Surfer"), Picture("backpack", "🎒", "Backpack"), Picture("compass", "🧭", "Compass"),
            Picture("lion", "🦁", "Lion"), Picture("tiger", "🐯", "Tiger"), Picture("monkey", "🐵", "Monkey"), Picture("koala", "🐨", "Koala"),
            Picture("penguin", "🐧", "Penguin"), Picture("frog", "🐸", "Frog"), Picture("unicorn", "🦄", "Unicorn"), Picture("dinosaur", "🦖", "Dinosaur"),
            Picture("whale", "🐳", "Whale"), Picture("shark", "🦈", "Shark"), Picture("parrot", "🦜", "Parrot"), Picture("flamingo", "🦩", "Flamingo"),
            Picture("sloth", "🦥", "Sloth"), Picture("llama", "🦙", "Llama"), Picture("bee", "🐝", "Bee"), Picture("alien", "👽", "Alien"),
            Picture("robot", "🤖", "Robot"), Picture("ghost", "👻", "Ghost"), Picture("astronaut", "🧑‍🚀", "Astronaut"), Picture("ninja", "🥷", "Ninja"),
            Picture("wizard", "🧙", "Wizard"), Picture("mermaid", "🧜", "Merperson"), Picture("superhero", "🦸", "Superhero"), Picture("pirate", "🏴‍☠️", "Pirate flag"),
            Picture("rocket", "🚀", "Rocket"), Picture("camper", "🚐", "Camper van"), Picture("palm", "🌴", "Palm tree"), Picture("pizza", "🍕", "Pizza"),
            Picture("avocado", "🥑", "Avocado"), Picture("donut", "🍩", "Donut"),
        )
        val colors = listOf(
            Shade("sun", 0xFFF9BC15, "Yellow"), Shade("coral", 0xFFFF7F6B, "Coral"), Shade("mint", 0xFF7FD6B5, "Mint"),
            Shade("sky", 0xFF72B9F5, "Sky blue"), Shade("lilac", 0xFFB798EA, "Lilac"), Shade("rose", 0xFFF08FB8, "Pink"),
        )
    }
}

// Links

/** The first web link in some text, always secure: messaging apps put words around the links they share. Null when there is none. */
fun findLink(text: String): String? {
    val words = text.split(Regex("\\s+")).filter { it.isNotEmpty() }
    // A full link wins over something that only looks like an address
    return words.sortedBy { "://" !in it }.firstNotNullOfOrNull { word ->
        val address = when {
            word.startsWith("https://", ignoreCase = true) -> word.drop(8)
            word.startsWith("http://", ignoreCase = true) -> word.drop(7)
            "://" in word -> return@firstNotNullOfOrNull null
            else -> word
        }
        "https://$address".takeIf { it.length <= 1000 && Regex("""([A-Za-z0-9-]+\.)+[A-Za-z]{2,}""").matches(host(it)) }
    }
}

private fun host(link: String): String = runCatching { URI(link).host }.getOrNull().orEmpty().lowercase()

private val services = listOf(
    "photos.app.goo.gl" to "Google Photos", "photos.google.com" to "Google Photos", "drive.google.com" to "Google Drive", "icloud.com" to "iCloud",
    "dropbox.com" to "Dropbox", "1drv.ms" to "OneDrive", "onedrive.live.com" to "OneDrive", "flickr.com" to "Flickr",
    "whatsapp.com" to "WhatsApp", "t.me" to "Telegram", "telegram.me" to "Telegram", "signal.group" to "Signal", "m.me" to "Messenger", "messenger.com" to "Messenger",
    "discord.gg" to "Discord", "discord.com" to "Discord", "groupme.com" to "GroupMe",
)

/** Where a link goes: "Google Photos", or its address when we don't know it */
fun linkService(link: String): String {
    val host = host(link)
    return services.firstOrNull { (site, _) -> host == site || host.endsWith(".$site") }?.second ?: host.removePrefix("www.")
}

// Wording

/** Friends who haven't marked any day yet, while the dates are still open */
fun Trip.waitingFor(me: Member): List<Member> = if (startDate != null) emptyList() else people.filter { it.id != me.id && it.freeDays.isEmpty() }

fun Trip.reminder(names: List<String>): String =
    "${nameList(names)}, which days work for \"$name\"? Open Togetherwhere and tap the days you're free, so that we can set the dates."
