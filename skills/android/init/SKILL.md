---
name: android-init
description: Scaffold a new Android project that compiles immediately in Android Studio.
             Creates all Gradle config files, Gradle wrapper, manifest, resources, and
             base MVVM + Clean Architecture skeleton with Hilt, Room, Retrofit, and Compose.
context: fork
argument-hint: "[app name, package name, minimum SDK, project directory]"
---

# Android Project Initialization

**Task:** $ARGUMENTS

---

## STEP 1 — GATHER REQUIREMENTS

Before creating anything, confirm:

```
App name:         [e.g. MyApp]
Package name:     [e.g. com.company.myapp]
Minimum SDK:      [e.g. 26]
Project dir:      [e.g. /Users/me/Projects/MyApp-Android]
Features:         [Auth / IAP / Deep Link / Push / Analytics / none]
```

---

## STEP 2 — CHECK PREREQUISITES

```bash
# Java must be installed (Android Studio bundles it — use that JDK)
java -version

# Gradle must be installed to generate the wrapper
which gradle || brew install gradle
gradle --version
```

---

## STEP 3 — CREATE PROJECT DIRECTORY

```bash
APP_NAME="MyApp"
PACKAGE="com.company.myapp"
PACKAGE_PATH="com/company/myapp"
MIN_SDK=26
PROJECT_DIR="/Users/me/Projects/MyApp-Android"

mkdir -p "$PROJECT_DIR"
cd "$PROJECT_DIR"

mkdir -p \
  "app/src/main/java/${PACKAGE_PATH}/di" \
  "app/src/main/java/${PACKAGE_PATH}/data/local/dao" \
  "app/src/main/java/${PACKAGE_PATH}/data/remote/dto" \
  "app/src/main/java/${PACKAGE_PATH}/data/repository" \
  "app/src/main/java/${PACKAGE_PATH}/domain/model" \
  "app/src/main/java/${PACKAGE_PATH}/domain/repository" \
  "app/src/main/java/${PACKAGE_PATH}/domain/usecase" \
  "app/src/main/java/${PACKAGE_PATH}/presentation/navigation" \
  "app/src/main/java/${PACKAGE_PATH}/presentation/home" \
  "app/src/main/java/${PACKAGE_PATH}/core/network" \
  "app/src/main/java/${PACKAGE_PATH}/core/ui/theme" \
  "app/src/main/java/${PACKAGE_PATH}/core/util" \
  "app/src/main/res/values" \
  "app/src/main/res/drawable" \
  "app/src/main/res/mipmap-hdpi" \
  "app/src/main/res/mipmap-mdpi" \
  "app/src/main/res/mipmap-xhdpi" \
  "app/src/main/res/mipmap-xxhdpi" \
  "app/src/main/res/mipmap-xxxhdpi" \
  "app/src/main/res/xml" \
  "app/src/test/java/${PACKAGE_PATH}" \
  "app/src/androidTest/java/${PACKAGE_PATH}" \
  "gradle/wrapper"
```

---

## STEP 4 — GRADLE WRAPPER

```bash
cd "$PROJECT_DIR"
gradle wrapper --gradle-version=8.11.1 --distribution-type=bin
chmod +x gradlew
```

Verify:
```bash
ls gradle/wrapper/gradle-wrapper.jar   # must exist
ls gradlew                              # must exist
```

---

## STEP 5 — GRADLE CONFIG FILES

### `settings.gradle.kts`
```kotlin
pluginManagement {
    repositories {
        google {
            content {
                includeGroupByRegex("com\\.android.*")
                includeGroupByRegex("com\\.google.*")
                includeGroupByRegex("androidx.*")
            }
        }
        mavenCentral()
        gradlePluginPortal()
    }
}
dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        mavenCentral()
    }
}

rootProject.name = "MyApp"
include(":app")
```

