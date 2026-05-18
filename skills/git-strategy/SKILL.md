---
name: git-strategy
description: Git workflow for mobile app development. Branch naming conventions, Conventional Commits,
             merge vs rebase strategy, release branching, hotfix flow, and commit message format.
---

# Git Strategy

## The Rule

**Branch names encode intent. Commit messages encode why. History is documentation — make it readable.**

---

## Branch Naming

```
<type>/<ticket-or-short-description>
```

| Type | When to Use | Example |
|------|-------------|---------|
| `feature/` | New feature or screen | `feature/user-profile-screen` |
| `fix/` | Bug fix | `fix/login-crash-empty-email` |
| `release/` | Release preparation | `release/2.4.0` |
| `hotfix/` | Critical fix on released version | `hotfix/payment-crash-prod` |
| `chore/` | Config, dependencies, CI | `chore/update-firebase-sdk` |
| `refactor/` | Code change with no behavior change | `refactor/auth-repository` |
| `experiment/` | Spike / exploration (often discarded) | `experiment/new-nav-approach` |

**Rules:**
- Lowercase only, hyphens only (no underscores, no spaces)
- Ticket number optional but useful: `feature/PROJ-123-dark-mode`
- Max ~50 chars for the full branch name

---

## Conventional Commits

Format:
```
<type>(<scope>): <short description>

[optional body: WHY this change was made]

[optional footer: BREAKING CHANGE / closes #issue]
```

**Types:**

| Type | When | Example |
|------|------|---------|
| `feat` | New feature | `feat(auth): add Google Sign-In` |
| `fix` | Bug fix | `fix(cart): prevent double payment submission` |
| `test` | Adding/updating tests | `test(home): add ViewModel state tests` |
| `refactor` | No behavior change | `refactor(repo): extract mapping to separate class` |
| `chore` | Dependency, config, CI | `chore(deps): update Retrofit to 2.11.0` |
| `docs` | Documentation only | `docs(arch): update layer diagram` |
| `style` | Formatting only | `style: apply ktlint rules` |
| `perf` | Performance improvement | `perf(image): lazy load feed thumbnails` |
| `build` | Build system changes | `build: enable R8 full mode` |
| `ci` | CI/CD changes | `ci: add staging build workflow` |

**Subject line rules:**
- Imperative mood: "add feature" not "added feature"
- No period at end
- Max 72 characters
- Lowercase after the colon

**Good commit messages:**
```
feat(profile): add avatar image upload

User could not update their profile picture. Added image picker,
compression before upload (max 1MB), and error state if upload fails.
```

```
fix(auth): prevent crash when token expires during background refresh

Token expiry during background task caused unhandled exception.
Now returns .unauthorized error and triggers re-login flow.
```

**Bad commit messages:**
```
fix stuff          ← meaningless
WIP                ← never commit WIP to shared branches
update code        ← describes nothing
```

---

## Branching Strategy

### Main branches

```
main        ← production-ready at all times
develop     ← integration branch (optional for larger teams)
```

### Feature flow (recommended for mobile teams)

```
main
 └─ feature/new-screen    ← branch from main
       └─ (commits)
       └─ PR → main       ← squash merge for clean history
```

### Release flow

```
main
 └─ release/2.4.0         ← branch from main when feature-complete
       └─ fix/last-minute-bug
       └─ chore: bump version
       └─ merge → main    ← tagged with v2.4.0
       └─ merge → develop (if used)
```

### Hotfix flow

```
main (tagged v2.4.0)
 └─ hotfix/critical-crash ← branch from tag
       └─ (minimal fix)
       └─ merge → main    ← tagged v2.4.1
       └─ cherry-pick → develop / active feature branches
```

---

## Merge vs Rebase

| Situation | Strategy | Why |
|-----------|----------|-----|
| Feature branch → main | **Squash merge** | Clean linear history, one commit per feature |
| Release branch → main | **Merge commit** | Preserves release boundary in history |
| Hotfix → main | **Merge commit** | Traceability for the critical fix |
| Update feature branch from main | **Rebase** | Linear history, easier to review |
| Shared feature branch | **Merge** | Never rebase a branch others have checked out |

**Never:**
- Force-push to `main` or `develop`
- Rebase a branch that has open PRs with reviewer comments
- Squash commits that contain separate logical changes (each commit should be deployable)

---

## Version Tagging

```
v<major>.<minor>.<patch>
```

- `major` — breaking change / full redesign
- `minor` — new feature, backward compatible
- `patch` — bug fix only

Tag at merge to main for every release:
```bash
git tag -a v2.4.0 -m "Release 2.4.0 — dark mode, profile images"
git push origin v2.4.0
```

---

## Pull Request Rules

- **PR title = commit message subject** (if squash merging)
- Max 400 lines changed per PR — split larger work
- Every PR has at least one reviewer
- CI must be green before merge
- No "Draft" PRs merged — resolve first
- Link the ticket in PR description

---

## .gitignore Essentials for Mobile

**iOS additions:**
```
*.xcuserstate
xcuserdata/
DerivedData/
Secrets.xcconfig
*.ipa
```

**Android additions:**
```
local.properties
*.jks
*.keystore
*.apk
*.aab
.gradle/
build/
```

---

## Checklist — per branch before opening PR

- [ ] Branch name follows `<type>/<description>` convention
- [ ] All commits follow Conventional Commits format
- [ ] No WIP commits, no debug code committed
- [ ] Branch rebased on latest main (or up to date)
- [ ] CI green
- [ ] PR description includes: what changed, why, how to test
- [ ] Secrets / keys not committed (`git log --all -p | grep -i "api_key"`)
