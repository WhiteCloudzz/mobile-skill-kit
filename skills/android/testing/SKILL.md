---
name: android-testing
description: Write Android unit and UI tests. JUnit5, MockK, Coroutines test,
             Turbine (Flow test), Hilt test, Espresso, Compose UI test,
             Room in-memory, Retrofit mock server. Templates and patterns for
             ViewModel, UseCase, Repository and Fragment tests.
argument-hint: "[what to test: ViewModel, Fragment, Room, Compose, Espresso, etc.]"
---

# Android Testing Reference

## CORE PRINCIPLES

1. **ViewModel and UseCase — unit test** — No Hilt needed, pure Kotlin
2. **Repository — integration test** — real Room (in-memory) or MockWebServer
3. **Fragment — Espresso** — isolated, without navigation
4. **Compose — ComposeTestRule** — find elements via semantics
5. **Fake > Mock** — real implementation if possible, Fake if not, MockK as last resort

---

## DEPENDENCIES

```kotlin
// build.gradle.kts (app)
dependencies {
    // Unit Test
    testImplementation("org.junit.jupiter:junit-jupiter:5.10.1")
    testImplementation("io.mockk:mockk:1.13.10")
    testImplementation("org.jetbrains.kotlinx:kotlinx-coroutines-test:1.8.0")
    testImplementation("app.cash.turbine:turbine:1.1.0")
    testImplementation("com.google.truth:truth:1.4.2")

    // Android Test
    androidTestImplementation("androidx.test.ext:junit:1.1.5")
    androidTestImplementation("androidx.test.espresso:espresso-core:3.5.1")
    androidTestImplementation("androidx.compose.ui:ui-test-junit4")
    androidTestImplementation("com.google.dagger:hilt-android-testing:2.51.1")
    androidTestImplementation("com.squareup.okhttp3:mockwebserver:4.12.0")
    // kapt or ksp — use one depending on the project
    kaptAndroidTest("com.google.dagger:hilt-android-compiler:2.51.1")
    // kspAndroidTest("com.google.dagger:hilt-android-compiler:2.51.1")

    // Room in-memory
    androidTestImplementation("androidx.room:room-testing:2.6.1")

    debugImplementation("androidx.compose.ui:ui-test-manifest")
    debugImplementation("androidx.fragment:fragment-testing:1.7.0")
}

// For JUnit5 (unit test)
tasks.withType<Test> {
    useJUnitPlatform()
}

// Hilt instrumented test runner — add inside defaultConfig
// testInstrumentationRunner = "com.google.dagger.hilt.android.testing.HiltTestRunner"
```

---

## VIEWMODEL TEST

```kotlin
// PrayerTimesViewModelTest.kt
@ExtendWith(CoroutineTestExtension::class)
class PrayerTimesViewModelTest {

    private val fakeRepository = FakePrayerTimesRepository()
    private val getPrayerTimes = FakeGetPrayerTimesUseCase(fakeRepository)
    private lateinit var sut: PrayerTimesViewModel

    @BeforeEach
    fun setup() {
        sut = PrayerTimesViewModel(getPrayerTimes)
    }

    @Test
    fun `init state is Loading`() = runTest {
        assertThat(sut.uiState.value).isInstanceOf(PrayerTimesUiState.Loading::class.java)
    }

    @Test
    fun `when repository returns data, state is Success`() = runTest {
        fakeRepository.emitPrayerTimes(listOf(PrayerTime.fixture()))

        assertThat(sut.uiState.value).isInstanceOf(PrayerTimesUiState.Success::class.java)
    }

    @Test
    fun `when use case fails, state is Error`() = runTest {
        fakeRepository.shouldThrow = true

        sut.loadPrayerTimes()

        assertThat(sut.uiState.value).isInstanceOf(PrayerTimesUiState.Error::class.java)
    }

    @Test
    fun `refresh triggers loading then success`() = runTest {
        sut.uiState.test {
            assertThat(awaitItem()).isInstanceOf(PrayerTimesUiState.Loading::class.java)
            fakeRepository.emitPrayerTimes(listOf(PrayerTime.fixture()))
            assertThat(awaitItem()).isInstanceOf(PrayerTimesUiState.Success::class.java)
        }
    }

    @Test
    fun `onPrayerSelected emits NavigateToPrayer event`() = runTest {
        val prayer = PrayerTimeUi.fixture()

        sut.events.test {
            sut.onPrayerSelected(prayer)
            assertThat(awaitItem()).isEqualTo(PrayerTimesEvent.NavigateToPrayer(prayer.id))
        }
    }
}

// Coroutine JUnit5 Extension
class CoroutineTestExtension : BeforeEachCallback, AfterEachCallback {
    val testDispatcher = UnconfinedTestDispatcher()

    override fun beforeEach(context: ExtensionContext) {
        Dispatchers.setMain(testDispatcher)
    }

    override fun afterEach(context: ExtensionContext) {
        Dispatchers.resetMain()
    }
}
```

