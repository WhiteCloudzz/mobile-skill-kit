---
name: ios-deeplink
description: Design and implement iOS deep links and universal links. URL scheme definition,
             Universal Links (apple-app-site-association), SceneDelegate/AppDelegate
             handling, DeepLinkRouter architecture, Coordinator integration, SwiftUI
             onOpenURL, deep link testing. Use when adding a new deep link, designing a
             sharing feature, or handling push notification launch flows.
argument-hint: "[which deep link or flow: circle sharing, prayer times, onboarding, etc.]"
---

# Deep Link & Universal Link Reference

## CORE PRINCIPLES

1. **Every deep link URL is validated** — source and format checking is mandatory
2. **Router has single responsibility** — parsing the URL is the router's job, navigating is the coordinator's
3. **Universal Link > URL Scheme** — falls back to web if the app is not in the App Store
4. **Push notification deep link** — the URL in userInfo passes through the same router
5. **Wait until state is ready** — links that arrive while the app is loading queue up

---

## SECTION 1 — URL SCHEME

### Info.plist Definition

```xml
<key>CFBundleURLTypes</key>
<array>
    <dict>
        <key>CFBundleURLName</key>
        <string>com.nurever.app</string>
        <key>CFBundleURLSchemes</key>
        <array>
            <string>nurever</string>
        </array>
    </dict>
</array>
```

**Example URLs:**
```
nurever://circles/abc123
nurever://prayer-times
nurever://dhikr/pack
nurever://settings/notifications
nurever://onboarding?step=2
```

---

## SECTION 2 — UNIVERSAL LINKS

### Entitlement (Associated Domains)

```xml
<!-- Nurever.entitlements -->
<key>com.apple.developer.associated-domains</key>
<array>
    <string>applinks:nurever.app</string>
    <string>applinks:www.nurever.app</string>
</array>
```

### apple-app-site-association (AASA)

```json
{
    "applinks": {
        "details": [
            {
                "appIDs": ["TEAMID.com.nurever.app"],
                "components": [
                    {
                        "/": "/circles/*",
                        "comment": "Circle detail pages"
                    },
                    {
                        "/": "/prayer-times",
                        "comment": "Prayer times"
                    },
                    {
                        "/": "/share/*",
                        "comment": "Share links"
                    }
                ]
            }
        ]
    },
    "webcredentials": {
        "apps": ["TEAMID.com.nurever.app"]
    }
}
```

**Server requirements:**
```
URL: https://nurever.app/.well-known/apple-app-site-association
Content-Type: application/json
HTTPS required — no redirects
Cache-Control: max-age=3600
```

---

## SECTION 3 — DEEP LINK ROUTER

### Route Enum

```swift
enum DeepLink: Equatable {
    case circleDetail(id: String)
    case createCircle
    case prayerTimes
    case prayerDetail(name: String)
    case dhikrPack
    case settings(section: SettingsSection?)
    case shareCircle(id: String)

    enum SettingsSection: String {
        case notifications
        case language
        case premium
    }
}
```

### URL Parser

```swift
struct DeepLinkParser {
    // URL Scheme: nurever://circles/abc123
    // Universal Link: https://nurever.app/circles/abc123
    static func parse(_ url: URL) -> DeepLink? {
        let isUniversal = url.scheme == "https" && url.host?.contains("nurever.app") == true
        let isCustom = url.scheme == "nurever"
        guard isUniversal || isCustom else { return nil }

        let path = url.path
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let queryItems = components?.queryItems ?? []

        func query(_ key: String) -> String? {
            queryItems.first(where: { $0.name == key })?.value
        }

        // /circles/{id}
        if let id = validatedId(path, prefix: "/circles/") {
            return .circleDetail(id: id)
        }

        // /circles (create)
        if path == "/circles" && url.host == "create" {
            return .createCircle
        }

        // /prayer-times
        if path == "/prayer-times" {
            if let name = query("prayer") {
                return .prayerDetail(name: name)
            }
            return .prayerTimes
        }

        // /settings?section=notifications
        if path == "/settings" {
            let section = query("section").flatMap(DeepLink.SettingsSection.init)
            return .settings(section: section)
        }

        // /share/circles/{id}
        if let id = validatedId(path, prefix: "/share/circles/") {
            return .shareCircle(id: id)
        }

        return nil
    }

    private static func pathComponent(_ path: String, prefix: String) -> String? {
        guard path.hasPrefix(prefix) else { return nil }
        let component = String(path.dropFirst(prefix.count))
        guard !component.isEmpty else { return nil }
        return component
    }

    // ID format validation — prevents injection and path traversal
    private static func validatedId(_ path: String, prefix: String) -> String? {
        guard let component = pathComponent(path, prefix: prefix) else { return nil }
        guard component.range(of: "^[a-zA-Z0-9_-]{1,50}$", options: .regularExpression) != nil else {
            return nil
        }
        return component
    }
}
```

