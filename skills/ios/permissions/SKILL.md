---
name: ios-permissions
description: Design and implement iOS app permissions. Covers location, notifications, camera,
             photo library, microphone, biometrics, contacts, calendar, Bluetooth, health,
             motion, speech recognition, and ATT permissions. Includes Info.plist usage
             descriptions, permission status management, denial flow, Settings deep link,
             pre-permission alert, and PermissionManager architecture. Use when adding a
             new permission, designing a permission flow, or handling the denied state.
argument-hint: "[which permission or flow: location, notifications, camera, all permissions, etc.]"
---

# iOS Permission Management Reference

## CORE PRINCIPLES

1. **Don't request permission at startup** — request when the feature requiring it is used
2. **Explain first, then ask** — tell the user why it's needed before the system dialog
3. **Handle all states** — notDetermined / authorized / denied / restricted / limited
4. **Gracefully degrade on denial** — disable the feature, don't force the user
5. **Don't request multiple permissions at once** — wait for one to finish before the next
6. **On denial, redirect to Settings** — `openURL(UIApplication.openSettingsURLString)`

---

## INFO.PLIST USAGE DESCRIPTIONS

A description in `Info.plist` is required for each permission — a missing description means rejection at Apple review.

```xml
<!-- Location -->
<key>NSLocationWhenInUseUsageDescription</key>
<string>Namaz vakitlerini hesaplamak için konumunuz kullanılır.</string>

<key>NSLocationAlwaysAndWhenInUseUsageDescription</key>
<string>Arka planda namaz vakti bildirimi göndermek için konumunuz kullanılır.</string>

<!-- Notifications — no plist description needed, UNUserNotificationCenter API is sufficient -->

<!-- Camera -->
<key>NSCameraUsageDescription</key>
<string>Profil fotoğrafı çekmek için kameraya erişim gereklidir.</string>

<!-- Photo Library -->
<key>NSPhotoLibraryUsageDescription</key>
<string>Profil fotoğrafı seçmek için fotoğraf kütüphanesine erişim gereklidir.</string>

<key>NSPhotoLibraryAddUsageDescription</key>
<string>Paylaşılan içerikleri fotoğraf kütüphanenize kaydetmek için kullanılır.</string>

<!-- Microphone -->
<key>NSMicrophoneUsageDescription</key>
<string>Sesli not kaydetmek için mikrofon erişimi gereklidir.</string>

<!-- Contacts -->
<key>NSContactsUsageDescription</key>
<string>Arkadaşlarınızı uygulamaya davet etmek için rehbere erişim gereklidir.</string>

<!-- Calendar -->
<key>NSCalendarsUsageDescription</key>
<string>Namaz vakitlerini takviminize eklemek için takvim erişimi gereklidir.</string>

<!-- Biometrics (Face ID / Touch ID) -->
<key>NSFaceIDUsageDescription</key>
<string>Uygulamayı güvenli şekilde açmak için Face ID kullanılır.</string>

<!-- Bluetooth -->
<key>NSBluetoothAlwaysUsageDescription</key>
<string>Seccade aksesuarı ile bağlantı için Bluetooth erişimi gereklidir.</string>

<!-- Health -->
<key>NSHealthShareUsageDescription</key>
<string>Oruç takibini sağlık verileriyle senkronize etmek için kullanılır.</string>
<key>NSHealthUpdateUsageDescription</key>
<string>Mindfulness oturumlarını Sağlık uygulamasına kaydetmek için kullanılır.</string>

<!-- Motion & Fitness -->
<key>NSMotionUsageDescription</key>
<string>Adım sayısını takip etmek için hareket sensörlerine erişim gereklidir.</string>

<!-- Speech Recognition -->
<key>NSSpeechRecognitionUsageDescription</key>
<string>Sesli arama için konuşma tanıma kullanılır.</string>

<!-- Local Network -->
<key>NSLocalNetworkUsageDescription</key>
<string>Yerel ağdaki aksesuarlarla bağlantı için kullanılır.</string>

<!-- App Tracking (ATT) -->
<key>NSUserTrackingUsageDescription</key>
<string>Daha alakalı içerik göstermek için anonim kullanım verileri toplanır.</string>
```

---

## PERMISSION MANAGER ARCHITECTURE

