---
name: android-cicd
description: Set up and manage Android CI/CD pipeline. GitHub Actions workflow,
             Fastlane lane definitions, Play Store distribution (internal/alpha/production),
             keystore management, running tests, code quality, Firebase App Distribution.
             Use when setting up a pipeline, adding new lanes, or troubleshooting deployment.
argument-hint: "[what to do: test pipeline, Play Store deploy, keystore, etc.]"
---

# Android CI/CD Reference

## CORE PRINCIPLES

1. **Secrets never go in the repository** — keystore, API key, service account stay in GitHub Secrets
2. **Never commit keystore to version control** — add to .gitignore
3. **Tests run on every PR** — tests must pass before merge
4. **Internal track → Alpha → Production** — sequential deployment
5. **Firebase App Distribution** — staging build for QA

---

## FASTLANE SETUP

```ruby
# Fastlane installation
gem install fastlane

# In project root directory
fastlane init

# Fastfile location: fastlane/Fastfile
# Appfile location:  fastlane/Appfile
```

---

## APPFILE

```ruby
# fastlane/Appfile
json_key_file("fastlane/service-account.json")  # Play Store API key
package_name("com.nurever.app")
```

---

## FASTFILE

```ruby
# fastlane/Fastfile
default_platform(:android)

platform :android do

  # ── Test ──────────────────────────────────────────────────────────────────
  desc "Run unit tests"
  lane :test do
    gradle(task: "test", build_type: "Debug")
  end

  desc "Lint check"
  lane :lint do
    gradle(task: "lint", build_type: "Debug")
  end

  # ── Build ─────────────────────────────────────────────────────────────────
  desc "Build debug APK"
  lane :build_debug do
    gradle(task: "assemble", build_type: "Debug")
  end

  desc "Build release AAB (for Play Store)"
  lane :build_release do
    gradle(
      task: "bundle",
      build_type: "Release",
      properties: {
        "android.injected.signing.store.file"     => ENV["KEYSTORE_PATH"],
        "android.injected.signing.store.password" => ENV["KEYSTORE_PASSWORD"],
        "android.injected.signing.key.alias"      => ENV["KEY_ALIAS"],
        "android.injected.signing.key.password"   => ENV["KEY_PASSWORD"]
      }
    )
  end

  # ── Firebase App Distribution ──────────────────────────────────────────────
  desc "Send to QA via Firebase App Distribution"
  lane :distribute_firebase do
    build_debug
    firebase_app_distribution(
      app: "1:123456789:android:abcdef",
      groups: "qa-team",
      release_notes: last_git_commit[:message],
      firebase_cli_token: ENV["FIREBASE_TOKEN"]
    )
  end

  # ── Play Store ────────────────────────────────────────────────────────────
  desc "Upload to internal test track"
  lane :deploy_internal do
    build_release
    upload_to_play_store(
      track: "internal",
      aab: "app/build/outputs/bundle/release/app-release.aab",
      skip_upload_screenshots: true,
      skip_upload_images: true
    )
  end

  desc "Promote to alpha track"
  lane :deploy_alpha do
    upload_to_play_store(
      track: "internal",
      track_promote_to: "alpha"
    )
  end

  desc "Deploy to production"
  lane :deploy_production do
    upload_to_play_store(
      track: "alpha",
      track_promote_to: "production",
      rollout: "0.1"  # 10% staged rollout
    )
  end

  # ── Full CI pipeline ───────────────────────────────────────────────────────
  desc "CI — test + lint + internal deploy"
  lane :ci do
    lint
    test
    deploy_internal
  end

  # ── Error notification ────────────────────────────────────────────────────
  error do |lane, exception|
    # Notify via Slack or email
    puts "Lane #{lane} failed: #{exception.message}"
  end
end
```

---

## KEYSTORE MANAGEMENT

```bash
# Generate keystore
keytool -genkey -v -keystore nurever.keystore \
  -alias nurever \
  -keyalg RSA \
  -keysize 2048 \
  -validity 10000

# Add to .gitignore
echo "*.keystore" >> .gitignore
echo "fastlane/service-account.json" >> .gitignore
echo "fastlane/.env" >> .gitignore

# SHA256 fingerprint — for Play App Signing
keytool -list -v -keystore nurever.keystore -alias nurever | grep SHA256
```

---

## GITHUB ACTIONS

### PR Workflow

```yaml
# .github/workflows/pr-check.yml
name: PR Check

on:
  pull_request:
    branches: [main, develop]

jobs:
  test:
    name: Lint & Test
    runs-on: ubuntu-latest
    timeout-minutes: 30

    steps:
      - uses: actions/checkout@v4

      - name: Set up JDK 17
        uses: actions/setup-java@v4
        with:
          java-version: '17'
          distribution: 'temurin'
          cache: gradle

      - name: Grant execute permission for gradlew
        run: chmod +x gradlew

      - name: Run lint
        run: ./gradlew lint

      - name: Run unit tests
        run: ./gradlew test

      - name: Upload lint report
        if: failure()
        uses: actions/upload-artifact@v4
        with:
          name: lint-report
          path: app/build/reports/lint-results-debug.html

      - name: Upload test report
        if: failure()
        uses: actions/upload-artifact@v4
        with:
          name: test-report
          path: app/build/reports/tests/testDebugUnitTest/
```

### Deploy Workflow

