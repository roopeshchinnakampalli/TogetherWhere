package com.roopesh.togetherwhere.data

import androidx.compose.runtime.key
import com.roopesh.togetherwhere.BuildConfig
import io.github.jan.supabase.SupabaseClient
import io.github.jan.supabase.auth.Auth
import io.github.jan.supabase.auth.auth
import io.github.jan.supabase.createSupabaseClient
import io.github.jan.supabase.functions.Functions
import io.github.jan.supabase.postgrest.Postgrest
import io.github.jan.supabase.serializer.KotlinXSerializer
import kotlinx.coroutines.withTimeoutOrNull
import kotlinx.serialization.json.Json

/** The one shared Supabase client. Its address and key come from android/local.properties. */
object Backend {
    val isConfigured: Boolean = BuildConfig.SUPABASE_URL.startsWith("https://") && BuildConfig.SUPABASE_KEY.isNotBlank()

    val json = Json { ignoreUnknownKeys = true }

    val client: SupabaseClient by lazy {
        createSupabaseClient(BuildConfig.SUPABASE_URL, BuildConfig.SUPABASE_KEY) {
            defaultSerializer = KotlinXSerializer(json)
            install(Auth)
            install(Postgrest)
            install(Functions)
        }
    }

    val userId: String? get() = client.auth.currentUserOrNull()?.id
}

/**
 * Waits until the saved sign-in is read again, which happens each time the app comes back. Without one, a request
 * would go out as nobody's, and the server would turn it away.
 */
suspend fun SupabaseClient.checkSignIn() {
    withTimeoutOrNull(10_000) { auth.awaitInitialization() }
    checkNotNull(auth.currentAccessTokenOrNull()) { "There's no sign-in to ask with" }
}