### `build.gradle.kts` (root)
```kotlin
plugins {
    alias(libs.plugins.android.application) apply false
    alias(libs.plugins.kotlin.android) apply false
    alias(libs.plugins.kotlin.compose) apply false
    alias(libs.plugins.hilt) apply false
    alias(libs.plugins.ksp) apply false
}
```

### `gradle/libs.versions.toml`
```toml
[versions]
agp = "8.7.3"
kotlin = "2.0.21"
compose-bom = "2024.12.01"
hilt = "2.52"
room = "2.6.1"
retrofit = "2.11.0"
okhttp = "4.12.0"
coroutines = "1.9.0"
lifecycle = "2.8.7"
navigation = "2.8.5"
datastore = "1.1.1"
timber = "5.0.1"

[libraries]
compose-bom = { group = "androidx.compose", name = "compose-bom", version.ref = "compose-bom" }
compose-ui = { group = "androidx.compose.ui", name = "ui" }
compose-ui-tooling = { group = "androidx.compose.ui", name = "ui-tooling" }
compose-ui-tooling-preview = { group = "androidx.compose.ui", name = "ui-tooling-preview" }
compose-material3 = { group = "androidx.compose.material3", name = "material3" }
activity-compose = { group = "androidx.activity", name = "activity-compose", version = "1.9.3" }
lifecycle-viewmodel = { group = "androidx.lifecycle", name = "lifecycle-viewmodel-ktx", version.ref = "lifecycle" }
lifecycle-runtime-compose = { group = "androidx.lifecycle", name = "lifecycle-runtime-compose", version.ref = "lifecycle" }
navigation-compose = { group = "androidx.navigation", name = "navigation-compose", version.ref = "navigation" }
hilt-android = { group = "com.google.dagger", name = "hilt-android", version.ref = "hilt" }
hilt-compiler = { group = "com.google.dagger", name = "hilt-android-compiler", version.ref = "hilt" }
hilt-navigation-compose = { group = "androidx.hilt", name = "hilt-navigation-compose", version = "1.2.0" }
room-runtime = { group = "androidx.room", name = "room-runtime", version.ref = "room" }
room-ktx = { group = "androidx.room", name = "room-ktx", version.ref = "room" }
room-compiler = { group = "androidx.room", name = "room-compiler", version.ref = "room" }
okhttp-bom = { group = "com.squareup.okhttp3", name = "okhttp-bom", version.ref = "okhttp" }
okhttp-core = { group = "com.squareup.okhttp3", name = "okhttp" }
okhttp-logging = { group = "com.squareup.okhttp3", name = "logging-interceptor" }
retrofit-core = { group = "com.squareup.retrofit2", name = "retrofit", version.ref = "retrofit" }
retrofit-gson = { group = "com.squareup.retrofit2", name = "converter-gson", version.ref = "retrofit" }
coroutines-android = { group = "org.jetbrains.kotlinx", name = "kotlinx-coroutines-android", version.ref = "coroutines" }
datastore-preferences = { group = "androidx.datastore", name = "datastore-preferences", version.ref = "datastore" }
timber = { group = "com.jakewharton.timber", name = "timber", version.ref = "timber" }
junit = { group = "junit", name = "junit", version = "4.13.2" }
mockk = { group = "io.mockk", name = "mockk", version = "1.13.13" }
coroutines-test = { group = "org.jetbrains.kotlinx", name = "kotlinx-coroutines-test", version.ref = "coroutines" }
turbine = { group = "app.cash.turbine", name = "turbine", version = "1.2.0" }
compose-ui-test-junit4 = { group = "androidx.compose.ui", name = "ui-test-junit4" }

[plugins]
android-application = { id = "com.android.application", version.ref = "agp" }
kotlin-android = { id = "org.jetbrains.kotlin.android", version.ref = "kotlin" }
kotlin-compose = { id = "org.jetbrains.kotlin.plugin.compose", version.ref = "kotlin" }
hilt = { id = "com.google.dagger.hilt.android", version.ref = "hilt" }
ksp = { id = "com.google.devtools.ksp", version = "2.0.21-1.0.28" }
```