---

## FAKE REPOSITORY & USE CASE

```kotlin
// test/fake/FakePrayerTimesRepository.kt
class FakePrayerTimesRepository : PrayerTimesRepository {

    var shouldThrow = false
    private val _prayerTimes = MutableStateFlow<List<PrayerTime>>(emptyList())

    fun emitPrayerTimes(times: List<PrayerTime>) {
        _prayerTimes.value = times
    }

    override fun observePrayerTimes(): Flow<List<PrayerTime>> = _prayerTimes

    override suspend fun fetchPrayerTimes(lat: Double, lon: Double): Result<List<PrayerTime>> {
        return if (shouldThrow) Result.failure(RuntimeException("Test error"))
        else Result.success(_prayerTimes.value)
    }

    override suspend fun clearExpired() { }
}

// test/fake/FakeGetPrayerTimesUseCase.kt
class FakeGetPrayerTimesUseCase(
    private val repository: FakePrayerTimesRepository
) : GetPrayerTimesUseCase {
    override suspend fun invoke(): Result<List<PrayerTime>> =
        repository.fetchPrayerTimes(0.0, 0.0)
}
```

---

## USECASE TEST

```kotlin
class GetNextPrayerUseCaseTest {

    private val repository = FakePrayerTimesRepository()
    private val clock = FakeClock(instant = Instant.parse("2024-01-15T09:00:00Z"))
    private val sut = GetNextPrayerUseCase(repository, clock)

    @Test
    fun `returns Dhuhr when current time is before Dhuhr`() = runTest {
        repository.emitPrayerTimes(PrayerTime.fixtures())

        val result = sut.invoke()

        assertThat(result).isEqualTo(Prayer.DHUHR)
    }
}
```

---

## ROOM TEST

```kotlin
@RunWith(AndroidJUnit4::class)
class PrayerTimesDaoTest {

    private lateinit var db: NureverDatabase
    private lateinit var dao: PrayerTimesDao

    @Before
    fun setup() {
        db = Room.inMemoryDatabaseBuilder(
            ApplicationProvider.getApplicationContext(),
            NureverDatabase::class.java
        ).allowMainThreadQueries().build()
        dao = db.prayerTimesDao()
    }

    @After
    fun teardown() {
        db.close()
    }

    @Test
    fun insertAndObserve() = runTest {
        val entities = listOf(PrayerTimeEntity.fixture())
        dao.insertAll(entities)

        val result = dao.observeAll().first()

        assertThat(result).isEqualTo(entities)
    }

    @Test
    fun `observeAll emits update when data changes`() = runTest {
        dao.observeAll().test {
            assertThat(awaitItem()).isEmpty()

            dao.insertAll(listOf(PrayerTimeEntity.fixture()))
            assertThat(awaitItem()).hasSize(1)
        }
    }
}
```

### Room Migration Testing

