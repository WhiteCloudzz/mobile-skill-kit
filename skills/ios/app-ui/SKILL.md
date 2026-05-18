---
name: ios-app-ui
description: Create or edit iOS UI components following Apple Human Interface Guidelines (HIG).
             Covers adaptive colors, Dynamic Type, layout, native components, SF Symbols,
             dark mode, haptics, and animations. Applies to any iOS app.
context: fork
argument-hint: "[describe the screen or component to build]"
---

# iOS UI — Apple Human Interface Guidelines

**Task:** $ARGUMENTS

---

## PRINCIPLE

> Use the platform. iOS users expect iOS apps to feel native. Fight the platform only when there is a clear product reason.

---

## 1 — COLORS

### Always use semantic / adaptive colors — never hardcode hex

```swift
// ✅ System semantic colors — adapt to light/dark automatically
Color.primary                                    // main text
Color.secondary                                  // secondary text
Color(.systemBackground)                         // page background
Color(.secondarySystemBackground)                // card background
Color(.tertiarySystemBackground)                 // nested surface
Color(.systemGroupedBackground)                  // settings-style page
Color(.secondarySystemGroupedBackground)         // cell inside grouped page
Color.accentColor                                // tint — set once at root via Assets AccentColor

// ✅ Custom brand color — always define with dark variant in Assets.xcassets
Color("BrandPrimary")   // Any / Dark Appearance in color set

// ✅ Set tint once at app root
WindowGroup { RootView() }.tint(Color("BrandPrimary"))

// ❌ Never hardcode — breaks dark mode
Text("Hello").foregroundStyle(Color(red: 0.2, green: 0.55, blue: 0.85))
```

---

## 2 — TYPOGRAPHY

### Use Dynamic Type — never hardcode font sizes

```swift
// ✅ Semantic styles — scale with user's accessibility text size
Text("Page Title").font(.largeTitle)        // 34pt default
Text("Section").font(.title2)               // 22pt
Text("Card Title").font(.headline)          // 17pt semibold
Text("Body copy").font(.body)               // 17pt
Text("Secondary info").font(.subheadline)   // 15pt
Text("Metadata").font(.caption)             // 12pt

// ✅ Custom font with Dynamic Type scaling
Text("Value").font(.custom("Inter-Regular", size: 17, relativeTo: .body))

// ✅ Design + weight — works iOS 16+
Text("42°").font(.system(.largeTitle, design: .rounded, weight: .light))

// ❌ .fontDesign() is iOS 16.1+ only — prefer the combined .system() form above

// ❌ Never hardcode size — does not scale with accessibility settings
Text("Hello").font(.system(size: 17))
```

---

## 3 — LAYOUT & SPACING

```swift
// Standard spacing scale (multiples of 4pt)
// 4 — separator gap
// 8 — tight internal spacing
// 12 — medium-small
// 16 — card internal padding (most common)
// 20 — screen horizontal margins
// 24 — between sections inside a card
// 32 — between major sections on screen

VStack(spacing: 16) { }
HStack(spacing: 12) { }

// ✅ Screen margins
.padding(.horizontal, 20)

// ✅ Minimum touch target: 44×44pt
Button { } label: {
    Image(systemName: "trash").font(.title3).padding(12)
}
.contentShape(Rectangle())

// ✅ Keyboard avoidance
ScrollView { content }
    .scrollDismissesKeyboard(.interactively)
```

---

## 4 — NATIVE COMPONENTS

### Lists and forms
```swift
// Grouped list (Settings-style)
Form {
    Section("Account") {
        LabeledContent("Email", value: user.email)
        Toggle("Notifications", isOn: $enabled)
        NavigationLink("Privacy") { PrivacyView() }
    }
    Section("Danger Zone") {
        Button("Delete Account", role: .destructive) { confirmDelete() }
    }
}

// Inset grouped list
List(items) { item in ItemRow(item: item) }
    .listStyle(.insetGrouped)
```

### Buttons
```swift
Button("Save") { save() }.buttonStyle(.borderedProminent)     // primary
Button("Cancel") { cancel() }.buttonStyle(.bordered)          // secondary
Button("Delete", role: .destructive) { delete() }             // destructive
Label("Add", systemImage: "plus")                             // icon + label
```