### `app/build.gradle.kts`
```kotlin
plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.android)
    alias(libs.plugins.kotlin.compose)
    alias(libs.plugins.hilt)
    alias(libs.plugins.ksp)
}

android {
    namespace = "com.company.myapp"
    compileSdk = 35

    defaultConfig {
        applicationId = "com.company.myapp"
        minSdk = 26
        targetSdk = 35
        versionCode = 1
        versionName = "1.0"
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = "17"
    }

    buildFeatures {
        compose = true
        buildConfig = true
    }
}

dependencies {
    implementation(platform(libs.compose.bom))
    implementation(libs.compose.ui)
    implementation(libs.compose.material3)
    implementation(libs.compose.ui.tooling.preview)
    implementation(libs.activity.compose)
    debugImplementation(libs.compose.ui.tooling)

    implementation(libs.lifecycle.viewmodel)
    implementation(libs.lifecycle.runtime.compose)
    implementation(libs.navigation.compose)

    implementation(libs.hilt.android)
    ksp(libs.hilt.compiler)
    implementation(libs.hilt.navigation.compose)

    implementation(libs.room.runtime)
    implementation(libs.room.ktx)
    ksp(libs.room.compiler)

    implementation(platform(libs.okhttp.bom))
    implementation(libs.okhttp.core)
    implementation(libs.okhttp.logging)
    implementation(libs.retrofit.core)
    implementation(libs.retrofit.gson)

    implementation(libs.coroutines.android)
    implementation(libs.datastore.preferences)
    implementation(libs.timber)

    testImplementation(libs.junit)
    testImplementation(libs.mockk)
    testImplementation(libs.coroutines.test)
    testImplementation(libs.turbine)

    androidTestImplementation(platform(libs.compose.bom))
    androidTestImplementation(libs.compose.ui.test.junit4)
}
```

### `gradle/wrapper/gradle-wrapper.properties`
```properties
distributionBase=GRADLE_USER_HOME
distributionPath=wrapper/dists
distributionUrl=https\://services.gradle.org/distributions/gradle-8.11.1-bin.zip
networkTimeout=10000
validateDistributionUrl=true
zipStoreBase=GRADLE_USER_HOME
zipStorePath=wrapper/dists
```

### `gradle.properties`
```properties
org.gradle.jvmargs=-Xmx2048m -Dfile.encoding=UTF-8
android.useAndroidX=true
kotlin.code.style=official
android.nonTransitiveRClass=true
```

### `local.properties`
```properties
# Auto-detected by Android Studio. Set manually if needed.
# sdk.dir=/Users/username/Library/Android/sdk
```

### `proguard-rules.pro`
```
# Keep Hilt-generated classes
-keep class dagger.hilt.** { *; }
-keep @dagger.hilt.android.lifecycle.HiltViewModel class * { *; }

# Keep Retrofit interfaces
-keep interface * { @retrofit2.http.* <methods>; }

# Keep data classes used with Gson
-keepclassmembers class * {
    @com.google.gson.annotations.SerializedName <fields>;
}
```

---

## STEP 6 — ANDROID MANIFEST

### `app/src/main/AndroidManifest.xml`
```xml
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">

    <uses-permission android:name="android.permission.INTERNET" />

    <application
        android:name=".MyApp"
        android:allowBackup="true"
        android:icon="@mipmap/ic_launcher"
        android:label="@string/app_name"
        android:roundIcon="@mipmap/ic_launcher_round"
        android:supportsRtl="true"
        android:theme="@style/Theme.MyApp">

        <activity
            android:name=".MainActivity"
            android:exported="true"
            android:windowSoftInputMode="adjustResize">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>

    </application>

</manifest>
```

---

## STEP 7 — RESOURCE FILES

