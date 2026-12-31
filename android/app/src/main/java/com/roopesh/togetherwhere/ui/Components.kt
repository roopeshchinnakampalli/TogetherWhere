package com.roopesh.togetherwhere.ui

import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.animation.Crossfade
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animate
import androidx.compose.animation.core.spring
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.draggable
import androidx.compose.foundation.gestures.rememberDraggableState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExtendedFloatingActionButton
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.nestedscroll.NestedScrollConnection
import androidx.compose.ui.input.nestedscroll.NestedScrollSource
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.Velocity
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.roopesh.togetherwhere.AppViewModel
import com.roopesh.togetherwhere.R
import com.roopesh.togetherwhere.data.Face
import com.roopesh.togetherwhere.data.Member
import com.roopesh.togetherwhere.data.Trip
import com.roopesh.togetherwhere.data.initials
import com.roopesh.togetherwhere.shown
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch

// Type

private val big = TextStyle(fontWeight = FontWeight.Bold, letterSpacing = (-0.6).sp)

val Display: TextStyle @Composable get() = big.copy(fontSize = 38.sp, lineHeight = 42.sp, letterSpacing = (-1).sp, color = palette.ink)
val Heading: TextStyle @Composable get() = big.copy(fontSize = 32.sp, lineHeight = 38.sp, color = palette.ink)
val Title: TextStyle @Composable get() = big.copy(fontSize = 20.sp, lineHeight = 25.sp, letterSpacing = (-0.3).sp, color = palette.ink)
val RowTitle: TextStyle @Composable get() = TextStyle(fontSize = 17.sp, lineHeight = 22.sp, fontWeight = FontWeight.SemiBold, letterSpacing = (-0.2).sp, color = palette.ink)
val Body: TextStyle @Composable get() = TextStyle(fontSize = 16.sp, lineHeight = 22.sp, color = palette.muted)
val Small: TextStyle @Composable get() = TextStyle(fontSize = 14.sp, lineHeight = 19.sp, color = palette.muted)

// People

/** How one person looks on one trip: their name, their letters and their color. */
data class Friend(
    val id: String, val name: String, val letters: String, val color: Color, val isMe: Boolean,
    /** The picture they picked, shown in place of their letters */
    val picture: String? = null,
)

/** You, outside any trip: on the Trips page and on Your account */
fun meAs(name: String, face: Face) = Friend("me", name, initials(listOf(name)).first(), face.argb?.let { Color(it) } ?: Sunny, true, face.emoji)

fun Trip.friends(userId: String?): Map<String, Friend> {
    val all = everyone.sortedWith(compareBy({ it.joinedAt }, { it.id }))
    val names = all.map { if (it.userId == userId) "You" else it.name }
    val letters = initials(names)
    var next = 0
    return all.mapIndexed { i, member ->
        val me = member.userId == userId
        val turn = if (me) Sunny else FriendColors[next++ % FriendColors.size]
        // A color someone picked goes first. Without one, you are yellow and friends take turns.
        member.id to Friend(member.id, names[i], letters[i], member.face?.argb?.let { Color(it) } ?: turn, me, member.face?.emoji)
    }.toMap()
}

/** The first name where there's little room, unless two people share it */
fun Map<String, Friend>.shortName(id: String): String {
    val name = of(id).name
    val first = name.substringBefore(' ')
    return if (first.isEmpty() || values.any { it.id != id && it.name.substringBefore(' ') == first }) name else first
}

fun Map<String, Friend>.of(member: Member?): Friend = of(member?.id)
fun Map<String, Friend>.of(id: String?): Friend = this[id] ?: Friend("", "Former member", "?", NobodyColor, false)

