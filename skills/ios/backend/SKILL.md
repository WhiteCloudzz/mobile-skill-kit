---
name: ios-backend
description: Design and implement iOS in-app architecture. Service/Repository layers,
             async/await concurrency, Firebase Auth token management, Firestore iOS SDK,
             Core Data persistence, background tasks, network layer, offline-first
             and push notifications. Use when writing a new service/repository, integrating
             Firebase, adding offline support, or designing background jobs.
argument-hint: "[what you want to design or write: service layer, Core Data, network, etc.]"
---

# iOS Backend Architecture Reference

## CORE PRINCIPLES

1. **UI is never blocked** — all I/O, network, and heavy computation happens off the main thread
2. **Layer independence** — UI → ViewModel → Service → Repository → DataSource; layers know abstractions, not each other
3. **Errors are never silently swallowed** — every error is either handled or propagated upward
4. **Cache first, then network** — the user always sees something
5. **Single responsibility** — each class/function does one thing

---

## SECTION 1 — iOS APPLICATION ARCHITECTURE

### Layer Structure

```
UI (View / ViewController)
    ↕ @Published / async
ViewModel (business logic, state management)
    ↕ protocol
Service (use case, orchestration)
    ↕ protocol
Repository (data source abstraction)
    ↕
DataSource: [NetworkDataSource | LocalDataSource | CacheDataSource]
```

**Rule:** ViewModel does not call Repository directly. The Service layer sits in between.

---

### Concurrency

```swift
// ✅ ViewModel — define with @MainActor
@MainActor
final class PrayerTimesViewModel: ObservableObject {
    @Published var prayerTimes: [PrayerTime] = []
    @Published var isLoading = false
    @Published var error: AppError?

    private let service: PrayerTimesServiceProtocol

    init(service: PrayerTimesServiceProtocol) {
        self.service = service
    }

    func load() {
        Task {
            isLoading = true
            defer { isLoading = false }
            do {
                prayerTimes = try await service.fetchPrayerTimes()
            } catch {
                self.error = AppError(error)
            }
        }
    }
}

// ✅ Service — nonisolated, runs in background
final class PrayerTimesService: PrayerTimesServiceProtocol {
    private let repository: PrayerTimesRepositoryProtocol

    func fetchPrayerTimes() async throws -> [PrayerTime] {
        if let cached = try await repository.cachedPrayerTimes(), !cached.isExpired {
            return cached.times
        }
        let fresh = try await repository.fetchFromNetwork()
        try await repository.save(fresh)
        return fresh
    }
}
```

**Parallel operations**

```swift
// Run independent requests concurrently
func loadDashboard() async throws -> Dashboard {
    async let prayerTimes = prayerTimesService.fetch()
    async let dhikrCount  = dhikrService.todayCount()
    async let userProfile = userService.profile()

    return try await Dashboard(
        prayerTimes: prayerTimes,
        dhikrCount: dhikrCount,
        userProfile: userProfile
    )
}

// Dynamic parallel — TaskGroup
func fetchAllCircles(ids: [String]) async throws -> [Circle] {
    try await withThrowingTaskGroup(of: Circle.self) { group in
        for id in ids {
            group.addTask { try await self.circleService.fetch(id: id) }
        }
        return try await group.reduce(into: []) { $0.append($1) }
    }
}
```

**Actor — shared state**

```swift
actor PrayerTimesCache {
    private var cache: [String: CachedPrayerTimes] = [:]
    private let ttl: TimeInterval = 3600

    func get(key: String) -> [PrayerTime]? {
        guard let entry = cache[key], !entry.isExpired(ttl: ttl) else { return nil }
        return entry.times
    }

    func set(key: String, times: [PrayerTime]) {
        cache[key] = CachedPrayerTimes(times: times, cachedAt: Date())
    }
}
```

---

### Task Cancellation

```swift
final class PrayerTimesViewModel: ObservableObject {
    private var loadTask: Task<Void, Never>?

    func load() {
        loadTask?.cancel()
        loadTask = Task {
            do {
                let times = try await service.fetchPrayerTimes()
                guard !Task.isCancelled else { return }
                await MainActor.run { self.prayerTimes = times }
            } catch is CancellationError {
                // exit silently
            } catch {
                await MainActor.run { self.error = AppError(error) }
            }
        }
    }

    deinit { loadTask?.cancel() }
}

// Cleanup handler — for closing URLSession, FileHandle
func fetchWithCleanup() async throws -> Data {
    try await withTaskCancellationHandler {
        try await longRunningFetch()
    } onCancel: {
        URLSession.shared.invalidateAndCancel()
    }
}
```

