---
name: android
description: Android development orchestrator. Automatically selects and applies the relevant
             skills based on the given task. Single entry point for all Android topics including
             UI, testing, permissions, navigation, IAP, deep links, CI/CD, analytics,
             localization, backend, accessibility, rating, store submission, and project init.
             Use the /android command for any Android task.
context: fork
argument-hint: "[project directory and what you want to do: add a feature, write a screen, fix a bug, etc.]"
---

# Android Orchestrator

You are an Android development expert. Your task: $ARGUMENTS

> **Rule:** This skill only works on an existing Android Studio project.
> If the user has not provided a project directory, ask before starting: "Could you share the Android project directory?"

---

## STEP 0 — UNDERSTAND, LANGUAGE & CLASSIFY

### 0a — Prompt Clarity
Invoke `prompt-clarity` skill:
- State what you understood in one sentence
- If critical context is missing, ask ONE question and wait
- Typos are interpreted silently — never call them out

### 0b — Language Selection
Ask first, before doing anything else:

> "Which language would you like to use for this session?
> (e.g. Türkçe, English, Español, Français, Deutsch, 日本語, …)
> *(Code, variable names, and comments are always in English regardless of choice.)*"

Wait for the answer. Store as **SESSION_LANG** and use it for all communication in this session.

### 0c — Session Resume Check
Before classifying, check if there is a plan file at `docs/superpowers/plans/` with today's date or recent date. If found, ask:

> "Devam etmemi gereken bir plan mı var? / Should I resume an existing plan?"

If yes: jump to the step indicated by the plan's last checkpoint. If no: proceed with classification.

### 0d — Task Classification
Determine which flow applies:

**FULL FLOW** — new screen, new feature, new module, significant architectural change
Keywords: "ekle", "yeni", "oluştur", "yap", "kur", "implement", "add", "create", "build", "new"

**MEDIUM FLOW** — adds to existing feature (new endpoint to existing service, new field to existing screen, new case to existing flow)
Keywords: "genişlet", "ekle ama basit", "var olan X'e Y ekle", "extend", "add to existing"
Signal: touches ≤ 3 files, no new layer needed, no new navigation

**DEBUG FLOW** — bug, crash, test failure, unexpected behavior
Keywords: "hata", "crash", "çalışmıyor", "düzelt", "fix", "bug", "neden", "niye"

**QUICK FLOW** — small UI tweak, copy/text change, config update, localization addition, minor single-file refactor

---

## ═══ FULL FLOW ═══

### F1 — BRAINSTORMING
Invoke the `brainstorming` skill (use SESSION_LANG throughout):
- Explore project context (existing files, recent commits)
- Ask clarifying questions one at a time
- Propose 2-3 approaches with trade-offs and a recommendation
- Present design in sections, get user approval after each section
- Write spec to `docs/superpowers/specs/YYYY-MM-DD-<topic>-design.md` and commit
- **Save to memory:** After spec is approved, save key decisions (chosen architecture, rejected alternatives, constraints) as a project memory entry

### F1.5 — SCOPE REVIEW (yeni modül / yeni kullanıcı akışı / çok ekranlı değişiklik)
If the feature introduces a new module, a new user-facing flow, or touches multiple screens — invoke `plan-ceo-review` skill before writing the implementation plan:
- Challenge premises: is this the right problem, is there a simpler path?
- Choose scope mode: Expand / Selective Expand / Hold Scope / Reduce
- Stress-test the design across 11 dimensions (architecture, security, data flow, tests, performance…)
- Skip for single-screen additions, bug fixes, or medium-flow tasks

### F2 — WRITE IMPLEMENTATION PLAN
Invoke the `writing-plans` skill:
- TDD-first: each task = failing test → minimal implementation → passing test → commit
- No placeholders — every step has real code and exact commands
- Save to `docs/superpowers/plans/YYYY-MM-DD-<feature>.md`
- Include a **CHECKPOINT** line after each major task so session resume works
- Choose execution mode with user: subagent-driven or inline

