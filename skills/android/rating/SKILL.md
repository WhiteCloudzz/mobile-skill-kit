---
name: android-rating
description: Implement in-app rating prompts using Google Play In-App Review API.
             Covers trigger timing strategy, flow launch, request frequency limits,
             and correct placement to maximize ratings without violating Play Store guidelines.
context: fork
argument-hint: "[project directory]"
---

# Android In-App Rating

**Task:** $ARGUMENTS

---

## OVERVIEW

Google controls the actual rating dialog — the app cannot force it to appear.
`ReviewManager.requestReviewFlow()` requests a `ReviewInfo` object; if the system decides a review prompt is appropriate, `launchReviewFlow()` shows it.

**Rules:**
- Never ask after a negative interaction.
- Never block the user from the app until they rate.
- Never show a custom "Do you like our app?" dialog first — Play Store policy violation.
- Request from a meaningful positive moment.
- Google enforces its own frequency quotas — `launchReviewFlow()` may silently do nothing if quota is exceeded.

---

## STEP 1 — ADD DEPENDENCY

```toml
# gradle/libs.versions.toml
[libraries]
play-review = { group = "com.google.android.play", name = "review-ktx", version = "2.0.2" }
```

```kotlin
// app/build.gradle.kts
implementation(libs.play.review)
```

---

## STEP 2 — REVIEW MANAGER

```kotlin
// core/review/AppReviewManager.kt
import android.app.Activity
import android.content.Context
import android.content.SharedPreferences
import com.google.android.play.core.review.ReviewInfo
import com.google.android.play.core.review.ReviewManagerFactory
import dagger.hilt.android.qualifiers.ApplicationContext
import timber.log.Timber
import java.util.concurrent.TimeUnit
import javax.inject.Inject
import javax.inject.Singleton

@Singleton
class AppReviewManager @Inject constructor(
    @ApplicationContext private val context: Context
) {
    private val reviewManager = ReviewManagerFactory.create(context)
    private val prefs: SharedPreferences = context.getSharedPreferences("review_prefs", Context.MODE_PRIVATE)

    private val minimumSessionCount = 3
    private val minimumDaysBetweenRequests = 90L

    fun recordSession() {
        prefs.edit().putInt("session_count", sessionCount + 1).apply()
    }

    private val sessionCount: Int get() = prefs.getInt("session_count", 0)

    private val lastRequestTimeMs: Long get() = prefs.getLong("last_request_time", 0L)

    private fun shouldRequest(): Boolean {
        if (sessionCount < minimumSessionCount) return false
        val daysSinceLast = TimeUnit.MILLISECONDS.toDays(System.currentTimeMillis() - lastRequestTimeMs)
        return daysSinceLast >= minimumDaysBetweenRequests
    }

    suspend fun requestReviewIfAppropriate(activity: Activity) {
        if (!shouldRequest()) return
        try {
            val reviewInfo = requestReviewInfo() ?: return
            reviewManager.launchReviewFlow(activity, reviewInfo)
            prefs.edit().putLong("last_request_time", System.currentTimeMillis()).apply()
        } catch (e: Exception) {
            Timber.e(e, "In-app review failed")
        }
    }

    private suspend fun requestReviewInfo(): ReviewInfo? = try {
        val task = reviewManager.requestReviewFlow()
        // Convert Play Core Task to coroutine
        kotlinx.coroutines.tasks.await(task)
    } catch (e: Exception) {
        Timber.w(e, "Failed to get review info")
        null
    }
}
```

> Note: `kotlinx.coroutines.tasks.await` requires `implementation("org.jetbrains.kotlinx:kotlinx-coroutines-play-services:1.9.0")`.

---

## STEP 3 — HILT MODULE

```kotlin
// di/AppModule.kt
// AppReviewManager is @Singleton with @Inject constructor — Hilt wires it automatically.
// No additional @Provides needed.
```

---

## STEP 4 — VIEWMODEL INTEGRATION

```kotlin
// presentation/home/HomeViewModel.kt
import androidx.lifecycle.ViewModel
import dagger.hilt.android.lifecycle.HiltViewModel
import javax.inject.Inject

@HiltViewModel
class HomeViewModel @Inject constructor(
    private val reviewManager: AppReviewManager
) : ViewModel() {

    fun onTaskCompleted(activity: android.app.Activity) {
        viewModelScope.launch {
            reviewManager.requestReviewIfAppropriate(activity)
        }
    }
}
```

---

## STEP 5 — COMPOSE USAGE

```kotlin
// presentation/home/HomeScreen.kt
import androidx.compose.runtime.rememberCoroutineScope
import androidx.activity.compose.LocalActivity

@Composable
fun HomeScreen(viewModel: HomeViewModel = hiltViewModel()) {
    val activity = LocalActivity.current
    val scope = rememberCoroutineScope()

    TaskCompletedButton(
        onClick = {
            activity?.let { viewModel.onTaskCompleted(it) }
        }
    )
}
```

---

## STEP 6 — SESSION TRACKING IN APPLICATION CLASS

```kotlin
// MyApp.kt
import android.app.Application
import dagger.hilt.android.HiltAndroidApp
import javax.inject.Inject

@HiltAndroidApp
class MyApp : Application() {
    @Inject lateinit var reviewManager: AppReviewManager

    override fun onCreate() {
        super.onCreate()
        reviewManager.recordSession()
    }
}
```

---

## STEP 7 — GOOD TRIGGER MOMENTS

| ✅ Good | ❌ Bad |
|--------|--------|
| After completing a task/goal | On app first launch |
| After N successful sessions | After an error or ANR |
| After reaching a milestone (level, streak) | After an in-app purchase |
| After positive onboarding completion | After a permission denial |
| After sharing content successfully | Mid-task flow interruption |

---

## STEP 8 — TESTING

The rating dialog **does not appear** in:
- Debug builds
- Internal test track (Play Store may still suppress it)

```kotlin
// Use FakeReviewManager for unit tests
import com.google.android.play.core.review.testing.FakeReviewManager

// In test setup:
val fakeManager = FakeReviewManager(context)
// FakeReviewManager completes immediately without showing a dialog
```

To verify integration manually: publish to Internal Testing track, install from Play Store (not Android Studio), trigger the event.

---

## STEP 9 — MANUAL RATING REDIRECT (FALLBACK)

If the user voluntarily taps "Rate Us" in Settings:

```kotlin
// core/review/AppReviewManager.kt (addition)
fun openPlayStoreListing(context: Context, packageName: String = context.packageName) {
    val intent = Intent(Intent.ACTION_VIEW).apply {
        data = Uri.parse("market://details?id=$packageName")
        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    }
    try {
        context.startActivity(intent)
    } catch (e: ActivityNotFoundException) {
        // Play Store not installed (emulator) — open in browser
        val fallback = Intent(Intent.ACTION_VIEW,
            Uri.parse("https://play.google.com/store/apps/details?id=$packageName"))
        context.startActivity(fallback)
    }
}
```

Do NOT use this as the primary rating mechanism — it must be a user-initiated action from settings or about screen.
