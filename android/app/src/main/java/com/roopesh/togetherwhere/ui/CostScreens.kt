package com.roopesh.togetherwhere.ui

import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.HelpOutline
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.ErrorOutline
import androidx.compose.material.icons.rounded.Payments
import androidx.compose.material.icons.rounded.Schedule
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.navigation.NavHostController
import com.roopesh.togetherwhere.AppViewModel
import com.roopesh.togetherwhere.data.Cost
import com.roopesh.togetherwhere.data.Member
import com.roopesh.togetherwhere.data.PaymentState
import com.roopesh.togetherwhere.data.Trip
import com.roopesh.togetherwhere.data.TripSums
import com.roopesh.togetherwhere.data.absolute
import com.roopesh.togetherwhere.data.evenShares
import com.roopesh.togetherwhere.data.money
import com.roopesh.togetherwhere.data.parseCents
import kotlin.math.min

@Composable
fun CostsView(app: AppViewModel, nav: NavHostController, trip: Trip, sums: TripSums, me: Member) {
    val friends = trip.friends(app.userId)
    val mine = sums.balances.firstOrNull { it.memberId == me.id }?.cents ?: 0
    var opened by remember { mutableStateOf<Cost?>(null) }
    var deleting by remember { mutableStateOf<Cost?>(null) }
    PanelPage(spots = spots(app, trip)) {
        Row(verticalAlignment = Alignment.Bottom) {
            Column(Modifier.weight(1f)) {
                Text(balanceWords(trip, mine), style = Body)
                Text(money(mine.absolute(), trip.currency), style = Heading.copy(fontSize = 46.sp, lineHeight = 54.sp, letterSpacing = (-1.6).sp), maxLines = 1)
            }
            if (trip.costs.isNotEmpty() || trip.payments.isNotEmpty()) SmallButton("Settle up", { nav.navigate("settle/${trip.id}") }, Modifier.padding(bottom = 6.dp))
        }
        val waiting = trip.payments.filter { it.state == PaymentState.Waiting }
        if (waiting.any { trip.mayConfirm(me, it.to) }) Row(
            Modifier.fillMaxWidth().clickable { nav.navigate("settle/${trip.id}") }.heightIn(min = 48.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically,
        ) {
            Icon(Icons.AutoMirrored.Rounded.HelpOutline, null, tint = palette.onTint)
            Text("A friend says you've been paid. Did it arrive?", fontSize = 16.sp, fontWeight = FontWeight.SemiBold, color = palette.onTint)
        } else if (waiting.any { it.from == me.id }) Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Rounded.Schedule, null, tint = palette.muted)
            Text("Your payment is waiting to be confirmed", style = Body)
        }
        if (trip.costs.isEmpty()) {
            Text("Add the first thing someone paid for. Everyone's share is worked out for you.", style = Body)
            BigButton("Add a cost", { nav.navigate("cost/${trip.id}") })
        } else {
            BalancesPanel(trip, sums, friends)
            Text("Shared costs", style = Title)
            Column(Modifier.offset(y = (-8).dp)) {
                trip.costs.sortedByDescending { it.createdAt }.forEach { cost ->
                    val payer = friends.of(cost.paidBy)
                    val share = cost.shares.firstOrNull { it.memberId == me.id }?.cents
                    Row(
                        Modifier.fillMaxWidth().clickable(onClickLabel = "See this cost") { opened = cost }.heightIn(min = 62.dp),
                        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp),
                    ) {
                        Avatar(payer, 38.dp)
                        Column(Modifier.weight(1f)) {
                            Text(cost.what, style = RowTitle, maxLines = 2, overflow = TextOverflow.Ellipsis)
                            Text("${payer.name} paid", style = Small)
                        }
                        Column(horizontalAlignment = Alignment.End) {
                            Text(money(cost.amountCents, trip.currency), style = RowTitle)
                            Text(if (share == null) "Not yours" else "Yours ${money(share, trip.currency)}", style = Small)
                        }
                    }
                }
            }
        }
    }
    opened?.let { cost ->
        val canDelete = me.role == "organizer" || me.id == cost.addedBy || me.id == cost.paidBy
        AlertDialog(
            onDismissRequest = { opened = null },
            title = { Text("${cost.what}, ${money(cost.amountCents, trip.currency)}") },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text("${friends.of(cost.paidBy).name} paid. Split between:")
                    cost.shares.forEach { Text("${friends.of(it.memberId).name}: ${money(it.cents, trip.currency)}") }
                }
            },
            confirmButton = { TextButton({ opened = null }) { Text("Done") } },
            dismissButton = { if (canDelete) TextButton({ opened = null; deleting = cost }) { Text("Delete cost", color = palette.danger) } },
        )
    }
    deleting?.let { cost ->
        Confirm("Delete ${cost.what}?", "What everyone owes changes.", "Delete cost", { deleting = null }) { app.deleteCost(trip, cost.id) }
    }
}

