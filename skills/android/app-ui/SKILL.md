---
name: android-app-ui
description: Create or edit Android UI components following Material Design 3 (Material You).
             Covers dynamic color, type scale, layout, native components, icons, dark mode,
             adaptive layouts, and Compose patterns. Applies to any Android app.
context: fork
argument-hint: "[describe the screen or component to build]"
---

# Android UI — Material Design 3 (Material You)

**Task:** $ARGUMENTS

---

## PRINCIPLE

> Use Material 3. Android users expect Material You — dynamic color, expressive components, and adaptive layouts. Add custom styling only to differentiate the brand, not to replace the system.

---

## 1 — COLOR SYSTEM

### Material 3 color roles — never hardcode hex values

```kotlin
// ✅ Always use MaterialTheme color roles
MaterialTheme.colorScheme.primary          // brand color, primary actions
MaterialTheme.colorScheme.onPrimary        // text/icons on primary
MaterialTheme.colorScheme.primaryContainer // tinted container (chips, FAB)
MaterialTheme.colorScheme.onPrimaryContainer

MaterialTheme.colorScheme.secondary        // less prominent actions
MaterialTheme.colorScheme.secondaryContainer

MaterialTheme.colorScheme.tertiary         // complementary accent

MaterialTheme.colorScheme.surface          // card, sheet, dialog backgrounds
MaterialTheme.colorScheme.surfaceVariant   // slightly tinted surface
MaterialTheme.colorScheme.onSurface
MaterialTheme.colorScheme.onSurfaceVariant // secondary text on surface

MaterialTheme.colorScheme.background       // screen background
MaterialTheme.colorScheme.error            // error states
MaterialTheme.colorScheme.outline          // borders, dividers
MaterialTheme.colorScheme.outlineVariant   // subtle borders

// ❌ Never hardcode
Box(modifier = Modifier.background(Color(0xFF3388D9)))  // breaks dark mode + dynamic color
```

### Dynamic Color (Material You — Android 12+)
```kotlin
// Theme.kt — enable dynamic color automatically
@Composable
fun AppTheme(darkTheme: Boolean = isSystemInDarkTheme(), content: @Composable () -> Unit) {
    val colorScheme = when {
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.S -> {
            val context = LocalContext.current
            if (darkTheme) dynamicDarkColorScheme(context) else dynamicLightColorScheme(context)
        }
        darkTheme -> darkColorScheme()
        else -> lightColorScheme()
    }
    MaterialTheme(colorScheme = colorScheme, typography = AppTypography, content = content)
}
```

### Custom seed color (fallback for Android < 12)
```kotlin
// Generates a full M3 color scheme from a single brand color
private val LightColors = lightColorScheme(
    primary = Color(0xFF3388D9),
    // Let Material generate the rest — don't manually set all roles
)
```

---

## 2 — TYPOGRAPHY

### Material 3 type scale — never hardcode sp sizes directly

```kotlin
// ✅ Semantic type styles — use these in Text()
MaterialTheme.typography.displayLarge    // 57sp — hero numbers, splash
MaterialTheme.typography.displayMedium   // 45sp
MaterialTheme.typography.displaySmall    // 36sp
MaterialTheme.typography.headlineLarge   // 32sp — page titles
MaterialTheme.typography.headlineMedium  // 28sp
MaterialTheme.typography.headlineSmall   // 24sp — section titles
MaterialTheme.typography.titleLarge      // 22sp — top app bar
MaterialTheme.typography.titleMedium     // 16sp semibold — card titles
MaterialTheme.typography.titleSmall      // 14sp semibold
MaterialTheme.typography.bodyLarge       // 16sp — primary body text
MaterialTheme.typography.bodyMedium      // 14sp — secondary body
MaterialTheme.typography.bodySmall       // 12sp — captions
MaterialTheme.typography.labelLarge      // 14sp — button labels
MaterialTheme.typography.labelMedium     // 12sp — chip labels
MaterialTheme.typography.labelSmall      // 11sp — overlines, tags

// Usage
Text("42°C", style = MaterialTheme.typography.displaySmall)
Text("Temperature", style = MaterialTheme.typography.titleMedium)

// ✅ Custom font — define in Typography object, not inline
val AppTypography = Typography(
    bodyLarge = TextStyle(fontFamily = InterFontFamily, fontSize = 16.sp, lineHeight = 24.sp),
    // Only override what differs from M3 defaults
)

// ❌ Never
Text("Hello", fontSize = 17.sp, fontWeight = FontWeight.Bold)  // bypasses type scale
```

