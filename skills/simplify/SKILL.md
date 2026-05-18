---
name: simplify
description: Post-implementation complexity review. After code works and tests pass, look for
             unnecessary abstractions, over-engineering, redundant layers, and code that could
             be replaced by a standard library call. Distinct from clean-code — this runs AFTER
             the feature works, not during writing.
---

# Simplify

## Purpose

`clean-code` runs while writing — it prevents trash code.
`simplify` runs after the code works — it finds over-engineering and unnecessary complexity.

**These are two different passes with two different questions:**
- `clean-code`: "Is this code readable and does it follow standards?"
- `simplify`: "Do we actually need all of this? Could it be fewer lines / fewer types / fewer layers?"

---

## The Rule

**The simplest code that correctly solves the problem is the right code. Complexity must be justified — every abstraction layer, every protocol, every generic type must earn its place.**

---

## When to Run

After:
- Feature is implemented
- Tests are green
- `clean-code` pass is done

Before:
- Code review
- PR open
- Committing to main

---

## Step 1 — Abstraction Audit

Read each file changed in this feature. For each type/class/protocol/interface, ask:

> "What would break if I removed this?"

| If the answer is... | Action |
|---------------------|--------|
| "Nothing — it's only ever used in one place" | Inline it |
| "The tests would fail" | Keep it |
| "I might need it later" | Remove it (YAGNI) |
| "It makes testing easier" | Keep only if it's actually tested |

**Common over-abstractions in mobile:**

```swift
// OVER-ENGINEERED — protocol with one implementation, never tested via mock
protocol HomeDataProvider {
    func getData() async -> [Item]
}
class HomeDataProviderImpl: HomeDataProvider { ... }

// SIMPLER — just the struct/class, add protocol when second impl exists
struct HomeDataService {
    func getData() async -> [Item] { ... }
}
```

```kotlin
// OVER-ENGINEERED — UseCase wrapping a single repository call with no logic
class GetUsernameUseCase @Inject constructor(private val repo: UserRepository) {
    operator fun invoke(): String = repo.getUsername()
}

// SIMPLER — call repository directly from ViewModel for pure passthrough
val username: String get() = userRepository.getUsername()
```

---

## Step 2 — Indirection Audit

Count the layers of indirection to get from a user action to the result.

**Healthy:** User taps button → ViewModel → UseCase → Repository → API call
**Over-engineered:** User taps button → ViewModel → UseCase → Mapper → Factory → Strategy → Repository → DTO factory → API call

For each extra layer, ask: "What invariant does this layer enforce?" If there's no clear answer, merge it up.

---

## Step 3 — Standard Library Check

Look for code that reinvents standard library functions:

**iOS:**
```swift
// Custom — can simplify
func firstNonNil<T>(_ array: [T?]) -> T? {
    for item in array { if let item { return item } }
    return nil
}
// Simpler
array.compactMap { $0 }.first

// Custom filter+map combo
var results: [String] = []
for item in items {
    if item.isActive { results.append(item.name) }
}
// Simpler
let results = items.filter(\.isActive).map(\.name)
```

**Android:**
```kotlin
// Custom — can simplify
fun <T> List<T>.firstOrDefault(default: T, predicate: (T) -> Boolean): T {
    for (item in this) { if (predicate(item)) return item }
    return default
}
// Simpler
list.firstOrNull { predicate(it) } ?: default

// Manual null handling
val name: String
if (user != null) { name = user.name } else { name = "Unknown" }
// Simpler
val name = user?.name ?: "Unknown"
```

---

## Step 4 — Generic/Type Parameter Audit

Generics are powerful but often abused:

```swift
// Does this generic actually serve multiple concrete types?
class DataLoader<T: Decodable, U: Identifiable> where U.ID == String {
    // if this is only ever instantiated with Item and never reused
    // → remove the generics, use Item directly
}
```

Ask: "How many times is this generic type actually instantiated with different type parameters?" If once: remove the generic.

---

## Step 5 — Configuration Object Audit

```kotlin
// OVER-ENGINEERED — builder for a value that's set once
val config = NetworkConfig.Builder()
    .baseUrl(AppConfig.apiBaseUrl)
    .timeout(30)
    .retries(3)
    .build()

// SIMPLER — data class
data class NetworkConfig(
    val baseUrl: String,
    val timeout: Int = 30,
    val retries: Int = 3
)
val config = NetworkConfig(baseUrl = AppConfig.apiBaseUrl)
```

---

## Step 6 — Re-run Tests

After any simplification:

```bash
# iOS
xcodebuild test -scheme AppTests -destination 'platform=iOS Simulator,name=iPhone 16' | tail -5

# Android
./gradlew testDebugUnitTest | tail -10
```

**If tests fail after simplification:** the abstraction was load-bearing. Revert and keep it.

---

## Output Format

After completing the simplify pass, report:

```
SIMPLIFY PASS — [Feature Name]

Removed:
- [file]: [what was removed and why]
- [file]: [inlined X into Y because X had only one call site]

Kept:
- [protocol/class]: [reason it's kept — tested via mock / multiple implementations / etc.]

Tests: [N/N pass] — still green after simplification
```

If nothing was simplified: "No unnecessary complexity found — implementation is already minimal."

---

## Anti-Patterns to Watch For

| Anti-Pattern | Signal | Fix |
|---|---|---|
| Protocol with one concrete type | Never mocked in tests | Remove protocol, use type directly |
| UseCase that just delegates | No logic, no transformation | Inline into ViewModel |
| Builder pattern for 2 fields | Only ever built one way | Use plain struct/data class |
| Mapper class for 1 conversion | Never reused | Inline as extension function |
| Generic with one instantiation | Only `<Item>` ever seen | Remove type parameter |
| Abstract base class with one subclass | No variation | Merge into single class |
