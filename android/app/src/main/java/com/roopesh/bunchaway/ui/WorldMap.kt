package com.roopesh.bunchaway.ui

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BitmapShader
import android.graphics.Canvas
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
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
import org.maplibre.android.style.expressions.Expression
import org.maplibre.android.style.layers.PropertyFactory
import org.maplibre.android.style.layers.SymbolLayer
import org.maplibre.android.style.sources.GeoJsonSource
import org.maplibre.geojson.Feature
import org.maplibre.geojson.FeatureCollection
import org.maplibre.geojson.Point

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
)

private const val PINS = "pins"
var mapTry = ""

/**
 * Our own map of the world. It's drawn from a file inside the app, so it works offline and tells nobody where you look.
 * [top] and [bottom] say how much of it is covered by buttons and by a sheet. Pins are kept in between.
 */
@Composable
fun WorldMap(pins: List<MapPin>, modifier: Modifier = Modifier, top: Dp = 0.dp, bottom: Dp = 0.dp, zoom: Double = 4.6, tap: (String) -> Unit = {}) {
    val context = LocalContext.current
    val density = LocalDensity.current.density
    val colors = palette
    val onTap by rememberUpdatedState(tap)
    var size by remember { mutableStateOf(IntSize.Zero) }
    var map by remember { mutableStateOf<MapLibreMap?>(null) }
    var style by remember { mutableStateOf<Style?>(null) }
    val view = remember {
        MapLibre.getInstance(context)
        val options = MapLibreMapOptions.createFromAttributes(context)
            .logoEnabled(false).attributionEnabled(false)   // the credits are on Your account
            .compassEnabled(false).rotateGesturesEnabled(false).tiltGesturesEnabled(false)
            .minZoomPreference(1.0).maxZoomPreference(7.5)
            .foregroundLoadColor(colors.water.toArgb())
            .textureMode(mapTry != "surface")   // so it fades and moves together with the rest of the screen
        MapView(context, options).apply { onCreate(null) }
    }
    FollowLifecycle(view)

    LaunchedEffect(view) {
        val ready = suspendCancellableCoroutine { wait -> view.getMapAsync { if (wait.isActive) wait.resume(it) } }
        ready.addOnMapClickListener { point ->
            val at = ready.projection.toScreenLocation(point)
            val hit = ready.queryRenderedFeatures(at, PINS).firstOrNull()?.getStringProperty("id")
            hit?.let(onTap)
            hit != null
        }
        map = ready
        view.addOnDidFinishRenderingFrameListener(MapView.OnDidFinishRenderingFrameListener { full, _, _ -> android.util.Log.i("MapTry", "frame full=$full") })
        view.addOnStyleImageMissingListener { android.util.Log.i("MapTry", "missing $it") }
    }
    LaunchedEffect(map, colors) {
        val here = map ?: return@LaunchedEffect
        style = null
        val json = withContext(Dispatchers.IO) {
            mapStyle(context.assets.open("style.json").bufferedReader().use { it.readText() }, "pmtiles://file://${worldFile(context).path}", colors)
        }
        here.setStyle(Style.Builder().fromJson(json).withImage("ridge", ridge(density, colors.tree))) { style = it }
    }
    LaunchedEffect(style, pins) {
        val now = style ?: return@LaunchedEffect
        val pictures = withContext(Dispatchers.Default) { pins.map { pinPicture(context, it, density, colors) } }
        val features = pins.mapIndexed { i, pin ->
            now.addImage("pin-$i", pictures[i])
            Feature.fromGeometry(Point.fromLngLat(pin.lon, pin.lat)).apply {
                addStringProperty("id", pin.id)
                addStringProperty("image", "pin-$i")
                addStringProperty("anchor", if (pin.cover == null) "center" else "bottom")
                addNumberProperty("order", i)
            }
        }
        android.util.Log.i("MapTry", "pins ${pins.size} ${pictures.map { "${it.width}x${it.height}" }} loaded ${now.isFullyLoaded} layers ${now.layers.map { it.id }} image ${now.getImage("pin-0")?.width}")
        if (mapTry == "circle") now.addLayer(org.maplibre.android.style.layers.CircleLayer("c", PINS).withProperties(PropertyFactory.circleRadius(12f)))
        val all = FeatureCollection.fromFeatures(features)
        val source = now.getSourceAs<GeoJsonSource>(PINS)
        if (source != null) {
            source.setGeoJson(all)
        } else {
            now.addSource(GeoJsonSource(PINS, all))
            now.addLayer(
                SymbolLayer(PINS, PINS).withProperties(
                    PropertyFactory.iconImage(Expression.get("image")),
                    PropertyFactory.iconAnchor(Expression.get("anchor")),
                    PropertyFactory.symbolSortKey(Expression.get("order")),
                    PropertyFactory.iconAllowOverlap(true),
                    PropertyFactory.iconIgnorePlacement(true),
                ),
            )
        }
    }
    LaunchedEffect(map, pins, top, bottom, size) {
        val here = map ?: return@LaunchedEffect
        val height = size.height / density - top.value - bottom.value
        if (height < 60) return@LaunchedEffect
        val view = frame(pins.map { it.lat to it.lon }, size.width / density - 100, height - 74, zoom)
        here.moveCamera(
            CameraUpdateFactory.newCameraPosition(
                CameraPosition.Builder().target(LatLng(view.lat, view.lon)).zoom(view.zoom)
                    .padding(0.0, (top.value + 50.0) * density, 0.0, (bottom.value + 24.0) * density).build(),
            ),
        )
    }
    val spoken = if (pins.isEmpty()) "Map" else "Map with " + pins.joinToString { it.name }
    AndroidView({ view }, modifier.onSizeChanged { size = it }.clearAndSetSemantics { contentDescription = spoken })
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
    synchronized(PINS) {
        if (!file.exists() || file.lastModified() < updated) {
            val half = File(context.filesDir, "world.part")
            context.assets.open("world.pmtiles").use { from -> half.outputStream().use(from::copyTo) }
            half.renameTo(file)
        }
    }
    return file
}

