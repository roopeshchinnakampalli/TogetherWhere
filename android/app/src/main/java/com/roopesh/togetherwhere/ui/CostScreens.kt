package com.roopesh.togetherwhere.ui

import androidx.compose.foundation.Image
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
import androidx.compose.foundation.layout.Spacer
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
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.automirrored.rounded.OpenInNew
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.ContentCopy
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.Surface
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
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
import com.roopesh.togetherwhere.R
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
    var deleting by remember { mutableStateOf<Cost?>(null) }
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
    val settlements = (app.sums[trip.id] ?: TripSums()).settlements
    val (mine, others) = settlements.partition { it.from == me.id }
    val rupees = trip.currency == Money.Rupees.code
    BarPage("Settle up", { nav.popBackStack() }) {
        if (settlements.isEmpty() && trip.payments.isEmpty()) EmptyPage(Icons.Rounded.CheckCircle, "All settled up", "Nobody owes anybody anything.")
        mine.forEach { payment ->
            Yours(app, trip, payment, friends, me)
            val pay = trip.member(payment.to)?.pay
            GroupNote(
                when {
                    pay?.worksFor(trip.currency) != true -> "Pay however you like, then mark it paid. Togetherwhere never moves money."
                    rupees -> "Paste the UPI ID in Google Pay, PhonePe or any other UPI app, and check the name before you pay."
                    else -> "${if (pay.venmo != null) "Venmo" else "PayPal"} opens with the amount filled in. You check it and send it there."
                },
            )
        }
        if (others.isNotEmpty()) {
            GroupTitle(if (mine.isEmpty()) "To settle" else "Still to settle")
            RowGroup(others, 102.dp) { payment ->
                val from = friends.of(payment.from)
                val to = friends.of(payment.to)
                GroupRow(
                    money(payment.amountCents, trip.currency), notes = listOf("${from.name} pays ${if (to.isMe) "you" else to.name}"), start = { TwoFaces(from, to) },
                    end = {
                        if (to.isMe || me.role == "organizer") TextButton({ app.markPaid(trip, payment, me) }, Modifier.semantics { contentDescription = "Mark ${from.name} to ${to.name} as paid" }) {
                            Text("Mark paid", fontSize = 16.sp, fontWeight = FontWeight.SemiBold)
                        }
                    },
                )
            }
        }
        if (others.any { it.to == me.id } && !app.pay.worksFor(trip.currency)) RowGroup(listOf(Unit)) {
            GroupRow(
                if (rupees) "Add your UPI ID" else "Add your Venmo or PayPal", notes = listOf("So friends can pay you"),
                end = { Icon(Icons.AutoMirrored.Rounded.KeyboardArrowRight, null, tint = palette.muted) },
            ) { nav.navigate("account") }
        }
        if (trip.payments.isNotEmpty()) {
            GroupTitle("Paid")
            RowGroup(trip.payments.sortedByDescending { it.createdAt }) { payment ->
                val canUndo = me.role == "organizer" || me.id in listOf(payment.from, payment.to, payment.recordedBy)
                GroupRow(
                    money(payment.amountCents, trip.currency), notes = listOf("${friends.of(payment.from).name} to ${friends.of(payment.to).name.let { if (it == "You") "you" else it }}"),
                    end = { if (canUndo) TextButton({ app.undoPayment(trip, payment.id) }) { Text("Undo") } },
                )
            }
        }
    }
}

@Composable
private fun TwoFaces(from: Friend, to: Friend) = Row(Modifier.clearAndSetSemantics {}, Arrangement.spacedBy((-8).dp)) {
    Avatar(from, 40.dp, ring = palette.panel)
    Avatar(to, 40.dp, ring = palette.panel)
}

/** Something you owe, with the ways to pay it. UPI apps turn down links that pay a person, so a UPI ID is there to copy. */
@Composable
private fun Yours(app: AppViewModel, trip: Trip, payment: Settlement, friends: Map<String, Friend>, me: Member) {
    val context = LocalContext.current
    val to = friends.of(payment.to)
    val pay = trip.member(payment.to)?.pay ?: PayNames()
    val rupees = trip.currency == Money.Rupees.code
    val upi = pay.upi.takeIf { rupees }
    val venmo = if (rupees) null else pay.venmoLink(payment.amountCents, trip.name)
    val paypal = if (rupees) null else pay.paypalLink(payment.amountCents)
    val paid = { app.markPaid(trip, payment, me) }
    Panel {
        Column(Modifier.padding(start = 16.dp, end = 16.dp, top = 22.dp, bottom = 10.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            TwoFaces(friends.of(payment.from), to)
            Text("You pay ${to.name}", Modifier.padding(top = 10.dp), style = Body.copy(fontSize = 17.sp))
            Text(money(payment.amountCents, trip.currency), fontSize = 40.sp, lineHeight = 48.sp, fontWeight = FontWeight.Bold, letterSpacing = (-1).sp, textAlign = TextAlign.Center)
            Spacer(Modifier.height(14.dp))
            when {
                upi != null -> {
                    SelectionContainer { Text(upi, Modifier.padding(bottom = 10.dp).semantics { contentDescription = "UPI ID $upi" }, style = RowTitle) }
                    BigButton("Copy UPI ID", { if (copy(context, "UPI ID", upi)) app.notice = "UPI ID copied" }, icon = Icons.Rounded.ContentCopy)
                }
                // Venmo's own word logo in its own blue, as its guidelines ask
                venmo != null -> Surface({ openPage(context, venmo) }, Modifier.fillMaxWidth().height(54.dp).semantics { contentDescription = "Pay with Venmo" }, shape = CircleShape, color = Color(0xFF008CFF)) {
                    Box(contentAlignment = Alignment.Center) { Image(painterResource(R.drawable.logo_venmo), null, Modifier.width(88.dp)) }
                }
                paypal != null -> BigButton("Pay with PayPal", { openPage(context, paypal) }, icon = Icons.AutoMirrored.Rounded.OpenInNew)
                else -> BigButton("Mark paid", paid, Modifier.padding(bottom = 10.dp))
            }
            if (upi != null || venmo != null || paypal != null) Row {
                if (venmo != null && paypal != null) TextButton({ openPage(context, paypal) }, Modifier.weight(1f).heightIn(min = 48.dp)) { Text("Use PayPal", fontSize = 16.sp, fontWeight = FontWeight.SemiBold) }
                TextButton(paid, Modifier.weight(1f).heightIn(min = 48.dp)) { Text("Mark paid", fontSize = 16.sp, fontWeight = FontWeight.SemiBold) }
            }
        }
    }
}
