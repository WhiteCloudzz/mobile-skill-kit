---
name: error-handling
description: Error propagation strategy for iOS and Android. Covers domain error types,
             user-facing messages, retry with exponential backoff, offline graceful degradation,
             and the boundary between recoverable and unrecoverable errors.
---

# Error Handling Strategy

## The Rule

**Every error has exactly one owner. Propagate up — don't swallow. Show the user something useful or recover silently. Never crash on a recoverable error.**

---

## Error Architecture

```
Network/DB/System error
        ↓
  Repository maps to DomainError
        ↓
  UseCase wraps in Result<T, DomainError>
        ↓
  ViewModel converts to UiState.Error(userMessage)
        ↓
  View renders the message — no raw error codes shown
```

---

## iOS

### 1. DomainError — exhaustive, platform-free

```swift
// Core/Error/DomainError.swift
enum DomainError: Error, Equatable {
    case network(NetworkError)
    case notFound
    case unauthorized
    case serverError(statusCode: Int)
    case offline
    case unknown

    enum NetworkError: Equatable {
        case timeout
        case noConnection
        case badResponse
    }
}
```

### 2. Repository error mapping

```swift
// Data/Repository/UserRepositoryImpl.swift
func fetchUser(id: String) async -> Result<User, DomainError> {
    do {
        let dto = try await apiService.getUser(id: id)
        return .success(dto.toDomain())
    } catch let urlError as URLError {
        switch urlError.code {
        case .notConnectedToInternet, .networkConnectionLost:
            return .failure(.offline)
        case .timedOut:
            return .failure(.network(.timeout))
        default:
            return .failure(.network(.badResponse))
        }
    } catch let apiError as APIError {
        return .failure(apiError.toDomainError())
    } catch {
        return .failure(.unknown)
    }
}
```

### 3. ViewModel error → UiState

```swift
// Presentation/HomeViewModel.swift
@MainActor
final class HomeViewModel: ObservableObject {
    @Published private(set) var state: HomeUiState = .idle

    func loadData() async {
        state = .loading
        switch await fetchDataUseCase.execute() {
        case .success(let data):
            state = .loaded(data)
        case .failure(let error):
            state = .error(error.userMessage)
        }
    }
}

extension DomainError {
    var userMessage: String {
        switch self {
        case .offline:
            return String(localized: "error.offline")
        case .unauthorized:
            return String(localized: "error.unauthorized")
        case .network(.timeout):
            return String(localized: "error.timeout")
        case .serverError:
            return String(localized: "error.server")
        default:
            return String(localized: "error.unknown")
        }
    }
}
```

### 4. Retry with exponential backoff

```swift
// Core/Network/RetryPolicy.swift
func withRetry<T>(
    maxAttempts: Int = 3,
    initialDelay: Duration = .seconds(1),
    operation: () async throws -> T
) async throws -> T {
    var delay = initialDelay
    for attempt in 1...maxAttempts {
        do {
            return try await operation()
        } catch {
            guard attempt < maxAttempts else { throw error }
            try await Task.sleep(for: delay)
            delay = delay * 2
        }
    }
    fatalError("unreachable")
}
```

### 5. Offline mode — cache-first

```swift
func fetchData() async -> Result<[Item], DomainError> {
    if let cached = cache.items {
        return .success(cached)        // serve stale if offline
    }
    let result = await repository.fetchItems()
    if case .success(let items) = result {
        cache.items = items
    }
    return result
}
```

---

## Android

### 1. DomainError — sealed class, Kotlin

```kotlin
// core/error/DomainError.kt
sealed class DomainError {
    data object Offline : DomainError()
    data object Unauthorized : DomainError()
    data object NotFound : DomainError()
    data class ServerError(val code: Int) : DomainError()
    data class NetworkError(val type: NetworkErrorType) : DomainError()
    data object Unknown : DomainError()

    enum class NetworkErrorType { Timeout, BadResponse }
}
```

### 2. Repository error mapping

```kotlin
// data/repository/UserRepositoryImpl.kt
override suspend fun fetchUser(id: String): Result<User> = runCatching {
    apiService.getUser(id)
}.map { it.toDomain() }
 .mapCatching { it }
 .recoverCatching { throwable ->
     when (throwable) {
         is UnknownHostException, is ConnectException ->
             throw DomainError.Offline
         is SocketTimeoutException ->
             throw DomainError.NetworkError(DomainError.NetworkErrorType.Timeout)
         is HttpException -> when (throwable.code()) {
             401 -> throw DomainError.Unauthorized
             404 -> throw DomainError.NotFound
             in 500..599 -> throw DomainError.ServerError(throwable.code())
             else -> throw DomainError.Unknown
         }
         else -> throw DomainError.Unknown
     }
 }
```