@Composable
private fun BalancesPanel(trip: Trip, sums: TripSums, friends: Map<String, Friend>) {
    val most = sums.balances.maxOfOrNull { it.cents.absolute() }?.coerceAtLeast(1) ?: 1
    Panel {
        Column(Modifier.padding(18.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            sums.balances.forEach { balance ->
                val friend = friends.of(balance.memberId)
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Avatar(friend, 36.dp)
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(5.dp)) {
                        Row {
                            Text(friend.name, Modifier.weight(1f), fontSize = 16.sp, fontWeight = FontWeight.SemiBold, color = palette.ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            Text((if (balance.cents > 0) "+" else "") + money(balance.cents, trip.currency), fontSize = 16.sp, fontWeight = FontWeight.SemiBold, color = if (balance.cents == 0L) palette.muted else palette.ink)
                        }
                        BoxWithConstraints(Modifier.fillMaxWidth().height(8.dp).clip(RoundedCornerShape(4.dp)).background(palette.track)) {
                            val half = maxWidth / 2
                            val bar = half * (balance.cents.absolute().toFloat() / most)
                            Box(Modifier.offset(x = if (balance.cents < 0) half - bar else half).width(bar).fillMaxHeight().clip(RoundedCornerShape(4.dp)).background(friend.color))
                        }
                    }
                }
            }
        }
    }
}