@Composable
fun Avatar(friend: Friend, size: Dp, modifier: Modifier = Modifier, ring: Color? = null, faded: Boolean = false) {
    Box(
        modifier
            .size(size)
            .then(if (ring != null) Modifier.border(2.dp, ring, CircleShape).padding(1.dp) else Modifier)
            .clip(CircleShape)
            .background(if (faded) friend.color.copy(alpha = 0.3f) else friend.color)   // not chosen, but the letters stay readable
            .clearAndSetSemantics { contentDescription = friend.name },
        contentAlignment = Alignment.Center,
    ) {
        // The circle has its size, however large the phone's text is
        val dp = with(LocalDensity.current) { 1.dp.toSp() }
        if (friend.picture != null) Text(friend.picture, Modifier.alpha(if (faded) 0.45f else 1f), fontSize = dp * (size.value * 0.52f), lineHeight = dp * size.value, maxLines = 1)
        else Text(friend.letters, fontSize = dp * (size.value * if (friend.letters.length > 2) 0.3f else 0.38f), fontWeight = FontWeight.Bold, color = if (faded) palette.ink else OnFriend, maxLines = 1)
    }
}

@Composable
fun Avatars(friends: List<Friend>, size: Dp, modifier: Modifier = Modifier, most: Int = 6, ring: Color = palette.card) {
    Row(modifier, horizontalArrangement = Arrangement.spacedBy(-(size / 9)), verticalAlignment = Alignment.CenterVertically) {
        friends.take(most).forEach { Avatar(it, size, ring = ring) }
        if (friends.size > most) Avatar(Friend("", "${friends.size - most} more", "+${friends.size - most}", NobodyColor, false), size, ring = ring)
    }
}

/** One segment per person, in their color when [on] says so. */
@Composable
fun Strap(friends: List<Friend>, on: (Friend) -> Boolean, modifier: Modifier = Modifier, off: Color = palette.notYet, gap: Dp = 2.dp) {
    Row(modifier, horizontalArrangement = Arrangement.spacedBy(gap)) {
        friends.forEach { Box(Modifier.weight(1f).fillMaxSize().clip(RoundedCornerShape(3.dp)).background(if (on(it)) it.color else off)) }
    }
}

// Pictures

/** Fills whatever space [modifier] gives it */
@Composable
fun Picture(cover: Cover, modifier: Modifier = Modifier) {
    Image(painterResource(cover.image), contentDescription = null, modifier, contentScale = ContentScale.Crop)
}

/** A small square picture with round corners */
@Composable
fun Thumb(cover: Cover, size: Dp, modifier: Modifier = Modifier) = Picture(cover, modifier.size(size).clip(RoundedCornerShape(size * 0.27f)))

// Controls

/** The main button, the quiet one, and a vote you've given */
enum class Look { Go, Tint, Hot }

@Composable
private fun Look.colors() = when (this) {
    Look.Go -> palette.go to palette.onGo
    Look.Tint -> palette.tint to palette.onTint
    Look.Hot -> palette.hot to palette.onHot
}

@Composable
fun BigButton(text: String, onClick: () -> Unit, modifier: Modifier = Modifier, look: Look = Look.Go, busy: Boolean = false, enabled: Boolean = true, icon: ImageVector? = null) {
    val (fill, words) = look.colors()
    Button(
        onClick = onClick,
        enabled = enabled && !busy,
        modifier = modifier.fillMaxWidth().heightIn(min = 54.dp),
        shape = RoundedCornerShape(27.dp),
        colors = if (enabled) ButtonDefaults.buttonColors(fill, words, fill, words) else ButtonDefaults.buttonColors(),
    ) {
        if (busy) CircularProgressIndicator(Modifier.size(22.dp), color = words, strokeWidth = 2.5.dp)
        else {
            if (icon != null) Icon(icon, null, Modifier.padding(end = 9.dp).size(21.dp))
            Text(text, fontSize = 17.sp, fontWeight = FontWeight.SemiBold, textAlign = TextAlign.Center)
        }
    }
}

@Composable
fun SmallButton(text: String, onClick: () -> Unit, modifier: Modifier = Modifier, look: Look = Look.Go) {
    val (fill, words) = look.colors()
    Button(
        onClick, modifier.heightIn(min = 46.dp), shape = RoundedCornerShape(23.dp),
        colors = ButtonDefaults.buttonColors(fill, words), contentPadding = PaddingValues(horizontal = 18.dp),
    ) {
        Text(text, fontSize = 16.sp, fontWeight = FontWeight.SemiBold, maxLines = 1)
    }
}

