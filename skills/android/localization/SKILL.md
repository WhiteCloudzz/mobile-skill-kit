---
name: android-localization
description: Prepare an Android app for multiple languages. strings.xml management,
             plural forms, RTL layout support, language switching flow,
             date/number formatting, Compose and XML localization.
             Use when adding new strings, adding a language, or fixing RTL issues.
argument-hint: "[what to do: new string, add language, RTL, plural, etc.]"
---

# Android Localization Reference

## CORE PRINCIPLES

1. **Never write hard-coded strings** — all languages including Turkish and English go in strings.xml
2. **Do not localize by concatenating strings** — use format strings
3. **Display numbers, dates, and currencies with a Formatter** — never format manually
4. **Support RTL layout from the start** — use `start`/`end`, not `left`/`right`
5. **Update all languages when adding a new string** — strings left empty fall back to the default language

---

## SUPPORTED LANGUAGES

```
tr  — Turkish (default)
en  — English
de  — German
es  — Spanish (European)
ar  — Arabic (RTL)
```

---

## STRINGS.XML STRUCTURE

```
res/
  values/               ← default (Turkish)
    strings.xml
    plurals.xml
  values-en/
    strings.xml
    plurals.xml
  values-de/
    strings.xml
    plurals.xml
  values-ar/
    strings.xml
    plurals.xml
  layout/               ← LTR layout
  layout-ldrtl/         ← RTL layout (override if needed)
```

---

## KEY NAMING CONVENTION

```xml
<!-- Format: category.subcategory.action/object -->

<!-- Common -->
<string name="common_ok">OK</string>
<string name="common_cancel">Cancel</string>
<string name="common_save">Save</string>
<string name="common_done">Done</string>
<string name="common_error">Error</string>
<string name="common_retry">Retry</string>
<string name="common_loading">Loading…</string>

<!-- Actions -->
<string name="action_create">Create</string>
<string name="action_delete">Delete</string>
<string name="action_share">Share</string>
<string name="action_edit">Edit</string>

<!-- Status -->
<string name="status_error">An error occurred</string>
<string name="status_success">Success</string>
<string name="status_loading">Loading</string>
<string name="status_empty">No content found</string>

<!-- Prayer Times -->
<string name="prayer_fajr">Fajr</string>
<string name="prayer_sunrise">Sunrise</string>
<string name="prayer_dhuhr">Dhuhr</string>
<string name="prayer_asr">Asr</string>
<string name="prayer_maghrib">Maghrib</string>
<string name="prayer_isha">Isha</string>
<string name="prayer_next">Next</string>

<!-- Tab Bar -->
<string name="tab_prayer_times">Times</string>
<string name="tab_circles">Circles</string>
<string name="tab_settings">Settings</string>

<!-- Alert -->
<string name="alert_delete_title">Are you sure you want to delete?</string>
<string name="alert_delete_message">This action cannot be undone.</string>

<!-- Settings -->
<string name="settings_title">Settings</string>
<string name="settings_language">Language</string>
<string name="settings_notifications">Notifications</string>
<string name="settings_premium">Premium</string>

<!-- Accessibility -->
<string name="a11y_stop_sound">Stop sound</string>
<string name="a11y_prayer_color">Prayer time color</string>
<string name="a11y_close_dialog">Close dialog</string>

<!-- Permission -->
<string name="permission_location_title">Location Permission</string>
<string name="permission_location_rationale">Location permission is required to automatically calculate prayer times.</string>
<string name="permission_notification_title">Notification Permission</string>
<string name="permission_open_settings">Open Settings</string>
```

---

## FORMAT STRINGS

```xml
<!-- Order can vary by language — use positional arguments -->
<string name="dhikr_progress_format">%1$d / %2$d</string>
<string name="circle_member_count_format">%1$d members</string>
<string name="welcome_user_format">Welcome, %1$s!</string>
```

```kotlin
// Kotlin — use Context.getString instead of String.format
val progress = getString(R.string.dhikr_progress_format, current, total)

// Compose
val progress = stringResource(R.string.dhikr_progress_format, current, total)
```

---

## PLURAL FORMS

```xml
<!-- res/values/plurals.xml (Turkish — no plural, only other) -->
<resources>
    <plurals name="circle_member_count">
        <item quantity="other">%d members</item>
    </plurals>
    <plurals name="dhikr_count">
        <item quantity="other">%d dhikr</item>
    </plurals>
</resources>

<!-- res/values-en/plurals.xml (English) -->
<resources>
    <plurals name="circle_member_count">
        <item quantity="one">%d member</item>
        <item quantity="other">%d members</item>
    </plurals>
    <plurals name="dhikr_count">
        <item quantity="one">%d dhikr</item>
        <item quantity="other">%d dhikrs</item>
    </plurals>
</resources>

<!-- res/values-ar/plurals.xml (Arabic — 6 forms) -->
<resources>
    <plurals name="circle_member_count">
        <item quantity="zero">لا أعضاء</item>
        <item quantity="one">عضو واحد</item>
        <item quantity="two">عضوان</item>
        <item quantity="few">%d أعضاء</item>
        <item quantity="many">%d عضوًا</item>
        <item quantity="other">%d عضو</item>
    </plurals>
</resources>
```