```swift
// Centralized permission management — all permissions from a single service
protocol PermissionServiceProtocol {
    func status(for permission: Permission) async -> PermissionStatus
    func request(_ permission: Permission) async -> PermissionStatus
    func openSettings()
}

enum Permission {
    case locationWhenInUse
    case locationAlways
    case notifications(options: UNAuthorizationOptions)
    case camera
    case photoLibrary
    case photoLibraryAdd
    case microphone
    case contacts
    case calendar
    case biometrics
    case bluetooth
    case tracking
    case speechRecognition
    case motion
}

enum PermissionStatus: Equatable {
    case notDetermined   // not yet asked
    case authorized      // full permission
    case limited         // limited permission (e.g. photos)
    case denied          // user denied
    case restricted      // system restriction (parental controls)
}

final class PermissionService: PermissionServiceProtocol {
    func status(for permission: Permission) async -> PermissionStatus {
        switch permission {
        case .locationWhenInUse, .locationAlways: return locationStatus()
        case .notifications:                      return await notificationStatus()
        case .camera:                             return avMediaStatus(for: .video)
        case .microphone:                         return avMediaStatus(for: .audio)
        case .photoLibrary, .photoLibraryAdd:     return photoLibraryStatus()
        case .contacts:                           return contactsStatus()
        case .calendar:                           return calendarStatus()
        case .biometrics:                         return biometricStatus()
        case .bluetooth:                          return bluetoothStatus()
        case .tracking:                           return trackingStatus()
        case .speechRecognition:                  return speechStatus()
        case .motion:                             return motionStatus()
        }
    }

    func request(_ permission: Permission) async -> PermissionStatus {
        switch permission {
        case .locationWhenInUse:            return await requestLocationWhenInUse()
        case .locationAlways:               return await requestLocationAlways()
        case .notifications(let options):   return await requestNotifications(options: options)
        case .camera:                       return await requestAVMedia(for: .video)
        case .microphone:                   return await requestAVMedia(for: .audio)
        case .photoLibrary, .photoLibraryAdd: return await requestPhotoLibrary()
        case .contacts:                     return await requestContacts()
        case .calendar:                     return await requestCalendar()
        case .biometrics:                   return await requestBiometrics()
        case .bluetooth:                    return await requestBluetooth()
        case .tracking:                     return await requestTracking()
        case .speechRecognition:            return await requestSpeech()
        case .motion:                       return await requestMotion()
        }
    }

    func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        Task { @MainActor in
            UIApplication.shared.open(url)
        }
    }
}
```

---

## LOCATION PERMISSION

```swift
import CoreLocation

// PermissionService extension — no CLLocationManagerDelegate conformance
// Delegate is kept in a separate class; PermissionService only uses it
extension PermissionService {
    private static let locationManager: CLLocationManager = {
        let m = CLLocationManager()
        m.delegate = LocationDelegate.shared
        return m
    }()

    func locationStatus() -> PermissionStatus {
        // iOS 14+ — class method deprecated, use instance property
        switch Self.locationManager.authorizationStatus {
        case .notDetermined:                          return .notDetermined
        case .authorizedWhenInUse, .authorizedAlways: return .authorized
        case .denied:                                 return .denied
        case .restricted:                             return .restricted
        @unknown default:                             return .notDetermined
        }
    }

    func requestLocationWhenInUse() async -> PermissionStatus {
        guard Self.locationManager.authorizationStatus == .notDetermined else {
            return locationStatus()
        }
        return await withCheckedContinuation { continuation in
            LocationDelegate.shared.onStatusChange = { continuation.resume(returning: $0) }
            Self.locationManager.requestWhenInUseAuthorization()
        }
    }

    // Always — first WhenInUse, then Always (required Apple flow)
    func requestLocationAlways() async -> PermissionStatus {
        if Self.locationManager.authorizationStatus == .notDetermined {
            _ = await requestLocationWhenInUse()
        }
        guard Self.locationManager.authorizationStatus == .authorizedWhenInUse else {
            return locationStatus()
        }
        return await withCheckedContinuation { continuation in
            LocationDelegate.shared.onStatusChange = { continuation.resume(returning: $0) }
            Self.locationManager.requestAlwaysAuthorization()
        }
    }
}

// Delegate — bridges CLLocationManager callback to async
final class LocationDelegate: NSObject, CLLocationManagerDelegate {
    static let shared = LocationDelegate()
    var onStatusChange: ((PermissionStatus) -> Void)?

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status: PermissionStatus
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways: status = .authorized
        case .denied:                                  status = .denied
        case .restricted:                              status = .restricted
        default:                                       status = .notDetermined
        }
        onStatusChange?(status)
        onStatusChange = nil
    }
}
```

