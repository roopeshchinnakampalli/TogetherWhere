package com.roopesh.bunchaway.ui

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.roopesh.bunchaway.AppViewModel
import kotlinx.coroutines.delay

@Composable
private fun Notice(app: AppViewModel) {
    var shown by remember { mutableStateOf("") }
    LaunchedEffect(app.notice) {
        val text = app.notice ?: return@LaunchedEffect
        shown = text
        delay(if (text.length > 30) 4_500 else 2_600)
        app.notice = null
    }
    Box(Modifier.fillMaxSize().statusBarsPadding().padding(horizontal = 20.dp, vertical = 8.dp), contentAlignment = Alignment.TopCenter) {
        AnimatedVisibility(app.notice != null, enter = fadeIn(), exit = fadeOut()) {
            Surface(shape = RoundedCornerShape(24.dp), color = palette.card, shadowElevation = 8.dp) {
                Text(shown, Modifier.padding(horizontal = 22.dp, vertical = 13.dp).semantics { liveRegion = LiveRegionMode.Polite }, style = RowTitle)
            }
        }
    }
}