### `app/src/main/res/values/strings.xml`
```xml
<resources>
    <string name="app_name">MyApp</string>
</resources>
```

### `app/src/main/res/values/themes.xml`
```xml
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <style name="Theme.MyApp" parent="android:Theme.Material.Light.NoActionBar" />
</resources>
```

### `app/src/main/res/values/colors.xml`
```xml
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="purple_200">#FFBB86FC</color>
    <color name="purple_500">#FF6200EE</color>
    <color name="teal_200">#FF03DAC5</color>
    <color name="white">#FFFFFFFF</color>
</resources>
```

### `app/src/main/res/drawable/ic_launcher_background.xml`
```xml
<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp"
    android:height="108dp"
    android:viewportWidth="108"
    android:viewportHeight="108">
    <path android:fillColor="#4CAF50"
        android:pathData="M0,0h108v108h-108z" />
</vector>
```

### `app/src/main/res/xml/backup_rules.xml`
```xml
<?xml version="1.0" encoding="utf-8"?>
<full-backup-content />
```

### Mipmap launcher icons

Create a simple vector icon for each density. Write this to all mipmap folders:

```xml
<!-- app/src/main/res/mipmap-hdpi/ic_launcher.xml -->
<!-- app/src/main/res/mipmap-hdpi/ic_launcher_round.xml -->
<!-- (same content, repeat for mdpi, xhdpi, xxhdpi, xxxhdpi) -->
<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@drawable/ic_launcher_background" />
    <foreground>
        <inset android:drawable="@drawable/ic_launcher_background"
            android:inset="25%" />
    </foreground>
</adaptive-icon>
```

---

## STEP 8 — SOURCE FILES

### `app/src/main/java/.../MyApp.kt`
```kotlin
package com.company.myapp

import android.app.Application
import dagger.hilt.android.HiltAndroidApp
import timber.log.Timber

@HiltAndroidApp
class MyApp : Application() {
    override fun onCreate() {
        super.onCreate()
        if (BuildConfig.DEBUG) Timber.plant(Timber.DebugTree())
    }
}
```

### `app/src/main/java/.../MainActivity.kt`
```kotlin
package com.company.myapp

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import com.company.myapp.core.ui.theme.MyAppTheme
import com.company.myapp.presentation.navigation.AppNavGraph
import dagger.hilt.android.AndroidEntryPoint

@AndroidEntryPoint
class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent {
            MyAppTheme {
                AppNavGraph()
            }
        }
    }
}
```

### `app/src/main/java/.../core/ui/theme/Theme.kt`
```kotlin
package com.company.myapp.core.ui.theme

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.dynamicDarkColorScheme
import androidx.compose.material3.dynamicLightColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.platform.LocalContext
import android.os.Build

@Composable
fun MyAppTheme(
    darkTheme: Boolean = false,
    content: @Composable () -> Unit
) {
    val colorScheme = when {
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.S -> {
            val context = LocalContext.current
            if (darkTheme) dynamicDarkColorScheme(context) else dynamicLightColorScheme(context)
        }
        darkTheme -> darkColorScheme()
        else -> lightColorScheme()
    }

    MaterialTheme(colorScheme = colorScheme, content = content)
}
```

### `app/src/main/java/.../presentation/navigation/AppNavGraph.kt`
```kotlin
package com.company.myapp.presentation.navigation

import androidx.compose.runtime.Composable
import androidx.navigation.NavHostController
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.rememberNavController
import com.company.myapp.presentation.home.HomeScreen

sealed class Screen(val route: String) {
    data object Home : Screen("home")
}

@Composable
fun AppNavGraph(navController: NavHostController = rememberNavController()) {
    NavHost(navController = navController, startDestination = Screen.Home.route) {
        composable(Screen.Home.route) {
            HomeScreen()
        }
    }
}
```