**Location Permission Strategy (Nurever)**
```
1. Don't request location on first app launch
2. Request when the "Prayer Times" feature is used — WhenInUse is sufficient
3. Request Always when background notifications are enabled (WhenInUse first → then Always)
4. If location is denied: offer manual city/coordinate entry
5. If restricted: use IP-based location as fallback
```

---

## NOTIFICATION PERMISSION

```swift
import UserNotifications

func notificationStatus() async -> PermissionStatus {
    let settings = await UNUserNotificationCenter.current().notificationSettings()
    switch settings.authorizationStatus {
    case .notDetermined:          return .notDetermined
    case .authorized, .provisional, .ephemeral: return .authorized
    case .denied:                 return .denied
    @unknown default:             return .notDetermined
    }
}

func requestNotifications(options: UNAuthorizationOptions = [.alert, .sound, .badge]) async -> PermissionStatus {
    do {
        let granted = try await UNUserNotificationCenter.current()
            .requestAuthorization(options: options)
        return granted ? .authorized : .denied
    } catch {
        return .denied
    }
}

// Provisional — silent notifications (iOS 12+) — send without asking, user confirms
func requestProvisionalNotifications() async -> PermissionStatus {
    return await requestNotifications(options: [.alert, .sound, .badge, .provisional])
}
```

**Notification Permission Strategy (Nurever)**
```
1. Request at the last step of onboarding — "Would you like to receive prayer time reminders?"
2. Request .provisional first — start with silent notifications so the user gets used to them
3. After sending the first .provisional notification, request full permission
4. If denied: show an in-app notification (banner/alert) and redirect to Settings
```

---

## CAMERA & MICROPHONE PERMISSION

```swift
import AVFoundation

func avMediaStatus(for type: AVMediaType) -> PermissionStatus {
    switch AVCaptureDevice.authorizationStatus(for: type) {
    case .notDetermined: return .notDetermined
    case .authorized:    return .authorized
    case .denied:        return .denied
    case .restricted:    return .restricted
    @unknown default:    return .notDetermined
    }
}

func requestAVMedia(for type: AVMediaType) async -> PermissionStatus {
    let granted = await AVCaptureDevice.requestAccess(for: type)
    return granted ? .authorized : .denied
}
```

---

## PHOTO LIBRARY

```swift
import Photos

func photoLibraryStatus() -> PermissionStatus {
    switch PHPhotoLibrary.authorizationStatus(for: .readWrite) {
    case .notDetermined: return .notDetermined
    case .authorized:    return .authorized
    case .limited:       return .limited    // iOS 14+ — selected photos only
    case .denied:        return .denied
    case .restricted:    return .restricted
    @unknown default:    return .notDetermined
    }
}

func requestPhotoLibrary() async -> PermissionStatus {
    let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
    switch status {
    case .authorized: return .authorized
    case .limited:    return .limited
    case .denied:     return .denied
    default:          return .restricted
    }
}

// Let the user pick additional photos in limited selection (iOS 14+)
func presentLimitedLibraryPicker(from viewController: UIViewController) {
    if #available(iOS 14, *) {
        PHPhotoLibrary.shared().presentLimitedLibraryPicker(from: viewController)
    }
}
```

**Limited Permission UI Note**
```
In the limited state:
- Show "Selected photos only" info
- Offer an "Add more photos" button → presentLimitedLibraryPicker
- Remind the user about the full access option in Settings
```

---

## CONTACTS

```swift
import Contacts

func contactsStatus() -> PermissionStatus {
    switch CNContactStore.authorizationStatus(for: .contacts) {
    case .notDetermined: return .notDetermined
    case .authorized:    return .authorized
    case .denied:        return .denied
    case .restricted:    return .restricted
    @unknown default:    return .notDetermined
    }
}

func requestContacts() async -> PermissionStatus {
    let store = CNContactStore()
    do {
        let granted = try await store.requestAccess(for: .contacts)
        return granted ? .authorized : .denied
    } catch {
        return .denied
    }
}
```

