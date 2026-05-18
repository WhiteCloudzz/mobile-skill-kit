---
name: android-permissions
description: Design and implement Android runtime permissions. ActivityResultContracts,
             Manifest definitions, location, camera, notification, storage, microphone, contacts,
             Bluetooth, health, activity recognition permissions. Pre-permission rationale,
             denial flow, Settings redirect and PermissionManager architecture.
             Use when adding a new permission or designing a permission flow.
argument-hint: "[which permission or flow: location, notification, camera, etc.]"
---

# Android Permission Management Reference

## CORE PRINCIPLES

1. **Request at runtime** — when the feature is used, not at app launch
2. **Show rationale** — explain when `shouldShowRequestPermissionRationale` is true
3. **Graceful degrade on denial** — disable the feature, do not force
4. **Redirect to Settings after permanent denial** — `shouldShowRequestPermissionRationale` false + already asked before
5. **Android 6+ = runtime permission** — only dangerous permissions are requested at runtime

---

## MANIFEST DECLARATIONS

```xml
<!-- AndroidManifest.xml -->

<!-- Location -->
<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />
<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION" />
<uses-permission android:name="android.permission.ACCESS_BACKGROUND_LOCATION" /> <!-- Android 10+ -->

<!-- Notification — Android 13+ runtime permission -->
<uses-permission android:name="android.permission.POST_NOTIFICATIONS" />

<!-- Camera -->
<uses-permission android:name="android.permission.CAMERA" />
<uses-feature android:name="android.hardware.camera" android:required="false" />

<!-- Storage — Android 12 and below -->
<uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE"
    android:maxSdkVersion="32" />
<uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE"
    android:maxSdkVersion="28" />

<!-- Android 13+ granular media permissions -->
<uses-permission android:name="android.permission.READ_MEDIA_IMAGES" />
<uses-permission android:name="android.permission.READ_MEDIA_VIDEO" />

<!-- Microphone -->
<uses-permission android:name="android.permission.RECORD_AUDIO" />

<!-- Contacts -->
<uses-permission android:name="android.permission.READ_CONTACTS" />

<!-- Bluetooth — Android 12+ -->
<uses-permission android:name="android.permission.BLUETOOTH_SCAN" />
<uses-permission android:name="android.permission.BLUETOOTH_CONNECT" />
<uses-permission android:name="android.permission.BLUETOOTH_ADVERTISE" />

<!-- Activity Recognition -->
<uses-permission android:name="android.permission.ACTIVITY_RECOGNITION" />

<!-- Network state -->
<uses-permission android:name="android.permission.ACCESS_NETWORK_STATE" />
<uses-permission android:name="android.permission.INTERNET" />
```

---

## PERMISSION MANAGER ARCHITECTURE

```kotlin
enum class Permission {
    FineLocation,
    CoarseLocation,
    BackgroundLocation,
    Notifications,
    Camera,
    ReadImages,       // Android 13+
    ReadStorage,      // Android 12 and below
    RecordAudio,
    ReadContacts,
    BluetoothScan,
    BluetoothConnect,
    ActivityRecognition
}

enum class PermissionStatus {
    Granted,
    Denied,           // denied, can be asked again
    PermanentlyDenied // permanently denied — redirect to Settings
}

// Android String conversion
fun Permission.toManifest(): List<String> = when (this) {
    Permission.FineLocation      -> listOf(Manifest.permission.ACCESS_FINE_LOCATION)
    Permission.CoarseLocation    -> listOf(Manifest.permission.ACCESS_COARSE_LOCATION)
    Permission.BackgroundLocation -> listOf(Manifest.permission.ACCESS_BACKGROUND_LOCATION)
    Permission.Notifications     -> if (Build.VERSION.SDK_INT >= 33)
        listOf(Manifest.permission.POST_NOTIFICATIONS) else emptyList()
    Permission.Camera            -> listOf(Manifest.permission.CAMERA)
    Permission.ReadImages        -> if (Build.VERSION.SDK_INT >= 33)
        listOf(Manifest.permission.READ_MEDIA_IMAGES) else listOf(Manifest.permission.READ_EXTERNAL_STORAGE)
    Permission.ReadStorage       -> listOf(Manifest.permission.READ_EXTERNAL_STORAGE)
    Permission.RecordAudio       -> listOf(Manifest.permission.RECORD_AUDIO)
    Permission.ReadContacts      -> listOf(Manifest.permission.READ_CONTACTS)
    Permission.BluetoothScan     -> if (Build.VERSION.SDK_INT >= 31)
        listOf(Manifest.permission.BLUETOOTH_SCAN) else emptyList()
    Permission.BluetoothConnect  -> if (Build.VERSION.SDK_INT >= 31)
        listOf(Manifest.permission.BLUETOOTH_CONNECT) else emptyList()
    Permission.ActivityRecognition -> if (Build.VERSION.SDK_INT >= 29)
        listOf(Manifest.permission.ACTIVITY_RECOGNITION) else emptyList()
}
```

