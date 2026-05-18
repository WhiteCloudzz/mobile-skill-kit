---
name: ios-architecture
description: Use when designing or reviewing the structure of an iOS project — enforces modern Clean Architecture with MVVM, clear layer separation, protocol-oriented design, and scalable module boundaries.
---

# iOS Modern Architecture

## Layer Structure (Clean Architecture)

Every iOS project follows three layers with strict dependency rules:

```
Presentation Layer   →   Domain Layer   →   Data Layer
(View + ViewModel)       (UseCase + Entity)   (Repository + API/DB)
```

**Dependency rule:** Outer layers depend on inner layers. Never the reverse.
- Presentation knows Domain, never Data
- Domain knows nothing about Presentation or Data (pure Swift, no UIKit/SwiftUI/Foundation network)
- Data implements Domain interfaces (protocols)

```
Features/
  Auth/
    Presentation/
      AuthView.swift
      AuthViewModel.swift
    Domain/
      AuthUseCase.swift        ← protocol
      AuthUseCaseImpl.swift    ← implementation
      AuthEntity.swift
    Data/
      AuthRepository.swift     ← protocol
      AuthRepositoryImpl.swift ← implementation
      AuthAPI.swift
      AuthDTO.swift
```

---

## Presentation Layer — MVVM

### View (SwiftUI)
- Views are **dumb** — no business logic, no direct API calls
- Views observe ViewModel via `@StateObject` / `@ObservedObject`
- Views never own data — they display state
- Views never transform data — ViewModel does that

```swift
// ❌ Logic in View
struct UserView: View {
    var body: some View {
        if user.age > 18 && user.isVerified && !user.isBanned {
            Text("Welcome")
        }
    }
}

// ✅ View displays state
struct UserView: View {
    @StateObject var viewModel: UserViewModel
    var body: some View {
        if viewModel.canShowWelcome {
            Text("Welcome")
        }
    }
}
```

### ViewModel
- One ViewModel per screen
- Exposes `@Published` state, not raw model objects
- Calls UseCases — never repositories or API directly
- All async work via `async/await` or Combine on `MainActor`
- No UIKit imports

```swift
@MainActor
final class UserViewModel: ObservableObject {
    @Published private(set) var state: UserState = .idle
    private let fetchUserUseCase: FetchUserUseCase

    init(fetchUserUseCase: FetchUserUseCase) {
        self.fetchUserUseCase = fetchUserUseCase
    }

    func load(userId: String) async {
        state = .loading
        do {
            let user = try await fetchUserUseCase.execute(userId: userId)
            state = .loaded(user)
        } catch {
            state = .error(error.localizedDescription)
        }
    }
}
```

---

## Domain Layer — UseCases + Entities

### UseCase
- One UseCase per business action (`FetchUserUseCase`, `LoginUseCase`, `PurchaseUseCase`)
- Pure Swift — no framework dependencies
- Protocol + implementation pair
- Testable without mocking any framework

```swift
protocol FetchUserUseCase {
    func execute(userId: String) async throws -> User
}

final class FetchUserUseCaseImpl: FetchUserUseCase {
    private let repository: UserRepository
    init(repository: UserRepository) { self.repository = repository }

    func execute(userId: String) async throws -> User {
        try await repository.getUser(id: userId)
    }
}
```

### Entity
- Plain Swift structs — no Codable, no CoreData, no network dependencies
- Domain entities are different from DTOs (Data Transfer Objects)

---

## Data Layer — Repositories + APIs

### Repository
- Protocol defined in Domain, implementation in Data
- Converts DTOs ↔ Domain Entities
- Handles caching strategy
- Abstracts data source (API vs. local DB)

```swift
// Domain (protocol — no import needed)
protocol UserRepository {
    func getUser(id: String) async throws -> User
}

// Data (implementation)
final class UserRepositoryImpl: UserRepository {
    private let api: UserAPI
    private let cache: UserCache

    func getUser(id: String) async throws -> User {
        if let cached = cache.get(id: id) { return cached }
        let dto = try await api.fetchUser(id: id)
        let user = UserMapper.toDomain(dto)
        cache.set(user)
        return user
    }
}
```

---

## Navigation — Coordinator Pattern

Never put navigation logic in Views or ViewModels.

```swift
protocol AppCoordinator: AnyObject {
    func showDetail(for user: User)
    func showLogin()
}

final class AppCoordinatorImpl: AppCoordinator {
    private var navigationController: UINavigationController
    // or NavigationPath for SwiftUI 4+

    func showDetail(for user: User) {
        let vm = UserDetailViewModel(user: user, ...)
        let view = UserDetailView(viewModel: vm)
        navigationController.push(UIHostingController(rootView: view))
    }
}
```

For SwiftUI 4+ (iOS 16+): use `NavigationStack` + `NavigationPath` — Coordinator manages the path.

---

## Dependency Injection

Manual DI via initializer injection — no property injection, no singletons (except truly global state like analytics).

```swift
// Composition Root (AppDelegate / App struct / SceneDelegate)
let api = UserAPIImpl(session: URLSession.shared)
let repo = UserRepositoryImpl(api: api)
let useCase = FetchUserUseCaseImpl(repository: repo)
let viewModel = UserViewModel(fetchUserUseCase: useCase)
```

For large projects: use a DI container (Resolver, Factory) — not Singletons.

---

## Async/Await Rules

- All async work on background, UI updates on `@MainActor`
- No `DispatchQueue.main.async` — use `@MainActor`
- No completion callbacks — use `async throws`
- Combine only for reactive streams (form validation, search debounce)

---

## Module Boundaries (Scalability)

Features should be independently buildable:
```
App/
  Core/           ← shared utilities, extensions, design system
  Features/
    Auth/         ← self-contained: Presentation + Domain + Data
    Home/
    Profile/
  Services/       ← network, analytics, storage (no UI)
```

Rules:
- A feature module imports only `Core` and `Services` — never another feature
- Features communicate through shared Domain entities, not UI types
- Design system lives in `Core/DesignSystem` — no feature-specific colors/fonts outside

---

## Anti-Patterns to Reject

| Anti-Pattern | What to Do Instead |
|---|---|
| Massive ViewController / Massive View | MVVM — logic in ViewModel |
| ViewModel calling API directly | ViewModel → UseCase → Repository → API |
| Global singletons for state | DI through initializer |
| Navigation in View / ViewModel | Coordinator |
| Domain entity = Codable network model | Separate DTO and Entity, map in Repository |
| `@EnvironmentObject` for deep state | Explicit DI |
| `DispatchQueue.main.async` | `@MainActor` |
| Completion callbacks | `async/await` |
