---
name: plan-ceo-review
description: Strategic scope review before implementation planning. Challenges premises, selects scope mode (expand/hold/reduce), and stress-tests the plan across 11 dimensions. Run after office-hours design doc, before writing-plans.
---

# Plan CEO Review

## Purpose

CEO/kurucu perspektifinden doğru kapsam kararını ver. Kodu yazmadan önce planı zorlayıcı sorularla test et.
Kod yazmaz — `/writing-plans`'e girdi üretir.

## When to Invoke

- `/office-hours` design doc'u tamamlandıktan sonra
- `/writing-plans`'den önce, özellikle kapsamı belirsiz ya da büyük hissettiren görevlerde
- "Bunu mu yoksa ötekini mi yapayım?" scope kararlarında

---

## Step 0 — Baseline Oluştur

Değerlendirmeye başlamadan önce bağlamı kur:

```bash
git log --oneline -20
```

- Varsa CLAUDE.md, ARCHITECTURE.md, design doc'ları oku
- Bu alanla ilgili açık TODO'ları not et
- Önceki ilgili kararları konuşma geçmişinden topla

---

## Step 1 — Öncülü Sorgula

Kapsam seçmeden önce üç zorlayıcı soru:

1. **Doğru sorun mu?** Benzer çabayla 10× daha fazla değer üretecek komşu bir sorun var mı?
2. **Daha basit bir yol var mı?** Sıfır yeni kod — konfigürasyon, mevcut özellik, üçüncü taraf araç — ile çözülebilir mi?
3. **Yapmazsak ne olur?** Kim acı çeker, ne kadar?

2-3 alternatif çerçeveleme sun. Kullanıcı hangisinin doğru olduğunu onaylamadan devam etme.

---

## Step 2 — Kapsam Modu Seç

Kullanıcıya sor:

> "Bu plan için hangi modda çalışalım?"

| Mod | Ne Zaman | Duruş |
|---|---|---|
| **Genişlet** | Fikir çok küçük — daha büyük versiyon mümkün | Hayali kur, iddialı versiyon öner, genişletmeleri tek tek sun |
| **Seçici Genişlet** | Temel kapsam doğru ama bazı parçalar daha fazlasını hak ediyor | Çekirdeği tut, genişletmeleri tek tek onayla |
| **Kapsam Tut** | Kapsam doğru — maksimum titizlikle uygula | Kabul edilen planı kurşun geçirmez yap, kısayol yok |
| **Küçült** | Şimdilik fazla — minimumu bul | Özüne indir, olmazsa olmaz vs. güzel olur ayrımı |

Kapsam değişikliği yalnızca kullanıcı onayıyla — asla sessizce ekleme ya da çıkarma yapma.

---

## Step 3 — 11 Bölüm Gözden Geçirme

Her bölümü değerlendir. Kapsam dışı bölümleri atla ama neden atladığını belirt.

### 1. Mimari
- Mevcut katman yapısına (Presentation → Domain → Data) uyuyor mu?
- Yeni bağımlılık getiriyor mu? Gerekçesi var mı?
- Kilitleme riski?

### 2. Hata ve Kurtarma Yolları
- Her hata modu görünür mü? Sessiz hata yok.
- Named exception tipleri — catch-all hata yakalama bir koku işareti.
- Gölge yol: nil girdi, boş girdi, upstream hatası — hepsi diyagramlandı mı?

### 3. Güvenlik
- Kimlik doğrulama / yetkilendirme dokunuluyor mu? Riskler?
- Hassas veri kapsam içinde mi? Depolama, transit, log riskleri?
- Tüm giriş noktalarında girdi doğrulama?

### 4. Veri Akışları
- Veri nereden giriyor? Nereden çıkıyor? Nasıl dönüşüyor?
- PII ya da hassas veri yaşam döngüsü net mi?
- Offline / senkronizasyon davranışı tanımlı mı?

### 5. Kod Kalitesi
- Fonksiyonlar ≤30 satır? İç içe geçme ≤3 seviye?
- Magic number / string yok mu?
- Tekrar yok mu?

### 6. Testler
- Domain mantığı için unit test?
- Veri katmanı için integration test?
- Kritik akışlar için UI testi?
- Edge case'ler kapsanmış mı?

### 7. Gözlemlenebilirlik
- Kilit olaylar loglanıyor mu? Analytics?
- Crash raporlama aktif mi?
- Performans metrikleri toplanıyor mu?

### 8. Yayınlama / Release
- Aşamalı rollout mümkün mü?
- Feature flag gerekli mi?
- Geri alma planı?

### 9. Performans
- Ana thread güvenliği?
- Yük altında bellek baskısı?
- Cold start etkisi?

### 10. Dokümantasyon
- Public API'lar belgelenmiş mi?
- Karmaşık mantık yorumlanmış mı (NEDEN, NE değil)?
- README güncellenmesi gerekiyor mu?

### 11. Tasarım (UI kapsamındaysa)
- Mevcut design system ile tutarlı mı?
- Erişilebilirlik (Dynamic Type, VoiceOver / TalkBack)?
- Dark mode, lokalizasyon?

---

## Step 4 — Karar Üret

```
## CEO Review Kararı

**Kapsam Modu:** [Genişlet / Seçici Genişlet / Kapsam Tut / Küçült]

**Öncül Kontrolü:**
✅ / ⚠️ / ❌ [Doğru sorun mu?]

**Gözden Geçirilen Bölümler:** [liste]
**Atlanan Bölümler:** [liste + neden]

**Kritik Sorunlar (inşaya başlamadan çözülmeli):**
- [Sorun 1 — dosya:satır varsa]
- [Sorun 2]

**Tavsiyeler (ele alınmalı):**
- [Tavsiye 1]

**Yeşil Işık (sağlam olan kısımlar):**
- [Ne zaten iyi düşünülmüş]

**Sonraki Adım:** → Bu girdileri dahil ederek `/writing-plans` çalıştır.
```

---

## Kurallar

- Sıfır sessiz hata — her hata modu isimlendirilmeli
- "AuthRepository.swift:47 session sona erince nil dönüyor — kullanıcı boş ekran görüyor" > "hata yönetimini düşün"
- Tavsiye ver, karar verme — kullanıcı karar verir
- Kod yazma
