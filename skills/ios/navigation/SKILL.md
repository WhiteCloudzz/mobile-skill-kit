---
name: ios-navigation
description: Design and implement iOS app navigation. Coordinator pattern (UIKit),
             NavigationStack (SwiftUI), child coordinator hierarchy, coordinator with
             dependency injection, deep link routing and tab bar coordination.
             Use when adding a new screen, designing a flow, or writing transition logic.
argument-hint: "[which flow or screen: login, onboarding, main flow, etc.]"
---

# iOS Navigation Reference

## CORE PRINCIPLES

1. **ViewController/View does not know navigation logic** — it only signals via delegate/callback
2. **Coordinator manages transitions** — push, present, dismiss all happen in the coordinator
3. **Each flow has its own coordinator** — login, onboarding, main flow are separate
4. **DI container is in the coordinator** — dependencies are injected by the coordinator, not the VC
5. **Deep link falls to the coordinator** — the router forwards deep links to the correct coordinator

---

## SECTION 1 — COORDINATOR PATTERN (UIKit)

### Base Protocol

```swift
protocol Coordinator: AnyObject {
    var navigationController: UINavigationController { get }
    var childCoordinators: [Coordinator] { get set }
    func start()
}

extension Coordinator {
    func add(child: Coordinator) {
        childCoordinators.append(child)
    }

    func remove(child: Coordinator) {
        childCoordinators.removeAll { $0 === child }
    }
}
```

---

### AppCoordinator — Root Coordinator

```swift
final class AppCoordinator: Coordinator {
    let navigationController: UINavigationController
    var childCoordinators: [Coordinator] = []
    private let container: DependencyContainer

    // Weak references for deep link — prevents retain cycles
    var onReady: (() -> Void)?
    private(set) weak var mainTab: MainTabCoordinator?
    private(set) weak var circlesCoordinator: CirclesCoordinator?
    private(set) weak var prayerCoordinator: PrayerTimesCoordinator?
    private(set) weak var settingsCoordinator: SettingsCoordinator?

    init(navigationController: UINavigationController, container: DependencyContainer) {
        self.navigationController = navigationController
        self.container = container
    }

    func start() {
        if container.authService.isLoggedIn {
            showMain()
        } else {
            showOnboarding()
        }
    }

    private func showOnboarding() {
        let coordinator = OnboardingCoordinator(
            navigationController: navigationController,
            container: container
        )
        coordinator.onFinish = { [weak self] in
            self?.remove(child: coordinator)
            self?.showMain()
        }
        add(child: coordinator)
        coordinator.start()
    }

    private func showMain() {
        let coordinator = MainTabCoordinator(
            navigationController: navigationController,
            container: container
        )
        mainTab = coordinator
        add(child: coordinator)
        coordinator.start()
        onReady?()
        onReady = nil
    }
}
```

---

### Flow Coordinator (Example: Onboarding)

```swift
final class OnboardingCoordinator: Coordinator {
    let navigationController: UINavigationController
    var childCoordinators: [Coordinator] = []
    var onFinish: (() -> Void)?

    private let container: DependencyContainer

    init(navigationController: UINavigationController, container: DependencyContainer) {
        self.navigationController = navigationController
        self.container = container
    }

    func start() {
        showWelcome()
    }

    private func showWelcome() {
        let vm = WelcomeViewModel()
        let vc = WelcomeViewController(viewModel: vm)
        vc.onNext = { [weak self] in self?.showPermissions() }
        navigationController.setViewControllers([vc], animated: false)
    }

    private func showPermissions() {
        let vm = PermissionsViewModel(permissionService: container.permissionService)
        let vc = PermissionsViewController(viewModel: vm)
        vc.onFinish = { [weak self] in self?.finish() }
        navigationController.pushViewController(vc, animated: true)
    }

    private func finish() {
        onFinish?()
    }
}
```

---

### Tab Bar Coordinator

```swift
final class MainTabCoordinator: Coordinator {
    let navigationController: UINavigationController
    var childCoordinators: [Coordinator] = []
    private let container: DependencyContainer
    private weak var tabBarController: UITabBarController?

    // References held by AppCoordinator for deep link routing
    private(set) weak var prayerCoordinator: PrayerTimesCoordinator?
    private(set) weak var circlesCoordinator: CirclesCoordinator?
    private(set) weak var settingsCoordinator: SettingsCoordinator?

    func start() {
        let tabController = UITabBarController()

        let prayerNav = UINavigationController()
        let prayer = PrayerTimesCoordinator(navigationController: prayerNav, container: container)

        let circlesNav = UINavigationController()
        let circles = CirclesCoordinator(navigationController: circlesNav, container: container)

        let settingsNav = UINavigationController()
        let settings = SettingsCoordinator(navigationController: settingsNav, container: container)

        [prayer, circles, settings].forEach { add(child: $0); $0.start() }

        // Store weak references — for deep link routing
        prayerCoordinator  = prayer
        circlesCoordinator = circles
        settingsCoordinator = settings

        tabController.viewControllers = [prayerNav, circlesNav, settingsNav]
        tabBarController = tabController

        navigationController.setViewControllers([tabController], animated: false)
        navigationController.setNavigationBarHidden(true, animated: false)
    }

    // Deep link — switch to correct tab
    func showTab(_ tab: AppTab) {
        tabBarController?.selectedIndex = tab.rawValue
    }
}

enum AppTab: Int {
    case prayerTimes = 0
    case circles     = 1
    case settings    = 2
}
```

---

### Modal Presentation Pattern

