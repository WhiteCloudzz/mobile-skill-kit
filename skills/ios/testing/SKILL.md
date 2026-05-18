---
name: ios-testing
description: Write unit and UI tests for iOS applications. XCTest async/await, protocol mocks,
             fixture pattern, ViewModel/Service/Repository testing, Combine publisher testing,
             XCUITest Page Object Model, accessibility identifiers, network mocking (URLProtocol),
             test mode via launch arguments, waiting strategies, and accessibility audit.
             Use when writing tests, fixing existing tests, or defining a test strategy.
argument-hint: "[describe what to test: ViewModel, flow, UI screen, etc.]"
---

# iOS Testing Reference

## CORE PRINCIPLES

1. **One test verifies one behavior** — if multiple assertions are needed, split the test
2. **Arrange / Act / Assert** — every test clearly separates these 3 phases
3. **Test name describes the behavior** — e.g. `test_load_whenOffline_returnsCache`
4. **Mock = external dependency** — network, DB, Firebase. Do not mock business logic
5. **Test result must be deterministic** — use a fixture instead of `Date()` for date/time dependencies
6. **Each test runs independently** — reset state with setUp/tearDown

---

## SECTION 1 — UNIT TEST

### Basic Structure

```swift
import XCTest
@testable import Nurever

final class PrayerTimesViewModelTests: XCTestCase {
    // MARK: - Properties
    private var sut: PrayerTimesViewModel!   // System Under Test
    private var mockService: MockPrayerTimesService!

    // MARK: - Lifecycle
    override func setUp() {
        super.setUp()
        mockService = MockPrayerTimesService()
        sut = PrayerTimesViewModel(service: mockService)
    }

    override func tearDown() {
        sut = nil
        mockService = nil
        super.tearDown()
    }

    // MARK: - Tests
    func test_load_whenSuccess_populatesPrayerTimes() async {
        // Arrange
        mockService.stubbedTimes = [.fixture(), .fixture(id: "2")]

        // Act
        await sut.load()

        // Assert
        XCTAssertEqual(sut.prayerTimes.count, 2)
        XCTAssertFalse(sut.isLoading)
        XCTAssertNil(sut.error)
    }

    func test_load_whenFails_setsError() async {
        // Arrange
        mockService.stubbedError = AppError.serverError(500)

        // Act
        await sut.load()

        // Assert
        XCTAssertTrue(sut.prayerTimes.isEmpty)
        XCTAssertNotNil(sut.error)
        XCTAssertFalse(sut.isLoading)
    }

    func test_load_whileLoading_setsIsLoadingTrue() async {
        // Arrange — suspend the task
        mockService.delay = 0.5
        let task = Task { await sut.load() }

        // Act — wait briefly, then check
        try? await Task.sleep(nanoseconds: 100_000_000)

        // Assert
        XCTAssertTrue(sut.isLoading)
        task.cancel()
    }
}
```

---

### Protocol Mock Pattern

```swift
// Mock — all protocol methods can be stubbed
final class MockPrayerTimesService: PrayerTimesServiceProtocol {
    // Stub values
    var stubbedTimes: [PrayerTime] = []
    var stubbedError: Error?
    var delay: TimeInterval = 0

    // Call records
    var fetchCallCount = 0
    var lastFetchedDate: Date?

    func fetchPrayerTimes(for date: Date) async throws -> [PrayerTime] {
        fetchCallCount += 1
        lastFetchedDate = date

        if delay > 0 {
            try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
        }
        if let error = stubbedError { throw error }
        return stubbedTimes
    }
}

// Spy — delegates to the real implementation, records calls
final class SpyPrayerTimesService: PrayerTimesServiceProtocol {
    private let real: PrayerTimesServiceProtocol
    var fetchCallCount = 0

    init(wrapping real: PrayerTimesServiceProtocol) { self.real = real }

    func fetchPrayerTimes(for date: Date) async throws -> [PrayerTime] {
        fetchCallCount += 1
        return try await real.fetchPrayerTimes(for: date)
    }
}
```

---

### Fixture Pattern

