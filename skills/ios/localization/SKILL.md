---
name: ios-localization
description: Set up and manage the iOS localization system. .strings/.stringsdict file
             structure, key naming, L() function, plural forms, RTL (Arabic) support,
             locale-aware date/number/currency formatting, localization testing, and
             adding new languages. Use when adding new text, expanding language support,
             or adjusting RTL layout.
argument-hint: "[what to do: new text, RTL support, plural form, add language, etc.]"
---

# Localization Reference

## CORE PRINCIPLES

1. **No user-facing text is hardcoded** — everything comes from .strings
2. **Key names are hierarchical** — `prayer.fajr.title`, `common.save`, `error.network`
3. **L() function is the single entry point** — NSLocalizedString is never called directly
4. **RTL is not symmetric — it's a mirror** — use leading/trailing, not left/right
5. **Date/time is always locale-aware** — no fixed format strings

---

## SECTION 1 — PROJECT STRUCTURE

```
Nurever/
  Resources/
    Localizations/
      tr.lproj/
        Localizable.strings
        Localizable.stringsdict     ← plural forms
        InfoPlist.strings
      en.lproj/
        Localizable.strings
        Localizable.stringsdict
        InfoPlist.strings
      ar.lproj/                     ← Arabic (RTL)
        Localizable.strings
        Localizable.stringsdict
        InfoPlist.strings
```

**Xcode settings:**
```
Project → Info → Localizations → + → add language
Target → Build Settings → SWIFT_ACTIVE_COMPILATION_CONDITIONS → add DEBUG
```

---

## SECTION 2 — L() FUNCTION

```swift
// Single entry point — NSLocalizedString wrapper
func L(_ key: String, _ args: CVarArg...) -> String {
    let format = NSLocalizedString(key, bundle: .main, comment: "")
    if args.isEmpty { return format }
    return String(format: format, locale: .current, arguments: args)
}

// SwiftUI extension
extension String {
    var loc: String { L(self) }
}

// Usage
label.text = L("prayer.fajr.title")
label.text = L("circle.member.count", 5)    // "5 Members"
Text("common.save".loc)
Text(L("prayer.fajr.title"))
```

---

## SECTION 3 — KEY NAMING

```
Format: {domain}.{screen?}.{element}.{variant?}

Domains:
  common.*        — Save, Cancel, OK, Delete (used everywhere)
  action.*        — User actions: action.share, action.copy
  error.*         — Error messages: error.network, error.unauthorized
  prayer.*        — Prayer times related
  circle.*        — Circle flow
  dhikr.*         — Dhikr screens
  auth.*          — Login/register
  settings.*      — Settings
  onboarding.*    — Welcome flow
  permission.*    — Permission screens
  iap.*           — Purchases
  a11y.*          — VoiceOver descriptions

Examples:
  common.save               → "Save"
  common.cancel             → "Cancel"
  common.ok                 → "OK"
  common.delete             → "Delete"
  action.share              → "Share"
  error.network             → "Connection error"
  error.unauthorized        → "Session expired"
  prayer.fajr.title         → "Fajr"
  prayer.fajr.subtitle      → "Morning prayer"
  prayer.notification.body  → "Prayer time has arrived"
  circle.member.count       → "%d Members"
  circle.create.title       → "New Circle"
  circle.empty.message      → "No circles yet"
  auth.login.title          → "Log In"
  auth.login.emailPlaceholder → "Your email address"
  a11y.prayer.active        → "Active prayer time"
```

---

## SECTION 4 — .STRINGS FILE

```
/* tr.lproj/Localizable.strings */

/* General */
"common.save" = "Kaydet";
"common.cancel" = "İptal";
"common.ok" = "Tamam";
"common.delete" = "Sil";
"common.loading" = "Yükleniyor...";
"common.retry" = "Tekrar Dene";
"common.close" = "Kapat";
"common.done" = "Bitti";

/* Errors */
"error.network" = "Bağlantı hatası. Lütfen tekrar deneyin.";
"error.unauthorized" = "Oturum süresi doldu. Tekrar giriş yapın.";
"error.server" = "Sunucu hatası. Lütfen daha sonra tekrar deneyin.";
"error.unknown" = "Bir hata oluştu.";
"error.offline" = "İnternet bağlantısı yok.";

/* Prayer */
"prayer.fajr.title" = "Fecr";
"prayer.dhuhr.title" = "Öğle";
"prayer.asr.title" = "İkindi";
"prayer.maghrib.title" = "Akşam";
"prayer.isha.title" = "Yatsı";
"prayer.notification.body" = "%@ vakti geldi";
"prayer.times.title" = "Namaz Vakitleri";
"prayer.location.manual" = "Şehir seçin";

/* Circle */
"circle.create.title" = "Yeni Çember";
"circle.member.count" = "%d Üye";
"circle.empty.message" = "Henüz çember yok";
"circle.join.success" = "Çembere katıldınız";
"circle.leave.confirm" = "Bu çemberden ayrılmak istediğinizden emin misiniz?";

/* Auth */
"auth.login.title" = "Giriş Yap";
"auth.login.emailPlaceholder" = "E-posta adresiniz";
"auth.login.passwordPlaceholder" = "Şifreniz";
"auth.login.button" = "Giriş Yap";
"auth.login.forgotPassword" = "Şifremi Unuttum";
"auth.register.title" = "Hesap Oluştur";

/* Permissions */
"permission.location.title" = "Konum İzni";
"permission.location.explanation" = "Namaz vakitlerini hesaplamak için konumunuz gerekli.";
"permission.location.denied.title" = "Konum İzni Gerekli";
"permission.location.denied.explanation" = "Namaz vakitlerini görmek için Ayarlar'dan konum iznini etkinleştirin.";
"permission.notifications.title" = "Bildirim İzni";
"permission.notifications.explanation" = "Namaz vakitlerini kaçırmamak için bildirim izni gerekli.";
"permission.openSettings" = "Ayarları Aç";
"permission.later" = "Şimdi Değil";
"permission.allow" = "İzin Ver";

/* Purchases */
"iap.subscribe" = "Abone Ol";
"iap.restore" = "Satın Alımları Geri Yükle";
"iap.savings" = "tasarruf";
"iap.error.cancelled" = "Satın alma iptal edildi.";
"iap.error.failed" = "Satın alma başarısız.";
```

