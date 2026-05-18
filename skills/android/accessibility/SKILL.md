---
name: android-accessibility
description: Implement Android accessibility support — TalkBack labels, content descriptions,
             touch target sizes, font scaling, reduce motion, color contrast, and audit tools.
             Covers both Jetpack Compose and XML/View-based layouts.
context: fork
argument-hint: "[file path or feature to make accessible]"
---

# Android Accessibility

**Task:** $ARGUMENTS

---

## STEP 1 — READ THE TARGET FILE

Read the specified file. Then check all categories below.

---

## CATEGORY 1 — TALKBACK LABELS (CONTENT DESCRIPTIONS)

### Missing contentDescription on icon-only interactive elements
```kotlin
// ❌ TalkBack reads "button" with no context
IconButton(onClick = { deleteItem() }) {
    Icon(Icons.Default.Delete, contentDescription = null)
}

// ✅ Fix
IconButton(onClick = { deleteItem() }) {
    Icon(Icons.Default.Delete, contentDescription = "Delete item")
}
```

### Decorative images should be hidden
```kotlin
// ❌ TalkBack reads decorative image path
Image(
    painter = painterResource(id = R.drawable.decorative_bg),
    contentDescription = "background image"  // distracts TalkBack users
)

// ✅ Mark as decorative (null = hidden from TalkBack)
Image(
    painter = painterResource(id = R.drawable.decorative_bg),
    contentDescription = null
)
```

### Grouping related elements
```kotlin
// ❌ TalkBack reads "Profile photo", "John Doe", "Active" separately
Row {
    Image(...)
    Text("John Doe")
    Text("Active")
}

// ✅ Merge into one semantic node
Row(
    modifier = Modifier.semantics(mergeDescendants = true) {}
) {
    Image(painter = ..., contentDescription = null)
    Text("John Doe")
    Text("Active")
}
// TalkBack reads: "John Doe, Active"
```

### Custom actions (replacing swipe gestures)
```kotlin
// ✅ Expose swipe actions to TalkBack
Modifier.semantics {
    customActions = listOf(
        CustomAccessibilityAction("Delete") { deleteItem(); true },
        CustomAccessibilityAction("Share") { shareItem(); true }
    )
}
```

---

## CATEGORY 2 — FONT SCALING (SP UNITS)

### Hardcoded dp font sizes
```kotlin
// ❌ Does not scale with system font size
Text("Title", fontSize = 18.dp)  // dp does not scale

// ✅ Always use sp for text
Text("Title", fontSize = 18.sp)
// Or use MaterialTheme typography (already sp-based):
Text("Title", style = MaterialTheme.typography.titleLarge)
```

### Fixed-height containers that clip text
```kotlin
// ❌ Clips text when user has large font scale
Box(modifier = Modifier.height(48.dp)) {
    Text(longDescription)
}

// ✅ Allow flexible height with minimum
Box(modifier = Modifier.heightIn(min = 48.dp)) {
    Text(longDescription)
}
```

### Line limit that truncates at accessibility sizes
```kotlin
// ❌ Always truncates
Text(description, maxLines = 2, overflow = TextOverflow.Ellipsis)

// ✅ Remove limit at large font scales
val fontScale = LocalDensity.current.fontScale
Text(
    description,
    maxLines = if (fontScale > 1.5f) Int.MAX_VALUE else 2,
    overflow = if (fontScale > 1.5f) TextOverflow.Clip else TextOverflow.Ellipsis
)
```

---

## CATEGORY 3 — TOUCH TARGETS

### Targets smaller than 48×48dp
```kotlin
// ❌ Small icon with no padding
Icon(
    imageVector = Icons.Default.Close,
    contentDescription = "Close",
    modifier = Modifier.size(16.dp)  // too small
)

// ✅ Minimum 48×48dp touch target
Icon(
    imageVector = Icons.Default.Close,
    contentDescription = "Close",
    modifier = Modifier
        .size(16.dp)
        .minimumInteractiveComponentSize()  // adds padding to meet 48dp
)

// Or wrap in IconButton (44dp minimum built-in):
IconButton(onClick = { dismiss() }) {
    Icon(Icons.Default.Close, contentDescription = "Close")
}
```

---

## CATEGORY 4 — REDUCE MOTION

### Animations that cause vestibular issues
```kotlin
// ❌ Always animates regardless of user preference
val scale by animateFloatAsState(if (expanded) 1f else 0.8f)

// ✅ Respect system animation scale
val animationScale = Settings.Global.getFloat(
    LocalContext.current.contentResolver,
    Settings.Global.ANIMATOR_DURATION_SCALE,
    1f
)
val animationsEnabled = animationScale > 0f

val scale by animateFloatAsState(
    targetValue = if (expanded) 1f else 0.8f,
    animationSpec = if (animationsEnabled) spring() else snap()
)
```

