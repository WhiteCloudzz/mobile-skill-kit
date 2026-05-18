---
name: android-store-submission
description: Guide for submitting an Android app to Google Play Console.
             Covers store listing, screenshots, content rating, release tracks,
             staged rollout, and common rejection reasons.
context: fork
argument-hint: "[app name and any submission notes]"
---

# Android Google Play Store Submission

**Task:** $ARGUMENTS

---

## STEP 1 — PRE-SUBMISSION CHECKLIST

```
☐ Release build signed with upload keystore (not debug)
☐ versionCode incremented in build.gradle / build.gradle.kts
☐ versionName updated (user-visible)
☐ minSdk matches Play Console declaration
☐ targetSdk is current year's requirement (2025: targetSdk 35)
☐ No android:debuggable="true" in release manifest
☐ ProGuard/R8 enabled for release build
☐ All required permissions declared with <uses-permission>
☐ App icon: 512×512 PNG, no alpha in background, rounded corners applied by Play
☐ Feature graphic: 1024×500 PNG or JPG (required)
```

```kotlin
// build.gradle.kts — release signing config
android {
    signingConfigs {
        create("release") {
            storeFile = file(System.getenv("KEYSTORE_PATH") ?: "../release.jks")
            storePassword = System.getenv("KEYSTORE_PASSWORD")
            keyAlias = System.getenv("KEY_ALIAS")
            keyPassword = System.getenv("KEY_PASSWORD")
        }
    }
    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
            isMinifyEnabled = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }
}
```

```bash
# Build release AAB (preferred over APK for Play Store)
./gradlew bundleRelease

# Verify AAB is signed
jarsigner -verify -verbose -certs app/build/outputs/bundle/release/app-release.aab
```

---

## STEP 2 — STORE LISTING METADATA

### Main Store Listing
- **App name:** Max 30 characters. Localizable.
- **Short description:** Max 80 characters. Shown in search results.
- **Full description:** Max 4000 characters. First 167 chars visible without "Read more."
- **Developer name:** Displayed on store listing.

### Localization
Play Console → Store listing → Manage translations.
Priority languages: en-US, tr-TR, de-DE, fr-FR, es-ES, pt-BR, ja-JP, ko-KR, zh-CN.

---

## STEP 3 — SCREENSHOTS & GRAPHICS

### Required Assets
| Asset | Size | Format | Notes |
|-------|------|--------|-------|
| Phone screenshots | Min 320px, max 3840px, 2:1 ratio min | PNG/JPG | Min 2, max 8 |
| 7" tablet | Same constraints | PNG/JPG | Optional but recommended |
| 10" tablet | Same constraints | PNG/JPG | Required if tablet supported |
| Feature graphic | 1024×500 | PNG/JPG | Required for featuring eligibility |
| App icon | 512×512 | PNG | No alpha |

### Screenshot Best Practices
- First 2–3 screenshots carry 90% of conversion weight.
- Add text overlays explaining features — bare UI screenshots underperform.
- Use `Modifier.testTag()` during development to automate screenshot captures.
- Localize screenshots for major markets.

```bash
# Automated screenshots with Firebase Test Lab
gcloud firebase test android run \
  --type instrumentation \
  --app app-release.apk \
  --test app-test.apk \
  --device model=Pixel8,version=34,locale=en,orientation=portrait
```

---

## STEP 4 — CONTENT RATING (IARC)

Play Console → Policy → App content → Content rating.

Fill out the IARC questionnaire. Key thresholds:

| Content | Rating |
|---------|--------|
| Cartoon violence | E (Everyone) → E10+ |
| Realistic violence | T (Teen) or M (Mature) |
| Sexual content | T → M → AO |
| Real-money gambling | M or AO |
| User-generated content | Requires reporting mechanism |
| Unrestricted web browsing | AO equivalent in many regions |

Set target audience BEFORE submitting — if targeting children (under 13), Families policy applies: no ads except those approved for children, limited data collection.

---

## STEP 5 — DATA SAFETY SECTION

Play Console → Policy → App content → Data safety.

Required since 2022. Must match your Privacy Policy exactly.

```
Data collected (common fields):
☐ Device ID (Advertising ID) — if using any ad SDK
☐ Email address — if collecting for account
☐ Location (approximate / precise) — if using GPS/network location
☐ Crash logs — if using Crashlytics
☐ App interactions — if using Firebase Analytics
☐ Financial info — if processing payments

For each item, declare:
- Collected? Shared with third parties?
- Is it required or optional?
- Can user request deletion?
```

---

## STEP 6 — RELEASE TRACKS

| Track | Purpose | Audience |
|-------|---------|---------|
| Internal testing | Quick smoke test | Up to 100 testers, instant review |
| Closed testing (Alpha) | Invite-only beta | Specific email list or group |
| Open testing (Beta) | Public opt-in beta | Anyone who opts in |
| Production | Live release | All users |

### Staged Rollout
```
Production → Create new release → Review → Set rollout percentage

Recommended staged rollout:
Day 1:  1%
Day 2:  5%  (check crash-free rate >99.5%)
Day 3: 10%
Day 5: 20%
Day 7: 50%
Day 10: 100%

Halt rollout: Play Console → Production → [Release] → Manage rollout → Halt rollout
```

### Release Notes (What's New)
Max 500 characters per language.
```
# Bad
Bug fixes and performance improvements.

# Good  
Fixed crash when opening notifications on Android 14+.
Added dark mode support.
Improved search speed by 40%.
```

---

## STEP 7 — SUBMISSION FLOW

```
Play Console → [App] → Release → Production
→ Create new release
→ Upload AAB (drag-and-drop or aab path)
→ Add release notes
→ Save → Review release → Start rollout to production
```

Pre-launch report runs automatically — check for crashes on Pixel devices.

---

## STEP 8 — COMMON REJECTION REASONS & FIXES

| Policy | Issue | Fix |
|--------|-------|-----|
| Malware / Deceptive behavior | App behaves differently than described | Match store listing to actual functionality |
| Permissions | Requesting permissions not needed | Remove unused `<uses-permission>` declarations |
| Data safety | Declaration doesn't match actual data use | Audit all SDKs, update declaration |
| Families policy | Ad SDK not approved for children | Use only families-approved ad networks |
| Financial services | Missing required disclosures | Add regulatory disclosures per market |
| Intellectual property | Icon/name too similar to another app | Differentiate visual identity |
| User generated content | No moderation or reporting mechanism | Add in-app report button and moderation |

### Responding to Rejection
1. Read the policy violation email carefully — policy section number is linked.
2. Fix the issue or submit an appeal via Policy Center.
3. Resubmit with detailed notes explaining changes made.
4. Repeated violations → account suspension risk.

---

## STEP 9 — POST-LAUNCH MONITORING

```kotlin
// Monitor rating prompt timing — request after genuine positive moment
val manager = ReviewManagerFactory.create(context)  // covered in rating skill
```

- **Android Vitals** (Play Console → Android Vitals): Monitor ANR rate (<0.47%) and crash rate (<1.09%) — thresholds for "bad behavior" badge.
- **Crashlytics:** Set up alerts for crash rate spikes.
- **Ratings:** Respond to 1–3 star reviews within 24h — responses are public.
- **Pre-launch report:** Check after each release for new device-specific crashes.

### Keystore Backup
```bash
# CRITICAL: Back up keystore immediately after creation
# Lost keystore = cannot update the app, ever
cp release.jks ~/Dropbox/keystores/appname-release.jks
# Also store in a password manager: storePassword, keyAlias, keyPassword
```
