package com.roopesh.togetherwhere

import com.roopesh.togetherwhere.data.Activity
import com.roopesh.togetherwhere.data.Api
import com.roopesh.togetherwhere.data.Member
import com.roopesh.togetherwhere.data.MyAnswer
import com.roopesh.togetherwhere.data.PlaceIdea
import com.roopesh.togetherwhere.data.SearchKind
import com.roopesh.togetherwhere.data.Trip
import com.roopesh.togetherwhere.data.Vote
import com.roopesh.togetherwhere.data.answer
import com.roopesh.togetherwhere.data.thingsToDo
import com.roopesh.togetherwhere.ui.copy

// What people can do with the matchmaker and with things to do

suspend fun AppViewModel.myAnswer(trip: Trip): MyAnswer? =
    when (demoScreen) {
        null -> Api.myAnswer(trip.id)
        "consent" -> MyAnswer(listOf("Good food", "Nature"), "Boston", "Long drives")
        else -> trip.answer("you")?.let { MyAnswer(it.moods, "Boston") }
    }

/** Only called once you have agreed to share it with Claude: the server takes a saved answer as that agreement. */
fun AppViewModel.saveAnswer(trip: Trip, answer: MyAnswer, done: () -> Unit) = work(done) {
    // [done] can start a search, which would be dropped while this is still busy
    confirmAdult()
    Api.saveAnswer(trip.id, answer)
    refresh(trip.id)
}

fun AppViewModel.deleteAnswer(trip: Trip, done: () -> Unit) = work {
    Api.deleteAnswer(trip.id)
    refresh(trip.id)
    done()
    notice = "Your answer was deleted"
}

fun AppViewModel.startSearch(trip: Trip, kind: SearchKind, done: (String) -> Unit) = work {
    val search = try {
        Api.startSearch(trip.id, kind)
    } finally {
        refresh(trip.id)   // a refusal can mean that a friend was faster
    }
    done(search)
}

fun AppViewModel.addIdeas(trip: Trip, ideas: List<PlaceIdea>) = change(trip.id) { ideas.forEach { Api.addIdea(it.id) } }

fun AppViewModel.reportSuggestion(id: String) = work {
    Api.reportSuggestion(id)
    notice = "Thanks, we'll look at it"
}

/** [refused] runs when the server doesn't allow a word in it */
fun AppViewModel.addActivity(trip: Trip, name: String, refused: () -> Unit) = change(trip.id) {
    try {
        Api.addActivity(trip.id, name)
    } catch (e: Exception) {
        if (isBlockedWord(e)) refused() else throw e
    }
}

fun AppViewModel.deleteActivity(trip: Trip, thing: Activity) =
    change(trip.id, { t -> t.copy(activities = t.activities.filterNot { it.id == thing.id }) }) { Api.deleteActivity(thing.id) }

fun AppViewModel.toggleJoined(trip: Trip, thing: Activity, me: Member) {
    val on = thing.votes.none { it.memberId == me.id }
    val votes = if (on) thing.votes + Vote(me.id) else thing.votes.filterNot { it.memberId == me.id }
    change(trip.id, { t -> t.copy(activities = t.activities.map { if (it.id == thing.id) it.copy(votes = votes) else it }) }) {
        Api.setJoined(trip.id, thing.id, me.id, on)
    }
}

/** Ideas from people you blocked are hidden, as their places are */
fun AppViewModel.visibleThings(trip: Trip): List<Activity> =
    trip.thingsToDo.filter { thing -> thing.addedBy?.let { trip.member(it)?.userId } !in blocked }