---

## 3 — LAYOUT & SPACING

```kotlin
// Standard spacing scale (multiples of 4dp)
// 4.dp  — tight icon gap
// 8.dp  — between related items
// 12.dp — medium-small
// 16.dp — card internal padding, screen horizontal margin
// 24.dp — between sections inside a card
// 32.dp — between major screen sections

// ✅ Screen edge-to-edge
enableEdgeToEdge()  // in Activity.onCreate, before setContent

// ✅ Handle window insets in Compose
Scaffold(
    modifier = Modifier.fillMaxSize()
) { paddingValues ->
    Column(modifier = Modifier.padding(paddingValues)) { ... }
}

// ✅ Minimum touch target: 48×48dp
// Most M3 components (Button, IconButton, Chip) meet this automatically.
// For custom elements:
Box(modifier = Modifier.minimumInteractiveComponentSize())
```

---

## 4 — NATIVE COMPONENTS

### Buttons
```kotlin
Button(onClick = { save() }) { Text("Save") }                        // primary
FilledTonalButton(onClick = { secondary() }) { Text("Secondary") }   // tonal
OutlinedButton(onClick = { cancel() }) { Text("Cancel") }            // outlined
TextButton(onClick = { skip() }) { Text("Skip") }                    // text
IconButton(onClick = { delete() }) {
    Icon(Icons.Default.Delete, contentDescription = "Delete")
}
FloatingActionButton(onClick = { add() }) {
    Icon(Icons.Default.Add, contentDescription = "Add")
}
```

### Top App Bar
```kotlin
// Simple
TopAppBar(title = { Text("Screen Title") })

// With back button
TopAppBar(
    title = { Text("Detail") },
    navigationIcon = {
        IconButton(onClick = { navController.popBackStack() }) {
            Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Back")
        }
    }
)

// Collapsible (for scrollable content)
LargeTopAppBar(
    title = { Text("Section") },
    scrollBehavior = TopAppBarDefaults.exitUntilCollapsedScrollBehavior(rememberTopAppBarState())
)
```

### Cards
```kotlin
// Filled card (default elevation)
Card(modifier = Modifier.fillMaxWidth()) {
    Column(modifier = Modifier.padding(16.dp)) { ... }
}

// Outlined card (no elevation, border instead)
OutlinedCard(modifier = Modifier.fillMaxWidth()) { ... }

// Elevated card
ElevatedCard(modifier = Modifier.fillMaxWidth()) { ... }
```

### Input
```kotlin
// Filled (default M3 style)
OutlinedTextField(
    value = text,
    onValueChange = { text = it },
    label = { Text("Email") },
    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Email),
    singleLine = true,
    isError = !isValid,
    supportingText = { if (!isValid) Text("Invalid email") }
)
```

### Selection
```kotlin
// Chips (filter, input, suggestion)
FilterChip(selected = isSelected, onClick = { toggle() }, label = { Text("Option") })
AssistChip(onClick = { }, label = { Text("Suggestion") })

// Segmented buttons
SingleChoiceSegmentedButtonRow {
    options.forEachIndexed { index, option ->
        SegmentedButton(
            selected = selectedIndex == index,
            onClick = { selectedIndex = index },
            shape = SegmentedButtonDefaults.itemShape(index, options.size)
        ) { Text(option) }
    }
}
```

### Lists
```kotlin
LazyColumn {
    items(items, key = { it.id }) { item ->
        ListItem(
            headlineContent = { Text(item.title) },
            supportingContent = { Text(item.subtitle) },
            leadingContent = { Icon(item.icon, contentDescription = null) },
            trailingContent = { IconButton(onClick = { }) { Icon(Icons.Default.ChevronRight, null) } }
        )
        HorizontalDivider()
    }
}
```

### Bottom sheets and dialogs
```kotlin
// Modal bottom sheet
ModalBottomSheet(onDismissRequest = { showSheet = false }) {
    Column(modifier = Modifier.padding(16.dp)) { ... }
}

// Alert dialog
AlertDialog(
    onDismissRequest = { showDialog = false },
    title = { Text("Confirm") },
    text = { Text("Are you sure?") },
    confirmButton = { TextButton(onClick = { confirm(); showDialog = false }) { Text("Confirm") } },
    dismissButton = { TextButton(onClick = { showDialog = false }) { Text("Cancel") } }
)
```