```swift
// Test data — use fixtures instead of inline values
extension PrayerTime {
    static func fixture(
        id: String = UUID().uuidString,
        date: Date = .fixture(),
        fajr: Date = .fixture(hour: 5, minute: 30),
        dhuhr: Date = .fixture(hour: 12, minute: 0),
        asr: Date = .fixture(hour: 15, minute: 30),
        maghrib: Date = .fixture(hour: 18, minute: 0),
        isha: Date = .fixture(hour: 19, minute: 30)
    ) -> PrayerTime {
        PrayerTime(id: id, date: date, fajr: fajr, dhuhr: dhuhr,
                   asr: asr, maghrib: maghrib, isha: isha)
    }
}

extension Date {
    static func fixture(
        year: Int = 2026, month: Int = 1, day: Int = 1,
        hour: Int = 0, minute: Int = 0
    ) -> Date {
        var c = DateComponents()
        c.year = year; c.month = month; c.day = day
        c.hour = hour; c.minute = minute
        return Calendar.current.date(from: c)!
    }
}

extension Circle {
    static func fixture(
        id: String = UUID().uuidString,
        name: String = "Test Circle",
        ownerId: String = "owner-1",
        memberIds: [String] = ["owner-1"]
    ) -> Circle {
        Circle(id: id, name: name, ownerId: ownerId, memberIds: memberIds)
    }
}
```

---

### Async Test Patterns

**async throws test**
```swift
func test_fetchCircle_whenNotFound_throwsNotFoundError() async throws {
    // Arrange
    mockRepo.stubbedError = AppError.notFound

    // Act + Assert
    do {
        _ = try await sut.fetchCircle(id: "non-existent")
        XCTFail("An error should have been thrown")
    } catch let error as AppError {
        XCTAssertEqual(error, .notFound)
    }
}

// Cleaner: async version of XCTAssertThrowsError
func test_fetchCircle_whenNotFound_throwsError() async {
    mockRepo.stubbedError = AppError.notFound
    await assertThrowsError(AppError.notFound) {
        try await self.sut.fetchCircle(id: "x")
    }
}

// Helper — add project-wide
func assertThrowsError<E: Error & Equatable, T>(
    _ expected: E,
    file: StaticString = #file,
    line: UInt = #line,
    _ operation: () async throws -> T
) async {
    do {
        _ = try await operation()
        XCTFail("Expected error but none was thrown", file: file, line: line)
    } catch let e as E {
        XCTAssertEqual(e, expected, file: file, line: line)
    } catch {
        XCTFail("Wrong error type: \(error)", file: file, line: line)
    }
}
```

**AsyncStream test**
```swift
func test_circleUpdates_emitsMultipleValues() async {
    // Arrange
    let mockRepo = MockCircleRepository()
    let sut = CircleService(repository: mockRepo)
    var received: [Circle] = []
    let expectation = expectation(description: "2 updates received")
    expectation.expectedFulfillmentCount = 2

    // Act
    let task = Task {
        for await circle in sut.circleUpdates(circleId: "c1") {
            received.append(circle)
            expectation.fulfill()
        }
    }

    mockRepo.emit(Circle.fixture(id: "c1"))
    mockRepo.emit(Circle.fixture(id: "c1"))

    // Assert
    await fulfillment(of: [expectation], timeout: 2)
    XCTAssertEqual(received.count, 2)
    task.cancel()
}
```

---

### Combine Publisher Test

```swift
import Combine

func test_isOffline_whenConnectionLost_becomesTrue() {
    // Arrange
    let subject = PassthroughSubject<Bool, Never>()
    let sut = NetworkStatusViewModel(isConnectedPublisher: subject.eraseToAnyPublisher())
    var received: [Bool] = []
    var cancellables = Set<AnyCancellable>()

    sut.$isOffline
        .sink { received.append($0) }
        .store(in: &cancellables)

    // Act
    subject.send(false) // connection lost
    subject.send(true)  // connection restored

    // Assert
    XCTAssertEqual(received, [false, true, false]) // initial + 2 changes
}

// Wait for @Published value with XCTestExpectation
func test_prayerTimes_publishedAfterLoad() {
    let expectation = expectation(description: "prayerTimes updated")
    var cancellables = Set<AnyCancellable>()

    sut.$prayerTimes
        .dropFirst() // skip initial empty value
        .sink { times in
            XCTAssertFalse(times.isEmpty)
            expectation.fulfill()
        }
        .store(in: &cancellables)

    Task { await sut.load() }

    wait(for: [expectation], timeout: 2)
}
```

