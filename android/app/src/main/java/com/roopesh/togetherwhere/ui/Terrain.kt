package com.roopesh.togetherwhere.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Matrix
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

fun drawing(text: String): Path = PathParser().parsePathString(text).toPath()

data class Tree(val x: Float, val y: Float, val size: Float)

private val lakes = listOf("M250 -10C240 40 300 70 290 110C280 150 330 176 400 168L400 -10Z", "M-10 420C60 440 96 470 90 500C84 530 30 560 -10 556Z")
private val woods = listOf(
    Tree(22f, 262f, 1f), Tree(372f, 372f, 1f), Tree(354f, 392f, 0.8f), Tree(18f, 505f, 0.9f), Tree(372f, 640f, 1f),
    Tree(300f, 206f, 0.8f), Tree(376f, 196f, 1f), Tree(20f, 730f, 1f), Tree(362f, 738f, 1f),
)
private val crown = drawing("M0 -16L8 0L-8 0ZM0 -8L10 10L-10 10Z")

/** Hills, water and a few trees, drawn 390 wide and scaled to fit */
@Composable
fun Terrain(modifier: Modifier = Modifier, water: List<String> = lakes, trees: List<Tree> = woods, firstHill: Int = 150) {
    val colors = palette
    Canvas(modifier) {
        val scale = size.width / 390
        drawRect(colors.land)
        scale(scale, scale, Offset.Zero) {
            for (y in firstHill..(size.height / scale).toInt() + 60 step 46) {
                drawPath(drawing("M-20 ${y}C80 ${y - 46} 150 ${y + 30} 240 ${y - 14}C330 ${y - 58} 390 ${y - 60} 420 ${y - 20}"), colors.contour, style = Stroke(2.5f))
            }
            water.forEach { drawPath(drawing(it), colors.water) }
            trees.forEach { tree ->
                withTransform({ translate(tree.x, tree.y); scale(tree.size, tree.size, Offset.Zero) }) {
                    drawRect(colors.trunk, Offset(-1.5f, 10f), Size(3f, 5f))
                    drawPath(crown, colors.tree)
                }
            }
        }
    }
}

/** The flag at the end of the trail */
@Composable
fun TripFlag(modifier: Modifier = Modifier, scale: Float = 1f) {
    val colors = palette
    Canvas(modifier.size((44 * scale).dp, (50 * scale).dp)) {
        scale(size.width / 44, size.width / 44, Offset.Zero) {
            drawLine(colors.ink, Offset(10f, 48f), Offset(10f, 4f), 4f, StrokeCap.Round)
            drawPath(drawing("M12 5L38 5L31 14L38 23L12 23Z"), colors.trail)
        }
    }
}

/** Five friends whose ways meet and lead to one flag. Drawn 390 wide. */
@Composable
fun Gathering(width: Dp, free: Dp, modifier: Modifier = Modifier) {
    val colors = palette
    val scale = width.value / 390
    // On a short screen the ways get shorter, so that the flag stays above the sheet
    val squeeze = ((free.value / scale - 4 - 72) / (478 - 72)).coerceIn(0.5f, 1f)
    fun fit(y: Float) = 72 + (y - 72) * squeeze
    val friends = listOf("Y", "Ma", "D", "S", "Mi").mapIndexed { i, letters -> Friend("", "", letters, if (i == 0) Sunny else FriendColors[i - 1], false) }
    val spots = listOf(Offset(44f, 112f), Offset(128f, 74f), Offset(214f, 96f), Offset(300f, 72f), Offset(352f, 150f))
    Box(modifier) {
        Terrain(
            Modifier.matchParentSize(), listOf("M-10 250C60 262 92 300 80 336C66 372 20 380 -10 372Z"),
            listOf(Tree(332f, 300f, 1.1f), Tree(354f, 322f, 0.9f), Tree(312f, 326f, 0.8f), Tree(26f, 440f, 1f), Tree(48f, 456f, 0.8f), Tree(360f, 430f, 1f), Tree(120f, 284f, 0.8f), Tree(262f, 400f, 0.8f)),
            60,
        )
        Canvas(Modifier.matchParentSize()) {
            val fit = Matrix().apply { translate(y = 72 * (1 - squeeze)); scale(y = squeeze) }
            val ways = spots.map { drawing("M${it.x} ${it.y}C${it.x} ${it.y + 90} ${195 + (it.x - 195) * 0.55f} 236 195 318").apply { transform(fit) } }
            val together = drawing("M195 318C195 372 96 372 104 420C112 462 250 440 292 478").apply { transform(fit) }
            fun round(line: Float) = Stroke(line, cap = StrokeCap.Round)
            scale(size.width / 390, size.width / 390, Offset.Zero) {
                ways.forEach { drawPath(it, colors.road, style = round(13f)) }
                ways.forEachIndexed { i, way -> drawPath(way, friends[i].color, style = round(6f)) }
                drawPath(together, colors.road, style = round(17f))
                drawPath(together, colors.trail, style = round(8f))
            }
        }
        friends.forEachIndexed { i, friend ->
            Avatar(friend, (50 * scale).dp, Modifier.offset(((spots[i].x - 25) * scale).dp, ((fit(spots[i].y) - 25) * scale).dp), ring = colors.road)
        }
        TripFlag(Modifier.offset((282 * scale).dp, ((fit(478f) - 48) * scale).dp), scale)
    }
}