---

## BIOMETRICS (Face ID / Touch ID)

```swift
import LocalAuthentication

func biometricStatus() -> PermissionStatus {
    let context = LAContext()
    var error: NSError?
    let available = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics,
                                              error: &error)
    if available { return .authorized }
    switch error?.code {
    case LAError.biometryNotEnrolled.rawValue: return .restricted // no face/finger enrolled
    case LAError.biometryNotAvailable.rawValue: return .restricted // no hardware
    default: return .notDetermined
    }
}

func requestBiometrics() async -> PermissionStatus {
    let context = LAContext()
    do {
        let success = try await context.evaluatePolicy(
            .deviceOwnerAuthenticationWithBiometrics,
            localizedReason: L("auth.biometric.reason") // "To open the app"
        )
        return success ? .authorized : .denied
    } catch let error as LAError {
        switch error.code {
        case .userCancel, .userFallback, .systemCancel: return .denied
        case .biometryNotEnrolled, .biometryNotAvailable: return .restricted
        default: return .denied
        }
    }
}

// Biometric type (to show the correct icon in UI)
var biometricType: LABiometryType {
    let context = LAContext()
    _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
    return context.biometryType // .faceID, .touchID, .none, .opticID
}
```

---

## APP TRACKING TRANSPARENCY (ATT)

```swift
import AppTrackingTransparency

func trackingStatus() -> PermissionStatus {
    switch ATTrackingManager.trackingAuthorizationStatus {
    case .notDetermined: return .notDetermined
    case .authorized:    return .authorized
    case .denied:        return .denied
    case .restricted:    return .restricted
    @unknown default:    return .notDetermined
    }
}

func requestTracking() async -> PermissionStatus {
    // iOS 14.5+ — wait until the app becomes active
    try? await Task.sleep(nanoseconds: 500_000_000) // 0.5 sec
    let status = await ATTrackingManager.requestTrackingAuthorization()
    switch status {
    case .authorized: return .authorized
    case .denied:     return .denied
    default:          return .restricted
    }
}
```

**ATT Strategy**
```
- Don't request ATT before onboarding finishes — user won't grant permission without knowing the app
- Show value first: display a "For better recommendations..." explanation
- If denied, limit analytics but don't lock the app
- Continue attribution with SKAdNetwork (does not require ATT)
```

---

## SPEECH RECOGNITION

```swift
import Speech

func speechStatus() -> PermissionStatus {
    switch SFSpeechRecognizer.authorizationStatus() {
    case .notDetermined: return .notDetermined
    case .authorized:    return .authorized
    case .denied:        return .denied
    case .restricted:    return .restricted
    @unknown default:    return .notDetermined
    }
}

func requestSpeech() async -> PermissionStatus {
    await withCheckedContinuation { continuation in
        SFSpeechRecognizer.requestAuthorization { status in
            switch status {
            case .authorized: continuation.resume(returning: .authorized)
            case .denied:     continuation.resume(returning: .denied)
            default:          continuation.resume(returning: .restricted)
            }
        }
    }
}
```

---

## CALENDAR PERMISSION

```swift
import EventKit

extension PermissionService {
    func calendarStatus() -> PermissionStatus {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .notDetermined: return .notDetermined
        case .authorized, .fullAccess, .writeOnly: return .authorized
        case .denied:        return .denied
        case .restricted:    return .restricted
        @unknown default:    return .notDetermined
        }
    }

    func requestCalendar() async -> PermissionStatus {
        let store = EKEventStore()
        do {
            // iOS 17+ — requestFullAccessToEvents()
            if #available(iOS 17, *) {
                let granted = try await store.requestFullAccessToEvents()
                return granted ? .authorized : .denied
            } else {
                let granted = try await store.requestAccess(to: .event)
                return granted ? .authorized : .denied
            }
        } catch {
            return .denied
        }
    }
}
```

---

## BLUETOOTH PERMISSION

