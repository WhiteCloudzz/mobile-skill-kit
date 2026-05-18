---
name: android-deeplink
description: Implement Android deep links and App Links. Intent filter definitions,
             AndroidManifest, NavDeepLink, incoming link handling, dynamic links (Firebase),
             pending link queue, scheme and host management.
             Use when adding a new deep link or designing link routing.
argument-hint: "[which screen or flow the deep link is for: circles, prayer, settings, etc.]"
---

# Android Deep Link Reference

## CORE PRINCIPLES

1. **Prefer App Links (https://)** — keep scheme links (nurever://) as fallback only
2. **Define NavDeepLink in NavGraph** — no separate routing code needed
3. **Pending link queue** — save the link if the user is not logged in, process it after login
4. **assetlinks.json must be on the domain** — required for App Links verification
5. **Handle onNewIntent** — links received while the app is open pass through here

---

## MANIFEST DEFINITIONS

```xml
<!-- AndroidManifest.xml -->
<activity
    android:name=".ui.MainActivity"
    android:launchMode="singleTop"
    android:exported="true">

    <!-- Launcher -->
    <intent-filter>
        <action android:name="android.intent.action.MAIN" />
        <category android:name="android.intent.category.LAUNCHER" />
    </intent-filter>

    <!-- App Links — https:// (verified) -->
    <intent-filter android:autoVerify="true">
        <action android:name="android.intent.action.VIEW" />
        <category android:name="android.intent.category.DEFAULT" />
        <category android:name="android.intent.category.BROWSABLE" />
        <data
            android:scheme="https"
            android:host="nurever.app" />
    </intent-filter>

    <!-- URL Scheme — nurever:// (fallback) -->
    <intent-filter>
        <action android:name="android.intent.action.VIEW" />
        <category android:name="android.intent.category.DEFAULT" />
        <category android:name="android.intent.category.BROWSABLE" />
        <data
            android:scheme="nurever"
            android:host="*" />
    </intent-filter>
</activity>
```

---

## ASSETLINKS.JSON

```json
// https://nurever.app/.well-known/assetlinks.json
[{
    "relation": ["delegate_permission/common.handle_all_urls"],
    "target": {
        "namespace": "android_app",
        "package_name": "com.nurever.app",
        "sha256_cert_fingerprints": ["YOUR:CERT:FINGERPRINT:HERE"]
    }
}]
```

Getting the SHA256 fingerprint:
```bash
keytool -list -v -keystore release.keystore -alias nurever | grep SHA256
```

---

## DEEP LINK IN NAV GRAPH

```xml
<!-- res/navigation/nav_graph.xml -->
<fragment
    android:id="@+id/prayerTimesFragment"
    android:name="com.nurever.app.ui.prayer.PrayerTimesFragment">

    <!-- App Link -->
    <deepLink
        app:uri="https://nurever.app/prayer-times"
        app:action="android.intent.action.VIEW" />

    <!-- URL Scheme -->
    <deepLink
        app:uri="nurever://prayer-times"
        app:action="android.intent.action.VIEW" />
</fragment>

<fragment
    android:id="@+id/circleDetailFragment"
    android:name="com.nurever.app.ui.circles.CircleDetailFragment">
    <argument
        android:name="circleId"
        app:argType="string" />

    <deepLink
        app:uri="https://nurever.app/circles/{circleId}"
        app:action="android.intent.action.VIEW" />
    <deepLink
        app:uri="nurever://circles/{circleId}"
        app:action="android.intent.action.VIEW" />
</fragment>

<fragment
    android:id="@+id/settingsFragment"
    android:name="com.nurever.app.ui.settings.SettingsFragment">
    <deepLink
        app:uri="https://nurever.app/settings"
        app:action="android.intent.action.VIEW" />
    <deepLink
        app:uri="nurever://settings"
        app:action="android.intent.action.VIEW" />
</fragment>
```

---

## HANDLING IN MAINACTIVITY

```kotlin
@AndroidEntryPoint
class MainActivity : AppCompatActivity() {

    private lateinit var navController: NavController

    @Inject lateinit var deepLinkHandler: DeepLinkHandler

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(binding.root)

        val navHostFragment = supportFragmentManager
            .findFragmentById(R.id.nav_host_fragment) as NavHostFragment
        navController = navHostFragment.navController

        // First launch — handle the intent
        intent?.let { handleIntent(it) }
    }

    override fun onNewIntent(intent: Intent?) {
        super.onNewIntent(intent)
        setIntent(intent)
        intent?.let { handleIntent(it) }
    }

    private fun handleIntent(intent: Intent) {
        // NavController automatic deep link handling (definitions in NavGraph)
        navController.handleDeepLink(intent)

        // Custom link handling (optional — if NavGraph cannot handle it)
        val uri = intent.data ?: return
        val deepLink = deepLinkHandler.handle(uri) ?: return
        navigateToDeepLink(deepLink)
    }

    private fun navigateToDeepLink(deepLink: DeepLink) {
        when (deepLink) {
            DeepLink.PrayerTimes ->
                navController.navigate(R.id.prayerTimesFragment)
            is DeepLink.CircleDetail -> {
                val action = MainGraphDirections.actionGlobalCircleDetail(deepLink.circleId)
                navController.navigate(action)
            }
            DeepLink.Settings ->
                navController.navigate(R.id.settingsFragment)
        }
    }
}
```

---

## DEEP LINK HANDLER

```kotlin
// data/deeplink/DeepLinkHandler.kt
@Singleton
class DeepLinkHandler @Inject constructor(
    private val userRepository: UserRepository
) {
    private val _pendingDeepLink = MutableStateFlow<DeepLink?>(null)
    val pendingDeepLink: StateFlow<DeepLink?> = _pendingDeepLink.asStateFlow()

    fun handle(uri: Uri): DeepLink? {
        val deepLink = parse(uri) ?: return null

        return if (userRepository.isLoggedIn) {
            deepLink
        } else {
            // Not logged in — save the link
            _pendingDeepLink.value = deepLink
            null
        }
    }

    fun consumePendingDeepLink(): DeepLink? {
        val link = _pendingDeepLink.value
        _pendingDeepLink.value = null
        return link
    }

    private val idPattern = Regex("[a-zA-Z0-9_-]{1,50}")

    private fun parse(uri: Uri): DeepLink? {
        val host = uri.host ?: return null
        val path = uri.pathSegments

        return when {
            // nurever://circles/abc123 → host="circles", path=["abc123"]
            host == "circles" && path.isNotEmpty() -> {
                val circleId = path[0].takeIf { idPattern.matches(it) } ?: return null
                DeepLink.CircleDetail(circleId)
            }
            // https://nurever.app/circles/abc123 → host="nurever.app", path=["circles","abc123"]
            path.firstOrNull() == "circles" && path.size >= 2 -> {
                val circleId = path[1].takeIf { idPattern.matches(it) } ?: return null
                DeepLink.CircleDetail(circleId)
            }
            host == "prayer-times" || path.firstOrNull() == "prayer-times" ->
                DeepLink.PrayerTimes
            host == "settings" || path.firstOrNull() == "settings" ->
                DeepLink.Settings
            else -> null
        }
    }
}

sealed class DeepLink {
    object PrayerTimes : DeepLink()
    data class CircleDetail(val circleId: String) : DeepLink()
    object Settings : DeepLink()
}
```

---

## PENDING LINK AFTER LOGIN

```kotlin
// AuthViewModel or SplashViewModel
@HiltViewModel
class SplashViewModel @Inject constructor(
    private val userRepository: UserRepository,
    private val deepLinkHandler: DeepLinkHandler
) : ViewModel() {

    private val _events = MutableSharedFlow<SplashEvent>()
    val events: SharedFlow<SplashEvent> = _events.asSharedFlow()

    fun onAuthComplete() {
        viewModelScope.launch {
            val pendingLink = deepLinkHandler.consumePendingDeepLink()
            if (pendingLink != null) {
                _events.emit(SplashEvent.NavigateToDeepLink(pendingLink))
            } else {
                _events.emit(SplashEvent.NavigateToMain)
            }
        }
    }
}

sealed class SplashEvent {
    object NavigateToMain : SplashEvent()
    data class NavigateToDeepLink(val deepLink: DeepLink) : SplashEvent()
}

// In Fragment
viewLifecycleOwner.lifecycleScope.launch {
    repeatOnLifecycle(Lifecycle.State.STARTED) {
        viewModel.events.collect { event ->
            when (event) {
                SplashEvent.NavigateToMain ->
                    navController.navigate(R.id.action_splash_to_main)
                is SplashEvent.NavigateToDeepLink ->
                    navigateToDeepLink(event.deepLink)
            }
        }
    }
}

private fun navigateToDeepLink(deepLink: DeepLink) {
    when (deepLink) {
        DeepLink.PrayerTimes ->
            navController.navigate(R.id.prayerTimesFragment)
        is DeepLink.CircleDetail -> {
            val action = MainGraphDirections.actionGlobalCircleDetail(deepLink.circleId)
            navController.navigate(action)
        }
        DeepLink.Settings ->
            navController.navigate(R.id.settingsFragment)
    }
}
```

---

## DEEP LINK IN NAVIGATION COMPOSE

```kotlin
// Define deep link in NavHost
composable(
    route = Screen.CircleDetail.route,
    arguments = listOf(navArgument("circleId") { type = NavType.StringType }),
    deepLinks = listOf(
        navDeepLink { uriPattern = "https://nurever.app/circles/{circleId}" },
        navDeepLink { uriPattern = "nurever://circles/{circleId}" }
    )
) { backStackEntry ->
    CircleDetailScreen(
        circleId = backStackEntry.arguments?.getString("circleId") ?: "",
        onBack   = { navController.popBackStack() }
    )
}

// Activity — with Compose NavHost
class MainActivity : AppCompatActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent {
            NureverTheme {
                val navController = rememberNavController()
                // NavHost automatically handles the deep link from the intent
                NureverNavHost(navController = navController)
            }
        }
    }
}
```

---

## FIREBASE DYNAMIC LINK (Optional)

```kotlin
// Firebase Dynamic Links — resolve first, then handle
class MainActivity : AppCompatActivity() {

    private fun handleFirebaseDynamicLink(intent: Intent) {
        FirebaseDynamicLinks.getInstance()
            .getDynamicLink(intent)
            .addOnSuccessListener { pendingDynamicLinkData ->
                val deepLink = pendingDynamicLinkData?.link ?: return@addOnSuccessListener
                deepLinkHandler.handle(deepLink)
            }
    }
}
```

---

## DEEP LINK TESTING

```bash
# Test with ADB
adb shell am start -W -a android.intent.action.VIEW \
    -d "nurever://circles/abc123" com.nurever.app

adb shell am start -W -a android.intent.action.VIEW \
    -d "https://nurever.app/circles/abc123" com.nurever.app

# Verify App Links
adb shell pm get-app-links com.nurever.app
```

---

## LINK GENERATION / SHARING

```kotlin
// Generate shareable deep links for your app content
object DeepLinkBuilder {

    private const val BASE_URL = "https://app.nurever.com"
    private const val SCHEME = "nurever"

    // Build universal link (https — works even without app installed)
    fun circleShareLink(circleId: String): Uri {
        return Uri.parse("$BASE_URL/circles/$circleId")
    }

    // Build URI scheme link (opens app directly if installed)
    fun circleDeepLink(circleId: String): Uri {
        return Uri.Builder()
            .scheme(SCHEME)
            .authority("circles")
            .appendPath(circleId)
            .build()
    }

    // Build with query parameters
    fun inviteLink(circleId: String, inviteCode: String): Uri {
        return Uri.parse("$BASE_URL/circles/$circleId")
            .buildUpon()
            .appendQueryParameter("invite", inviteCode)
            .appendQueryParameter("ref", "share")
            .build()
    }
}

// Share sheet integration
class CircleDetailFragment : Fragment() {

    private fun shareCircle(circle: Circle) {
        val shareLink = DeepLinkBuilder.circleShareLink(circle.id)

        val shareIntent = Intent(Intent.ACTION_SEND).apply {
            type = "text/plain"
            putExtra(Intent.EXTRA_SUBJECT, "Join my circle: ${circle.name}")
            putExtra(
                Intent.EXTRA_TEXT,
                "Join \"${circle.name}\" on Nurever:\n$shareLink"
            )
        }

        startActivity(Intent.createChooser(shareIntent, "Share circle via"))
    }
}

// Dynamic short link generation via Firebase Dynamic Links (optional)
class DynamicLinkGenerator @Inject constructor() {

    suspend fun generateShortLink(circleId: String): String {
        val longLink = "https://nurever.page.link?" +
            "link=${Uri.encode("https://app.nurever.com/circles/$circleId")}" +
            "&apn=com.nurever.app" +
            "&afl=https://app.nurever.com/circles/$circleId"  // fallback for non-Android

        return try {
            val result = Firebase.dynamicLinks.shortLinkAsync {
                longDynamicLink = Uri.parse(longLink)
            }.await()
            result.shortLink.toString()
        } catch (e: Exception) {
            // Fallback to long link if Dynamic Links service unavailable
            "https://app.nurever.com/circles/$circleId"
        }
    }
}
```

---

## ANTI-PATTERN LIST

```kotlin
// ❌ Hardcode deep link routing in Activity
if (intent.data?.host == "circles") {
    startActivity(Intent(this, CircleDetailActivity::class.java))
}
// → Use <deepLink> definitions in NavGraph + navController.handleDeepLink

// ❌ Use only scheme links instead of App Links
// → https:// scheme shows no chooser and is secure
// → keep nurever:// only as fallback

// ❌ Save pending link in SharedPreferences
// → In-memory StateFlow — valid within the session

// ❌ Not overriding onNewIntent
// → Links received while the app is open go through onNewIntent; they are lost if not handled

// ❌ Try to navigate without NavController
startActivity(Intent(this, CircleDetailActivity::class.java))
// → Use NavGraph global action: navController.navigate(globalAction)
```

---

## TASK

$ARGUMENTS
