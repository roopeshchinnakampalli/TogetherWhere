package com.roopesh.togetherwhere.data

import android.util.Log
import com.roopesh.togetherwhere.shown
import com.roopesh.togetherwhere.ui.of
import java.io.File
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.serialization.Serializable

/**
 * What the app knew the last time it loaded, kept on the phone so that it opens with the trips at once.
 * It has everything the trips need to be shown the right way: who is blocked, and that the age question was answered.
 */
@Serializable
data class LastTime(
    val userId: String,
    val name: String,
    val face: Face,
    val blocked: Set<String>,
    val home: Home,
    /** The trips as the server sent them */
    val answer: String,
) {
    val trips: List<Trip> get() = Backend.json.decodeFromString(answer)
}

/** Keeps [LastTime] in a folder that the phone doesn't back up. One thing at a time, so that nothing is written after it was all forgotten. */
class LastTimeFile(folder: File) {
    private val file = File(folder, "last-time.json")
    private val line = Mutex()

    suspend fun keep(last: LastTime) = quietly {
        val next = File(file.path + ".new")
        next.writeText(Backend.json.encodeToString(LastTime.serializer(), last))
        next.renameTo(file)
    }

    /** Null when it was someone else, or an older version of the app that kept it differently */
    suspend fun read(userId: String): Pair<LastTime, List<Trip>>? = quietly {
        if (!file.exists()) return@quietly null
        Backend.json.decodeFromString(LastTime.serializer(), file.readText()).takeIf { it.userId == userId }?.let { it to it.trips }
    }

    /** When someone signs out or deletes their account, nothing of theirs stays on the phone */
    suspend fun forget() = quietly { file.delete() }

    private suspend fun <T> quietly(work: () -> T): T? = withContext(Dispatchers.IO) {
        line.withLock {
            try {
                work()
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                Log.w("Togetherwhere", "The trips on this phone", e)
                null
            }
        }
    }
}
