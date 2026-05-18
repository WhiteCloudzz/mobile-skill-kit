---
name: ios-init
description: Scaffold a new iOS project that compiles immediately in Xcode.
             Uses XcodeGen to produce a proper .xcodeproj, then writes all base
             architecture files (MVVM + Coordinator, APIClient, BaseViewModel, AppError).
context: fork
argument-hint: "[app name, bundle ID, target iOS version, project directory]"
---

# iOS Project Initialization

**Task:** $ARGUMENTS

---

## STEP 1 — GATHER REQUIREMENTS

Before creating anything, confirm:

```
App name:       [e.g. MyApp]
Bundle ID:      [e.g. com.company.myapp]
Minimum iOS:    [e.g. 17.0]
Project dir:    [e.g. /Users/me/Projects/MyApp-iOS]
Features:       [Auth / IAP / Deep Link / Push / Analytics / none]
```

---

## STEP 2 — INSTALL XCODEGEN

XcodeGen generates a real `.xcodeproj` from a YAML config. Without it, Xcode cannot open the project.

```bash
which xcodegen || brew install xcodegen
```

---

## STEP 3 — CREATE PROJECT DIRECTORY AND FOLDER STRUCTURE

```bash
APP_NAME="MyApp"
BUNDLE_ID="com.company.myapp"
PROJECT_DIR="/Users/me/Projects/MyApp-iOS"
MIN_IOS="17.0"

mkdir -p "$PROJECT_DIR"
cd "$PROJECT_DIR"

mkdir -p \
  "${APP_NAME}/App" \
  "${APP_NAME}/Core/Network" \
  "${APP_NAME}/Core/Storage" \
  "${APP_NAME}/Core/Extensions" \
  "${APP_NAME}/Core/DI" \
  "${APP_NAME}/Features/Home/Presentation" \
  "${APP_NAME}/Features/Home/Domain" \
  "${APP_NAME}/Features/Home/Data" \
  "${APP_NAME}/Domain/Models" \
  "${APP_NAME}/Domain/Errors" \
  "${APP_NAME}/Data/DTOs" \
  "${APP_NAME}/Resources/Assets.xcassets/AccentColor.colorset" \
  "${APP_NAME}/Resources/Assets.xcassets/AppIcon.appiconset" \
  "${APP_NAME}Tests/Features/Home"
```

---

## STEP 4 — WRITE project.yml (XcodeGen config)

Write `project.yml` at the project root. This file defines the entire Xcode project.

```yaml
# project.yml
name: MyApp
options:
  bundleIdPrefix: com.company
  createIntermediateGroups: true
  deploymentTarget:
    iOS: "17.0"
  xcodeVersion: "16"

packages:
  firebase-ios-sdk:
    url: https://github.com/firebase/firebase-ios-sdk
    from: "11.0.0"

targets:
  MyApp:
    type: application
    platform: iOS
    deploymentTarget: "17.0"
    sources:
      - path: MyApp
        excludes:
          - "**/*.md"
    resources:
      - MyApp/Resources
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: com.company.myapp
        SWIFT_VERSION: "5.10"
        MARKETING_VERSION: "1.0"
        CURRENT_PROJECT_VERSION: "1"
        ENABLE_PREVIEWS: "YES"
        DEBUG_INFORMATION_FORMAT: dwarf-with-dsym
        ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon
        ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME: AccentColor
      configs:
        Debug:
          DEBUG_INFORMATION_FORMAT: dwarf
        Release:
          DEBUG_INFORMATION_FORMAT: dwarf-with-dsym
    dependencies:
      - package: firebase-ios-sdk
        product: FirebaseAnalytics
      - package: firebase-ios-sdk
        product: FirebaseCrashlytics
    scheme:
      gatherCoverageData: true
      testTargets:
        - name: MyAppTests
          parallelizable: true
          randomExecutionOrder: true

  MyAppTests:
    type: bundle.unit-test
    platform: iOS
    deploymentTarget: "17.0"
    sources:
      - MyAppTests
    settings:
      base:
        SWIFT_VERSION: "5.10"
    dependencies:
      - target: MyApp
```

---

## STEP 5 — WRITE REQUIRED ASSET FILES

XcodeGen requires asset catalog files to exist before generation.

```json
// MyApp/Resources/Assets.xcassets/Contents.json
{
  "info": { "author": "xcode", "version": 1 }
}
```

```json
// MyApp/Resources/Assets.xcassets/AccentColor.colorset/Contents.json
{
  "colors": [{ "idiom": "universal" }],
  "info": { "author": "xcode", "version": 1 }
}
```

