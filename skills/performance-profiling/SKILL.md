---
name: performance-profiling
description: Performance profiling workflow for iOS (Instruments) and Android (Profiler).
             Covers frame drops, slow startup, memory pressure, energy impact, and how to
             interpret profiler output to find and fix real bottlenecks.
---

# Performance Profiling

## The Rule

**Measure before optimizing. Never guess where the bottleneck is — profiling data is the only valid input to a performance fix.**

---

## Performance Baseline — set before adding a feature, check after

| Metric | iOS Target | Android Target |
|--------|-----------|----------------|
| Cold start to first frame | < 400ms | < 500ms |
| Warm start | < 200ms | < 300ms |
| Frame rendering | 16ms (60fps) / 8ms (120fps) | 16ms (60fps) |
| Main thread max blocking | < 16ms | < 16ms |
| Memory footprint (mid-use) | < 150MB | < 200MB |
| Battery impact | "Low" in Instruments | No WakeLocks in foreground |

---

## iOS — Instruments

### Launch Instruments

Xcode → Product → Profile (⌘I) → choose template

| Template | When to Use |
|----------|------------|
| **Time Profiler** | Slow UI, janky scrolling, slow operations |
| **Leaks** | Memory leaks |
| **Allocations** | Memory growth, too many object allocations |
| **Core Animation** | Frame drops, offscreen rendering |
| **Energy Log** | Battery drain |
| **Network** | Slow API calls, redundant requests |

### Time Profiler — finding CPU bottlenecks

1. Run Time Profiler → reproduce the slow operation
2. Drag the time range over the slow section
3. **Call Tree** at bottom → check:
   - "Hide System Libraries" ✓
   - "Invert Call Tree" to find hotspots at top
4. Red bars = overloaded main thread

**Reading the output:**
```
Self  %   Total  Symbol
12ms  40%  18ms  HomeViewController.tableView(_:cellForRowAt:)
  8ms  26%       ImageDecoder.decode(_:)     ← bottleneck: decode on main thread
```
→ Move `ImageDecoder.decode` to a background queue.

**Fix pattern: offload work from main thread**
```swift
// SLOW — main thread
func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
    let image = ImageDecoder.decode(data[indexPath.row].imageData)  // blocks main thread
    cell.imageView?.image = image
    return cell
}

// FIX — background decode, main thread update
Task.detached(priority: .userInitiated) {
    let image = await ImageDecoder.decode(data[indexPath.row].imageData)
    await MainActor.run { cell.imageView?.image = image }
}
```

### Core Animation — fixing frame drops

1. Run Core Animation instrument
2. Look for frames where rendering time exceeds 16ms
3. Check **Debug Options**:
   - "Color Offscreen-Rendered Yellow" — offscreen rendering (expensive)
   - "Color Blended Layers Red" — alpha blending (expensive on scroll)
4. In Xcode Simulator: Debug → Color Blended Layers

**Common fixes:**
```swift
// Offscreen rendering — caused by corner radius + shadows together
view.layer.masksToBounds = true          // forces offscreen
// FIX: use clipsToBounds only where needed, separate shadow from clipped view

// Alpha blending — set opaque when background is solid
cell.backgroundColor = .white
cell.isOpaque = true
```

### Allocations — finding memory growth

1. Run Allocations → navigate through a flow repeatedly (10 times)
2. Check "Growth" column — should stabilize, not keep growing
3. Filter by your class names → count should not accumulate

**Generational analysis:**
- Take snapshot A → do one round trip → snapshot B
- Compare: new allocations that survived = potential leaks

### App Launch Time

```swift
// measure in main AppDelegate / App struct
os_signpost(.begin, log: .default, name: "App Launch")
// ... setup ...
os_signpost(.end, log: .default, name: "App Launch")
```

**Rules for fast launch:**
- No synchronous network in `application(_:didFinishLaunchingWithOptions:)`
- No heavy DB migration on main thread
- Defer non-critical setup (analytics, crash reporting init) after first frame

