---
name: pre-release-checklist
description: Complete pre-release quality gate for iOS and Android. Covers real device testing,
             accessibility, performance baseline, security, store listing verification, and
             final build validation before App Store / Play Store submission.
---

# Pre-Release Checklist

## The Rule

**Ship nothing that you haven't tested on a real device. Simulator is for development, device is for truth.**

---

## When to Run This

Before every production release — not just major releases. Run after the last commit that will be in the release build.

---

## Phase 1 — Build Verification

### iOS
```bash
# Clean build
xcodebuild clean build \
  -workspace App.xcworkspace \
  -scheme App \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  CODE_SIGN_IDENTITY="" CODE_SIGNING_REQUIRED=NO \
  | grep -E "BUILD|error:|warning:"

# Full test suite
xcodebuild test \
  -workspace App.xcworkspace \
  -scheme AppTests \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  | tail -20
```

### Android
```bash
# Full test suite
./gradlew testProdReleaseUnitTest --stacktrace

# Release build
./gradlew :app:bundleProdRelease --stacktrace

# Lint check
./gradlew lintProdRelease
```

**Gate:** Build must be 0 errors, 0 warnings that touch changed files, all tests green.

---

## Phase 2 — Real Device Testing

### Minimum device set

| Platform | Minimum Devices |
|----------|----------------|
| iOS | Oldest supported iPhone (e.g., iPhone SE 2nd gen for iOS 16 min) + latest iPhone |
| Android | Low-end (e.g., Samsung A-series, Android 8+) + current flagship |

### Core flows to manually verify

- [ ] Fresh install → onboarding → main feature
- [ ] Update from previous release (not fresh install)
- [ ] Login → use app → logout → login again
- [ ] Every screen in the primary user journey
- [ ] Deeplink opens correct screen
- [ ] Push notification tapped → correct navigation
- [ ] Network interruption during key operation (airplane mode mid-request)
- [ ] App backgrounded and resumed during an active operation
- [ ] Permission denied flow (location, camera, notifications)

### Edge cases

- [ ] App killed while in background → re-open → correct state
- [ ] Device runs out of storage during media upload
- [ ] Slow 3G conditions (iOS: Network Link Conditioner; Android: Developer Options → Network throttling)

---

## Phase 3 — Accessibility

### iOS — VoiceOver

1. Settings → Accessibility → VoiceOver → On
2. Navigate through every screen using swipe-right (next element)
3. Every interactive element must have a meaningful label
4. Test with VoiceOver on real device — simulator is unreliable

```swift
// Every Image needs either accessibility label or isAccessibilityElement = false
Image("hero-banner")
    .accessibilityLabel("Welcome to the app")
// Or if decorative:
    .accessibilityHidden(true)
```

### Android — TalkBack

1. Settings → Accessibility → TalkBack → On
2. Navigate with swipe gestures
3. Every composable that is interactive must have `contentDescription` or `semantics`

```kotlin
Icon(
    imageVector = Icons.Default.Close,
    contentDescription = stringResource(R.string.close)  // required
)
```

### Automated checks

```bash
# iOS — run UI tests with accessibility audits
# Android — lint accessibility rules
./gradlew lintProdRelease | grep -i "accessibility"
```

### Checklist — accessibility

- [ ] All images have `accessibilityLabel` / `contentDescription` or are marked decorative
- [ ] Tap targets ≥ 44×44pt (iOS) / 48×48dp (Android)
- [ ] Text scales correctly at largest Dynamic Type / font size setting
- [ ] Color is not the sole indicator of meaning (no "red = error" without text)
- [ ] Minimum 4.5:1 contrast ratio for normal text
- [ ] VoiceOver / TalkBack manual walkthrough of main flow completed

---

## Phase 4 — Performance Baseline

Run on the oldest supported device at minimum.

| Check | Tool | Pass Criteria |
|-------|------|---------------|
| Cold start | Instruments / adb | < 400ms (iOS) / < 500ms (Android) |
| Main screen renders | Frame debugger / Profiler | 60fps sustained |
| Memory after 10min use | Instruments Allocations / Profiler | No continuous growth |
| Battery impact | Instruments Energy / Battery Historian | "Low" impact category |

If any metric regresses vs previous release baseline: investigate before shipping.

---

## Phase 5 — Security Check

```bash
# iOS — check for hardcoded secrets
grep -rn "api_key\|secret\|password\|token" . \
  --include="*.swift" \
  --exclude-dir=".git" \
  | grep -v "// " \
  | grep -v "test\|Test\|mock\|Mock"

# Android — same
grep -rn "api_key\|secret\|password\|token" . \
  --include="*.kt" \
  --exclude-dir=".git" \
  | grep -v "//\|test\|Test"
```

- [ ] No hardcoded API keys, secrets, or credentials
- [ ] SSL pinning active for production endpoints (if implemented)
- [ ] Sensitive data not logged (search for `print`/`Log.d` with user data)
- [ ] HTTP (non-HTTPS) endpoints not used in prod config
- [ ] Keychain / Keystore used for sensitive storage (not UserDefaults/SharedPreferences)

---

## Phase 6 — Store Listing Verification

### iOS — App Store Connect

- [ ] App name matches the build
- [ ] Version number and build number correct
- [ ] Release notes written (language-specific)
- [ ] Screenshots current (no old UI)
- [ ] Privacy policy URL live and accessible
- [ ] Age rating correct
- [ ] Content rights declared
- [ ] Export compliance answered
- [ ] TestFlight beta group tested this exact build

### Android — Play Console

- [ ] Version name and version code correct
- [ ] Release notes written (language-specific)
- [ ] Store listing screenshots current
- [ ] Privacy policy URL live
- [ ] Content rating questionnaire up to date
- [ ] App signing key matches (never change after first upload)
- [ ] Internal testing track approved before promoting to production

---

## Phase 7 — Final Build

### iOS — Archive and validate

```bash
xcodebuild archive \
  -workspace App.xcworkspace \
  -scheme App \
  -configuration Release \
  -archivePath build/App.xcarchive

xcodebuild -exportArchive \
  -archivePath build/App.xcarchive \
  -exportPath build/ \
  -exportOptionsPlist ExportOptions.plist
```

Validate in Xcode Organizer → Validate App before uploading.

### Android — Sign and verify

```bash
./gradlew :app:bundleProdRelease

# Verify signing
bundletool validate --bundle=app-prod-release.aab
```

---

## Release Decision Gate

**All of the following must be true before submitting:**

- [ ] Phase 1: Build green, 0 errors
- [ ] Phase 2: Real device testing complete on minimum 2 devices
- [ ] Phase 3: VoiceOver / TalkBack walkthrough done
- [ ] Phase 4: Performance meets baseline
- [ ] Phase 5: Security grep returns 0 matches in production code
- [ ] Phase 6: Store listing reviewed and accurate
- [ ] Phase 7: Archive/AAB validated

If any gate fails: **do not submit**. Fix, re-run the affected phases, then proceed.
