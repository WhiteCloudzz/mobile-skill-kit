---
name: retro
description: Weekly engineering retrospective. Analyzes git commit history for the past 7 days — commit patterns, file hotspots, shipping streak, per-author breakdown, and one specific growth suggestion. Encouraging but candid, anchored in actual commits.
---

# Retro

## Purpose

Haftalık nabız. Ne gönderildi? Hangi desenler var? Gelecek hafta ne değişmeli?

## When to Invoke

- Haftada bir (Pazartesi sabahı ya da Cuma akşamı)
- Sprint veya milestone sonrası
- "Bu hafta nereye zaman harcadım?" sorusunda

---

## Step 1 — Ham Veriyi Topla

```bash
# Son 7 günün commit'leri
git log --since="7 days ago" --format="%H|%ae|%ad|%s" --date=short

# En çok değişen dosyalar
git log --since="7 days ago" --name-only --format="" | sort | uniq -c | sort -rn | head -20

# Commit tipi dağılımı
git log --since="7 days ago" --format="%s" | grep -oE "^(feat|fix|refactor|chore|test|docs|style|perf|ci|build|revert)" | sort | uniq -c | sort -rn

# Değişen satır sayısı
git log --since="7 days ago" --stat --format="" | grep -E "insertion|deletion" | awk '{ins+=$4; del+=$6} END {print "+" ins " -" del}'

# Günlük commit varlığı (streak için)
git log --format="%ad" --date=short | sort -u | head -14
```

Son 7 günde commit yoksa: "Bu hafta commit bulunamadı." de ve dur.

---

## Step 2 — Metrikleri Hesapla

| Metrik | Nasıl |
|---|---|
| Toplam commit | git log satır sayısı |
| Aktif gün | Benzersiz tarih sayısı |
| Ship streak | Bugün dahil arka arkaya commit olan günler |
| Commit tipi dağılımı | feat/fix/chore/test/etc. sayısı + yüzde |
| Top 5 hotspot dosya | En çok commit alan dosyalar |
| Lider katkıcı | En çok commit yapan yazar |
| Satır değişimi | +ekleme -silme |

---

## Step 3 — Çalışma Saati Analizi

Commit'leri günün saatine göre grupla:

- Sabah (06-12): derin odak çalışması
- Öğleden sonra (12-18): uygulama
- Akşam (18-24): geç itme
- Gece (00-06): kriz modu

Baskın deseni not et. Commit'lerin >%30'u gece saatlerindeyse ekle:
"Gece çalışması ağır — sürdürülebilirliği değerlendirin."

---

## Step 4 — Kişi Bazlı Döküm

Her katkıcı için:

```
[İsim / Email]
  Commit: N | Aktif gün: N | Baskın tip: feat/fix/chore
  Hotspot: [en çok dokunulan dosya]
  Streak: N gün
```

---

## Step 5 — Niteliksel Değerlendirme

**Övgü (gerçek commit'lere dayalı, spesifik):**
1-2 gerçek pozitif desen. Gerçek commit mesajlarına ya da dosyalara referans ver.

❌ "Bu hafta harika iş çıkardın!"
✅ "3 ardı ardına bug fix commit'i — `PaymentViewModel` kararlı hale geldi."

**Büyüme önerisi (tek, spesifik, veriye dayalı):**
Gelecek hafta için en yüksek kaldıraçlı tek değişikliği seç.

❌ "Daha fazla test yaz."
✅ "Bu hafta 0 test commit'i. `AuthRepository`'de 3 kritik fix oldu — en az 2 unit test öncelikli."

---

## Step 6 — Raporu Üret

```
## Haftalık Retro — [tarih aralığı]

**Özet**
Commit: N | Aktif gün: N/7 | Ship streak: N gün 🔥
Satır: +X -Y | Baskın tip: [feat/fix/chore]

**Commit Tipi Dağılımı**
feat     ██████ 45%
fix      ████   30%
chore    ██     15%
test     █      10%

**Hotspot Dosyalar**
1. PaymentViewModel.swift (8 commit)
2. AuthRepository.kt (5 commit)
3. HomeScreen.swift (3 commit)

**Çalışma Saati Deseni**
Sabah: 20% | Öğleden sonra: 55% | Akşam: 25% | Gece: 0%
→ [Yorum]

**Kişi Bazlı**
[Her katkıcı için blok]

**Bu Hafta İyi Giden**
[Gerçek commit'e dayalı spesifik övgü]

**Gelecek Hafta 1 Şey**
[Tek spesifik büyüme önerisi — veriye dayalı]
```

---

## Kurallar

- Gerçek commit verisi — üretilmiş desen yok
- "Teşvik edici ama doğrudan, lafı geveleme yok" — spesifik, gerçek geri bildirim
- Tek büyüme önerisi — liste değil
- Bu hafta commit yoksa: direkt söyle, analiz yapma
- Dosya değiştirme
