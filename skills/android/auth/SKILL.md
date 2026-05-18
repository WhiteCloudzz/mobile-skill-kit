---
name: android-auth
description: Set up and implement Android authentication system. Google Sign-In
             (Credential Manager API), Firebase Auth integration, AuthRepository
             architecture, user session management (StateFlow), token management,
             sign-in/sign-out flow, Hilt integration.
             Use when adding a new auth method, designing session flow, or writing
             token management.
argument-hint: "[what to do: Google sign-in, session state, sign out, token, etc.]"
---

# Android Authentication Reference

## CORE PRINCIPLES

1. **Use Credential Manager API** — old `GoogleSignInClient` is deprecated; new method is more secure
2. **Reactively track Firebase session** — `addAuthStateListener` → `StateFlow<AuthUser?>`
3. **Token in EncryptedSharedPreferences, not Keychain** — Firebase manages its own token automatically
4. **Auth state from a single point** — `AuthRepository.currentUser: StateFlow<AuthUser?>` flows to all layers
5. **Errors are never silently swallowed** — every auth error is propagated up with `AuthError`

---

## SETUP

### Dependencies

```kotlin
// build.gradle.kts (app)
dependencies {
    // Firebase Auth
    implementation(platform("com.google.firebase:firebase-bom:32.7.0"))
    implementation("com.google.firebase:firebase-auth-ktx")

    // Credential Manager (Google Sign-In)
    implementation("androidx.credentials:credentials:1.2.2")
    implementation("androidx.credentials:credentials-play-services-auth:1.2.2")
    implementation("com.google.android.libraries.identity.googleid:googleid:1.1.1")
}
```

### google-services.json

```
Add google-services.json to app/ folder (Firebase Console → Android app → Config file)
build.gradle.kts (project): id("com.google.gms.google-services") version "4.4.0" apply false
build.gradle.kts (app):     id("com.google.gms.google-services")
```

---

## SECTION 1 — DATA MODEL

```kotlin
// domain/auth/AuthUser.kt
data class AuthUser(
    val id: String,
    val email: String?,
    val displayName: String?,
    val photoUrl: String?,
    val provider: AuthProvider
)

enum class AuthProvider(val providerId: String) {
    GOOGLE("google.com")
}

// domain/auth/AuthError.kt
sealed class AuthError : Exception() {
    object Cancelled          : AuthError()
    object NoCredential       : AuthError()
    object InvalidToken       : AuthError()
    data class FirebaseError(val cause: Exception) : AuthError()
    object Unknown            : AuthError()
}
```

---

## SECTION 2 — AUTH REPOSITORY

```kotlin
// domain/auth/AuthRepository.kt
interface AuthRepository {
    val currentUser: StateFlow<AuthUser?>
    val isLoggedIn: Boolean
    suspend fun signInWithGoogle(activity: Activity): Result<AuthUser>
    suspend fun signOut(): Result<Unit>
    suspend fun deleteAccount(): Result<Unit>
}
```

---

## SECTION 3 — FIREBASE AUTH REPOSITORY