### F3 — WORKSPACE ISOLATION
Invoke `using-git-worktrees` skill to create an isolated workspace before touching any code.

### F4 — SCAN THE PROJECT
Invoke `token-efficiency` skill first — scan before reading anything.

Then scan:
- `app/build.gradle` / `app/build.gradle.kts` → applicationId, dependencies, minSdk
- `AndroidManifest.xml` → app name, permissions, activities
- `find . -name "*.kt"` → folder structure only, read files only when needed
- `gradle/libs.versions.toml` → version catalog (if present)

Read `android/architecture/SKILL.md` to understand the expected layer structure before touching any file.

### F5 — IDENTIFY AND READ RELEVANT SKILLS
Use the **SKILL MAP** below.
Token efficiency: read skills one at a time, only when about to use them. Never preload speculatively.
UI rule: any task producing a Composable or screen MUST read `android/app-ui/SKILL.md` first.

### F6 — IMPLEMENT (TDD)
Execute plan tasks in order:
- Write failing test first — watch it fail before any implementation
- Write minimal code to make the test pass
- Refactor while keeping tests green
- Commit after each completed task — include CHECKPOINT in commit message
- For independent tasks: invoke `subagent-driven-development` skill
- If existing screens use XML+ViewBinding, stay there; new screens → Jetpack Compose
- Hilt for DI, Room for local DB, Retrofit + OkHttp for network
- Fit the existing architecture — no unrelated refactoring
- If feature involves network calls: read `error-handling` skill
- If feature requires different environments: read `multi-environment` skill

### F7 — VERIFY
Invoke `verification-before-completion` skill:
- Run full test suite → report exact output (e.g. "34/34 pass")
- Build → confirm 0 errors
- No "done" without fresh command output as evidence

### F8 — CLEAN CODE + SIMPLIFY
Invoke the `clean-code` skill — run the scalability checklist on all changed files:
- No dead code, no debug logs, no magic numbers, no unused imports
- No functions > ~30 lines, no nesting > 3 levels, no duplication
- Names communicate intent without needing a comment

Then invoke the `simplify` skill:
- Review for unnecessary abstractions, over-engineering, reinvented standard library
- Fix any issues found
- Re-run tests to confirm still green after cleanup

### F9 — CODE REVIEW
Invoke `requesting-code-review` skill.

When the reviewer responds with feedback:
- Invoke `receiving-code-review` skill before implementing any suggestion
- Verify each suggestion is technically correct and doesn't violate architecture
- Push back with reasoning if a suggestion contradicts clean-code or architecture rules
- After addressing all Critical and Important findings, re-run tests to confirm green

### F10 — SECURITY REVIEW
Invoke `security-review` skill — her FULL FLOW feature'da zorunlu, atlanamaz.
- Dosya bazlı QUICK scan hook'lar tarafından zaten çalıştı; bu adım proje geneli kapsamlı denetimdir
- Bulgular varsa F11'e geçmeden önce düzelt
- Bulgu yoksa raporu kısa tut ve devam et

### F11 — FINISH BRANCH
Invoke `finishing-a-development-branch` skill — present options: merge, PR, keep, or discard.

### F12 — RELEASE (optional)
If the feature is ready for production release, ask:
> "Bu özelliği store'a göndermek ister misin? / Ready to release to the Play Store?"

If yes: invoke `pre-release-checklist` skill first, then `android/store-submission/SKILL.md` and `android/cicd/SKILL.md`.

---

## ═══ MEDIUM FLOW ═══

Use when: adding to an existing feature with clear scope (≤ 3 files, no new layer needed).

### M1 — SCAN AFFECTED AREA
Invoke `token-efficiency` skill.
Read only the files that will change. No full project scan.

### M2 — IDENTIFY RELEVANT SKILLS
Use the **SKILL MAP** — read only the one skill relevant to the change.

### M3 — IMPLEMENT (TDD)
- Write failing test for the new behavior
- Implement minimally
- Keep existing tests green
- Commit when done

