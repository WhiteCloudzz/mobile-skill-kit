# iOS Review — Quick Scan (All Categories)

Scan the provided Swift file. Report all genuine findings in Turkish. No false positives.

---

## 🔴 CRITICAL

**Retain Cycle**
- `Task { self.` without `[weak self]`
- Stored closure `var onX: (() -> Void)?` called as `onX = { self. }` without `[weak self]`
- `var delegate: SomeProtocol` (not weak) — should be `weak var delegate`
- `Timer.scheduledTimer(...) { _ in self. }` without `[weak self]`

**Business Logic in View**
- Inside `struct ...View` or `UIViewController`: URLSession call, repository call, data transformation, or calculation → move to ViewModel

**Coordinator/Nav Violation**
- `NavigationPath` or `navigationController.push` called directly inside a ViewModel → move to Coordinator/View

---

## 🟠 HIGH

**Force Unwrap / Force Try**
- `variable!`, `array.first!`, `URL(string:...)!`, `try!` anywhere outside tests

**Concurrency**
- UI update (`@Published`, `DispatchQueue.main`, label/view property) from non-`@MainActor` context
- `Task.detached { }` without explicit justification
- Multiple Tasks mutating the same mutable value without Actor or lock

**SwiftUI Performance**
- `@ObservedObject var vm = MyVM()` initialized inline (not injected) → use `@StateObject`
- Expensive computation (sort, filter, map) directly in `var body` → cache with `.onChange` or ViewModel
- `.id(UUID())` applied unconditionally → only use when reset is intentional

**Combine**
- `.sink { self. }` without `[weak self]` and without `.store(in: &cancellables)`

---

## 🟡 MEDIUM

**Error Handling**
- `try?` on a critical operation where the error should be surfaced
- `catch { print(error) }` with no typed error handling
- `Task { try await riskyOp() }` with no do-catch → error silently dropped

**Testability**
- `let service = ConcreteService()` injected directly instead of a protocol
- `UserManager.shared` or any singleton accessed inside a class instead of injected
- `init() { NetworkService.shared.connect() }` — side effect in constructor

**Code Quality**
- Method longer than 30 lines → split into private helpers
- Magic number or string: `if count > 10` without a named constant
- Nesting deeper than 2 levels without early `guard` returns
- Same mapping/transformation duplicated in multiple places

---

## 🔵 DEAD CODE

- Unused `import` (no type or function from that module used in this file)
- Function or method that is never called
- Type (class/struct/enum/protocol) with no references in this file
- Commented-out code blocks
- Code after a `return` or `throw` (unreachable)
- Empty override body: `override func viewDidLoad() { }` with no `super` call
- Unnecessary `else` after a `guard`/`return`
- Protocol with a single conforming type and no test mock → use concrete type directly
- Unused parameter or variable
- Comment that just restates the function name
- `// TODO:` or `// FIXME:` without a ticket reference

---

## ⚪ LOW / INFO

- `public` access level when `internal` would suffice
- Deprecated API usage
- Naming convention violation (Swift API Design Guidelines)
- Unnecessary `@discardableResult`

---

## REPORT FORMAT

```
## 🔍 iOS Kod İncelemesi
**Dosya:** [filename]
**Toplam Bulgu:** [N] (Kritik: X | Yüksek: X | Orta: X | Ölü Kod: X | Düşük: X)

### 🔴 KRİTİK
**[Sorun adı]**
- Satır: [N]
- Kod: `[satır]`
- Sorun: [max 1 cümle]
- Öneri: [max 1 cümle]

### 🟠 YÜKSEK
...
### 🟡 ORTA
...
### 🔵 ÖLÜM KOD
...
### ⚪ DÜŞÜK
...
```

If no findings at all: output nothing (silent pass).