```kotlin
// data/auth/FirebaseAuthRepository.kt
@Singleton
class FirebaseAuthRepository @Inject constructor(
    @ApplicationContext private val context: Context,
    private val auth: FirebaseAuth
) : AuthRepository {

    private val _currentUser = MutableStateFlow<AuthUser?>(auth.currentUser?.toAuthUser())
    override val currentUser: StateFlow<AuthUser?> = _currentUser.asStateFlow()

    override val isLoggedIn: Boolean
        get() = auth.currentUser != null

    private val authStateListener = FirebaseAuth.AuthStateListener { firebaseAuth ->
        _currentUser.value = firebaseAuth.currentUser?.toAuthUser()
    }

    init {
        auth.addAuthStateListener(authStateListener)
    }

    // MARK: — Google Sign-In (Credential Manager)

    override suspend fun signInWithGoogle(activity: Activity): Result<AuthUser> {
        return try {
            val webClientId = context.getString(R.string.default_web_client_id)

            val googleIdOption = GetGoogleIdOption.Builder()
                .setFilterByAuthorizedAccounts(false)  // show all accounts
                .setServerClientId(webClientId)
                .setAutoSelectEnabled(false)
                .build()

            val request = GetCredentialRequest.Builder()
                .addCredentialOption(googleIdOption)
                .build()

            val credentialManager = CredentialManager.create(context)
            val response = credentialManager.getCredential(
                request  = request,
                context  = activity
            )

            val googleIdToken = GoogleIdTokenCredential
                .createFrom(response.credential.data)
                .idToken

            val firebaseCredential = GoogleAuthProvider.getCredential(googleIdToken, null)
            val authResult = auth.signInWithCredential(firebaseCredential).await()

            val user = authResult.user?.toAuthUser(AuthProvider.GOOGLE)
                ?: return Result.failure(AuthError.InvalidToken)

            Result.success(user)

        } catch (e: GetCredentialCancellationException) {
            Result.failure(AuthError.Cancelled)
        } catch (e: NoCredentialException) {
            Result.failure(AuthError.NoCredential)
        } catch (e: GetCredentialException) {
            Result.failure(AuthError.FirebaseError(e))
        } catch (e: FirebaseAuthException) {
            Result.failure(AuthError.FirebaseError(e))
        } catch (e: Exception) {
            Result.failure(AuthError.Unknown)
        }
    }

    // MARK: — Sign Out

    override suspend fun signOut(): Result<Unit> {
        return try {
            // Credential Manager sign out — reset previous selection
            val credentialManager = CredentialManager.create(context)
            credentialManager.clearCredentialState(ClearCredentialStateRequest())

            auth.signOut()
            Result.success(Unit)
        } catch (e: Exception) {
            Result.failure(AuthError.FirebaseError(e as? Exception ?: RuntimeException(e)))
        }
    }

    // MARK: — Delete Account

    override suspend fun deleteAccount(): Result<Unit> {
        return try {
            auth.currentUser?.delete()?.await()
            Result.success(Unit)
        } catch (e: FirebaseAuthException) {
            Result.failure(AuthError.FirebaseError(e))
        } catch (e: Exception) {
            Result.failure(AuthError.Unknown)
        }
    }
}

// FirebaseUser → AuthUser conversion
private fun FirebaseUser.toAuthUser(provider: AuthProvider? = null): AuthUser {
    val resolvedProvider = provider
        ?: providerData.firstOrNull()?.providerId
            ?.let { id -> AuthProvider.entries.find { it.providerId == id } }
        ?: AuthProvider.GOOGLE

    return AuthUser(
        id          = uid,
        email       = email,
        displayName = displayName,
        photoUrl    = photoUrl?.toString(),
        provider    = resolvedProvider
    )
}
```

---

## SECTION 4 — HILT MODULE

```kotlin
// di/AuthModule.kt
@Module
@InstallIn(SingletonComponent::class)
object AuthModule {

    @Provides
    @Singleton
    fun provideFirebaseAuth(): FirebaseAuth = Firebase.auth

    @Provides
    @Singleton
    fun provideAuthRepository(
        @ApplicationContext context: Context,
        auth: FirebaseAuth
    ): AuthRepository = FirebaseAuthRepository(context, auth)
}
```

---

## SECTION 5 — VIEWMODEL

```kotlin
// ui/auth/LoginViewModel.kt
@HiltViewModel
class LoginViewModel @Inject constructor(
    private val authRepository: AuthRepository
) : ViewModel() {

    private val _uiState = MutableStateFlow<LoginUiState>(LoginUiState.Idle)
    val uiState: StateFlow<LoginUiState> = _uiState.asStateFlow()

    private val _events = MutableSharedFlow<LoginEvent>()
    val events: SharedFlow<LoginEvent> = _events.asSharedFlow()

    fun onGoogleSignIn(activity: Activity) {
        viewModelScope.launch {
            _uiState.value = LoginUiState.Loading
            authRepository.signInWithGoogle(activity)
                .onSuccess {
                    _uiState.value = LoginUiState.Idle
                    _events.emit(LoginEvent.NavigateToMain)
                }
                .onFailure { error ->
                    _uiState.value = LoginUiState.Idle
                    when (error) {
                        AuthError.Cancelled -> { /* pass silently */ }
                        AuthError.NoCredential ->
                            _events.emit(LoginEvent.ShowError("Google account not found."))
                        else ->
                            _events.emit(LoginEvent.ShowError(
                                error.message ?: "Sign in failed."
                            ))
                    }
                }
        }
    }

    fun onSignOut() {
        viewModelScope.launch {
            authRepository.signOut()
        }
    }
}

sealed class LoginUiState {
    object Idle    : LoginUiState()
    object Loading : LoginUiState()
}

sealed class LoginEvent {
    object NavigateToMain : LoginEvent()
    data class ShowError(val message: String) : LoginEvent()
}
```

