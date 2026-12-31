package com.roopesh.togetherwhere.data

import android.content.Context
import android.location.Address
import android.location.Geocoder
import android.location.Location
import android.util.Log
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateMapOf
import com.roopesh.togetherwhere.ui.of
import com.roopesh.togetherwhere.ui.spots
import java.io.IOException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.add

/** Asks the phone's own address lookup where things are. Nothing it answers is stored: it's asked again the next time the app runs. */
object PlaceFinder {
    data class Found(val lat: Double, val lon: Double)

    val spots = mutableStateMapOf<String, Found>()

    /** Asked, whatever the answer was. A question that failed for want of a connection can be asked again. */
    private val asked = mutableSetOf<String>()

    /** Finds the first result within [within] kilometers of [near] that will do */
    suspend fun find(context: Context, key: String, words: String, near: Place?, within: Int = Int.MAX_VALUE, fits: (String) -> Boolean = { true }) {
        if (words.isBlank() || !Geocoder.isPresent() || !asked.add(key)) return
        val lat = near?.lat
        val lon = near?.lon
        try {
            @Suppress("DEPRECATION")   // the newer call does the same with a listener, and older phones don't have it
            val answers = withContext(Dispatchers.IO) {
                val finder = Geocoder(context)
                val close = if (lat == null || lon == null) emptyList() else finder.getFromLocationName(words, 5, lat - 1, lon - 1, lat + 1, lon + 1).orEmpty()
                close.ifEmpty { finder.getFromLocationName(words, 5).orEmpty() }
            }
            answers.firstOrNull { it.hasLatitude() && it.hasLongitude() && fits(it.words()) && (lat == null || lon == null || kilometers(lat, lon, it) < within) }
                ?.let { spots[key] = Found(it.latitude, it.longitude) }
        } catch (e: IOException) {
            Log.w("Togetherwhere", "Couldn't look up an address", e)
            asked.remove(key)
        } catch (e: IllegalArgumentException) {
            Log.w("Togetherwhere", "Nothing to look up", e)
        }
    }

    private fun Address.words() = listOfNotNull(featureName, getAddressLine(0)).joinToString(" ")

    private fun kilometers(lat: Double, lon: Double, to: Address): Float =
        FloatArray(1).also { Location.distanceBetween(lat, lon, to.latitude, to.longitude, it) }[0] / 1000

    /** The sample trips have their places with them */
    fun useSamples() {
        spots += mapOf(
            "idea:a1" to Found(44.2869, -73.9799), "idea:a2" to Found(44.2187, -73.8604), "idea:a4" to Found(44.3483, -73.8775),
            "at:saranac ave, lake placid, ny" to Found(44.2876, -73.9925), "at:s virginia dare trail, nags head, nc" to Found(35.9571, -75.6241),
            "at:norfolk international airport" to Found(36.8946, -76.2012),
        )
    }
}

/** Names its address when it's looked up. Bookings at the same address share it. */
val Booking.spotKey: String? get() = address?.trim()?.lowercase()?.takeIf { it.isNotEmpty() }?.let { "at:$it" }

/** Turns an idea such as "Walk around Mirror Lake" into something a map can find, and checks that the answer is that place */
object IdeaSpot {
    private val doing = (
        "a an and around along at bike boat browse by climb day drive eat enjoy explore for from go hike in kayak " +
            "of on paddle relax ride see ski stroll swim take the through to tour trip try up visit walk watch with"
        ).split(" ").toSet()

    /** Words that many places share, so they prove nothing */
    private val common = (
        "beach cafe center falls garden gardens high historic island lake market mountain mt mount museum old park peak restaurant " +
            "river state town trail view village"
        ).split(" ").toSet()

    private fun words(text: String) = text.lowercase().replace('\u2019', '\'').split(Regex("[^\\p{L}\\p{N}']+")).filter { it.isNotEmpty() }.toSet()

    /** The idea without what you do there: "Mirror Lake" */
    fun place(idea: String): String = idea.split(" ").dropWhile { it.lowercase() in doing }.joinToString(" ")

    /** True when both share a word that says which place it is: not what you do there, a word many places have, or the town */
    fun matches(idea: String, found: String, town: String): Boolean = (words(idea) - doing - common - words(town)).any { it in words(found) }
}