---

### Actor Test

```swift
func test_cache_concurrentAccess_isThreadSafe() async {
    let cache = PrayerTimesCache()
    let times = [PrayerTime.fixture()]

    // 100 concurrent writes — no race condition should occur
    await withTaskGroup(of: Void.self) { group in
        for i in 0..<100 {
            group.addTask {
                await cache.set(key: "key-\(i)", times: times)
            }
        }
    }

    // Should be able to read any one of them
    let result = await cache.get(key: "key-0")
    XCTAssertNotNil(result)
}
```

---

### Service / Repository Test

```swift
// Service test — all dependencies are mocked
final class CircleServiceTests: XCTestCase {
    private var sut: CircleService!
    private var mockRepo: MockCircleRepository!
    private var mockQueue: MockJobQueue!

    override func setUp() {
        super.setUp()
        mockRepo = MockCircleRepository()
        mockQueue = MockJobQueue()
        sut = CircleService(repository: mockRepo, queue: mockQueue)
    }

    func test_create_whenOwnerHasMaxCircles_throws() async {
        mockRepo.stubbedCircles = Array(repeating: Circle.fixture(), count: 10)

        await assertThrowsError(AppError.maxCirclesReached) {
            try await self.sut.create(ownerId: "u1", name: "new")
        }

        XCTAssertEqual(mockRepo.createCallCount, 0) // not written to DB
        XCTAssertEqual(mockQueue.addCallCount, 0)   // queue not triggered
    }

    func test_create_success_enqueuessWelcomeNotification() async throws {
        mockRepo.stubbedCircles = []
        mockRepo.stubbedCreated = Circle.fixture(id: "new-circle")

        _ = try await sut.create(ownerId: "u1", name: "Test")

        XCTAssertEqual(mockQueue.addCallCount, 1)
        XCTAssertEqual(mockQueue.lastJobName, "send-welcome-notification")
        XCTAssertEqual(mockQueue.lastJobData?["circleId"] as? String, "new-circle")
    }
}
```

---

### Core Data In-Memory Store (Repository Integration Test)

```swift
// Real Core Data stack for tests — but in memory instead of disk
final class InMemoryCoreDataStack {
    let container: NSPersistentContainer

    init(modelName: String = "Nurever") {
        container = NSPersistentContainer(name: modelName)
        let description = NSPersistentStoreDescription()
        description.type = NSInMemoryStoreType // no disk — test is isolated
        container.persistentStoreDescriptions = [description]
        container.loadPersistentStores { _, error in
            if let error { fatalError("In-memory store failed: \(error)") }
        }
    }

    var viewContext: NSManagedObjectContext { container.viewContext }
}

// Repository test — real Core Data, zero disk I/O
final class LocalPrayerTimesDataSourceTests: XCTestCase {
    private var stack: InMemoryCoreDataStack!
    private var sut: LocalPrayerTimesDataSource!

    override func setUp() {
        super.setUp()
        stack = InMemoryCoreDataStack()
        sut = LocalPrayerTimesDataSource(context: stack.viewContext)
    }

    override func tearDown() {
        // Automatically cleaned up in tearDown since it's in-memory
        stack = nil
        sut = nil
        super.tearDown()
    }

    func test_save_thenFetch_returnsSavedData() async throws {
        // Arrange
        let times = [PrayerTime.fixture(id: "pt-1"), PrayerTime.fixture(id: "pt-2")]

        // Act
        try await sut.save(times)
        let fetched = try sut.fetchAll()

        // Assert
        XCTAssertEqual(fetched.count, 2)
        XCTAssertTrue(fetched.contains { $0.id == "pt-1" })
    }

    func test_save_replacesExistingData() async throws {
        // Arrange — save some data first
        try await sut.save([PrayerTime.fixture(id: "old")])

        // Act — save new data
        try await sut.save([PrayerTime.fixture(id: "new-1"), PrayerTime.fixture(id: "new-2")])
        let fetched = try sut.fetchAll()

        // Assert — old data deleted, new data present
        XCTAssertEqual(fetched.count, 2)
        XCTAssertFalse(fetched.contains { $0.id == "old" })
    }

    func test_deleteExpired_removesOnlyOldRecords() async throws {
        // Arrange
        let old = PrayerTime.fixture(id: "old", date: .fixture(year: 2025))
        let fresh = PrayerTime.fixture(id: "fresh", date: .fixture(year: 2026))
        try await sut.save([old, fresh])

        // Act
        try await sut.deleteExpired(before: .fixture(year: 2026, month: 1, day: 1))
        let fetched = try sut.fetchAll()

        // Assert
        XCTAssertEqual(fetched.count, 1)
        XCTAssertEqual(fetched.first?.id, "fresh")
    }
}
```

