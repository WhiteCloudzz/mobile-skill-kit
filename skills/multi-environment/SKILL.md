---
name: multi-environment
description: Environment configuration for iOS and Android apps. Covers Dev/Staging/Prod setup,
             environment-specific API URLs, secrets management, build variants, and CI/CD integration.
             Prevents secrets from entering source control.
---

# Multi-Environment Configuration

## The Rule

**No hardcoded URLs. No secrets in source control. Every value that changes between environments lives in a config file that is never committed.**

---

## Environment Model

| Environment | Purpose | Backend | Analytics | Crash Reporting |
|-------------|---------|---------|-----------|-----------------|
| **dev** | Local development | Local / dev server | Disabled | Disabled |
| **staging** | QA / pre-prod testing | Staging server | Disabled | Enabled (staging) |
| **prod** | App Store / Play Store | Production server | Enabled | Enabled (prod) |

---

## iOS — Xcconfig Approach

### 1. Create xcconfig files (never commit secrets in these)

```
ios/
  Configurations/
    Shared.xcconfig          ← shared values (app name, bundle prefix)
    Debug.xcconfig           ← dev environment
    Staging.xcconfig         ← staging environment
    Release.xcconfig         ← production environment
  .gitignore                 ← add Secrets.xcconfig here
  Secrets.xcconfig           ← NEVER COMMIT — API keys go here
```

**Debug.xcconfig**
```
#include "Shared.xcconfig"
#include "Secrets.xcconfig"

API_BASE_URL = https://dev-api.example.com
ENVIRONMENT = debug
ANALYTICS_ENABLED = NO
```

**Staging.xcconfig**
```
#include "Shared.xcconfig"
#include "Secrets.xcconfig"

API_BASE_URL = https://staging-api.example.com
ENVIRONMENT = staging
ANALYTICS_ENABLED = NO
```

**Release.xcconfig**
```
#include "Shared.xcconfig"
#include "Secrets.xcconfig"

API_BASE_URL = https://api.example.com
ENVIRONMENT = production
ANALYTICS_ENABLED = YES
```

### 2. Link xcconfig to Xcode targets

In Xcode → Project → Info → Configurations:
- Debug → `Debug.xcconfig`
- Staging (new config) → `Staging.xcconfig`
- Release → `Release.xcconfig`

### 3. Expose values via Info.plist

In `Info.plist`, add:
```xml
<key>API_BASE_URL</key>
<string>$(API_BASE_URL)</string>
<key>ENVIRONMENT</key>
<string>$(ENVIRONMENT)</string>
<key>ANALYTICS_ENABLED</key>
<string>$(ANALYTICS_ENABLED)</string>
```

### 4. AppConfiguration.swift — type-safe access

```swift
// Core/Config/AppConfiguration.swift
enum Environment: String {
    case debug, staging, production
}

struct AppConfiguration {
    static let shared = AppConfiguration()

    let apiBaseURL: URL
    let environment: Environment
    let analyticsEnabled: Bool

    private init() {
        let info = Bundle.main.infoDictionary!
        let rawURL = info["API_BASE_URL"] as! String
        let rawEnv = info["ENVIRONMENT"] as! String
        let rawAnalytics = info["ANALYTICS_ENABLED"] as! String

        apiBaseURL = URL(string: rawURL)!
        environment = Environment(rawValue: rawEnv) ?? .debug
        analyticsEnabled = rawAnalytics == "YES"
    }

    var isDebug: Bool { environment == .debug }
}
```

### 5. Secrets template — commit this, not the real one

Create `Secrets.xcconfig.template`:
```
// Copy to Secrets.xcconfig and fill in values — never commit Secrets.xcconfig
FIREBASE_API_KEY = YOUR_FIREBASE_KEY_HERE
MAPS_API_KEY = YOUR_MAPS_KEY_HERE
```

Add to `.gitignore`:
```
Secrets.xcconfig
```

---

## Android — Build Flavors + local.properties Approach

### 1. Define build flavors in app/build.gradle.kts