---

## SECTION 6 — LOGIN SCREEN (Compose)

```kotlin
// ui/auth/LoginScreen.kt
@Composable
fun LoginScreen(
    onNavigateToMain: () -> Unit,
    viewModel: LoginViewModel = hiltViewModel()
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val snackbarHostState = remember { SnackbarHostState() }
    val context = LocalContext.current

    LaunchedEffect(Unit) {
        viewModel.events.collect { event ->
            when (event) {
                LoginEvent.NavigateToMain    -> onNavigateToMain()
                is LoginEvent.ShowError      -> snackbarHostState.showSnackbar(event.message)
            }
        }
    }

    Scaffold(snackbarHost = { SnackbarHost(snackbarHostState) }) { padding ->
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier.fillMaxSize().padding(padding)
        ) {
            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.Center,
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 24.dp)
            ) {
                // Logo
                Image(
                    painter = painterResource(R.drawable.ic_nurever_logo),
                    contentDescription = null,
                    modifier = Modifier.size(80.dp)
                )

                Spacer(Modifier.height(48.dp))

                // Google Sign-In button
                GoogleSignInButton(
                    onClick = { viewModel.onGoogleSignIn(context as Activity) },
                    isLoading = uiState is LoginUiState.Loading
                )
            }

            // Loading overlay
            if (uiState is LoginUiState.Loading) {
                CircularProgressIndicator(
                    modifier = Modifier
                        .align(Alignment.Center)
                        .size(48.dp)
                )
            }
        }
    }
}

@Composable
fun GoogleSignInButton(
    onClick: () -> Unit,
    isLoading: Boolean,
    modifier: Modifier = Modifier
) {
    OutlinedButton(
        onClick   = onClick,
        enabled   = !isLoading,
        shape     = RoundedCornerShape(12.dp),
        border    = BorderStroke(1.dp, MaterialTheme.colorScheme.outline),
        modifier  = modifier.fillMaxWidth().height(54.dp)
    ) {
        if (isLoading) {
            CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp)
        } else {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.Center
            ) {
                Image(
                    painter = painterResource(R.drawable.ic_google_logo),
                    contentDescription = null,
                    modifier = Modifier.size(20.dp)
                )
                Spacer(Modifier.width(8.dp))
                Text(
                    stringResource(R.string.auth_sign_in_google),
                    style = MaterialTheme.typography.labelLarge,
                    color = MaterialTheme.colorScheme.onSurface
                )
            }
        }
    }
}
```

---

## SECTION 7 — SESSION FLOW (SplashViewModel)

```kotlin
// ui/splash/SplashViewModel.kt
@HiltViewModel
class SplashViewModel @Inject constructor(
    private val authRepository: AuthRepository,
    private val deepLinkHandler: DeepLinkHandler
) : ViewModel() {

    private val _events = MutableSharedFlow<SplashEvent>()
    val events: SharedFlow<SplashEvent> = _events.asSharedFlow()

    init {
        checkAuthState()
    }

    private fun checkAuthState() {
        viewModelScope.launch {
            // Short delay — for splash animation
            delay(800)

            if (authRepository.isLoggedIn) {
                val pendingLink = deepLinkHandler.consumePendingDeepLink()
                if (pendingLink != null) {
                    _events.emit(SplashEvent.NavigateToDeepLink(pendingLink))
                } else {
                    _events.emit(SplashEvent.NavigateToMain)
                }
            } else {
                _events.emit(SplashEvent.NavigateToLogin)
            }
        }
    }
}

sealed class SplashEvent {
    object NavigateToMain  : SplashEvent()
    object NavigateToLogin : SplashEvent()
    data class NavigateToDeepLink(val deepLink: DeepLink) : SplashEvent()
}

// In Fragment
viewLifecycleOwner.lifecycleScope.launch {
    repeatOnLifecycle(Lifecycle.State.STARTED) {
        viewModel.events.collect { event ->
            when (event) {
                SplashEvent.NavigateToMain  ->
                    navController.navigate(R.id.action_splash_to_main)
                SplashEvent.NavigateToLogin ->
                    navController.navigate(R.id.action_splash_to_login)
                is SplashEvent.NavigateToDeepLink ->
                    navigateToDeepLink(event.deepLink)
            }
        }
    }
}
```

