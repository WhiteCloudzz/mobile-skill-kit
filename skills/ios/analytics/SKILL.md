---
name: ios-analytics
description: Set up and use iOS analytics and crash reporting. Firebase Analytics event
             design, event/property naming, AnalyticsService architecture, user
             property management, Crashlytics non-fatal error logging, structured
             logging with os_log. Use when adding new events, tracking crashes, or
             understanding user behavior.
argument-hint: "[what to track: event, crash, user property, etc.]"
---

# Analytics & Crash Reporting Reference

## CORE PRINCIPLES

1. **Analytics service behind a protocol** — Firebase is not called directly; keeps it testable
2. **Event names in snake_case, noun_verb** — `circle_created`, `prayer_viewed`
3. **Max 25 parameters per event, max 100 characters per parameter**
4. **No PII in events** — names, emails, and national IDs never go to Firebase
5. **Non-fatal crashes are logged** — report to Crashlytics even if the user doesn't see it
6. **os_log for logging, Analytics for tracking** — never mix the two

---

## SECTION 1 — ANALYTICS SERVICE ARCHITECTURE

### Protocol

```swift
protocol AnalyticsServiceProtocol {
    func log(event: AnalyticsEvent)
    func set(userProperty: UserProperty)
    func set(userId: String?)
}

// Multiple provider support — Firebase + other services can be added
final class AnalyticsService: AnalyticsServiceProtocol {
    private let providers: [AnalyticsServiceProtocol]

    static let shared = AnalyticsService(providers: [
        FirebaseAnalyticsProvider(),
        // MixpanelProvider(), // can be added later
    ])

    init(providers: [AnalyticsServiceProtocol]) {
        self.providers = providers
    }

    func log(event: AnalyticsEvent) {
        providers.forEach { $0.log(event: event) }
    }

    func set(userProperty: UserProperty) {
        providers.forEach { $0.set(userProperty: userProperty) }
    }

    func set(userId: String?) {
        providers.forEach { $0.set(userId: userId) }
    }
}
```

### Firebase Provider

```swift
import FirebaseAnalytics

final class FirebaseAnalyticsProvider: AnalyticsServiceProtocol {
    func log(event: AnalyticsEvent) {
        Analytics.logEvent(event.name, parameters: event.parameters)
    }

    func set(userProperty: UserProperty) {
        Analytics.setUserProperty(userProperty.value, forName: userProperty.key)
    }

    func set(userId: String?) {
        Analytics.setUserID(userId)
    }
}

// Test/Debug Mock
final class MockAnalyticsProvider: AnalyticsServiceProtocol {
    var loggedEvents: [AnalyticsEvent] = []
    var userProperties: [String: String?] = [:]

    func log(event: AnalyticsEvent)          { loggedEvents.append(event) }
    func set(userProperty: UserProperty)     { userProperties[userProperty.key] = userProperty.value }
    func set(userId: String?)                { }
}
```

---

## SECTION 2 — EVENT DESIGN

### Event Enum

