---
name: android-architecture
description: Use when designing or reviewing the structure of an Android project — enforces modern Clean Architecture with MVVM, clear layer separation, Hilt DI, Coroutines + Flow, and scalable module boundaries.
---

# Android Modern Architecture

## Layer Structure (Clean Architecture)

Every Android project follows three layers with strict dependency rules:

```
UI Layer          →   Domain Layer    →   Data Layer
(Composable +         (UseCase +          (Repository +
 ViewModel)            Entity)             API/Room/DTO)
```

**Dependency rule:** Outer layers depend on inner layers. Never the reverse.
- UI knows Domain, never Data
- Domain knows nothing about Android framework (no Context, no Room, no Retrofit)
- Data implements Domain interfaces

```
feature/
  auth/
    presentation/
      AuthScreen.kt
      AuthViewModel.kt
      AuthUiState.kt
    domain/
      AuthUseCase.kt           ← interface
      AuthUseCaseImpl.kt
      AuthEntity.kt
    data/
      AuthRepository.kt        ← interface
      AuthRepositoryImpl.kt
      AuthApi.kt
      AuthDto.kt
      AuthDao.kt
```

---

## UI Layer — MVVM

### Composable (UI)
- Composables are **stateless** — no business logic, no direct API calls
- Composables receive state and emit events (callbacks)
- Never call `viewModel.fetch()` directly from `LaunchedEffect` without a clear trigger
- Separate stateful (screen-level) from stateless (component-level) Composables

```kotlin
// ❌ Logic in UI
@Composable
fun UserScreen(viewModel: UserViewModel) {
    if (viewModel.user?.age ?: 0 > 18 && !viewModel.user?.isBanned!!) {
        Text("Welcome")
    }
}

// ✅ UI reflects state
@Composable
fun UserScreen(
    state: UserUiState,
    onRetry: () -> Unit
) {
    when (state) {
        is UserUiState.Loaded -> Text("Welcome ${state.user.name}")
        is UserUiState.Error -> ErrorView(onRetry = onRetry)
        UserUiState.Loading -> CircularProgressIndicator()
    }
}
```

### ViewModel
- One ViewModel per screen
- Exposes `StateFlow<UiState>` — never raw domain entities
- Calls UseCases — never repositories or APIs directly
- All async work via `viewModelScope` + `Coroutines`
- Handles errors — never lets exceptions surface to UI

```kotlin
@HiltViewModel
class UserViewModel @Inject constructor(
    private val fetchUserUseCase: FetchUserUseCase
) : ViewModel() {

    private val _state = MutableStateFlow<UserUiState>(UserUiState.Loading)
    val state: StateFlow<UserUiState> = _state.asStateFlow()

    fun load(userId: String) {
        viewModelScope.launch {
            _state.value = UserUiState.Loading
            fetchUserUseCase(userId)
                .onSuccess { _state.value = UserUiState.Loaded(it) }
                .onFailure { _state.value = UserUiState.Error(it.message.orEmpty()) }
        }
    }
}

sealed interface UserUiState {
    data object Loading : UserUiState
    data class Loaded(val user: User) : UserUiState
    data class Error(val message: String) : UserUiState
}
```

---

## Domain Layer — UseCases + Entities

### UseCase
- One UseCase per business action (`FetchUserUseCase`, `LoginUseCase`, `PurchaseUseCase`)
- Pure Kotlin — no Android imports
- Interface + implementation pair
- Returns `Result<T>` or emits `Flow<T>`

```kotlin
interface FetchUserUseCase {
    suspend operator fun invoke(userId: String): Result<User>
}

class FetchUserUseCaseImpl @Inject constructor(
    private val repository: UserRepository
) : FetchUserUseCase {
    override suspend fun invoke(userId: String): Result<User> =
        runCatching { repository.getUser(id = userId) }
}
```

### Entity
- Plain Kotlin data classes — no Room annotations, no Gson/Moshi annotations
- Domain entities are different from DTOs

---

## Data Layer — Repositories + APIs