/** A round button that floats over the content. */
@Composable
fun RoundButton(icon: ImageVector, label: String, onClick: () -> Unit, modifier: Modifier = Modifier, main: Boolean = false) {
    Surface(
        onClick = onClick,
        modifier = modifier.size(48.dp),
        shape = CircleShape,
        color = if (main) palette.go else palette.card,
        contentColor = if (main) palette.onGo else palette.ink,
        shadowElevation = 4.dp,
    ) {
        Box(contentAlignment = Alignment.Center) { Icon(icon, contentDescription = label) }
    }
}

/** Floating buttons along the top of a screen. */
@Composable
fun BoxScope.TopButtons(content: @Composable RowScope.() -> Unit) {
    Row(
        Modifier.align(Alignment.TopCenter).fillMaxWidth().statusBarsPadding().padding(horizontal = 16.dp, vertical = 8.dp),
        horizontalArrangement = Arrangement.spacedBy(10.dp),
        verticalAlignment = Alignment.CenterVertically,
        content = content,
    )
}

@Composable
fun RowScope.Gap() = Spacer(Modifier.weight(1f))

/** One line to type in. [label] is read out by TalkBack. */
@Composable
fun Field(value: String, onChange: (String) -> Unit, label: String, hint: String, words: KeyboardCapitalization = KeyboardCapitalization.Sentences, focus: FocusRequester? = null, start: (@Composable () -> Unit)? = null, end: (@Composable () -> Unit)? = null) {
    BasicTextField(
        value, onChange,
        Modifier.fillMaxWidth().then(if (focus == null) Modifier else Modifier.focusRequester(focus)).semantics { contentDescription = label },
        singleLine = true,
        textStyle = RowTitle.copy(fontWeight = FontWeight.Medium),
        cursorBrush = SolidColor(palette.go),
        keyboardOptions = KeyboardOptions(capitalization = words, imeAction = ImeAction.Done),
        decorationBox = { field ->
            Row(
                Modifier.clip(RoundedCornerShape(18.dp)).background(palette.field).heightIn(min = 54.dp).padding(start = 18.dp, end = if (end == null) 18.dp else 4.dp),
                Arrangement.spacedBy(8.dp), Alignment.CenterVertically,
            ) {
                start?.invoke()
                Box(Modifier.weight(1f), Alignment.CenterStart) {
                    if (value.isEmpty()) Text(hint, style = RowTitle, fontWeight = FontWeight.Medium, color = palette.hint)
                    field()
                }
                end?.invoke()
            }
        },
    )
}

/** Under a box, when what was typed in it has a word we don't allow */
@Composable
fun WordNote() = GroupNote(AppViewModel.BLOCKED_WORD, palette.danger)

/** Takes that note away as soon as the text changes, and when the page closes */
@Composable
fun ClearsWordNote(app: AppViewModel, vararg typed: String) = DisposableEffect(typed.toList()) {
    app.wordRefused = false
    onDispose { app.wordRefused = false }
}

// Pages

/** A flat, tinted card on a sheet */
@Composable
fun Panel(modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    Surface(modifier.fillMaxWidth(), shape = RoundedCornerShape(24.dp), color = palette.panel, contentColor = palette.ink, content = content)
}

val SheetShape = RoundedCornerShape(topStart = 34.dp, topEnd = 34.dp)

/**
 * A sheet over a strip of map, or over a picture. A [plain] one has neither. With [spots] the strip shows where the trip may go, or goes.
 */
