---
name: ios-cicd
description: Set up and manage an iOS CI/CD pipeline. Fastlane lane definitions, code
             signing with match, GitHub Actions workflow, Xcode Cloud, TestFlight
             distribution, App Store submission, version management, and build automation.
             Use for CI setup, deployment automation, or code signing issues.
argument-hint: "[what to do: fastlane setup, GitHub Actions, TestFlight, App Store, etc.]"
---

# iOS CI/CD Reference

## CORE PRINCIPLES

1. **Code signing is automated — with match** — no manual certificate management
2. **Version is incremented in CI** — never changed manually in Xcode
3. **CI test on every branch** — tests must pass before merge
4. **TestFlight is automatic** — develop branch is deployed on every push
5. **App Store approved lanes are protected** — triggered only from main/master branch

---

## SECTION 1 — FASTLANE SETUP

### File Structure

```
fastlane/
  Appfile         — app ID and Apple credentials
  Fastfile        — lane definitions
  Matchfile       — code signing configuration
  Pluginfile      — plugins
.env              — secret variables (gitignore)
.env.default      — template (tracked in git)
```

### Appfile

```ruby
app_identifier "com.nurever.app"
apple_id ENV["APPLE_ID"]          # whitecloud.fatih@gmail.com
team_id ENV["APPLE_TEAM_ID"]
itc_team_id ENV["ITC_TEAM_ID"]    # App Store Connect team
```

### Matchfile

```ruby
git_url ENV["MATCH_GIT_URL"]      # certificate repo (private)
storage_mode "git"
type "appstore"                   # development, adhoc, appstore
app_identifier ["com.nurever.app"]
username ENV["APPLE_ID"]
```

---

## SECTION 2 — FASTFILE LANES

```ruby
default_platform(:ios)

platform :ios do

  # ── SETUP ────────────────────────────────────────────────────
  before_all do
    # Set up keychain in CI environment
    if ENV["CI"]
      create_keychain(
        name: "ci-keychain",
        password: ENV["KEYCHAIN_PASSWORD"],
        default_keychain: true,
        unlock: true,
        timeout: 3600
      )
    end
  end

  after_all do |lane|
    # Success notification (Slack, etc.)
    slack(message: "#{lane} succeeded ✅") if ENV["SLACK_URL"]
  end

  error do |lane, exception|
    slack(message: "#{lane} failed ❌: #{exception.message}") if ENV["SLACK_URL"]
  end

  # ── TEST ────────────────────────────────────────────────────
  lane :test do
    run_tests(
      scheme: "NureverTests",
      devices: ["iPhone 16"],
      code_coverage: true,
      output_directory: "fastlane/test_output"
    )
  end

  lane :ui_test do
    run_tests(
      scheme: "NureverUITests",
      devices: ["iPhone 16", "iPhone SE (3rd generation)"],
      parallel_testing: true
    )
  end

  # ── CODE SIGNING ────────────────────────────────────────────
  lane :certificates do |options|
    match(
      type: options[:type] || "appstore",
      readonly: ENV["CI"] ? true : false,
      keychain_name: ENV["CI"] ? "ci-keychain" : nil,
      keychain_password: ENV["CI"] ? ENV["KEYCHAIN_PASSWORD"] : nil
    )
  end

  # ── BUILD ───────────────────────────────────────────────────
  lane :build do |options|
    certificates(type: "appstore")

    increment_build_number(
      build_number: ENV["BUILD_NUMBER"] || latest_testflight_build_number + 1
    )

    build_app(
      scheme: "Nurever",
      configuration: options[:configuration] || "Release",
      export_method: "app-store",
      output_directory: "build",
      output_name: "Nurever.ipa",
      include_symbols: true,
      include_bitcode: false
    )
  end

  # ── TESTFLIGHT ──────────────────────────────────────────────
  lane :beta do
    test
    build
    upload_to_testflight(
      skip_waiting_for_build_processing: true,
      changelog: last_git_commit[:message]
    )
    clean_build_artifacts
  end

  # ── APP STORE ───────────────────────────────────────────────
  lane :release do |options|
    ensure_git_branch(branch: "main")      # main only
    ensure_git_status_clean                # no uncommitted changes

    test

    version = options[:version] || prompt(text: "Version number (e.g. 1.2.0): ")
    increment_version_number(version_number: version)
    build

    upload_to_app_store(
      submit_for_review: false,           # do not auto-submit for review
      automatic_release: false,           # release manually
      skip_metadata: false,
      skip_screenshots: true,
      force: true
    )

    # Create git tag
    add_git_tag(tag: "v#{version}")
    push_git_tags

    clean_build_artifacts
  end

  # ── VERSION ─────────────────────────────────────────────────
  lane :bump do |options|
    type = options[:type] || "patch"  # major, minor, patch
    increment_version_number(bump_type: type)
    version = get_version_number
    commit_version_bump(message: "chore: bump version to #{version}")
    push_to_git_remote
  end

end
```