### Repository
- Interface in Domain, implementation in Data
- Converts DTOs ↔ Domain Entities via Mapper
- Handles caching strategy (Room cache + API refresh)

```kotlin
interface UserRepository {
    suspend fun getUser(id: String): User
}

class UserRepositoryImpl @Inject constructor(
    private val api: UserApi,
    private val dao: UserDao,
    private val mapper: UserMapper
) : UserRepository {
    override suspend fun getUser(id: String): User {
        val cached = dao.getUser(id)
        if (cached != null && !cached.isStale()) return mapper.toDomain(cached)
        val dto = api.fetchUser(id)
        dao.insert(mapper.toEntity(dto))
        return mapper.toDomain(dto)
    }
}
```

---

## Dependency Injection — Hilt

- Every dependency provided through Hilt modules
- No manual instantiation of services outside tests
- No `getInstance()` singletons — use `@Singleton` scope in Hilt

```kotlin
@Module
@InstallIn(SingletonComponent::class)
object NetworkModule {
    @Provides @Singleton
    fun provideRetrofit(): Retrofit = Retrofit.Builder()
        .baseUrl(BuildConfig.API_BASE_URL)
        .build()

    @Provides @Singleton
    fun provideUserApi(retrofit: Retrofit): UserApi =
        retrofit.create(UserApi::class.java)
}

@Module
@InstallIn(SingletonComponent::class)
abstract class RepositoryModule {
    @Binds
    abstract fun bindUserRepository(impl: UserRepositoryImpl): UserRepository
}
```

---

## Coroutines + Flow Rules

- All async work: `suspend fun` or `Flow<T>` — no RxJava, no AsyncTask, no callbacks
- Cold streams (one-shot): `suspend fun` returning `Result<T>`
- Hot / reactive streams (continuous): `Flow<T>` from Room or StateFlow in ViewModel
- All UI collection inside `lifecycle.repeatOnLifecycle(Lifecycle.State.STARTED)`
- No `GlobalScope` — use `viewModelScope` or `lifecycleScope`

```kotlin
// ✅ Collect flow safely
lifecycleScope.launch {
    repeatOnLifecycle(Lifecycle.State.STARTED) {
        viewModel.state.collect { state -> render(state) }
    }
}
```

---

## Navigation

- All navigation through `NavController` / `NavGraph` — no `startActivity` chains
- Route constants in a single sealed class or object
- No navigation logic in ViewModel — ViewModel emits `UiEvent`, Activity/Fragment handles it

```kotlin
sealed interface UiEvent {
    data class NavigateToDetail(val userId: String) : UiEvent
    data object NavigateToLogin : UiEvent
}
```

---

## Module Boundaries (Scalability)

```
app/                    ← thin shell, DI graph, navigation
core/
  ui/                   ← design system, shared composables
  network/              ← Retrofit setup, interceptors
  database/             ← Room setup, base DAOs
  utils/                ← extensions, helpers
feature/
  auth/                 ← self-contained: presentation + domain + data
  home/
  profile/
```

Rules:
- Feature modules depend on `core/` — never on each other
- Features share Domain entities — not UI types
- `BuildConfig` values (API keys, base URLs) only in `core/network` or `app/`

---

## Anti-Patterns to Reject

| Anti-Pattern | What to Do Instead |
|---|---|
| God Activity / God Fragment | MVVM — logic in ViewModel |
| ViewModel calling API directly | ViewModel → UseCase → Repository → API |
| `object` singletons for state | Hilt `@Singleton` |
| Navigation in ViewModel | Emit UiEvent, handle in UI layer |
| Room entity = domain entity | Separate RoomEntity and DomainModel, map in Repository |
| `LiveData` for new code | `StateFlow` + `SharedFlow` |
| `GlobalScope` | `viewModelScope` / `lifecycleScope` |
| RxJava | Coroutines + Flow |
| `runBlocking` in production | `suspend fun` or `launch` |
| Passing `Context` to ViewModel | Use `ApplicationContext` via Hilt or avoid entirely |