@Composable
fun PanelPage(cover: Cover? = null, plain: Boolean = false, spots: List<MapPin>? = null, content: @Composable ColumnScope.() -> Unit) {
    BoxWithConstraints(Modifier.fillMaxSize().background(palette.sheet)) {
        val above = if (plain) 48.dp else if (cover == null) 72.dp else 200.dp
        // A short page still covers the strip down to the bottom of the screen
        val least = maxHeight - above - WindowInsets.statusBars.asPaddingValues().calculateTopPadding()
        if (plain) Unit
        else if (cover == null && !spots.isNullOrEmpty() && hasStreets()) MapStrip(spots, Modifier.fillMaxWidth().height(300.dp))
        else if (cover == null) Image(painterResource(R.drawable.map_strip), null, Modifier.fillMaxWidth().height(300.dp), Alignment.TopCenter, ContentScale.Crop)
        else Crossfade(cover, label = "cover") { Picture(it, Modifier.fillMaxWidth().height(330.dp)) }
        Column(Modifier.fillMaxSize().imePadding().verticalScroll(rememberScrollState()).statusBarsPadding()) {
            Spacer(Modifier.height(above))
            Column(
                Modifier.fillMaxWidth().heightIn(min = least).clip(SheetShape).background(palette.sheet).navigationBarsPadding().padding(start = 20.dp, end = 20.dp, top = 26.dp, bottom = 28.dp),
                verticalArrangement = Arrangement.spacedBy(18.dp),
                content = content,
            )
        }
    }
}

/** How far the card on a map is pulled up */
enum class CardHeight { Low, Half, Full }

/**
 * A map you can move, with a card at the bottom that you can pull down to its title or up over the whole screen.
 * The [head] stays in view at every height. With [unfolds], the [content] is longer once the card is all the way up.
 */