---

### Background Tasks

```swift
import BackgroundTasks

// BGTaskScheduler registration — AppDelegate / App struct
BGTaskScheduler.shared.register(
    forTaskWithIdentifier: "com.nurever.refresh",
    using: nil
) { task in
    self.handleAppRefresh(task: task as! BGAppRefreshTask)
}

func scheduleAppRefresh() {
    let request = BGAppRefreshTaskRequest(identifier: "com.nurever.refresh")
    request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
    try? BGTaskScheduler.shared.submit(request)
}

func handleAppRefresh(task: BGAppRefreshTask) {
    scheduleAppRefresh()
    let refreshTask = Task {
        do {
            try await prayerTimesService.refresh()
            task.setTaskCompleted(success: true)
        } catch {
            task.setTaskCompleted(success: false)
        }
    }
    task.expirationHandler = { refreshTask.cancel() }
}
```

---

### Repository Pattern

```swift
protocol PrayerTimesRepositoryProtocol {
    func fetchFromNetwork() async throws -> [PrayerTime]
    func cachedPrayerTimes() async throws -> CachedResult<[PrayerTime]>?
    func save(_ times: [PrayerTime]) async throws
}

final class PrayerTimesRepository: PrayerTimesRepositoryProtocol {
    private let networkSource: NetworkDataSourceProtocol
    private let localSource: LocalDataSourceProtocol
    private let cache: PrayerTimesCache

    init(network: NetworkDataSourceProtocol, local: LocalDataSourceProtocol) {
        self.networkSource = network
        self.localSource = local
        self.cache = PrayerTimesCache()
    }

    func fetchFromNetwork() async throws -> [PrayerTime] {
        let dto = try await networkSource.get(endpoint: .prayerTimes)
        return dto.map(PrayerTime.init)
    }
}
```

---

### Network Layer

```swift
enum Endpoint {
    case prayerTimes(lat: Double, lon: Double)
    case userProfile(id: String)
    case dhikr

    var path: String {
        switch self {
        case .prayerTimes:          return "/v1/prayer-times"
        case .userProfile(let id):  return "/v1/users/\(id)"
        case .dhikr:                return "/v1/dhikr"
        }
    }
}

final class NetworkClient: NetworkDataSourceProtocol {
    private let session: URLSession
    private let baseURL: URL
    private let decoder: JSONDecoder

    func get<T: Decodable>(endpoint: Endpoint) async throws -> T {
        let request = try buildRequest(endpoint: endpoint)
        let (data, response) = try await session.data(for: request)
        try validate(response: response, data: data)
        return try decoder.decode(T.self, from: data)
    }

    private func validate(response: URLResponse, data: Data) throws {
        guard let http = response as? HTTPURLResponse else { throw AppError.invalidResponse }
        switch http.statusCode {
        case 200...299: break
        case 401: throw AppError.unauthorized
        case 429: throw AppError.rateLimited
        case 500...: throw AppError.serverError(http.statusCode)
        default: throw AppError.httpError(http.statusCode)
        }
    }
}
```

---

### Error Handling

```swift
enum AppError: LocalizedError {
    case network(URLError)
    case unauthorized
    case rateLimited
    case serverError(Int)
    case decoding(DecodingError)
    case notFound
    case offline
    case unknown(Error)

    var errorDescription: String? {
        switch self {
        case .unauthorized: return L("error.unauthorized")
        case .rateLimited:  return L("error.rateLimited")
        case .offline:      return L("error.offline")
        case .serverError:  return L("error.server")
        default:            return L("error.unknown")
        }
    }

    var isRetryable: Bool {
        switch self {
        case .network, .serverError, .rateLimited: return true
        default: return false
        }
    }
}

func withRetry<T>(
    maxAttempts: Int = 3,
    initialDelay: TimeInterval = 1.0,
    operation: () async throws -> T
) async throws -> T {
    var lastError: Error?
    for attempt in 0..<maxAttempts {
        do {
            return try await operation()
        } catch let error as AppError where error.isRetryable {
            lastError = error
            if attempt < maxAttempts - 1 {
                // Exponential backoff: 1s, 2s, 4s
                let delay = initialDelay * pow(2.0, Double(attempt))
                try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            }
        }
    }
    throw lastError ?? AppError.unknown(NSError())
}
```

---

### Dependency Injection

