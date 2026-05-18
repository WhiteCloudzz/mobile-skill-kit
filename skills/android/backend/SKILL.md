---
name: android-backend
description: Design and implement Android in-app architecture. MVVM layer structure,
             Kotlin Coroutines + Flow, Hilt DI, Retrofit network layer, Room local DB,
             Firebase Auth token management, Firestore Android SDK, WorkManager background
             tasks, offline-first, and push notifications. Use when writing a new
             service/repository, integrating Firebase, or adding offline support.
argument-hint: "[what to design or write: service, Room, network, etc.]"
---

# Android Backend Architecture Reference

## CORE PRINCIPLES

1. **UI is never blocked** — all I/O and network operations run on IO dispatcher
2. **Layer independence** — UI → ViewModel → UseCase → Repository → DataSource
3. **Errors are never swallowed** — propagated up via Result<T> or sealed class
4. **Cache first, then network** — offline-first approach
5. **Single responsibility** — each class/function does one thing

---

## SECTION 0 — APPLICATION CLASS

```kotlin
// NureverApplication.kt — @HiltAndroidApp required, Hilt starts from this class
@HiltAndroidApp
class NureverApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        FirebaseApp.initializeApp(this)
        createNotificationChannels(this)
        if (BuildConfig.DEBUG) {
            Timber.plant(Timber.DebugTree())
        } else {
            Timber.plant(CrashlyticsTree())
        }
    }
}
```

```xml
<!-- AndroidManifest.xml -->
<application
    android:name=".NureverApplication"
    android:allowBackup="false"
    android:networkSecurityConfig="@xml/network_security_config"
    android:usesCleartextTraffic="false">
    ...
</application>
```

---

## SECTION 1 — LAYER STRUCTURE

```
UI (Fragment / Composable)
    ↕ StateFlow / LiveData
ViewModel (business logic, state management)
    ↕ suspend / Flow
UseCase / Service (orchestration)
    ↕
Repository (data source abstraction)
    ↕
DataSource: [RemoteDataSource | LocalDataSource]
```

**Rule:** ViewModel does not call Repository directly — the UseCase layer must be in between.

---

## SECTION 2 — HILT DEPENDENCY INJECTION

```kotlin
// AppModule — singleton dependencies
@Module
@InstallIn(SingletonComponent::class)
object AppModule {

    @Provides
    @Singleton
    fun provideOkHttpClient(): OkHttpClient = OkHttpClient.Builder()
        .addInterceptor(AuthInterceptor())
        .connectTimeout(30, TimeUnit.SECONDS)
        .readTimeout(30, TimeUnit.SECONDS)
        .build()

    @Provides
    @Singleton
    fun provideRetrofit(client: OkHttpClient): Retrofit = Retrofit.Builder()
        .baseUrl(BuildConfig.BASE_URL)
        .client(client)
        .addConverterFactory(GsonConverterFactory.create())
        .build()

    @Provides
    @Singleton
    fun providePrayerTimesApi(retrofit: Retrofit): PrayerTimesApi =
        retrofit.create(PrayerTimesApi::class.java)

    @Provides
    @Singleton
    fun provideDatabase(@ApplicationContext context: Context): NureverDatabase =
        Room.databaseBuilder(context, NureverDatabase::class.java, "nurever.db")
            .fallbackToDestructiveMigration()
            .build()

    @Provides
    fun providePrayerTimesDao(db: NureverDatabase): PrayerTimesDao = db.prayerTimesDao()
}

// RepositoryModule — repository bindings
@Module
@InstallIn(SingletonComponent::class)
abstract class RepositoryModule {
    @Binds
    @Singleton
    abstract fun bindPrayerTimesRepository(
        impl: PrayerTimesRepositoryImpl
    ): PrayerTimesRepository
}
```

---

## SECTION 3 — NETWORK LAYER (Retrofit)

