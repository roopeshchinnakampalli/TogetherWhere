package com.roopesh.togetherwhere.ui

import androidx.annotation.DrawableRes
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.sp
import com.roopesh.togetherwhere.R

/** Every color that differs between light and dark mode */
@Immutable
data class Palette(
    val isDark: Boolean,
    // Words and surfaces
    val ink: Color,
    val muted: Color,
    val sheet: Color,
    val card: Color,
    val panel: Color,
    val field: Color,
    val line: Color,
    val track: Color,
    val notYet: Color,
    val danger: Color,
    // Buttons: the main one, the quiet one, and a vote you've given
    val go: Color,
    val onGo: Color,
    val tint: Color,
    val onTint: Color,
    val hot: Color,
    val onHot: Color,
    val chosen: Color,
    // The trail and the map
    val trail: Color,
    val onTrail: Color,
    val road: Color,
    val pin: Color,
    val land: Color,
    val contour: Color,
    val water: Color,
    val shallows: Color,
    val border: Color,
    val tree: Color,
    val trunk: Color,
)

val LightPalette = Palette(
    isDark = false,
    ink = Color(0xFF0D2340), muted = Color(0xFF4B5F7A), sheet = Color.White, card = Color.White,
    panel = Color(0xFFEFF5FC), field = Color(0xFFEEF3F9), line = Color(0xFFE1E8F1), track = Color(0xFFD3DEEC),
    notYet = Color(0xFFD8E0EA), danger = Color(0xFFB3261E),
    go = Color(0xFF0B57C9), onGo = Color.White, tint = Color(0xFFE1EDFD), onTint = Color(0xFF0B57C9),
    hot = Color(0xFFFFE4DC), onHot = Color(0xFFA8280F), chosen = Color(0xFF0B57C9),
    trail = Color(0xFFFF5A3D), onTrail = Color.White, road = Color.White, pin = Color(0xFF0B57C9),
    land = Color(0xFFFBEFD2), contour = Color(0xFFEFDDB2), water = Color(0xFF7CCDF0), shallows = Color(0xFFA9E0F6),
    border = Color.White, tree = Color(0xFFE0BE7F), trunk = Color(0xFFB8925A),
)

val DarkPalette = Palette(
    isDark = true,
    ink = Color(0xFFEEF5FF), muted = Color(0xFFA9BBD3), sheet = Color(0xFF0F1B2E), card = Color(0xFF24395A),
    panel = Color(0xFF1A2A44), field = Color(0xFF1A2A44), line = Color(0xFF294060), track = Color(0xFF33496B),
    notYet = Color(0xFF47597A), danger = Color(0xFFFFB4A9),
    go = Color(0xFFA9CFFF), onGo = Color(0xFF06264F), tint = Color(0xFF30496F), onTint = Color(0xFFD3E6FF),
    hot = Color(0xFF5C2A20), onHot = Color(0xFFFFCABD), chosen = Color(0xFF2467C9),
    trail = Color(0xFFFF7A5C), onTrail = Color(0xFF0D2340), road = Color(0xFF0B1626), pin = Color(0xFFEEF5FF),
    land = Color(0xFF1B2C46), contour = Color(0xFF263B5A), water = Color(0xFF081527), shallows = Color(0xFF0E2038),
    border = Color(0xFF34496A), tree = Color(0xFF3F5C86), trunk = Color(0xFF33496B),
)

private val LocalPalette = staticCompositionLocalOf { LightPalette }

val palette: Palette
    @Composable @ReadOnlyComposable get() = LocalPalette.current

/** Letters on a friend's color, which is the same in light and dark mode */
val OnFriend = Color(0xFF0D2340)
val Sunny = Color(0xFFF9BC15)
val NobodyColor = Color(0xFFD8E0EA)

/** One color per friend. You are always yellow. */
val FriendColors = listOf(
    Color(0xFFFF7F6B), Color(0xFF35BFA8), Color(0xFFB798EA), Color(0xFF72B9F5), Color(0xFF9CCB5A),
    Color(0xFFF08FB8), Color(0xFFD9A066), Color(0xFF7F9CF5), Color(0xFF5CC9D6), Color(0xFFE58AE0),
)

enum class Cover(val key: String, val label: String, @DrawableRes val image: Int) {
    Beach("beach", "Beach", R.drawable.cover_beach),
    City("city", "City", R.drawable.cover_city),
    Mountains("mountains", "Mountains", R.drawable.cover_mountains),
    Island("island", "Island", R.drawable.cover_island),
    Snow("snow", "Snow", R.drawable.cover_snow),
    Camping("camping", "Camping", R.drawable.cover_camping),
    RoadTrip("road_trip", "Road trip", R.drawable.cover_road_trip),
    Lake("lake", "Lake", R.drawable.cover_lake),
    Desert("desert", "Desert", R.drawable.cover_desert),
    Countryside("countryside", "Countryside", R.drawable.cover_countryside);

    companion object {
        fun of(key: String?): Cover = entries.firstOrNull { it.key == key } ?: Countryside
    }
}

@Composable
fun TogetherwhereTheme(content: @Composable () -> Unit) {
    val p = if (isSystemInDarkTheme()) DarkPalette else LightPalette
    val base = if (p.isDark) darkColorScheme() else lightColorScheme()
    CompositionLocalProvider(LocalPalette provides p) {
        MaterialTheme(
            colorScheme = base.copy(
                primary = p.go,
                onPrimary = p.onGo,
                primaryContainer = p.tint,
                onPrimaryContainer = p.onTint,
                secondaryContainer = p.tint,
                onSecondaryContainer = p.onTint,
                background = p.sheet,
                onBackground = p.ink,
                surface = p.sheet,
                onSurface = p.ink,
                onSurfaceVariant = p.muted,
                surfaceVariant = p.field,
                surfaceContainerLow = p.sheet,
                surfaceContainer = p.card,
                surfaceContainerHigh = p.card,
                surfaceContainerHighest = p.field,
                outline = p.muted,
                outlineVariant = p.line,
                error = p.danger,
            ),
            // Material spaces letters out by default, which looks loose next to the tight headings
            typography = Typography().run {
                copy(bodyLarge = bodyLarge.copy(letterSpacing = 0.sp), bodyMedium = bodyMedium.copy(letterSpacing = 0.sp), bodySmall = bodySmall.copy(letterSpacing = 0.sp))
            },
        ) { CompositionLocalProvider(LocalContentColor provides p.ink, content = content) }
    }
}
