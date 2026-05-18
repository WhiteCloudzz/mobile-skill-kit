---
name: android-analytics
description: Set up and use Android analytics and crash reporting. Firebase Analytics
             event design, event/property naming, AnalyticsService architecture,
             user property management, Crashlytics non-fatal error logging,
             structural logging with Timber. Use when adding new events, tracking
             crashes, or understanding user behavior.
argument-hint: "[what to track: event, crash, user property, etc.]"
---

# Analytics & Crash Reporting Reference

## CORE PRINCIPLES

1. **Analytics service behind an interface** — Firebase is not called directly; testable
2. **Event names snake_case, noun_verb** — `circle_created`, `prayer_viewed`
3. **Max 25 parameters per event, max 100 characters per parameter**
4. **No PII in events** — name, email, national ID do not go to Firebase
5. **Non-fatal crashes are logged** — report to Crashlytics even if user doesn't see it
6. **Timber for logging, Analytics for tracking** — the two are not mixed

---

## SECTION 1 — ANALYTICS SERVICE ARCHITECTURE

### Interface

```kotlin
interface AnalyticsService {
    fun log(event: AnalyticsEvent)
    fun set(property: UserProperty)
    fun setUserId(userId: String?)
}

// Multiple provider support — Firebase + other services can be added
// No @Inject constructor — provided by AnalyticsModule via Set → List conversion
class AnalyticsServiceImpl(
    private val providers: List<AnalyticsService>
) : AnalyticsService {

    override fun log(event: AnalyticsEvent) {
        providers.forEach { it.log(event) }
    }

    override fun set(property: UserProperty) {
        providers.forEach { it.set(property) }
    }

    override fun setUserId(userId: String?) {
        providers.forEach { it.setUserId(userId) }
    }
}
```

### Firebase Provider

```kotlin
class FirebaseAnalyticsProvider @Inject constructor(
    private val analytics: FirebaseAnalytics
) : AnalyticsService {

    override fun log(event: AnalyticsEvent) {
        analytics.logEvent(event.name, event.toBundle())
    }

    override fun set(property: UserProperty) {
        analytics.setUserProperty(property.key, property.value)
    }

    override fun setUserId(userId: String?) {
        analytics.setUserId(userId)
    }
}

fun AnalyticsEvent.toBundle(): Bundle = Bundle().apply {
    parameters?.forEach { (key, value) ->
        when (value) {
            is String  -> putString(key, value.take(100))  // Firebase max 100 characters
            is Int     -> putInt(key, value)
            is Long    -> putLong(key, value)
            is Double  -> putDouble(key, value)
            is Boolean -> putString(key, value.toString()) // Firebase does not accept boolean
            else       -> putString(key, value.toString().take(100))
        }
    }
}

// Test / Debug Mock
class MockAnalyticsService : AnalyticsService {
    val loggedEvents = mutableListOf<AnalyticsEvent>()
    val userProperties = mutableMapOf<String, String?>()

    override fun log(event: AnalyticsEvent)   { loggedEvents.add(event) }
    override fun set(property: UserProperty)  { userProperties[property.key] = property.value }
    override fun setUserId(userId: String?)   { }
}
```

### Hilt Module

```kotlin
// di/AnalyticsModule.kt
@Module
@InstallIn(SingletonComponent::class)
object AnalyticsModule {

    @Provides
    @Singleton
    fun provideFirebaseAnalytics(
        @ApplicationContext context: Context
    ): FirebaseAnalytics = Firebase.analytics

    @Provides
    @Singleton
    @IntoSet
    fun provideFirebaseAnalyticsService(
        analytics: FirebaseAnalytics
    ): AnalyticsService = FirebaseAnalyticsProvider(analytics)

    @Provides
    @Singleton
    fun provideAnalyticsService(
        providers: Set<@JvmSuppressWildcards AnalyticsService>
    ): AnalyticsService = AnalyticsServiceImpl(providers.toList())
}
```

---

## SECTION 2 — EVENT DESIGN