---

### Parameterized Test Pattern

```swift
// XCTest has no built-in parameterized tests — use a loop
func test_prayerTimeFormatting_variousLocales() {
    let cases: [(locale: Locale, input: Date, expected: String)] = [
        (Locale(identifier: "tr_TR"), .fixture(hour: 5, minute: 30), "05:30"),
        (Locale(identifier: "ar_SA"), .fixture(hour: 5, minute: 30), "٥:٣٠"),
        (Locale(identifier: "en_US"), .fixture(hour: 5, minute: 30), "5:30 AM")
    ]

    for (locale, input, expected) in cases {
        let result = PrayerTimeFormatter.format(input, locale: locale)
        XCTAssertEqual(result, expected,
            "for locale \(locale.identifier) expected '\(expected)', got '\(result)'")
    }
}

// Error scenarios — invalid input combinations
func test_circleCreate_invalidNames_allThrow() async {
    let invalidNames = ["", " ", String(repeating: "a", count: 101)]

    for name in invalidNames {
        await assertThrowsError(AppError.validationError) {
            try await self.sut.create(ownerId: "u1", name: name)
        }
    }
}
```

---

## SECTION 2 — UI TEST (XCUITest)

### Test Target Setup

```swift
// UITests target — separate target, no @testable import
// Only XCUIApplication API is used
import XCTest

final class PrayerTimesUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        super.setUp()
        continueAfterFailure = false // first failure = test stops
        app = XCUIApplication()
        app.launchArguments = ["UI_TESTING", "DISABLE_ANIMATIONS"] // test mode
        app.launchEnvironment = ["MOCK_NETWORK": "1"]              // network mocking
        app.launch()
    }

    override func tearDown() {
        app.terminate()
        app = nil
        super.tearDown()
    }
}
```

**Disable Animations — The #1 Cause of Flaky Tests**

```swift
// AppDelegate or SceneDelegate — disable based on launch argument
if ProcessInfo.processInfo.arguments.contains("DISABLE_ANIMATIONS") {
    UIView.setAnimationsEnabled(false)
}

// SwiftUI — in App struct
@main
struct NureverApp: App {
    init() {
        if ProcessInfo.processInfo.arguments.contains("DISABLE_ANIMATIONS") {
            UIView.setAnimationsEnabled(false)
        }
    }
    var body: some Scene { ... }
}
```

**Rule:** A test with `waitForExistence(timeout: 0.5)` while animations are enabled
will fail on CI due to animation delay. Mandatory for every UI test target.

---

### Accessibility Identifier — Mandatory Rule

