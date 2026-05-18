---
name: android-review
description: Review an Android source file for architectural compliance, Kotlin best practices, memory leaks,
             coroutines, Compose performance, code quality, error handling and testability,
             then report findings. For security vulnerabilities use
             android/security/SKILL.md — not covered here.
context: fork
argument-hint: "[file path to review]"
---

# Android Code Review Task

Review the specified Android source file for code quality.

**Target to review:** $ARGUMENTS

## REVIEW PROTOCOL

1. Read the target file
2. Check ALL categories below without omission
3. Sort findings by severity
4. Report only — do not modify code
5. Do not write false positives if there are no real findings

---

## CATEGORY 1 — CRITICAL

**Architecture Violation**
```
Business logic in Fragment / Activity:
  - Direct network call (Retrofit, Firebase)
  - Data transformation / business rule
  - Direct Repository call
  → Move to ViewModel + UseCase

Clean Architecture layer violation:
  - ViewModel accessing data source directly (Repository bypassed)
  - UI model leaking into domain/data layer
  - Android import (Context, View, Fragment) inside UseCase

Hilt DI violation:
  - Creating dependency outside constructor:
      val repo = CircleRepository(db)  // ❌ DI bypass
  - Manual singleton management instead of @Singleton
```

**Memory Leak — Lifecycle Error**
```
Context leak — Activity context passed to a long-lived object:
  class MyRepository(val context: Context)  // ❌ held even after Activity is destroyed
  → Inject ApplicationContext

ViewBinding not nulled in Fragment's onDestroyView:
  private var _binding: FragmentBinding? = null
  override fun onDestroyView() {
      super.onDestroyView()
      // _binding = null  ← missing → leak
  }

Lifecycle-unaware listener:
  // removeObserver / removeListener not called in Fragment onDestroyView
  viewModel.liveData.observeForever { ... }  // ❌ forever = leak

Non-static inner class — holds Activity reference:
  class MyTask : AsyncTask<...>() { ... }  // inner class → Activity leak
  → static or WeakReference

RecyclerView Adapter holding Fragment/Activity reference:
  inner class MyAdapter : RecyclerView.Adapter<...>() {  // ❌ inner = implicit outer ref
      fun onClick() { fragment.navigate(...) }  // ❌ Fragment held by Adapter
  }
  → Make Adapter a top-level class; pass click callbacks as lambda parameters

Fragment backstack memory leak:
  // Fragment replaced but not added to backstack with correct state handling
  supportFragmentManager.beginTransaction()
      .replace(R.id.container, NewFragment())
      .commit()  // ❌ previous Fragment not properly popped — accumulates in memory
  → Use addToBackStack(null) or popBackStack() explicitly

Fragment listener not removed on configuration change:
  override fun onCreate(savedInstanceState: Bundle?) {
      parentFragmentManager.setFragmentResultListener("key", this) { ... }
      // ❌ lifecycle owner is 'this' (Fragment) — ok, but if 'requireActivity()' used → leak
  }
  → Always pass viewLifecycleOwner, never requireActivity() as lifecycle owner for Fragment listeners
```

---

## CATEGORY 2 — HIGH

**Kotlin Safe Usage**
```
!! operator — NPE risk:
  val user = getUser()!!
  val name = user.name!!.trim()
  → ?.let { } or ?: return or requireNotNull()

runBlocking in production code:
  runBlocking { fetchData() }  // blocks main thread, ANR risk
  → viewModelScope.launch or lifecycleScope.launch

GlobalScope usage:
  GlobalScope.launch { ... }  // outside lifecycle, cannot be cancelled
  → viewModelScope / lifecycleScope / CoroutineScope(SupervisorJob())
```

**Coroutines & Flow Issues**
```
Blocking call inside Flow:
  flow {
      val data = runBlocking { api.fetch() }  // ❌ blocking inside Flow context
      emit(data)
  }
  → suspend fun + Dispatchers.IO

Wrong choice of collect vs collectLatest:
  // With rapid emissions, new value is not processed until previous collect finishes
  viewModel.searchResults.collect { updateUI(it) }  // slow UI update
  → Use collectLatest (fast typing, search results)

Missing exception handling:
  viewModelScope.launch {
      repository.fetchData()  // exception causes crash
  }
  → .catch { } operator or try-catch

Wrong StateFlow initial value:
  private val _state = MutableStateFlow<List<Item>>(emptyList())
  // No Loading state — UI shows empty list at start
  → Use sealed class UiState with Loading / Success / Error
```

**Compose Performance** (for Compose files)
```
Unstable lambda — new reference on every recomposition:
  Button(onClick = { viewModel.onClick(item.id) })  // ❌ new lambda every time
  → val onClick = remember { { viewModel.onClick(item.id) } }
    or stable function reference

Missing remember — expensive computation on every recomposition:
  val sorted = items.sortedBy { it.name }  // ❌ expensive op in body
  → val sorted = remember(items) { items.sortedBy { it.name } }

Missing key() — in list items:
  items.forEach { item -> ItemCard(item) }  // ❌ full list rebuild on reorder/insert
  → items(items, key = { it.id }) { item -> ItemCard(item) }

Side effect in Composable body:
  @Composable
  fun MyScreen(viewModel: MyViewModel) {
      viewModel.loadData()  // ❌ called on every recomposition
  }
  → LaunchedEffect(Unit) { viewModel.loadData() }
```

