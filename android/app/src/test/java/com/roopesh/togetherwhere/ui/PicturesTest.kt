package com.roopesh.togetherwhere.ui

import android.app.Application
import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onRoot
import androidx.test.core.app.ApplicationProvider
import com.github.takahirom.roborazzi.captureRoboImage
import com.roopesh.togetherwhere.AppViewModel
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.ParameterizedRobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * Draws each screen with the sample trips, on a computer without a phone, for looking at.
 * Maps are a plain color here. Run with -Ppictures; the files land in build/pictures.
 */
@RunWith(ParameterizedRobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h914dp-xxhdpi")
class PicturesTest(private val screen: String) {
    @get:Rule
    val rule = createAndroidComposeRule<ComponentActivity>()

    private fun draw(night: Boolean) {
        RuntimeEnvironment.setQualifiers(if (night) "+night" else "+notnight")
        val app = AppViewModel(ApplicationProvider.getApplicationContext<Application>())
        app.showDemo(screen)
        rule.setContent { CompositionLocalProvider(LocalPlainMap provides true) { TogetherwhereTheme { TogetherwhereApp(app) } } }
        rule.mainClock.advanceTimeBy(1_500)
        rule.onRoot().captureRoboImage("build/pictures/${if (night) "dark-" else ""}$screen.png")
    }

    @Test
    fun light() = draw(false)

    @Test
    fun dark() = draw(true)

    companion object {
        @JvmStatic
        @ParameterizedRobolectricTestRunner.Parameters(name = "{0}")
        fun screens() = System.getProperty("pictures").orEmpty().split(",").filter { it.isNotBlank() }.map { arrayOf(it) }
    }
}