@Composable
fun MapPage(
    pins: List<MapPin>, zoom: Double = 4.6, near: Double = zoom + 3, tap: ((String) -> Unit)? = null, unfolds: Boolean = false, start: CardHeight = CardHeight.Half,
    focus: String? = null, foot: (@Composable () -> Unit)? = null, head: @Composable (CardHeight) -> Unit, content: @Composable ColumnScope.(CardHeight) -> Unit,
) {
    Column(Modifier.fillMaxSize()) {
    // The card stands on the foot, which stays at the bottom of the screen
    BoxWithConstraints(Modifier.weight(1f).then(if (foot == null) Modifier else Modifier.consumeWindowInsets(WindowInsets.navigationBars))) {
        val density = LocalDensity.current
        val room = constraints.maxHeight.toFloat()
        val above = WindowInsets.statusBars.getTop(density) + with(density) { 72.dp.toPx() }
        val below = if (foot != null) 0f else WindowInsets.navigationBars.getBottom(density).toFloat()
        var headTall by remember { mutableFloatStateOf(with(density) { 100.dp.toPx() }) }
        var folded by remember { mutableFloatStateOf(with(density) { 260.dp.toPx() }) }
        var height by rememberSaveable { mutableStateOf(start) }
        // How much taller the card is than its height says, while a finger is on it
        var pulled by remember { mutableFloatStateOf(0f) }
        var settling by remember { mutableStateOf<Job?>(null) }
        val scope = rememberCoroutineScope()

        val low = headTall + below
        val half = max(low, min(headTall + folded, room * 0.66f))
        val full = max(half, if (unfolds) room - above else min(headTall + folded, room - above))
        fun stop(of: CardHeight) = when (of) { CardHeight.Low -> low; CardHeight.Half -> half; CardHeight.Full -> full }
        val tall = (stop(height) + pulled).coerceIn(low, full)
        val grows = full - half > with(density) { 24.dp.toPx() }
        // While it's pulled up, the longer content shows as soon as there is room for it
        val shows = when {
            tall < low + with(density) { 30.dp.toPx() } -> CardHeight.Low
            unfolds && tall > half + with(density) { 40.dp.toPx() } -> CardHeight.Full
            else -> CardHeight.Half
        }

        /** Follows the finger, and says how much of the way it could go */
        fun pull(down: Float): Float {
            settling?.cancel()
            val before = (stop(height) + pulled).coerceIn(low, full)
            val after = (before - down).coerceIn(low, full)
            pulled = after - stop(height)
            return before - after
        }

        fun settle(speed: Float, to: CardHeight? = null) {
            val now = stop(height) + pulled
            val end = now - speed * 0.15f
            val choices = if (grows) CardHeight.entries else listOf(CardHeight.Low, CardHeight.Half)
            height = to ?: choices.minBy { abs(stop(it) - end) }
            pulled = now - stop(height)
            settling?.cancel()
            settling = scope.launch { animate(pulled, 0f, -speed, spring(stiffness = Spring.StiffnessMediumLow)) { value, _ -> pulled = value } }
        }

        // The list scrolls only once the card is all the way up, and pulls the card down again from its top
        val scrolling = object : NestedScrollConnection {
            override fun onPreScroll(available: Offset, source: NestedScrollSource) =
                if (source == NestedScrollSource.UserInput && available.y < 0 && stop(height) + pulled < full - 0.5f) Offset(0f, pull(available.y)) else Offset.Zero

            override fun onPostScroll(consumed: Offset, available: Offset, source: NestedScrollSource) =
                if (source == NestedScrollSource.UserInput && available.y > 0) Offset(0f, pull(available.y)) else Offset.Zero

            override suspend fun onPreFling(available: Velocity): Velocity {
                if (abs(pulled) < 0.5f) return Velocity.Zero
                settle(available.y)
                return available
            }
        }
        val latest by rememberUpdatedState(scrolling)
        val connection = remember {
            object : NestedScrollConnection {
                override fun onPreScroll(available: Offset, source: NestedScrollSource) = latest.onPreScroll(available, source)
                override fun onPostScroll(consumed: Offset, available: Offset, source: NestedScrollSource) = latest.onPostScroll(consumed, available, source)
                override suspend fun onPreFling(available: Velocity) = latest.onPreFling(available)
            }
        }

        // The map stays where the person left it when the card moves
        WorldMap(pins, Modifier.fillMaxSize(), top = 100.dp, bottom = with(density) { half.toDp() }, zoom = zoom, near = near, focus = focus, tap = tap)
        Surface(
            Modifier.align(Alignment.BottomCenter).fillMaxWidth().height(with(density) { tall.toDp() }),
            shape = SheetShape, color = palette.sheet, contentColor = palette.ink, shadowElevation = 16.dp,
        ) {
            Column(Modifier.nestedScroll(connection)) {
                Column(
                    Modifier.fillMaxWidth().onSizeChanged { headTall = it.height.toFloat() }
                        .draggable(rememberDraggableState { pull(it) }, Orientation.Vertical, onDragStopped = { settle(it) }),
                ) {
                    val next = when { height == CardHeight.Low -> CardHeight.Half; height == CardHeight.Half && grows -> CardHeight.Full; height == CardHeight.Full && grows -> CardHeight.Half; else -> CardHeight.Low }
                    Box(
                        Modifier.fillMaxWidth().height(28.dp).clickable(onClickLabel = "Change its height") { settle(0f, next) }.semantics {
                            contentDescription = "Card"
                            stateDescription = when (height) { CardHeight.Low -> "Lowered"; CardHeight.Half -> "Half open"; CardHeight.Full -> "Full screen" }
                        },
                        Alignment.Center,
                    ) { Box(Modifier.size(32.dp, 4.dp).clip(CircleShape).background(palette.muted)) }
                    Box(Modifier.fillMaxWidth().padding(start = 20.dp, end = 20.dp, bottom = 14.dp)) { head(shows) }
                }
                Column(
                    Modifier.weight(1f).fillMaxWidth().graphicsLayer { alpha = if (shows == CardHeight.Low) 0f else 1f }
                        .then(if (shows == CardHeight.Low) Modifier.clearAndSetSemantics {} else Modifier)
                        .verticalScroll(rememberScrollState()).onSizeChanged { if (!unfolds || shows != CardHeight.Full) folded = it.height.toFloat() }
                        .navigationBarsPadding().padding(start = 20.dp, end = 20.dp, top = 2.dp, bottom = 20.dp),
                    verticalArrangement = Arrangement.spacedBy(18.dp),
                ) { content(shows) }
            }
        }
    }
    if (foot != null) Column(Modifier.fillMaxWidth().background(palette.sheet)) {
        HorizontalDivider(color = palette.line)
        Box(Modifier.navigationBarsPadding().padding(horizontal = 20.dp, vertical = 12.dp)) { foot() }
    }
    }
}