**ViewModel Issues**
```
UI dependency in ViewModel:
  fun onClick(view: View) { }     // ❌ View reference
  fun showToast(context: Context)  // ❌ Context reference
  → Use event / state pattern

savedStateHandle not used (process death):
  private var currentId: String = ""  // ❌ reset on process kill
  → Inject with SavedStateHandle

Coroutine outside viewModelScope:
  CoroutineScope(Dispatchers.IO).launch { ... }  // ❌ outside ViewModel lifecycle
  → viewModelScope.launch(Dispatchers.IO) { }
```

**RecyclerView / Adapter Issues**
```
notifyDataSetChanged() instead of DiffUtil — full list re-draw:
  adapter.notifyDataSetChanged()  // ❌ rebinds every item, no animation, no diffing
  → Use ListAdapter<T, VH>(DiffUtil.ItemCallback<T>) — handles diffing automatically

ViewHolder state not reset in onBindViewHolder:
  override fun onBindViewHolder(holder: VH, position: Int) {
      if (item.isSelected) holder.itemView.setBackgroundColor(Color.BLUE)
      // ❌ else branch missing — recycled ViewHolder keeps old background
  }
  → Always set ALL visual state explicitly in onBindViewHolder (both branches)

Click listener allocated in onBindViewHolder:
  override fun onBindViewHolder(holder: VH, position: Int) {
      holder.itemView.setOnClickListener {  // ❌ new lambda object on every bind
          onItemClick(items[position])
      }
  }
  → Set click listener in onCreateViewHolder, pass item via holder.adapterPosition or DiffUtil payload

Nested RecyclerView without RecycledViewPool sharing:
  // Parent RecyclerView contains child RecyclerViews with same item type
  // Each child creates its own pool → excessive view creation
  → Share RecycledViewPool: childRecyclerView.setRecycledViewPool(sharedPool)
```

**WorkManager Issues**
```
Blocking call in Worker (ANR in non-Coroutine Worker):
  class SyncWorker(ctx: Context, params: WorkerParameters) : Worker(ctx, params) {
      override fun doWork(): Result {
          val data = runBlocking { api.sync() }  // ❌ blocking on background thread pool
          return Result.success()
      }
  }
  → Use CoroutineWorker and suspend fun doWork()

Missing retry policy for network-dependent work:
  val request = OneTimeWorkRequestBuilder<SyncWorker>().build()
  // ❌ no retry — if network fails, work is lost
  → .setBackoffCriteria(BackoffPolicy.EXPONENTIAL, 30, TimeUnit.SECONDS)

WorkInfo not observed — user has no feedback:
  WorkManager.getInstance(context).enqueue(request)
  // ❌ fire-and-forget — no progress or completion feedback
  → WorkManager.getInstance(context)
        .getWorkInfoByIdLiveData(request.id)
        .observe(viewLifecycleOwner) { info -> ... }

Constraints too restrictive — work never runs:
  val constraints = Constraints.Builder()
      .setRequiredNetworkType(NetworkType.UNMETERED)  // WiFi only
      .setRequiresCharging(true)
      .setRequiresDeviceIdle(true)  // all three = rarely satisfied simultaneously
      .build()
  → Use only the constraints actually required; CONNECTED is usually sufficient
```

---

## CATEGORY 3 — MEDIUM

**Error Handling**
```
Empty catch block:
  try { ... } catch (e: Exception) { }  // silent error swallowing
  → Log it or reflect in UiState.Error

Unsafe Result unwrap:
  val data = result.getOrNull()!!  // failed result → NPE
  → result.onSuccess { }.onFailure { }

Error not communicated to user:
  viewModelScope.launch {
      try { loadData() } catch (e: Exception) { Timber.e(e) }
      // UI state not updated — user sees no error
  }
  → _uiState.value = UiState.Error(e.message)

No network error differentiation:
  catch (e: Exception) { showError("An error occurred") }
  // timeout, no-internet, 401 all get the same message
  → Catch IOException, HttpException, SocketTimeoutException separately
```

