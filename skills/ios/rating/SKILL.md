---
name: ios-rating
description: Implement in-app rating prompts using SKStoreReviewRequest.
             Covers trigger timing strategy, request frequency limits,
             and correct placement to maximize ratings without violating App Store guidelines.
context: fork
argument-hint: "[project directory]"
---

# iOS In-App Rating

**Task:** $ARGUMENTS

---

## OVERVIEW

Apple controls the actual rating dialog — the app cannot force it to appear.
`SKStoreReviewRequest.requestReview()` asks the system to show it; the system may decline based on frequency limits (max 3 times per 365 days, per app version).

**Rules:**
- Never ask after a negative interaction.
- Never block the user from the app until they rate.
- Never show a custom "Do you like our app?" dialog first — App Store guideline violation.
- Request from a meaningful positive moment (task completed, session milestone, etc.).

---

## STEP 1 — ADD STOREKIT

```
Xcode → [Target] → Signing & Capabilities → + Capability → StoreKit
```

No external package needed — StoreKit is a system framework.

---

## STEP 2 — REVIEW MANAGER

```swift
// Core/ReviewManager.swift
import StoreKit
import SwiftUI

@MainActor
final class ReviewManager: ObservableObject {
    static let shared = ReviewManager()
    private init() {}

    private let minimumSessionsBeforeRequest = 3
    private let minimumDaysBetweenRequests = 90

    private var sessionCount: Int {
        get { UserDefaults.standard.integer(forKey: "reviewSessionCount") }
        set { UserDefaults.standard.set(newValue, forKey: "reviewSessionCount") }
    }

    private var lastRequestDate: Date? {
        get { UserDefaults.standard.object(forKey: "reviewLastRequestDate") as? Date }
        set { UserDefaults.standard.set(newValue, forKey: "reviewLastRequestDate") }
    }

    func recordSession() {
        sessionCount += 1
    }

    func requestReviewIfAppropriate(in scene: UIWindowScene? = nil) {
        guard sessionCount >= minimumSessionsBeforeRequest else { return }

        if let last = lastRequestDate {
            let daysSinceLast = Calendar.current.dateComponents([.day], from: last, to: .now).day ?? 0
            guard daysSinceLast >= minimumDaysBetweenRequests else { return }
        }

        if let scene {
            SKStoreReviewController.requestReview(in: scene)
        } else if let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive }) {
            SKStoreReviewController.requestReview(in: scene)
        }

        lastRequestDate = .now
    }
}
```

---

## STEP 3 — SWIFTUI USAGE

```swift
// In a View where a positive moment occurs (e.g., task completed screen)
import SwiftUI
import StoreKit

struct TaskCompletedView: View {
    @Environment(\.requestReview) private var requestReview  // iOS 16+ preferred API

    var body: some View {
        VStack {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
                .font(.system(size: 72))
            Text("Task completed!")
        }
        .onAppear {
            // iOS 16+ environment-based request (preferred)
            requestReview()
        }
    }
}
```

```swift
// iOS 16+ preferred: @Environment(\.requestReview)
// iOS 15 and below: SKStoreReviewController.requestReview(in: scene)
```

---

## STEP 4 — SESSION TRACKING IN APP ENTRY POINT

```swift
// App/AppNameApp.swift
import SwiftUI

@main
struct AppNameApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
                .task {
                    ReviewManager.shared.recordSession()
                }
        }
    }
}
```

---

## STEP 5 — GOOD TRIGGER MOMENTS

| ✅ Good | ❌ Bad |
|--------|--------|
| After completing a task/goal | On first launch |
| After N successful sessions | After an error or crash |
| After reaching a milestone (level, streak) | After an in-app purchase |
| After a positive onboarding completion | In response to user frustration |
| After sharing content successfully | Mid-task flow interruption |

---

## STEP 6 — TESTFLIGHT / SANDBOX BEHAVIOR

The system dialog **does not appear** in:
- Simulator
- TestFlight builds
- Debug builds

To verify wiring during development:

```swift
// Only in DEBUG builds — remove before App Store submission
#if DEBUG
extension ReviewManager {
    func forceRequest() {
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first else { return }
        SKStoreReviewController.requestReview(in: scene)
    }
}
#endif
```

---

## STEP 7 — MANUAL RATING REDIRECT (FALLBACK)

If the user voluntarily wants to leave a review (e.g., tapping "Rate Us" in Settings):

```swift
// Core/ReviewManager.swift (addition)
func openAppStoreRatingPage(appID: String) {
    let urlString = "https://itunes.apple.com/app/id\(appID)?action=write-review"
    guard let url = URL(string: urlString) else { return }
    UIApplication.shared.open(url)
}
```

```swift
// In SettingsView
Button("Rate the App") {
    ReviewManager.shared.openAppStoreRatingPage(appID: "YOUR_APP_ID")
}
```

Do NOT use this as the primary rating mechanism — it must be a user-initiated action from a settings or about page.
