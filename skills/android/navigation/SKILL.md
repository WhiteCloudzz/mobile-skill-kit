---
name: android-navigation
description: Design and implement Android app navigation. Jetpack Navigation Component,
             NavController, NavGraph, Fragment backstack management, Bottom Navigation,
             Navigation Compose, deep link routing and Hilt integration.
             Use when adding a new screen, designing a flow, or writing transition logic.
argument-hint: "[which flow or screen: login, onboarding, main flow, etc.]"
---

# Android Navigation Reference

## CORE PRINCIPLES

1. **Fragment/Composable has no knowledge of navigation logic** — it signals the NavController
2. **NavController manages transitions** — navigate(), popBackStack() all go through NavController
3. **Each flow has its own NavGraph** — login, onboarding, main flow are separate graphs
4. **DI through ViewModel** — dependencies are injected by Hilt, Fragment does not receive them
5. **Deep links are defined in NavGraph** — no separate routing code needed

---

## SECTION 1 — NAV GRAPH STRUCTURE (XML)

### For existing (Fragment-based) screens

```xml
<!-- res/navigation/nav_graph.xml -->
<?xml version="1.0" encoding="utf-8"?>
<navigation xmlns:android="http://schemas.android.com/apk/res/android"
    xmlns:app="http://schemas.android.com/apk/res-auto"
    android:id="@+id/nav_graph"
    app:startDestination="@id/splashFragment">

    <!-- Splash -->
    <fragment
        android:id="@+id/splashFragment"
        android:name="com.nurever.app.ui.splash.SplashFragment">
        <action
            android:id="@+id/action_splash_to_login"
            app:destination="@id/loginFragment"
            app:popUpTo="@id/splashFragment"
            app:popUpToInclusive="true" />
        <action
            android:id="@+id/action_splash_to_onboarding"
            app:destination="@id/onboarding_graph"
            app:popUpTo="@id/splashFragment"
            app:popUpToInclusive="true" />
        <action
            android:id="@+id/action_splash_to_main"
            app:destination="@id/main_graph"
            app:popUpTo="@id/splashFragment"
            app:popUpToInclusive="true" />
    </fragment>

    <!-- Login -->
    <fragment
        android:id="@+id/loginFragment"
        android:name="com.nurever.app.ui.auth.LoginFragment">
        <action
            android:id="@+id/action_login_to_main"
            app:destination="@id/main_graph"
            app:popUpTo="@id/loginFragment"
            app:popUpToInclusive="true" />
    </fragment>

    <!-- Nested graph — Onboarding -->
    <navigation
        android:id="@+id/onboarding_graph"
        app:startDestination="@id/welcomeFragment">

        <fragment
            android:id="@+id/welcomeFragment"
            android:name="com.nurever.app.ui.onboarding.WelcomeFragment">
            <action
                android:id="@+id/action_welcome_to_permissions"
                app:destination="@id/permissionsFragment" />
        </fragment>

        <fragment
            android:id="@+id/permissionsFragment"
            android:name="com.nurever.app.ui.onboarding.PermissionsFragment">
            <action
                android:id="@+id/action_permissions_to_main"
                app:destination="@id/main_graph"
                app:popUpTo="@id/onboarding_graph"
                app:popUpToInclusive="true" />
        </fragment>
    </navigation>

    <!-- Nested graph — Main Flow -->
    <navigation
        android:id="@+id/main_graph"
        app:startDestination="@id/prayerTimesFragment">

        <fragment
            android:id="@+id/prayerTimesFragment"
            android:name="com.nurever.app.ui.prayer.PrayerTimesFragment">
            <action
                android:id="@+id/action_prayer_to_detail"
                app:destination="@id/prayerDetailFragment" />
            <deepLink
                app:uri="nurever://prayer-times"
                app:action="android.intent.action.VIEW" />
        </fragment>

        <fragment android:id="@+id/prayerDetailFragment"
            android:name="com.nurever.app.ui.prayer.PrayerDetailFragment">
            <argument
                android:name="prayerName"
                app:argType="string" />
        </fragment>

        <fragment
            android:id="@+id/circlesFragment"
            android:name="com.nurever.app.ui.circles.CirclesFragment">
            <action
                android:id="@+id/action_circles_to_detail"
                app:destination="@id/circleDetailFragment" />
            <deepLink
                app:uri="nurever://circles/{circleId}"
                app:action="android.intent.action.VIEW" />
        </fragment>

        <fragment android:id="@+id/circleDetailFragment"
            android:name="com.nurever.app.ui.circles.CircleDetailFragment">
            <argument
                android:name="circleId"
                app:argType="string" />
        </fragment>

        <fragment
            android:id="@+id/settingsFragment"
            android:name="com.nurever.app.ui.settings.SettingsFragment">
            <deepLink
                app:uri="nurever://settings"
                app:action="android.intent.action.VIEW" />
        </fragment>
    </navigation>

</navigation>
```

---

## SECTION 2 — MAINACTIVITY SETUP