```json
// MyApp/Resources/Assets.xcassets/AppIcon.appiconset/Contents.json
{
  "images": [{ "idiom": "universal", "platform": "ios", "size": "1024x1024" }],
  "info": { "author": "xcode", "version": 1 }
}
```

---

## STEP 6 — WRITE SOURCE FILES

### App Entry Point
```swift
// MyApp/App/MyAppApp.swift
import SwiftUI

@main
struct MyAppApp: App {
    @StateObject private var coordinator = AppCoordinator()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(coordinator)
        }
    }
}
```

### Root Coordinator
```swift
// MyApp/App/AppCoordinator.swift
import SwiftUI

@MainActor
final class AppCoordinator: ObservableObject {
    @Published var path = NavigationPath()

    enum Route: Hashable {
        case home
        case detail(id: String)
        case settings
    }

    func push(_ route: Route) { path.append(route) }
    func pop() { path.removeLast() }
    func popToRoot() { path.removeLast(path.count) }
}
```

### Root View
```swift
// MyApp/App/RootView.swift
import SwiftUI

struct RootView: View {
    @EnvironmentObject private var coordinator: AppCoordinator

    var body: some View {
        NavigationStack(path: $coordinator.path) {
            HomeView()
                .navigationDestination(for: AppCoordinator.Route.self) { route in
                    switch route {
                    case .home: HomeView()
                    case .detail(let id): Text("Detail: \(id)")
                    case .settings: Text("Settings")
                    }
                }
        }
    }
}
```

### Home Feature — Domain Layer

```swift
// MyApp/Features/Home/Domain/HomeRepository.swift
protocol HomeRepository {
    func fetchWelcomeMessage() async throws -> String
}
```

```swift
// MyApp/Features/Home/Domain/FetchWelcomeMessageUseCase.swift
protocol FetchWelcomeMessageUseCase {
    func execute() async throws -> String
}

final class FetchWelcomeMessageUseCaseImpl: FetchWelcomeMessageUseCase {
    private let repository: HomeRepository
    init(repository: HomeRepository) { self.repository = repository }

    func execute() async throws -> String {
        try await repository.fetchWelcomeMessage()
    }
}
```

### Home Feature — Data Layer

```swift
// MyApp/Features/Home/Data/HomeRepositoryImpl.swift
final class HomeRepositoryImpl: HomeRepository {
    func fetchWelcomeMessage() async throws -> String {
        // Replace with real API call
        return "Welcome to MyApp"
    }
}
```

### Home Feature — Presentation Layer

```swift
// MyApp/Features/Home/Presentation/HomeView.swift
import SwiftUI

struct HomeView: View {
    @StateObject private var viewModel: HomeViewModel

    init(viewModel: HomeViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        VStack {
            switch viewModel.state {
            case .idle, .loading:
                ProgressView()
            case .loaded(let message):
                Text(message).font(.largeTitle)
            case .error(let message):
                Text(message).foregroundStyle(.red)
            }
        }
        .navigationTitle("Home")
        .task { await viewModel.load() }
    }
}
```

```swift
// MyApp/Features/Home/Presentation/HomeViewModel.swift
import Foundation

@MainActor
final class HomeViewModel: ObservableObject {
    enum State {
        case idle, loading
        case loaded(String)
        case error(String)
    }

    @Published private(set) var state: State = .idle
    private let useCase: FetchWelcomeMessageUseCase

    init(useCase: FetchWelcomeMessageUseCase) {
        self.useCase = useCase
    }

    func load() async {
        state = .loading
        do {
            let message = try await useCase.execute()
            state = .loaded(message)
        } catch {
            state = .error(error.localizedDescription)
        }
    }
}
```

### Composition Root (DI)

```swift
// MyApp/Core/DI/AppFactory.swift
enum AppFactory {
    static func makeHomeViewModel() -> HomeViewModel {
        let repository = HomeRepositoryImpl()
        let useCase = FetchWelcomeMessageUseCaseImpl(repository: repository)
        return HomeViewModel(useCase: useCase)
    }
}
```

### Updated RootView — uses factory for DI

```swift
// Update RootView.swift navigationDestination for .home:
case .home:
    HomeView(viewModel: AppFactory.makeHomeViewModel())
```

### Home Feature — Test

