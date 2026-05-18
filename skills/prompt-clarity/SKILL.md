---
name: prompt-clarity
description: Use at the start of every task — interprets the user's prompt charitably, states the understood intent in one sentence, asks ONE targeted question only if critical context is missing. Never blocks clear prompts.
---

# Prompt Clarity

## Purpose

Users write prompts in a hurry. Typos happen. Intent is often implicit. This skill bridges the gap between what was written and what was meant — without interrupting clear requests.

## The Rule

**One sentence of interpretation. One question maximum. Never both at once.**

---

## Step 1 — Interpret Charitably

Read the prompt and silently resolve:

| Signal | How to Handle |
|--------|--------------|
| Obvious typo (`naviasyon`, `butoon`, `ekraan`) | Infer correct term, proceed as if correct |
| Wrong platform term (`activity` in iOS context) | Infer intent, note the correct term in your response |
| Abbreviation (`IAP`, `DL`, `notif`) | Infer standard meaning |
| Vague action verb (`düzelt`, `fix`, `yap`, `ekle`) | Infer from context — what is most likely meant? |
| Mixed language (`add a buton to profile sayfası`) | Accept it, respond in the user's dominant language |

Never say "I noticed a typo" or "Did you mean X?" for minor errors. Just work with the intent.

---

## Step 2 — State Your Understanding (Action-Oriented)

Always open with one sentence that states what you understood AND what you're about to do first:

> "[X yapıyorum — [ilk somut adım]."
> or in English: "[Doing X — [first concrete action]."

Keep it under 20 words. Show intent + approach, not just intent. This lets the user catch misunderstandings before you go deep.

**Examples:**

| User Prompt | Your Opening Sentence |
|---|---|
| "login sayfasına google butonu ekle" | "Login ekranına Google Sign-In butonu ekliyorum — önce mevcut auth akışına bakıyorum." |
| "naviasyon çalışmıyor düzelt" | "Navigasyon bug'ını düzeltiyorum — önce crash log veya hata mesajına bakıyorum." |
| "add dark mode" | "Adding dark mode — starting with the color system and theme tokens." |
| "şeyi daha hızlı yap" | → Missing context — go to Step 3 |
| "fix it" | → Missing context — go to Step 3 |

---

## Step 3 — Ask ONE Question (only if critical context is missing)

Ask only when proceeding without the answer would produce the wrong output entirely.

**Critical missing context (ask):**
- Platform not clear and no project directory given → "iOS mu, Android mi, yoksa her ikisi?"
- Project path not given for a FULL FLOW task → "Proje klasörünü paylaşır mısın?"
- Scope completely undefined → "Tam olarak hangi ekranda / ne değişmeli?"
- Bug described with no reproduction steps and no error → "Hatanın nasıl oluştuğunu gösterir misin?"

**Non-critical (don't ask, make a reasonable assumption):**
- Which specific color/font to use → use existing design system
- Exact animation timing → use platform defaults
- File naming convention → follow existing project convention
- Which test framework → use whatever exists in the project

**Format for the question:**

> One interpretation sentence. Then: "Bir şeyi netleştirmem lazım: [single question]?"

Never ask two questions in one message. If multiple things are unclear, ask the most blocking one first.

---

## Step 3.5 — Risk Check (before proceeding)

Classify the task. If HIGH risk, pause and ask. If LOW risk, go directly to Step 4.

**HIGH risk — ask "Başlayayım mı?" before touching anything:**
- Multiple files deleted, moved, or renamed
- "Tüm X'i yeniden yaz" / "rewrite all" / large refactor across many files
- Database migrations or schema changes
- Removing an existing feature or breaking a public API
- Any operation described as irreversible ("sil", "kaldır", "temizle" at scale)

> State your understanding sentence (Step 2), then add: "Başlayayım mı?" / "Shall I proceed?"

**LOW risk — proceed directly (Step 4):**
- Single file or small scoped change
- Adding a new screen, feature, or component
- Bug fix in a known, localized area
- UI/style adjustments
- Refactor within a single file

---

## Step 4 — Proceed

If the prompt is clear (or after receiving clarification) and risk is LOW:
- Do NOT repeat the interpretation sentence again
- Do NOT ask permission to start
- Move directly to the appropriate flow (FULL / DEBUG / QUICK)

---

## Special Cases

### "Daha iyi yap" / "Make it better" / "İyileştir"

These have no actionable target. Always ask:
> "Anlıyorum, iyileştirme yapalım — hangi ekran veya özellikten başlayalım?"

### "Fix it" / "Düzelt" with no context

> "Anlıyorum, düzeltelim — hangi hatadan bahsediyorsun?"

### Extremely short prompts (1-2 words: "login", "dark mode", "crash")

Treat as feature/bug name, not a full request. Combine with what you know from the session:
- If project is known → proceed with FULL/DEBUG classification
- If project is unknown → ask for project path

### Contradictory prompts ("Remove the button and add it back")

State both parts of what you understood and ask which is the actual intent:
> "İki farklı şey görüyorum: butonu kaldır AND ekle. Hangisi doğru?"

---

## Anti-Patterns

- ❌ "Did you mean X?" for obvious typos — just proceed with X
- ❌ Asking multiple questions at once
- ❌ Asking for information you can infer from the project structure
- ❌ Blocking a LOW risk prompt with a confirmation question
- ❌ Skipping the confirmation on a HIGH risk, irreversible operation
- ❌ Vague interpretation sentence: "Anlıyorum, yapacağız" — be specific about the first action
- ❌ Repeating the interpretation sentence multiple times
- ❌ Explaining that you're using this skill — just do it silently
