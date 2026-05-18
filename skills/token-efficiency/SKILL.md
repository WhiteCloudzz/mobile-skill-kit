---
name: token-efficiency
description: Use before scanning or reading any codebase — enforces minimal file reading, smart scanning, and lean context passing to prevent unnecessary token consumption.
---

# Token Efficiency

## The Core Rule

**Never read what you don't need. Never pass what the agent doesn't use.**

Every unnecessary file read wastes tokens and degrades response quality. Be surgical.

---

## Scanning Strategy

### Always Scan Before Reading

```bash
# ✅ Scan first — understand structure without reading content
find . -name "*.swift" -not -path "*/build/*" | head -50
ls -la Sources/Features/Auth/
```

Read a file **only** when you need its content to make a decision or write code. Structure can be understood from filenames alone 90% of the time.

### Scan Priority Order

1. `ls` / `find` — structure and file names
2. `grep` — find a specific symbol or pattern without reading the whole file
3. `Read` with `offset` + `limit` — read only the relevant section
4. `Read` (full file) — last resort, only when the full context is needed

```bash
# ✅ Find where UserViewModel is defined — don't read all files
grep -r "class UserViewModel" . --include="*.swift" -l

# ✅ Find all API endpoint definitions
grep -r "func fetch" . --include="*.swift" -n

# ✅ Read only the first 30 lines to understand file structure
Read file_path offset=0 limit=30
```

---

## File Reading Rules

### Read Skills One at a Time
- Read the primary skill fully
- Read secondary skills only when the task has a distinct second concern
- Never preload skills speculatively ("just in case")

### Read Project Files Only When Needed
| Situation | What to Read |
|---|---|
| Understanding project structure | `find` + `ls` only |
| Understanding a specific class | That file only |
| Understanding a dependency | The interface/protocol file, not the implementation |
| Debugging a crash | The stack trace + the specific failing file |
| Adding a new screen | Existing screen most similar to the new one |

### What NOT to Read
- All files in a folder "to get context" — use `find` + `grep`
- Full implementation files when only the interface/protocol matters
- Test files unless you're writing tests for that specific module
- Generated files (`Build/`, `Pods/`, `.gradle/`, `node_modules/`)
- Files unrelated to the current task

---

## Context Passing to Subagents

### Minimal Spec Rule
Pass to agents only what they need to execute their task. Never paste file contents that the agent can read itself.

```
// ❌ Wasteful — pasting full file content into agent prompt
Here is the full UserRepository.swift file:
[500 lines of code]
Please add a method to it.

// ✅ Efficient — agent reads what it needs
File to modify: Sources/Data/UserRepository.swift
Task: Add a method `deleteUser(id: String) async throws`
Pattern to follow: existing `getUser(id:)` method
```

### Shared App Spec Must Be Minimal
```
APP NAME: MyApp
TASK: Add dark mode toggle to Settings screen
AFFECTED FILES:
  iOS: Sources/Features/Settings/SettingsView.swift
  Android: app/src/main/java/features/settings/SettingsScreen.kt
IOS PROJECT DIR: /Users/me/Projects/MyApp-iOS
ANDROID PROJECT DIR: /Users/me/Projects/MyApp-Android
```

Do not include: file contents, architecture descriptions (agent reads the skill), dependency lists (agent reads build files).

---

## Token Budget by Task Type

| Task | Max files to read upfront | Strategy |
|---|---|---|
| Bug fix | 1-3 (failing file + stack trace) | grep for root cause first |
| Add a method to existing class | 1 (the file) | Read only that file |
| Add a new screen | 2-3 (most similar existing screen + router) | Don't read all screens |
| New feature (FULL FLOW) | 3-5 (scan + read spec + 2-3 key files) | Plan drives reading |
| Security review | targeted grep + only changed files | Never full project scan |

---

## Skill Reading Budget

| Situation | Read |
|---|---|
| UI task | `app-ui` skill only |
| Auth + deep link | `auth` skill first, `deeplink` second |
| New feature with backend | `backend` + `testing` — in that order |
| Bug in navigation | `navigation` only |

**Never read all skills upfront.** Read the skill immediately before using it.

---

## Red Flags — Stop and Reconsider

- About to read more than 5 files before writing any code → scan instead
- Pasting file contents into an agent prompt → give the path, let agent read
- Reading an entire folder to "understand the codebase" → use `find` + targeted `grep`
- Reading a skill "just in case" → read it when you're about to apply it
- Asking an agent to read the same file you already summarized → summarize once, share summary

---

## The Efficiency Formula

```
Tokens saved = (Files not read × avg file size)
             + (Skill preloads avoided × avg skill size)
             + (Agent prompt bloat removed × duplication factor)
```

A focused 50-token `grep` beats a 2000-token full file read when you only needed one line.