```kotlin
// domain/analytics/AnalyticsEvent.kt
sealed class AnalyticsEvent(
    val name: String,
    val parameters: Map<String, Any>? = null
) {
    // User
    class UserRegistered(method: String) : AnalyticsEvent(
        "user_registered", mapOf("method" to method)
    )
    class UserLoggedIn(method: String) : AnalyticsEvent(
        "user_logged_in", mapOf("method" to method)
    )
    object UserLoggedOut : AnalyticsEvent("user_logged_out")

    // Prayer Times
    class PrayerTimesViewed(city: String) : AnalyticsEvent(
        "prayer_times_viewed", mapOf("city" to city)
    )
    class PrayerNotificationSet(prayer: String, minutesBefore: Int) : AnalyticsEvent(
        "prayer_notification_set", mapOf("prayer" to prayer, "minutes_before" to minutesBefore)
    )
    class PrayerNotificationCancelled(prayer: String) : AnalyticsEvent(
        "prayer_notification_cancelled", mapOf("prayer" to prayer)
    )

    // Circles
    class CircleViewed(circleId: String, memberCount: Int) : AnalyticsEvent(
        "circle_viewed", mapOf("circle_id" to circleId, "member_count" to memberCount)
    )
    class CircleCreated(isPublic: Boolean) : AnalyticsEvent(
        "circle_created", mapOf("is_public" to isPublic.toString())
    )
    class CircleJoined(method: String) : AnalyticsEvent(
        "circle_joined", mapOf("method" to method)
    )
    class CircleLeft(circleId: String) : AnalyticsEvent(
        "circle_left", mapOf("circle_id" to circleId)
    )
    class CircleShared(method: String) : AnalyticsEvent(
        "circle_shared", mapOf("method" to method)
    )

    // Dhikr
    class DhikrSessionStarted(dhikrName: String, target: Int) : AnalyticsEvent(
        "dhikr_session_started", mapOf("dhikr_name" to dhikrName, "target" to target)
    )
    class DhikrSessionCompleted(dhikrName: String, count: Int, durationSeconds: Int) : AnalyticsEvent(
        "dhikr_session_completed", mapOf(
            "dhikr_name" to dhikrName,
            "count" to count,
            "duration_seconds" to durationSeconds
        )
    )

    // Premium
    class PaywallViewed(source: String) : AnalyticsEvent(
        "paywall_viewed", mapOf("source" to source)
    )
    class PaywallClosed(source: String) : AnalyticsEvent(
        "paywall_closed", mapOf("source" to source)
    )
    class PurchaseStarted(productId: String) : AnalyticsEvent(
        "purchase_started", mapOf("product_id" to productId)
    )
    class PurchaseCompleted(productId: String, price: Double, currency: String) : AnalyticsEvent(
        "purchase_completed", mapOf(
            "product_id" to productId,
            "price" to price,
            "currency" to currency
        )
    )
    class PurchaseFailed(productId: String, reason: String) : AnalyticsEvent(
        "purchase_failed", mapOf("product_id" to productId, "reason" to reason)
    )
    object PurchaseRestored : AnalyticsEvent("purchase_restored")

    // Error
    class ErrorOccurred(code: String, screen: String) : AnalyticsEvent(
        "error_occurred", mapOf("error_code" to code, "screen" to screen)
    )
}
```

---

## SECTION 3 — USER PROPERTY

```kotlin
// domain/analytics/UserProperty.kt
sealed class UserProperty(val key: String, val value: String?) {
    class PremiumStatus(isPremium: Boolean)    : UserProperty("is_premium", isPremium.toString())
    class Language(language: String)           : UserProperty("app_language", language)
    class NotificationsEnabled(enabled: Boolean): UserProperty("notifications_enabled", enabled.toString())
    class PrayerCity(city: String)             : UserProperty("prayer_city", city)
    class AccountAgeDays(days: Int)            : UserProperty("account_age_days", days.toString())
}

// Update on login
fun onUserLoggedIn(user: User, analytics: AnalyticsService) {
    analytics.setUserId(user.id)
    analytics.set(UserProperty.PremiumStatus(user.isPremium))
    analytics.set(UserProperty.Language(Locale.getDefault().language))
}

// Clear on logout
fun onUserLoggedOut(analytics: AnalyticsService) {
    analytics.setUserId(null)
}
```

---

## SECTION 4 — VIEWMODEL INTEGRATION

```kotlin
// Inject analytics in ViewModel
@HiltViewModel
class CircleDetailViewModel @Inject constructor(
    savedStateHandle: SavedStateHandle,
    private val circleService: CircleService,
    private val analytics: AnalyticsService
) : ViewModel() {

    private val circleId = savedStateHandle.get<String>("circleId")!!
    private var circle: Circle? = null

    fun onScreenVisible(circle: Circle) {
        this.circle = circle
        analytics.log(AnalyticsEvent.CircleViewed(
            circleId    = circle.id,
            memberCount = circle.memberIds.size
        ))
    }

    fun onShareTapped() {
        analytics.log(AnalyticsEvent.CircleShared(method = "copy_link"))
    }
}

// Call in Fragment/Composable
override fun onResume() {
    super.onResume()
    viewModel.onScreenVisible(circle)
}
```

---

## SECTION 5 — CRASHLYTICS

