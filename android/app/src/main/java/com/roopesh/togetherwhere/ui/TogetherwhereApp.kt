package com.roopesh.togetherwhere.ui

import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import androidx.navigation.NavBackStackEntry
import androidx.navigation.NavHostController
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.rememberNavController
import androidx.navigation.navArgument
import com.roopesh.togetherwhere.Access
import com.roopesh.togetherwhere.AppViewModel
import com.roopesh.togetherwhere.data.SearchKind
import com.roopesh.togetherwhere.data.Trip
import com.roopesh.togetherwhere.data.TripLink
import com.roopesh.togetherwhere.shown
import kotlinx.coroutines.delay

@Composable
fun TogetherwhereApp(app: AppViewModel) {
    Box(Modifier.fillMaxSize().background(palette.land)) {
        when (app.access) {
            Access.Loading -> CircularProgressIndicator(Modifier.align(Alignment.Center))
            Access.SignedOut -> Welcome(app)
            Access.SignedIn -> {
                PhoneAgeCheck(app)
                if (app.needsAge || app.phoneSaysUnder != null) AgeScreen(app) else if (app.needsName) NameScreen(app) else Screens(app)
            }
        }
        Notice(app)
    }
}

@Composable
private fun Screens(app: AppViewModel) {
    val nav = rememberNavController()
    LaunchedEffect(app.pendingCode) {
        if (app.pendingCode != null) nav.navigate("join") { launchSingleTop = true }
    }

    LaunchedEffect(app.pendingPage) {
        val link = app.pendingPage ?: return@LaunchedEffect
        app.pendingPage = null
        nav.popBackStack("trips", inclusive = false)
        if (link.trip == null) nav.navigate("create") else {
            nav.navigate("trip/${link.trip}")
            if (link.page != TripLink.TRIP) nav.navigate("${link.page}/${link.trip}")
        }
    }

    // For checking one screen at a time with the sample trip
    LaunchedEffect(app.demoScreen) {
        when (val screen = app.demoScreen) {
            null, "trips", "first", "name", "widget" -> Unit
            "create", "join", "account" -> nav.navigate(screen)
            "ready", "badword" -> nav.navigate("create")
            "look" -> nav.navigate("account")
            "people", "settle", "cost", "photos", "addphoto", "bookings", "packing" -> nav.navigate("$screen/demo")
            "suggest", "suggestideas", "suggested" -> nav.navigate("suggest/demo")
            "chatlink", "chatpaste", "chatadd" -> nav.navigate("chat/demo/WhatsApp")
            "nophotos" -> nav.navigate("photos/demo")
            "house" -> nav.navigate("bookings/demo")
            "booking" -> nav.navigate("booking/demo?booking=3")
            "pay", "payask", "paywait", "paydeclined", "rupees" -> nav.navigate("settle/demo")
            "remind" -> nav.navigate("dates/demo")
            "dateset" -> nav.navigate("dates/lake")
            "allset" -> nav.navigate("trip/lake")
            "picked" -> nav.navigate("place/lake")
            "square" -> nav.navigate("costs/lake")
            "ideas", "idea" -> nav.navigate("things/lake")
            "dates", "place", "things", "costs" -> nav.navigate("$screen/demo")
            "vote", "paused", "pick" -> nav.navigate("place/demo")
            "answer", "consent", "group", "searching", "matches" ->
                nav.navigate("match/demo/${SearchKind.Places}/${MatchStep.entries.first { it.name.equals(screen, ignoreCase = true) }}")
            else -> nav.navigate("trip/demo")
        }
    }

    NavHost(nav, startDestination = "trips") {
        composable("trips") { TripsScreen(app, nav) }
        composable("account") { AccountScreen(app, nav) }
        composable("join") { JoinScreen(app, nav) }
        composable("create") { TripFormScreen(app, nav, null) }
        composable("edit/{id}") { WithTrip(app, nav, it) { trip -> TripFormScreen(app, nav, trip) } }
        composable("trip/{id}") { WithTrip(app, nav, it) { trip -> TripScreen(app, nav, trip) } }
        composable("dates/{id}") { WithTrip(app, nav, it) { trip -> DatesScreen(app, nav, trip) } }
        composable("place/{id}") { WithTrip(app, nav, it) { trip -> PlaceScreen(app, nav, trip) } }
        composable("things/{id}") { WithTrip(app, nav, it) { trip -> ThingsScreen(app, nav, trip) } }
        composable("costs/{id}") { WithTrip(app, nav, it) { trip -> CostsScreen(app, nav, trip) } }
        composable("people/{id}") { WithTrip(app, nav, it) { trip -> PeopleScreen(app, nav, trip) } }
        composable("suggest/{id}") { WithTrip(app, nav, it) { trip -> SuggestScreen(app, nav, trip) } }
        composable("match/{id}/{kind}/{step}?search={search}", listOf(navArgument("search") { nullable = true })) { entry ->
            val kind = SearchKind.valueOf(entry.arguments?.getString("kind").orEmpty())
            val step = MatchStep.valueOf(entry.arguments?.getString("step").orEmpty())
            WithTrip(app, nav, entry) { trip -> MatchScreen(app, nav, trip, kind, step, entry.arguments?.getString("search")) }
        }
        composable("cost/{id}") { WithTrip(app, nav, it) { trip -> AddCostScreen(app, nav, trip) } }
        composable("chat/{id}/{app}") { entry -> WithTrip(app, nav, entry) { trip -> ChatLinkScreen(app, nav, trip, entry.arguments?.getString("app").orEmpty()) } }
        composable("photos/{id}") { WithTrip(app, nav, it) { trip -> PhotosScreen(app, nav, trip) } }
        composable("addphoto/{id}") { WithTrip(app, nav, it) { trip -> AddPhotosScreen(app, nav, trip) } }
        composable("bookings/{id}") { WithTrip(app, nav, it) { trip -> BookingsScreen(app, nav, trip) } }
        composable("booking/{id}?booking={booking}", listOf(navArgument("booking") { nullable = true })) { entry ->
            WithTrip(app, nav, entry) { trip -> BookingScreen(app, nav, trip, entry.arguments?.getString("booking")) }
        }
        composable("packing/{id}") { WithTrip(app, nav, it) { trip -> PackingScreen(app, nav, trip) } }
        composable("settle/{id}") { WithTrip(app, nav, it) { trip -> SettleScreen(app, nav, trip) } }
    }
}

/** Shows a screen about one trip and keeps it up to date while it's open. Goes back if the trip is gone. */
@Composable
private fun WithTrip(app: AppViewModel, nav: NavHostController, entry: NavBackStackEntry, content: @Composable (Trip) -> Unit) {
    val id = entry.arguments?.getString("id").orEmpty()
    KeepFresh(app, id)
    val trip = app.trip(id)
    if (trip != null) {
        content(trip)
    } else if (app.trips != null) {
        LaunchedEffect(Unit) { nav.popBackStack("trips", inclusive = false) }
    } else {
        Loading(app)
    }
}

/** Reloads when the screen appears and every 15 seconds while the person is looking at it. */
@Composable
fun KeepFresh(app: AppViewModel, tripId: String? = null) {
    val owner = LocalLifecycleOwner.current
    LaunchedEffect(tripId, owner) {
        owner.repeatOnLifecycle(Lifecycle.State.RESUMED) {
            while (true) {
                app.refresh(tripId)
                delay(15_000)
            }
        }
    }
}

@Composable
fun Loading(app: AppViewModel) {
    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        if (app.loadFailed) SmallButton("Couldn't load your trips. Try again", app::retry) else CircularProgressIndicator()
    }
}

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
