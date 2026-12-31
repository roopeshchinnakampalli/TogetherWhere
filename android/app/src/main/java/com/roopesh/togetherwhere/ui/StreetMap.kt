package com.roopesh.togetherwhere.ui

import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.viewinterop.AndroidView
import com.google.android.gms.common.ConnectionResult
import com.google.android.gms.common.GoogleApiAvailabilityLight
import com.google.android.gms.maps.CameraUpdateFactory
import com.google.android.gms.maps.GoogleMap
import com.google.android.gms.maps.GoogleMapOptions
import com.google.android.gms.maps.MapView
import com.google.android.gms.maps.model.LatLng
import com.google.android.gms.maps.model.MapColorScheme
import com.google.android.gms.maps.model.PolylineOptions
import com.google.android.gms.maps.model.RoundCap
import com.roopesh.togetherwhere.BuildConfig
import com.roopesh.togetherwhere.shown
import io.github.jan.supabase.auth.providers.Google
import kotlin.coroutines.resume
import kotlinx.coroutines.suspendCancellableCoroutine

// Google's map, on every page with a map. Without a connection, Google's services or a key the pages show our own drawn map instead.

/** Whether Google's map can be shown right now */
@Composable
fun hasStreets(): Boolean {
    if (LocalPlainMap.current) return true
    if (!BuildConfig.HAS_GOOGLE_MAPS) return false
    val context = LocalContext.current
    val hasGoogle = remember { GoogleApiAvailabilityLight.getInstance().isGooglePlayServicesAvailable(context) == ConnectionResult.SUCCESS }
    return hasGoogle && isOnline(context)
}

@Composable
private fun isOnline(context: Context): Boolean {
    val manager = remember { context.getSystemService(ConnectivityManager::class.java) }
    var online by remember { mutableStateOf(manager.getNetworkCapabilities(manager.activeNetwork)?.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) == true) }
    DisposableEffect(manager) {
        val listener = object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) { online = true }
            override fun onLost(network: Network) { online = false }
        }
        manager.registerDefaultNetworkCallback(listener)
        onDispose { manager.unregisterNetworkCallback(listener) }
    }
    return online
}

@Composable
internal fun StreetMap(
    look: MapFrame?, top: Dp, bottom: Dp, line: List<Pair<Double, Double>>, moved: ((Double, Double) -> Offset) -> Unit = {}, still: Boolean = false,
) {
    val context = LocalContext.current
    val density = LocalDensity.current.density
    val dark = isSystemInDarkTheme()
    val go = palette.go
    val told by rememberUpdatedState(moved)
    var map by remember { mutableStateOf<GoogleMap?>(null) }
    val view = remember(dark) {
        val options = GoogleMapOptions().compassEnabled(false).rotateGesturesEnabled(false).tiltGesturesEnabled(false).zoomControlsEnabled(false).mapToolbarEnabled(false)
            .scrollGesturesEnabled(!still).zoomGesturesEnabled(!still).mapColorScheme(if (dark) MapColorScheme.DARK else MapColorScheme.LIGHT)
        MapView(context, options).apply { onCreate(null) }
    }
    FollowLifecycle(view::onStart, view::onResume, view::onPause, view::onStop, view::onDestroy)
    LaunchedEffect(view) {
        val ready = suspendCancellableCoroutine { wait -> view.getMapAsync { if (wait.isActive) wait.resume(it) } }
        ready.setOnCameraMoveListener { told(ready.projector()) }
        map = ready
    }
    LaunchedEffect(map, look, top, bottom) {
        val here = map ?: return@LaunchedEffect
        if (look == null) return@LaunchedEffect
        // Google's name stays in view above the card
        here.setPadding(0, (top.value * density).toInt(), 0, ((bottom.value + 8) * density).toInt())
        // A square of 256 dp at zoom 0, where the drawn map has 512. A little higher, because pins stand on their place.
        here.moveCamera(CameraUpdateFactory.newLatLngZoom(LatLng(look.lat, look.lon), (look.zoom + 1).toFloat()))
        if (!still) here.moveCamera(CameraUpdateFactory.scrollBy(0f, -44 * density))
        told(here.projector())
    }
    LaunchedEffect(map, line, go) {
        val here = map ?: return@LaunchedEffect
        here.clear()
        if (line.size > 1) here.addPolyline(PolylineOptions().addAll(line.map { LatLng(it.first, it.second) }).color(go.toArgb()).width(5 * density).startCap(RoundCap()).endCap(RoundCap()))
    }
    AndroidView({ view }, Modifier.fillMaxSize().clearAndSetSemantics { contentDescription = "Map" })
}

private fun GoogleMap.projector(): (Double, Double) -> Offset = { lat, lon -> projection.toScreenLocation(LatLng(lat, lon)).let { Offset(it.x.toFloat(), it.y.toFloat()) } }