// Pictures for the map, which it needs as bitmaps

private fun bitmap(width: Float, height: Float, density: Float, draw: Canvas.() -> Unit): Bitmap =
    Bitmap.createBitmap((width * density).toInt(), (height * density).toInt(), Bitmap.Config.ARGB_8888).apply {
        this.density = (160 * density).toInt()
        Canvas(this).apply { scale(density, density); draw() }
    }

/** Two small mountains */
private fun ridge(density: Float, color: Color): Bitmap = bitmap(34f, 22f, density) {
    val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = color.toArgb() }
    for ((x, y, scale) in listOf(Triple(11f, 11f, 1f), Triple(23f, 15f, 0.75f))) {
        drawPath(Path().apply { moveTo(x - 9 * scale, y + 6 * scale); lineTo(x, y - 7 * scale); lineTo(x + 9 * scale, y + 6 * scale); close() }, paint)
    }
}

private fun pinPicture(context: Context, pin: MapPin, density: Float, colors: Palette): Bitmap {
    val paint = Paint(Paint.ANTI_ALIAS_FLAG)
    if (pin.cover == null) return bitmap(26f, 26f, density) {
        paint.color = colors.trail.toArgb()
        paint.setShadowLayer(3f, 0f, 2f, 0x4D000000)
        drawCircle(13f, 13f, 9f, paint)
        paint.clearShadowLayer()
        paint.color = android.graphics.Color.WHITE
        drawCircle(13f, 13f, 4f, paint)
    }
    val room = 10f
    val size = pin.size.value
    val middle = room + size / 2
    val color = (if (pin.lead) colors.trail else colors.pin).toArgb()
    val photo = BitmapFactory.decodeResource(context.resources, pin.cover.image, BitmapFactory.Options().apply { inScaled = false })
    return bitmap(size + 2 * room, size + room + 13, density) {
        paint.color = color
        drawPath(Path().apply { moveTo(middle - 12, room + size - 3); lineTo(middle + 12, room + size - 3); lineTo(middle, room + size + 13); close() }, paint)
        paint.setShadowLayer(5f, 0f, 3f, 0x4D000000)
        drawCircle(middle, middle, size / 2, paint)
        paint.clearShadowLayer()
        val inside = size - 8
        val scale = inside / min(photo.width, photo.height)
        val fill = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
        fill.shader = BitmapShader(photo, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP).apply {
            setLocalMatrix(Matrix().apply { setScale(scale, scale); postTranslate(middle - photo.width * scale / 2, middle - photo.height * scale / 2) })
        }
        drawCircle(middle, middle, inside / 2, fill)
        if (pin.number != null) {
            val words = Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = colors.ink.toArgb(); textSize = 15f; typeface = Typeface.DEFAULT_BOLD; textAlign = Paint.Align.CENTER }
            val half = max(13f, words.measureText("${pin.number}") / 2 + 6)
            val x = room + size + 8 - half
            paint.color = colors.card.toArgb()
            paint.setShadowLayer(2f, 0f, 1f, 0x4D000000)
            drawRoundRect(RectF(x - half, 2f, x + half, 28f), 13f, 13f, paint)
            drawText("${pin.number}", x, 20.3f, words)
        }
    }
}