```swift
// Each event type is defined with its own parameters
enum AnalyticsEvent {
    // User
    case userRegistered(method: String)
    case userLoggedIn(method: String)
    case userLoggedOut

    // Prayer Times
    case prayerTimesViewed(city: String)
    case prayerTimeNotificationSet(prayer: String, minutesBefore: Int)
    case prayerTimeNotificationCancelled(prayer: String)

    // Circles
    case circleViewed(circleId: String, memberCount: Int)
    case circleCreated(isPublic: Bool)
    case circleJoined(method: String) // "invite_link", "search", "qr_code"
    case circleLeft(circleId: String)
    case circleShared(method: String) // "copy_link", "message", "social"

    // Dhikr
    case dhikrSessionStarted(dhikrName: String, target: Int)
    case dhikrSessionCompleted(dhikrName: String, count: Int, durationSeconds: Int)

    // Premium
    case paywallViewed(source: String)     // "feature_gate", "settings", "deep_link"
    case paywallClosed(source: String)
    case purchaseStarted(productId: String)
    case purchaseCompleted(productId: String, price: Decimal, currency: String)
    case purchaseFailed(productId: String, reason: String)
    case purchaseRestored

    // Error
    case errorOccurred(code: String, screen: String)
}

extension AnalyticsEvent {
    var name: String {
        switch self {
        case .userRegistered:             return "user_registered"
        case .userLoggedIn:               return "user_logged_in"
        case .userLoggedOut:              return "user_logged_out"
        case .prayerTimesViewed:          return "prayer_times_viewed"
        case .prayerTimeNotificationSet:  return "prayer_notification_set"
        case .prayerTimeNotificationCancelled: return "prayer_notification_cancelled"
        case .circleViewed:               return "circle_viewed"
        case .circleCreated:              return "circle_created"
        case .circleJoined:               return "circle_joined"
        case .circleLeft:                 return "circle_left"
        case .circleShared:               return "circle_shared"
        case .dhikrSessionStarted:        return "dhikr_session_started"
        case .dhikrSessionCompleted:      return "dhikr_session_completed"
        case .paywallViewed:              return "paywall_viewed"
        case .paywallClosed:              return "paywall_closed"
        case .purchaseStarted:            return "purchase_started"
        case .purchaseCompleted:          return "purchase_completed"
        case .purchaseFailed:             return "purchase_failed"
        case .purchaseRestored:           return "purchase_restored"
        case .errorOccurred:              return "error_occurred"
        }
    }

    var parameters: [String: Any]? {
        switch self {
        case .userRegistered(let method):
            return ["method": method]
        case .userLoggedIn(let method):
            return ["method": method]
        case .userLoggedOut:
            return nil
        case .prayerTimesViewed(let city):
            return ["city": city]
        case .prayerTimeNotificationSet(let prayer, let minutes):
            return ["prayer": prayer, "minutes_before": minutes]
        case .prayerTimeNotificationCancelled(let prayer):
            return ["prayer": prayer]
        case .circleViewed(let id, let count):
            return ["circle_id": id, "member_count": count]
        case .circleCreated(let isPublic):
            return ["is_public": isPublic]
        case .circleJoined(let method):
            return ["method": method]
        case .circleLeft(let id):
            return ["circle_id": id]
        case .circleShared(let method):
            return ["method": method]
        case .dhikrSessionStarted(let name, let target):
            return ["dhikr_name": name, "target": target]
        case .dhikrSessionCompleted(let name, let count, let duration):
            return ["dhikr_name": name, "count": count, "duration_seconds": duration]
        case .paywallViewed(let source), .paywallClosed(let source):
            return ["source": source]
        case .purchaseStarted(let id):
            return ["product_id": id]
        case .purchaseCompleted(let id, let price, let currency):
            return ["product_id": id, "price": NSDecimalNumber(decimal: price).doubleValue, "currency": currency]
        case .purchaseFailed(let id, let reason):
            return ["product_id": id, "reason": reason]
        case .purchaseRestored:
            return nil
        case .errorOccurred(let code, let screen):
            return ["error_code": code, "screen": screen]
        }
    }
}
```

---

## SECTION 3 — USER PROPERTY

```swift
enum UserProperty {
    case premiumStatus(Bool)
    case language(String)
    case notificationsEnabled(Bool)
    case prayerCity(String)
    case accountCreatedDaysAgo(Int)

    var key: String {
        switch self {
        case .premiumStatus:          return "is_premium"
        case .language:               return "app_language"
        case .notificationsEnabled:   return "notifications_enabled"
        case .prayerCity:             return "prayer_city"
        case .accountCreatedDaysAgo:  return "account_age_days"
        }
    }

    var value: String? {
        switch self {
        case .premiumStatus(let v):         return v ? "true" : "false"
        case .language(let v):              return v
        case .notificationsEnabled(let v):  return v ? "true" : "false"
        case .prayerCity(let v):            return v
        case .accountCreatedDaysAgo(let v): return "\(v)"
        }
    }
}

// Update user properties on login
func onUserLoggedIn(user: User) {
    let analytics = AnalyticsService.shared
    analytics.set(userId: user.id)
    analytics.set(userProperty: .premiumStatus(user.isPremium))
    analytics.set(userProperty: .language(Locale.current.language.languageCode?.identifier ?? "unknown"))
}

// Clear on logout
func onUserLoggedOut() {
    let analytics = AnalyticsService.shared
    analytics.set(userId: nil)
}
```

---

## SECTION 4 — VIEWMODEL INTEGRATION

```swift
// Inject analytics into ViewModel
@MainActor
final class CircleDetailViewModel: ObservableObject {
    private let circle: Circle
    private let analytics: AnalyticsServiceProtocol

    init(circle: Circle, analytics: AnalyticsServiceProtocol = AnalyticsService.shared) {
        self.circle = circle
        self.analytics = analytics
    }

    func onAppear() {
        analytics.log(event: .circleViewed(
            circleId: circle.id,
            memberCount: circle.memberIds.count
        ))
    }

    func onShareTapped() {
        analytics.log(event: .circleShared(method: "copy_link"))
    }
}

// Testable
final class CircleDetailViewModelTests: XCTestCase {
    func test_onAppear_logsCircleViewedEvent() {
        let mockAnalytics = MockAnalyticsProvider()
        let sut = CircleDetailViewModel(circle: .fixture(), analytics: mockAnalytics)

        sut.onAppear()

        XCTAssertEqual(mockAnalytics.loggedEvents.count, 1)
        XCTAssertEqual(mockAnalytics.loggedEvents.first?.name, "circle_viewed")
    }
}
```

