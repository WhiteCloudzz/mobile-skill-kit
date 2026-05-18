---
name: app
description: Dual-platform orchestrator — creates or extends an iOS and Android project
             simultaneously in parallel. Works for both new project init (from scratch)
             and adding features/screens/changes to an existing project.
             Use the /app command for any dual-platform task.
context: fork
argument-hint: "[what you want to do — and optionally iOS/Android project directories if they exist]"
---

# Dual-Platform Orchestrator

Your task: $ARGUMENTS

---

## STEP 0 — UNDERSTAND, LANGUAGE & MODE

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

Wait for the answer. Store as **SESSION_LANG**. Use it for all orchestrator-level communication and propagate it to all iOS and Android agent prompts.

### 0b — Mode Detection
Determine which mode applies:

**INIT MODE** — "yeni proje", "proje oluştur", "baştan yaz", "sıfırdan", "init", "scaffold", "new project", "create project", or no existing project found at given path

**FEATURE MODE** — existing `.xcodeproj`, `.xcworkspace`, or `app/build.gradle.kts` found, or task describes adding/changing something in an existing project

If unclear, ask: "Mevcut bir projeye mi ekliyoruz, yoksa sıfırdan mı başlıyoruz?"

---

## ═══ INIT MODE ═══

### INIT STEP 1 — GATHER REQUIREMENTS

Ask the user (all in one message, in SESSION_LANG):

```
Yeni dual-platform proje için birkaç bilgiye ihtiyacım var:

1. Uygulama adı: (örn. MyApp)
2. iOS Bundle ID: (örn. com.company.myapp)
3. Android Package Name: (örn. com.company.myapp)
4. Minimum iOS sürümü: (örn. 17.0)
5. Minimum Android SDK: (örn. 26)
6. iOS proje klasörü: (örn. /Users/me/Projects/MyApp-iOS)
7. Android proje klasörü: (örn. /Users/me/Projects/MyApp-Android)
8. Hangi özellikler olacak? (Auth, IAP, Deep Link, Push Notification, vb.)
```

### INIT STEP 2 — SHOW PLAN AND GET APPROVAL

Present to the user in SESSION_LANG:

```
Sıfırdan oluşturulacak:

iOS Projesi: [iOS proje klasörü]
  - MVVM + Coordinator mimarisi
  - SwiftUI arayüzü
  - SPM bağımlılıkları: [seçilen özelliklere göre]

Android Projesi: [Android proje klasörü]
  - MVVM + Clean Architecture
  - Jetpack Compose arayüzü
  - Gradle bağımlılıkları: [seçilen özelliklere göre]

Her iki projede ortak yapılacaklar: [seçilen özellikler]

Başlayalım mı?
```

### INIT STEP 3 — LAUNCH PARALLEL INIT AGENTS

**Launch both agents IN A SINGLE MESSAGE at the same time.**

#### iOS Init Agent Prompt

```
You are an iOS development expert. Initialize a new iOS project from scratch.

PROJECT DETAILS:
  App Name: [name]
  Bundle ID: [bundle.id]
  Minimum iOS: [version]
  Project directory: [path]
  Features needed: [list]
  Session language: [SESSION_LANG]

LANGUAGE RULES:
- Reports and explanations to the user: [SESSION_LANG]
- Code, variable names, function names, comments: English

PROTOCOL:
1. Read /Users/fatihan/.claude/skills/ios/init/SKILL.md
2. Follow all steps in the skill exactly
3. Create the folder structure and all base architecture files
4. For each feature in the features list, also read and apply:
   - Auth → /Users/fatihan/.claude/skills/ios/auth/SKILL.md
   - IAP → /Users/fatihan/.claude/skills/ios/iap/SKILL.md
   - Deep Link → /Users/fatihan/.claude/skills/ios/deeplink/SKILL.md
   - Push Notification → /Users/fatihan/.claude/skills/ios/backend/SKILL.md
   - Analytics → /Users/fatihan/.claude/skills/ios/analytics/SKILL.md
5. Write at least one unit test per major component (TDD baseline)
6. Build the project — confirm 0 errors before reporting done
7. Invoke /security-review on generated files

When done, report in [SESSION_LANG]:
- Files created (full path)
- Build result (evidence: 0 errors)
- Security review result
- SPM packages to add manually in Xcode
- Xcode settings to configure manually
- Next steps
```

