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

## Step 2 — State Your Understanding

Always open with one sentence that confirms what you understood:

> "Anlıyorum: [X ekranına Y özelliği ekleyeceğiz / Z bug'ını düzelteceğiz]."
> or in English: "Got it: [we're adding Y to screen X / fixing Z bug]."

Keep it under 15 words. This is a mirror, not a summary — make it sound like you're confirming, not explaining.

**Examples:**

| User Prompt | Your Opening Sentence |
|---|---|
| "login sayfasına google butonu ekle" | "Anlıyorum: Login ekranına Google Sign-In butonu ekleyeceğiz." |
| "naviasyon çalışmıyor düzelt" | "Anlıyorum: Navigasyon akışındaki bug'ı düzelteceğiz." |
| "add dark mode" | "Got it: we're adding dark mode support." |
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

## Step 4 — Proceed

If the prompt is clear (or after receiving clarification):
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
- ❌ Blocking a clear prompt with a confirmation question
- ❌ Repeating the interpretation sentence multiple times
- ❌ Explaining that you're using this skill — just do it silently