```kotlin
// API interface
interface PrayerTimesApi {
    @GET("v1/prayer-times")
    suspend fun getPrayerTimes(
        @Query("lat") lat: Double,
        @Query("lon") lon: Double
    ): Response<PrayerTimesDto>

    @GET("v1/users/{id}")
    suspend fun getUser(@Path("id") id: String): Response<UserDto>
}

// Auth interceptor — add Firebase token
class AuthInterceptor @Inject constructor(
    private val auth: FirebaseAuth
) : Interceptor {
    override fun intercept(chain: Interceptor.Chain): Response {
        val token = runBlocking {
            auth.currentUser?.getIdToken(false)?.await()?.token
        } ?: return chain.proceed(chain.request())

        val request = chain.request().newBuilder()
            .addHeader("Authorization", "Bearer $token")
            .build()
        return chain.proceed(request)
    }
}

// Network DataSource
class RemotePrayerTimesDataSource @Inject constructor(
    private val api: PrayerTimesApi
) {
    suspend fun fetchPrayerTimes(lat: Double, lon: Double): Result<List<PrayerTime>> =
        withContext(Dispatchers.IO) {
            try {
                val response = api.getPrayerTimes(lat, lon)
                if (response.isSuccessful) {
                    Result.success(response.body()!!.toDomain())
                } else {
                    Result.failure(HttpException(response))
                }
            } catch (e: Exception) {
                Result.failure(e)
            }
        }
}

// Error handling
sealed class AppError : Exception() {
    object Unauthorized : AppError()
    object Offline : AppError()
    object NotFound : AppError()
    data class ServerError(val code: Int) : AppError()
    data class Unknown(override val cause: Throwable?) : AppError()
}

fun Throwable.toAppError(): AppError = when (this) {
    is HttpException -> when (code()) {
        401 -> AppError.Unauthorized
        404 -> AppError.NotFound
        in 500..599 -> AppError.ServerError(code())
        else -> AppError.Unknown(this)
    }
    is IOException -> AppError.Offline
    else -> AppError.Unknown(this)
}

// Retry — exponential backoff (1s, 2s, 4s)
suspend fun <T> withRetry(
    times: Int = 3,
    initialDelay: Long = 1000L,
    block: suspend () -> T
): T {
    var lastException: Exception? = null
    repeat(times) { attempt ->
        try {
            return block()
        } catch (e: Exception) {
            lastException = e
            if (attempt < times - 1) delay(initialDelay shl attempt) // 1s, 2s, 4s
        }
    }
    throw lastException!!
}
```

---

## SECTION 4 — ROOM LOCAL DB

```kotlin
// Entity
@Entity(tableName = "prayer_times")
data class PrayerTimeEntity(
    @PrimaryKey val id: String,
    val date: Long,          // epoch millis
    val fajr: Long,
    val dhuhr: Long,
    val asr: Long,
    val maghrib: Long,
    val isha: Long,
    val cachedAt: Long = System.currentTimeMillis()
)

// DAO
@Dao
interface PrayerTimesDao {
    @Query("SELECT * FROM prayer_times ORDER BY date ASC")
    fun observeAll(): Flow<List<PrayerTimeEntity>>  // Flow = real-time updates

    @Query("SELECT * FROM prayer_times WHERE date >= :from ORDER BY date ASC")
    suspend fun fetchFrom(from: Long): List<PrayerTimeEntity>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun insertAll(times: List<PrayerTimeEntity>)

    @Query("DELETE FROM prayer_times WHERE date < :before")
    suspend fun deleteExpiredBefore(before: Long)

    @Query("SELECT * FROM prayer_times WHERE cachedAt > :threshold LIMIT 1")
    suspend fun findFreshCache(threshold: Long): PrayerTimeEntity?
}

// Database
@Database(
    entities = [PrayerTimeEntity::class, CircleEntity::class],
    version = 1,
    exportSchema = true
)
abstract class NureverDatabase : RoomDatabase() {
    abstract fun prayerTimesDao(): PrayerTimesDao
    abstract fun circleDao(): CircleDao
}
```

---

## SECTION 5 — REPOSITORY