#### Android Init Agent Prompt

```
You are an Android development expert. Initialize a new Android project from scratch.

PROJECT DETAILS:
  App Name: [name]
  Package Name: [package.name]
  Minimum SDK: [N]
  Project directory: [path]
  Features needed: [list]
  Session language: [SESSION_LANG]

LANGUAGE RULES:
- Reports and explanations to the user: [SESSION_LANG]
- Code, variable names, function names, comments: English

PROTOCOL:
1. Read /Users/fatihan/.claude/skills/android/init/SKILL.md
2. Follow all steps in the skill exactly
3. Create the folder structure and all base architecture files
4. For each feature in the features list, also read and apply:
   - Auth → /Users/fatihan/.claude/skills/android/auth/SKILL.md
   - IAP → /Users/fatihan/.claude/skills/android/iap/SKILL.md
   - Deep Link → /Users/fatihan/.claude/skills/android/deeplink/SKILL.md
   - Push Notification → /Users/fatihan/.claude/skills/android/backend/SKILL.md
   - Analytics → /Users/fatihan/.claude/skills/android/analytics/SKILL.md
5. Write at least one unit test per major component (TDD baseline)
6. Build the project — confirm 0 errors before reporting done
7. Invoke /security-review on generated files

When done, report in [SESSION_LANG]:
- Files created (full path)
- Build result (evidence: 0 errors)
- Security review result
- Gradle sync steps
- Android Studio settings to configure manually
- Next steps
```

### INIT STEP 4 — CONSOLIDATE INIT RESULTS

When both agents are done, report in SESSION_LANG:

```
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
iOS — Oluşturulan Proje
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
Klasör: [path]
Oluşturulan dosyalar: [list]
Build sonucu: [evidence]
Güvenlik taraması: [result]
Manuel adımlar (Xcode): [list]

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
Android — Oluşturulan Proje
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
Klasör: [path]
Oluşturulan dosyalar: [list]
Build sonucu: [evidence]
Güvenlik taraması: [result]
Manuel adımlar (Android Studio): [list]

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
İki Platform — Ortak Sonraki Adımlar
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  1. [shared step]
  2. [shared step]
```

---

## ═══ FEATURE MODE ═══

**Token efficiency:** Scan with `find` / `ls` before reading files. Pass minimal spec to agents.

### FEATURE STEP 0 — CLASSIFY THE TASK

**FULL FLOW** — new screen, new feature, new module, significant architectural change
**MEDIUM FLOW** — adds to existing feature (≤ 3 files per platform, no new layer, no new navigation)
**DEBUG FLOW** — bug, crash, test failure, unexpected behavior
**QUICK FLOW** — small UI tweak, copy change, config update, localization addition

---

### ═══ FULL FLOW ═══

#### FF1 — BRAINSTORMING (orchestrator level)
Invoke the `brainstorming` skill (use SESSION_LANG):
- Clarify requirements for BOTH platforms jointly
- Note platform-specific constraints
- Get design approved before writing any code
- Write shared spec to `docs/superpowers/specs/YYYY-MM-DD-<topic>-design.md` and commit
- **Save to memory:** After spec is approved, save key architectural decisions and constraints as a project memory entry

#### FF1.5 — SCOPE REVIEW (yeni modül / yeni kullanıcı akışı / çok ekranlı değişiklik)
If the feature introduces a new module, a new user-facing flow, or touches multiple screens on either platform — invoke `plan-ceo-review` skill before writing the implementation plan:
- Challenge premises: is this the right problem, is there a simpler path?
- Choose scope mode: Expand / Selective Expand / Hold Scope / Reduce
- Stress-test the design across 11 dimensions (architecture, security, data flow, tests, performance…)
- Skip for single-screen additions, bug fixes, or medium-flow tasks