```swift
// ✅ Every tappable/controllable element must have an identifier
// UIKit
loginButton.accessibilityIdentifier = "login_button"
emailTextField.accessibilityIdentifier = "email_textfield"
errorLabel.accessibilityIdentifier = "error_label"
prayerTimesTableView.accessibilityIdentifier = "prayer_times_list"

// SwiftUI
Button("Log In") { }
    .accessibilityIdentifier("login_button")

TextField("Email", text: $email)
    .accessibilityIdentifier("email_textfield")

// Dynamic list items
cell.accessibilityIdentifier = "prayer_cell_\(index)" // "prayer_cell_0", "prayer_cell_1"
```

**Identifier Rules**
```
Use snake_case: login_button, email_textfield
screen_element format: home_prayer_list, settings_language_button
Dynamic: prayer_cell_0, circle_row_abc123
```

---

### Page Object Model (POM)

```swift
// One Page Object per screen — centralize element queries
struct LoginPage {
    private let app: XCUIApplication

    init(app: XCUIApplication) { self.app = app }

    // Elements
    var emailField: XCUIElement    { app.textFields["email_textfield"] }
    var passwordField: XCUIElement { app.secureTextFields["password_textfield"] }
    var loginButton: XCUIElement   { app.buttons["login_button"] }
    var errorLabel: XCUIElement    { app.staticTexts["error_label"] }
    var loadingIndicator: XCUIElement { app.activityIndicators["login_loading"] }

    // Actions — compound actions in a single method
    @discardableResult
    func login(email: String, password: String) -> LoginPage {
        emailField.tap()
        emailField.typeText(email)
        passwordField.tap()
        passwordField.typeText(password)
        loginButton.tap()
        return self
    }

    // Assertions — also in the Page Object
    func assertErrorShown(_ message: String) {
        XCTAssertTrue(errorLabel.waitForExistence(timeout: 3))
        XCTAssertEqual(errorLabel.label, message)
    }

    func assertNavigatedToHome() -> HomePage {
        let home = HomePage(app: app)
        XCTAssertTrue(home.prayerTimesList.waitForExistence(timeout: 5))
        return home
    }
}

struct HomePage {
    private let app: XCUIApplication
    init(app: XCUIApplication) { self.app = app }

    var prayerTimesList: XCUIElement { app.tables["prayer_times_list"] }
    var settingsButton: XCUIElement  { app.buttons["settings_button"] }

    func prayerCell(at index: Int) -> XCUIElement {
        app.cells["prayer_cell_\(index)"]
    }

    func tapSettings() -> SettingsPage {
        settingsButton.tap()
        return SettingsPage(app: app)
    }
}

// Test — readable with Page Object
func test_login_withValidCredentials_navigatesToHome() {
    LoginPage(app: app)
        .login(email: "test@nurever.com", password: "Test1234!")
        .assertNavigatedToHome()
}

func test_login_withWrongPassword_showsError() {
    LoginPage(app: app)
        .login(email: "test@nurever.com", password: "wrong")
        .assertErrorShown("Hatalı şifre")
}
```

---

### Waiting Strategies

```swift
// ✅ waitForExistence — wait until element appears (timeout required)
let loginButton = app.buttons["login_button"]
XCTAssertTrue(loginButton.waitForExistence(timeout: 5))

// ✅ Waiting with predicate — more flexible condition
let predicate = NSPredicate(format: "isEnabled == true")
let enabledExpectation = expectation(for: predicate, evaluatedWith: loginButton)
wait(for: [enabledExpectation], timeout: 5)

// ✅ Wait for element to disappear (loading indicator)
let loader = app.activityIndicators["login_loading"]
let vanishPredicate = NSPredicate(format: "exists == false")
let vanishExpectation = expectation(for: vanishPredicate, evaluatedWith: loader)
wait(for: [vanishExpectation], timeout: 10)

// ✅ Wait for animation to finish
_ = app.buttons["submit_button"].waitForExistence(timeout: 2)

// ❌ Do not use sleep
Thread.sleep(forTimeInterval: 2) // flaky test — may fail before the time is up
```

---

### Network Mocking (URLProtocol)