```kotlin
@RunWith(AndroidJUnit4::class)
class DatabaseMigrationTest {

    @get:Rule
    val migrationTestHelper = MigrationTestHelper(
        InstrumentationRegistry.getInstrumentation(),
        NureverDatabase::class.java
    )

    @Test
    fun migrate1To2_addsTimestampColumn() {
        // Create DB at version 1
        migrationTestHelper.createDatabase(TEST_DB, 1).apply {
            execSQL("INSERT INTO circles VALUES ('c1', 'Alpha', 'owner1')")
            close()
        }

        // Run migration 1 → 2
        val db = migrationTestHelper.runMigrationsAndValidate(TEST_DB, 2, true, MIGRATION_1_2)

        // Verify new column has default value
        val cursor = db.query("SELECT timestamp FROM circles WHERE id = 'c1'")
        cursor.moveToFirst()
        assertThat(cursor.getLong(0)).isEqualTo(0L)  // default value from migration
        cursor.close()
    }

    companion object {
        private const val TEST_DB = "migration-test"
    }
}
```

### Room @Transaction Testing

```kotlin
@RunWith(AndroidJUnit4::class)
class CircleRepositoryTransactionTest {

    private lateinit var db: NureverDatabase
    private lateinit var repository: CircleRepository

    @Before
    fun setup() {
        db = Room.inMemoryDatabaseBuilder(
            ApplicationProvider.getApplicationContext(),
            NureverDatabase::class.java
        ).allowMainThreadQueries().build()
        repository = CircleRepository(db.circleDao(), db.memberDao())
    }

    @After
    fun teardown() { db.close() }

    @Test
    fun saveCircleWithMembers_atomicOnFailure() = runTest {
        val circle = Circle.fixture("c1")
        val members = listOf(Member.fixture("m1", circleId = "c1"))

        // Simulate partial failure — assert rollback
        try {
            repository.saveCircleWithMembers(circle, members)
        } catch (e: Exception) { }

        // Both or neither should exist
        val savedCircle = db.circleDao().getById("c1")
        val savedMembers = db.memberDao().getByCircleId("c1")
        assertThat(savedCircle == null).isEqualTo(savedMembers.isEmpty())
    }
}
```

---

## API/RETROFIT TEST (MockWebServer)

```kotlin
// Unit test — use JUnit5
class PrayerTimesApiServiceTest {

    private lateinit var mockWebServer: MockWebServer
    private lateinit var apiService: PrayerTimesApi

    @BeforeEach
    fun setup() {
        mockWebServer = MockWebServer()
        mockWebServer.start()

        apiService = Retrofit.Builder()
            .baseUrl(mockWebServer.url("/"))
            .addConverterFactory(GsonConverterFactory.create())
            .build()
            .create(PrayerTimesApi::class.java)
    }

    @AfterEach
    fun teardown() {
        mockWebServer.shutdown()
    }

    @Test
    fun `getPrayerTimes returns parsed response`() = runTest {
        val json = """{"times": [{"prayer": "fajr", "time": "05:00"}]}"""
        mockWebServer.enqueue(MockResponse().setBody(json).setResponseCode(200))

        val result = apiService.getPrayerTimes(lat = 41.0, lon = 28.9)

        assertThat(result.body()!!.times).hasSize(1)
        assertThat(result.body()!!.times.first().prayer).isEqualTo("fajr")
    }

    @Test
    fun `getPrayerTimes returns 401`() = runTest {
        mockWebServer.enqueue(MockResponse().setResponseCode(401))

        val result = apiService.getPrayerTimes(lat = 41.0, lon = 28.9)

        assertThat(result.code()).isEqualTo(401)
    }
}
```

---

## RECYCLERVIEW / ADAPTER TESTING