---

## SECTION 3 — GITHUB ACTIONS

### Main Workflow (.github/workflows/ios.yml)

```yaml
name: iOS CI

on:
  push:
    branches: [main, develop]
  pull_request:
    branches: [main, develop]

concurrency:
  group: ${{ github.workflow }}-${{ github.ref }}
  cancel-in-progress: true  # New push on same branch → cancel old one

jobs:
  # ── TEST ─────────────────────────────────────────────────────
  test:
    name: Unit Tests
    runs-on: macos-15
    steps:
      - uses: actions/checkout@v4

      - name: Select Xcode
        run: sudo xcode-select -s /Applications/Xcode_16.app

      - name: Cache CocoaPods / SPM
        uses: actions/cache@v4
        with:
          path: |
            ~/.spm
            Pods
          key: ${{ runner.os }}-deps-${{ hashFiles('Package.resolved', 'Podfile.lock') }}

      - name: Install Dependencies
        run: |
          gem install bundler
          bundle install
          bundle exec pod install  # omit this line if using SPM

      - name: Run Tests
        run: bundle exec fastlane test

      - name: Upload Coverage
        uses: codecov/codecov-action@v4
        with:
          token: ${{ secrets.CODECOV_TOKEN }}
          files: fastlane/test_output/coverage.xml

  # ── TESTFLIGHT ───────────────────────────────────────────────
  beta:
    name: TestFlight Deploy
    runs-on: macos-15
    needs: test
    if: github.ref == 'refs/heads/develop' && github.event_name == 'push'
    environment: testflight

    steps:
      - uses: actions/checkout@v4
        with:
          fetch-depth: 0  # Git history — for build number

      - name: Setup Ruby
        uses: ruby/setup-ruby@v1
        with:
          bundler-cache: true

      - name: Setup Keychain
        run: |
          security create-keychain -p "$KEYCHAIN_PASSWORD" ci-keychain
          security default-keychain -s ci-keychain
          security unlock-keychain -p "$KEYCHAIN_PASSWORD" ci-keychain
          security set-keychain-settings -t 3600 ci-keychain
        env:
          KEYCHAIN_PASSWORD: ${{ secrets.KEYCHAIN_PASSWORD }}

      - name: Deploy to TestFlight
        run: bundle exec fastlane beta
        env:
          APPLE_ID: ${{ secrets.APPLE_ID }}
          APPLE_TEAM_ID: ${{ secrets.APPLE_TEAM_ID }}
          ITC_TEAM_ID: ${{ secrets.ITC_TEAM_ID }}
          MATCH_GIT_URL: ${{ secrets.MATCH_GIT_URL }}
          MATCH_PASSWORD: ${{ secrets.MATCH_PASSWORD }}
          KEYCHAIN_PASSWORD: ${{ secrets.KEYCHAIN_PASSWORD }}
          BUILD_NUMBER: ${{ github.run_number }}
          APP_STORE_CONNECT_API_KEY_ID: ${{ secrets.ASC_KEY_ID }}
          APP_STORE_CONNECT_ISSUER_ID: ${{ secrets.ASC_ISSUER_ID }}
          APP_STORE_CONNECT_API_KEY_CONTENT: ${{ secrets.ASC_PRIVATE_KEY }}

  # ── APP STORE ────────────────────────────────────────────────
  release:
    name: App Store Release
    runs-on: macos-15
    if: startsWith(github.ref, 'refs/tags/v')
    environment: production

    steps:
      - uses: actions/checkout@v4
      - uses: ruby/setup-ruby@v1
        with:
          bundler-cache: true

      - name: Release to App Store
        run: bundle exec fastlane release version:${{ github.ref_name }}
        env:
          # ... (same secrets as beta)
```