---

## SECTION 5 — PLURAL FORMS (.stringsdict)

```xml
<!-- tr.lproj/Localizable.stringsdict -->
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
    "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <!-- circle.member.count -->
    <key>circle.member.count</key>
    <dict>
        <key>NSStringLocalizedFormatKey</key>
        <string>%#@members@</string>
        <key>members</key>
        <dict>
            <key>NSStringFormatSpecTypeKey</key>
            <string>NSStringPluralRuleType</string>
            <key>NSStringFormatValueTypeKey</key>
            <string>d</string>
            <key>one</key>
            <string>1 Üye</string>
            <key>other</key>
            <string>%d Üye</string>
        </dict>
    </dict>

    <!-- dhikr.count.remaining -->
    <key>dhikr.count.remaining</key>
    <dict>
        <key>NSStringLocalizedFormatKey</key>
        <string>%#@remaining@</string>
        <key>remaining</key>
        <dict>
            <key>NSStringFormatSpecTypeKey</key>
            <string>NSStringPluralRuleType</string>
            <key>NSStringFormatValueTypeKey</key>
            <string>d</string>
            <key>one</key>
            <string>1 kaldı</string>
            <key>other</key>
            <string>%d kaldı</string>
        </dict>
    </dict>
</dict>
</plist>
```

```swift
// Usage — stringsdict works automatically
label.text = L("circle.member.count", memberCount)
// 1 → "1 Üye", 5 → "5 Üye"
```

```xml
<!-- ar.lproj/Localizable.stringsdict — Arabic requires 6 plural forms -->
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
    "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>circle.member.count</key>
    <dict>
        <key>NSStringLocalizedFormatKey</key>
        <string>%#@members@</string>
        <key>members</key>
        <dict>
            <key>NSStringFormatSpecTypeKey</key>
            <string>NSStringPluralRuleType</string>
            <key>NSStringFormatValueTypeKey</key>
            <string>d</string>
            <key>zero</key>
            <string>لا أعضاء</string>
            <key>one</key>
            <string>عضو واحد</string>
            <key>two</key>
            <string>عضوان</string>
            <key>few</key>
            <string>%d أعضاء</string>
            <key>many</key>
            <string>%d عضوًا</string>
            <key>other</key>
            <string>%d عضو</string>
        </dict>
    </dict>
</dict>
</plist>
```

---

## SECTION 6 — ARABIC & RTL SUPPORT

### Layout Rules

```swift
// ✅ CORRECT — leading/trailing (automatically mirrored in RTL)
NSLayoutConstraint.activate([
    label.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
    button.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16)
])

// SwiftUI
HStack { /* leading is left in TR, right in AR */ }
.padding(.leading, 16)

// ❌ WRONG — left/right (does not flip in RTL)
label.leftAnchor.constraint(equalTo: view.leftAnchor, constant: 16)

// Semantic content attribute — arrows and progress point the right direction in RTL
button.semanticContentAttribute = .forceLeftToRight   // always →
imageView.semanticContentAttribute = .unspecified     // automatically mirrored in RTL

// UIStackView — prefer leading over fillStart
stackView.alignment = .leading // becomes right-aligned in RTL

// Text alignment
label.textAlignment = .natural // left in TR, right in AR — always use .natural
```

### Arabic Special Cases

```swift
// Arabic numbers are shown with Eastern Arabic numerals
// NumberFormatter handles this automatically:
let formatter = NumberFormatter()
formatter.locale = Locale(identifier: "ar")
formatter.numberStyle = .decimal
formatter.string(from: 5) // "٥"

// Text direction control
label.semanticContentAttribute = .forceRightToLeft // only when RTL is explicitly needed

// Arabic font — system font is generally sufficient
// Arabic letters are written joined — avoid adjusting character spacing
```

### RTL Testing