```kotlin
// data/crash/CrashlyticsService.kt
@Singleton
class CrashlyticsService @Inject constructor() {

    fun setUserId(userId: String?) {
        FirebaseCrashlytics.getInstance().setUserId(userId ?: "")
    }

    fun set(key: String, value: String) {
        FirebaseCrashlytics.getInstance().setCustomKey(key, value)
    }

    // Non-fatal error — user doesn't see it, goes to Crashlytics
    fun record(error: Throwable, context: Map<String, Any> = emptyMap()) {
        context.forEach { (key, value) ->
            FirebaseCrashlytics.getInstance().setCustomKey(key, value.toString())
        }
        FirebaseCrashlytics.getInstance().recordException(error)
    }

    // Breadcrumb — log what happened before a crash
    fun log(message: String) {
        FirebaseCrashlytics.getInstance().log(message)
    }
}

// Usage — in Repository
class CircleRepository @Inject constructor(
    private val apiService: CircleApiService,
    private val crashlytics: CrashlyticsService
) {
    suspend fun fetchCircle(id: String): Result<Circle> {
        return try {
            Result.success(apiService.getCircle(id))
        } catch (e: Exception) {
            crashlytics.record(e, mapOf("circle_id" to id, "action" to "fetch_circle"))
            Result.failure(e)
        }
    }
}
```

---

## SECTION 6 — TIMBER LOGGING

```kotlin
// Application.kt — Timber setup
class NureverApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        if (BuildConfig.DEBUG) {
            Timber.plant(Timber.DebugTree())
        } else {
            Timber.plant(CrashlyticsTree())
        }
    }
}

// Release tree — only warning and above goes to Crashlytics
class CrashlyticsTree : Timber.Tree() {
    override fun log(priority: Int, tag: String?, message: String, t: Throwable?) {
        if (priority < Log.WARN) return
        FirebaseCrashlytics.getInstance().log("[$tag] $message")
        t?.let { FirebaseCrashlytics.getInstance().recordException(it) }
    }
}

// Usage
class NetworkClient @Inject constructor() {
    suspend fun <T> get(endpoint: String): T {
        Timber.d("Request: %s", endpoint)
        try {
            val result = performRequest<T>(endpoint)
            Timber.i("Response: %s ✓", endpoint)
            return result
        } catch (e: Exception) {
            Timber.e(e, "Error: %s", endpoint)
            throw e
        }
    }
}

// Log levels
// Timber.v() — verbose, very detailed
// Timber.d() — debug, during development
// Timber.i() — info, important state
// Timber.w() — warning, problem but continuing
// Timber.e() — error, may need fixing
```

---

## EVENT NAMING RULES

```
Format: {object}_{action}  (snake_case, English)

Object examples:
  user, prayer, circle, dhikr, paywall, purchase, notification

Action examples:
  viewed, created, joined, left, shared, completed, started, failed

✅ Correct:
  circle_viewed
  prayer_notification_set
  purchase_completed
  paywall_viewed

❌ Wrong:
  CircleViewed         — camelCase
  circle_view_event    — "event" suffix unnecessary
  çember_görüntülendi  — not English
  clicked_circle       — action should not come first

Parameter rules:
  snake_case key, max 40 character key, max 100 character value
  Send numbers as Int/Long/Double — not "5", use 5
  Boolean as "true"/"false" string — Firebase does not accept boolean
  Date: ISO8601 string
```

---

## TEST

```kotlin
@ExtendWith(CoroutineTestExtension::class)
class CircleDetailViewModelTest {

    private val mockAnalytics = MockAnalyticsService()
    private val circleService = mockk<CircleService>()
    private lateinit var sut: CircleDetailViewModel

    @BeforeEach
    fun setup() {
        val savedStateHandle = SavedStateHandle(mapOf("circleId" to "circle123"))
        sut = CircleDetailViewModel(savedStateHandle, circleService, mockAnalytics)
    }

    @Test
    fun `onScreenVisible logs circle_viewed event`() {
        val circle = Circle.fixture(id = "circle123", memberCount = 5)

        sut.onScreenVisible(circle)

        assertThat(mockAnalytics.loggedEvents).hasSize(1)
        assertThat(mockAnalytics.loggedEvents.first().name).isEqualTo("circle_viewed")
    }
}
```

---

## ANTI-PATTERN LIST

```kotlin
// ❌ Call Firebase directly
FirebaseAnalytics.getInstance(context).logEvent("circle_viewed", null) // ❌
// → Route through AnalyticsService interface

// ❌ Add PII to event parameters
analytics.log(AnalyticsEvent.UserRegistered(email = user.email)) // ❌ privacy violation
// → send only anonymous ID and behavioral data

// ❌ Log every line
Timber.d("Button frame: %s", button.height) // ❌ noise
// → log only meaningful state changes

// ❌ Logging with System.out.println or Log.d
Log.d("TAG", "User logged in") // ❌ also runs in release
// → use Timber

// ❌ Log a fatal error as non-fatal
crashlytics.record(criticalAuthError) // ❌ silent dismissal
// → show critical errors to the user; non-fatal = truly recoverable errors

// ❌ Adding version to event name
"circle_viewed_v2" // ❌ — version management via parameters
// → "circle_viewed" + parameters["app_version"]

// ❌ Put Boolean directly into Bundle
bundle.putBoolean("is_premium", true) // Firebase does not support boolean parameter
// → bundle.putString("is_premium", "true")
```

---

## TASK

$ARGUMENTS
