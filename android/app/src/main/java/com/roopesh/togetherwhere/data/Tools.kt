package com.roopesh.togetherwhere.data

import java.net.URI
import java.time.LocalDate
import java.time.LocalTime
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.time.temporal.ChronoUnit
import java.util.Locale
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

// The trip's tools: the group's chat link, photo albums, bookings, who brings what, and how friends pay each other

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
enum class Money(val code: String, val label: String) {
    Dollars("USD", "$ US dollars"), Rupees("INR", "₹ Indian rupees");

    companion object {
        val usual: Money get() = if (Locale.getDefault().country == "IN") Rupees else Dollars
    }
}

/** How friends pay someone: Venmo and PayPal for dollars, UPI for rupees */
@Serializable
data class PayNames(val venmo: String? = null, val paypal: String? = null, val upi: String? = null) {
    fun worksFor(currency: String): Boolean = if (currency == Money.Rupees.code) upi != null else venmo != null || paypal != null

    /** What to fix, or null when every name could be right. The same rules as the database's. */
    val problem: String? get() = when {
        venmo != null && !Regex("[A-Za-z0-9_-]{1,30}").matches(venmo) -> "Check your Venmo username. It has only letters, numbers, - and _."
        paypal != null && !Regex("[A-Za-z0-9]{1,20}").matches(paypal) -> "Check your PayPal.Me name. It has only letters and numbers."
        upi != null && !Regex("[A-Za-z0-9._-]{2,80}@[A-Za-z0-9.-]{2,40}").matches(upi) -> "Check your UPI ID. It looks like name@bank."
        else -> null
    }

    fun venmoLink(cents: Long, note: String): String? =
        venmo?.let { "https://venmo.com/$it?txn=pay&amount=${amount(cents)}&note=${java.net.URLEncoder.encode(note, "UTF-8").replace("+", "%20")}" }

    fun paypalLink(cents: Long): String? = paypal?.let { "https://paypal.me/$it/${amount(cents)}USD" }

    companion object {
        private fun amount(cents: Long) = "${cents / 100}.${"${cents % 100}".padStart(2, '0')}"

        /** "@maya-r" and "https://venmo.com/u/maya-r" are both "maya-r". Null when nothing is left. */
        fun clean(text: String): String? = text.trim().substringBefore('?').trimEnd('/').substringAfterLast('/').trimStart('@').ifEmpty { null }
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