### Sheets, dialogs, and overlays
```swift
// Bottom sheet with detents (iOS 16+)
.sheet(isPresented: $show) {
    DetailView()
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
}

// ✅ Confirmations — use confirmationDialog, NOT alert
.confirmationDialog("Delete item?", isPresented: $showDelete, titleVisibility: .visible) {
    Button("Delete", role: .destructive) { delete() }
    Button("Cancel", role: .cancel) { }
}

// Context menu
.contextMenu {
    Button { share() } label: { Label("Share", systemImage: "square.and.arrow.up") }
    Divider()
    Button(role: .destructive) { delete() } label: { Label("Delete", systemImage: "trash") }
}
```

### Text fields
```swift
TextField("Email", text: $email)
    .textInputAutocapitalization(.never)
    .autocorrectionDisabled()
    .keyboardType(.emailAddress)
    .textContentType(.emailAddress)

SecureField("Password", text: $password)
    .textContentType(.currentPassword)
```

---

## 5 — SF SYMBOLS

```swift
// ✅ Always prefer SF Symbols over custom icons
Image(systemName: "star.fill")
    .symbolRenderingMode(.hierarchical)   // depth via opacity layers
    .foregroundStyle(.yellow)

// Scale
Image(systemName: "bell").imageScale(.large)

// Animation (iOS 17+)
Image(systemName: "heart.fill")
    .symbolEffect(.bounce, value: liked)

// Variable color (signal / progress)
Image(systemName: "wifi", variableValue: signalStrength)

// ✅ Size via .font, never .frame
Image(systemName: "trash").font(.title2)      // ✅
Image(systemName: "trash").frame(width: 24)   // ❌
```

---

## 6 — DARK MODE

```swift
// ✅ Automatic with semantic colors — no manual handling needed

// ✅ Preview both modes
#Preview("Dark") { ContentView().preferredColorScheme(.dark) }
#Preview("Light") { ContentView().preferredColorScheme(.light) }

// Access current mode when needed
@Environment(\.colorScheme) private var colorScheme
```

---

## 7 — LOADING, EMPTY & ERROR STATES

```swift
// Loading
ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)

// Empty state (iOS 17+)
if #available(iOS 17, *) {
    ContentUnavailableView(
        "No Items",
        systemImage: "tray",
        description: Text("Add your first item to get started.")
    )
} else {
    VStack(spacing: 12) {
        Image(systemName: "tray").font(.system(size: 48)).foregroundStyle(Color(.secondaryLabel))
        Text("No Items").font(.headline)
        Text("Add your first item to get started.").font(.subheadline).foregroundStyle(Color(.secondaryLabel))
    }
}

// Error with retry
ContentUnavailableView {
    Label("Something went wrong", systemImage: "exclamationmark.triangle")
} description: {
    Text(error.localizedDescription)
} actions: {
    Button("Try Again") { retry() }.buttonStyle(.borderedProminent)
}
```

---

## 8 — HAPTICS

```swift
// Selection change (picker, tab switch)
UISelectionFeedbackGenerator().selectionChanged()

// Button tap
UIImpactFeedbackGenerator(style: .light).impactOccurred()  // .light .medium .heavy

// Result feedback
UINotificationFeedbackGenerator().notificationOccurred(.success)  // .warning .error
```

---

## 9 — ANIMATIONS

```swift
// ✅ Spring — feels native
withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { isExpanded = true }

// iOS 17+ presets
.animation(.snappy, value: isSelected)
.animation(.bouncy, value: isExpanded)

// Symbol effect (iOS 17+)
Image(systemName: "bell.fill").symbolEffect(.bounce, value: count)

// Transition
if isVisible {
    Card().transition(.move(edge: .bottom).combined(with: .opacity))
}

// ✅ Always respect reduce motion
@Environment(\.accessibilityReduceMotion) var reduceMotion
.animation(reduceMotion ? .none : .spring(), value: isExpanded)
```

---

## 10 — NAVIGATION PATTERNS

| Scenario | Use |
|----------|-----|
| Linear drill-down | `NavigationStack` + `.navigationDestination` |
| Parallel sections | `TabView` (max 5 tabs) |
| Temporary task | `.sheet` with `.medium`/`.large` detent |
| Destructive confirm | `.confirmationDialog` |
| Full-screen flow | `.fullScreenCover` |

---

## CHECKLIST — before delivering any UI

```
☐ All text: Dynamic Type styles (no hardcoded pt sizes)
☐ All colors: semantic/adaptive (no hardcoded hex)
☐ Dark mode: verified in Preview
☐ All tappable elements: ≥ 44×44pt
☐ Loading state present
☐ Empty and error states present
☐ Destructive actions: confirmationDialog, not Alert
☐ SF Symbols used where applicable
☐ Icon-only buttons: accessibilityLabel set
☐ Animations: reduceMotion respected
```
