---
name: ios-accessibility
description: Implement iOS accessibility support — VoiceOver labels, Dynamic Type,
             minimum tap targets, reduce motion, color contrast, and audit tools.
             Covers both SwiftUI and UIKit.
context: fork
argument-hint: "[file path or feature to make accessible]"
---

# iOS Accessibility

**Task:** $ARGUMENTS

---

## STEP 1 — READ THE TARGET FILE

Read the specified file. Then check all categories below.

---

## CATEGORY 1 — VOICEOVER LABELS

### Missing or Wrong accessibilityLabel
```swift
// ❌ Icon-only button — VoiceOver reads "button" with no context
Button(action: deleteItem) {
    Image(systemName: "trash")
}

// ✅ Fix
Button(action: deleteItem) {
    Image(systemName: "trash")
}
.accessibilityLabel("Delete item")
.accessibilityHint("Removes this item from your list")
```

### Redundant labels (SwiftUI combines image + text automatically)
```swift
// ❌ Redundant — VoiceOver reads "Home Home"
Label("Home", systemImage: "house")
    .accessibilityLabel("Home")  // label already reads "Home"

// ✅ Use .accessibilityLabel only when overriding the default is needed
```

### Grouping related elements
```swift
// ❌ VoiceOver reads each element separately: "Profile photo", "John Doe", "Active"
HStack {
    Image("avatar")
    Text("John Doe")
    Text("Active")
}

// ✅ Group into one accessible element
HStack {
    Image("avatar")
    Text("John Doe")
    Text("Active")
}
.accessibilityElement(children: .combine)
// VoiceOver now reads: "John Doe, Active"
```

### Custom actions
```swift
// ❌ Swipe actions hidden from VoiceOver
.swipeActions { Button("Delete") { delete() } }

// ✅ Expose via accessibilityAction
.accessibilityAction(named: "Delete") { delete() }
.accessibilityAction(named: "Share") { share() }
```

---

## CATEGORY 2 — DYNAMIC TYPE

### Hardcoded font sizes
```swift
// ❌ Does not scale with user's text size preference
Text("Title")
    .font(.system(size: 18, weight: .bold))

// ✅ Use semantic styles or scaled custom font
Text("Title")
    .font(.headline)

// ✅ Custom font that scales
Text("Title")
    .font(.custom("MyFont-Bold", size: 18, relativeTo: .headline))
```

### Fixed height containers that clip text
```swift
// ❌ Clips text when user has large accessibility font
.frame(height: 44)

// ✅ Allow flexible height
.frame(minHeight: 44)
```

### Line limit that truncates accessibility text
```swift
// ❌ Truncates at large text sizes
Text(description)
    .lineLimit(2)

// ✅ Allow unlimited lines when needed
Text(description)
    .lineLimit(nil)
// Or limit only when not in accessibility sizes:
@Environment(\.dynamicTypeSize) private var typeSize
Text(description).lineLimit(typeSize.isAccessibilitySize ? nil : 2)
```

---

## CATEGORY 3 — TAP TARGETS

### Targets smaller than 44×44pt
```swift
// ❌ Small close button
Button(action: dismiss) {
    Image(systemName: "xmark")
        .font(.caption)
}

// ✅ Expand hit area without changing visual size
Button(action: dismiss) {
    Image(systemName: "xmark")
        .font(.caption)
        .padding(12)  // expands tap area
}
// Or:
.contentShape(Rectangle())  // makes the full frame tappable
```

---

## CATEGORY 4 — REDUCE MOTION

### Animations that cause vestibular issues
```swift
// ❌ Always animates regardless of user preference
.animation(.spring(response: 0.6, dampingFraction: 0.7), value: isVisible)

// ✅ Respect Reduce Motion setting
@Environment(\.accessibilityReduceMotion) private var reduceMotion

var body: some View {
    content
        .animation(reduceMotion ? .none : .spring(response: 0.6, dampingFraction: 0.7),
                   value: isVisible)
}
```

### Auto-playing videos
```swift
// ✅ Check before auto-playing
@Environment(\.accessibilityReduceMotion) private var reduceMotion

VideoPlayer(player: player)
    .onAppear {
        if !reduceMotion { player.play() }
    }
```

---

## CATEGORY 5 — COLOR & CONTRAST

### Contrast ratio requirements
- Normal text (<18pt): 4.5:1 minimum (WCAG AA)
- Large text (≥18pt bold or ≥24pt): 3:1 minimum
- UI components (buttons, inputs): 3:1 minimum

```swift
// Check contrast in Xcode: Debug → View Hierarchy → Accessibility Inspector
// Or: Accessibility Inspector app → Audit tab
```

### Color-only information
```swift
// ❌ Only color distinguishes states (fails for color-blind users)
Circle().fill(isOnline ? .green : .red)

// ✅ Add shape or icon in addition to color
HStack {
    Circle()
        .fill(isOnline ? .green : .red)
        .frame(width: 8, height: 8)
    Image(systemName: isOnline ? "checkmark" : "xmark")
}
.accessibilityLabel(isOnline ? "Online" : "Offline")
```

### Increase Contrast support
```swift
@Environment(\.colorSchemeContrast) private var contrast

var textColor: Color {
    contrast == .increased ? .primary : .secondary
}
```

---

## CATEGORY 6 — FOCUS MANAGEMENT

### Modal / sheet focus not moved to new content
```swift
// ✅ AccessibilityFocusState for custom focus control
@AccessibilityFocusState private var isAlertFocused: Bool

Button("Show Alert") { isAlertFocused = true }

if showAlert {
    AlertView()
        .accessibilityFocused($isAlertFocused)
}
```

### Navigation order incorrect
```swift
// ✅ Force specific VoiceOver reading order
VStack {
    Text("Price: $9.99")
        .accessibilitySortPriority(2)
    Text("Product name")
        .accessibilitySortPriority(1)  // read first despite visual order
}
```

---

## CATEGORY 7 — TRAITS & ROLES

```swift
// Mark decorative images (VoiceOver skips them)
Image("decorative-background")
    .accessibilityHidden(true)

// Mark as header for navigation shortcuts
Text("Section Title")
    .accessibilityAddTraits(.isHeader)

// Mark as selected state
Button("Tab Item") { select() }
    .accessibilityAddTraits(isSelected ? .isSelected : [])

// Mark as static text (not interactive)
Text("Read-only value")
    .accessibilityAddTraits(.isStaticText)
```

---

## STEP 2 — AUDIT WITH XCODE TOOLS

```bash
# Run accessibility audit in Xcode Simulator:
# Simulator → Features → Accessibility Inspector
# → Audit tab → Run Audit

# Or in XCUITest:
func testAccessibility() throws {
    let app = XCUIApplication()
    app.launch()
    try app.performAccessibilityAudit()
}
```

---

## REPORT FORMAT

```
## ♿ iOS Accessibility Report
**File:** [file name]
**Total Findings:** [N]

### 🔴 CRITICAL (blocks VoiceOver users)
**[Issue name]**
- Line: [N]
- Code: `[problematic code]`
- Issue: [what is wrong]
- Fix: [how to fix]

### 🟠 HIGH (Dynamic Type / motor)
...

### 🟡 MEDIUM (contrast / reduce motion)
...
```

Report all findings in Turkish.