---

## SECTION 4 — APP STORE CONNECT API KEY

```ruby
# Authenticate with API Key — no 2FA required (mandatory for CI)
# In Fastfile
app_store_connect_api_key(
  key_id: ENV["ASC_KEY_ID"],
  issuer_id: ENV["ASC_ISSUER_ID"],
  key_content: ENV["ASC_PRIVATE_KEY"],  # .p8 content (not base64)
  in_house: false
)
```

**Getting the API Key (one time):**
```
App Store Connect → Users & Access → Integrations → App Store Connect API
→ Generate API Key (Admin or Developer role)
→ Download Key ID, Issuer ID, and .p8 file (one-time download)
```

---

## SECTION 5 — VERSION STRATEGY

```
Semantic Versioning: MAJOR.MINOR.PATCH
  MAJOR — major architectural change or large feature
  MINOR — new feature, backwards compatible
  PATCH — bug fix

Build Number: increments with each build (GitHub Actions: run_number)
  → TestFlight: each upload must have a different build number
  → App Store: same version can be submitted with a different build number

Fastlane bump lanes:
  fastlane bump type:patch   → 1.2.3 → 1.2.4
  fastlane bump type:minor   → 1.2.3 → 1.3.0
  fastlane bump type:major   → 1.2.3 → 2.0.0
```

---

## SECTION 6 — XCODE CLOUD (Alternative)

```yaml
# Xcode Cloud — configured from Xcode, no YAML required
# Advantages: Apple silicon runner, Xcode integrated, free starter plan
# Disadvantages: limited Fastlane support, less customization

# Add shell scripts to ci_scripts/ folder
# ci_pre_xcodebuild.sh — before build
# ci_post_xcodebuild.sh — after build
# ci_post_clone.sh — after clone (dependency install)

#!/bin/sh
# ci_post_clone.sh
set -e
cd $CI_WORKSPACE
gem install bundler
bundle install
bundle exec pod install
```

---

## GITHUB SECRETS SETUP

```
Repository → Settings → Secrets and variables → Actions

Required:
APPLE_ID              — whitecloud.fatih@gmail.com
APPLE_TEAM_ID         — 10-digit team ID (from developer.apple.com)
ITC_TEAM_ID           — App Store Connect team ID
MATCH_GIT_URL         — certificate repo (git@github.com:org/certs.git)
MATCH_PASSWORD        — for match encryption
KEYCHAIN_PASSWORD     — CI keychain password (random, strong)
ASC_KEY_ID            — App Store Connect API key ID
ASC_ISSUER_ID         — App Store Connect issuer ID
ASC_PRIVATE_KEY       — content of the .p8 file

Optional:
SLACK_URL             — Slack webhook for notifications
CODECOV_TOKEN         — for coverage uploads
```

---

## ANTI-PATTERN LIST

```ruby
# ❌ Manual certificate management
# Selecting "Automatically manage signing" + development team in Xcode
# → does not work in CI, use match

# ❌ Manually incrementing build number in Xcode
# → CI should read build number from BUILD_NUMBER env var

# ❌ Hardcoding secrets in Fastfile
apple_id "whitecloud.fatih@gmail.com" # ❌
# → use ENV variables

# ❌ Sending beta without tests
lane :beta do
  build        # ❌ tests unconditionally skipped
  upload_to_testflight
end
# → every beta lane must run tests first

# ❌ Pushing beta from main branch
# → develop → TestFlight, main → App Store — keep pipelines separate

# ❌ Adding p8 key to GitHub Secret without base64 encoding
# → copy content with cat AuthKey.p8, use content not file path

# ❌ Running fastlane beta locally (visible to everyone)
# → run in CI, use only the test lane locally
```

---

## TASK

$ARGUMENTS