```swift
// URLProtocol subclass — in main target (UITests cannot access)
final class MockURLProtocol: URLProtocol {
    static var stubResponses: [String: (Data, HTTPURLResponse)] = [:]

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url?.absoluteString,
              let (data, response) = Self.stubResponses[url] else {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

// AppDelegate / App — enable based on launch argument
if ProcessInfo.processInfo.arguments.contains("UI_TESTING") {
    URLProtocol.registerClass(MockURLProtocol.self)

    // Load stub responses — from JSON files
    MockURLProtocol.stubResponses = MockResponseLoader.loadAll()
}

// MockResponseLoader — Resources/Mocks/*.json
struct MockResponseLoader {
    static func loadAll() -> [String: (Data, HTTPURLResponse)] {
        var stubs: [String: (Data, HTTPURLResponse)] = [:]
        let urls = Bundle.main.urls(forResourcesWithExtension: "json", subdirectory: "Mocks") ?? []
        for url in urls {
            let endpoint = url.deletingPathExtension().lastPathComponent // file name = endpoint
            if let data = try? Data(contentsOf: url),
               let response = HTTPURLResponse(url: URL(string: "https://api.nurever.com/v1/\(endpoint)")!,
                                              statusCode: 200, httpVersion: nil, headerFields: nil) {
                stubs["https://api.nurever.com/v1/\(endpoint)"] = (data, response)
            }
        }
        return stubs
    }
}
```

**Alternative — simple mock selection via Launch Environment**
```swift
// In UITest
app.launchEnvironment["MOCK_SCENARIO"] = "prayer_times_empty"

// Inside app
let scenario = ProcessInfo.processInfo.environment["MOCK_SCENARIO"]
MockURLProtocol.loadScenario(scenario ?? "default")
```

---

### Common UI Test Scenarios

```swift
// Scroll and find element
func test_prayerList_scrollsToLastCell() {
    let list = app.tables["prayer_times_list"]
    XCTAssertTrue(list.waitForExistence(timeout: 5))

    let lastCell = app.cells["prayer_cell_4"] // Isha
    list.swipeUp()
    XCTAssertTrue(lastCell.exists)
}

// Tab bar navigation
func test_tabBar_navigatesToSettings() {
    app.tabBars.buttons["settings_tab"].tap()
    XCTAssertTrue(app.navigationBars["Ayarlar"].waitForExistence(timeout: 3))
}

// Alert verification
func test_deleteCircle_showsConfirmationAlert() {
    CirclePage(app: app).tapDelete()
    let alert = app.alerts["circle_delete_alert"]
    XCTAssertTrue(alert.waitForExistence(timeout: 3))
    XCTAssertTrue(alert.buttons["Sil"].exists)
    XCTAssertTrue(alert.buttons["İptal"].exists)
}

// Keyboard and text input
func test_search_filtersPrayersByName() {
    let searchField = app.searchFields["search_field"]
    searchField.tap()
    searchField.typeText("Fecr")
    app.keyboards.buttons["Ara"].tap()
    XCTAssertEqual(app.cells.count, 1)
    XCTAssertTrue(app.cells["prayer_cell_0"].staticTexts["Fecr"].exists)
}

// Sheet / modal
func test_addCircle_presentSheet() {
    app.buttons["add_circle_button"].tap()
    let sheet = app.sheets["add_circle_sheet"]
        .firstMatch // may be a sheet or fullScreenCover
    if !sheet.exists {
        // SwiftUI fullScreenCover or NavigationLink
        XCTAssertTrue(app.navigationBars["Yeni Çember"].waitForExistence(timeout: 3))
    }
}
```

---

### Accessibility Audit

```swift
// iOS 17+ — automated accessibility audit
func test_homeScreen_passesAccessibilityAudit() async throws {
    // Wait for screen
    XCTAssertTrue(app.tables["prayer_times_list"].waitForExistence(timeout: 5))

    // Check all a11y rules
    try app.performAccessibilityAudit()
}

// Exclude specific rules (known exception)
func test_settings_passesAccessibilityAudit() throws {
    app.tabBars.buttons["settings_tab"].tap()
    try app.performAccessibilityAudit(for: .all.subtracting(.dynamicType))
}
```

---

### Screenshot on Failure