```yaml
# .github/workflows/deploy.yml
name: Deploy to Play Store

on:
  push:
    branches: [main]
    tags: ['v*']

jobs:
  deploy:
    name: Deploy Internal
    runs-on: ubuntu-latest
    timeout-minutes: 45

    steps:
      - uses: actions/checkout@v4

      - name: Set up JDK 17
        uses: actions/setup-java@v4
        with:
          java-version: '17'
          distribution: 'temurin'
          cache: gradle

      - name: Set up Ruby
        uses: ruby/setup-ruby@v1
        with:
          ruby-version: '3.2'
          bundler-cache: true

      - name: Decode Keystore
        run: |
          echo "${{ secrets.KEYSTORE_BASE64 }}" | base64 -d > ${{ runner.temp }}/nurever.keystore

      - name: Decode Service Account
        run: |
          echo "${{ secrets.PLAY_SERVICE_ACCOUNT_JSON }}" > fastlane/service-account.json

      - name: Run tests
        run: ./gradlew test

      - name: Deploy to Internal Track
        env:
          KEYSTORE_PATH:     ${{ runner.temp }}/nurever.keystore
          KEYSTORE_PASSWORD: ${{ secrets.KEYSTORE_PASSWORD }}
          KEY_ALIAS:         ${{ secrets.KEY_ALIAS }}
          KEY_PASSWORD:      ${{ secrets.KEY_PASSWORD }}
        run: bundle exec fastlane deploy_internal

      - name: Clean up secrets
        if: always()
        run: |
          rm -f ${{ runner.temp }}/nurever.keystore
          rm -f fastlane/service-account.json
```

### Firebase Distribution (Staging)

```yaml
# .github/workflows/staging.yml
name: Staging Distribution

on:
  push:
    branches: [develop]

jobs:
  distribute:
    runs-on: ubuntu-latest

    steps:
      - uses: actions/checkout@v4

      - name: Set up JDK 17
        uses: actions/setup-java@v4
        with:
          java-version: '17'
          distribution: 'temurin'
          cache: gradle

      - name: Set up Ruby
        uses: ruby/setup-ruby@v1
        with:
          ruby-version: '3.2'
          bundler-cache: true

      - name: Distribute to Firebase
        env:
          FIREBASE_TOKEN: ${{ secrets.FIREBASE_CLI_TOKEN }}
        run: bundle exec fastlane distribute_firebase
```

---

## GITHUB SECRETS SETUP

Repository → Settings → Secrets and variables → Actions:

```
KEYSTORE_BASE64       — base64-encoded keystore file
KEYSTORE_PASSWORD     — keystore password
KEY_ALIAS             — nurever
KEY_PASSWORD          — key password
PLAY_SERVICE_ACCOUNT_JSON — Play Store API service account JSON (base64)
FIREBASE_CLI_TOKEN    — token obtained with firebase login:ci
```

Converting keystore to base64:
```bash
base64 -i nurever.keystore | pbcopy  # macOS — copies to clipboard
```

---

## BUILD VARIANTS

```kotlin
// build.gradle.kts (app)
android {
    buildTypes {
        debug {
            applicationIdSuffix = ".debug"
            versionNameSuffix   = "-debug"
            isDebuggable        = true
        }
        release {
            isMinifyEnabled    = true
            isShrinkResources  = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }

    flavorDimensions += "env"
    productFlavors {
        create("staging") {
            dimension = "env"
            applicationIdSuffix = ".staging"
            buildConfigField("String", "BASE_URL", "\"https://staging-api.nurever.app\"")
        }
        create("production") {
            dimension = "env"
            buildConfigField("String", "BASE_URL", "\"https://api.nurever.app\"")
        }
    }
}
```

---

## VERSION MANAGEMENT

```kotlin
// build.gradle.kts (app)
android {
    defaultConfig {
        versionCode = System.getenv("BUILD_NUMBER")?.toInt() ?: 1
        versionName = "1.0.0"
    }
}
```

BUILD_NUMBER in GitHub Actions:
```yaml
env:
  BUILD_NUMBER: ${{ github.run_number }}
```

---

## PROGUARD

```
# proguard-rules.pro

# Retrofit
-keepattributes Signature, InnerClasses, EnclosingMethod
-keepattributes RuntimeVisibleAnnotations, RuntimeVisibleParameterAnnotations
-keepclassmembers,allowshrinking,allowobfuscation interface * {
    @retrofit2.http.* <methods>;
}

# Gson
-keepattributes *Annotation*
-dontwarn sun.misc.**
-keep class com.google.gson.** { *; }
-keep class * implements com.google.gson.TypeAdapterFactory
-keep class * implements com.google.gson.JsonSerializer
-keep class * implements com.google.gson.JsonDeserializer

# Data classes (API response models)
-keep class com.nurever.app.data.model.** { *; }

# Firebase
-keep class com.google.firebase.** { *; }
-keep class com.google.android.gms.** { *; }

# Hilt
-keep class dagger.hilt.** { *; }
-keepclasseswithmembernames class * {
    @dagger.hilt.* <methods>;
}
```

---

## ANTI-PATTERN LIST

```yaml
# ❌ Committing keystore or secret to the repo
git add nurever.keystore  # ❌ — add to gitignore
# → store in GitHub Secrets, resolve in CI

# ❌ Leaving isMinifyEnabled=false in release
isMinifyEnabled = false  # ❌ — large APK, no obfuscation
# → set true for release, configure proguard-rules.pro correctly

# ❌ Deploy to production on every commit
# → main → internal → alpha → production (manual or staged)

# ❌ Managing versionCode manually
versionCode = 123  # ❌ — causes conflicts
# → github.run_number or auto-incrementing system

# ❌ Skipping tests in CI
run: ./gradlew bundle  # ❌ without tests
# → order: test → lint → bundle → deploy

# ❌ Hard-coding service account in Appfile
json_key_file("/Users/me/Downloads/service-account.json")  # ❌
# → ENV["PLAY_SERVICE_ACCOUNT"] or inject in CI
```

---

## TASK

$ARGUMENTS