```kotlin
// Usage
val text = resources.getQuantityString(R.plurals.circle_member_count, count, count)

// Compose
val text = pluralStringResource(R.plurals.circle_member_count, count, count)
```

---

## DATE AND NUMBER FORMATTING

```kotlin
// Date — Locale.getDefault() returns the current app locale
val dateFormatter = DateTimeFormatter
    .ofPattern("dd MMMM yyyy", Locale.getDefault())

val timeFormatter = DateTimeFormatter
    .ofPattern("HH:mm", Locale.getDefault())

// Number
val numberFormat = NumberFormat.getInstance(Locale.getDefault())
val formatted = numberFormat.format(33)  // "33" or "٣٣" (Arabic)

// Currency (IAP prices come from Play, do not format manually)
```

---

## LANGUAGE MANAGER

```kotlin
// util/AppLocaleManager.kt
object AppLocaleManager {

    fun setLocale(context: Context, languageCode: String) {
        // Android 13+ — LocaleManager API
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            context.getSystemService(LocaleManager::class.java)
                .applicationLocales = LocaleList.forLanguageTags(languageCode)
        } else {
            // Android 12 and below — AppCompatDelegate
            AppCompatDelegate.setApplicationLocales(
                LocaleListCompat.forLanguageTags(languageCode)
            )
        }
    }

    fun getCurrentLanguageCode(context: Context): String {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            context.getSystemService(LocaleManager::class.java)
                .applicationLocales
                .get(0)
                ?.language ?: "tr"
        } else {
            AppCompatDelegate.getApplicationLocales().get(0)?.language ?: "tr"
        }
    }
}
```

```xml
<!-- AndroidManifest.xml — locale config -->
<application
    android:localeConfig="@xml/locales_config">

<!-- res/xml/locales_config.xml -->
<locale-config xmlns:android="http://schemas.android.com/apk/res/android">
    <locale android:name="tr"/>
    <locale android:name="en"/>
    <locale android:name="de"/>
    <locale android:name="ar"/>
</locale-config>
```

---

## RTL LAYOUT SUPPORT

### AndroidManifest

```xml
<application android:supportsRtl="true">
```

### XML Layout

```xml
<!-- ❌ Wrong — left/right is fixed direction -->
<TextView
    android:layout_marginLeft="16dp"
    android:paddingRight="8dp"
    android:gravity="left" />

<!-- ✅ Correct — start/end is direction-adaptive -->
<TextView
    android:layout_marginStart="16dp"
    android:paddingEnd="8dp"
    android:gravity="start" />

<!-- Constraint Layout -->
<TextView
    app:layout_constraintStart_toStartOf="parent"
    app:layout_constraintEnd_toEndOf="parent" />

<!-- Asset that auto-mirrors in RTL -->
<ImageView
    android:src="@drawable/ic_arrow_forward"
    android:autoMirrored="true" />
```

### Compose

```kotlin
// Compose supports RTL automatically — use padding/arrangement with start/end
Column(
    modifier = Modifier
        .padding(start = 16.dp, end = 8.dp)  // ✅
        // .padding(left = 16.dp)            // ❌
) {
    Row(
        horizontalArrangement = Arrangement.Start  // ✅ aligns to the right in RTL
    ) { }
}

// Icon that mirrors in RTL
Icon(
    painter = painterResource(R.drawable.ic_arrow_forward),
    modifier = Modifier.scale(
        scaleX = if (LocalLayoutDirection.current == LayoutDirection.Rtl) -1f else 1f,
        scaleY = 1f
    )
)

// Reading layout direction
val layoutDirection = LocalLayoutDirection.current
```

---

## LOCALIZATION IN COMPOSE

```kotlin
// Single string
Text(stringResource(R.string.prayer_fajr))
Button(onClick = {}) { Text(stringResource(R.string.common_save)) }

// Format string
Text(stringResource(R.string.welcome_user_format, user.name))

// Plural
Text(pluralStringResource(R.plurals.circle_member_count, count, count))

// Content description — accessibility
Icon(
    contentDescription = stringResource(R.string.a11y_prayer_color)
)
```

---

## ANTI-PATTERN LIST

```kotlin
// ❌ Hard-coded string
Text("Fajr")  // ❌
// → Text(stringResource(R.string.prayer_fajr))

// ❌ String concatenation
val text = count.toString() + " members"  // ❌ breaks RTL and Arabic
// → stringResource(R.string.circle_member_count_format, count)

// ❌ Left/Right margin in XML
android:layout_marginLeft="16dp"  // ❌ wrong in RTL
// → android:layout_marginStart="16dp"

// ❌ Adding string only to the default language
// → When adding a new string, update all values-xx/ folders

// ❌ Changing locale with Configuration (old approach)
val config = Configuration(resources.configuration)
config.setLocale(Locale("tr"))  // ❌ — lost when Activity restarts
// → Use AppCompatDelegate.setApplicationLocales()

// ❌ Not using format strings for numeric and boolean values
// → Use formatString or plurals for number and boolean strings
```

---

## TASK

$ARGUMENTS