```swift
// Automatic screenshot via XCTestObservation
final class FailureScreenshotObserver: NSObject, XCTestObservation {
    func testCase(_ testCase: XCTestCase,
                  didFailWithDescription description: String,
                  inFile filePath: String?,
                  atLine lineNumber: Int) {
        let app = XCUIApplication()
        let screenshot = app.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = "Failure - \(testCase.name)"
        attachment.lifetime = .keepAlways
        testCase.add(attachment)
    }
}

// Register in test plan or base class
class BaseUITestCase: XCTestCase {
    override func setUp() {
        super.setUp()
        XCTestObservationCenter.shared.addTestObserver(FailureScreenshotObserver())
    }
}
```

---

## SECTION 3 — TEST STRATEGY

### Which Test Type and When

```
Unit Test    → ViewModel, Service, Repository, Utility, Extension
             → Fast (<1ms), isolated, mocked dependencies
             → At least 1 success + 1 failure scenario per business rule

UI Test      → Critical user flows (login, payment, onboarding)
             → Not edge cases, but happy path + most important error path
             → Slow — only for critical flows

Integration  → Core Data with real stack, URLSession with real network
             → Separate environment in test scheme
             → Few, high value
```

### Coverage Targets

```
ViewModel    → 90%+  (every state change should be tested)
Service      → 85%+  (all business rules)
Repository   → 70%+  (happy path + error scenarios)
UI Test      → at least 1 test per critical flow
Extension/Util → 95%+ (pure functions, easy to test)
```

### Running Tests on CI

```bash
# Unit tests — fast, on every PR
xcodebuild test \
  -scheme Nurever \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  -only-testing:NureverTests \
  | xcpretty

# UI tests — slow, before merge or nightly
xcodebuild test \
  -scheme Nurever \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  -only-testing:NureverUITests \
  | xcpretty

# Run in parallel (multiple simulators)
xcodebuild test \
  -scheme Nurever \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  -destination 'platform=iOS Simulator,name=iPhone SE (3rd generation)' \
  -parallel-testing-enabled YES \
  | xcpretty
```

---

## ANTI-PATTERN LIST

```swift
// ❌ Thread.sleep — flaky test
Thread.sleep(forTimeInterval: 1)
// → use waitForExistence(timeout:) or XCTestExpectation

// ❌ Business logic inside the test
func test_something() async {
    let result = prayerTime.fajr.addingTimeInterval(300) // calculation inside test
    // → this calculation should be in Service, test the service
}

// ❌ Directly accessing internal implementation via @testable import
// → inject ViewModel/Service via protocol, do not test internal details
// NOTE: @testable import itself is not the problem — it's required to access internal types
//       The problem is testing the SUT's private state or internal methods directly
class CircleViewModel {
    private var rawData: [String] = [] // ❌ do not test this field
}
// → test public @Published properties like prayerTimes, isLoading

// ❌ Date() in tests — non-deterministic
let sut = PrayerTimesViewModel(date: Date()) // different on every run
// → use Date.fixture()

// ❌ Multiple behavior tests in one test
func test_load() async {
    await sut.load()
    XCTAssertFalse(sut.isLoading) // 3 different assertions
    XCTAssertEqual(sut.prayerTimes.count, 5)
    XCTAssertNil(sut.error)
    // → each assertion can be a separate test, but this is acceptable
    //   problem: if error scenario and success scenario are combined in the same test
}

// ❌ Hardcoded wait time in UI tests
sleep(3) // either too short or too long
// → use waitForExistence(timeout: 5)

// ❌ Finding elements without accessibility identifiers
app.buttons.element(boundBy: 0) // index shifts, fragile
app.staticTexts["Fecr Vakti"]   // breaks if localization changes
// → always use accessibilityIdentifier

// ❌ Real network calls in UI tests
// → use URLProtocol mock, keep tests isolated and fast

// ❌ Using a real singleton instead of a mock
let sut = CircleService(repository: CircleRepository.shared) // singleton
// → use DI, inject the mock
```

---

## TASK

$ARGUMENTS
