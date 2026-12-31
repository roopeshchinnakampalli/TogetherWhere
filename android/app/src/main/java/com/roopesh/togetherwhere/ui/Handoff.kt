package com.roopesh.togetherwhere.ui

import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.ClipDescription
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.os.Build
import android.provider.CalendarContract
import android.util.Log
import android.view.textclassifier.TextClassifier
import androidx.compose.ui.draw.clip
import androidx.core.net.toUri
import com.roopesh.togetherwhere.data.Trip
import java.time.ZoneOffset

// Handing something to another app on the phone

/** False when nothing on the phone can do it */
private fun Context.tryStart(intent: Intent): Boolean = try {
    startActivity(intent)
    true
} catch (e: ActivityNotFoundException) {
    Log.w("Togetherwhere", "No app for ${intent.action}", e)
    false
}

fun openPage(context: Context, link: String): Boolean = context.tryStart(Intent(Intent.ACTION_VIEW, link.toUri()))

/** Opens an app, or its page in the store when it isn't on the phone */
fun openApp(context: Context, id: String) {
    val app = context.packageManager.getLaunchIntentForPackage(id)
    if (app == null || !context.tryStart(app)) openPage(context, "https://play.google.com/store/apps/details?id=$id")
}

fun shareText(context: Context, text: String) {
    context.tryStart(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text), null))
}

/** A new text message. The person picks who gets it. */
fun startGroupText(context: Context, text: String): Boolean = context.tryStart(Intent(Intent.ACTION_SENDTO, "smsto:".toUri()).putExtra("sms_body", text))

/** The calendar app's own "new event" page with the trip filled in. It needs no access to the calendar. */
fun addToCalendar(context: Context, trip: Trip): Boolean {
    val start = trip.start ?: return false
    // Whole days are midnight to midnight in UTC, and the end is the day after the last one
    fun millis(days: Long) = start.plusDays(days).atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli()
    return context.tryStart(
        Intent(Intent.ACTION_INSERT, CalendarContract.Events.CONTENT_URI)
            .putExtra(CalendarContract.Events.TITLE, trip.name)
            .putExtra(CalendarContract.Events.EVENT_LOCATION, trip.place?.let { listOfNotNull(it.name, it.region).joinToString(", ") })
            .putExtra(CalendarContract.EXTRA_EVENT_ALL_DAY, true)
            .putExtra(CalendarContract.EXTRA_EVENT_BEGIN_TIME, millis(0))
            .putExtra(CalendarContract.EXTRA_EVENT_END_TIME, millis(trip.nights + 1L)),
    )
}

/** True when the app should say that it was copied. Newer phones say so themselves. */
fun copy(context: Context, label: String, text: String): Boolean {
    context.getSystemService(ClipboardManager::class.java).setPrimaryClip(ClipData.newPlainText(label, text))
    return Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU
}

private fun isText(kind: ClipDescription) = kind.hasMimeType("text/*") || kind.hasMimeType(ClipDescription.MIMETYPE_TEXT_URILIST)

/** Looks only at what kind of thing was copied, so the phone doesn't say that the app read it. Newer phones can tell a link from other words. */
fun hasLinkToPaste(context: Context): Boolean {
    val kind = context.getSystemService(ClipboardManager::class.java).primaryClipDescription ?: return false
    if (!isText(kind)) return false
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S || kind.classificationStatus != ClipDescription.CLASSIFICATION_COMPLETE) return true
    return kind.hasMimeType(ClipDescription.MIMETYPE_TEXT_URILIST) || kind.getConfidenceScore(TextClassifier.TYPE_URL) > 0.3f
}

fun pasted(context: Context): String? {
    val clip = context.getSystemService(ClipboardManager::class.java).primaryClip ?: return null
    return if (isText(clip.description) && clip.itemCount > 0) clip.getItemAt(0).coerceToText(context)?.toString() else null
}