---

## REQUESTING PERMISSION IN FRAGMENT

```kotlin
@AndroidEntryPoint
class PrayerTimesFragment : Fragment(R.layout.fragment_prayer_times) {

    // Single permission
    private val locationPermissionLauncher = registerForActivityResult(
        ActivityResultContracts.RequestPermission()
    ) { granted ->
        if (granted) {
            viewModel.onLocationGranted()
        } else {
            handleLocationDenied()
        }
    }

    // Multiple permissions
    private val multiplePermissionsLauncher = registerForActivityResult(
        ActivityResultContracts.RequestMultiplePermissions()
    ) { permissions ->
        val allGranted = permissions.values.all { it }
        if (allGranted) {
            viewModel.onPermissionsGranted()
        } else {
            handlePermissionsDenied(permissions)
        }
    }

    private fun requestLocationPermission() {
        when {
            // Already granted
            requireContext().isPermissionGranted(Manifest.permission.ACCESS_FINE_LOCATION) -> {
                viewModel.onLocationGranted()
            }
            // Show rationale
            shouldShowRequestPermissionRationale(Manifest.permission.ACCESS_FINE_LOCATION) -> {
                showLocationRationaleDialog(
                    onConfirm = {
                        locationPermissionLauncher.launch(Manifest.permission.ACCESS_FINE_LOCATION)
                    }
                )
            }
            // Ask directly
            else -> {
                locationPermissionLauncher.launch(Manifest.permission.ACCESS_FINE_LOCATION)
            }
        }
    }

    private fun handleLocationDenied() {
        if (!shouldShowRequestPermissionRationale(Manifest.permission.ACCESS_FINE_LOCATION)) {
            // Permanently denied — redirect to Settings
            showSettingsDialog()
        } else {
            // Normal denial — disable the feature
            viewModel.onLocationDenied()
        }
    }

    private fun showSettingsDialog() {
        MaterialAlertDialogBuilder(requireContext())
            .setTitle(getString(R.string.permission_location_denied_title))
            .setMessage(getString(R.string.permission_location_denied_explanation))
            .setPositiveButton(getString(R.string.permission_open_settings)) { _, _ ->
                openAppSettings()
            }
            .setNegativeButton(getString(R.string.common_cancel), null)
            .show()
    }

    private fun openAppSettings() {
        startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
            data = Uri.fromParts("package", requireContext().packageName, null)
        })
    }
}

// Extension — permission check
fun Context.isPermissionGranted(permission: String): Boolean =
    ContextCompat.checkSelfPermission(this, permission) == PackageManager.PERMISSION_GRANTED

fun Context.arePermissionsGranted(vararg permissions: String): Boolean =
    permissions.all { isPermissionGranted(it) }
```

---

## REQUESTING PERMISSION IN COMPOSE

```kotlin
@Composable
fun PrayerTimesScreen(viewModel: PrayerTimesViewModel = hiltViewModel()) {
    val context = LocalContext.current

    // Single permission
    val locationPermission = rememberPermissionState(
        permission = Manifest.permission.ACCESS_FINE_LOCATION,
        onPermissionResult = { granted ->
            if (granted) viewModel.onLocationGranted()
        }
    )

    // Multiple permissions
    val cameraAndMicPermissions = rememberMultiplePermissionsState(
        permissions = listOf(
            Manifest.permission.CAMERA,
            Manifest.permission.RECORD_AUDIO
        ),
        onPermissionsResult = { permissions ->
            if (permissions.values.all { it }) {
                viewModel.onMediaPermissionsGranted()
            }
        }
    )

    LaunchedEffect(Unit) {
        when {
            locationPermission.status.isGranted -> viewModel.onLocationGranted()
            locationPermission.status.shouldShowRationale -> {
                // Show rationale UI
            }
            else -> locationPermission.launchPermissionRequest()
        }
    }

    // UI
}

// Helper extension — Accompanist or manual
val PermissionStatus.isGranted: Boolean
    get() = this is PermissionStatus.Granted

val PermissionStatus.shouldShowRationale: Boolean
    get() = this is PermissionStatus.Denied && shouldShowRationale
```

---

## PERMANENT DENIAL DETECTION