```kotlin
interface PrayerTimesRepository {
    fun observePrayerTimes(): Flow<List<PrayerTime>>
    suspend fun fetchPrayerTimes(lat: Double, lon: Double): Result<List<PrayerTime>>
    suspend fun clearExpired()
}

class PrayerTimesRepositoryImpl @Inject constructor(
    private val remote: RemotePrayerTimesDataSource,
    private val dao: PrayerTimesDao
) : PrayerTimesRepository {

    private val cacheTtlMs = 3_600_000L // 1 hour

    override fun observePrayerTimes(): Flow<List<PrayerTime>> =
        dao.observeAll().map { it.map(PrayerTimeEntity::toDomain) }

    override suspend fun fetchPrayerTimes(lat: Double, lon: Double): Result<List<PrayerTime>> {
        // Is cache fresh?
        val cached = dao.findFreshCache(System.currentTimeMillis() - cacheTtlMs)
        if (cached != null) {
            return Result.success(dao.fetchFrom(0).map(PrayerTimeEntity::toDomain))
        }
        // Fetch from network
        return remote.fetchPrayerTimes(lat, lon).onSuccess { times ->
            dao.insertAll(times.map(PrayerTime::toEntity))
        }
    }

    override suspend fun clearExpired() {
        dao.deleteExpiredBefore(System.currentTimeMillis() - cacheTtlMs * 24)
    }
}
```

---

## SECTION 6 — VIEWMODEL

```kotlin
// ViewModel with StateFlow
@HiltViewModel
class PrayerTimesViewModel @Inject constructor(
    private val getPrayerTimes: GetPrayerTimesUseCase
) : ViewModel() {

    private val _uiState = MutableStateFlow<PrayerTimesUiState>(PrayerTimesUiState.Loading)
    val uiState: StateFlow<PrayerTimesUiState> = _uiState.asStateFlow()

    init {
        loadPrayerTimes()
    }

    fun loadPrayerTimes() {
        viewModelScope.launch {
            _uiState.value = PrayerTimesUiState.Loading
            getPrayerTimes()
                .onSuccess { times ->
                    _uiState.value = PrayerTimesUiState.Success(times)
                }
                .onFailure { error ->
                    _uiState.value = PrayerTimesUiState.Error(error.toAppError())
                }
        }
    }
}

sealed class PrayerTimesUiState {
    object Loading : PrayerTimesUiState()
    data class Success(val times: List<PrayerTime>) : PrayerTimesUiState()
    data class Error(val error: AppError) : PrayerTimesUiState()
}

// Collect in Fragment
viewLifecycleOwner.lifecycleScope.launch {
    repeatOnLifecycle(Lifecycle.State.STARTED) {
        viewModel.uiState.collect { state ->
            when (state) {
                is PrayerTimesUiState.Loading -> showLoading()
                is PrayerTimesUiState.Success -> showTimes(state.times)
                is PrayerTimesUiState.Error   -> showError(state.error)
            }
        }
    }
}
```

---

## SECTION 7 — FIREBASE AUTH

```kotlin
// Auth interceptor token refresh — if 401, refresh and retry
class AuthInterceptor @Inject constructor(
    private val auth: FirebaseAuth
) : Interceptor {
    override fun intercept(chain: Interceptor.Chain): Response {
        val response = chain.proceed(addToken(chain, forceRefresh = false))
        return if (response.code == 401) {
            response.close()
            chain.proceed(addToken(chain, forceRefresh = true))
        } else response
    }

    private fun addToken(chain: Interceptor.Chain, forceRefresh: Boolean): Request {
        val token = runBlocking {
            auth.currentUser?.getIdToken(forceRefresh)?.await()?.token
        } ?: return chain.request()
        return chain.request().newBuilder()
            .header("Authorization", "Bearer $token")
            .build()
    }
}
```

---

## SECTION 8 — WORKMANAGER (Background Task)

