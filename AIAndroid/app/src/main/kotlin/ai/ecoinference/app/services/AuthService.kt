package ai.ecoinference.app.services

import android.content.Context
import android.content.SharedPreferences
import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.auth.FirebaseUser
import kotlinx.coroutines.channels.awaitClose
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.callbackFlow
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.tasks.await

object AuthService {

    private val auth = FirebaseAuth.getInstance()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    val currentUserFlow: StateFlow<FirebaseUser?> = callbackFlow {
        trySend(auth.currentUser)
        val listener = FirebaseAuth.AuthStateListener { trySend(it.currentUser) }
        auth.addAuthStateListener(listener)
        awaitClose { auth.removeAuthStateListener(listener) }
    }.stateIn(scope, SharingStarted.Eagerly, auth.currentUser)

    private const val PREFS = "auth"
    private const val KEY_LOCAL_ONLY = "localOnly"
    private var prefs: SharedPreferences? = null

    private val _localOnly = MutableStateFlow(false)

    /**
     * The user chose "Continue without an account" — everything on-device
     * (chat, model downloads, routing, Gemini with their own key) works without
     * signing in; only the profile needs an account. Persisted so the app opens
     * straight to the main UI next launch. Mirrors iOS AuthService.localOnly.
     */
    val localOnly: StateFlow<Boolean> = _localOnly.asStateFlow()

    /** Call once from Application.onCreate, before any UI reads [localOnly]. */
    fun init(context: Context) {
        val p = context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        prefs = p
        _localOnly.value = p.getBoolean(KEY_LOCAL_ONLY, false)
    }

    fun continueWithoutAccount() = setLocalOnly(true)

    /** Leaves local-only mode and returns to the sign-in screen. */
    fun showSignIn() = setLocalOnly(false)

    private fun setLocalOnly(value: Boolean) {
        _localOnly.value = value
        prefs?.edit()?.putBoolean(KEY_LOCAL_ONLY, value)?.apply()
    }

    val currentUser: FirebaseUser? get() = auth.currentUser
    val uid: String?   get() = currentUser?.uid
    val email: String? get() = currentUser?.email

    suspend fun signIn(email: String, password: String) {
        auth.signInWithEmailAndPassword(email, password).await()
        setLocalOnly(false)
    }

    suspend fun createAccount(email: String, password: String): FirebaseUser {
        val result = auth.createUserWithEmailAndPassword(email, password).await()
        setLocalOnly(false)
        return result.user!!
    }

    /** Signing out returns to the sign-in screen, which still offers
     *  "Continue without an account". */
    fun signOut() {
        auth.signOut()
        setLocalOnly(false)
    }

    suspend fun sendPasswordReset(email: String) {
        auth.sendPasswordResetEmail(email).await()
    }

    suspend fun deleteAccount() {
        auth.currentUser?.delete()?.await()
    }
}