```kotlin
// shouldShowRequestPermissionRationale() — three-state logic:
// 1. First request ever       → returns false (show permission request directly)
// 2. User denied once         → returns true  (show rationale, then request again)
// 3. User selected "Never ask again" → returns false (cannot request — open Settings)

class PermissionHelper(private val activity: Activity) {

    fun handleLocationPermission() {
        when {
            ContextCompat.checkSelfPermission(
                activity, Manifest.permission.ACCESS_FINE_LOCATION
            ) == PackageManager.PERMISSION_GRANTED -> {
                // Already granted — proceed
            }

            ActivityCompat.shouldShowRequestPermissionRationale(
                activity, Manifest.permission.ACCESS_FINE_LOCATION
            ) -> {
                // Denied once — show rationale dialog, then request
                showRationaleDialog(
                    message = "Location is needed to show accurate prayer times.",
                    onConfirm = { requestLocationPermission() }
                )
            }

            else -> {
                // First time OR permanently denied
                // Distinguish using a persisted flag:
                val askedBefore = prefs.getBoolean("location_asked", false)
                if (askedBefore) {
                    // Permanently denied — guide to Settings
                    showOpenSettingsDialog()
                } else {
                    prefs.edit().putBoolean("location_asked", true).apply()
                    requestLocationPermission()
                }
            }
        }
    }

    private fun showOpenSettingsDialog() {
        AlertDialog.Builder(activity)
            .setTitle("Permission Required")
            .setMessage("Location permission was permanently denied. Enable it in Settings.")
            .setPositiveButton("Open Settings") { _, _ ->
                activity.startActivity(
                    Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                        data = Uri.fromParts("package", activity.packageName, null)
                    }
                )
            }
            .setNegativeButton("Cancel", null)
            .show()
    }
}
```

---

## PERMISSION MATRIX

```
PERMISSION                     | MANIFEST                              | Runtime Request        | API Level
-------------------------------|---------------------------------------|------------------------|----------
INTERNET                       | <uses-permission>                     | No                     | All
CAMERA                         | android.permission.CAMERA             | Yes                    | All
READ_CONTACTS                  | android.permission.READ_CONTACTS      | Yes                    | All
ACCESS_FINE_LOCATION           | android.permission.ACCESS_FINE_LOCATION | Yes                  | All
ACCESS_BACKGROUND_LOCATION     | android.permission.ACCESS_BACKGROUND_LOCATION | Yes (separate) | 29+
RECORD_AUDIO (Microphone)      | android.permission.RECORD_AUDIO       | Yes                    | All
POST_NOTIFICATIONS             | android.permission.POST_NOTIFICATIONS | Yes                    | 33+
READ_MEDIA_IMAGES              | android.permission.READ_MEDIA_IMAGES  | Yes                    | 33+
READ_EXTERNAL_STORAGE          | android.permission.READ_EXTERNAL_STORAGE | Yes (< API 33)      | < 33
BLUETOOTH_SCAN                 | android.permission.BLUETOOTH_SCAN     | Yes                    | 31+
BLUETOOTH_CONNECT              | android.permission.BLUETOOTH_CONNECT  | Yes                    | 31+
ACTIVITY_RECOGNITION           | android.permission.ACTIVITY_RECOGNITION | Yes                  | 29+
USE_BIOMETRIC                  | android.permission.USE_BIOMETRIC      | No (BiometricPrompt)   | 28+
SCHEDULE_EXACT_ALARM           | android.permission.SCHEDULE_EXACT_ALARM | Yes (Settings intent) | 31+

NOTES:
- Background location must be requested SEPARATELY after foreground location is granted
- POST_NOTIFICATIONS: on API < 33 notifications are allowed by default
- READ_MEDIA_* replaces READ_EXTERNAL_STORAGE on API 33+
- BLUETOOTH permissions split into SCAN/CONNECT/ADVERTISE on API 31+
```

---

## LOCATION PERMISSION STRATEGY

```kotlin
// Background location — foreground first, then background (Android 10+)
private fun requestBackgroundLocation() {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
        // Android 9 and below — background does not require separate permission
        viewModel.onBackgroundLocationGranted()
        return
    }

    if (!requireContext().isPermissionGranted(Manifest.permission.ACCESS_FINE_LOCATION)) {
        // Get foreground first
        locationPermissionLauncher.launch(Manifest.permission.ACCESS_FINE_LOCATION)
        return
    }

    // Background permission — requires separate explanation
    showBackgroundLocationRationale(
        onConfirm = {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                backgroundLocationLauncher.launch(
                    Manifest.permission.ACCESS_BACKGROUND_LOCATION
                )
            }
        }
    )
}

// Nurever location strategy
// 1. Request WhenInUse on Prayer Times screen
// 2. Request Background when background notification is enabled
// 3. If denied, offer manual city selection
```