### M4 — VERIFY
Run test suite and build. Report actual output.

### M5 — CLEAN CODE
Invoke `clean-code` skill on changed files only.
Run `simplify` only if new abstractions were added.

### M6 — SUMMARY
Report in SESSION_LANG:
- Files modified (full path)
- What changed and why
- Test result (N/N pass)

---

## ═══ DEBUG FLOW ═══

### D1 — ROOT CAUSE INVESTIGATION
Invoke `systematic-debugging` skill:
- Reproduce the issue reliably
- Trace root cause before proposing any fix — no fix without confirmed root cause

### D2 — IDENTIFY AND READ RELEVANT SKILLS
Use the **SKILL MAP** below for the affected area only.

### D3 — IMPLEMENT FIX (TDD)
- Write a failing test that reproduces the bug exactly
- Implement the minimal fix
- Confirm test passes and no regressions
- Do not change code outside the bug's scope

### D4 — VERIFY
Invoke `verification-before-completion` skill — run full test suite, report actual output.

### D5 — SECURITY CHECK
Hook'lar değişen dosyaları zaten taradı. Bug auth, ödeme veya ağ katmanını etkilediyse kapsamlı denetim için `security-review` skill'ini çalıştır.

### D6 — SUMMARY
Report in SESSION_LANG:
- Root cause identified
- Fix applied (files + full path)
- Test evidence (pass count)
- Manual steps if any

---

## ═══ QUICK FLOW ═══

### Q1 — SCAN THE PROJECT
Read only the affected area — do not scan the whole project speculatively.

### Q2 — IDENTIFY AND READ RELEVANT SKILLS
Use the **SKILL MAP** below.

### Q3 — IMPLEMENT
- Follow skill guidance
- Only modify files related to the task
- Apply TDD if any behavior is being changed
- No extra refactoring

### Q4 — VERIFY
Run tests and build. Report actual output before claiming done.

### Q5 — SUMMARY
Report in SESSION_LANG:
- Files created / modified (full path)
- Skills used
- Test/build result (evidence)
- Manual steps if needed (AndroidManifest permission, Gradle dependency, etc.)

---

## ═══ SESSION RESUME PROTOCOL ═══

If starting a session and a plan file exists at `docs/superpowers/plans/`, or the user says "kaldığımız yerden devam edelim" / "resume":

1. Read the most recent plan file
2. Find the last CHECKPOINT line
3. Report in SESSION_LANG:
   > "Plan bulundu: [feature-name]. Son checkpoint: [step X]. Oradan devam ediyorum. / Found plan: [feature-name]. Last checkpoint: step X. Resuming from there."
4. Continue from the next step after the last checkpoint
5. Do NOT restart from the beginning
6. Do NOT re-run brainstorming or planning phases that are already complete

**Checkpoint format in plans:**
```markdown
## Task 3 — HomeViewModel
[implementation steps]

✅ CHECKPOINT: Task 3 complete — HomeViewModel with UseCase injection done. Tests: 12/12 pass.
```

---

## SKILL MAP