```kotlin
android {
    flavorDimensions += "environment"

    productFlavors {
        create("dev") {
            dimension = "environment"
            applicationIdSuffix = ".dev"
            versionNameSuffix = "-dev"
            buildConfigField("String", "API_BASE_URL", "\"https://dev-api.example.com\"")
            buildConfigField("Boolean", "ANALYTICS_ENABLED", "false")
            buildConfigField("String", "ENVIRONMENT", "\"dev\"")
        }
        create("staging") {
            dimension = "environment"
            applicationIdSuffix = ".staging"
            versionNameSuffix = "-staging"
            buildConfigField("String", "API_BASE_URL", "\"https://staging-api.example.com\"")
            buildConfigField("Boolean", "ANALYTICS_ENABLED", "false")
            buildConfigField("String", "ENVIRONMENT", "\"staging\"")
        }
        create("prod") {
            dimension = "environment"
            buildConfigField("String", "API_BASE_URL", "\"https://api.example.com\"")
            buildConfigField("Boolean", "ANALYTICS_ENABLED", "true")
            buildConfigField("String", "ENVIRONMENT", "\"prod\"")
        }
    }
}
```

### 2. Secrets via local.properties (never commit)

**local.properties** (already in .gitignore):
```
FIREBASE_API_KEY=your_key_here
MAPS_API_KEY=your_maps_key_here
```

**app/build.gradle.kts** — read and inject:
```kotlin
import java.util.Properties

val localProps = Properties().apply {
    val f = rootProject.file("local.properties")
    if (f.exists()) load(f.inputStream())
}

android {
    defaultConfig {
        buildConfigField("String", "FIREBASE_API_KEY",
            "\"${localProps["FIREBASE_API_KEY"] ?: ""}\"")
    }
}
```

**Enable BuildConfig generation:**
```kotlin
android {
    buildFeatures { buildConfig = true }
}
```

### 3. AppConfig.kt — type-safe access

```kotlin
// core/config/AppConfig.kt
object AppConfig {
    val apiBaseUrl: String = BuildConfig.API_BASE_URL
    val analyticsEnabled: Boolean = BuildConfig.ANALYTICS_ENABLED
    val environment: String = BuildConfig.ENVIRONMENT

    val isDebug: Boolean get() = environment == "dev"
}
```

### 4. Hilt module for environment-aware dependencies

```kotlin
@Module
@InstallIn(SingletonComponent::class)
object NetworkModule {
    @Provides @Singleton
    fun provideOkHttpClient(): OkHttpClient =
        OkHttpClient.Builder()
            .apply {
                if (AppConfig.isDebug) addInterceptor(HttpLoggingInterceptor().apply {
                    level = HttpLoggingInterceptor.Level.BODY
                })
            }
            .build()

    @Provides @Singleton
    fun provideRetrofit(client: OkHttpClient): Retrofit =
        Retrofit.Builder()
            .baseUrl(AppConfig.apiBaseUrl)
            .client(client)
            .addConverterFactory(GsonConverterFactory.create())
            .build()
}
```

---

## CI/CD Integration

### GitHub Actions — inject secrets as env vars

```yaml
# .github/workflows/staging-build.yml
- name: Create Secrets.xcconfig (iOS)
  run: |
    echo "FIREBASE_API_KEY=${{ secrets.FIREBASE_API_KEY }}" >> ios/Secrets.xcconfig
    echo "MAPS_API_KEY=${{ secrets.MAPS_API_KEY }}" >> ios/Secrets.xcconfig

- name: Create local.properties (Android)
  run: |
    echo "FIREBASE_API_KEY=${{ secrets.FIREBASE_API_KEY }}" >> android/local.properties
    echo "MAPS_API_KEY=${{ secrets.MAPS_API_KEY }}" >> android/local.properties
```

---

## Checklist — before shipping any environment config

- [ ] `Secrets.xcconfig` / `local.properties` in `.gitignore`
- [ ] Template file committed (`Secrets.xcconfig.template`)
- [ ] CI injects secrets from vault/secrets manager — not hardcoded in YAML
- [ ] `AppConfiguration` / `AppConfig` accessed only via its typed API — no `Bundle.main` raw reads elsewhere
- [ ] Analytics, logging, and verbose network disabled in prod config
- [ ] Bundle ID / applicationId includes suffix for dev+staging (prevents overwriting prod on device)
- [ ] `grep -r "api.example.com" .` returns 0 results outside config files

---

## Anti-Patterns

| Anti-Pattern | Fix |
|---|---|
| `let url = "https://api.example.com"` hardcoded | Use `AppConfiguration.shared.apiBaseURL` |
| API key in `Info.plist` committed | Move to `Secrets.xcconfig` (gitignored) |
| `#if DEBUG` scattered everywhere | Centralize in `AppConfiguration.isDebug` |
| Different bundle IDs managed manually | Let xcconfig / flavor suffixes do it |
| Secrets in GitHub Actions YAML | Use GitHub Secrets + injection step |