```kotlin
// Worker — background data refresh
@HiltWorker
class PrayerTimesRefreshWorker @AssistedInject constructor(
    @Assisted context: Context,
    @Assisted params: WorkerParameters,
    private val repository: PrayerTimesRepository,
    private val locationService: LocationService
) : CoroutineWorker(context, params) {

    override suspend fun doWork(): Result {
        return try {
            val location = locationService.lastLocation() ?: return Result.retry()
            repository.fetchPrayerTimes(location.lat, location.lon)
                .fold(
                    onSuccess = { Result.success() },
                    onFailure = { Result.retry() }
                )
        } catch (e: Exception) {
            Result.failure()
        }
    }
}

// Scheduling
fun schedulePrayerTimesRefresh(context: Context) {
    val request = PeriodicWorkRequestBuilder<PrayerTimesRefreshWorker>(
        repeatInterval = 1, repeatIntervalTimeUnit = TimeUnit.HOURS
    )
        .setConstraints(
            Constraints.Builder()
                .setRequiredNetworkType(NetworkType.CONNECTED)
                .build()
        )
        .setBackoffCriteria(BackoffPolicy.EXPONENTIAL, 15, TimeUnit.MINUTES)
        .build()

    WorkManager.getInstance(context).enqueueUniquePeriodicWork(
        "prayer_times_refresh",
        ExistingPeriodicWorkPolicy.KEEP,
        request
    )
}
```

---

## SECTION 9 — NETWORK REACHABILITY

```kotlin
// Network state with ConnectivityManager
class NetworkMonitor @Inject constructor(
    @ApplicationContext context: Context
) {
    private val connectivityManager =
        context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager

    val isConnected: StateFlow<Boolean> = callbackFlow {
        val callback = object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network)  { trySend(true) }
            override fun onLost(network: Network)        { trySend(false) }
        }
        val request = NetworkRequest.Builder()
            .addCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
            .build()
        connectivityManager.registerNetworkCallback(request, callback)
        // Initial value
        trySend(connectivityManager.activeNetwork != null)
        awaitClose { connectivityManager.unregisterNetworkCallback(callback) }
    }.stateIn(
        scope = CoroutineScope(Dispatchers.IO + SupervisorJob()),
        started = SharingStarted.WhileSubscribed(5000),
        initialValue = true
    )
}
```

---

## SECTION 10 — PUSH NOTIFICATIONS (FCM)

```kotlin
// FirebaseMessagingService
@AndroidEntryPoint
class NureverMessagingService : FirebaseMessagingService() {

    @Inject lateinit var userRepository: UserRepository

    // Register with server when token is refreshed
    override fun onNewToken(token: String) {
        CoroutineScope(Dispatchers.IO).launch {
            userRepository.updateFcmToken(token)
        }
    }

    // Notification received
    override fun onMessageReceived(message: RemoteMessage) {
        val data = message.data
        val type = data["type"] ?: return

        when (type) {
            "prayer_time" -> showPrayerNotification(message)
            "circle_update" -> showCircleNotification(message, data["circleId"])
            else -> showGenericNotification(message)
        }
    }

    private fun showPrayerNotification(message: RemoteMessage) {
        val notification = message.notification ?: return
        val intent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra("deeplink", "nurever://prayer-times")
        }
        val pendingIntent = PendingIntent.getActivity(
            this, 0, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val builder = NotificationCompat.Builder(this, PRAYER_CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(notification.title)
            .setContentText(notification.body)
            .setAutoCancel(true)
            .setContentIntent(pendingIntent)
            .setPriority(NotificationCompat.PRIORITY_HIGH)

        NotificationManagerCompat.from(this)
            .notify(PRAYER_NOTIFICATION_ID, builder.build())
    }

    companion object {
        const val PRAYER_CHANNEL_ID = "prayer_times"
        const val PRAYER_NOTIFICATION_ID = 1001
    }
}

// Notification Channel setup — in Application class
fun createNotificationChannels(context: Context) {
    val channel = NotificationChannel(
        NureverMessagingService.PRAYER_CHANNEL_ID,
        context.getString(R.string.notification_channel_prayer),
        NotificationManager.IMPORTANCE_HIGH
    ).apply {
        description = context.getString(R.string.notification_channel_prayer_desc)
        enableVibration(true)
    }
    val manager = context.getSystemService(NotificationManager::class.java)
    manager.createNotificationChannel(channel)
}
```

---

## SECTION 11 — FIRESTORE PAGINATION