---

## SECTION 4 — APPLICATION INTEGRATION

### SceneDelegate (UIKit)

```swift
final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    private var appCoordinator: AppCoordinator?
    // Links that arrive before the app is ready are queued
    private var pendingDeepLink: DeepLink?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession,
               options connectionOptions: UIScene.ConnectionOptions) {
        // Cold start — store launch URL, process once app is ready
        if let url = connectionOptions.urlContexts.first?.url {
            pendingDeepLink = DeepLinkParser.parse(url)
        } else if let activity = connectionOptions.userActivities.first,
                  let url = activity.webpageURL {
            pendingDeepLink = DeepLinkParser.parse(url)
        }
        setupApp(scene: scene)
    }

    private func setupApp(scene: UIScene) {
        guard let windowScene = scene as? UIWindowScene else { return }
        let nav = UINavigationController()
        let coordinator = AppCoordinator(navigationController: nav, container: .shared)
        coordinator.onReady = { [weak self] in
            // App is ready — process the pending link
            if let link = self?.pendingDeepLink {
                self?.pendingDeepLink = nil
                coordinator.handle(deepLink: link)
            }
        }
        appCoordinator = coordinator
        coordinator.start()
        window = UIWindow(windowScene: windowScene)
        window?.rootViewController = nav
        window?.makeKeyAndVisible()
    }

    // URL Scheme received while app is open
    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        guard let url = URLContexts.first?.url,
              let link = DeepLinkParser.parse(url) else { return }
        appCoordinator?.handle(deepLink: link)
    }

    // Universal Link (NSUserActivity)
    func scene(_ scene: UIScene, continue userActivity: NSUserActivity) {
        guard userActivity.activityType == NSUserActivityTypeBrowsingWeb,
              let url = userActivity.webpageURL,
              let link = DeepLinkParser.parse(url) else { return }
        appCoordinator?.handle(deepLink: link)
    }
}
```

### AppCoordinator — Deep Link Handling

```swift
// Weak references in AppCoordinator are defined in ios-navigation skill:
// mainTab, mainTab?.circlesCoordinator, mainTab?.prayerCoordinator, mainTab?.settingsCoordinator
extension AppCoordinator {
    func handle(deepLink: DeepLink) {
        // If main flow is not loaded, load it first, then continue when ready
        guard let tab = mainTab else {
            onReady = { [weak self] in self?.handle(deepLink: deepLink) }
            showMain()
            return
        }

        switch deepLink {
        case .circleDetail(let id):
            tab.showTab(.circles)
            tab.circlesCoordinator?.showCircle(id: id)

        case .createCircle:
            tab.showTab(.circles)
            tab.circlesCoordinator?.showCreateCircle()

        case .prayerTimes:
            tab.showTab(.prayerTimes)

        case .prayerDetail(let name):
            tab.showTab(.prayerTimes)
            tab.prayerCoordinator?.showDetail(prayerName: name)

        case .settings(let section):
            tab.showTab(.settings)
            tab.settingsCoordinator?.navigate(to: section)

        case .shareCircle(let id):
            tab.showTab(.circles)
            tab.circlesCoordinator?.showCircle(id: id)

        case .dhikrPack:
            tab.showTab(.prayerTimes)
            // Open IAP paywall — see ios-iap skill
        }
    }
}
```

### SwiftUI onOpenURL

```swift
@main
struct NureverApp: App {
    @State private var navState = AppNavigationState()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(navState)
                .onOpenURL { url in
                    guard let link = DeepLinkParser.parse(url) else { return }
                    handle(link)
                }
        }
    }

    private func handle(_ link: DeepLink) {
        switch link {
        case .circleDetail(let id):
            navState.path.append(AppRoute.circleDetail(circleId: id))
        case .prayerTimes:
            navState.selectedTab = .prayerTimes
        case .settings(let section):
            navState.selectedTab = .settings
            if let section { navState.path.append(AppRoute.settings(section: section)) }
        default:
            break
        }
    }
}
```

