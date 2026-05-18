---
name: dependency-management
description: Safe dependency updates for iOS (SPM/CocoaPods) and Android (Gradle/version catalog).
             Covers vulnerability scanning, breaking change assessment, update strategy, and
             how to handle major version bumps safely.
---

# Dependency Management

## The Rule

**Update dependencies one at a time. Read the changelog before bumping a major version. Never update everything at once.**

---

## Update Strategy

| Version change | Risk | Process |
|----------------|------|---------|
| Patch: `1.2.3 → 1.2.4` | Low | Update + run tests |
| Minor: `1.2.x → 1.3.0` | Medium | Read changelog + update + run tests |
| Major: `1.x → 2.0` | High | Read migration guide + branch + full test suite |

**Rule: one dependency per PR for major bumps.**

---

## iOS — Swift Package Manager

### Check for outdated packages

Xcode → File → Packages → Update to Latest Package Versions

Or programmatically:
```bash
# List all resolved versions
cat .build/checkouts/*/Package.swift 2>/dev/null | grep "name:" | head -20

# SPM has no built-in outdated check — use swift-outdated
# brew install nicklockwood/SwiftFormat/swift-outdated (if available)
# Otherwise: compare Package.resolved against current releases manually
```

### Check Package.resolved for pinned versions

```bash
cat Package.resolved | python3 -m json.tool | grep -A2 '"identity"'
```

### Vulnerability scanning

```bash
# Use GitHub Dependabot (enable in repo settings) — free for public repos
# Or: audit with osv-scanner
brew install osv-scanner
osv-scanner --lockfile Package.resolved
```

### Safe update workflow

```bash
# 1. Branch
git checkout -b chore/update-firebase-sdk

# 2. Update single package in Xcode:
#    File → Packages → Update to Latest (or set specific version in Package.swift)

# 3. Run tests
xcodebuild test -scheme AppTests -destination 'platform=iOS Simulator,name=iPhone 16'

# 4. Check for deprecation warnings
xcodebuild build 2>&1 | grep "warning:" | grep -v "Build/"

# 5. Commit with what changed
git commit -m "chore(deps): update Firebase SDK from 10.20.0 to 11.2.0"
```

### Major version migration pattern

1. Find the official migration guide (usually in the release notes)
2. Check if any APIs you use are removed/renamed
3. Search your codebase for usage: `grep -rn "OldAPIName" . --include="*.swift"`
4. Update, fix compilation errors, run tests
5. Never guess what changed — read the changelog

---

## Android — Gradle Version Catalog

### Current dependency versions

```bash
# Show what's declared
cat gradle/libs.versions.toml

# Check for outdated — use Gradle Versions Plugin
./gradlew dependencyUpdates -Drevision=release
```

### Add Versions Plugin (if not present)

```kotlin
// build.gradle.kts (root)
plugins {
    id("com.github.ben-manes.versions") version "0.51.0"
}
```

Output shows:
```
The following dependencies have later release versions:
 - com.squareup.retrofit2:retrofit [2.9.0 -> 2.11.0]
 - androidx.lifecycle:lifecycle-runtime-ktx [2.7.0 -> 2.8.3]
```

### Vulnerability scanning

```bash
# OWASP Dependency Check
./gradlew dependencyCheckAnalyze
# Report at build/reports/dependency-check-report.html

# Or: enable GitHub Dependabot alerts on the repository
```

### Safe update workflow

```toml
# gradle/libs.versions.toml — change version here, nowhere else
[versions]
retrofit = "2.11.0"   # was 2.9.0

[libraries]
retrofit = { group = "com.squareup.retrofit2", name = "retrofit", version.ref = "retrofit" }
```

```bash
# Run after every update
./gradlew testDebugUnitTest
./gradlew lintDebug
./gradlew assembleDebug
```

### Handling breaking changes

```bash
# Find all usages of the changed API
grep -rn "RetrofitOldClass\|oldMethod" . --include="*.kt"

# Check if change is in a Hilt module (injection signatures may change)
grep -rn "@Provides\|@Binds" . --include="*.kt" | grep -i "retrofit\|okhttp"
```

---

## Dependency Audit Rules

### What to update regularly (monthly)

- Security-related dependencies: SSL/TLS, auth, crypto libraries
- Firebase / Google Play Services (Google pushes breaking changes infrequently but they happen)
- Networking: OkHttp, Retrofit / URLSession wrappers

### What to update carefully (quarterly or with migration)

- AndroidX / SwiftUI runtime — major versions require testing all screens
- Navigation library — route changes affect entire app
- DI framework (Hilt / manual DI) — injection signatures may change everywhere

### What to NOT update blindly

- Any dependency you've patched yourself (check git log for local changes)
- Any dependency with an existing workaround in your code (search for `// TODO` or `// HACK` near import)

---

## Version Pinning Policy

| Dependency | Pin Strategy |
|-----------|-------------|
| Security-critical (SSL, crypto) | Always use latest patch |
| Core architecture (Hilt, Compose, SwiftUI) | Pin minor version, update quarterly |
| Third-party SDKs (analytics, payments) | Pin exact version, update intentionally |
| Dev tools (linters, formatters) | Pin exact version, update rarely |

---

## Checklist — before merging any dependency update

- [ ] Changed only one dependency (or a tightly coupled set, e.g., Firebase BOM)
- [ ] Changelog / release notes reviewed — understand what changed
- [ ] Migration guide followed for major versions
- [ ] `grep` for removed/changed APIs in your codebase — all fixed
- [ ] Unit tests pass
- [ ] Build succeeds with 0 new warnings
- [ ] Vulnerability scan shows no new critical/high CVEs introduced
- [ ] PR title follows Conventional Commits: `chore(deps): update X from A to B`
