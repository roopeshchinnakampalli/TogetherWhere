package com.roopesh.togetherwhere.ui

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Paint
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import java.io.File
import java.util.TimeZone
import kotlin.coroutines.resume
import kotlin.math.PI
import kotlin.math.atan
import kotlin.math.exp
import kotlin.math.ln
import kotlin.math.log2
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.tan
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import org.maplibre.android.MapLibre
import org.maplibre.android.camera.CameraPosition
import org.maplibre.android.camera.CameraUpdateFactory
import org.maplibre.android.geometry.LatLng
import org.maplibre.android.maps.MapLibreMap
import org.maplibre.android.maps.MapLibreMapOptions
import org.maplibre.android.maps.MapView
import org.maplibre.android.maps.Style

/** Something to show on the map. With a cover it's a picture on a pin, without one it's a dot. */
data class MapPin(
    val id: String,
    val name: String,
    val lat: Double,
    val lon: Double,
    val cover: Cover? = null,
    val number: Int? = null,
    val size: Dp = 54.dp,
    /** In the color of the trail */
    val lead: Boolean = false,
    /** Shows the name under the pin */
    val named: Boolean = false,
)

private val NameTall = 28.dp

/**
 * Our own map of the world. It's drawn from a file inside the app, so it works offline and tells nobody where you look.
 * [top] and [bottom] say how much of it is covered by buttons and by a sheet. Pins are kept in between.
 */
@Composable
fun WorldMap(pins: List<MapPin>, modifier: Modifier = Modifier, top: Dp = 0.dp, bottom: Dp = 0.dp, zoom: Double = 4.6, tap: ((String) -> Unit)? = null) {
    val context = LocalContext.current
    val density = LocalDensity.current.density
    val colors = palette
    var size by remember { mutableStateOf(IntSize.Zero) }
    var map by remember { mutableStateOf<MapLibreMap?>(null) }
    /** Goes up whenever the map moves, so the pins move along */
    var moves by remember { mutableIntStateOf(0) }
    val view = remember {
        MapLibre.getInstance(context)
        val options = MapLibreMapOptions.createFromAttributes(context)
            .logoEnabled(false).attributionEnabled(false)   // the credits are on Your account
            .compassEnabled(false).rotateGesturesEnabled(false).tiltGesturesEnabled(false)
            .minZoomPreference(1.0).maxZoomPreference(7.5)
            .foregroundLoadColor(colors.water.toArgb())
            .textureMode(true)   // so it fades and moves together with the rest of the screen
        MapView(context, options).apply { onCreate(null) }
    }
    FollowLifecycle(view)

    LaunchedEffect(view) {
        val ready = suspendCancellableCoroutine { wait -> view.getMapAsync { if (wait.isActive) wait.resume(it) } }
        ready.addOnCameraMoveListener { moves++ }
        map = ready
    }
    LaunchedEffect(map, colors) {
        val here = map ?: return@LaunchedEffect
        val json = withContext(Dispatchers.IO) {
            mapStyle(context.assets.open("style.json").bufferedReader().use { it.readText() }, "pmtiles://file://${worldFile(context).path}", colors)
        }
        here.setStyle(Style.Builder().fromJson(json).withImage("ridge", ridge(density, colors.tree)))
    }
    LaunchedEffect(map, pins, top, bottom, size) {
        val here = map ?: return@LaunchedEffect
        val height = size.height / density - top.value - bottom.value
        if (height < 60) return@LaunchedEffect
        val look = frame(pins.map { it.lat to it.lon }, size.width / density - 100, height - 128, zoom)   // room for a whole pin above its place
        here.moveCamera(
            CameraUpdateFactory.newCameraPosition(
                CameraPosition.Builder().target(LatLng(look.lat, look.lon)).zoom(look.zoom)
                    .padding(0.0, (top.value + 104.0) * density, 0.0, (bottom.value + 24.0) * density).build(),
            ),
        )
        moves++
    }
    // The pins are drawn over the map, not by it: TalkBack can read them, and they look the same on every phone
    Box(modifier.clipToBounds().onSizeChanged { size = it }) {
        AndroidView({ view }, Modifier.fillMaxSize().clearAndSetSemantics { contentDescription = "Map" })
        map?.let { here ->
            pins.forEach { pin ->
                key(pin.id) {
                    PinView(
                        pin,
                        Modifier.layout { measurable, constraints ->
                            val picture = measurable.measure(constraints.copy(minWidth = 0, minHeight = 0))
                            layout(picture.width, picture.height) {
                                if (moves > 0) {
                                    val spot = here.projection.toScreenLocation(LatLng(pin.lat, pin.lon))
                                    // The tip of a pin marks the spot, and so does the middle of a dot
                                    val above = if (pin.cover == null) picture.height / 2 else picture.height - (if (pin.named) NameTall.roundToPx() else 0)
                                    picture.place(spot.x.roundToInt() - picture.width / 2, spot.y.roundToInt() - above)
                                }
                            }
                        }.then(if (tap == null) Modifier else Modifier.clip(if (pin.named) RoundedCornerShape(20.dp) else CircleShape).clickable { tap(pin.id) }),
                    )
                }
            }
        }
    }
}

