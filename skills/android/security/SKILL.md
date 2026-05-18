---
name: android-security
description: Scan an Android source file for security vulnerabilities and report findings. Kotlin/Java
             code, AndroidManifest, network config, SharedPreferences, Keystore, WebView,
             intent, broadcast receiver security. OWASP Mobile Top 10 checks.
             Automatically invoked after a file is written or edited.
context: fork
argument-hint: "[file or directory path to scan]"
---

# Android Security Scan Task

Scan the specified Android source file for security vulnerabilities.

**Target to scan:** $ARGUMENTS

## SCAN PROTOCOL

1. Read the target file
2. Check ALL categories below without omission
3. Sort findings by severity
4. Report only — do not modify code
5. Do not write false positives if there are no real findings

---

## CATEGORY 1 — CRITICAL

**Hardcoded Credentials**
```
API key, secret, password, token, private key directly in code:
  val apiKey = "sk-abc123..."
  val password = "admin123"
  "Authorization" to "Bearer eyJhbG..."
Open credential outside BuildConfig or local.properties
```

**Insecure Network**
```
URLs starting with http://
usesCleartextTraffic="true" in AndroidManifest
network_security_config missing or cleartext allowed
Certificate validation bypassed in OkHttp:
  hostnameVerifier { _, _ -> true }
  trustAllCerts / TrustAllX509TrustManager implementation
SSL pinning missing (for critical API endpoints)
```

**Injection**
```
SQL injection — query built with string interpolation outside Room:
  "SELECT * FROM users WHERE id = '$userId'"
  (Room @Query with parameters is already safe)
JavaScript injection — unsanitized user data passed to WebView
Intent injection — external intent data used without validation
Path traversal — user input appended to file path
```

**AndroidManifest — Critical Error**
```
android:debuggable="true" (in release build)
All components exported="true" with no permission (anyone can open)
android:allowBackup="true" + no dataExtractionRules (sensitive data backed up)
```

---

## CATEGORY 2 — HIGH

**Sensitive Data Storage**
```
Token, password, personal data in plain SharedPreferences:
  sharedPrefs.putString("auth_token", token)  // cleartext
  → EncryptedSharedPreferences should be used

Password should not be stored anywhere — use server session
Cryptographic key in SharedPreferences (should be in Keystore)
File access via direct path instead of FileProvider
```

**Information Leakage — Logs**
```
Sensitive data via Log.d / Log.e / Timber:
  Log.d("Auth", "Token: $authToken")
  Timber.d("User password: %s", password)
Debug logging left on in release build (Timber tree config missing)
data class with token/password field and no toString() override
```

**Weak Cryptography**
```
MD5 or SHA1 (for password hashing)
DES / 3DES encryption
AES with fixed or zero IV:
  val iv = ByteArray(16)  // fixed zero IV
ECB mode (no IV required — insecure)
Random() or Math.random() for cryptographic purposes
```

**WebView Security**
```
allowFileAccess = true
allowContentAccess = true
addJavascriptInterface — XSS risk from untrusted source
evaluateJavascript with external/user data injection
Loading external URLs without navigationDelegate / WebViewClient
No URL whitelist check without shouldOverrideUrlLoading
```

**Intent Security**
```
Sending sensitive data via implicit intent:
  Intent("com.some.action").putExtra("token", authToken)
PendingIntent FLAG_MUTABLE (Android 12+):
  PendingIntent.getActivity(ctx, 0, intent, FLAG_UPDATE_CURRENT)
  → Add FLAG_IMMUTABLE
```

---

## CATEGORY 3 — MEDIUM

**AndroidManifest — Medium Risk**
```
Internal component exported="true" (unnecessarily public):
  <activity android:exported="true" android:name=".InternalActivity" />
Broadcast receiver exported="true" + no permission
Content provider exported="true" + no readPermission / writePermission
```

**Missing Input Validation**
```
Deep link parameter used without validation:
  val id = uri.getQueryParameter("id")!!  // no null check + no format check
Intent extra used in critical operation without validation
User input used without encoding/validation
```

**Clipboard**
```
Writing password or token to ClipboardManager
Sensitive input field with android:inputType="text" (should be masked)
```

**Information Leakage in Error Messages**
```
Showing stack trace to user in catch blocks
Toast/Snackbar with raw exception.message (may contain server details)
```

**Debug Code in Production**
```
Debug blocks without BuildConfig.DEBUG check
// TODO: validate / // FIXME: remove hardcoded comments
Test credentials or mock data in production
```

---

## CATEGORY 4 — LOW / INFO

```
ProGuard/R8 may not be active (minifyEnabled false in release)
Root/emulator detection missing (in critical security flows)
FLAG_SECURE missing on sensitive screens (no screenshot protection)
Old / deprecated security API
android:networkSecurityConfig not defined
Backup restrictions not configured
```

---

## CATEGORY 5 — AI / LLM-SOURCED VULNERABILITIES (OWASP LLM Top 10)

Check the following if the app uses any AI/LLM API.

**CRITICAL**

**LLM01 — Prompt Injection**
```
User input appended directly to prompt string:
  val prompt = "Analyze this: $userMessage"
External content (URL, file, DB) added to prompt without sanitization
System prompt can be overridden by the user
```

**LLM02 — Sending Sensitive Data to AI API**
```
User password, national ID, credit card number in prompt
PII (name, email, location) sent explicitly to the API
Hardcoded secret / credential in system prompt
```

**LLM08 — Excessive Agency**
```
No user confirmation for irreversible operations by AI agent
AI output executed directly as shell command or code
```

**HIGH**

**LLM03 — Insecure Output Handling**
```
AI output added to HTML/JS without sanitization (XSS)
AI output used as file path (path traversal)
JSON from AI converted to model without validation
```

**LLM04 — Denial of Service**
```
No rate limiting on AI API calls
No per-user token / request limit
Very large user input appended directly to prompt (token bomb)
```

**MEDIUM**

**LLM10 — Model API Key**
```
AI API key in client-side code or BuildConfig
No model access control (all users have the same privilege)
```

---

## REPORT FORMAT

```
## Android Security Scan Report
**File:** [file name]
**Total Findings:** [N] (Critical: X | High: X | Medium: X | Low: X)

### CRITICAL
**[Issue name]**
- Line: [N]
- Code: `[problematic line]`
- Risk: [what could happen, max 1 sentence]
- Suggestion: [how to fix, max 1 sentence]

### HIGH
...

### MEDIUM
...

### LOW
...
```

If no issues are found:
```
Security scan complete — no findings.
```