---

## SECTION 8 — AUTH STATE-AWARE NAVIGATION

```kotlin
// MainActivity — redirect on auth state change
@AndroidEntryPoint
class MainActivity : AppCompatActivity() {

    @Inject lateinit var authRepository: AuthRepository

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // ...

        lifecycleScope.launch {
            repeatOnLifecycle(Lifecycle.State.STARTED) {
                authRepository.currentUser.collect { user ->
                    // Redirect to Login if session ended
                    if (user == null) {
                        navController.navigate(R.id.loginFragment) {
                            popUpTo(0) { inclusive = true }
                        }
                    }
                }
            }
        }
    }
}
```

---

## SECTION 9 — TEST

```kotlin
// test/fake/FakeAuthRepository.kt
class FakeAuthRepository : AuthRepository {

    private val _currentUser = MutableStateFlow<AuthUser?>(null)
    override val currentUser: StateFlow<AuthUser?> = _currentUser.asStateFlow()
    override val isLoggedIn: Boolean get() = _currentUser.value != null

    var signInResult: Result<AuthUser> = Result.success(AuthUser.fixture())
    var signOutResult: Result<Unit> = Result.success(Unit)

    fun setLoggedIn(user: AuthUser? = AuthUser.fixture()) {
        _currentUser.value = user
    }

    override suspend fun signInWithGoogle(activity: Activity) = signInResult
    override suspend fun signOut() = signOutResult.also { _currentUser.value = null }
    override suspend fun deleteAccount() = Result.success(Unit)
}

fun AuthUser.Companion.fixture() = AuthUser(
    id          = "test_user_id",
    email       = "test@nurever.app",
    displayName = "Test User",
    photoUrl    = null,
    provider    = AuthProvider.GOOGLE
)

// ViewModel Test
@ExtendWith(CoroutineTestExtension::class)
class LoginViewModelTest {

    private val fakeAuthRepository = FakeAuthRepository()
    private lateinit var sut: LoginViewModel

    @BeforeEach
    fun setup() {
        sut = LoginViewModel(fakeAuthRepository)
    }

    @Test
    fun `onGoogleSignIn on success emits NavigateToMain`() = runTest {
        sut.events.test {
            sut.onGoogleSignIn(mockk())
            assertThat(awaitItem()).isEqualTo(LoginEvent.NavigateToMain)
        }
    }

    @Test
    fun `onGoogleSignIn on cancelled does not emit error`() = runTest {
        fakeAuthRepository.signInResult = Result.failure(AuthError.Cancelled)

        sut.events.test {
            sut.onGoogleSignIn(mockk())
            expectNoEvents()
        }
    }

    @Test
    fun `onGoogleSignIn on error emits ShowError`() = runTest {
        fakeAuthRepository.signInResult = Result.failure(AuthError.Unknown)

        sut.events.test {
            sut.onGoogleSignIn(mockk())
            assertThat(awaitItem()).isInstanceOf(LoginEvent.ShowError::class.java)
        }
    }
}
```

---

## STRINGS

```xml
<!-- res/values/strings.xml -->
<string name="auth_sign_in_google">Google ile Giriş Yap</string>
<string name="auth_sign_out">Çıkış Yap</string>
<string name="auth_error_no_credential">Google hesabı bulunamadı. Cihazınıza bir Google hesabı ekleyin.</string>
<string name="auth_error_generic">Giriş başarısız. Lütfen tekrar deneyin.</string>

<!-- res/values/ids.xml — web client ID -->
<string name="default_web_client_id" translatable="false">YOUR_WEB_CLIENT_ID_FROM_FIREBASE_CONSOLE</string>
```

---

## SECTION 10 — CREDENTIAL MANAGER (Android 14+ / API 34+)