```swift
import CoreBluetooth

extension PermissionService {
    func bluetoothStatus() -> PermissionStatus {
        switch CBCentralManager.authorization {
        case .notDetermined: return .notDetermined
        case .allowedAlways: return .authorized
        case .denied:        return .denied
        case .restricted:    return .restricted
        @unknown default:    return .notDetermined
        }
    }

    // Bluetooth permission — system dialog opens when CBCentralManager is initialized
    func requestBluetooth() async -> PermissionStatus {
        // Return immediately if not notDetermined
        guard CBCentralManager.authorization == .notDetermined else {
            return bluetoothStatus()
        }
        return await withCheckedContinuation { continuation in
            BluetoothDelegate.shared.onStatusChange = { continuation.resume(returning: $0) }
            // init — triggers the system permission dialog
            BluetoothDelegate.shared.manager = CBCentralManager(
                delegate: BluetoothDelegate.shared,
                queue: nil,
                options: [CBCentralManagerOptionShowPowerAlertKey: false]
            )
        }
    }
}

final class BluetoothDelegate: NSObject, CBCentralManagerDelegate {
    static let shared = BluetoothDelegate()
    var manager: CBCentralManager?
    var onStatusChange: ((PermissionStatus) -> Void)?

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        // Capture authorization change, not state change
        let status: PermissionStatus
        switch CBCentralManager.authorization {
        case .allowedAlways: status = .authorized
        case .denied:        status = .denied
        case .restricted:    status = .restricted
        default:             status = .notDetermined
        }
        if status != .notDetermined {
            onStatusChange?(status)
            onStatusChange = nil
        }
    }
}
```

---

## HEALTH PERMISSION

```swift
import HealthKit

extension PermissionService {
    // Health permission is requested separately for read and write
    func requestHealth(
        read: Set<HKObjectType>,
        share: Set<HKSampleType> = []
    ) async -> PermissionStatus {
        guard HKHealthStore.isHealthDataAvailable() else { return .restricted }
        let store = HKHealthStore()
        do {
            try await store.requestAuthorization(toShare: share, read: read)
            // Health permission always returns "authorized" — Apple privacy policy
            // Use getRequestStatusForAuthorization if you need to check actual access
            return .authorized
        } catch {
            return .denied
        }
    }

    // Check read permission for a specific type
    func healthReadStatus(for type: HKObjectType) -> PermissionStatus {
        guard HKHealthStore.isHealthDataAvailable() else { return .restricted }
        let store = HKHealthStore()
        switch store.authorizationStatus(for: type) {
        case .sharingAuthorized:  return .authorized
        case .sharingDenied:      return .denied
        case .notDetermined:      return .notDetermined
        @unknown default:         return .notDetermined
        }
    }
}

// Usage example — reading step count
let stepType = HKQuantityType(.stepCount)
let sleepType = HKCategoryType(.sleepAnalysis)
let status = await permissionService.requestHealth(
    read: [stepType, sleepType],
    share: [stepType]
)
```

---

## MOTION & FITNESS

```swift
import CoreMotion

extension PermissionService {
    func motionStatus() -> PermissionStatus {
        guard CMMotionActivityManager.isActivityAvailable() else { return .restricted }
        switch CMMotionActivityManager.authorizationStatus() {
        case .notDetermined: return .notDetermined
        case .authorized:    return .authorized
        case .denied:        return .denied
        case .restricted:    return .restricted
        @unknown default:    return .notDetermined
        }
    }

    func requestMotion() async -> PermissionStatus {
        guard CMMotionActivityManager.isActivityAvailable() else { return .restricted }
        guard motionStatus() == .notDetermined else { return motionStatus() }

        let manager = CMMotionActivityManager()
        return await withCheckedContinuation { continuation in
            // Use OperationQueue.main — not DispatchQueue
            manager.queryActivityStarting(from: Date(), to: Date(), to: .main) { _, error in
                if let error = error as NSError?,
                   error.domain == CMErrorDomain,
                   error.code == Int(CMErrorCode.motionActivityNotAuthorized.rawValue) {
                    continuation.resume(returning: .denied)
                } else {
                    continuation.resume(returning: .authorized)
                }
            }
        }
    }
}
```

---

## PERMISSION FLOW DESIGN

### Permission Enum — UI Texts