---

## NOTIFICATION PERMISSION (Android 13+)

```kotlin
private val notificationPermissionLauncher = registerForActivityResult(
    ActivityResultContracts.RequestPermission()
) { granted ->
    if (granted) {
        viewModel.onNotificationsEnabled()
    } else {
        // Check for permanent denial
        if (!shouldShowRequestPermissionRationale(Manifest.permission.POST_NOTIFICATIONS)) {
            showSettingsDialog()
        }
    }
}

fun requestNotificationPermission() {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
        // Android 12 and below — no notification permission, enable directly
        viewModel.onNotificationsEnabled()
        return
    }
    if (requireContext().isPermissionGranted(Manifest.permission.POST_NOTIFICATIONS)) {
        viewModel.onNotificationsEnabled()
        return
    }
    notificationPermissionLauncher.launch(Manifest.permission.POST_NOTIFICATIONS)
}
```

---

## NOTIFICATION PERMISSION — ACTIVITY-BASED PATTERN

```kotlin
// POST_NOTIFICATIONS is a runtime permission on Android 13+ (API 33)
// On older versions, notifications are enabled by default

private val requestNotificationPermission = registerForActivityResult(
    ActivityResultContracts.RequestPermission()
) { granted ->
    if (granted) {
        setupNotificationChannels()
    } else {
        // Check if permanently denied
        val permanentlyDenied = !ActivityCompat.shouldShowRequestPermissionRationale(
            this, Manifest.permission.POST_NOTIFICATIONS
        )
        if (permanentlyDenied) showOpenSettingsDialog()
    }
}

fun requestNotificationsIfNeeded() {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
        if (ContextCompat.checkSelfPermission(
                this, Manifest.permission.POST_NOTIFICATIONS
            ) != PackageManager.PERMISSION_GRANTED
        ) {
            requestNotificationPermission.launch(Manifest.permission.POST_NOTIFICATIONS)
        }
    }
    // API < 33: notifications already allowed, no request needed
}
```

---

## STORAGE PERMISSION (By API Level)

```kotlin
fun getStoragePermissions(): List<String> = when {
    Build.VERSION.SDK_INT >= 33 -> listOf(
        Manifest.permission.READ_MEDIA_IMAGES
    )
    Build.VERSION.SDK_INT >= 29 -> listOf(
        Manifest.permission.READ_EXTERNAL_STORAGE
    )
    else -> listOf(
        Manifest.permission.READ_EXTERNAL_STORAGE,
        Manifest.permission.WRITE_EXTERNAL_STORAGE
    )
}
```

---

## PERMISSION STATUS MATRIX

```
Permission        | Granted        | Denied              | Permanently Denied
------------------|----------------|---------------------|-------------------
Location          | Use            | Show rationale      | Settings + manual entry
Notification      | Use            | Disable feature     | Settings
Camera            | Use            | Show rationale      | Settings
Storage           | Use            | Show rationale      | Settings
Microphone        | Use            | Show rationale      | Settings
Contacts          | Use            | Show rationale      | Manual entry
Bluetooth         | Use            | Show rationale      | Settings
Activity Recog.   | Use            | Hide feature        | Hide feature
```

---

## ANTI-PATTERN LIST

```kotlin
// ❌ Request permission at app launch
override fun onCreate(savedInstanceState: Bundle?) {
    requestPermissions(permissions, REQUEST_CODE) // ❌ user is not ready
}
// → Request when the feature is used

// ❌ Override requestPermissions() — old API
override fun onRequestPermissionsResult(...) { } // ❌ deprecated approach
// → Use registerForActivityResult

// ❌ Ask directly without showing rationale
locationPermissionLauncher.launch(Manifest.permission.ACCESS_FINE_LOCATION) // ❌ no rationale check
// → Check shouldShowRequestPermissionRationale

// ❌ Lock app when permission is denied
if (!granted) finish() // ❌ bad UX, increases denial rate
// → Graceful degrade, offer alternative

// ❌ Request background location before foreground
// → Get ACCESS_FINE_LOCATION first, then ACCESS_BACKGROUND_LOCATION

// ❌ Not checking POST_NOTIFICATIONS on Android 13
NotificationManagerCompat.from(context).notify(...) // silently fails on Android 13
// → API level check + permission request
```

---

## TASK

$ARGUMENTS