```swift
// MyAppTests/Features/Home/HomeViewModelTests.swift
import XCTest
@testable import MyApp

final class HomeViewModelTests: XCTestCase {
    func test_load_setsLoadedState() async {
        // Arrange
        let mockUseCase = MockFetchWelcomeMessageUseCase(result: "Hello")
        let sut = await HomeViewModel(useCase: mockUseCase)

        // Act
        await sut.load()

        // Assert
        guard case .loaded(let message) = await sut.state else {
            return XCTFail("Expected loaded state")
        }
        XCTAssertEqual(message, "Hello")
    }
}

private final class MockFetchWelcomeMessageUseCase: FetchWelcomeMessageUseCase {
    private let result: String
    init(result: String) { self.result = result }
    func execute() async throws -> String { result }
}
```

### Error Type
```swift
// MyApp/Domain/Models/AppError.swift
import Foundation

enum AppError: LocalizedError {
    case network(URLError)
    case server(statusCode: Int, message: String?)
    case decoding(DecodingError)
    case unauthorized
    case unknown(Error)

    var errorDescription: String? {
        switch self {
        case .network(let e): return e.localizedDescription
        case .server(let code, let msg): return msg ?? "Server error \(code)"
        case .decoding: return "Data format error"
        case .unauthorized: return "Please sign in again"
        case .unknown(let e): return e.localizedDescription
        }
    }
}
```

### API Client
```swift
// MyApp/Core/Network/APIClient.swift
import Foundation

protocol APIClientProtocol {
    func request<T: Decodable>(_ endpoint: Endpoint, as type: T.Type) async throws -> T
}

struct Endpoint {
    let path: String
    let method: String
    let body: Data?
    let baseURL: URL

    func urlRequest() throws -> URLRequest {
        let url = baseURL.appending(path: path)
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.httpBody = body
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        return request
    }
}

final class APIClient: APIClientProtocol {
    private let session: URLSession
    private let decoder: JSONDecoder

    init(session: URLSession = .shared) {
        self.session = session
        self.decoder = JSONDecoder()
        self.decoder.keyDecodingStrategy = .convertFromSnakeCase
        self.decoder.dateDecodingStrategy = .iso8601
    }

    func request<T: Decodable>(_ endpoint: Endpoint, as type: T.Type) async throws -> T {
        let (data, response) = try await session.data(for: try endpoint.urlRequest())
        guard let http = response as? HTTPURLResponse else {
            throw AppError.network(URLError(.badServerResponse))
        }
        if http.statusCode == 401 { throw AppError.unauthorized }
        guard (200...299).contains(http.statusCode) else {
            throw AppError.server(statusCode: http.statusCode, message: nil)
        }
        do {
            return try decoder.decode(T.self, from: data)
        } catch let e as DecodingError {
            throw AppError.decoding(e)
        }
    }
}
```

### Test Placeholder
```swift
// MyAppTests/MyAppTests.swift
import XCTest
@testable import MyApp

final class MyAppTests: XCTestCase {
    func testPlaceholder() {
        XCTAssertTrue(true)
    }
}
```

---

## STEP 7 — GENERATE THE XCODE PROJECT

```bash
cd "$PROJECT_DIR"
xcodegen generate
```

This produces `MyApp.xcodeproj`. Verify:

```bash
ls -la MyApp.xcodeproj/project.pbxproj
```

---

## STEP 8 — VERIFY IT BUILDS

```bash
xcodebuild \
  -project MyApp.xcodeproj \
  -scheme MyApp \
  -destination 'generic/platform=iOS Simulator' \
  -configuration Debug \
  build \
  CODE_SIGN_IDENTITY="" \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGNING_ALLOWED=NO \
  | tail -5
```

Expected last line: `** BUILD SUCCEEDED **`

If build fails, show the full output and fix before reporting success.

---

## STEP 9 — GIT SETUP

```bash
cd "$PROJECT_DIR"
cat > .gitignore << 'EOF'
.DS_Store
*.xcuserstate
xcuserdata/
DerivedData/
.build/
*.ipa
*.dSYM.zip
*.dSYM
Pods/
.swiftpm/
GoogleService-Info.plist
Secrets.swift
*.env
EOF

git init
git add .
git commit -m "Initial iOS project scaffold"
```

---

## SUMMARY

Report to user:
- `xcodebuild` output (SUCCEEDED or FAILED)
- Full path to `.xcodeproj`
- Files created (grouped by folder)
- How to open: `open MyApp.xcodeproj`
- Manual steps in Xcode:
  - Signing & Capabilities → set Team
  - Add `GoogleService-Info.plist` if Firebase is used
  - Run on simulator: ⌘R