### Auto-playing videos
```kotlin
// ✅ Check ANIMATOR_DURATION_SCALE before auto-play
val context = LocalContext.current
LaunchedEffect(Unit) {
    val scale = Settings.Global.getFloat(
        context.contentResolver,
        Settings.Global.ANIMATOR_DURATION_SCALE,
        1f
    )
    if (scale > 0f) player.play()
}
```

---

## CATEGORY 5 — COLOR & CONTRAST

### Contrast ratio requirements (WCAG AA)
- Normal text (<18sp): 4.5:1 minimum
- Large text (≥18sp bold or ≥24sp): 3:1 minimum
- UI components (buttons, inputs, icons): 3:1 minimum

```kotlin
// Check contrast in Android Studio:
// Layout Inspector → Accessibility Scanner
// Or use Accessibility Scanner app on device
```

### Color-only information
```kotlin
// ❌ Only color distinguishes states (fails for color-blind users)
Box(modifier = Modifier.background(if (isOnline) Color.Green else Color.Red))

// ✅ Add icon or shape in addition to color
Row {
    Box(
        modifier = Modifier
            .size(8.dp)
            .background(if (isOnline) Color.Green else Color.Red, CircleShape)
    )
    Icon(
        imageVector = if (isOnline) Icons.Default.Check else Icons.Default.Close,
        contentDescription = if (isOnline) "Online" else "Offline",
        tint = if (isOnline) Color.Green else Color.Red
    )
}
```

---

## CATEGORY 6 — FOCUS MANAGEMENT

### Focus not moved to modal / dialog content
```kotlin
// ✅ Request focus when dialog appears
val focusRequester = remember { FocusRequester() }

if (showDialog) {
    Dialog(onDismissRequest = { showDialog = false }) {
        DialogContent(
            modifier = Modifier
                .focusRequester(focusRequester)
                .focusable()
        )
    }
    LaunchedEffect(Unit) {
        focusRequester.requestFocus()
    }
}
```

### Incorrect TalkBack reading order
```kotlin
// ✅ Use traversalIndex to control TalkBack reading order
Column {
    Text("Price: $9.99", modifier = Modifier.semantics { traversalIndex = 2f })
    Text("Product", modifier = Modifier.semantics { traversalIndex = 1f })  // read first
}
```

---

## CATEGORY 7 — ROLES & STATES

```kotlin
// Mark as heading for TalkBack navigation
Text("Section Title", modifier = Modifier.semantics { heading() })

// Mark as selected (toggles announcement)
FilterChip(
    selected = isSelected,
    modifier = Modifier.semantics { selected = isSelected }
)

// Announce state changes (e.g., loading complete)
val isLoading by viewModel.isLoading.collectAsState()
LaunchedEffect(isLoading) {
    if (!isLoading) {
        // Announce to TalkBack
    }
}
Box(modifier = Modifier.semantics {
    if (isLoading) {
        stateDescription = "Loading"
    } else {
        stateDescription = "Content loaded"
        liveRegion = LiveRegionMode.Polite
    }
})
```

---

## CATEGORY 8 — MISSING TESTTAG (COMPOSE)

```kotlin
// ❌ Compose test and accessibility tools can't find the button
Button(onClick = { submit() }) { Text("Submit") }

// ✅ Add testTag for both UI tests and accessibility scanning
Button(
    onClick = { submit() },
    modifier = Modifier.testTag("submit_button")
) {
    Text("Submit")
}
```

---

## STEP 2 — AUDIT WITH ANDROID TOOLS

```kotlin
// XCUITest equivalent: Compose semantic testing
@Test
fun verifyContentDescriptions() {
    composeTestRule.setContent { HomeScreen() }
    // Check that icon buttons have descriptions
    composeTestRule
        .onNodeWithTag("delete_button")
        .assert(hasContentDescription("Delete item"))
}
```

```bash
# Run Accessibility Scanner APK on device:
# Install: Google Play → Accessibility Scanner
# Tap the blue check button → scan the screen → review findings

# Or via Firebase Test Lab (automated accessibility checks):
gcloud firebase test android run \
  --type robo \
  --app app-release.apk \
  --robo-script robo_script.json \
  --device model=Pixel8,version=34
```

---

## REPORT FORMAT

```
## ♿ Android Accessibility Report
**File:** [file name]
**Total Findings:** [N]

### 🔴 CRITICAL (blocks TalkBack users)
**[Issue name]**
- Line: [N]
- Code: `[problematic code]`
- Issue: [what is wrong]
- Fix: [how to fix]

### 🟠 HIGH (font scaling / touch targets)
...

### 🟡 MEDIUM (contrast / reduce motion)
...
```

Report all findings in Turkish.