**Room Database Issues**
```
N+1 query problem — loading relations one by one:
  // In a loop, fetching related entity per row:
  val circles = dao.getAll()
  circles.map { circle ->
      val members = dao.getMembersForCircle(circle.id)  // ❌ N queries for N circles
  }
  → Use @Relation with @Transaction in a single query:
  @Transaction
  @Query("SELECT * FROM circles")
  fun getCirclesWithMembers(): List<CircleWithMembers>

Missing @Transaction for multi-table writes:
  fun saveCircleWithMembers(circle: Circle, members: List<Member>) {
      circleDao.insert(circle)   // ❌ if crash here, members never inserted
      memberDao.insertAll(members)  // inconsistent state
  }
  → @Transaction fun saveCircleWithMembers(...) — Room wraps in atomic transaction

Missing @Index on frequently queried columns:
  @Entity
  data class Message(
      @PrimaryKey val id: String,
      val circleId: String,  // ❌ no index — full table scan on WHERE circleId = ?
      val timestamp: Long
  )
  → @Entity(indices = [Index("circleId"), Index("timestamp")])

Main-thread database query:
  val result = db.circleDao().getById(id)  // ❌ if called on main thread → crash (Room enforces)
  → suspend fun in DAO + call from coroutine, or use Flow / LiveData

Missing type converter for complex types:
  data class Circle(
      val tags: List<String>  // ❌ Room cannot store List<String> directly
  )
  → @TypeConverter fun fromList(tags: List<String>) = Gson().toJson(tags)
```

**Testability Issues**
```
Property/field injection instead of constructor injection:
  @Inject lateinit var repository: CircleRepository  // in ViewModel
  // hard to inject mock in tests
  → Prefer constructor injection

Concrete type parameter — instead of interface:
  class CircleViewModel(val repo: CircleRepository)  // ❌ mocking impossible
  → class CircleViewModel(val repo: CircleRepositoryInterface)

Concrete type binding in Hilt module:
  @Provides fun provideRepo() = CircleRepository(db)
  // cannot be swapped in tests without interface
  → Bind to interface with @Binds

Untestable side effect in ViewModel:
  init { loadData() }  // ❌ cannot be controlled in tests
  → Explicit load() call or viewModelScope + advanceUntilIdle() in tests
```

**Code Quality**
```
Long method / Composable (>40 lines):
  fun bindViews() { ... 60 lines ... }
  → Break into meaningful private methods

Magic number / string:
  if (items.size > 50) { paginate() }  // what is 50?
  → private const val PAGE_SIZE = 50

Duplicate code (DRY violation):
  // Same mapping / transformation in multiple places
  → Extract to extension function or mapper class

Non-exhaustive when:
  when (state) {
      is UiState.Loading -> showLoader()
      is UiState.Success -> showData()
      // Error case forgotten
  }
  → when without else + sealed class → compiler warns
```

---

## CATEGORY 4 — DEAD CODE / UNNECESSARY CODE

```
Unused import:
  import java.util.Date  // Date not used anywhere
  import kotlinx.coroutines.GlobalScope  // no usage

Function / method never called:
  fun legacySync() { ... }  // not called anywhere in the project

Unused type (class / object / interface / sealed class):
  data class OldResponse(val data: String)  // no reference in other files

Commented-out old code blocks:
  // val result = oldRepository.fetch()
  // callback(result)

Unreachable code:
  return result
  doSomethingElse()  // after return — never runs

  when (sealed) {
      is Type.A -> return
      is Type.B -> return
      else -> { }  // sealed class is fully closed — else never runs
  }

Empty method / override body (if not intentional):
  override fun onStop() { }       // no super call, no content
  override fun onDestroyView() { } // binding not nulled, is it really empty?

Unnecessary else (after early return):
  if (condition) return
  else doSomething()  // ← else is unnecessary, if already returned

Over-abstraction for single use:
  interface SingleUseFetcher { fun fetch() }  // 1 implementation, interface is meaningless
  // → Use the class directly

Unused variable / parameter:
  fun process(data: String, unused: Int) { }  // unused is never used
  val ignored = expensiveOperation()  // return value unknowingly discarded

Comment adds no meaning:
  // Fetch data from repository
  fun fetchData() { }  // the function name already says it

TODO / FIXME comments (without ticket reference):
  // TODO: fix this later
  // FIXME: remove hardcoded value

Missing testTag on interactive Compose elements (makes UI testing impossible):
  Button(onClick = { }) { Text("Submit") }  // ❌ no testTag — Compose test cannot find it
  → Button(onClick = { }, modifier = Modifier.testTag("submit_button")) { ... }

Missing contentDescription on icon-only interactive elements:
  IconButton(onClick = { }) {
      Icon(Icons.Default.Delete, contentDescription = null)  // ❌ accessibility fails
  }
  → contentDescription = "Delete item"
```

## CATEGORY 5 — LOW / INFO

```
Access level wider than necessary (internal is enough instead of public)
Missing Kotlin idiom (for-loop instead of forEach, let/apply/run usage)
Naming convention violation (Kotlin coding conventions)
Deprecated API usage
Misuse of copy() in data class (immutability violation)
```

---

## REPORT FORMAT

```
## Android Code Review Report
**File:** [file name]
**Total Findings:** [N] (Critical: X | High: X | Medium: X | Dead Code: X | Low: X)

### CRITICAL
**[Issue name]**
- Line: [N]
- Code: `[problematic line]`
- Issue: [what is wrong, max 1 sentence]
- Suggestion: [how to fix, max 1 sentence]

### HIGH
...

### MEDIUM
...

### LOW
...
```

If no issues are found:
```
Code review complete — no findings.
```
