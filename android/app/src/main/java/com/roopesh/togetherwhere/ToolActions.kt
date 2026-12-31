package com.roopesh.togetherwhere

import androidx.compose.foundation.lazy.items
import com.roopesh.togetherwhere.data.Added
import com.roopesh.togetherwhere.data.Api
import com.roopesh.togetherwhere.data.Booking
import com.roopesh.togetherwhere.data.Member
import com.roopesh.togetherwhere.data.PackingItem
import com.roopesh.togetherwhere.data.PhotoLink
import com.roopesh.togetherwhere.data.Trip
import com.roopesh.togetherwhere.ui.copy

// What people can do with the chat link, photo albums, bookings and the packing list

/** Things from people you blocked are hidden */
fun <T : Added> AppViewModel.shown(trip: Trip, items: List<T>): List<T> = items.filter { trip.member(it.addedBy)?.userId !in blocked }

fun AppViewModel.setChatLink(trip: Trip, link: String?, done: () -> Unit) = work {
    Api.setChatLink(trip.id, link)
    refresh(trip.id)
    done()
    notice = if (link == null) "Chat link removed" else "Chat now opens your group"
}

fun AppViewModel.addPhotos(trip: Trip, me: Member, name: String, link: String, done: () -> Unit) = work {
    Api.addPhotos(trip.id, me.id, name, link)
    refresh(trip.id)
    done()
}

fun AppViewModel.deletePhotos(trip: Trip, photos: PhotoLink) =
    change(trip.id, { t -> t.copy(photos = t.photos.filterNot { it.id == photos.id }) }) { Api.deletePhotos(photos.id) }

fun AppViewModel.saveBooking(trip: Trip, booking: Booking, done: () -> Unit) = work {
    Api.saveBooking(trip.id, booking)
    refresh(trip.id)
    done()
}

fun AppViewModel.deleteBooking(trip: Trip, booking: Booking) =
    change(trip.id, { t -> t.copy(bookings = t.bookings.filterNot { it.id == booking.id }) }) { Api.deleteBooking(booking.id) }

/** [refused] runs when the server doesn't allow a word in it */
fun AppViewModel.addPacking(trip: Trip, me: Member, name: String, refused: () -> Unit) = change(trip.id) {
    try {
        Api.addPacking(trip.id, me.id, name)
    } catch (e: Exception) {
        if (isBlockedWord(e)) refused() else throw e
    }
}

/** Say that you'll bring something, or that you won't after all */
fun AppViewModel.setBringing(trip: Trip, item: PackingItem, member: Member?) =
    change(trip.id, { t -> t.copy(packing = t.packing.map { if (it.id == item.id) it.copy(broughtBy = member?.id) else it }) }) { Api.setBringing(item.id, member?.id) }

fun AppViewModel.deletePacking(trip: Trip, item: PackingItem) =
    change(trip.id, { t -> t.copy(packing = t.packing.filterNot { it.id == item.id }) }) { Api.deletePacking(item.id) }
