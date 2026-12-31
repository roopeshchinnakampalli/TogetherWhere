package com.roopesh.togetherwhere

import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.viewModels
import com.roopesh.togetherwhere.BuildConfig
import com.roopesh.togetherwhere.ui.TogetherwhereApp
import com.roopesh.togetherwhere.ui.TogetherwhereTheme
import com.roopesh.togetherwhere.ui.cleanCode

class MainActivity : ComponentActivity() {
    private val app: AppViewModel by viewModels()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        if (savedInstanceState == null) readInvite(intent)
        if (BuildConfig.DEBUG) intent.getStringExtra("demo")?.let(app::showDemo)
        setContent { TogetherwhereTheme { TogetherwhereApp(app) } }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        readInvite(intent)
    }

    /** togetherwhere://join/ABC234, or the same on the website */
    private fun readInvite(intent: Intent?) {
        val link = intent?.data?.toString() ?: return
        if (Regex("join/", RegexOption.IGNORE_CASE).containsMatchIn(link)) app.pendingCode = cleanCode(link).takeIf { it.length == 6 }
    }
}
