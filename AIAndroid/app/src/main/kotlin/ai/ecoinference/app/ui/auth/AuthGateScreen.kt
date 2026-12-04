package ai.ecoinference.app.ui.auth

import androidx.compose.runtime.*
import ai.ecoinference.app.AppState
import ai.ecoinference.app.services.AuthService
import ai.ecoinference.app.services.UserProfileService
import ai.ecoinference.app.ui.RootScreen

@Composable
fun AuthGateScreen(appState: AppState) {
    val currentUser by AuthService.currentUserFlow.collectAsState()
    val localOnly   by AuthService.localOnly.collectAsState()

    LaunchedEffect(currentUser?.uid) {
        val uid = currentUser?.uid
        if (uid != null) {
            UserProfileService.startListening(uid)
        } else {
            UserProfileService.stopListening()
        }
    }

    // Main UI when signed in OR in local-only mode ("Continue without an
    // account"). Mirrors iOS AuthGateView.
    if (currentUser != null || localOnly) {
        RootScreen(appState)
    } else {
        SignInScreen()
    }
}
