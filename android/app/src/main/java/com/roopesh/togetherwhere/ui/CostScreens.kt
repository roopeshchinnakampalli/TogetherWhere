package com.roopesh.togetherwhere.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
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
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.automirrored.rounded.OpenInNew
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.ContentCopy
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.navigation.NavHostController
import com.roopesh.togetherwhere.AppViewModel
import com.roopesh.togetherwhere.data.Cost
import com.roopesh.togetherwhere.data.Member
import com.roopesh.togetherwhere.data.Money
import com.roopesh.togetherwhere.data.PayNames
import com.roopesh.togetherwhere.data.Settlement
import com.roopesh.togetherwhere.data.Trip
import com.roopesh.togetherwhere.data.TripSums
import com.roopesh.togetherwhere.data.absolute
import com.roopesh.togetherwhere.data.evenShares
import com.roopesh.togetherwhere.data.money
import com.roopesh.togetherwhere.data.parseCents

@Composable
fun CostsView(app: AppViewModel, nav: NavHostController, trip: Trip, sums: TripSums, me: Member) {
    val friends = trip.friends(app.userId)
    val mine = sums.balances.firstOrNull { it.memberId == me.id }?.cents ?: 0
    var opened by remember { mutableStateOf<Cost?>(null) }
    PanelPage {
        Row(verticalAlignment = Alignment.Bottom) {
            Column(Modifier.weight(1f)) {
                Text(balanceWords(trip, mine), style = Body)
                Text(money(mine.absolute(), trip.currency), style = Heading.copy(fontSize = 46.sp, lineHeight = 54.sp, letterSpacing = (-1.6).sp), maxLines = 1)
            }
            if (trip.costs.isNotEmpty() || trip.payments.isNotEmpty()) SmallButton("Settle up", { nav.navigate("settle/${trip.id}") }, Modifier.padding(bottom = 6.dp))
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
            dismissButton = { if (canDelete) TextButton({ opened = null; app.deleteCost(trip, cost.id) }) { Text("Delete cost", color = palette.danger) } },
        )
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
    Box(Modifier.fillMaxSize()) {
        PanelPage {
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

@Composable
fun SettleScreen(app: AppViewModel, nav: NavHostController, trip: Trip) {
    val me = trip.me(app.userId) ?: return
    val friends = trip.friends(app.userId)
    // Yours first
    val settlements = (app.sums[trip.id] ?: TripSums()).settlements.sortedBy { it.from != me.id }
    val rupees = trip.currency == Money.Rupees.code
    Box(Modifier.fillMaxSize()) {
        PanelPage {
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(if (settlements.isEmpty()) "All settled up" else "Settle up", style = Heading)
                Text(if (settlements.isEmpty()) "Nobody owes anybody anything." else "Pay each other however you like, then mark it paid here.", style = Body)
            }
            if (settlements.isEmpty()) Picture(Cover.of(trip.cover), Modifier.fillMaxWidth().height(220.dp).clip(RoundedCornerShape(24.dp)))
            else {
                Column(verticalArrangement = Arrangement.spacedBy(12.dp)) { settlements.forEach { Settle(app, trip, it, friends, me) } }
                if (settlements.any { it.to == me.id } && !app.pay.worksFor(trip.currency)) BigButton(if (rupees) "Add your UPI ID" else "Add your Venmo or PayPal", { nav.navigate("account") }, look = Look.Tint)
                val canPay = settlements.any { it.from == me.id && trip.member(it.to)?.pay?.worksFor(trip.currency) == true }
                val how = when {
                    !canPay -> ""
                    rupees -> "Paste the UPI ID in Google Pay, PhonePe or any other UPI app, and check the name before you pay. "
                    else -> "Venmo or PayPal opens with the amount filled in. You check it and send it there. "
                }
                Text(how + "Togetherwhere never moves money.", style = Small)
            }
            if (trip.payments.isNotEmpty()) Panel {
                Column(Modifier.padding(start = 18.dp, end = 8.dp, top = 16.dp, bottom = 8.dp)) {
                    Text("Paid", style = Title)
                    trip.payments.sortedByDescending { it.createdAt }.forEach { payment ->
                        val canUndo = me.role == "organizer" || me.id in listOf(payment.from, payment.to, payment.recordedBy)
                        Row(Modifier.heightIn(min = 56.dp), verticalAlignment = Alignment.CenterVertically) {
                            Column(Modifier.weight(1f)) {
                                Text(money(payment.amountCents, trip.currency), style = RowTitle)
                                Text("${friends.of(payment.from).name} to ${friends.of(payment.to).name.let { if (it == "You") "you" else it }}", style = Small)
                            }
                            if (canUndo) TextButton({ app.undoPayment(trip, payment.id) }) { Text("Undo") }
                        }
                    }
                }
            }
        }
        TopButtons { RoundButton(Icons.AutoMirrored.Rounded.ArrowBack, "Back", { nav.popBackStack() }) }
    }
}

/** One payment that's still to be made */
@Composable
private fun Settle(app: AppViewModel, trip: Trip, payment: Settlement, friends: Map<String, Friend>, me: Member) {
    val from = friends.of(payment.from)
    val to = friends.of(payment.to)
    val paid = { app.markPaid(trip, payment, me) }
    Panel {
        Column(Modifier.padding(16.dp), Arrangement.spacedBy(14.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Avatar(from, 44.dp)
                    Dots()
                    Avatar(to, 44.dp)
                }
                Column(Modifier.weight(1f)) {
                    Text(money(payment.amountCents, trip.currency), style = Title, maxLines = 1)
                    Text(paymentWords(from, to), style = Small)
                }
                if (!from.isMe && (to.isMe || me.role == "organizer")) SmallButton("Paid", paid, Modifier.semantics { contentDescription = "Mark ${from.name} to ${to.name} as paid" }, look = Look.Tint)
            }
            if (from.isMe) {
                WaysToPay(app, trip, payment, trip.member(payment.to)?.pay ?: PayNames())
                BigButton("I've paid", paid, Modifier.semantics { contentDescription = "I've paid ${to.name}" }, look = Look.Tint, icon = Icons.Rounded.Check)
            }
        }
    }
}

/** Venmo and PayPal open with the amount filled in. UPI apps turn down links that pay a person, so a UPI ID is there to copy. */
@Composable
private fun WaysToPay(app: AppViewModel, trip: Trip, payment: Settlement, pay: PayNames) {
    val context = LocalContext.current
    if (trip.currency == Money.Rupees.code) {
        val upi = pay.upi ?: return
        SelectionContainer { Text(upi, Modifier.semantics { contentDescription = "UPI ID $upi" }, style = RowTitle) }
        BigButton("Copy UPI ID", { if (copy(context, "UPI ID", upi)) app.notice = "UPI ID copied" }, icon = Icons.Rounded.ContentCopy)
    } else {
        val ways = listOfNotNull(pay.venmoLink(payment.amountCents, trip.name)?.let { "Venmo" to it }, pay.paypalLink(payment.amountCents)?.let { "PayPal" to it })
        if (ways.isNotEmpty()) Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            ways.forEach { (name, link) -> BigButton(name, { openPage(context, link) }, Modifier.weight(1f), icon = Icons.AutoMirrored.Rounded.OpenInNew) }
        }
    }
}

/** A bit of trail from one person to the other */
@Composable
private fun Dots() {
    val color = palette.trail
    Canvas(Modifier.size(24.dp, 8.dp)) { for (i in 0..2) drawCircle(color, 2.5.dp.toPx(), Offset((5 + i * 7).dp.toPx(), size.height / 2)) }
}

private fun paymentWords(from: Friend, to: Friend): String =
    if (from.isMe) "You pay ${to.name}" else "${from.name} pays ${if (to.isMe) "you" else to.name}"