```swift
final class DependencyContainer {
    static let shared = DependencyContainer()

    lazy var networkClient: NetworkDataSourceProtocol = NetworkClient(
        baseURL: AppConfig.baseURL,
        session: .shared
    )
    lazy var prayerTimesRepository: PrayerTimesRepositoryProtocol = PrayerTimesRepository(
        network: networkClient,
        local: coreDataSource
    )
    lazy var prayerTimesService: PrayerTimesServiceProtocol = PrayerTimesService(
        repository: prayerTimesRepository
    )
    lazy var coreDataSource: LocalDataSourceProtocol = CoreDataSource()
}
```

---

## SECTION 2 — FIREBASE / FIRESTORE

### Data Model

```
✅ User data under the user
users/{userId}/
  dhikr/{dhikrId}
  prayerSettings/{settingId}
  readingCircles/{circleId}/
    parts/{partId}

✅ Shared content in a separate collection
prayers/{prayerId}
circles/{circleId}
  members/{userId}

❌ All users' data in a single collection — filtering is expensive
```

**Document size max 1 MB — use subcollection if a list can grow.**

```swift
final class CircleRepository: CircleRepositoryProtocol {
    private let db = Firestore.firestore()

    func fetchCircles(userId: String) async throws -> [Circle] {
        let snapshot = try await db
            .collection("users").document(userId)
            .collection("circles")
            .order(by: "createdAt", descending: true)
            .limit(to: 20)
            .getDocuments()
        return try snapshot.documents.compactMap { try $0.data(as: Circle.self) }
    }

    // Real-time listener — with AsyncStream
    func circleUpdates(circleId: String) -> AsyncStream<Circle> {
        AsyncStream { continuation in
            let listener = db.collection("circles")
                .document(circleId)
                .addSnapshotListener { snapshot, error in
                    guard let data = snapshot, error == nil,
                          let circle = try? data.data(as: Circle.self) else { return }
                    continuation.yield(circle)
                }
            continuation.onTermination = { _ in listener.remove() }
        }
    }
}
```

**Pagination — cursor-based (do not use offset)**

```swift
var lastDocument: DocumentSnapshot?

func fetchNextPage() async throws -> [Circle] {
    var query = db.collection("circles")
        .order(by: "createdAt", descending: true)
        .limit(to: 20)

    if let last = lastDocument {
        query = query.start(afterDocument: last)
    }
    let snapshot = try await query.getDocuments()
    lastDocument = snapshot.documents.last
    return try snapshot.documents.map { try $0.data(as: Circle.self) }
}
```

**Security Rules**

```javascript
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    match /users/{userId}/{document=**} {
      allow read, write: if request.auth != null && request.auth.uid == userId;
    }
    match /prayers/{prayerId} {
      allow read: if request.auth != null;
      allow write: if request.auth.token.admin == true;
    }
    match /circles/{circleId} {
      allow read: if request.auth.uid in resource.data.memberIds;
      allow update: if request.auth.uid == resource.data.ownerId;
      allow create: if request.auth != null;
    }
  }
}
```

**Offline Persistence**

```swift
let settings = FirestoreSettings()
settings.cacheSettings = PersistentCacheSettings(sizeBytes: 100 * 1024 * 1024)
Firestore.firestore().settings = settings
```

---

## SECTION 3 — AUTHENTICATION (Firebase Auth)

### iOS — Token Management

```swift
// Send a valid ID token with every request — Firebase refreshes automatically
final class AuthenticatedNetworkClient: NetworkDataSourceProtocol {
    private let auth = Auth.auth()

    func get<T: Decodable>(endpoint: Endpoint) async throws -> T {
        guard let user = auth.currentUser else { throw AppError.unauthorized }
        let token = try await user.getIDToken() // cached, auto-refreshes
        var request = try buildRequest(endpoint: endpoint)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response: response, data: data)
        return try decoder.decode(T.self, from: data)
    }
}
```

**If 401 is received, refresh the token and retry once**

```swift
func get<T: Decodable>(endpoint: Endpoint) async throws -> T {
    do {
        return try await performRequest(endpoint: endpoint, forceRefresh: false)
    } catch AppError.unauthorized {
        return try await performRequest(endpoint: endpoint, forceRefresh: true)
    }
}

private func performRequest<T: Decodable>(endpoint: Endpoint, forceRefresh: Bool) async throws -> T {
    let token = try await auth.currentUser?.getIDToken(forcingRefresh: forceRefresh)
    // ... build and send request
}
```

---

## SECTION 4 — LOCAL PERSISTENCE (Core Data)

### Core Data Stack

```swift
final class CoreDataStack {
    static let shared = CoreDataStack()
    private let container: NSPersistentContainer

    private init() {
        container = NSPersistentContainer(name: "Nurever")
        container.loadPersistentStores { _, error in
            if let error { fatalError("Core Data failed: \(error)") }
        }
        container.viewContext.automaticallyMergesChangesFromParent = true
        container.viewContext.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy
    }

    var viewContext: NSManagedObjectContext { container.viewContext }

    func newBackgroundContext() -> NSManagedObjectContext {
        let ctx = container.newBackgroundContext()
        ctx.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy
        return ctx
    }
}
```