```swift
// Modal flow in Coordinator
func showCreateCircle() {
    let nav = UINavigationController()
    let coordinator = CreateCircleCoordinator(
        navigationController: nav,
        container: container
    )
    coordinator.onFinish = { [weak self] circle in
        self?.navigationController.dismiss(animated: true)
        self?.remove(child: coordinator)
        self?.handleNewCircle(circle)
    }
    coordinator.onCancel = { [weak self] in
        self?.navigationController.dismiss(animated: true)
        self?.remove(child: coordinator)
    }
    add(child: coordinator)
    coordinator.start()
    navigationController.present(nav, animated: true)
}
```

---

### ViewController → Coordinator Communication

```swift
// Callback in ViewController — does not know about navigation
final class CircleDetailViewController: UIViewController {
    var onShareTapped: ((Circle) -> Void)?
    var onMemberTapped: ((User) -> Void)?
    var onDeleteConfirmed: (() -> Void)?

    private func handleShare() {
        onShareTapped?(viewModel.circle)
    }
}

// Wire up in Coordinator
let vc = CircleDetailViewController(viewModel: vm)
vc.onShareTapped    = { [weak self] circle in self?.showShareSheet(for: circle) }
vc.onMemberTapped   = { [weak self] user in self?.showProfile(of: user) }
vc.onDeleteConfirmed = { [weak self] in self?.pop() }
```

---

## SECTION 2 — SwiftUI NAVIGATION

### NavigationStack + NavigationPath

```swift
// AppState — global navigation state
@Observable
final class AppNavigationState {
    var path = NavigationPath()
    var presentedSheet: AppSheet?
    var presentedFullScreen: AppFullScreen?
}

enum AppRoute: Hashable {
    case circleDetail(circleId: String)
    case memberProfile(userId: String)
    case prayerDetail(prayerName: String)
}

enum AppSheet: Identifiable {
    case createCircle
    case shareCircle(Circle)

    var id: String {
        switch self {
        case .createCircle:        return "createCircle"
        case .shareCircle(let c):  return "share-\(c.id)"
        }
    }
}

// Root view
struct RootView: View {
    @State private var navState = AppNavigationState()

    var body: some View {
        NavigationStack(path: $navState.path) {
            HomeView()
                .navigationDestination(for: AppRoute.self) { route in
                    switch route {
                    case .circleDetail(let id):
                        CircleDetailView(circleId: id)
                    case .memberProfile(let id):
                        MemberProfileView(userId: id)
                    case .prayerDetail(let name):
                        PrayerDetailView(prayerName: name)
                    }
                }
        }
        .sheet(item: $navState.presentedSheet) { sheet in
            switch sheet {
            case .createCircle:      CreateCircleView()
            case .shareCircle(let c): ShareCircleView(circle: c)
            }
        }
        .environment(navState)
    }
}

// Navigate from any view
struct CircleRowView: View {
    @Environment(AppNavigationState.self) private var nav
    let circle: Circle

    var body: some View {
        Button(circle.name) {
            nav.path.append(AppRoute.circleDetail(circleId: circle.id))
        }
    }
}

// Go back
struct CircleDetailView: View {
    @Environment(AppNavigationState.self) private var nav

    func popToRoot() { nav.path = NavigationPath() }
    func pop()       { nav.path.removeLast() }
}
```

---

## SECTION 3 — DEEP LINK ROUTING

```swift
// DeepLinkRouter — URL → AppRoute conversion
// (works in coordination with ios-deeplink skill)

struct DeepLinkRouter {
    // Route to UIKit coordinator
    static func handle(_ url: URL, appCoordinator: AppCoordinator) {
        guard let route = parse(url) else { return }
        switch route {
        case .circle(let id):
            appCoordinator.showMain()
            appCoordinator.mainTab?.showTab(.circles)
            appCoordinator.circlesCoordinator?.showCircle(id: id)
        case .prayerTimes:
            appCoordinator.showMain()
            appCoordinator.mainTab?.showTab(.prayerTimes)
        }
    }

    // Convert to SwiftUI NavigationPath
    static func appRoute(from url: URL) -> AppRoute? {
        guard let parsed = parse(url) else { return nil }
        switch parsed {
        case .circle(let id): return .circleDetail(circleId: id)
        case .prayerTimes:    return .prayerDetail(prayerName: "all")
        }
    }

    private enum ParsedRoute {
        case circle(id: String)
        case prayerTimes
    }

    private static func parse(_ url: URL) -> ParsedRoute? {
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let path = url.path
        if path.hasPrefix("/circles/"), let id = path.split(separator: "/").last {
            return .circle(id: String(id))
        }
        if path == "/prayer-times" { return .prayerTimes }
        return nil
    }
}
```

---

## ANTI-PATTERN LIST

```swift
// ❌ Push from inside ViewController
let vc = DetailViewController()
self.navigationController?.pushViewController(vc, animated: true) // ❌
// → notify the coordinator via callback

// ❌ Creating dependencies inside ViewController
let vc = CircleDetailViewController()
vc.service = CircleService(repository: CircleRepository()) // ❌ not DI
// → coordinator gets from DI container and injects

// ❌ Business logic in Coordinator
func start() {
    if user.isPremium { // ❌ business rule in coordinator
        showPremiumFeature()
    }
}
// → decide in ViewModel, send only "showX" signal to coordinator

// ❌ Retain cycle — missing weak self
vc.onTap = { self.showDetail() } // ❌ coordinator retains VC, VC retains coordinator
// → [weak self] in every closure

// ❌ Using without adding to childCoordinators
let coordinator = DetailCoordinator(...)
coordinator.start() // ❌ not added to childCoordinators — ARC immediately deallocates
// → don't forget add(child: coordinator)

// ❌ Direct NavigationLink with isActive in SwiftUI (deprecated iOS 16)
NavigationLink(isActive: $showDetail) { DetailView() } label: { Text("Go") }
// → use NavigationPath + navigationDestination
```

---

## TASK

$ARGUMENTS