### `app/src/main/java/.../presentation/home/HomeScreen.kt`
```kotlin
package com.company.myapp.presentation.home

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.hilt.navigation.compose.hiltViewModel

@Composable
fun HomeScreen(viewModel: HomeViewModel = hiltViewModel()) {
    Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        Text("Welcome to MyApp")
    }
}
```

### `app/src/main/java/.../presentation/home/HomeViewModel.kt`
```kotlin
package com.company.myapp.presentation.home

import androidx.lifecycle.ViewModel
import dagger.hilt.android.lifecycle.HiltViewModel
import javax.inject.Inject

@HiltViewModel
class HomeViewModel @Inject constructor() : ViewModel()
```

### `app/src/main/java/.../core/network/NetworkResult.kt`
```kotlin
package com.company.myapp.core.network

import retrofit2.HttpException
import java.io.IOException

sealed class NetworkResult<out T> {
    data class Success<T>(val data: T) : NetworkResult<T>()
    data class Error(val code: Int, val message: String?) : NetworkResult<Nothing>()
    data object Loading : NetworkResult<Nothing>()
}

suspend fun <T> safeApiCall(call: suspend () -> T): NetworkResult<T> = try {
    NetworkResult.Success(call())
} catch (e: HttpException) {
    NetworkResult.Error(e.code(), e.message())
} catch (e: IOException) {
    NetworkResult.Error(-1, e.localizedMessage)
}
```

### Domain Layer — Repository interface

```kotlin
// app/src/main/java/.../domain/repository/HomeRepository.kt
package com.company.myapp.domain.repository

interface HomeRepository {
    suspend fun getWelcomeMessage(): Result<String>
}
```

### Domain Layer — UseCase

```kotlin
// app/src/main/java/.../domain/usecase/GetWelcomeMessageUseCase.kt
package com.company.myapp.domain.usecase

import com.company.myapp.domain.repository.HomeRepository
import javax.inject.Inject

class GetWelcomeMessageUseCase @Inject constructor(
    private val repository: HomeRepository
) {
    suspend operator fun invoke(): Result<String> = repository.getWelcomeMessage()
}
```

### Data Layer — Repository implementation

```kotlin
// app/src/main/java/.../data/repository/HomeRepositoryImpl.kt
package com.company.myapp.data.repository

import com.company.myapp.domain.repository.HomeRepository
import javax.inject.Inject

class HomeRepositoryImpl @Inject constructor() : HomeRepository {
    override suspend fun getWelcomeMessage(): Result<String> =
        Result.success("Welcome to MyApp") // Replace with real API call
}
```

### DI — Repository binding

```kotlin
// app/src/main/java/.../di/RepositoryModule.kt
package com.company.myapp.di

import com.company.myapp.data.repository.HomeRepositoryImpl
import com.company.myapp.domain.repository.HomeRepository
import dagger.Binds
import dagger.Module
import dagger.hilt.InstallIn
import dagger.hilt.components.SingletonComponent
import javax.inject.Singleton

@Module
@InstallIn(SingletonComponent::class)
abstract class RepositoryModule {
    @Binds @Singleton
    abstract fun bindHomeRepository(impl: HomeRepositoryImpl): HomeRepository
}
```

### Updated HomeViewModel — injects UseCase

```kotlin
// app/src/main/java/.../presentation/home/HomeViewModel.kt
package com.company.myapp.presentation.home

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.company.myapp.domain.usecase.GetWelcomeMessageUseCase
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import javax.inject.Inject

sealed interface HomeUiState {
    data object Loading : HomeUiState
    data class Loaded(val message: String) : HomeUiState
    data class Error(val message: String) : HomeUiState
}

@HiltViewModel
class HomeViewModel @Inject constructor(
    private val getWelcomeMessage: GetWelcomeMessageUseCase
) : ViewModel() {
    private val _state = MutableStateFlow<HomeUiState>(HomeUiState.Loading)
    val state: StateFlow<HomeUiState> = _state.asStateFlow()

    init { load() }

    private fun load() {
        viewModelScope.launch {
            getWelcomeMessage()
                .onSuccess { _state.value = HomeUiState.Loaded(it) }
                .onFailure { _state.value = HomeUiState.Error(it.message.orEmpty()) }
        }
    }
}
```