```kotlin
// ListAdapter with DiffUtil — test diffing behavior
class CircleAdapter : ListAdapter<Circle, CircleAdapter.VH>(CircleDiffCallback()) {

    var onItemClick: ((Circle) -> Unit)? = null

    inner class VH(val binding: ItemCircleBinding) : RecyclerView.ViewHolder(binding.root) {
        init { binding.root.setOnClickListener { onItemClick?.invoke(getItem(adapterPosition)) } }
        fun bind(circle: Circle) {
            binding.nameText.text = circle.name
            binding.memberCount.text = circle.memberCount.toString()
        }
    }

    override fun onCreateViewHolder(parent: ViewGroup, viewType: Int) =
        VH(ItemCircleBinding.inflate(LayoutInflater.from(parent.context), parent, false))

    override fun onBindViewHolder(holder: VH, position: Int) = holder.bind(getItem(position))
}

class CircleDiffCallback : DiffUtil.ItemCallback<Circle>() {
    override fun areItemsTheSame(old: Circle, new: Circle) = old.id == new.id
    override fun areContentsTheSame(old: Circle, new: Circle) = old == new
}

// Test: DiffUtil correctly identifies changed items
@RunWith(AndroidJUnit4::class)
class CircleAdapterTest {

    private lateinit var adapter: CircleAdapter
    private val clicks = mutableListOf<Circle>()

    @Before
    fun setup() {
        adapter = CircleAdapter()
        adapter.onItemClick = { clicks.add(it) }
    }

    @Test
    fun submitList_displaysCorrectItemCount() {
        val circles = listOf(Circle.fixture("1"), Circle.fixture("2"))
        adapter.submitList(circles)
        assertThat(adapter.itemCount).isEqualTo(2)
    }

    @Test
    fun submitList_updatedItem_triggersPartialRebind() {
        val original = listOf(Circle.fixture("1", name = "Alpha"))
        val updated  = listOf(Circle.fixture("1", name = "Beta"))

        adapter.submitList(original)
        adapter.submitList(updated)

        // DiffUtil should mark item 0 as changed, not recreated
        assertThat(adapter.currentList.first().name).isEqualTo("Beta")
    }

    @Test
    fun itemClick_invokesCallback() {
        val circle = Circle.fixture("1")
        adapter.submitList(listOf(circle))

        // Simulate click via adapter callback directly (unit test — no Espresso)
        adapter.onItemClick?.invoke(circle)

        assertThat(clicks).containsExactly(circle)
    }
}

// DiffCallback unit test — fast, no Android runner needed
class CircleDiffCallbackTest {
    private val diff = CircleDiffCallback()

    @Test
    fun sameId_areItemsTheSame_returnsTrue() {
        val a = Circle.fixture("1")
        val b = Circle.fixture("1", name = "Different")
        assertThat(diff.areItemsTheSame(a, b)).isTrue()
    }

    @Test
    fun differentContent_areContentsTheSame_returnsFalse() {
        val a = Circle.fixture("1", name = "Alpha")
        val b = Circle.fixture("1", name = "Beta")
        assertThat(diff.areContentsTheSame(a, b)).isFalse()
    }
}
```

---

## ESPRESSO TEST (Fragment)

```kotlin
@HiltAndroidTest
class PrayerTimesFragmentTest {

    @get:Rule(order = 0)
    val hiltRule = HiltAndroidRule(this)

    @get:Rule(order = 1)
    val activityRule = ActivityScenarioRule(HiltTestActivity::class.java)

    @BindValue
    @JvmField
    val fakeRepository: PrayerTimesRepository = FakePrayerTimesRepository()

    @Before
    fun setup() {
        hiltRule.inject()
    }

    @Test
    fun prayerTimesList_isDisplayed() {
        (fakeRepository as FakePrayerTimesRepository).emitPrayerTimes(PrayerTime.fixtures())

        launchFragmentInHiltContainer<PrayerTimesFragment>()

        onView(withId(R.id.recyclerView))
            .check(matches(isDisplayed()))
    }

    @Test
    fun clickingPrayerCard_navigatesToDetail() {
        (fakeRepository as FakePrayerTimesRepository).emitPrayerTimes(PrayerTime.fixtures())

        val navController = mock<NavController>()
        launchFragmentInHiltContainer<PrayerTimesFragment> {
            // Inject NavController once Fragment view is ready
            viewLifecycleOwnerLiveData.observeForever { viewLifecycleOwner ->
                if (viewLifecycleOwner != null) {
                    Navigation.setViewNavController(requireView(), navController)
                }
            }
        }

        onView(withText("Fajr")).perform(click())

        verify(navController).navigate(any<NavDirections>())
    }
}

// HiltTestActivity — only for Hilt tests
// Must be added to src/debug/AndroidManifest.xml:
// <activity android:name=".HiltTestActivity" android:exported="false" />
@AndroidEntryPoint
class HiltTestActivity : AppCompatActivity()

// Helper extension
inline fun <reified F : Fragment> launchFragmentInHiltContainer(
    crossinline action: F.() -> Unit = {}
) {
    val scenario = ActivityScenario.launch(HiltTestActivity::class.java)
    scenario.onActivity { activity ->
        val fragment = activity.supportFragmentManager.fragmentFactory
            .instantiate(F::class.java.classLoader!!, F::class.java.name) as F
        activity.supportFragmentManager.beginTransaction()
            .add(android.R.id.content, fragment)
            .commitNow()
        fragment.action()
    }
}
```

