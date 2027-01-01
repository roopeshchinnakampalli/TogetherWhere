package com.roopesh.togetherwhere

import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.viewModels
import androidx.glance.appwidget.GlanceAppWidgetManager
import androidx.lifecycle.lifecycleScope
import com.roopesh.togetherwhere.BuildConfig
import com.roopesh.togetherwhere.data.TripLink
import com.roopesh.togetherwhere.ui.TogetherwhereApp
import com.roopesh.togetherwhere.ui.TogetherwhereTheme
import com.roopesh.togetherwhere.ui.cleanCode
import com.roopesh.togetherwhere.widget.TripWidgetReceiver
import kotlinx.coroutines.launch

class MainActivity : ComponentActivity() {
    private val app: AppViewModel by viewModels()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        if (savedInstanceState == null) readInvite(intent)
        if (BuildConfig.DEBUG) intent.getStringExtra("demo")?.let {
            app.showDemo(it)
            // For checking the widget: Android asks where to put it
            if (it == "widget") lifecycleScope.launch { GlanceAppWidgetManager(this@MainActivity).requestPinGlanceAppWidget(TripWidgetReceiver::class.java) }
        }
        setContent { TogetherwhereTheme { TogetherwhereApp(app) } }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        readInvite(intent)
    }

    /** togetherwhere://join/ABC234, or the same on the website. The widget has its own links. */
    private fun readInvite(intent: Intent?) {
        val link = intent?.data?.toString() ?: return
        // Opening the app again from the list of recent apps would repeat the tap
        val isOld = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        TripLink.read(link)?.let { if (!isOld) app.pendingPage = it; return }
        if (Regex("join/", RegexOption.IGNORE_CASE).containsMatchIn(link)) app.pendingCode = cleanCode(link).takeIf { it.length == 6 }
    }
}