### 3. UiState error

```kotlin
// feature/home/presentation/HomeUiState.kt
sealed interface HomeUiState {
    data object Idle : HomeUiState
    data object Loading : HomeUiState
    data class Success(val items: List<Item>) : HomeUiState
    data class Error(val message: String, val retryable: Boolean = true) : HomeUiState
}
```

### 4. ViewModel error → UiState

```kotlin
// feature/home/presentation/HomeViewModel.kt
@HiltViewModel
class HomeViewModel @Inject constructor(
    private val fetchItemsUseCase: FetchItemsUseCase,
    private val resourceProvider: ResourceProvider
) : ViewModel() {

    private val _uiState = MutableStateFlow<HomeUiState>(HomeUiState.Idle)
    val uiState: StateFlow<HomeUiState> = _uiState.asStateFlow()

    fun loadData() {
        viewModelScope.launch {
            _uiState.value = HomeUiState.Loading
            fetchItemsUseCase().fold(
                onSuccess = { _uiState.value = HomeUiState.Success(it) },
                onFailure = { error ->
                    val message = (error as? DomainError)?.toUserMessage(resourceProvider)
                        ?: resourceProvider.getString(R.string.error_unknown)
                    _uiState.value = HomeUiState.Error(message)
                }
            )
        }
    }
}

fun DomainError.toUserMessage(res: ResourceProvider): String = when (this) {
    is DomainError.Offline -> res.getString(R.string.error_offline)
    is DomainError.Unauthorized -> res.getString(R.string.error_unauthorized)
    is DomainError.ServerError -> res.getString(R.string.error_server)
    is DomainError.NetworkError -> when (type) {
        DomainError.NetworkErrorType.Timeout -> res.getString(R.string.error_timeout)
        else -> res.getString(R.string.error_network)
    }
    else -> res.getString(R.string.error_unknown)
}
```

### 5. Retry with exponential backoff

```kotlin
// core/network/RetryPolicy.kt
suspend fun <T> withRetry(
    maxAttempts: Int = 3,
    initialDelayMs: Long = 1_000,
    operation: suspend () -> Result<T>
): Result<T> {
    var delay = initialDelayMs
    repeat(maxAttempts - 1) { attempt ->
        val result = operation()
        if (result.isSuccess) return result
        val error = result.exceptionOrNull()
        if (error is DomainError.Offline || error is DomainError.Unauthorized) return result
        delay(delay)
        delay *= 2
    }
    return operation()
}
```

---

## UI Patterns

### Error with retry button

**iOS (SwiftUI)**
```swift
case .error(let message):
    ErrorView(
        message: message,
        onRetry: { Task { await viewModel.loadData() } }
    )
```

**Android (Compose)**
```kotlin
is HomeUiState.Error -> ErrorContent(
    message = state.message,
    showRetry = state.retryable,
    onRetry = viewModel::loadData
)
```

### Inline vs full-screen errors

| Error Scope | Pattern |
|---|---|
| Whole screen fails | Full-screen error state in UiState |
| One component fails | Local error message in that component |
| Background operation fails | Snackbar / Toast — non-blocking |
| Critical auth failure | Navigate to login screen |

---

## Rules

- **Never show raw error codes** to users — always translate to human-readable strings
- **Never swallow errors silently** — at minimum log to Crashlytics
- **Retry only transient errors** — don't retry 401/403/404
- **Backoff max cap**: 30 seconds — never exponential beyond that
- **Offline = valid state**, not an error — show cached content if available
- **Error strings in localization files** — never hardcode in ViewModel

---

## Checklist — before completing any feature with network calls

- [ ] All repository methods return `Result<T, DomainError>` / `Result<T>`
- [ ] No `try!` or force-unwrapping on network responses (iOS)
- [ ] No bare `catch (e: Exception)` without specific handling (Android)
- [ ] User sees a message — never a crash, never a blank screen
- [ ] Retry available for network/timeout errors
- [ ] Offline path tested (airplane mode test)
- [ ] Error strings in `Localizable.strings` / `strings.xml`