### Updated HomeScreen — renders UiState

```kotlin
// app/src/main/java/.../presentation/home/HomeScreen.kt
package com.company.myapp.presentation.home

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle

@Composable
fun HomeScreen(viewModel: HomeViewModel = hiltViewModel()) {
    val state by viewModel.state.collectAsStateWithLifecycle()

    Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        when (val s = state) {
            HomeUiState.Loading -> CircularProgressIndicator()
            is HomeUiState.Loaded -> Text(s.message)
            is HomeUiState.Error -> Text("Error: ${s.message}")
        }
    }
}
```

### `app/src/main/java/.../di/AppModule.kt`
```kotlin
package com.company.myapp.di

import dagger.Module
import dagger.hilt.InstallIn
import dagger.hilt.components.SingletonComponent

@Module
@InstallIn(SingletonComponent::class)
object AppModule

### HomeViewModel Unit Test

```kotlin
// app/src/test/java/.../presentation/home/HomeViewModelTest.kt
package com.company.myapp.presentation.home

import io.mockk.coEvery
import io.mockk.mockk
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Test
import com.company.myapp.domain.usecase.GetWelcomeMessageUseCase

@OptIn(ExperimentalCoroutinesApi::class)
class HomeViewModelTest {
    private val testDispatcher = StandardTestDispatcher()
    private val useCase: GetWelcomeMessageUseCase = mockk()

    @Before fun setUp() { Dispatchers.setMain(testDispatcher) }
    @After fun tearDown() { Dispatchers.resetMain() }

    @Test
    fun `load success sets Loaded state`() = runTest {
        coEvery { useCase() } returns Result.success("Hello")
        val viewModel = HomeViewModel(useCase)
        testDispatcher.scheduler.advanceUntilIdle()
        assertEquals(HomeUiState.Loaded("Hello"), viewModel.state.value)
    }

    @Test
    fun `load failure sets Error state`() = runTest {
        coEvery { useCase() } returns Result.failure(Exception("Network error"))
        val viewModel = HomeViewModel(useCase)
        testDispatcher.scheduler.advanceUntilIdle()
        assertEquals(HomeUiState.Error("Network error"), viewModel.state.value)
    }
}
```

### Test placeholder
```kotlin
// app/src/test/java/.../ExampleUnitTest.kt
package com.company.myapp

import org.junit.Test
import org.junit.Assert.*

class ExampleUnitTest {
    @Test
    fun addition_isCorrect() {
        assertEquals(4, 2 + 2)
    }
}
```

---

## STEP 9 — GIT SETUP

```bash
cd "$PROJECT_DIR"
cat > .gitignore << 'EOF'
*.iml
.gradle
/local.properties
/.idea
.DS_Store
/build
/captures
.externalNativeBuild
.cxx
*.jks
google-services.json
EOF

git init
git add .
git commit -m "Initial Android project scaffold"
```

---

## STEP 10 — VERIFY IT BUILDS

```bash
cd "$PROJECT_DIR"
./gradlew assembleDebug --no-daemon 2>&1 | tail -10
```

Expected output contains: `BUILD SUCCESSFUL`

If build fails, show the full error and fix before reporting success.

---

## SUMMARY

Report to user:
- `./gradlew assembleDebug` output (SUCCESSFUL or FAILED)
- Full project path
- Files created (grouped by folder)
- How to open: File → Open → select `$PROJECT_DIR` in Android Studio
- Manual steps in Android Studio:
  - Wait for Gradle sync to complete
  - Set up signing config for release builds
  - Add `google-services.json` if Firebase is used
  - Run on emulator: Shift+F10