@Composable
fun AddCostScreen(app: AppViewModel, nav: NavHostController, trip: Trip) {
    val me = trip.me(app.userId) ?: return
    val friends = trip.friends(app.userId)
    val people = trip.people.map(friends::of)
    var amount by rememberSaveable { mutableStateOf("") }
    var what by rememberSaveable { mutableStateOf("") }
    var payer by rememberSaveable { mutableStateOf(me.id) }
    var leftOut by rememberSaveable { mutableStateOf(listOf<String>()) }
    var problem by remember { mutableStateOf<String?>(null) }
    val split = people.filter { it.id !in leftOut }
    val cents = parseCents(amount)
    val shares = split.map { it.id }.zip(evenShares(cents ?: 0, split.size)).toMap()
    if (app.demoScreen == "cost") LaunchedEffect(Unit) { amount = "84.00"; what = "Groceries" }
    ClearsWordNote(app, what)
    Box(Modifier.fillMaxSize()) {
        PanelPage(plain = true) {
            Text("Add a cost", style = Heading)
            Column {
                Text("Amount in ${trip.currency}", style = RowTitle)
                val digits = Heading.copy(fontSize = 56.sp, lineHeight = 66.sp, letterSpacing = (-2).sp)
                BasicTextField(
                    amount, { if (Regex("""\d{0,6}([.,]\d{0,2})?""").matches(it)) { amount = it; problem = null } },
                    Modifier.fillMaxWidth().semantics { contentDescription = "Amount" },
                    singleLine = true,
                    textStyle = digits,
                    cursorBrush = SolidColor(palette.go),
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
                    decorationBox = { field -> Box { if (amount.isEmpty()) Text("0.00", style = digits, color = palette.muted.copy(alpha = 0.6f)); field() } },
                )
                Box(Modifier.fillMaxWidth().height(3.dp).clip(CircleShape).background(palette.trail))
            }
            Column(verticalArrangement = Arrangement.spacedBy(9.dp)) {
                Text("What was it for?", style = RowTitle)
                Field(what, { what = it.take(60); problem = null }, "What was it for?", "Groceries")
                if (app.wordRefused) WordNote()
            }
            Column(verticalArrangement = Arrangement.spacedBy(9.dp)) {
                Text("Who paid?", style = RowTitle)
                Picker(people, { it.id == payer }, { null }) { payer = it.id }
            }
            val even = cents != null && split.size > 1 && cents % split.size == 0L
            Column(verticalArrangement = Arrangement.spacedBy(9.dp)) {
                Text(
                    when (split.size) {
                        0 -> "Pick at least one person"
                        1 -> "All of it is for 1 person"
                        else -> "Split evenly between ${split.size}" + if (even) ", ${money(cents / split.size, trip.currency)} each" else ""
                    },
                    style = RowTitle,
                )
                Picker(people, { it.id !in leftOut }, { f -> if (f.id in leftOut) "Not in" else if (cents == null || even) null else money(shares[f.id] ?: 0, trip.currency) }) {
                    leftOut = if (it.id in leftOut) leftOut - it.id else leftOut + it.id
                    problem = null
                }
            }
            problem?.let { Text(it, color = palette.danger, fontWeight = FontWeight.SemiBold) }
            BigButton("Add cost", {
                problem = when {
                    cents == null -> "Enter an amount first."
                    what.isBlank() -> "Say what it was for."
                    split.isEmpty() -> "Pick at least one person to split it."
                    else -> null
                }
                if (problem == null && cents != null) app.addCost(trip, what.trim(), cents, payer, split.map { it.id }) { nav.popBackStack() }
            }, busy = app.busy)
        }
        TopButtons { RoundButton(Icons.Rounded.Close, "Close", { nav.popBackStack() }) }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun Picker(people: List<Friend>, on: (Friend) -> Boolean, note: (Friend) -> String?, tap: (Friend) -> Unit) {
    FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        people.forEach { friend ->
            val chosen = on(friend)
            Column(
                Modifier.width(66.dp).clip(RoundedCornerShape(16.dp)).toggleable(chosen, role = Role.Checkbox) { tap(friend) }.padding(vertical = 4.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Box(Modifier.size(58.dp).then(if (chosen) Modifier.border(3.dp, palette.trail, CircleShape) else Modifier), contentAlignment = Alignment.Center) {
                    Avatar(friend, 46.dp, faded = !chosen)
                }
                Text(friend.name, Modifier.padding(top = 4.dp), fontSize = 14.sp, fontWeight = if (chosen) FontWeight.SemiBold else FontWeight.Normal, color = if (chosen) palette.ink else palette.muted, maxLines = 1, overflow = TextOverflow.Ellipsis)
                note(friend)?.let { Text(it, fontSize = 13.sp, color = palette.muted, maxLines = 1) }
            }
        }
    }
}

/** What people owe each other. A payment counts once the person who was owed confirms it. */
@Composable
fun SettleScreen(app: AppViewModel, nav: NavHostController, trip: Trip) {
    val context = LocalContext.current
    val me = trip.me(app.userId) ?: return
    val friends = trip.friends(app.userId)
    val owed = (app.sums[trip.id] ?: TripSums()).settlements
    val mine = owed.filter { it.from == me.id }
    val toMe = owed.filter { it.from != me.id && trip.mayConfirm(me, it.to) }
    val others = owed - mine.toSet() - toMe.toSet()
    val newest = trip.payments.sortedByDescending { it.createdAt }
    val waiting = newest.filter { it.state == PaymentState.Waiting }
    val (asking, waitingForOthers) = waiting.partition { trip.mayConfirm(me, it.to) }
    val done = newest.filter { it.state == PaymentState.Confirmed }
    BarPage("Settle up", { nav.popBackStack() }) {
        if (owed.isEmpty() && waiting.isEmpty() && done.isEmpty()) EmptyPage(Icons.Rounded.CheckCircle, "All settled up", "Nobody owes anybody anything.")
        asking.forEach { payment ->
            val from = friends.of(payment.from)
            val to = friends.of(payment.to)
            Asked(from, to, (if (to.isMe) "${from.name} says you've been paid" else "${from.name} says they paid ${to.name}") + if (payment.cash) " in cash" else "", money(payment.amountCents, trip.currency)) {
                BigButton(if (to.isMe) "I got it" else "${to.name} got it", { app.answerPayment(trip, payment, true) })
                Link(if (to.isMe) "I haven't received it" else "It didn't arrive") { app.answerPayment(trip, payment, false) }
            }
            if (!payment.cash) GroupNote("Check that the money arrived first.")
        }
        mine.forEach { payment ->
            val to = friends.of(payment.to)
            // The app never moves money: you pay your own way and say so here
            Asked(friends.of(payment.from), to, "You pay ${to.name}", money(payment.amountCents, trip.currency)) {
                if (trip.payments.any { it.state == PaymentState.Declined && it.from == payment.from && it.to == payment.to }) Row(
                    Modifier.fillMaxWidth().padding(bottom = 12.dp).clip(RoundedCornerShape(16.dp)).background(if (palette.isDark) palette.track else palette.sheet).padding(12.dp), Arrangement.spacedBy(10.dp),
                ) {
                    Icon(Icons.Rounded.ErrorOutline, null, Modifier.size(20.dp))
                    Text("${to.name} hasn't received your payment yet. Check that it went through, then mark it paid again.", style = Small.copy(fontSize = 15.sp), color = palette.ink)
                }
                BigButton("I've paid", { app.markPaid(trip, payment, me) })
                Link("Paid in cash") { app.markPaid(trip, payment, me, cash = true) }
            }
            GroupNote("Pay however you like, then say so here. ${to.name} confirms it before your balance changes.")
        }
        if (waitingForOthers.isNotEmpty()) {
            GroupTitle("Waiting to be confirmed")
            RowGroup(waitingForOthers) { payment ->
                val to = friends.of(payment.to)
                val amount = money(payment.amountCents, trip.currency)
                val cash = if (payment.cash) " in cash" else ""
                if (payment.from != me.id) PayRow(friends.of(payment.from), to, amount, "${friends.of(payment.from).name} paid ${to.name}$cash")
                else Column {
                    PayRow(friends.of(payment.from), to, amount, if (payment.cash) "Cash, waiting for ${to.name} to confirm" else "Waiting for ${to.name} to confirm")
                    HorizontalDivider(Modifier.padding(start = 16.dp), color = palette.line)
                    Row(Modifier.fillMaxWidth().padding(horizontal = 4.dp), Arrangement.SpaceBetween) {
                        RowButton("Take it back") { app.undoPayment(trip, payment) }
                        RowButton("Remind ${to.name}") { shareText(context, "${to.name}, I paid you $amount$cash for \"${trip.name}\". Can you confirm it in Togetherwhere, under Settle up?") }
                    }
                }
            }
            if (waitingForOthers.any { it.from == me.id }) GroupNote("Your balance changes once it's confirmed.")
        }
        if (toMe.isNotEmpty()) {
            GroupTitle("Owed to you")
            RowGroup(toMe, 102.dp) { payment ->
                val from = friends.of(payment.from)
                val to = friends.of(payment.to)
                val amount = money(payment.amountCents, trip.currency)
                PayRow(from, to, amount, "${from.name} pays ${if (to.isMe) "you" else to.name}") {
                    var how by remember { mutableStateOf(false) }
                    Box {
                        RowButton("Mark received", "Mark $amount from ${from.name} as received") { how = true }
                        DropdownMenu(how, { how = false }) {
                            DropdownMenuItem({ Text("In cash") }, { how = false; app.markPaid(trip, payment, me, cash = true) }, leadingIcon = { Icon(Icons.Rounded.Payments, null) })
                            DropdownMenuItem({ Text("Another way") }, { how = false; app.markPaid(trip, payment, me) }, leadingIcon = { Icon(Icons.Rounded.Check, null) })
                        }
                    }
                }
            }
        }
        if (others.isNotEmpty()) {
            GroupTitle("Between your friends")
            RowGroup(others, 102.dp) { payment ->
                val from = friends.of(payment.from)
                val to = friends.of(payment.to)
                PayRow(from, to, money(payment.amountCents, trip.currency), "${from.name} pays ${to.name}")
            }
        }
        if (owed.isEmpty() && waiting.isEmpty() && done.isNotEmpty()) Panel {
            Column(Modifier.padding(vertical = 24.dp), Arrangement.spacedBy(10.dp), Alignment.CenterHorizontally) {
                Icon(Icons.Rounded.CheckCircle, null, Modifier.size(46.dp), palette.onTint)
                Text("You're all settled up", style = Title.copy(fontSize = 22.sp), textAlign = TextAlign.Center)
            }
        }
        if (done.isNotEmpty()) {
            GroupTitle("Paid")
            RowGroup(done, 102.dp) { payment ->
                val to = friends.of(payment.to)
                PayRow(friends.of(payment.from), to, money(payment.amountCents, trip.currency), "${friends.of(payment.from).name} paid ${if (to.isMe) "you" else to.name}${if (payment.cash) " in cash" else ""}") {
                    if (trip.mayConfirm(me, payment.to)) RowButton("Undo") { app.undoPayment(trip, payment) }
                }
            }
        }
    }
}

@Composable
private fun TwoFaces(from: Friend, to: Friend) = Row(Modifier.clearAndSetSemantics {}, Arrangement.spacedBy((-8).dp)) {
    Avatar(from, 40.dp, ring = palette.panel)
    Avatar(to, 40.dp, ring = palette.panel)
}

/** One payment that needs something from you, with its buttons */
@Composable
private fun Asked(from: Friend, to: Friend, words: String, amount: String, buttons: @Composable ColumnScope.() -> Unit) = Panel {
    Column(Modifier.padding(start = 16.dp, end = 16.dp, top = 22.dp, bottom = 10.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        TwoFaces(from, to)
        Text(words, Modifier.padding(top = 10.dp), style = Body.copy(fontSize = 17.sp), textAlign = TextAlign.Center)
        Text(amount, Modifier.padding(bottom = 14.dp), fontSize = 40.sp, lineHeight = 48.sp, fontWeight = FontWeight.Bold, letterSpacing = (-1).sp, textAlign = TextAlign.Center)
        buttons()
    }
}

@Composable
private fun Link(text: String, onClick: () -> Unit) =
    TextButton(onClick, Modifier.fillMaxWidth().heightIn(min = 48.dp)) { Text(text, fontSize = 16.sp, fontWeight = FontWeight.SemiBold, color = palette.onTint) }

@Composable
private fun PayRow(from: Friend, to: Friend, amount: String, words: String, button: (@Composable () -> Unit)? = null) =
    GroupRow(amount, notes = listOf(words), start = { TwoFaces(from, to) }, end = button)

@Composable
private fun RowButton(text: String, label: String = text, onClick: () -> Unit) =
    TextButton(onClick, Modifier.semantics { contentDescription = label }) { Text(text, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = palette.onTint) }
