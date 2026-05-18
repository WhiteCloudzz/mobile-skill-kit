# iOS Security — Quick Scan (All Categories)

Scan the provided Swift file. Report all genuine findings in Turkish. No false positives.

---

## 🔴 CRITICAL

**Hardcoded Secret**
- String literal assigned to: `apiKey`, `api_key`, `secret`, `password`, `token`, `privateKey`, `clientSecret`, `authToken`
- Long alphanumeric string (>20 chars) hardcoded in source → move to Keychain or build-time config

**Sensitive Data in UserDefaults**
- `UserDefaults.standard.set(password/token/key/secret, ...)` → use Keychain

**ATS Disabled**
- `NSAllowsArbitraryLoads = true` (in Info.plist context or as a comment/string) → restrict or remove

**SQL Injection**
- String concatenation inside a SQLite query: `"SELECT ... " + variable` → use parameterized queries

---

## 🟠 HIGH

**Force Try in I/O or Network**
- `try!` in URLSession, file operations, or Keychain calls → wrap in do-catch

**PII/Token in Logs**
- `print(...)` or `NSLog(...)` containing: password, token, email, userId, secret → remove or redact

**Plaintext Credential in URL**
- URL string with `password=` or `token=` as query param → move to request body or Authorization header

**Insecure Random**
- `Int.random(in:)` or `arc4random()` used for cryptographic purposes → use `SecRandomCopyBytes`

**Certificate Pinning Absent**
- Network calls to production endpoints without `URLSession` delegate implementing certificate validation (note only if pinning is clearly expected, e.g. banking/health apps)

---

## 🟡 MEDIUM

**Keychain Access Too Permissive**
- `.kSecAttrAccessibleAlways` or `.kSecAttrAccessibleAlwaysThisDeviceOnly` → use `.whenUnlocked` or `.whenPasscodeSetThisDeviceOnly`

**Debug Log Leaking in Release**
- `#if DEBUG` block missing around verbose `print` calls that expose internal state

**Weak Cryptography**
- MD5 or SHA1 used for hashing sensitive data → use SHA-256 or higher (CryptoKit)
- ECB mode in cipher operations → use GCM or CBC with IV

**Clipboard Exposure**
- Sensitive value (password, token) set to `UIPasteboard.general` without expiry

---

## REPORT FORMAT

```
## 🔒 iOS Güvenlik Taraması
**Dosya:** [filename]
**Toplam Bulgu:** [N] (Kritik: X | Yüksek: X | Orta: X)

### 🔴 KRİTİK
**[Sorun adı]**
- Satır: [N]
- Kod: `[satır]`
- Sorun: [max 1 cümle]
- Öneri: [max 1 cümle]

### 🟠 YÜKSEK
...
### 🟡 ORTA
...
```

If no findings at all: output nothing (silent pass).
