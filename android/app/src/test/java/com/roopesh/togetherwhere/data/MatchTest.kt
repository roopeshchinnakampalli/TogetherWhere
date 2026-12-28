package com.roopesh.togetherwhere.data

import java.time.Instant
import kotlinx.serialization.json.Json
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class MatchTest {
    /** The shape the database sends, taken from a real response */
    @Test
    fun `reads the matchmaker from the server`() {
        val trip = Json { ignoreUnknownKeys = true }.decodeFromString<Trip>(
            """
            {"id":"t","name":"Test","cover":"lake","nights":2,"currency":"USD","invite_code":"CMXTPS","start_date":null,"place_id":"p",
             "members":[{"id":"a","name":"Ana","role":"organizer","left_at":null,"user_id":"u","free_days":[],"joined_at":"1"}],
             "places":[{"id":"p","lat":43.9,"lon":-69.8,"name":"Bath","cover":"lake","votes":[],"region":"Maine, United States","matched":true,"cost_cents":41000,"suggested_by":"a"}],
             "costs":[],"payments":[],"answers":[{"moods":["Hiking"],"member_id":"a"}],
             "searches":[{"id":"s","kind":"places","status":"done","place_id":null,"created_at":"2026-12-28T16:22:26.278231+00:00"}],
             "ideas":[{"id":"i","lat":43.9,"lon":-69.8,"know":"Cold.","name":"Bath","cover":"lake","region":"Maine, United States","reasons":[{"text":"Trails","members":["a"]}],"trip_id":"t","place_id":"p","position":1,"search_id":"s","cost_cents":null}],
             "activities":[{"id":"k","why":"","fits":[],"name":"Kayak","town":"","cover":"camping","price":"","votes":[{"member_id":"a"}],"website":null,"added_by":"a","duration":"","on_dates":"","place_id":"p","created_at":"2026-12-28T16:22:26.284223+00:00"}]}
            """,
        )
        assertEquals(listOf("Bath"), trip.newestIdeas.map { it.name })
        assertEquals(listOf("Ana"), trip.answered.map { it.name })
        assertEquals(SearchKind.Places, trip.lastSearch(SearchKind.Places)?.kind)
        assertTrue(trip.todoSet)
    }

    @Test
    fun `a search the server gave up on is over`() {
        val search = MatchSearch("s", SearchKind.Places, null, "running", "2026-12-28T16:22:26.278231+00:00")
        assertTrue(search.isRunning(Instant.parse("2026-12-28T16:24:00Z")))
        assertFalse(search.isRunning(Instant.parse("2026-12-28T16:28:00Z")))
        assertFalse(search.copy(status = "done").isRunning(Instant.parse("2026-12-28T16:24:00Z")))
    }

    /** Right after a search starts, the trip on screen can be older than the search */
    @Test
    fun `a search we have not loaded yet did not fail`() {
        val now = Instant.now()
        fun trip(vararg searches: MatchSearch) = Trip(id = "t", name = "Test", cover = "lake", nights = 2, inviteCode = "CMXTPS", searches = searches.toList())
        fun search(status: String, secondsAgo: Long, id: String = "s") = MatchSearch(id, SearchKind.Places, null, status, now.minusSeconds(secondsAgo).toString())
        assertEquals(SearchProgress.Looking, trip().progress("s"))
        assertEquals(SearchProgress.Looking, trip(search("done", 900, "older")).progress("s"))
        assertEquals(SearchProgress.Looking, trip(search("running", 5)).progress("s"))
        assertEquals(SearchProgress.Worked, trip(search("done", 5)).progress("s"))
        assertEquals(SearchProgress.Failed, trip(search("failed", 5)).progress("s"))
        assertEquals(SearchProgress.Failed, trip(search("running", 400)).progress("s"))
    }

    @Test
    fun `names are listed as people say them`() {
        assertEquals("you", nameList(listOf("You")))
        assertEquals("Maya, Dev and you", nameList(listOf("Maya", "Dev", "You")))
        assertEquals("1 search", plural(1, "search", "searches"))
        assertEquals("2 searches", plural(2, "search", "searches"))
    }
}