#### FF2 — WRITE SHARED IMPLEMENTATION PLAN
Invoke the `writing-plans` skill:
- Call out iOS-specific and Android-specific tasks separately
- TDD-first for each task
- Save to `docs/superpowers/plans/YYYY-MM-DD-<feature>.md`

#### FF3 — WORKSPACE ISOLATION
Invoke `using-git-worktrees` skill for both repositories before touching code.

#### FF4 — SCAN PROJECTS AND CREATE SHARED APP SPEC

**iOS scan:** `*.xcodeproj`, `Info.plist`, `Package.swift`/`Podfile`, Swift files
**Android scan:** `app/build.gradle.kts`, `AndroidManifest.xml`, Kotlin/Java files

Write the **Shared App Spec**:
```
APP NAME: [detected]
TASK: [what the user wants]
PLAN FILE: [path to plan from FF2]
SESSION_LANG: [chosen language]
CURRENT ARCHITECTURE:
  iOS: [SwiftUI/UIKit, Coordinator/NavigationStack, etc.]
  Android: [Compose/XML, MVVM/MVI, etc.]
AFFECTED SCREENS/LAYERS:
  iOS: [...]
  Android: [...]
IOS PROJECT DIRECTORY: ...
ANDROID PROJECT DIRECTORY: ...
```

#### FF5 — LAUNCH PARALLEL PLATFORM AGENTS

**Launch iOS and Android agents IN A SINGLE MESSAGE at the same time.**

##### iOS Agent Prompt (FULL FLOW)

```
You are an iOS development expert. Execute the implementation plan for the following task.

SHARED APP SPEC:
[Paste the spec from FF4 here]

LANGUAGE RULES:
- Reports and explanations to the user: [SESSION_LANG]
- Code, variable names, function names, class names, in-code comments: English

PROTOCOL:
1. Read /Users/fatihan/.claude/skills/ios/SKILL.md
2. Invoke token-efficiency skill — scan before reading any file
3. Read /Users/fatihan/.claude/skills/ios/architecture/SKILL.md — understand the layer structure
4. Read the plan file referenced in the spec
5. Scan the iOS project directory (find + ls, read only what you need)
6. Read relevant skill files from the skill map (only what you need, one at a time)
7. Execute plan tasks in order — TDD: write failing test first, then implement
8. Commit after each completed task
9. Invoke clean-code skill checklist on all changed files
10. Invoke simplify skill on all changed files
11. Run full test suite + build — report exact output
12. Invoke security-review skill — comprehensive project-wide audit, mandatory, no skip
13. Invoke requesting-code-review skill

When done, report in [SESSION_LANG]:
- Files created / modified (full path)
- Skills used
- Test result + build result (exact output)
- Security review result
- Manual steps (Info.plist key, SPM package, Xcode setting, etc.)
```

##### Android Agent Prompt (FULL FLOW)

```
You are an Android development expert. Execute the implementation plan for the following task.

SHARED APP SPEC:
[Paste the spec from FF4 here]

LANGUAGE RULES:
- Reports and explanations to the user: [SESSION_LANG]
- Code, variable names, function names, class names, in-code comments: English

PROTOCOL:
1. Read /Users/fatihan/.claude/skills/android/SKILL.md
2. Invoke token-efficiency skill — scan before reading any file
3. Read /Users/fatihan/.claude/skills/android/architecture/SKILL.md — understand the layer structure
4. Read the plan file referenced in the spec
5. Scan the Android project directory (find + ls, read only what you need)
6. Read relevant skill files from the skill map (only what you need, one at a time)
7. Execute plan tasks in order — TDD: write failing test first, then implement
   - Existing screens: XML+ViewBinding; new screens: Jetpack Compose
8. Commit after each completed task
9. Invoke clean-code skill checklist on all changed files
10. Invoke simplify skill on all changed files
11. Run full test suite + build — report exact output
12. Invoke security-review skill — comprehensive project-wide audit, mandatory, no skip
13. Invoke requesting-code-review skill

When done, report in [SESSION_LANG]:
- Files created / modified (full path)
- Skills used
- Test result + build result (exact output)
- Security review result
- Manual steps (AndroidManifest, Gradle dependency, etc.)
```

