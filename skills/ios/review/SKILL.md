---
name: ios-review
description: Review an iOS source file and report on architectural compliance, Swift best
             practices, memory management, concurrency, SwiftUI performance, code quality,
             error handling, and testability. For security vulnerabilities use
             ios/security/SKILL.md — they are not covered here.
context: fork
argument-hint: "[path of the file to review]"
---

# iOS Code Review Task

Review the specified iOS source file for code quality.

**Target to review:** $ARGUMENTS

## REVIEW PROTOCOL

1. Read the target file
2. Check ALL categories below without exception
3. Sort findings by severity
4. Report only — do not modify code
5. Do not write false positives if no real findings exist

---

## CATEGORY 1 — CRITICAL

**Architecture Violation**
```
Business logic in the View — inside a SwiftUI View or UIViewController:
  - Direct network call
  - Data transformation / calculation
  - Repository call
  → Move to ViewModel or Service

Clean Architecture layer violation:
  - Direct Repository call from UI layer (ViewModel bypassed)
  - Domain model leaking into UI (entity passed directly to View)

Coordinator/NavigationStack pattern violation:
  - NavigationPath manipulation inside ViewModel
  - Direct screen push / present from View (bypasses Coordinator)
```

**Memory Leak — Retain Cycle**
```
Strong self reference in closures:
  Task { self.doSomething() }          // ❌ self is held until Task completes
  viewModel.onComplete = { self.show() } // ❌ cycle
  → [weak self] guard let self else { return }

Timer retain cycle:
  Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
      self.update()  // ❌ self → timer → self
  }

Strong delegate reference:
  var delegate: MyDelegate  // ❌ should be weak
```

---

## CATEGORY 2 — HIGH

**Swift Safe Usage**
```
Force unwrap — crash risk:
  let user = users.first!
  let url = URL(string: urlString)!
  → use guard let / if let / ??

Force try — silent crash:
  let data = try! encoder.encode(model)
  → catch with do-catch

Unnecessary implicitly unwrapped optional:
  var name: String!  // unnecessary outside DI or IBOutlet
```

**Concurrency Issues**
```
Missing MainActor — UI update on non-main thread:
  DispatchQueue.global().async {
      self.viewModel.items = results  // ❌ update @Published from main
  }
  → @MainActor or await MainActor.run { }

Structured concurrency violation:
  Task.detached { }  // outside parent lifecycle — usually wrong
  → Task { } or .task { } in viewModel

Actor isolation violation:
  // UI update from non-isolated method inside @MainActor class
  nonisolated func update() { self.label = "x" }  // ❌

Data race risk:
  // Multiple Tasks accessing the same mutable state, no Actor or lock
```

**SwiftUI Performance**
```
@ObservedObject instead of @StateObject — lifecycle issue:
  @ObservedObject var viewModel = MyViewModel()  // ❌ recreated on every parent rebuild
  → @StateObject

Large @State object — unnecessary rebuild:
  @State var model: HeavyModel  // view rebuilds on every field change
  → only take necessary fields into @State or move to ViewModel

Expensive computation in View body:
  var body: some View {
      let sorted = items.sorted { ... }  // ❌ sorts on every render
      → cache with .onChange or move to ViewModel

.id() misuse:
  view.id(UUID())  // ❌ entire subtree is recreated on every render
  → only use when reset is actually needed
```

**@ObservableObject / @Observable Misuse**
```
Non-@Published property change not triggering updates:
  var computed: String { ... }  // in ViewModel — change is not published
  → add @Published or use @Observable macro (iOS 17+)

Missing [weak self] in Combine sink:
  viewModel.$items.sink { self.reload() }  // ❌ not stored in cancellables
  → .store(in: &cancellables) and [weak self]
```

---

## CATEGORY 3 — MEDIUM

**Error Handling**
```
Silent error swallowing with try? (in critical operation):
  let result = try? service.save(data)  // error is lost
  → catch with do-catch, surface to user or log it

Generic catch — error type not specified:
  catch { print(error) }  // which error? how should it be handled?
  → catch let error as AppError { ... }

Error not surfaced to user:
  Task { try? await loadData() }  // error silently swallowed
  → update ViewModel.error state

Task errors not caught:
  Task { try await riskyOperation() }  // ❌ error does not propagate
  → Task { do { try await ... } catch { ... } }
```

**Testability Issues**
```
Concrete type injected — mocking is impossible:
  let service = NetworkService()  // ❌ directly instead of protocol
  → init(service: NetworkServiceProtocol)

Singleton dependency:
  let user = UserManager.shared.currentUser  // ❌ no test isolation
  → inject via DI

Side effect in constructor:
  init() { NetworkService.shared.connect() }  // ❌ complex test setup
  → extract as lazy or explicit method

Global state usage:
  UserDefaults.standard.set(...)  // ❌ tests affect each other
  → inject UserDefaultsProtocol
```

**Code Quality**
```
Long method (>30 lines):
  func configure() { ... 50 lines ... }
  → split into meaningful private methods

Magic number / string:
  if items.count > 10 { }  // what is 10?
  → private let maximumItemCount = 10

Deep nested if — no early return:
  if let a = a {
      if let b = b {
          if condition { doSomething() }  // 3 levels deep
      }
  }
  → guard let a, let b else { return }
    guard condition else { return }

Duplicate code (DRY violation):
  // Same mapping / transformation in multiple places
  → extract to extension or helper
```

---

## CATEGORY 4 — DEAD CODE / UNNECESSARY CODE

```
Unused import:
  import Foundation  // no Foundation API is used
  import Combine     // no Combine type or operator present

Never-called function / method:
  func legacyFetch() { ... }  // not called anywhere in the project

Never-used type (class / struct / enum / protocol):
  struct OldUserModel { ... }  // no reference in any other file

Old code blocks commented out:
  // let result = oldService.fetch()
  // completion(result)

Unreachable code:
  return value
  doSomethingElse()  // after return — never executes

Empty method body (if not intentional):
  func didReceiveMemoryWarning() { }  // overridden but empty

Unnecessary else (after early exit):
  guard condition else { return }
  } else {  // ← else is unnecessary, guard already returned
      doSomething()
  }

Over-abstraction for a single use:
  protocol FetchableOnce { func fetch() }  // only 1 concrete type, protocol is pointless
  // → use the concrete type directly

Unused parameter / variable:
  func process(_ data: Data, _ unused: String) { }  // unused is never used
  let _ = expensiveCall()  // return value discarded unknowingly

Comment adds no meaning:
  // Fetch data
  func fetchData() { }  // the function name already says it

TODO / FIXME comments (without a ticket reference):
  // TODO: fix this later
  // FIXME: remove hardcoded value
```

## CATEGORY 5 — LOW / INFO

```
Access level wider than needed (internal is sufficient instead of public)
Unnecessary use of @discardableResult
Usage of deprecated APIs
Naming convention violation (Swift API Design Guidelines)
```

---

## REPORT FORMAT

```
## 🔍 iOS Code Review Report
**File:** [file name]
**Total Findings:** [N] (Critical: X | High: X | Medium: X | Dead Code: X | Low: X)

### 🔴 CRITICAL
**[Issue name]**
- Line: [N]
- Code: `[problematic line]`
- Issue: [what is wrong, max 1 sentence]
- Suggestion: [how to fix, max 1 sentence]

### 🟠 HIGH
...

### 🟡 MEDIUM
...

### 🔵 LOW
...
```

If no issues found:
```
✅ Code review complete — no findings.
```

Report all findings in Turkish.