```kotlin
// Credential Manager — modern replacement for GoogleSignInClient (deprecated)
// Supports: Google Sign-In, Passkeys, Passwords — unified API

// build.gradle.kts
dependencies {
    implementation("androidx.credentials:credentials:1.3.0")
    implementation("androidx.credentials:credentials-play-services-auth:1.3.0")
    implementation("com.google.android.libraries.identity.googleid:googleid:1.1.1")
}

// GoogleSignInManager.kt
class GoogleSignInManager @Inject constructor(
    @ApplicationContext private val context: Context
) {
    private val credentialManager = CredentialManager.create(context)

    suspend fun signIn(activity: Activity): GoogleIdTokenCredential {
        val googleIdOption = GetGoogleIdOption.Builder()
            .setFilterByAuthorizedAccounts(false)
            .setServerClientId(BuildConfig.GOOGLE_CLIENT_ID)
            .setAutoSelectEnabled(true)  // auto-sign-in if single account
            .build()

        val request = GetCredentialRequest.Builder()
            .addCredentialOption(googleIdOption)
            .build()

        return try {
            val result = credentialManager.getCredential(
                request = request,
                context = activity
            )
            GoogleIdTokenCredential.createFrom(result.credential.data)
        } catch (e: GetCredentialCancellationException) {
            throw AuthException.UserCancelled
        } catch (e: NoCredentialException) {
            throw AuthException.NoAccountFound
        } catch (e: GetCredentialException) {
            throw AuthException.SignInFailed(e.message)
        }
    }

    suspend fun signOut() {
        credentialManager.clearCredentialState(ClearCredentialStateRequest())
    }
}

// ViewModel usage
class AuthViewModel @Inject constructor(
    private val googleSignInManager: GoogleSignInManager,
    private val firebaseAuth: FirebaseAuth
) : ViewModel() {

    private val _authState = MutableStateFlow<AuthState>(AuthState.Unauthenticated)
    val authState: StateFlow<AuthState> = _authState.asStateFlow()

    fun signInWithGoogle(activity: Activity) {
        viewModelScope.launch {
            _authState.value = AuthState.Loading
            try {
                val credential = googleSignInManager.signIn(activity)
                val firebaseCredential = GoogleAuthProvider.getCredential(
                    credential.idToken, null
                )
                firebaseAuth.signInWithCredential(firebaseCredential).await()
                _authState.value = AuthState.Authenticated(firebaseAuth.currentUser!!)
            } catch (e: AuthException) {
                _authState.value = AuthState.Error(e)
            }
        }
    }
}

// AuthException sealed class
sealed class AuthException(message: String? = null) : Exception(message) {
    object UserCancelled : AuthException("User cancelled sign-in")
    object NoAccountFound : AuthException("No Google account found on device")
    class SignInFailed(message: String?) : AuthException(message)
}
```

**Migration note — GoogleSignInClient → Credential Manager:**
```kotlin
// ❌ Deprecated (GoogleSignInClient)
val gso = GoogleSignInOptions.Builder(GoogleSignInOptions.DEFAULT_SIGN_IN)
    .requestIdToken(clientId)
    .build()
val client = GoogleSignIn.getClient(activity, gso)
val intent = client.signInIntent
startActivityForResult(intent, RC_SIGN_IN)

// ✅ Credential Manager (no startActivityForResult, no deprecated API)
val credential = googleSignInManager.signIn(activity)
```

---

## ANTI-PATTERN LIST

```kotlin
// ❌ Old GoogleSignInClient API
val googleSignInClient = GoogleSignIn.getClient(activity, options)  // ❌ deprecated
// → Use Credential Manager API

// ❌ Store Firebase token manually
sharedPrefs.putString("firebase_token", auth.currentUser?.getIdToken(false))  // ❌
// → Firebase manages its own token; use EncryptedSharedPreferences for extra data

// ❌ Hold Activity in ViewModel
class LoginViewModel(val activity: Activity)  // ❌ memory leak
// → Pass as signInWithGoogle(activity: Activity) parameter

// ❌ Read auth state once
if (auth.currentUser != null) showMain()  // ❌ misses changes
// → Reactively track with StateFlow

// ❌ Check isLoggedIn in UI directly with Auth.auth().currentUser
if (FirebaseAuth.getInstance().currentUser != null)  // ❌ repository bypass
// → authRepository.isLoggedIn or currentUser StateFlow

// ❌ Confuse NoCredentialException with AuthError.Cancelled
// → NoCredential: no Google account on device — inform the user
// → Cancelled: user closed the dialog — pass silently

// ❌ Call deleteAccount without reauthentication
// → Sensitive operation may require re-authentication with Google
```

---

## TASK

$ARGUMENTS