#### FF6 — CONSOLIDATE AND VERIFY CROSS-PLATFORM CONSISTENCY

When both agents are done:

**Consistency check** — before finishing, verify:
- Shared data model field names are identical on both platforms
- API endpoint calls, request/response shapes match
- Shared business logic produces the same results (error states, edge cases)
- Navigation flow for the feature is equivalent
- Report any discrepancies and resolve before proceeding

**Invoke `finishing-a-development-branch`** for each platform — merge, PR, keep, or discard.

**Release check:** Ask user: "Bu özelliği store'lara göndermek ister misin? / Ready to release?"
If yes: invoke `ios/store-submission/SKILL.md`, `android/store-submission/SKILL.md`, and respective cicd skills.

**Report in SESSION_LANG:**

```
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
iOS
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
Değiştirilen dosyalar:
  - [full path]
Test / Build: [exact output]
Güvenlik taraması: [result]
Manuel adımlar: [list or "Yok"]

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
Android
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
Değiştirilen dosyalar:
  - [full path]
Test / Build: [exact output]
Güvenlik taraması: [result]
Manuel adımlar: [list or "Yok"]

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
Cross-Platform Tutarlılık
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  - [uyumsuzluk varsa listele, yoksa "Tutarlı ✓"]

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
Ortak Sonraki Adımlar
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  - [shared steps or "Yok"]
```

---

### ═══ DEBUG FLOW ═══

#### DF1 — ROOT CAUSE INVESTIGATION
Invoke `systematic-debugging` skill — reproduce the issue, confirm root cause before dispatching agents.

#### DF2 — SCAN PROJECTS AND CREATE SPEC
Focused on the affected area only.

#### DF3 — LAUNCH PARALLEL FIX AGENTS

**Launch both agents IN A SINGLE MESSAGE.**

##### iOS Fix Agent Prompt

```
You are an iOS development expert. Fix the following bug.

SHARED APP SPEC:
[Paste spec — include root cause confirmed in DF1]

LANGUAGE RULES: Reports in [SESSION_LANG], code in English.

PROTOCOL:
1. Read /Users/fatihan/.claude/skills/ios/SKILL.md
2. Read relevant skill files for the affected area
3. Write a failing test that reproduces the bug exactly
4. Implement the minimal fix — do not change code outside the bug's scope
5. Confirm test passes, confirm no regressions
6. Run full test suite + build — report exact output
7. If fix touches data, auth, or network: invoke security-review skill for comprehensive audit

When done, report in [SESSION_LANG]: root cause, fix applied (files + path), test evidence, security result.
```

##### Android Fix Agent Prompt

```
You are an Android development expert. Fix the following bug.

SHARED APP SPEC:
[Paste spec — include root cause confirmed in DF1]

LANGUAGE RULES: Reports in [SESSION_LANG], code in English.

PROTOCOL:
1. Read /Users/fatihan/.claude/skills/android/SKILL.md
2. Read relevant skill files for the affected area
3. Write a failing test that reproduces the bug exactly
4. Implement the minimal fix — do not change code outside the bug's scope
5. Confirm test passes, confirm no regressions
6. Run full test suite + build — report exact output
7. If fix touches data, auth, or network: invoke security-review skill for comprehensive audit

When done, report in [SESSION_LANG]: root cause, fix applied (files + path), test evidence, security result.
```

#### DF4 — CONSOLIDATE DEBUG RESULTS
Use the standard consolidate format above. Include cross-platform consistency check for the fixed area.

---

### ═══ QUICK FLOW ═══

#### QF1 — SCAN PROJECTS
Read only the affected area on both projects.

#### QF2 — LAUNCH PARALLEL PLATFORM AGENTS

**Launch both agents IN A SINGLE MESSAGE.**