@Composable
private fun PinView(pin: MapPin, modifier: Modifier) {
    val color = if (pin.lead) palette.trail else palette.pin
    val spoken = modifier.semantics(mergeDescendants = true) { contentDescription = pin.name }
    if (pin.cover == null) {
        Box(spoken.padding(15.dp).size(18.dp).shadow(3.dp, CircleShape).background(Color.White, CircleShape).border(5.dp, palette.trail, CircleShape))
        return
    }
    if (pin.named) {
        Column(spoken, horizontalAlignment = Alignment.CenterHorizontally) {
            PinTop(pin, color)
            Surface(Modifier.padding(top = 4.dp).height(NameTall - 4.dp), shape = CircleShape, color = palette.card, contentColor = palette.ink, shadowElevation = 2.dp) {
                Box(Modifier.padding(horizontal = 10.dp), Alignment.Center) { Text(pin.name, fontSize = 14.sp, lineHeight = 18.sp, fontWeight = FontWeight.SemiBold, maxLines = 1) }
            }
        }
    } else PinTop(pin, color, spoken)
}

@Composable
private fun PinTop(pin: MapPin, color: Color, modifier: Modifier = Modifier) {
    val cover = pin.cover ?: return
    Box(modifier.size(pin.size, pin.size + 13.dp)) {
        Canvas(Modifier.align(Alignment.BottomCenter).size(24.dp, 16.dp)) {
            drawPath(Path().apply { lineTo(size.width, 0f); lineTo(size.width / 2, size.height); close() }, color)
        }
        Picture(cover, Modifier.size(pin.size).shadow(5.dp, CircleShape).background(color).padding(4.dp).clip(CircleShape))
        if (pin.number != null) {
            Surface(Modifier.align(Alignment.TopEnd).offset(8.dp, (-6).dp), shape = CircleShape, color = palette.card, contentColor = palette.ink, shadowElevation = 2.dp) {
                Box(Modifier.defaultMinSize(26.dp, 26.dp).padding(horizontal = 6.dp), contentAlignment = Alignment.Center) {
                    Text("${pin.number}", fontSize = 15.sp, lineHeight = 18.sp, fontWeight = FontWeight.Bold)
                }
            }
        }
    }
}

@Composable
private fun FollowLifecycle(view: MapView) {
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    DisposableEffect(lifecycle, view) {
        var started = false
        var resumed = false
        fun start(on: Boolean) { if (on != started) { started = on; if (on) view.onStart() else view.onStop() } }
        fun resume(on: Boolean) { if (on != resumed) { resumed = on; if (on) view.onResume() else view.onPause() } }
        val observer = LifecycleEventObserver { _, event ->
            when (event) {
                Lifecycle.Event.ON_START -> start(true)
                Lifecycle.Event.ON_RESUME -> resume(true)
                Lifecycle.Event.ON_PAUSE -> resume(false)
                Lifecycle.Event.ON_STOP -> start(false)
                else -> Unit
            }
        }
        lifecycle.addObserver(observer)
        onDispose {
            lifecycle.removeObserver(observer)
            resume(false)
            start(false)
            view.onDestroy()
        }
    }
}

data class MapFrame(val lat: Double, val lon: Double, val zoom: Double)

/** Where to look so that every place fits in a space of [width] by [height] dp, no closer than [closest]. */
fun frame(places: List<Pair<Double, Double>>, width: Float, height: Float, closest: Double): MapFrame {
    // Nothing to show yet: roughly where the person lives, judging by their time zone
    if (places.isEmpty()) return MapFrame(39.0, TimeZone.getDefault().rawOffset / 240_000.0, 3.6)
    // The map is a square of 512 dp at zoom 0, and twice as big at every next zoom
    val xs = places.map { (_, lon) -> lon / 360 }
    val ys = places.map { (lat, _) -> ln(tan(PI / 4 + lat * PI / 360)) / (2 * PI) }
    val wide = xs.max() - xs.min()
    val tall = ys.max() - ys.min()
    val zoom = min(closest, min(fit(width, wide), fit(height, tall)))
    val y = (ys.max() + ys.min()) / 2
    return MapFrame((atan(exp(y * 2 * PI)) * 2 - PI / 2) * 180 / PI, (xs.max() + xs.min()) / 2 * 360, zoom)
}

private fun fit(space: Float, part: Double): Double = if (part <= 0) 22.0 else log2(max(space, 40f) / (512 * part))

/** The map's style with today's colors filled in */
fun mapStyle(text: String, map: String, colors: Palette): String =
    mapOf("{map}" to map, "{water}" to colors.water.hex(), "{shallows}" to colors.shallows.hex(), "{land}" to colors.land.hex(), "{line}" to colors.border.hex())
        .entries.fold(text) { style, (key, value) -> style.replace(key, value) }

private fun Color.hex() = "#%06X".format(toArgb() and 0xFFFFFF)

/** MapLibre can't read the map from inside the app's package, so it's copied out once after every update. */
private fun worldFile(context: Context): File {
    val file = File(context.filesDir, "world.pmtiles")
    val updated = context.packageManager.getPackageInfo(context.packageName, 0).lastUpdateTime
    synchronized(MapPin::class) {
        if (!file.exists() || file.lastModified() < updated) {
            val half = File(context.filesDir, "world.part")
            context.assets.open("world.pmtiles").use { from -> half.outputStream().use(from::copyTo) }
            half.renameTo(file)
        }
    }
    return file
}

/** Two small mountains, which the map needs as a bitmap */
private fun ridge(density: Float, color: Color): Bitmap =
    Bitmap.createBitmap((34 * density).toInt(), (22 * density).toInt(), Bitmap.Config.ARGB_8888).apply {
        this.density = (160 * density).toInt()
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = color.toArgb() }
        android.graphics.Canvas(this).run {
            scale(density, density)
            for ((x, y, scale) in listOf(Triple(11f, 11f, 1f), Triple(23f, 15f, 0.75f))) {
                drawPath(android.graphics.Path().apply { moveTo(x - 9 * scale, y + 6 * scale); lineTo(x, y - 7 * scale); lineTo(x + 9 * scale, y + 6 * scale); close() }, paint)
            }
        }
    }