---

## COMPOSE UI TEST

```kotlin
@HiltAndroidTest
class PaywallScreenTest {

    @get:Rule(order = 0)
    val hiltRule = HiltAndroidRule(this)

    @get:Rule(order = 1)
    val composeTestRule = createAndroidComposeRule<HiltTestActivity>()

    @BindValue
    @JvmField
    val fakeBillingRepository: BillingRepository = FakeBillingRepository()

    @Before
    fun setup() {
        hiltRule.inject()
    }

    @Test
    fun paywall_showsPrices() {
        composeTestRule.setContent {
            NureverTheme {
                PaywallScreen(onDismiss = {})
            }
        }

        composeTestRule.onNodeWithText("Monthly").assertIsDisplayed()
        composeTestRule.onNodeWithText("Yearly").assertIsDisplayed()
    }

    @Test
    fun purchaseButton_triggersBillingFlow() {
        composeTestRule.setContent {
            NureverTheme {
                PaywallScreen(onDismiss = {})
            }
        }

        composeTestRule.onNodeWithText("Monthly").performClick()

        assertThat((fakeBillingRepository as FakeBillingRepository).launchCount).isEqualTo(1)
    }

    @Test
    fun loadingState_showsProgressIndicator() {
        composeTestRule.setContent {
            NureverTheme {
                LoadingOverlay(visible = true)
            }
        }

        composeTestRule.onNode(hasTestTag("loading_indicator")).assertIsDisplayed()
    }
}
```

### Compose Semantic Matchers

```kotlin
// Find elements by semantics (preferred over testTag for accessibility)
@Test
fun submitButton_isDisabledWhenFormEmpty() {
    composeTestRule.setContent {
        NureverTheme { CreateCircleScreen(onDismiss = {}) }
    }

    // Find by role + label
    composeTestRule
        .onNode(hasText("Create") and hasClickAction())
        .assertIsNotEnabled()
}

@Test
fun errorMessage_appearsAfterInvalidInput() {
    composeTestRule.setContent {
        NureverTheme { CreateCircleScreen(onDismiss = {}) }
    }

    composeTestRule.onNodeWithTag("circle_name_field").performTextInput("  ")
    composeTestRule.onNodeWithTag("submit_button").performClick()

    composeTestRule.onNodeWithText("Name cannot be blank").assertIsDisplayed()
}

// Scroll testing
@Test
fun memberList_scrollsToBottom() {
    composeTestRule.setContent {
        NureverTheme { MemberListScreen(members = Member.fixtures(count = 30)) }
    }

    composeTestRule
        .onNodeWithTag("member_list")
        .performScrollToIndex(29)

    composeTestRule.onNodeWithTag("member_item_29").assertIsDisplayed()
}

// State change testing
@Test
fun toggleFavorite_updatesIconState() {
    var isFavorite by mutableStateOf(false)

    composeTestRule.setContent {
        NureverTheme {
            FavoriteButton(
                isFavorite = isFavorite,
                onToggle = { isFavorite = !isFavorite }
            )
        }
    }

    composeTestRule.onNodeWithTag("favorite_button").performClick()
    assertThat(isFavorite).isTrue()
    composeTestRule.onNodeWithContentDescription("Remove from favorites").assertIsDisplayed()
}
```