```swift
// Scheme → Arguments → Launch Arguments
// -AppleLanguages (ar)
// -AppleLocale ar_SA

// In code
func setupForRTL() {
    if UIApplication.shared.userInterfaceLayoutDirection == .rightToLeft {
        // RTL-specific settings
    }
}

// Environment override (Simulator)
// Simulator → Settings → General → Language & Region → Arabic
```

---

## SECTION 7 — LOCALE-AWARE FORMATTING

```swift
// ✅ Date — always use DateFormatter, locale is automatic
extension Date {
    func formatted(style: DateFormatter.Style = .medium) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = style
        formatter.locale = Locale.current   // user's locale
        return formatter.string(from: self)
    }

    func formatted(template: String) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = DateFormatter.dateFormat(
            fromTemplate: template,
            options: 0,
            locale: Locale.current
        )
        return formatter.string(from: self)
    }

    // Prayer time — hours:minutes only
    var prayerTimeString: String {
        formatted(template: "HHmm") // 13:30 or 1:30 PM depending on locale
    }
}

// ✅ Number
extension Double {
    var localizedString: String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = Locale.current
        return formatter.string(from: NSNumber(value: self)) ?? "\(self)"
    }
}

// ✅ Currency
extension Decimal {
    func formatted(currencyCode: String) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = currencyCode
        formatter.locale = Locale.current
        return formatter.string(from: NSDecimalNumber(decimal: self)) ?? "\(self)"
    }
}

// ❌ WRONG — fixed format
let dateStr = "2026-01-15" // hardcoded
let timeStr = "\(hour):\(minute)" // user may want 12-hour format
```

---

## SECTION 8 — INFO.PLIST LOCALIZATION

```
/* tr.lproj/InfoPlist.strings */
"NSLocationWhenInUseUsageDescription" = "Namaz vakitlerini hesaplamak için konumunuz kullanılır.";
"NSNotificationsUsageDescription" = "Namaz vakti hatırlatmaları için bildirim izni gereklidir.";
"CFBundleDisplayName" = "Nurever";
```

---

## SECTION 9 — ADDING A NEW LANGUAGE

```
1. Xcode → Project → Info → Localizations → +
2. Select language (e.g. French - fr)
3. Existing .strings files are automatically copied
4. fr.lproj/Localizable.strings — enter translations
5. If Arabic: Target → Build Settings → Localization Native Development Region → ar

Checklist:
□ Localizable.strings — all keys translated
□ Localizable.stringsdict — plural forms match the language
□ InfoPlist.strings — permission descriptions translated
□ If RTL language: layout tested
□ Long text tested (German is typically ~30% longer)
```

---

## SECTION 10 — LOCALIZATION TESTING

```swift
// Missing key test — gives a runtime warning
// Scheme → Diagnostics → Runtime Issues → On

// Unit test — verify that a key exists
final class LocalizationTests: XCTestCase {
    func test_allKeys_haveTranslations() {
        let criticalKeys = [
            "common.save", "common.cancel",
            "error.network", "error.unauthorized",
            "prayer.fajr.title"
        ]
        for key in criticalKeys {
            let value = NSLocalizedString(key, comment: "")
            XCTAssertNotEqual(value, key,
                "Missing localization key: \(key)")
        }
    }

    func test_pluralForm_memberCount() {
        let one = String(format: NSLocalizedString("circle.member.count", comment: ""), 1)
        let many = String(format: NSLocalizedString("circle.member.count", comment: ""), 5)
        XCTAssertEqual(one, "1 Üye")
        XCTAssertTrue(many.contains("5"))
    }
}

// RTL test: select Arabic in Simulator, review key screens
// Automated screenshot: Scheme → Run → Options → Application Language → Arabic
```

---

## ANTI-PATTERN LIST

```swift
// ❌ Hardcoded Turkish string
label.text = "Namaz Vakitleri" // ❌
// → label.text = L("prayer.times.title")

// ❌ Calling NSLocalizedString directly
NSLocalizedString("prayer.fajr.title", comment: "") // ❌ inconsistent usage
// → L("prayer.fajr.title")

// ❌ Inconsistent key naming
"PrayerFajrTitle"    // PascalCase ❌
"prayer_fajr_title"  // underscore ❌
"title"              // too generic ❌
// → "prayer.fajr.title" (dot-separated hierarchy)

// ❌ Fixed date format string
DateFormatter().dateFormat = "dd/MM/yyyy" // ❌ user locale is ignored
// → use DateFormatter.dateFormat(fromTemplate:locale:)

// ❌ left/right anchors break in RTL
label.leftAnchor // ❌
// → use leadingAnchor

// ❌ Building sentences by string concatenation
label.text = username + " " + L("auth.login.welcomeBack") // ❌ breaks grammar in other languages
// → L("auth.login.welcomeBack.format", username) // "Welcome back, %@"

// ❌ Using if/else for plurals
label.text = count == 1 ? "1 Üye" : "\(count) Üye" // ❌ requires separate if for each language
// → .stringsdict + L("circle.member.count", count)
```

---

## TASK

$ARGUMENTS