### Snackbar
```kotlin
val snackbarHostState = remember { SnackbarHostState() }

Scaffold(snackbarHost = { SnackbarHost(snackbarHostState) }) { ... }

// Show
LaunchedEffect(error) {
    error?.let { snackbarHostState.showSnackbar(it.message) }
}
```

---

## 5 — ICONS

```kotlin
// ✅ Material Icons — prefer over custom drawables for standard actions
Icon(Icons.Default.Add, contentDescription = "Add")
Icon(Icons.Default.Delete, contentDescription = "Delete")
Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Back")
Icon(Icons.Outlined.Settings, contentDescription = "Settings")  // Outlined for nav

// Extended icon pack (add dependency: material-icons-extended)
Icon(Icons.Default.Favorite, contentDescription = null)

// Custom drawable
Icon(painterResource(R.drawable.ic_custom), contentDescription = "Custom")

// Tint via LocalContentColor (inherits from parent)
Icon(Icons.Default.Star, contentDescription = null, tint = MaterialTheme.colorScheme.primary)
```

---

## 6 — DARK MODE

```kotlin
// ✅ Automatic with MaterialTheme color roles — no manual handling needed

// Preview both
@Preview(uiMode = Configuration.UI_MODE_NIGHT_YES)
@Preview(uiMode = Configuration.UI_MODE_NIGHT_NO)
@Composable
fun ScreenPreview() { AppTheme { MyScreen() } }

// Access current mode when needed
val isDark = isSystemInDarkTheme()
```

---

## 7 — LOADING, EMPTY & ERROR STATES

```kotlin
// Loading
Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
    CircularProgressIndicator()
}

// Linear progress (determinate)
LinearProgressIndicator(progress = { uploadProgress }, modifier = Modifier.fillMaxWidth())

// Empty state
Column(
    modifier = Modifier.fillMaxSize(),
    horizontalAlignment = Alignment.CenterHorizontally,
    verticalArrangement = Arrangement.Center
) {
    Icon(Icons.Outlined.Inbox, contentDescription = null,
        modifier = Modifier.size(64.dp), tint = MaterialTheme.colorScheme.onSurfaceVariant)
    Spacer(Modifier.height(16.dp))
    Text("No items yet", style = MaterialTheme.typography.titleMedium)
    Text("Add your first item to get started.",
        style = MaterialTheme.typography.bodyMedium,
        color = MaterialTheme.colorScheme.onSurfaceVariant)
}

// Error with retry
Column( ... ) {
    Icon(Icons.Outlined.ErrorOutline, ...)
    Text("Something went wrong", style = MaterialTheme.typography.titleMedium)
    Text(error.message ?: "Unknown error", ...)
    Spacer(Modifier.height(16.dp))
    Button(onClick = retry) { Text("Try Again") }
}
```

---

## 8 — NAVIGATION PATTERNS

| Scenario | Use |
|----------|-----|
| 2–5 top-level sections | `NavigationBar` (bottom) |
| 6+ sections or tablet | `NavigationRail` or `NavigationDrawer` |
| Linear drill-down | `NavHost` + `composable()` routes |
| Temporary content | `ModalBottomSheet` |
| Confirmation | `AlertDialog` |

```kotlin
// Bottom navigation (≤ 5 destinations)
NavigationBar {
    destinations.forEach { dest ->
        NavigationBarItem(
            selected = currentRoute == dest.route,
            onClick = { navController.navigate(dest.route) },
            icon = { Icon(dest.icon, contentDescription = dest.label) },
            label = { Text(dest.label) }
        )
    }
}
```

---

## CHECKLIST — before delivering any UI

```
☐ All colors: MaterialTheme.colorScheme roles (no hardcoded hex)
☐ All text: MaterialTheme.typography styles (no hardcoded sp)
☐ Dynamic color: enabled in Theme.kt for Android 12+
☐ Dark mode: verified with @Preview(uiMode = UI_MODE_NIGHT_YES)
☐ Edge-to-edge: enableEdgeToEdge() in Activity, Scaffold handles insets
☐ All tappable elements: ≥ 48dp (most M3 components handle this)
☐ Loading state present
☐ Empty and error states present
☐ contentDescription set on all Icon() calls (null only for decorative)
☐ LazyList items have key = { it.id } for efficient recomposition
```