---

## FAKE BILLING REPOSITORY

```kotlin
// test/fake/FakeBillingRepository.kt
// BillingRepository is an open class so it can be extended (iap/SKILL.md)
class FakeBillingRepository : BillingRepository(ApplicationProvider.getApplicationContext()) {

    var launchCount = 0
    private val _purchases = MutableStateFlow<List<Purchase>>(emptyList())
    override val purchases: StateFlow<List<Purchase>> = _purchases.asStateFlow()

    private val _billingState = MutableStateFlow<BillingState>(BillingState.Connected)
    override val billingState: StateFlow<BillingState> = _billingState.asStateFlow()

    fun simulatePurchase(purchase: Purchase) {
        _purchases.value = listOf(purchase)
    }

    override fun launchBillingFlow(activity: Activity, productDetails: ProductDetails): BillingResult {
        launchCount++
        return BillingResult.newBuilder()
            .setResponseCode(BillingClient.BillingResponseCode.OK)
            .build()
    }
}
```

---

## TEST FIXTURES

```kotlin
// test/fixtures/PrayerTimeFixtures.kt
fun PrayerTime.Companion.fixture(
    id: String = "fajr",
    time: LocalTime = LocalTime.of(5, 30)
) = PrayerTime(id = id, time = time)

fun PrayerTime.Companion.fixtures() = listOf(
    PrayerTime.fixture("fajr",    LocalTime.of(5, 30)),
    PrayerTime.fixture("sunrise", LocalTime.of(7, 00)),
    PrayerTime.fixture("dhuhr",   LocalTime.of(12, 30)),
    PrayerTime.fixture("asr",     LocalTime.of(15, 45)),
    PrayerTime.fixture("maghrib", LocalTime.of(18, 15)),
    PrayerTime.fixture("isha",    LocalTime.of(19, 45))
)

fun PrayerTimeEntity.Companion.fixture(
    id: String = "fajr",
    timeString: String = "05:30"
) = PrayerTimeEntity(id = id, timeString = timeString)
```

---

## VIEWMODEL WITH MOCKK

```kotlin
// MockK usage — when Fake is not possible
@ExtendWith(CoroutineTestExtension::class)
class CircleDetailViewModelTest {

    private val circleService = mockk<CircleService>()
    private lateinit var sut: CircleDetailViewModel

    @BeforeEach
    fun setup() {
        val savedStateHandle = SavedStateHandle(mapOf("circleId" to "circle123"))
        sut = CircleDetailViewModel(savedStateHandle, circleService)
    }

    @Test
    fun `onDeleteConfirmed on success emits NavigateBack`() = runTest {
        coEvery { circleService.delete("circle123") } returns Result.success(Unit)

        sut.events.test {
            sut.onDeleteConfirmed()
            assertThat(awaitItem()).isEqualTo(CircleEvent.NavigateBack)
        }
    }

    @Test
    fun `onDeleteConfirmed on failure emits ShowError`() = runTest {
        coEvery { circleService.delete(any()) } returns Result.failure(RuntimeException("Network error"))

        sut.events.test {
            sut.onDeleteConfirmed()
            val event = awaitItem()
            assertThat(event).isInstanceOf(CircleEvent.ShowError::class.java)
        }
    }
}
```

---

## SAVEDSTATEHANDLE TESTING