---

## SECTION 5 — SHARE LINK GENERATION

```swift
// Circle share link — prefer universal link
struct ShareLinkBuilder {
    static func circleLink(id: String) -> URL {
        URL(string: "https://nurever.app/circles/\(id)")!
    }

    static func prayerTimesLink() -> URL {
        URL(string: "https://nurever.app/prayer-times")!
    }
}

// SwiftUI ShareSheet
struct CircleDetailView: View {
    let circle: Circle
    @State private var showShare = false

    var body: some View {
        VStack {
            // ...
            Button(L("common.share")) { showShare = true }
        }
        .sheet(isPresented: $showShare) {
            ShareLink(
                item: ShareLinkBuilder.circleLink(id: circle.id),
                subject: Text(circle.name),
                message: Text(L("circle.share.message"))
            )
        }
    }
}

// UIKit ShareSheet
func shareCircle(_ circle: Circle) {
    let url = ShareLinkBuilder.circleLink(id: circle.id)
    let items: [Any] = [circle.name, url]
    let vc = UIActivityViewController(activityItems: items, applicationActivities: nil)
    vc.popoverPresentationController?.barButtonItem = navigationItem.rightBarButtonItem
    present(vc, animated: true)
}
```

---

## SECTION 6 — PUSH NOTIFICATION DEEP LINK

```swift
// FCM payload format
// {
//   "notification": { "title": "...", "body": "..." },
//   "data": { "deeplink": "nurever://circles/abc123" }
// }

// In UNUserNotificationCenterDelegate
func userNotificationCenter(_ center: UNUserNotificationCenter,
                             didReceive response: UNNotificationResponse) async {
    let userInfo = response.notification.request.content.userInfo
    if let deeplinkString = userInfo["deeplink"] as? String,
       let url = URL(string: deeplinkString),
       let link = DeepLinkParser.parse(url) {
        // Navigate on main thread
        await MainActor.run {
            appCoordinator?.handle(deepLink: link)
        }
    }
}
```

---

## SECTION 7 — TESTING

```swift
// Parser unit test
final class DeepLinkParserTests: XCTestCase {
    func test_parse_circleURL_returnsCircleDetail() {
        let url = URL(string: "nurever://circles/abc-123")!
        XCTAssertEqual(DeepLinkParser.parse(url), .circleDetail(id: "abc-123"))
    }

    func test_parse_universalLink_circleURL_returnsCircleDetail() {
        let url = URL(string: "https://nurever.app/circles/xyz")!
        XCTAssertEqual(DeepLinkParser.parse(url), .circleDetail(id: "xyz"))
    }

    func test_parse_unknownURL_returnsNil() {
        let url = URL(string: "nurever://unknown/path")!
        XCTAssertNil(DeepLinkParser.parse(url))
    }

    func test_parse_settingsWithSection_returnsCorrectSection() {
        let url = URL(string: "nurever://settings?section=notifications")!
        XCTAssertEqual(DeepLinkParser.parse(url), .settings(section: .notifications))
    }
}

// Test in simulator: xcrun simctl openurl booted "nurever://circles/test-id"
// In terminal: open "nurever://prayer-times"
```

---

## ANTI-PATTERN LIST

```swift
// ❌ Not validating URL source
func scene(_ scene: UIScene, openURLContexts contexts: Set<UIOpenURLContext>) {
    let url = contexts.first!.url
    navigate(to: url) // ❌ no source check — a malicious app can open links
}
// → use DeepLinkParser with whitelist validation

// ❌ Direct string manipulation on path
let id = url.pathComponents[2] // ❌ index shifts, crash risk
// → use pathComponent(prefix:) helper

// ❌ Processing deep link before app is ready
func application(_ app: UIApplication, open url: URL, ...) {
    coordinator.handle(deepLink: DeepLinkParser.parse(url)) // ❌ coordinator may be nil
}
// → add to pendingDeepLink queue, process when ready

// ❌ Using URL Scheme as the only source — user gets an error if app is not installed
// → Universal Link is primary, URL Scheme is fallback

// ❌ Sensitive data in URL
nurever://payment?cardNumber=1234... // ❌ visible in logs
// → use ID, load details inside the app
```

---

## TASK

$ARGUMENTS
