# mobile-skill-kit

A skill pack for [Claude Code](https://claude.ai/code) that covers the full mobile development lifecycle — from project init to App Store / Play Store submission.

Works for **iOS**, **Android**, and **dual-platform** projects.

---

## What's included

### Platform orchestrators
Single entry points that automatically select and apply the right skills based on your task.

| Command | What it does |
|---------|-------------|
| `/ios` | iOS tasks — new screens, bug fixes, refactors, releases |
| `/android` | Android tasks — same coverage |
| `/app` | Both platforms in parallel — launches independent iOS and Android agents simultaneously |

Each orchestrator has four flows it selects automatically:
- **FULL** — new feature, new screen, new module
- **MEDIUM** — extending an existing feature (≤ 3 files, no new layer)
- **DEBUG** — bug, crash, test failure
- **QUICK** — UI tweak, copy change, config update

### Domain skills (iOS + Android)
Architecture, UI, navigation, permissions, IAP, deep links, testing, analytics, localization, CI/CD, push notifications, backend/API, security, authentication, accessibility, rating, store submission, project init.

### Process skills
Brainstorming → writing plans → TDD → verification → code review → security review → branch management.
Adapted from [obra/superpowers](https://github.com/obra/superpowers).

### Cross-cutting skills
Error handling, multi-environment config, memory leak detection, performance profiling, git strategy, pre-release checklist, dependency management, app size optimization, token efficiency, prompt clarity, clean code, simplify.

---

## Requirements

- [Claude Code](https://claude.ai/code) CLI or desktop app
- macOS (paths use `$HOME`)
- For iOS tasks: an existing Xcode project
- For Android tasks: an existing Android Studio project

---

## Installation

```bash
git clone https://github.com/YOUR_USERNAME/mobile-skill-kit.git
cd mobile-skill-kit
./install.sh
```

The script:
1. Copies all skill files to `~/.claude/skills/`
2. Replaces hardcoded paths with your actual home directory
3. Creates `~/.claude/CLAUDE.md` if it doesn't exist, or shows you what to merge if it does

Open a new Claude Code session after installing.

---

## Usage

```
/ios add a user profile screen to my app at /Users/me/Projects/MyApp
```

```
/android fix the login crash — project at /Users/me/Projects/MyApp-Android
```

```
/app build a settings screen for both platforms
```

If you don't provide a project directory, the orchestrator will ask once before starting.

---

## How it works

When you invoke `/ios`, `/android`, or `/app`, the orchestrator:

1. Clarifies your intent (one sentence, asks at most one question)
2. Asks which language you want to communicate in
3. Classifies the task (FULL / MEDIUM / DEBUG / QUICK)
4. Runs the appropriate flow — brainstorming, planning, TDD implementation, verification, code review, security review
5. Reports with evidence (actual test output, build result) — never "should work"

Skills are loaded on demand. A typical session reads 3–6 skill files, never all 30+.

---

## Session resume

If a session is interrupted mid-feature, the orchestrator reads the plan file and resumes from the last checkpoint — no need to restart from scratch.

---

## CLAUDE.md

The install script creates or advises on `~/.claude/CLAUDE.md` — a file Claude Code loads every session. It contains global rules: no dead code, no magic numbers, architecture constraints, token efficiency rules, and the skill invocation table.

See `CLAUDE.md.example` in this repo.

---

## Architecture enforced

**iOS:** Presentation (View + ViewModel) → Domain (UseCase + Entity) → Data (Repository + API/DB)

**Android:** UI (Composable + ViewModel) → Domain (UseCase + Entity) → Data (Repository + API/Room)

New projects are scaffolded with this structure from day one. Existing projects are extended to fit — no unrelated refactoring.

---

## Contributing

Pull requests welcome. If you add a new skill, follow the format in `skills/writing-skills/SKILL.md`.

---

## License

MIT