```swift
extension Permission {
    var title: String {
        switch self {
        case .locationWhenInUse, .locationAlways: return L("permission.location.title")
        case .notifications:    return L("permission.notifications.title")
        case .camera:           return L("permission.camera.title")
        case .photoLibrary:     return L("permission.photoLibrary.title")
        case .microphone:       return L("permission.microphone.title")
        case .contacts:         return L("permission.contacts.title")
        case .calendar:         return L("permission.calendar.title")
        case .biometrics:       return L("permission.biometrics.title")
        case .tracking:         return L("permission.tracking.title")
        default:                return L("permission.generic.title")
        }
    }

    var explanation: String {
        switch self {
        case .locationWhenInUse: return L("permission.location.explanation")
        case .notifications:     return L("permission.notifications.explanation")
        case .camera:            return L("permission.camera.explanation")
        case .photoLibrary:      return L("permission.photoLibrary.explanation")
        case .microphone:        return L("permission.microphone.explanation")
        case .contacts:          return L("permission.contacts.explanation")
        case .biometrics:        return L("permission.biometrics.explanation")
        default:                 return L("permission.generic.explanation")
        }
    }

    var deniedTitle: String {
        switch self {
        case .locationWhenInUse, .locationAlways: return L("permission.location.denied.title")
        case .notifications:    return L("permission.notifications.denied.title")
        case .camera:           return L("permission.camera.denied.title")
        default:                return L("permission.generic.denied.title")
        }
    }

    var deniedExplanation: String {
        switch self {
        case .locationWhenInUse, .locationAlways:
            return L("permission.location.denied.explanation")
        case .notifications:
            return L("permission.notifications.denied.explanation")
        case .camera:
            return L("permission.camera.denied.explanation")
        default:
            return L("permission.generic.denied.explanation")
        }
    }

    var iconName: String {
        switch self {
        case .locationWhenInUse, .locationAlways: return "location.fill"
        case .notifications:    return "bell.fill"
        case .camera:           return "camera.fill"
        case .photoLibrary:     return "photo.fill"
        case .microphone:       return "mic.fill"
        case .contacts:         return "person.2.fill"
        case .calendar:         return "calendar"
        case .biometrics:       return "faceid"
        case .tracking:         return "eye.fill"
        default:                return "lock.shield.fill"
        }
    }
}
```

---

### Pre-Permission Alert (Before the System Dialog)

```swift
// Show your own explanation screen before the system dialog
// — if the user taps "Allow", the system dialog opens
// — if the user taps "Not Now", defer to later

struct PermissionPreAlertView: View {
    let permission: Permission
    let onAllow: () -> Void
    let onDeny: () -> Void

    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: permission.iconName)
                .font(.system(size: 48))
                .foregroundColor(.accent)

            Text(permission.title)
                .font(.title2.bold())

            Text(permission.explanation)
                .multilineTextAlignment(.center)
                .foregroundColor(.secondary)

            Button(L("permission.allow")) { onAllow() }
                .buttonStyle(PrimaryButtonStyle())

            Button(L("permission.later")) { onDeny() }
                .buttonStyle(TertiaryButtonStyle())
        }
        .padding(24)
    }
}

```

### Denied State — Settings Redirect

```swift
struct PermissionDeniedView: View {
    let permission: Permission
    let onOpenSettings: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "xmark.shield.fill")
                .font(.system(size: 48))
                .foregroundColor(.red)

            Text(permission.deniedTitle)
                .font(.headline)

            Text(permission.deniedExplanation)
                .multilineTextAlignment(.center)
                .foregroundColor(.secondary)

            Button(L("permission.openSettings")) { onOpenSettings() }
                .buttonStyle(PrimaryButtonStyle())

            Button(L("common.cancel")) { onDismiss() }
                .buttonStyle(TertiaryButtonStyle())
        }
        .padding(24)
    }
}

// Use inside ViewModel
func handlePermissionResult(_ status: PermissionStatus, for permission: Permission) {
    switch status {
    case .authorized, .limited:
        proceedWithFeature()
    case .denied, .restricted:
        showDeniedAlert(for: permission)
    case .notDetermined:
        break // should not happen — notDetermined does not persist after request
    }
}

func showDeniedAlert(for permission: Permission) {
    // Show alert — redirect to Settings
    alertMessage = permission.deniedExplanation
    showSettingsAlert = true
}
```

### Permission Flow Coordinator