```kotlin
@AndroidEntryPoint
class MainActivity : AppCompatActivity() {
    private lateinit var binding: ActivityMainBinding
    private lateinit var navController: NavController

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        binding = ActivityMainBinding.inflate(layoutInflater)
        setContentView(binding.root)

        val navHostFragment = supportFragmentManager
            .findFragmentById(R.id.nav_host_fragment) as NavHostFragment
        navController = navHostFragment.navController

        // Connect Bottom Nav with NavController
        binding.bottomNavigation.setupWithNavController(navController)

        // Bottom nav visibility — hide on specific destinations
        navController.addOnDestinationChangedListener { _, destination, _ ->
            binding.bottomNavigation.isVisible = destination.id in bottomNavDestinations
        }
    }

    // Deep link — opened by the system
    override fun onNewIntent(intent: Intent?) {
        super.onNewIntent(intent)
        navController.handleDeepLink(intent)
    }

    private val bottomNavDestinations = setOf(
        R.id.prayerTimesFragment,
        R.id.circlesFragment,
        R.id.settingsFragment
    )
}
```

---

## SECTION 3 — FRAGMENT NAVIGATION

```kotlin
// Navigate in Fragment — do not use NavController directly
@AndroidEntryPoint
class PrayerTimesFragment : Fragment(R.layout.fragment_prayer_times) {

    // NavController — via extension function
    private val navController get() = findNavController()

    override fun onViewCreated(view: View, savedInstanceState: Bundle?) {
        super.onViewCreated(view, savedInstanceState)

        // Navigate with arguments — type-safe with Safe Args
        binding.prayerCard.setOnClickListener {
            val action = PrayerTimesFragmentDirections
                .actionPrayerToDetail(prayerName = "fajr")
            navController.navigate(action)
        }

        // Go back
        binding.backButton.setOnClickListener {
            navController.popBackStack()
        }

        // Receive result — from the previous fragment
        setFragmentResultListener("requestKey") { _, bundle ->
            val result = bundle.getString("resultKey")
            // handle
        }
    }
}

// Get arguments — Safe Args
@AndroidEntryPoint
class PrayerDetailFragment : Fragment(R.layout.fragment_prayer_detail) {
    private val args: PrayerDetailFragmentArgs by navArgs()

    override fun onViewCreated(view: View, savedInstanceState: Bundle?) {
        super.onViewCreated(view, savedInstanceState)
        val prayerName = args.prayerName
    }
}
```

---

## SECTION 4 — NAVIGATION COMPOSE (New Screens)

```kotlin
// Compose navigation setup
@Composable
fun NureverNavHost(
    navController: NavHostController = rememberNavController(),
    modifier: Modifier = Modifier
) {
    NavHost(
        navController = navController,
        startDestination = Screen.Splash.route,
        modifier = modifier
    ) {
        composable(Screen.Splash.route) {
            SplashScreen(
                onNavigateToLogin = {
                    navController.navigate(Screen.Login.route) {
                        popUpTo(Screen.Splash.route) { inclusive = true }
                    }
                },
                onNavigateToMain = {
                    navController.navigate(Screen.PrayerTimes.route) {
                        popUpTo(Screen.Splash.route) { inclusive = true }
                    }
                }
            )
        }

        composable(Screen.Login.route) {
            LoginScreen(
                onNavigateToMain = {
                    navController.navigate(Screen.PrayerTimes.route) {
                        popUpTo(Screen.Login.route) { inclusive = true }
                    }
                }
            )
        }

        composable(Screen.PrayerTimes.route) {
            PrayerTimesScreen(
                onPrayerClick = { prayerName ->
                    navController.navigate(Screen.PrayerDetail.createRoute(prayerName))
                }
            )
        }

        composable(
            route = Screen.PrayerDetail.route,
            arguments = listOf(navArgument("prayerName") { type = NavType.StringType }),
            deepLinks = listOf(navDeepLink { uriPattern = "nurever://prayer/{prayerName}" })
        ) { backStackEntry ->
            PrayerDetailScreen(
                prayerName = backStackEntry.arguments?.getString("prayerName") ?: "",
                onBack = { navController.popBackStack() }
            )
        }

        composable(Screen.Circles.route) {
            CirclesScreen(
                onCircleClick = { circleId ->
                    navController.navigate(Screen.CircleDetail.createRoute(circleId))
                }
            )
        }

        composable(
            route = Screen.CircleDetail.route,
            arguments = listOf(navArgument("circleId") { type = NavType.StringType }),
            deepLinks = listOf(navDeepLink { uriPattern = "nurever://circles/{circleId}" })
        ) { backStackEntry ->
            CircleDetailScreen(
                circleId = backStackEntry.arguments?.getString("circleId") ?: "",
                onBack = { navController.popBackStack() }
            )
        }

        composable(Screen.Settings.route) {
            SettingsScreen()
        }
    }
}

// Route definitions — type-safe
sealed class Screen(val route: String) {
    object Splash      : Screen("splash")
    object Login       : Screen("login")
    object PrayerTimes : Screen("prayer_times")
    object PrayerDetail : Screen("prayer_detail/{prayerName}") {
        fun createRoute(name: String) = "prayer_detail/$name"
    }
    object Circles : Screen("circles")
    object CircleDetail : Screen("circle_detail/{circleId}") {
        fun createRoute(id: String) = "circle_detail/$id"
    }
    object Settings : Screen("settings")
}
```

