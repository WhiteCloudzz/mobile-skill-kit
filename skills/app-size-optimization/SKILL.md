---
name: app-size-optimization
description: App binary size reduction for iOS (asset compression, dead code stripping, bitcode)
             and Android (R8/ProGuard, App Bundle, resource shrinking). Includes audit workflow,
             measurement commands, and common quick wins.
---

# App Size Optimization

## The Rule

**Measure before and after every change. App size directly affects install conversion rate — 1MB increase = ~1% install drop on slow networks.**

---

## Size Targets

| Platform | Install Size Target | Download Size Target |
|----------|--------------------|--------------------|
| iOS | < 50MB (avoid 4G download warning) | < 20MB for universal |
| Android | < 20MB APK / < 30MB AAB download | < 10MB for base APk |

---

## iOS — Size Audit

### Measure current size

```bash
# Build an IPA and check size
xcodebuild archive \
  -scheme App \
  -configuration Release \
  -archivePath build/App.xcarchive

# App Store size estimate (after App Thinning)
# Upload to TestFlight → Activity → Build → "App Store File Sizes"
# or use Apple's Sizing Report via altool
```

### Analyze with App Size Report

Xcode → Product → Archive → Distribute App → Development (for local analysis)
Then: right-click archive → Show in Finder → Show Package Contents

```bash
# Find largest files in the app bundle
find App.xcarchive -type f -exec du -sh {} \; | sort -rh | head -20
```

### Quick wins — iOS

#### 1. Strip unused images

```bash
# Find all image names referenced in code
grep -rn "Image(\"\|UIImage(named:" . --include="*.swift" | \
  grep -oE '"[^"]*"' | sort -u > referenced_images.txt

# List all images in asset catalog
find . -name "*.xcassets" -exec find {} -name "*.imageset" \; | \
  sed 's|.*/||;s|\.imageset||' | sort > asset_images.txt

# Compare — images in assets but not in code
comm -23 asset_images.txt referenced_images.txt
```

#### 2. Compress images

```bash
# PNG optimization
brew install pngcrush
find . -name "*.png" -exec pngcrush -ow {} \;

# JPEG compression (use Preview.app or imageoptim)
# Or convert to WebP where supported (iOS 14+)
```

#### 3. Remove unused code with Xcode

Build Settings → `Dead Code Stripping` = YES (should already be on for Release)
Build Settings → `Strip Swift Symbols` = YES

```bash
# Find potentially unused Swift files (not foolproof but useful)
find . -name "*.swift" | while read f; do
  basename=$(basename "$f" .swift)
  count=$(grep -rn "$basename" . --include="*.swift" | wc -l)
  if [ "$count" -le 1 ]; then echo "$f ($count references)"; fi
done
```

#### 4. On-Demand Resources (for content-heavy apps)

Move large assets (intro videos, level packs, tutorial content) to ODR:
```swift
// Tag assets in Xcode → use NSBundleResourceRequest
let request = NSBundleResourceRequest(tags: ["tutorial-level-1"])
request.beginAccessingResources { error in
    // access resources after download
}
```

#### 5. Asset catalog optimization

- Remove @1x variants (modern devices use @2x/@3x only)
- Use PDF vectors for icons (single asset vs 3 PNGs)
- Enable "Preserve Vector Data" only for icons that scale dynamically

---

## Android — Size Audit

### Measure current size

```bash
# Build release AAB
./gradlew :app:bundleProdRelease

# Analyze with bundletool
brew install bundletool

bundletool build-apks \
  --bundle=app/build/outputs/bundle/prodRelease/app-prod-release.aab \
  --output=app.apks \
  --mode=universal

# Measure the universal APK size
unzip -p app.apks universal.apk | wc -c | awk '{print $1/1048576 " MB"}'
```

### Analyze with Android Studio

Build → Analyze APK → select the .aab or .apk file

Shows breakdown by:
- classes.dex (code)
- res/ (layouts, drawables)
- assets/
- lib/ (native .so files)

### Enable R8 (full mode for maximum shrinking)

```kotlin
// app/build.gradle.kts
android {
    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }
}

// gradle.properties — enable R8 full mode
android.enableR8.fullMode=true
```

### Quick wins — Android

#### 1. Remove unused resources

```bash
# Run resource shrinker (enabled with isShrinkResources = true above)
# After build, check:
grep "Removed unused resources" build/outputs/mapping/*/resources.txt
```

#### 2. Compress and convert images

```bash
# Convert PNG to WebP (Android 4.0+ supported)
# Android Studio: right-click drawable → Convert to WebP

# Or via command line
brew install cwebp
find app/src/main/res -name "*.png" -not -name "*.9.png" | \
  while read f; do cwebp -q 85 "$f" -o "${f%.png}.webp"; done
```

#### 3. Split APKs by ABI (native libraries)

```kotlin
android {
    splits {
        abi {
            isEnable = true
            reset()
            include("armeabi-v7a", "arm64-v8a", "x86_64")
            isUniversalApk = false
        }
    }
}
```

#### 4. Dynamic Feature Modules

Move rarely-used features to dynamic delivery:
```kotlin
// Split large features into :feature-onboarding, :feature-settings modules
// Users download on demand, not at install
```

#### 5. Unused dependency check

```bash
# Check if dependency is actually used
./gradlew :app:dependencies --configuration releaseRuntimeClasspath | \
  grep -i "firebase\|maps\|ads" | head -20

# Remove anything not needed in production:
// Remove from build.gradle.kts if not called anywhere in prod code
```

#### 6. ProGuard rules for third-party libs

```pro
# proguard-rules.pro
# Keep Retrofit models
-keepclassmembers class * {
    @com.google.gson.annotations.SerializedName <fields>;
}

# Keep Hilt generated code
-keep class dagger.hilt.** { *; }
```

---

## Size Budget

Track size per release in `docs/size-budget.md`:

```markdown
| Version | iOS Download | iOS Install | Android AAB |
|---------|-------------|-------------|-------------|
| 1.0.0   | 15.2 MB     | 38.4 MB     | 18.1 MB     |
| 1.1.0   | 16.8 MB     | 40.1 MB     | 19.3 MB     |
```

**Alert threshold:** If any single release increases size by >5%, investigate before shipping.

---

## Checklist — before every release

- [ ] Download size measured (App Store estimate / bundletool)
- [ ] No unused image assets (grep check run)
- [ ] Images compressed (ImageOptim / WebP conversion)
- [ ] R8/minify enabled for Android release build
- [ ] `isShrinkResources = true` for Android
- [ ] Dead Code Stripping enabled for iOS Release
- [ ] Size budget table updated in docs
- [ ] If size increased >5%: root cause documented and justified