@Composable
fun Confirm(title: String, text: String, action: String, onDismiss: () -> Unit, deletes: Boolean = true, onConfirm: () -> Unit) {
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(title) },
        text = { Text(text) },
        confirmButton = { TextButton({ onDismiss(); onConfirm() }) { Text(action, color = if (deletes) palette.danger else palette.onTint) } },
        dismissButton = { TextButton(onDismiss) { Text("Cancel") } },
    )
}

// Lists

/** Rows that belong together, on one card with a line between them */
@Composable
fun <T> RowGroup(items: List<T>, inset: Dp = 16.dp, row: @Composable (T) -> Unit) {
    Surface(Modifier.fillMaxWidth(), shape = RoundedCornerShape(20.dp), color = palette.panel, contentColor = palette.ink) {
        Column {
            items.forEachIndexed { i, item ->
                if (i > 0) HorizontalDivider(Modifier.padding(start = inset), color = palette.line)
                row(item)
            }
        }
    }
}

/** One row: something at the start, one or more lines, and something at the end */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun GroupRow(
    title: String, modifier: Modifier = Modifier, notes: List<String> = emptyList(), start: (@Composable () -> Unit)? = null, end: (@Composable () -> Unit)? = null,
    hold: (() -> Unit)? = null, clickLabel: String? = null, onClick: (() -> Unit)? = null,
) {
    val press = if (onClick == null && hold == null) Modifier else Modifier.combinedClickable(onClickLabel = clickLabel, onLongClickLabel = hold?.let { "More for $title" }, onLongClick = hold) { onClick?.invoke() }
    Row(
        modifier.fillMaxWidth().then(press).heightIn(min = 56.dp).padding(horizontal = 16.dp, vertical = 9.dp),
        Arrangement.spacedBy(14.dp), Alignment.CenterVertically,
    ) {
        start?.invoke()
        Column(Modifier.weight(1f)) {
            Text(title, style = RowTitle, fontWeight = FontWeight.Medium, maxLines = 2, overflow = TextOverflow.Ellipsis)
            notes.forEach { Text(it, style = Small.copy(fontSize = 15.sp)) }
        }
        end?.invoke()
    }
}

/** The words over a group */
@Composable
fun GroupTitle(text: String) = Text(text, Modifier.padding(start = 16.dp, top = 10.dp).semantics { heading() }, fontSize = 14.sp, lineHeight = 20.sp, fontWeight = FontWeight.SemiBold, color = palette.onTint)

/** Small print under a group */
@Composable
fun GroupNote(text: String, color: Color = palette.muted) = Text(text, Modifier.padding(horizontal = 16.dp), style = Small, color = color)

/** The square with a symbol at the start of a row */
@Composable
fun RowIcon(icon: ImageVector, size: Dp = 38.dp) =
    Box(Modifier.size(size).clip(RoundedCornerShape(size * 0.28f)).background(palette.tint), Alignment.Center) { Icon(icon, null, Modifier.size(size * 0.58f), palette.onTint) }

private val logos = mapOf(
    "WhatsApp" to R.drawable.logo_whatsapp, "Telegram" to R.drawable.logo_telegram, "Signal" to R.drawable.logo_signal,
    "Google Photos" to R.drawable.logo_google_photos, "Dropbox" to R.drawable.logo_dropbox,
)

/** The official logo of a service, or a plain symbol for the ones that don't let other apps show theirs, such as Apple's */
@Composable
fun ServiceIcon(service: String, symbol: ImageVector, size: Dp = 38.dp) {
    val logo = logos[service]
    if (logo != null) Image(painterResource(logo), null, Modifier.size(size)) else RowIcon(symbol, size)
}

