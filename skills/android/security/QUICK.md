# Android Security — Quick Scan (All Categories)

Scan the provided Kotlin/Java/XML file. Report all genuine findings in Turkish. No false positives.

---

## 🔴 CRITICAL

**Hardcoded Secret**
- String literal assigned to: `apiKey`, `api_key`, `secret`, `password`, `token`, `privateKey`, `clientSecret`, `authToken`
- Long alphanumeric string (>20 chars) in source → move to `local.properties` via Gradle secrets plugin

**android:debuggable="true"**
- In AndroidManifest.xml without `tools:` overlay → must not be true in release builds

**Cleartext Traffic**
- `android:usesCleartextTraffic="true"` in AndroidManifest → restrict via Network Security Config

**SQL Injection**
- Raw query with string concatenation: `rawQuery("SELECT ... " + variable, ...)` → use parameterized `?` placeholders

**Exported Component Without Permission**
- `android:exported="true"` on Activity/Service/Receiver without `android:permission` and without being a launcher → add permission or set exported="false"

---

## 🟠 HIGH

**Sensitive Data in SharedPreferences**
- `prefs.edit().putString("password/token/key", value)` → use `EncryptedSharedPreferences`

**Sensitive Data in Logs**
- `Log.d/i/e/w(tag, "..." + password/token/email/userId)` → remove or redact

**Intent Vulnerability**
- Implicit Intent used to start a Service → use explicit Intent
- `PendingIntent` created with `FLAG_MUTABLE` and no proper input validation → use `FLAG_IMMUTABLE` where possible

**Insecure Random**
- `Random()` or `Math.random()` for security-sensitive use → use `SecureRandom`

**WebView**
- `webView.settings.javaScriptEnabled = true` with `addJavascriptInterface` and no input sanitization
- `webView.settings.allowFileAccess = true` with JS enabled → restrict file access

---

## 🟡 MEDIUM

**Android Keystore Not Used**
- Symmetric keys or private keys stored as plain strings instead of `KeyStore`/`KeyPairGenerator` with `AndroidKeyStore` provider

**Weak Cryptography**
- MD5 or SHA-1 used for hashing sensitive data → use SHA-256 (MessageDigest with SHA-256)
- ECB mode in cipher: `Cipher.getInstance("AES/ECB/PKCS5Padding")` → use GCM

**Clipboard Exposure**
- Sensitive value (password, token) copied to `ClipboardManager` without clearing after use

**Debug Mode Left Active**
- `BuildConfig.DEBUG` check missing around verbose logging that exposes internal state

**Backup Enabled**
- `android:allowBackup="true"` without `android:fullBackupContent` or `android:dataExtractionRules` specifying what to exclude → add exclusion rules for sensitive data files

---

## REPORT FORMAT

```
## 🔒 Android Güvenlik Taraması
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