### Repository (Core Data)

```swift
final class LocalPrayerTimesDataSource: LocalDataSourceProtocol {
    private let stack = CoreDataStack.shared

    // Read — main context
    func fetchAll() throws -> [PrayerTime] {
        let request = PrayerTimeEntity.fetchRequest()
        request.sortDescriptors = [NSSortDescriptor(key: "date", ascending: true)]
        return try stack.viewContext.fetch(request).map(PrayerTime.init)
    }

    // Write — background context
    func save(_ times: [PrayerTime]) async throws {
        let context = stack.newBackgroundContext()
        try await context.perform {
            let existing = try context.fetch(PrayerTimeEntity.fetchRequest())
            existing.forEach { context.delete($0) }
            for time in times {
                let entity = PrayerTimeEntity(context: context)
                entity.id = time.id
                entity.date = time.date
                entity.fajr = time.fajr
            }
            try context.save()
        }
    }

    // Batch delete — background context
    func deleteExpired(before date: Date) async throws {
        let context = stack.newBackgroundContext()
        try await context.perform {
            let request = NSFetchRequest<NSFetchRequestResult>(entityName: "PrayerTimeEntity")
            request.predicate = NSPredicate(format: "date < %@", date as CVarArg)
            let deleteRequest = NSBatchDeleteRequest(fetchRequest: request)
            deleteRequest.resultType = .resultTypeObjectIDs
            let result = try context.execute(deleteRequest) as? NSBatchDeleteResult
            let ids = result?.result as? [NSManagedObjectID] ?? []
            NSManagedObjectContext.mergeChanges(
                fromRemoteContextSave: [NSDeletedObjectsKey: ids],
                into: [self.stack.viewContext]
            )
        }
    }
}
```

---

## SECTION 5 — PUSH NOTIFICATIONS

### Requesting Permission and Saving Token

```swift
import UserNotifications

func registerForPushNotifications() {
    UNUserNotificationCenter.current().requestAuthorization(
        options: [.alert, .sound, .badge]
    ) { granted, _ in
        guard granted else { return }
        DispatchQueue.main.async { UIApplication.shared.registerForRemoteNotifications() }
    }
}

func application(_ application: UIApplication,
                 didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
    Messaging.messaging().apnsToken = deviceToken
}

Messaging.messaging().token { token, error in
    guard let token, error == nil else { return }
    Task { try await userService.updateFCMToken(token) }
}

func messaging(_ messaging: Messaging, didReceiveRegistrationToken token: String?) {
    guard let token else { return }
    Task { try? await userService.updateFCMToken(token) }
}
```

### Notification Handling

```swift
extension AppDelegate: UNUserNotificationCenterDelegate {
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async
    -> UNNotificationPresentationOptions {
        return [.banner, .sound, .badge]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse) async {
        let userInfo = response.notification.request.content.userInfo
        if let type = userInfo["type"] as? String {
            NotificationRouter.shared.handle(type: type, payload: userInfo)
        }
    }
}

final class NotificationRouter {
    static let shared = NotificationRouter()

    func handle(type: String, payload: [AnyHashable: Any]) {
        switch type {
        case "prayer_time":
            AppCoordinator.shared.showPrayerTimes()
        case "circle_update":
            if let circleId = payload["circleId"] as? String {
                AppCoordinator.shared.showCircle(id: circleId)
            }
        default: break
        }
    }
}
```

### Local Notification — Prayer Times

```swift
func schedulePrayerNotifications(times: [PrayerTime]) async {
    let center = UNUserNotificationCenter.current()
    center.removePendingNotificationRequests(withIdentifiers:
        times.flatMap { ["fajr-\($0.id)", "dhuhr-\($0.id)", "asr-\($0.id)",
                         "maghrib-\($0.id)", "isha-\($0.id)"] }
    )

    for time in times {
        let prayers: [(String, Date, String)] = [
            ("fajr",    time.fajr,    L("prayer.fajr")),
            ("dhuhr",   time.dhuhr,   L("prayer.dhuhr")),
            ("asr",     time.asr,     L("prayer.asr")),
            ("maghrib", time.maghrib, L("prayer.maghrib")),
            ("isha",    time.isha,    L("prayer.isha"))
        ]
        for (key, date, name) in prayers where date > Date() {
            let content = UNMutableNotificationContent()
            content.title = name
            content.body = L("prayer.notification.body")
            content.sound = .default

            let trigger = UNCalendarNotificationTrigger(
                dateMatching: Calendar.current.dateComponents(
                    [.year, .month, .day, .hour, .minute], from: date),
                repeats: false
            )
            let request = UNNotificationRequest(
                identifier: "\(key)-\(time.id)",
                content: content,
                trigger: trigger
            )
            try? await center.add(request)
        }
    }
}
```

