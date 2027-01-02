package com.roopesh.togetherwhere.data

import io.github.jan.supabase.annotations.SupabaseInternal
import io.github.jan.supabase.auth.Auth
import io.github.jan.supabase.auth.MemoryCodeVerifierCache
import io.github.jan.supabase.auth.MemorySessionManager
import io.github.jan.supabase.auth.auth
import io.github.jan.supabase.auth.status.SessionStatus
import io.github.jan.supabase.auth.user.UserSession
import io.github.jan.supabase.createSupabaseClient
import kotlinx.coroutines.async
import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking
import kotlin.time.ExperimentalTime
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@OptIn(ExperimentalTime::class, SupabaseInternal::class)
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class SignInTest {
    private val client = createSupabaseClient("https://example.invalid", "key") {
        install(Auth) {
            sessionManager = MemorySessionManager()
            codeVerifierCache = MemoryCodeVerifierCache()
            autoLoadFromStorage = false
            alwaysAutoRefresh = false
            enableLifecycleCallbacks = false
        }
    }
    private val session = UserSession(accessToken = "token", refreshToken = "again", expiresIn = 3600, tokenType = "bearer")

    @Test
    fun nothingIsAskedWithoutASignIn() = runBlocking {
        client.auth.setSessionStatus(SessionStatus.NotAuthenticated())
        assertTrue(runCatching { client.checkSignIn() }.isFailure)
        client.auth.importSession(session, autoRefresh = false)
        client.checkSignIn()
    }

    /** Coming back to the app, the saved sign-in takes a moment to be read */
    @Test
    fun waitsForTheSavedSignIn() = runBlocking {
        client.auth.setSessionStatus(SessionStatus.Initializing)
        val check = async { client.checkSignIn() }
        delay(200)
        assertFalse(check.isCompleted)
        client.auth.importSession(session, autoRefresh = false)
        check.await()
    }
}