```swift
// Request multiple permissions sequentially
final class OnboardingPermissionCoordinator {
    private let permissionService: PermissionServiceProtocol
    private let permissions: [Permission] = [
        .notifications(options: [.alert, .sound, .badge]),
        .locationWhenInUse
    ]

    func requestAll() async {
        for permission in permissions {
            let status = await permissionService.status(for: permission)
            guard status == .notDetermined else { continue }

            // Show pre-alert — request if user approves
            let shouldRequest = await showPreAlert(for: permission)
            guard shouldRequest else { continue }

            _ = await permissionService.request(permission)

            // Brief pause between permissions — avoid overwhelming the user
            try? await Task.sleep(nanoseconds: 300_000_000)
        }
    }
}
```

---

## STATUS MATRIX

```
Permission        | notDetermined  | authorized | limited        | denied          | restricted
------------------|----------------|------------|----------------|-----------------|---------------
Location          | Ask            | Use        | —              | Settings        | IP fallback
Notifications     | Ask            | Use        | —              | Settings        | Continue silently
Camera            | Ask            | Use        | —              | Settings        | Hide feature
Photos            | Ask            | Use        | Show picker    | Settings        | Hide feature
Microphone        | Ask            | Use        | —              | Settings        | Hide feature
Contacts          | Ask            | Use        | —              | Settings        | Manual entry
Calendar          | Ask            | Use        | —              | Settings        | Hide feature
Bluetooth         | CBManager init | Use        | —              | Settings        | Hide feature
Biometrics        | First auth     | Use        | —              | Password fallback | Password fallback
Health            | Ask            | Use        | —              | Hide feature    | No device message
Motion            | Ask            | Use        | —              | Hide feature    | Hide feature
ATT               | Ask            | Full analytics | —          | Anonymous       | Anonymous
Speech            | Ask            | Use        | —              | Hide feature    | Hide feature
Background Refresh| (system managed)| Use      | —              | Notify Settings | Continue silently
```

---

## BACKGROUND APP REFRESH

```swift
import BackgroundTasks

// Background refresh permission is managed by the system
// User can disable it from Settings > General > Background App Refresh

func backgroundRefreshStatus() -> PermissionStatus {
    switch UIApplication.shared.backgroundRefreshStatus {
    case .available:   return .authorized
    case .denied:      return .denied   // user turned it off
    case .restricted:  return .restricted // system restriction
    @unknown default:  return .notDetermined
    }
}

// If disabled, inform the user — you cannot request it, redirect to Settings
func handleBackgroundRefreshIfNeeded(showAlert: @escaping () -> Void) {
    switch backgroundRefreshStatus() {
    case .authorized: break // BGTaskScheduler works
    case .denied:     showAlert() // user turned off — redirect to Settings
    case .restricted: break // system restriction — user cannot change, continue silently
    default:          break
    }
}
```

---

## ANTI-PATTERN LIST

```swift
// ❌ Requesting permission at app launch
func application(_ application: UIApplication, didFinishLaunchingWithOptions...) {
    permissionService.request(.notifications(...)) // ❌ user is not ready
}
// → request when the feature is used

// ❌ Requesting multiple permissions at the same time
async let loc = request(.locationWhenInUse)
async let notif = request(.notifications(...)) // ❌ both at the same time
// → request sequentially with a pause in between

// ❌ Locking the app when permission is denied
if status == .denied { fatalError() } // or
showBlockingScreen() // ❌ do not corner the user
// → graceful degrade: disable the feature, offer an alternative

// ❌ System dialog without a pre-alert
CLLocationManager().requestWhenInUseAuthorization() // ❌ direct request
// → show your own alert first

// ❌ Requesting without checking notDetermined
permissionService.request(.camera) // ❌ may already be authorized
// → check status first, request only if notDetermined

// ❌ Creating a new CLLocationManager instance each time
func checkLocation() {
    let manager = CLLocationManager() // ❌ new instance, delegate is lost
}
// → use a singleton or retained property

// ❌ Catching biometric error generically
} catch {
    return .denied // ❌ .userCancel and .biometryNotAvailable treated the same
}
// → handle LAError cases separately

// ❌ Requesting ATT at app launch
// → request in the right context after onboarding is complete
```

---

## TASK

$ARGUMENTS
