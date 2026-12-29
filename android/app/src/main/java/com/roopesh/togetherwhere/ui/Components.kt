package com.roopesh.togetherwhere.ui

import androidx.compose.animation.Crossfade
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.roopesh.togetherwhere.R
import com.roopesh.togetherwhere.data.Member
import com.roopesh.togetherwhere.data.Trip
import com.roopesh.togetherwhere.data.initials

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
data class Friend(val id: String, val name: String, val letters: String, val color: Color, val isMe: Boolean)

fun Trip.friends(userId: String?): Map<String, Friend> {
    val all = everyone.sortedWith(compareBy({ it.joinedAt }, { it.id }))
    val names = all.map { if (it.userId == userId) "You" else it.name }
    val letters = initials(names)
    var next = 0
    return all.mapIndexed { i, member ->
        val me = member.userId == userId
        val color = if (me) Sunny else FriendColors[next++ % FriendColors.size]
        member.id to Friend(member.id, names[i], letters[i], color, me)
    }.toMap()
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
        Text(friend.letters, fontSize = (size.value * if (friend.letters.length > 2) 0.3f else 0.38f).sp, fontWeight = FontWeight.Bold, color = if (faded) palette.ink else OnFriend, maxLines = 1)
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
fun BigButton(text: String, onClick: () -> Unit, modifier: Modifier = Modifier, look: Look = Look.Go, busy: Boolean = false, icon: ImageVector? = null) {
    val (fill, words) = look.colors()
    Button(
        onClick = onClick,
        enabled = !busy,
        modifier = modifier.fillMaxWidth().heightIn(min = 54.dp),
        shape = RoundedCornerShape(27.dp),
        colors = ButtonDefaults.buttonColors(fill, words, fill, words),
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
fun Field(value: String, onChange: (String) -> Unit, label: String, hint: String, words: KeyboardCapitalization = KeyboardCapitalization.Sentences, end: (@Composable () -> Unit)? = null) {
    BasicTextField(
        value, onChange,
        Modifier.fillMaxWidth().semantics { contentDescription = label },
        singleLine = true,
        textStyle = RowTitle.copy(fontWeight = FontWeight.Medium),
        cursorBrush = SolidColor(palette.go),
        keyboardOptions = KeyboardOptions(capitalization = words, imeAction = ImeAction.Done),
        decorationBox = { field ->
            Row(
                Modifier.clip(RoundedCornerShape(18.dp)).background(palette.field).heightIn(min = 54.dp).padding(start = 18.dp, end = if (end == null) 18.dp else 4.dp),
                Arrangement.spacedBy(8.dp), Alignment.CenterVertically,
            ) {
                Box(Modifier.weight(1f), Alignment.CenterStart) {
                    if (value.isEmpty()) Text(hint, style = RowTitle, fontWeight = FontWeight.Medium, color = palette.muted)
                    field()
                }
                end?.invoke()
            }
        },
    )
}

// Pages

/** A flat, tinted card on a sheet */
@Composable
fun Panel(modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    Surface(modifier.fillMaxWidth(), shape = RoundedCornerShape(24.dp), color = palette.panel, contentColor = palette.ink, content = content)
}

/** A row in a tinted card, such as on Your account */
@Composable
fun PanelRow(text: String, onClick: () -> Unit, color: Color = palette.ink) {
    Surface(onClick, Modifier.fillMaxWidth(), shape = RoundedCornerShape(24.dp), color = palette.panel) {
        Text(text, Modifier.padding(horizontal = 18.dp, vertical = 16.dp), style = RowTitle, fontWeight = FontWeight.Medium, color = color)
    }
}

val SheetShape = RoundedCornerShape(topStart = 34.dp, topEnd = 34.dp)

/** A sheet over a strip of map, or over a picture. Most screens are one of these. */
@Composable
fun PanelPage(cover: Cover? = null, content: @Composable ColumnScope.() -> Unit) {
    Box(Modifier.fillMaxSize().background(palette.sheet)) {
        if (cover == null) Image(painterResource(R.drawable.map_strip), null, Modifier.fillMaxWidth().height(300.dp), Alignment.TopCenter, ContentScale.Crop)
        else Crossfade(cover, label = "cover") { Picture(it, Modifier.fillMaxWidth().height(330.dp)) }
        Column(Modifier.fillMaxSize().imePadding().verticalScroll(rememberScrollState()).statusBarsPadding()) {
            Spacer(Modifier.height(if (cover == null) 72.dp else 200.dp))
            Column(
                Modifier.fillMaxWidth().clip(SheetShape).background(palette.sheet).navigationBarsPadding().padding(start = 20.dp, end = 20.dp, top = 26.dp, bottom = 28.dp),
                verticalArrangement = Arrangement.spacedBy(18.dp),
                content = content,
            )
        }
    }
}

/** A map you can move, with a sheet at the bottom that is as tall as it needs to be. */
@Composable
fun MapPage(pins: List<MapPin>, zoom: Double = 4.6, tap: ((String) -> Unit)? = null, content: @Composable ColumnScope.() -> Unit) {
    BoxWithConstraints(Modifier.fillMaxSize()) {
        var covered by remember { mutableStateOf(0.dp) }
        val density = LocalDensity.current
        WorldMap(pins, Modifier.fillMaxSize(), top = 100.dp, bottom = covered, zoom = zoom, tap = tap)
        Surface(
            Modifier.align(Alignment.BottomCenter).fillMaxWidth().heightIn(max = maxHeight * 0.64f).onSizeChanged { covered = with(density) { it.height.toDp() } },
            shape = SheetShape, color = palette.sheet, contentColor = palette.ink, shadowElevation = 16.dp,
        ) {
            Column(
                Modifier.verticalScroll(rememberScrollState()).navigationBarsPadding().padding(start = 20.dp, end = 20.dp, top = 24.dp, bottom = 20.dp),
                verticalArrangement = Arrangement.spacedBy(18.dp),
                content = content,
            )
        }
    }
}

@Composable
fun Confirm(title: String, text: String, action: String, onDismiss: () -> Unit, onConfirm: () -> Unit) {
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(title) },
        text = { Text(text) },
        confirmButton = { TextButton({ onDismiss(); onConfirm() }) { Text(action, color = palette.danger) } },
        dismissButton = { TextButton(onDismiss) { Text("Cancel") } },
    )
}