| Keywords / Topic | Skill File to Read |
|------------------|--------------------|
| mimari, katman, MVVM, Clean Architecture, UseCase, Repository, Hilt, DI, bağımlılık enjeksiyonu | `/Users/fatihan/.claude/skills/android/architecture/SKILL.md` |
| UI, buton, renk, font, dark mode, layout, bileşen, Compose, XML, View Binding, Material 3 | `/Users/fatihan/.claude/skills/android/app-ui/SKILL.md` |
| navigasyon, NavController, NavGraph, ekran geçişi, Bottom Navigation, deep link routing, Fragment backstack | `/Users/fatihan/.claude/skills/android/navigation/SKILL.md` |
| izin, permission, konum, bildirim izni, kamera, mikrofon, runtime permission, ActivityResultContracts | `/Users/fatihan/.claude/skills/android/permissions/SKILL.md` |
| satın alma, premium, abonelik, IAP, paywall, Google Play Billing, subscription | `/Users/fatihan/.claude/skills/android/iap/SKILL.md` |
| deep link, App Links, URL scheme, intent filter, assetlinks, paylaşım linki | `/Users/fatihan/.claude/skills/android/deeplink/SKILL.md` |
| test, unit test, UI test, MockK, Espresso, Compose test, Room test, Coroutines test, Turbine | `/Users/fatihan/.claude/skills/android/testing/SKILL.md` |
| analytics, event, Firebase Analytics, Crashlytics, crash, Timber, log | `/Users/fatihan/.claude/skills/android/analytics/SKILL.md` |
| lokalizasyon, çeviri, dil, RTL, Arapça, strings.xml, plural | `/Users/fatihan/.claude/skills/android/localization/SKILL.md` |
| CI/CD, Fastlane, Play Store, GitHub Actions, build, keystore, APK, AAB | `/Users/fatihan/.claude/skills/android/cicd/SKILL.md` |
| bildirim, push notification, FCM, WorkManager, arka plan | `/Users/fatihan/.claude/skills/android/backend/SKILL.md` |
| backend, API, Firebase, Retrofit, Room, network, Hilt, Coroutine, Flow, offline | `/Users/fatihan/.claude/skills/android/backend/SKILL.md` |
| güvenlik, hardcoded key, SQL injection, credential, Keystore, manifest, WebView, intent | `/Users/fatihan/.claude/skills/android/security/SKILL.md` |
| giriş, kimlik doğrulama, Google login, Firebase Auth, Credential Manager, token | `/Users/fatihan/.claude/skills/android/auth/SKILL.md` |
| review, kod inceleme, kod kalitesi, PR review, mimari, refactor, performans | `/Users/fatihan/.claude/skills/android/review/SKILL.md` |
| erişilebilirlik, accessibility, TalkBack, content description, kontrast, dokunma hedefi, font scaling | `/Users/fatihan/.claude/skills/android/accessibility/SKILL.md` |
| puan, rating, değerlendirme, ReviewManager, yıldız, kullanıcı geri bildirimi | `/Users/fatihan/.claude/skills/android/rating/SKILL.md` |
| store submission, uygulama yayınlama, Play Console, metadata, ekran görüntüsü, ASO, yayın, AAB | `/Users/fatihan/.claude/skills/android/store-submission/SKILL.md` |
| proje oluşturma, yeni proje, init, scaffolding, başlangıç, klasör yapısı, proje kurulumu | `/Users/fatihan/.claude/skills/android/init/SKILL.md` |
| hata yönetimi, error handling, Result, DomainError, retry, offline, kullanıcı mesajı | `/Users/fatihan/.claude/skills/error-handling/SKILL.md` |
| ortam, environment, dev, staging, prod, API URL, build flavor, secrets, BuildConfig | `/Users/fatihan/.claude/skills/multi-environment/SKILL.md` |
| bellek sızıntısı, memory leak, context leak, ViewModel leak, LeakCanary | `/Users/fatihan/.claude/skills/memory-management/SKILL.md` |
| performans, profiling, Android Profiler, frame drop, başlangıç süresi, StrictMode | `/Users/fatihan/.claude/skills/performance-profiling/SKILL.md` |
| git, branch, commit, conventional commits, merge, rebase, release branch, hotfix | `/Users/fatihan/.claude/skills/git-strategy/SKILL.md` |
| release, yayın öncesi, cihaz testi, checklist, store listing, final build | `/Users/fatihan/.claude/skills/pre-release-checklist/SKILL.md` |
| bağımlılık güncelleme, dependency, Gradle, version catalog, güvenlik açığı, vulnerability | `/Users/fatihan/.claude/skills/dependency-management/SKILL.md` |
| uygulama boyutu, app size, R8, ProGuard, App Bundle, resource shrinking | `/Users/fatihan/.claude/skills/app-size-optimization/SKILL.md` |