```kotlin
// Cursor-based pagination with Firestore — prevents re-fetching all documents
class CircleRepository @Inject constructor(
    private val firestore: FirebaseFirestore
) {
    private var lastDocument: DocumentSnapshot? = null
    private val pageSize = 20L

    suspend fun getCirclesPage(): List<Circle> {
        val query = firestore.collection("circles")
            .orderBy("createdAt", Query.Direction.DESCENDING)
            .limit(pageSize)
            .let { q ->
                // Start after last fetched document (cursor)
                lastDocument?.let { q.startAfter(it) } ?: q
            }

        return try {
            val snapshot = query.get().await()
            lastDocument = snapshot.documents.lastOrNull()  // update cursor
            snapshot.documents.mapNotNull { it.toObject(Circle::class.java) }
        } catch (e: Exception) {
            throw NetworkException(e.message)
        }
    }

    fun resetPagination() { lastDocument = null }

    fun hasMorePages(): Boolean = lastDocument != null
}

// ViewModel with pagination state
class CircleListViewModel @Inject constructor(
    private val repository: CircleRepository
) : ViewModel() {

    private val _circles = MutableStateFlow<List<Circle>>(emptyList())
    val circles: StateFlow<List<Circle>> = _circles.asStateFlow()

    private val _isLoadingMore = MutableStateFlow(false)
    val isLoadingMore: StateFlow<Boolean> = _isLoadingMore.asStateFlow()

    private var isLastPage = false

    init { loadFirstPage() }

    fun loadFirstPage() {
        repository.resetPagination()
        _circles.value = emptyList()
        isLastPage = false
        loadNextPage()
    }

    fun loadNextPage() {
        if (isLastPage || _isLoadingMore.value) return
        viewModelScope.launch {
            _isLoadingMore.value = true
            val page = repository.getCirclesPage()
            if (page.size < 20) isLastPage = true
            _circles.value = _circles.value + page
            _isLoadingMore.value = false
        }
    }
}
```

---

## SECTION 12 — ROOM TRANSACTION PATTERNS

```kotlin
// @Transaction — ensures atomicity across multiple DAO operations
@Dao
interface CircleDao {

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun insert(circle: CircleEntity)

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun insertMembers(members: List<MemberEntity>)

    @Delete
    suspend fun delete(circle: CircleEntity)

    @Delete
    suspend fun deleteMembers(members: List<MemberEntity>)

    // @Transaction wraps everything in one SQLite transaction — atomic
    @Transaction
    suspend fun saveCircleWithMembers(circle: CircleEntity, members: List<MemberEntity>) {
        insert(circle)
        insertMembers(members)
    }

    @Transaction
    suspend fun deleteCircleWithMembers(circle: CircleEntity, members: List<MemberEntity>) {
        deleteMembers(members)
        delete(circle)
    }

    // Query with @Relation — single transaction, avoids N+1
    @Transaction
    @Query("SELECT * FROM circles WHERE id = :circleId")
    fun observeCircleWithMembers(circleId: String): Flow<CircleWithMembers>
}

// CircleWithMembers — Room @Relation
data class CircleWithMembers(
    @Embedded val circle: CircleEntity,
    @Relation(
        parentColumn = "id",
        entityColumn = "circleId"
    )
    val members: List<MemberEntity>
)
```

---

## ANTI-PATTERN LIST

```kotlin
// ❌ Network/disk operation on main thread
val times = api.getPrayerTimes(lat, lon) // not suspend — ANR
// → suspend fun + withContext(Dispatchers.IO)

// ❌ Holding Context in ViewModel
class MyViewModel(val context: Context) // ❌ memory leak
// → @HiltViewModel + @ApplicationContext or Application subclass

// ❌ Collecting Flow once and finishing
launch { viewModel.uiState.collect { ... } } // not tied to lifecycle
// → use repeatOnLifecycle(STARTED)

// ❌ Calling Room on main thread
dao.insertAll(list) // on main thread — crash
// → suspend fun + call DAO from inside coroutine

// ❌ runBlocking on UI thread
runBlocking { repository.fetch() } // ANR
// → viewModelScope.launch + collect

// ❌ Instantiate Repository directly in ViewModel
val repo = PrayerTimesRepositoryImpl(api, dao) // ❌ DI bypass
// → use Hilt @Inject constructor

// ❌ Swallowing exceptions
try { ... } catch (e: Exception) { } // silent error
// → propagate up with Result.failure(e)
```

---

## TASK

$ARGUMENTS