```kotlin
// ViewModel using SavedStateHandle
class CircleDetailViewModel(
    private val savedStateHandle: SavedStateHandle,
    private val service: CircleService
) : ViewModel() {

    // survives process death
    val circleId: String = savedStateHandle["circleId"]
        ?: error("circleId is required")

    private val _uiState = MutableStateFlow<UiState>(UiState.Loading)
    val uiState: StateFlow<UiState> = _uiState.asStateFlow()

    init { loadCircle() }

    private fun loadCircle() {
        viewModelScope.launch {
            _uiState.value = when (val result = service.getCircle(circleId)) {
                is Result.Success -> UiState.Success(result.data)
                is Result.Failure -> UiState.Error(result.error.message)
            }
        }
    }
}

// Test: SavedStateHandle with initial arguments
@ExtendWith(CoroutineTestExtension::class)
class CircleDetailViewModelTest {

    private val fakeService = FakeCircleService()

    @Test
    fun `circleId is read from SavedStateHandle`() = runTest {
        val handle = SavedStateHandle(mapOf("circleId" to "c42"))
        val sut = CircleDetailViewModel(handle, fakeService)

        assertThat(sut.circleId).isEqualTo("c42")
    }

    @Test
    fun `missing circleId throws on init`() {
        val handle = SavedStateHandle()  // no circleId
        assertThrows<IllegalStateException> {
            CircleDetailViewModel(handle, fakeService)
        }
    }

    @Test
    fun `state is Success after load`() = runTest {
        val circle = Circle.fixture("c42")
        fakeService.stubbedCircle = circle
        val sut = CircleDetailViewModel(SavedStateHandle(mapOf("circleId" to "c42")), fakeService)

        sut.uiState.test {
            skipItems(1)  // Loading
            assertThat(awaitItem()).isInstanceOf(UiState.Success::class.java)
        }
    }
}
```

---

## CI / TEST EXECUTION

```bash
# Unit tests — fast, no emulator needed, run on every PR
./gradlew test

# Unit tests for a specific module
./gradlew :app:testDebugUnitTest

# Single test class
./gradlew test --tests "com.example.CircleViewModelTest"

# Instrumented tests — requires emulator or device
./gradlew connectedDebugAndroidTest

# Instrumented tests for a specific class
./gradlew connectedDebugAndroidTest -Pandroid.testInstrumentationRunnerArguments.class=com.example.PrayerTimesDaoTest

# Coverage report
./gradlew testDebugUnitTestCoverage
open app/build/reports/coverage/test/debug/index.html

# Parallel test execution (Gradle test sharding — requires AGP 7.3+)
# In build.gradle.kts:
android {
    testOptions {
        unitTests {
            isIncludeAndroidResources = true
            all { it.maxParallelForks = Runtime.getRuntime().availableProcessors() / 2 }
        }
    }
}

# GitHub Actions — unit + instrumented (emulator)
# .github/workflows/test.yml
jobs:
  unit-test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-java@v4
        with: { java-version: '17', distribution: 'temurin' }
      - run: ./gradlew test

  instrumented-test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-java@v4
        with: { java-version: '17', distribution: 'temurin' }
      - name: Enable KVM
        run: |
          echo 'KERNEL=="kvm", GROUP="kvm", MODE="0666", OPTIONS+="static_node=kvm"' | sudo tee /etc/udev/rules.d/99-kvm4all.rules
          sudo udevadm control --reload-rules && sudo udevadm trigger --name-match=kvm
      - uses: reactivecircus/android-emulator-runner@v2
        with:
          api-level: 34
          script: ./gradlew connectedDebugAndroidTest
```

---

## ANTI-PATTERN LIST

```kotlin
// ❌ runBlocking in tests
@Test
fun test() = runBlocking { /* ❌ deadlock risk */ }
// → runTest { }

// ❌ Wait for state with delay()
viewModel.doSomething()
delay(100)  // ❌ flaky, slow
assertThat(viewModel.state.value)...
// → Use Turbine: .test { awaitItem() }

// ❌ Thread.sleep in tests
// → TestDispatcher + advanceUntilIdle()

// ❌ Context dependency in Unit test instead of AndroidTest
class MyTest {
    val context = InstrumentationRegistry.getInstrumentation().context // ❌ not available in unit test
}
// → ApplicationProvider.getApplicationContext() — in androidTest

// ❌ Real BillingClient in tests
// → Isolate with FakeBillingRepository

// ❌ Assert Thread.currentThread().name == "main" in tests
// → MainDispatcher must be overridden with UnconfinedTestDispatcher in tests
```

---

## TASK

$ARGUMENTS
