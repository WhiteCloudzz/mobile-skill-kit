---
name: ios-store-submission
description: Guide for submitting an iOS app to the App Store via App Store Connect.
             Covers metadata, screenshots, age rating, review notes, staged rollout,
             and common rejection reasons.
context: fork
argument-hint: "[app name and any submission notes]"
---

# iOS App Store Submission

**Task:** $ARGUMENTS

---

## STEP 1 — PRE-SUBMISSION CHECKLIST

Before opening App Store Connect, verify locally:

```
☐ Archive builds without warnings: Product → Archive (Xcode)
☐ All capabilities match between Xcode and App Store Connect (Push, Sign in with Apple, etc.)
☐ Info.plist has NSUsageDescription for every permission used
☐ No private API usage: `grep -r "_private\|UIApplication.shared.openURL" Sources/`
☐ Minimum deployment target matches App Store Connect setting
☐ App icon: 1024×1024 PNG, no alpha channel, no rounded corners
☐ Launch screen present (required since iOS 16)
☐ Localization: all .strings files complete for supported languages
```

---

## STEP 2 — APP STORE CONNECT METADATA

### App Information
- **Name:** Max 30 characters. Localizable.
- **Subtitle:** Max 30 characters. Shown below name in search. Use for discoverability.
- **Bundle ID:** Must match Xcode exactly. Cannot change after first submission.
- **SKU:** Internal identifier. Cannot change. Usually reverse-domain + app name.
- **Primary Language:** Set before first submission. Cannot change.

### Version Information (per version)
- **Description:** Max 4000 characters. First 3 lines visible without "More." Lead with value proposition.
- **Keywords:** Max 100 characters total. Comma-separated. No spaces after commas. No duplicates with name/subtitle.
- **Promotional Text:** Max 170 characters. Updateable without new review. Use for time-sensitive offers.
- **Support URL:** Must be live and reachable.
- **Marketing URL:** Optional but recommended.
- **Copyright:** Format: `© 2026 Company Name`

### What's New
- Required for updates.
- Max 4000 characters.
- Be specific: "Fixed login crash on iOS 17.4" beats "Bug fixes and improvements."

---

## STEP 3 — SCREENSHOTS

### Required Sizes
| Device | Size | Required |
|--------|------|----------|
| iPhone 6.9" (iPhone 16 Pro Max) | 1320×2868 or 1290×2796 | ✅ Required |
| iPhone 6.5" (iPhone 14 Plus) | 1284×2778 or 1242×2688 | ✅ Required |
| iPhone 5.5" (iPhone 8 Plus) | 1242×2208 | Optional if 6.5" present |
| iPad Pro 13" (M4) | 2064×2752 or 2048×2732 | Required if iPad supported |
| iPad Pro 12.9" (3rd gen) | 2048×2732 | Optional if 13" present |

### Screenshot Best Practices
- Max 10 screenshots per device family.
- First screenshot is the most important (search results show 1-3).
- Add device frames or lifestyle imagery — plain UI converts worse.
- Localize screenshots for each language.
- App Preview videos: 15–30 seconds, autoplay without sound in search.

```bash
# Generate simulator screenshots programmatically
xcodebuild -scheme AppName -destination 'platform=iOS Simulator,name=iPhone 16 Pro Max' test -testPlan Screenshots
```

---

## STEP 4 — AGE RATING

Answer the content questionnaire honestly. Key thresholds:

| Content | Rating impact |
|---------|--------------|
| Cartoon violence | 4+ → 9+ |
| Realistic violence | 9+ → 12+ → 17+ |
| Sexual content (suggestive) | 12+ |
| Sexual content (explicit) | 17+ |
| Gambling (real money) | 17+ |
| Unrestricted web access | 17+ |
| User-generated content without moderation | 17+ |

If app has UGC → must implement reporting mechanism and state moderation policy.

---

## STEP 5 — APP REVIEW NOTES

Always fill in. Reviewers read this. Include:

```
Test Account:
  Email: reviewer@example.com
  Password: ReviewPass123!

Features requiring account:
  - Premium subscription: Use sandbox test account above
  - [Feature X]: Navigate to Settings → [Section]

Special instructions:
  - Location permission required for [Feature Y] — please allow when prompted
  - App uses [hardware/service] — [explain if not obvious]
```

If app uses hardware unavailable to reviewers (e.g., CarPlay, NFC), provide video demo.

---

## STEP 6 — PRICING & AVAILABILITY

- **Price:** Set in App Store Connect → Pricing and Availability.
- **Availability:** Select territories. Default is all.
- **Pre-orders:** Can set release date up to 180 days out.
- **Age restriction:** Can restrict to 17+ if needed regardless of content rating.

### In-App Purchases
All IAPs must be submitted alongside the first app version that uses them.
- Subscription → set renewal period and free trial in App Store Connect.
- Consumable → no additional metadata needed beyond price.
- Non-consumable → add clear description; reviewers will test purchase flow.

---

## STEP 7 — SUBMISSION

```
App Store Connect → Apps → [App] → [Version] → Submit for Review
```

Submission options:
- **Manually release:** Hold after approval, release when ready.
- **Automatically release:** Goes live immediately after approval.
- **Scheduled release:** Set a specific date/time (UTC).
- **Phased release:** Roll out to 1% → 2% → 5% → 10% → 20% → 50% → 100% over 7 days.

---

## STEP 8 — COMMON REJECTION REASONS & FIXES

| Rejection reason | Fix |
|-----------------|-----|
| 2.1 Performance: App crashes | Fix crash. Attach symbolicated crash log in response. |
| 2.3.3 Placeholder content | Remove all "Lorem ipsum" / empty states |
| 3.1.1 In-app purchase bypass | Remove any external payment link/mention |
| 4.0 Design: Broken UI | Test on all required device sizes |
| 4.2.2 Minimum functionality | Add more content; single-screen apps often rejected |
| 4.3 Spam | Must differ meaningfully from existing apps |
| 5.1.1 Privacy: Data collection | Add/fix Privacy Nutrition Labels and NSUsageDescriptions |
| 5.1.2 Privacy: Data use | Privacy Policy URL must be live |

### Responding to Rejection
1. Read full rejection message carefully.
2. Reply in Resolution Center (don't resubmit without responding).
3. Be specific: "We fixed X by doing Y in version Z."
4. If you disagree: use "Appeal" — state Guideline number and reasoning.

---

## STEP 9 — POST-SUBMISSION

After approval:
- Monitor Crashlytics for version-specific crashes.
- Watch ratings — respond to negative reviews within 24h when possible.
- Set up App Store Connect notifications for review status changes.
- Enable phased release for major updates.

### TestFlight for Staged QA
```
# Export for TestFlight from Xcode Organizer → Distribute → TestFlight
# Or via Fastlane:
fastlane pilot upload --ipa path/to/App.ipa
```

Internal testers: available immediately after upload.
External testers: require review (usually <24h for TestFlight).
