---
name: ios-security
description: Scan iOS application code for security vulnerabilities and report findings.
             Swift, SwiftUI, UIKit-specific vulnerabilities: Keychain, ATS, WKWebView,
             deep link validation, cryptography, log leakage, and OWASP LLM Top 10 for
             apps using AI/LLM. Automatically called after a file is written or edited.
context: fork
argument-hint: "[path of the file to scan]"
---

# iOS Security Scan Task

Scan the specified iOS source file for security vulnerabilities.

**Target to scan:** $ARGUMENTS

## SCAN PROTOCOL

1. Read the target file
2. Check ALL categories below without exception
3. Sort findings by severity
4. Report only — do not modify code
5. Do not write false positives if no real findings exist

---

## CATEGORY 1 — CRITICAL

**Hardcoded Credentials**
```
API key, secret, password, token, private key directly in code:
  let apiKey = "sk-abc123..."
  let password = "admin123"
  "Authorization": "Bearer eyJhbG..."
Exposed credentials in Bundle keys, Info.plist, or .json files
```

**Insecure Networking**
```
URLs starting with http:// (instead of https)
NSAllowsArbitraryLoads: true (ATS disabled)
Certificate validation bypass:
  Accepting URLAuthenticationChallenge unconditionally
  SSL pinning disabled / pinnedCertificates empty
```

**Injection**
```
SQL injection — query built with string interpolation:
  "SELECT * FROM users WHERE id = \(userId)"
Command injection — user input passed to Process() / NSTask
XSS — unsanitized user content loaded into WKWebView
Path traversal — user input appended to file paths
```

---

## CATEGORY 2 — HIGH

**Sensitive Data Storage**
```
Password, token, personal data in UserDefaults:
  UserDefaults.standard.set(token, forKey: "authToken")
Using UserDefaults / plist / file instead of Keychain
Missing Data Protection class (fileProtectionType: .completeFileProtection required)
Sensitive files without .isExcludedFromBackup
```

**Information Leakage — Logs**
```
Sensitive data via print / NSLog / os_log:
  print("Token: \(userToken)")
  NSLog("Password: %@", password)
  os_log("User data: %{public}@", userData)  ← public = visible to everyone
Log blocks without #if DEBUG guard
```

**Weak Cryptography**
```
MD5: CC_MD5, Insecure.MD5, CryptoKit.Insecure.MD5
SHA1: CC_SHA1, Insecure.SHA1
DES / 3DES encryption
AES with fixed / zero IV:
  let iv = Data(repeating: 0, count: 16)
ECB mode (insecure — no IV required)
Int.random(), arc4random() for cryptographic purposes
```

**WebView Security**
```
WKWebView allowsArbitraryLoads
Injecting external or user data via evaluateJavaScript
Loading external URLs without a navigationDelegate
URL scheme / deep link processed in WKWebView without validation
```

**Clipboard**
```
Writing password or token to UIPasteboard
Reading sensitive data with UIPasteboard.general.string
```

---

## CATEGORY 3 — MEDIUM

**Information Leakage in Error Messages**
```
Displaying stack traces to the user in catch blocks
Showing error.localizedDescription directly in an alert (may contain server details)
```

**Missing Input Validation**
```
URL, file path, or user input used without encoding/validation
No source validation on URL scheme parameters
Deep link payload processed without validation
```

**Race Condition / TOCTOU**
```
Gap between file existence check and usage
Unsynchronized access to shared state (missing Actor or lock)
```

**Debug Code in Production**
```
Code blocks without #if DEBUG guard
// TODO: validate / // FIXME: remove hardcoded comments
Test credentials or mock data
```

**Force Try (in Security-Critical Code)**
```
Using try! in cryptography, networking, or authentication operations
```

---

## CATEGORY 4 — LOW / INFO

```
Missing jailbreak / root detection (in critical security flows)
No screenshot protection on sensitive screens (view.layer.allowsGroupOpacity)
Old / deprecated security APIs
Missing openURL whitelist check
isSecureTextEntry is false on password fields
```

---

## CATEGORY 5 — AI / LLM VULNERABILITIES (OWASP LLM Top 10)

Check the following if the app uses any AI/LLM API.

**🔴 CRITICAL**

**LLM01 — Prompt Injection**
```
User input directly appended to prompt string:
  let prompt = "Analyze this: \(userMessage)"
External content (URL, file, database) added to prompt without sanitization
System prompt can be overridden by the user
```

**LLM02 — Sending Sensitive Data to AI API**
```
User password, national ID, credit card number added to prompt
PII (name, email, location) explicitly sent to the API
Hardcoded secret / credential in system prompt
```

**LLM08 — Excessive Agency**
```
AI agent granted authority for irreversible operations without user confirmation
AI output directly executed as shell command, SQL, or code:
  eval(aiResponse)
```

**🟠 HIGH**

**LLM03 — Insecure Output Handling**
```
AI output inserted into HTML/JS without sanitization (XSS)
AI output used as a file path (path traversal)
JSON from AI converted to a model without validation
```

**LLM04 — Denial of Service**
```
No rate limiting on AI API calls
No per-user token / request limit
Very large user input directly appended to prompt (token bomb)
```

**LLM09 — Overreliance**
```
AI output used in a critical business decision without validation
URL / file name produced by AI used without verification
```

**🟡 MEDIUM**

**LLM10 — Model API Key**
```
AI API key in client-side code or Bundle
No model access control (all users have the same privilege)
```

---

## REPORT FORMAT

```
## 🔍 iOS Security Scan Report
**File:** [file name]
**Total Findings:** [N] (Critical: X | High: X | Medium: X | Low: X)

### 🔴 CRITICAL
**[Issue name]**
- Line: [N]
- Code: `[problematic line]`
- Risk: [what could happen, max 1 sentence]
- Suggestion: [how to fix, max 1 sentence]

### 🟠 HIGH
...

### 🟡 MEDIUM
...

### 🔵 LOW
...
```

If no issues found:
```
✅ Security scan complete — no findings.
```

Report all findings in Turkish.