---

## Android — Profiler

### Open Profiler

Android Studio → View → Tool Windows → Profiler → select your process

Or run: **Run → Profile 'app'**

### CPU Profiler — finding slow code

1. CPU tab → Start recording → reproduce slow operation → Stop
2. Choose **Callstack Sample** for production-like behavior
3. **Flame chart** view:
   - Wide bars = time-consuming functions
   - Find YOUR code (filter by your package name)

**Reading flame chart:**
```
[main thread]
  ├── RecyclerView.onDraw
  │     └── HomeAdapter.onBindViewHolder   ← wide = slow
  │           └── BitmapFactory.decodeFile ← bottleneck: file IO on main thread
```
→ Move `BitmapFactory.decodeFile` to Dispatchers.IO

**Fix pattern:**
```kotlin
// SLOW — main thread IO
override fun onBindViewHolder(holder: ViewHolder, position: Int) {
    val bitmap = BitmapFactory.decodeFile(items[position].imagePath)  // blocks main
    holder.imageView.setImageBitmap(bitmap)
}

// FIX — Coil/Glide handles this, but for custom loading:
viewModelScope.launch {
    val bitmap = withContext(Dispatchers.IO) {
        BitmapFactory.decodeFile(items[position].imagePath)
    }
    holder.imageView.setImageBitmap(bitmap)
}
```

### Detecting main thread violations

```kotlin
// Add to Application.onCreate() in DEBUG builds only
if (BuildConfig.DEBUG) {
    StrictMode.setThreadPolicy(
        StrictMode.ThreadPolicy.Builder()
            .detectAll()
            .penaltyLog()
            .build()
    )
}
```

### Memory Profiler

1. Memory tab → record → navigate through flows
2. Take **Heap Dump** → filter by your package
3. "Shallow Size" = object itself; "Retained Size" = everything it keeps alive
4. Sort by Retained Size descending → find unexpected large retainers

**Red flags:**
- `Activity` count > 1 when only one should exist
- `Bitmap` count keeps growing without clearing
- `ViewModel` count > number of active screens

### Startup profiling — App Startup library

```kotlin
// core/startup/AppInitializer.kt
class AnalyticsInitializer : Initializer<Unit> {
    override fun create(context: Context) {
        // deferred to after first frame via Initializer ordering
        FirebaseApp.initializeApp(context)
    }
    override fun dependencies() = emptyList<Class<out Initializer<*>>>()
}
```

Measure with:
```bash
adb shell am start-activity -W -n com.example/.MainActivity
# reports: ThisTime / TotalTime / WaitTime
```

Target: TotalTime < 500ms cold start.

### Baseline Profiles (Android 7+)

For production apps with >100k users:
```
# Generate with Macrobenchmark:
./gradlew :app:generateBaselineProfile
```
Reduces cold startup by 20-40% by pre-compiling hot code paths.

---

## Profiling Workflow (both platforms)

1. **Identify** — user reports "the app feels slow" → ask WHERE exactly
2. **Reproduce** — create a reliable reproduction (same device, same data)
3. **Profile** — run the appropriate profiler, capture the slow operation
4. **Locate** — find YOUR code in the call tree (filter system libs)
5. **Hypothesize** — one root cause at a time
6. **Fix** — smallest change that addresses root cause
7. **Verify** — re-profile after fix, confirm improvement in numbers
8. **Baseline** — update performance baseline if behavior changed

---

## Rules

- **Never optimize without profiling data first** — "I think this is slow" is not evidence
- **Profile on real devices** — simulator/emulator timing is not representative
- **Profile with release build** (`-O` / R8 enabled) for accurate numbers
- **Fix one thing at a time** — multiple changes make it impossible to know what helped
- **Keep a before/after number** — "reduced frame time from 22ms to 11ms" is a valid fix; "made it faster" is not
