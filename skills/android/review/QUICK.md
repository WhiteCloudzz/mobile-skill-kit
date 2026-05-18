# Android Review — Quick Scan (All Categories)

Scan the provided Kotlin/Java file. Report all genuine findings in Turkish. No false positives.

---

## 🔴 CRITICAL

**Architecture Violation**
- Direct Retrofit/Firebase/network call inside Fragment or Activity (not delegated to ViewModel/Repository)
- ViewModel calling Repository directly bypassing UseCase (if UseCases are present in project)
- Android type (`Context`, `View`, `Fragment`) imported or used inside a UseCase or Repository

**Context Leak**
- `class X(val context: Context)` or `val context: Activity` stored as a field in a long-lived object → inject `ApplicationContext`

**ViewBinding Not Nulled**
- Fragment has `_binding` field but `onDestroyView` does NOT contain `_binding = null`

**Hilt DI Bypass**
- `val repo = ConcreteRepository(db)` created manually inside ViewModel or Fragment → inject via constructor

---

## 🟠 HIGH

**NPE Risk**
- `variable!!` anywhere in production code → use `?.let`, `?: return`, or `requireNotNull()`

**GlobalScope / runBlocking**
- `GlobalScope.launch` → use `viewModelScope` or `lifecycleScope`
- `runBlocking` outside test code → use proper coroutine scope

**UI Update from Wrong Dispatcher**
- Assigning to `_stateFlow.value` or `_liveData.value` inside `Dispatchers.IO` block without `withContext(Dispatchers.Main)`

**Lifecycle-Unaware Observer**
- `liveData.observeForever { }` without a corresponding `removeObserver` call → use `observe(viewLifecycleOwner)`

**RecyclerView**
- `adapter.notifyDataSetChanged()` → use `ListAdapter` with `DiffUtil`
- Click listener allocated inside `onBindViewHolder` (new lambda per bind) → set once in `ViewHolder.init`

**Compose Performance**
- Expensive computation (sort, filter, map) directly in Composable body without `remember` → use `remember(key) { ... }`
- Side effect (data load, subscription) directly in Composable body → use `LaunchedEffect`
- Lambda passed to `onClick` capturing state directly → wrap in `remember { { ... } }`

**ViewModel Issues**
- `View` or `Context` reference stored as field in ViewModel
- Coroutine launched with `CoroutineScope(Dispatchers.IO)` instead of `viewModelScope`
- `savedStateHandle` not used for values that must survive process death

---

## 🟡 MEDIUM

**Error Handling**
- Empty catch block: `catch (e: Exception) { }` → log or update UiState.Error
- `getOrNull()!!` on a Result → use `onSuccess`/`onFailure`
- Exception caught but UI state not updated → user sees no error

**Room**
- N+1 query: loop calling DAO per row → use `@Relation` with `@Transaction`
- Multi-table write without `@Transaction` → partial failure leaves inconsistent state
- Frequently queried column without `@Index`

**Testability**
- Concrete type in constructor instead of interface: `class VM(val repo: ConcreteRepo)` → use interface
- `init { loadData() }` side effect → extract to explicit method for testability

**Code Quality**
- Method or Composable longer than 40 lines → split
- Magic number/string without named constant
- Non-exhaustive `when` on sealed class without `else` → add missing branch
- Same transformation duplicated in multiple places

---

## 🔵 DEAD CODE

- Unused `import` statement
- Function, class, or interface never referenced
- Commented-out code blocks
- Unreachable code (after `return`/`throw`, or `else` branch of fully-closed `sealed` `when`)
- Empty `override fun onStop() { }` with no super call and no content
- Unnecessary `else` after early `return`/`throw`
- Interface or abstract class with a single implementation and no test mock → use concrete type
- Unused variable or parameter
- Comment that restates the function name
- `// TODO:` or `// FIXME:` without ticket reference
- Missing `testTag` on interactive Compose element → not dead code but untestable (flag as LOW)
- Missing `contentDescription` on icon-only interactive element → flag as LOW

---

## ⚪ LOW / INFO

- Access level wider than needed (`public` when `internal` suffices)
- Kotlin idiom violation (for-loop instead of `forEach`, missing `let`/`apply`/`run`)
- Naming convention violation (Kotlin coding conventions)
- Deprecated API usage
- `copy()` misuse breaking immutability

---

## REPORT FORMAT

```
## 🔍 Android Kod İncelemesi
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
### 🔵 ÖLÜ KOD
...
### ⚪ DÜŞÜK
...
```

If no findings at all: output nothing (silent pass).