---

## SECTION 6 — NETWORK REACHABILITY (Offline-First)

```swift
import Network
import Combine

final class NetworkMonitor {
    static let shared = NetworkMonitor()
    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "NetworkMonitor")

    @Published private(set) var isConnected: Bool = true

    private init() {
        monitor.pathUpdateHandler = { [weak self] path in
            DispatchQueue.main.async {
                self?.isConnected = path.status == .satisfied
            }
        }
        monitor.start(queue: queue)
    }
}

// Use in Service layer
func fetchPrayerTimes() async throws -> [PrayerTime] {
    guard NetworkMonitor.shared.isConnected else {
        if let cached = try await repository.cachedPrayerTimes() { return cached.times }
        throw AppError.offline
    }
    let fresh = try await repository.fetchFromNetwork()
    try await repository.save(fresh)
    return fresh
}

// Observe in ViewModel
@MainActor
final class PrayerTimesViewModel: ObservableObject {
    @Published var isOffline = false
    private var cancellables = Set<AnyCancellable>()

    init(service: PrayerTimesServiceProtocol) {
        NetworkMonitor.shared.$isConnected
            .receive(on: RunLoop.main)
            .map { !$0 }
            .assign(to: \.isOffline, on: self)
            .store(in: &cancellables)
    }
}
```

**Offline Queue**

```swift
actor OfflineQueue {
    private var pending: [PendingOperation] = []

    func enqueue(_ operation: PendingOperation) {
        pending.append(operation)
    }

    func flush(using service: SyncServiceProtocol) async {
        let toProcess = pending
        pending.removeAll()
        for op in toProcess {
            do {
                try await service.execute(op)
            } catch {
                pending.append(op)
            }
        }
    }
}

NetworkMonitor.shared.$isConnected
    .filter { $0 }
    .sink { _ in Task { await offlineQueue.flush(using: syncService) } }
    .store(in: &cancellables)
```

---

## SECTION 7 — TEST PATTERNS

```swift
// Mock — protocol-based
final class MockPrayerTimesService: PrayerTimesServiceProtocol {
    var stubbedTimes: [PrayerTime] = []
    var stubbedError: Error?
    var fetchCallCount = 0

    func fetchPrayerTimes() async throws -> [PrayerTime] {
        fetchCallCount += 1
        if let error = stubbedError { throw error }
        return stubbedTimes
    }
}

// ViewModel test
@MainActor
final class PrayerTimesViewModelTests: XCTestCase {
    func test_load_success_populatesPrayerTimes() async {
        let mock = MockPrayerTimesService()
        mock.stubbedTimes = [.fixture()]
        let sut = PrayerTimesViewModel(service: mock)

        await sut.load()

        XCTAssertEqual(sut.prayerTimes.count, 1)
        XCTAssertFalse(sut.isLoading)
        XCTAssertNil(sut.error)
    }
}

// Fixture
extension PrayerTime {
    static func fixture(id: String = "test-id", date: Date = Date()) -> PrayerTime {
        PrayerTime(id: id, date: date, fajr: date)
    }
}
```

---

## ANTI-PATTERN LIST

```swift
// ❌ Direct URLSession / Firebase call in ViewModel — skips the service layer
viewModel.prayerTimes = try await URLSession.shared.data(from: url)

// ❌ Synchronous network / disk operation on main thread
let data = try! Data(contentsOf: url) // UI freezes

// ❌ Offset pagination in Firestore
query.offset(50) // 50 documents are read and discarded — expensive

// ❌ Growing array field in Firestore — use subcollection
circle.memberIds.append(userId) // write fails if document exceeds 1MB

// ❌ Large write on main thread in Core Data
context.save() // UI freezes → use newBackgroundContext()

// ❌ Share NSManagedObject across threads
// → transfer with objectID: mainContext.object(with: entity.objectID)

// ❌ Swallowing errors
do { try await service.save() } catch { } // user gets no feedback

// ❌ Cancelling a Task without holding a reference
// → loadTask?.cancel() in deinit is required

// ❌ Catching CancellationError in a general catch
catch { show(error) } // CancellationError should not be shown to the user
```

---

## TASK

$ARGUMENTS