/** A page with a bar at the top: where it is, a way back, and for a form the button that saves it */
@Composable
fun BarPage(
    title: String, back: (() -> Unit)?, close: Boolean = false, action: (@Composable () -> Unit)? = null, foot: (@Composable ColumnScope.() -> Unit)? = null,
    fab: Pair<String, () -> Unit>? = null, content: @Composable ColumnScope.() -> Unit,
) {
    Box(Modifier.fillMaxSize().background(palette.sheet)) {
        Column(Modifier.fillMaxSize().statusBarsPadding().imePadding()) {
            Row(Modifier.fillMaxWidth().height(64.dp).padding(horizontal = 4.dp), Arrangement.spacedBy(4.dp), Alignment.CenterVertically) {
                if (back == null) Spacer(Modifier.width(12.dp)) else IconButton(back) { Icon(if (close) Icons.Rounded.Close else Icons.AutoMirrored.Rounded.ArrowBack, if (close) "Close" else "Back", tint = palette.ink) }
                Text(title, Modifier.weight(1f).semantics { heading() }, fontSize = 22.sp, lineHeight = 28.sp, fontWeight = FontWeight.Medium, color = palette.ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
                action?.invoke()
            }
            Column(
                Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(start = 16.dp, end = 16.dp, top = 4.dp, bottom = if (fab == null) 24.dp else 120.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp), content = content,
            )
            if (foot != null) Column(Modifier.navigationBarsPadding().padding(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 16.dp), Arrangement.spacedBy(6.dp), content = foot)
            else Spacer(Modifier.navigationBarsPadding())
        }
        if (fab != null) ExtendedFloatingActionButton(
            fab.second, Modifier.align(Alignment.BottomEnd).navigationBarsPadding().padding(16.dp), containerColor = palette.go, contentColor = palette.onGo,
        ) {
            Icon(Icons.Rounded.Add, null)
            Text(fab.first, Modifier.padding(start = 10.dp), fontSize = 16.sp, fontWeight = FontWeight.Medium)
        }
    }
}

/** The words that save a form, at the end of its bar */
@Composable
fun BarAction(text: String, ready: Boolean, busy: Boolean, onClick: () -> Unit) {
    if (busy) CircularProgressIndicator(Modifier.padding(end = 16.dp).size(22.dp), strokeWidth = 2.5.dp)
    else TextButton(onClick, enabled = ready, colors = ButtonDefaults.textButtonColors(contentColor = palette.onTint)) { Text(text, fontSize = 16.sp, fontWeight = FontWeight.SemiBold) }
}

/** What a page shows before anything is on it */
@Composable
fun EmptyPage(icon: ImageVector, title: String, text: String) {
    Column(Modifier.fillMaxWidth().padding(horizontal = 24.dp, vertical = 72.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        Icon(icon, null, Modifier.size(56.dp), palette.muted)
        Text(title, Modifier.padding(top = 16.dp, bottom = 4.dp), style = Title, textAlign = TextAlign.Center)
        Text(text, style = Body, textAlign = TextAlign.Center)
    }
}

/** A field with its name on the border */
@Composable
fun BoxField(
    value: String, onChange: (String) -> Unit, label: String, hint: String = "", words: KeyboardCapitalization = KeyboardCapitalization.Sentences,
    keyboard: KeyboardType = KeyboardType.Text, done: (() -> Unit)? = null, end: (@Composable () -> Unit)? = null,
) = OutlinedTextField(
    value, onChange, Modifier.fillMaxWidth(), label = { Text(label) }, placeholder = { Text(hint) }, trailingIcon = end, singleLine = true,
    keyboardOptions = KeyboardOptions(capitalization = words, keyboardType = keyboard, imeAction = ImeAction.Done),
    keyboardActions = if (done == null) KeyboardActions.Default else KeyboardActions(onDone = { done() }),
)