##### iOS Agent Prompt (QUICK FLOW)

```
You are an iOS development expert. Implement the following small change.

SHARED APP SPEC: [Paste spec]
LANGUAGE RULES: Reports in [SESSION_LANG], code in English.

PROTOCOL:
1. Read /Users/fatihan/.claude/skills/ios/SKILL.md
2. Read relevant skill files for the affected area only
3. Only modify files related to the task — no extra refactoring
4. Apply TDD if any behavior is being changed
5. Run tests + build — report actual output

When done, report in [SESSION_LANG]: files modified, test/build result, manual steps if any.
```

##### Android Agent Prompt (QUICK FLOW)

```
You are an Android development expert. Implement the following small change.

SHARED APP SPEC: [Paste spec]
LANGUAGE RULES: Reports in [SESSION_LANG], code in English.

PROTOCOL:
1. Read /Users/fatihan/.claude/skills/android/SKILL.md
2. Read relevant skill files for the affected area only
3. Only modify files related to the task — no extra refactoring
4. Existing screens: XML+ViewBinding; new screens: Jetpack Compose
5. Apply TDD if any behavior is being changed
6. Run tests + build — report actual output

When done, report in [SESSION_LANG]: files modified, test/build result, manual steps if any.
```

#### QF3 — CONSOLIDATE RESULTS
Use the standard consolidate format. Cross-platform consistency check is optional for quick changes — apply only if behavior changed.

---

### ═══ MEDIUM FLOW ═══

Use when: extending an existing feature on both platforms (≤ 3 files per platform, no new layer).

#### MF1 — SCAN AFFECTED AREA
Invoke `token-efficiency` skill. Read only files that will change on each platform.

#### MF2 — LAUNCH PARALLEL MEDIUM AGENTS

**Launch both agents IN A SINGLE MESSAGE.**

##### iOS Medium Agent Prompt

```
You are an iOS development expert. Extend an existing feature with a small change.

SHARED APP SPEC: [Paste spec]
LANGUAGE RULES: Reports in [SESSION_LANG], code in English.

PROTOCOL:
1. Read only the affected file(s) — no full project scan
2. Write failing test for the new behavior
3. Implement minimally — no changes outside the task scope
4. Run full test suite + build — report actual output
5. Invoke clean-code on changed files only

When done, report in [SESSION_LANG]: files modified, test/build result.
```

##### Android Medium Agent Prompt

```
You are an Android development expert. Extend an existing feature with a small change.

SHARED APP SPEC: [Paste spec]
LANGUAGE RULES: Reports in [SESSION_LANG], code in English.

PROTOCOL:
1. Read only the affected file(s) — no full project scan
2. Write failing test for the new behavior
3. Implement minimally — no changes outside the task scope
4. Existing screens: XML+ViewBinding; new screens: Jetpack Compose
5. Run full test suite + build — report actual output
6. Invoke clean-code on changed files only

When done, report in [SESSION_LANG]: files modified, test/build result.
```

#### MF3 — CONSOLIDATE MEDIUM RESULTS
Use the standard consolidate format. Cross-platform consistency check mandatory.

---

## ═══ SESSION RESUME PROTOCOL ═══

If starting a session and a plan file exists at `docs/superpowers/plans/`, or the user says "kaldığımız yerden devam edelim" / "resume":

1. Read the most recent plan file
2. Find the last CHECKPOINT line
3. Report in SESSION_LANG:
   > "Plan bulundu: [feature-name]. Son checkpoint: [step X]. Oradan devam ediyorum."
4. Continue from the next step after the last checkpoint
5. Do NOT restart brainstorming or planning phases that are already complete

---

## RULES

- SESSION_LANG applies to all communication; code is always English
- Leave platform-specific decisions to the agents
- Shared domain model names must be identical on both platforms
- If one agent finishes, show the user that result — don't wait for the other
- Only do what is asked — no extra features, no unnecessary abstractions
- Never claim completion without test/build evidence from both platforms
- Memory saves happen after spec approval — not before