---

## SECTION 5 — CRASHLYTICS

```swift
import FirebaseCrashlytics

final class CrashlyticsService {
    static let shared = CrashlyticsService()

    // Set user identifier (not PII — anonymous ID)
    func set(userId: String?) {
        Crashlytics.crashlytics().setUserID(userId ?? "")
    }

    // Custom key — crash report context
    func set(key: String, value: String) {
        Crashlytics.crashlytics().setCustomValue(value, forKey: key)
    }

    // Non-fatal error — invisible to user but reported to Crashlytics
    func record(error: Error, context: [String: Any] = [:]) {
        var userInfo = context.mapValues { "\($0)" }
        userInfo["timestamp"] = ISO8601DateFormatter().string(from: Date())

        let nsError = NSError(
            domain: (error as NSError).domain,
            code: (error as NSError).code,
            userInfo: userInfo
        )
        Crashlytics.crashlytics().record(error: nsError)
    }

    // Breadcrumb — log what happened before a crash
    func log(_ message: String) {
        Crashlytics.crashlytics().log(message)
    }
}

// Usage — in service layer
final class CircleService {
    func fetchCircle(id: String) async throws -> Circle {
        do {
            return try await repository.fetch(id: id)
        } catch {
            // Network error → non-fatal
            CrashlyticsService.shared.record(error: error, context: [
                "circle_id": id,
                "action": "fetch_circle"
            ])
            throw error
        }
    }
}
```

---

## SECTION 6 — OS_LOG (In-App Logging)

```swift
import OSLog

// Logger per module/layer
extension Logger {
    static let network    = Logger(subsystem: "com.nurever.app", category: "Network")
    static let database   = Logger(subsystem: "com.nurever.app", category: "Database")
    static let auth       = Logger(subsystem: "com.nurever.app", category: "Auth")
    static let ui         = Logger(subsystem: "com.nurever.app", category: "UI")
    static let background = Logger(subsystem: "com.nurever.app", category: "Background")
}

// Usage
final class NetworkClient {
    func get<T: Decodable>(endpoint: Endpoint) async throws -> T {
        Logger.network.debug("Request: \(endpoint.path)")
        do {
            let result: T = try await performRequest(endpoint: endpoint)
            Logger.network.info("Response: \(endpoint.path) ✓")
            return result
        } catch {
            Logger.network.error("Error: \(endpoint.path) — \(error.localizedDescription)")
            throw error
        }
    }
}

// Log levels
// .debug   — visible only in debug builds, absent in production
// .info    — general information
// .notice  — important state change
// .warning — issue present but execution continues
// .error   — error, action may be required
// .fault   — critical error, system level

// Monitoring in Terminal:
// log stream --predicate 'subsystem == "com.nurever.app"'
// log stream --predicate 'category == "Network"' --level debug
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
  circle_view_event    — "event" suffix is unnecessary
  circle_displayed     — not in noun_verb format
  clicked_circle       — action should not come first

Parameter rules:
  snake_case, max 40-character key, max 100-character value
  Send numbers as numbers — not "5" but 5
  Booleans as "true"/"false" strings — Firebase does not accept booleans
  Dates: ISO8601 string
```

---

## ANTI-PATTERN LIST

```swift
// ❌ Call Firebase directly
Analytics.logEvent("circle_viewed", parameters: nil) // ❌ not testable, not changeable
// → route through the AnalyticsService protocol

// ❌ Add PII to event parameters
analytics.log(event: .userRegistered(email: user.email)) // ❌ GDPR/privacy violation
// → send only anonymous IDs and behavioral data

// ❌ Log on every line
Logger.ui.debug("Button frame: \(button.frame)") // ❌ noise
// → log only meaningful state changes

// ❌ Logging with print
print("User logged in") // ❌ runs in release builds too, invisible in Console
// → use Logger

// ❌ Log a fatal error as non-fatal
Crashlytics.crashlytics().record(error: criticalAuthError) // ❌ silently swallowing
// → fatal = fatalError or show to user, non-fatal = truly recoverable errors

// ❌ Adding a version to the event name
"circle_viewed_v2" // ❌ — versioning in Firebase is done via parameters, not event_name
// → "circle_viewed" + parameters["app_version"]
```

---

## TASK

$ARGUMENTS