---

## SECTION 5 — BOTTOM NAVIGATION (Compose)

```kotlin
@Composable
fun MainScreen() {
    val navController = rememberNavController()
    val navBackStackEntry by navController.currentBackStackEntryAsState()
    val currentRoute = navBackStackEntry?.destination?.route

    Scaffold(
        bottomBar = {
            NavigationBar {
                BottomNavItem.items.forEach { item ->
                    NavigationBarItem(
                        selected = currentRoute == item.route,
                        onClick = {
                            navController.navigate(item.route) {
                                popUpTo(navController.graph.findStartDestination().id) {
                                    saveState = true
                                }
                                launchSingleTop = true
                                restoreState = true
                            }
                        },
                        icon = {
                            Icon(
                                imageVector = if (currentRoute == item.route) item.selectedIcon
                                              else item.unselectedIcon,
                                contentDescription = stringResource(item.labelResId)
                            )
                        },
                        label = { Text(stringResource(item.labelResId)) }
                    )
                }
            }
        }
    ) { padding ->
        NureverNavHost(navController = navController, modifier = Modifier.padding(padding))
    }
}

enum class BottomNavItem(
    val route: String,
    val selectedIcon: ImageVector,
    val unselectedIcon: ImageVector,
    @StringRes val labelResId: Int
) {
    PrayerTimes(
        Screen.PrayerTimes.route,
        Icons.Filled.AccessTime, Icons.Outlined.AccessTime,
        R.string.tab_prayer_times
    ),
    Circles(
        Screen.Circles.route,
        Icons.Filled.Group, Icons.Outlined.Group,
        R.string.tab_circles
    ),
    Settings(
        Screen.Settings.route,
        Icons.Filled.Settings, Icons.Outlined.Settings,
        R.string.tab_settings
    );

    companion object {
        val items = entries
    }
}
```

---

## SECTION 6 — FRAGMENT → VIEWMODEL COMMUNICATION

```kotlin
// ViewModel — emits events via SharedFlow, not callbacks
@HiltViewModel
class CircleDetailViewModel @Inject constructor(
    savedStateHandle: SavedStateHandle,
    private val circleService: CircleService
) : ViewModel() {

    private val circleId = savedStateHandle.get<String>("circleId")!!

    private val _events = MutableSharedFlow<CircleEvent>()
    val events: SharedFlow<CircleEvent> = _events.asSharedFlow()

    fun onShareTapped() {
        viewModelScope.launch {
            _events.emit(CircleEvent.ShowShareSheet(circleId))
        }
    }

    fun onDeleteConfirmed() {
        viewModelScope.launch {
            circleService.delete(circleId)
                .onSuccess { _events.emit(CircleEvent.NavigateBack) }
                .onFailure { _events.emit(CircleEvent.ShowError(it.message ?: "")) }
        }
    }
}

sealed class CircleEvent {
    data class ShowShareSheet(val circleId: String) : CircleEvent()
    object NavigateBack : CircleEvent()
    data class ShowError(val message: String) : CircleEvent()
}

// Listen to events in Fragment
viewLifecycleOwner.lifecycleScope.launch {
    repeatOnLifecycle(Lifecycle.State.STARTED) {
        viewModel.events.collect { event ->
            when (event) {
                is CircleEvent.ShowShareSheet -> showShareSheet(event.circleId)
                CircleEvent.NavigateBack      -> navController.popBackStack()
                is CircleEvent.ShowError      -> showErrorSnackbar(event.message)
            }
        }
    }
}
```

---

## ANTI-PATTERN LIST

```kotlin
// ❌ Navigate with startActivity in Fragment
startActivity(Intent(requireContext(), CircleDetailActivity::class.java))
// → Use navController.navigate()

// ❌ Directly instantiate another Fragment in Fragment
parentFragmentManager.replace(R.id.container, CircleDetailFragment())
// → Navigate via NavController

// ❌ Navigate without managing backstack — stack accumulates
navController.navigate(R.id.circleDetailFragment) // new instance every time
// → Add launchSingleTop = true, saveState/restoreState

// ❌ Passing NavController from Activity to Fragment
fragment.navController = requireActivity().navController // ❌ null crash risk
// → Use findNavController() inside Fragment

// ❌ Raw Bundle instead of Safe Args
val bundle = Bundle().apply { putString("id", circleId) }
navController.navigate(R.id.circleDetail, bundle)
// → Type-safe with Safe Args: Directions.actionXToY(circleId)

// ❌ Manually create ViewModel in Fragment
val vm = CircleDetailViewModel(circleId, circleService) // ❌ DI bypass
// → @HiltViewModel + by viewModels() or by navGraphViewModels()

// ❌ Sharing data between fragments via SharedViewModel (large objects)
// → Use navController result or setFragmentResult
```

---

## TASK

$ARGUMENTS
