---
name: memory-management
description: Memory leak detection and prevention for iOS (ARC, retain cycles, Instruments) and
             Android (Context leaks, ViewModel leaks, LeakCanary). Includes detection workflow,
             common patterns, and fix templates.
---

# Memory Management

## The Rule

**Every object must have exactly one owner. Closures capture strongly by default — always ask: does this need to outlive its owner?**

---

## iOS — ARC and Retain Cycles

### Common Leak Patterns

#### 1. Strong self in closures

```swift
// LEAK — ViewModel holds closure, closure holds ViewModel → cycle
viewModel.onLoad = {
    self.update()       // strong capture
}

// FIX — weak capture
viewModel.onLoad = { [weak self] in
    self?.update()
}
```

#### 2. Timer / NotificationCenter not invalidated

```swift
// LEAK
class MyViewController: UIViewController {
    var timer: Timer?

    override func viewDidLoad() {
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            self.tick()     // strong capture of self
        }
    }
    // timer never invalidated → ViewController never deallocated
}

// FIX
deinit {
    timer?.invalidate()
    NotificationCenter.default.removeObserver(self)
}
// And use weak self in timer closure
```

#### 3. Delegate declared strong

```swift
// LEAK
class MyService {
    var delegate: MyDelegate?   // strong → parent holds child, child holds parent
}

// FIX
class MyService {
    weak var delegate: MyDelegate?
}
```

#### 4. Coordinator / parent-child retain cycle

```swift
// LEAK — parent holds child, child holds parent via closure
class ParentCoordinator {
    var child: ChildCoordinator?

    func startChild() {
        let child = ChildCoordinator()
        child.onFinish = { self.removeChild() }  // strong self
        self.child = child
    }
}

// FIX
child.onFinish = { [weak self] in self?.removeChild() }
```

### Detection with Instruments

**Workflow:**
1. Xcode → Product → Profile (⌘I)
2. Select **Leaks** instrument
3. Run the app, navigate through the screens you suspect
4. Trigger allocations by pushing/popping the screen 5-10 times
5. Check the **Leaks** track for red marks
6. Select a leak → **Call Tree** → "Hide System Libraries" → find your class

**Memory Graph Debugger (faster for development):**
1. Run app in simulator
2. Debug navigator → Memory button (or Debug → Memory Graph)
3. Look for objects that should not exist (e.g., `HomeViewController` appears 5 times)
4. Click an instance → see reference chain on the right

**`deinit` sanity check — add during development:**
```swift
deinit {
    print("✅ \(Self.self) deallocated")
}
```
If this never prints after navigating away, there is a leak.

### Checklist — iOS memory

- [ ] All closure captures use `[weak self]` or `[unowned self]` (prefer weak)
- [ ] All delegate properties are `weak`
- [ ] Timer and NotificationCenter observers removed in `deinit`
- [ ] Coordinator child references cleared when child finishes
- [ ] No `[unowned self]` in async contexts (async functions can outlive the object)
- [ ] Run Instruments Leaks on main user flows before each release

---

## Android — Context and ViewModel Leaks

### Common Leak Patterns

#### 1. Static reference to Context or View

```kotlin
// LEAK
object ImageLoader {
    private var context: Context? = null  // static hold → Activity never GC'd

    fun init(context: Context) {
        this.context = context
    }
}

// FIX — use ApplicationContext for singletons
object ImageLoader {
    private lateinit var appContext: Context

    fun init(context: Context) {
        appContext = context.applicationContext
    }
}
```

#### 2. Non-static inner class holding Activity reference

```kotlin
// LEAK — inner class implicitly holds outer class reference
class MyActivity : AppCompatActivity() {
    inner class MyHandler : Handler(Looper.getMainLooper()) {
        override fun handleMessage(msg: Message) {
            // holds reference to MyActivity
        }
    }
}

// FIX — static nested class + WeakReference
class MyActivity : AppCompatActivity() {
    private class MyHandler(activity: MyActivity) : Handler(Looper.getMainLooper()) {
        private val ref = WeakReference(activity)
        override fun handleMessage(msg: Message) {
            ref.get()?.doSomething()
        }
    }
}
```

#### 3. ViewModel holding Context

```kotlin
// LEAK — ViewModel outlives Activity, holds Activity context
@HiltViewModel
class HomeViewModel @Inject constructor(
    private val context: Context   // BAD — Activity context
) : ViewModel()

// FIX — use Application context via AndroidViewModel or inject strings via ResourceProvider
@HiltViewModel
class HomeViewModel @Inject constructor(
    private val application: Application,   // Application context — safe
    private val resourceProvider: ResourceProvider
) : AndroidViewModel(application)
```

#### 4. Coroutine scope not cancelled

```kotlin
// LEAK — GlobalScope never cancels
GlobalScope.launch {
    fetchData()
}

// FIX — always use viewModelScope / lifecycleScope
viewModelScope.launch {
    fetchData()
}
```

#### 5. Listener / callback not unregistered

```kotlin
// LEAK in Activity/Fragment
override fun onStart() {
    super.onStart()
    locationManager.requestLocationUpdates(provider, 0, 0f, this)
}

// Missing in onStop:
override fun onStop() {
    super.onStop()
    locationManager.removeUpdates(this)   // MUST add this
}
```

### Detection with LeakCanary

**Add to build.gradle.kts (debug only):**
```kotlin
dependencies {
    debugImplementation("com.squareup.leakcanary:leakcanary-android:2.14")
}
```

LeakCanary shows a notification in the status bar when a leak is detected. Tap it to see the reference chain.

**Reading a LeakCanary trace:**
```
┬───
│ GC Root: Thread
│
├─ HandlerThread instance
│    Leaking: NO
│
╰→ MainActivity instance
     Leaking: YES (ObjectWatcher was watching this)
     key = abc123
     retained: 5318 ms
     reason: Activity#mApplication is not null
```
→ Find the first object marked **Leaking: YES** — that is your leak root.

### Detection with Android Studio Profiler

1. Run → Attach Debugger → Profile
2. **Memory** tab → trigger navigation (push/pop screen 5 times)
3. **Heap Dump** button → filter by your package name
4. Look for `Activity`/`Fragment` instances that should not exist after navigation

### Checklist — Android memory

- [ ] No `Activity` / `View` stored in `object` / `companion object` / static fields
- [ ] All `ViewModel` classes use `viewModelScope` — no `GlobalScope`
- [ ] `ViewModel` never holds `Activity` context (Application context only)
- [ ] Listeners/callbacks unregistered in lifecycle counterpart (`onStop` / `onDestroyView`)
- [ ] LeakCanary added to debug dependencies and shows zero leaks on main flows
- [ ] No anonymous inner classes capturing `Activity`/`Fragment` implicitly

---

## Rules

- **`[weak self]` is the default** for closure captures in iOS — use `unowned` only when lifetime is guaranteed and you can explain why
- **`applicationContext` is the default** for singletons in Android — never store `Activity` context beyond its lifecycle
- **Profiling is part of done** — run one Instruments/Profiler session before closing any feature that introduces new UI or background work
