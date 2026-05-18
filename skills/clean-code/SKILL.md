---
name: clean-code
description: Use when writing, reviewing, or refactoring any code — enforces no trash code, scalable structure, and readable codebase. Invoke before committing or creating a PR.
---

# Clean Code

## The Core Rule

**Every line you write must earn its place. If it doesn't, delete it.**

Code is read 10× more than it is written. Write for the next developer, not for the compiler.

---

## No Trash Code

### Dead Code — Delete It
- Commented-out code blocks → delete, git history exists for a reason
- Unused imports → delete
- Unused variables, functions, classes → delete
- Unreachable branches → delete
- TODO / FIXME without a linked ticket → fix now or delete

```swift
// ❌ Trash
// let result = oldCalculation(x)
let result = newCalculation(x)

// ✅ Clean
let result = newCalculation(x)
```

### Debug Artifacts — Delete Before Committing
- `print()`, `NSLog()`, `debugPrint()` → remove
- `console.log()`, `Log.d()`, `Timber.d()` without meaningful purpose → remove
- Hardcoded test values ("admin", "test@test.com", "123456") → remove

### Magic Numbers and Strings — Name Them
```swift
// ❌
if retryCount > 3 { ... }
let url = "https://api.example.com/v2/users"

// ✅
let maxRetryCount = 3
if retryCount > maxRetryCount { ... }
let usersEndpoint = "/v2/users"
```

### Over-Engineering — YAGNI
- Don't build abstractions for hypothetical future requirements
- Don't add parameters "just in case"
- Don't create base classes with one subclass
- Don't add feature flags for features that already work
- Three similar lines is better than a premature abstraction

---

## Structure

### Single Responsibility
Every file, class, and function has **one reason to change**.

```swift
// ❌ One class doing everything
class UserManager {
    func fetchUser() { }
    func saveToDatabase() { }
    func formatForDisplay() { }
    func sendEmail() { }
}

// ✅ Each class owns one thing
class UserRepository { func fetch() { } }
class UserFormatter { func format(_ user: User) { } }
class EmailService { func send(to: User) { } }
```

### File Size Signal
- A file growing past ~200 lines is a signal it's doing too much
- A function longer than ~30 lines is a signal it should be split
- More than 3 levels of nesting → use early return / extract function

```swift
// ❌ Deep nesting
func process() {
    if isValid {
        if hasPermission {
            if !isExpired {
                doWork()
            }
        }
    }
}

// ✅ Early return
func process() {
    guard isValid else { return }
    guard hasPermission else { return }
    guard !isExpired else { return }
    doWork()
}
```

### DRY — Don't Repeat Yourself
- Same logic appearing twice → extract to a shared function
- Same string appearing twice → extract to a constant
- Same UI component appearing twice → extract to a reusable component
- Exception: duplication is better than the wrong abstraction. Only extract when the meaning is the same, not just the shape.

---

## Naming

Names should make intent obvious — no abbreviations, no single letters (except loop counters), no generic names.

```swift
// ❌
let d: [String: Any]
func proc(_ u: User) -> Bool
var flag = false

// ✅
let userProfileCache: [String: UserProfile]
func isEligibleForPremium(_ user: User) -> Bool
var isLoading = false
```

Rules:
- Booleans: `is`, `has`, `can`, `should` prefix
- Functions: verb + noun (`fetchUser`, `saveOrder`, `validateEmail`)
- Collections: plural (`users`, `orders`)
- No `Manager`, `Helper`, `Utils` — these are naming failures; name what it actually does

---

## Scalability Checklist

Before committing, verify:

- [ ] No file has more than one reason to change
- [ ] No logic is duplicated across more than one place
- [ ] No commented-out code remains
- [ ] No debug print statements remain
- [ ] No magic numbers/strings without named constants
- [ ] No functions longer than ~30 lines (split if needed)
- [ ] No nesting deeper than 3 levels (use early return)
- [ ] No unused imports, variables, or functions
- [ ] No over-engineered abstractions (YAGNI)
- [ ] Every name communicates intent without needing a comment

---

## The Broken Window Rule

Never leave a codebase worse than you found it. If you touch a file, leave it cleaner.
Don't let small violations accumulate — they compound into unmaintainable code.
