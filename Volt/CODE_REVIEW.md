# Volt — Swift Code Review

**Date:** 2026-04-21  
**Reviewer:** Claude Code  
**Scope:** All Swift source files + project configuration  

---

## Table of Contents

1. [Project Overview](#1-project-overview)
2. [Critical Issues — Fix Before Release](#2-critical-issues--fix-before-release)
3. [High Priority](#3-high-priority)
4. [Medium Priority](#4-medium-priority)
5. [Low Priority--Cleanup](#5-low-priority--cleanup)
6. [Security](#6-security)
7. [Performance & Battery Drain](#7-performance--battery-drain)
8. [Testability](#8-testability)
9. [Good Patterns Worth Keeping](#9-good-patterns-worth-keeping)
10. [Prioritised Action List](#10-prioritised-action-list)

---

## 1. Project Overview

The app is a single-screen SwiftUI app that calculates a social "battery level" from three signals: HRV (HealthKit), BLE device count (CoreBluetooth), and geofence distance from home (CoreLocation). All business logic lives in one 620-line file, `ContentView.swift`, which also hosts all views, the `BatteryViewModel`, and helper types. A second class, `BatteryManager.swift`, duplicates most of the same logic but is never instantiated — it is dead code compiled into every binary.

---

## 2. Critical Issues — Fix Before Release

These issues will cause App Store rejection, crashes, or silent data loss.

### 2.1 Missing `Info.plist` privacy strings — App Store rejection

The app uses CoreLocation, CoreBluetooth, and HealthKit but none of the required usage-description keys are present in `Info.plist`. Apple will reject the binary, and the OS will silently deny access on device.

**Add the following keys:**

```xml
<key>NSLocationWhenInUseUsageDescription</key>
<string>Volt uses your location to detect when you're at home vs. out, which affects your social battery reading.</string>

<key>NSLocationAlwaysAndWhenInUseUsageDescription</key>
<string>Volt monitors your location in the background to update your battery level as you move between environments.</string>

<key>NSBluetoothAlwaysUsageDescription</key>
<string>Volt counts nearby Bluetooth devices as a proxy for how many people are around you.</string>

<key>NSHealthShareUsageDescription</key>
<string>Volt reads your Heart Rate Variability to estimate stress and adjust your social battery.</string>
```

---

### 2.2 Force-unwrapped HealthKit type identifiers — crash risk

`ContentView.swift:238`, `ContentView.swift:251`, `BatteryManager.swift:25`:

```swift
// CRASH if Apple removes or renames this identifier on any OS/device
let hrvType = HKQuantityType.quantityType(forIdentifier: .heartRateVariabilitySDNN)!
```

Apple documents `quantityType(forIdentifier:)` as returning `nil` when the identifier is unsupported. Use a guard and degrade gracefully:

```swift
guard let hrvType = HKQuantityType.quantityType(forIdentifier: .heartRateVariabilitySDNN) else {
    // HRV not supported on this device; skip HRV-based adjustments
    return
}
```

---

### 2.3 Data race on `nearbyPeripherals: Set<UUID>` — crash risk

`ContentView.swift:231` writes to `nearbyPeripherals` on the CoreBluetooth delegate queue:

```swift
func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, ...) {
    nearbyPeripherals.insert(peripheral.identifier)  // BLE queue
}
```

`ContentView.swift:274` and `292` read/clear the same set from the main-thread timer:

```swift
timer = Timer.scheduledTimer(...) { [weak self] _ in
    self?.updateBatteryState()            // reads nearbyPeripherals — main thread
    self?.nearbyPeripherals.removeAll()   // clears it — main thread
}
```

`Set` is not thread-safe. This is an undefined-behaviour data race that can crash unpredictably.

**Fix:** annotate `nearbyPeripherals` with `@MainActor` and dispatch inserts explicitly, or route all mutations through a dedicated serial `DispatchQueue`.

```swift
// Option A — simplest for this codebase
DispatchQueue.main.async {
    self?.nearbyPeripherals.insert(peripheral.identifier)
}
```

---

### 2.4 `BatteryManager.swift` is dead code with live bugs

`BatteryManager` is never instantiated (no reference in `VoltApp.swift` or `ContentView.swift`) but is compiled into every binary. It contains its own BLE scanner, HealthKit client, and a `URLSession` POST to a hardcoded local IP. It should be **deleted**.

If a service-extraction refactor is planned (see §3.1), the logic can be re-introduced as properly structured services at that time.

---

## 3. High Priority

### 3.1 Architecture: everything in one 620-line file

`ContentView.swift` contains: `AddressCompleter` (observable), `BatteryViewModel` (observable, ~370 lines), `ContentView` (root view), `SettingsView`, `Wave` (custom Shape), and `VoltaBatteryView`. This violates single responsibility and makes every part hard to test, reuse, or reason about in isolation.

**Recommended split:**

```
Volt/
  Services/
    LocationService.swift      — CLLocationManagerDelegate
    BluetoothService.swift     — CBCentralManagerDelegate
    HealthService.swift        — HKHealthStore queries
    PersistenceService.swift   — UserDefaults wrapper
  ViewModels/
    BatteryViewModel.swift     — pure computation + @Published state
  Views/
    ContentView.swift          — root entry, navigation shell
    BatteryView.swift          — VoltaBatteryView + wave animation
    SettingsView.swift         — settings form
    AddressCompleter.swift     — MKLocalSearchCompleter helper
  Models/
    BatteryStatus.swift        — status enum (healthy/warning/critical)
    Wave.swift                 — custom Shape
```

---

### 3.2 `BatteryViewModel` imports `SwiftUI` — leaks UI into business logic

`ContentView.swift:51`:
```swift
@Published var stressColor: Color = .green
```

`Color` is a SwiftUI type. Importing `SwiftUI` into the ViewModel couples business logic to the UI framework, prevents widget/watch reuse, and makes unit testing without a host app impossible.

**Fix:** expose a semantic value:

```swift
// ViewModel
enum BatteryStatus { case healthy, moderate, low, critical }
@Published var status: BatteryStatus = .healthy

// View — maps status → Color
var statusColor: Color {
    switch viewModel.status {
    case .healthy:  return .green
    case .moderate: return .yellow
    case .low:      return .orange
    case .critical: return .red
    }
}
```

Similarly, `UIImpactFeedbackGenerator` (`ContentView.swift:213`) is a UIKit class; haptic feedback should be triggered from the view layer using `.sensoryFeedback` (iOS 17+) or `UIImpactFeedbackGenerator` from within the view.

---

### 3.3 `BatteryViewModel` conforms to framework delegates directly

`ContentView.swift:45`:
```swift
class BatteryViewModel: NSObject, ObservableObject,
    CLLocationManagerDelegate, CBCentralManagerDelegate { ... }
```

A ViewModel conforming to `CLLocationManagerDelegate` and `CBCentralManagerDelegate` ties business logic to OS SDK lifecycles and makes DI/mocking impossible. Extract a `LocationService` and a `BluetoothService` (see §3.1) that publish processed values (e.g. `AnyPublisher<CLLocation, Never>`, `AnyPublisher<Int, Never>` for device count) which the ViewModel subscribes to.

---

### 3.4 No `deinit` — timer never invalidated

`ContentView.swift:266` schedules a repeating `Timer` and stores it in `self.timer`. There is no `deinit` that calls `timer?.invalidate()`. If `BatteryViewModel` were ever released, the timer would retain itself and fire indefinitely.

```swift
deinit {
    timer?.invalidate()
}
```

---

### 3.5 `(0, 0)` sentinel for "no home location" is incorrect

`ContentView.swift:116–122`:

```swift
let lat = UserDefaults.standard.double(forKey: "homeLat")
let lon = UserDefaults.standard.double(forKey: "homeLon")
if lat != 0.0 || lon != 0.0 {
    homeLocation = CLLocation(latitude: lat, longitude: lon)
}
```

`(0, 0)` is a valid coordinate (Null Island, Gulf of Guinea). A user who lives there would never get their home location persisted. Use an existence check:

```swift
if UserDefaults.standard.object(forKey: "homeLat") != nil {
    homeLocation = CLLocation(
        latitude: UserDefaults.standard.double(forKey: "homeLat"),
        longitude: UserDefaults.standard.double(forKey: "homeLon")
    )
}
```

---

### 3.6 Deprecated SwiftUI APIs

| Location | Deprecated API | Replacement |
|---|---|---|
| `ContentView.swift:384` | `NavigationView` | `NavigationStack` (iOS 16+) |
| `ContentView.swift:499` | `.navigationBarItems(trailing:)` | `.toolbar { ToolbarItem(placement: .navigationBarTrailing) }` |
| `ContentView.swift:378` | `@Environment(\.presentationMode)` | `@Environment(\.dismiss) private var dismiss` |

---

## 4. Medium Priority

### 4.1 `saveState()` called every 5 seconds — unnecessary disk I/O

`ContentView.swift:125`: `saveState()` writes four `UserDefaults` keys on every timer tick regardless of whether values changed. This causes continuous plist serialisation, increased battery consumption, and SSD write churn.

**Fix:** save only on meaningful change using a `didSet` guard or Combine's `.removeDuplicates()`.

---

### 4.2 `CLLocationManager.startUpdatingLocation()` never paused

`ContentView.swift:134` calls `startUpdatingLocation()` and never calls `stopUpdatingLocation()`. With the `location` background mode declared, this drains the user's device battery continuously. Switch to `requestLocation()` for one-shot updates, or call `stopUpdatingLocation()` once the home coordinate is known.

---

### 4.3 Unrestricted BLE scan

`ContentView.swift:222`:
```swift
centralManager.scanForPeripherals(withServices: nil, options: ...)
```

Scanning with `nil` service UUIDs discovers every nearby device and is explicitly discouraged by Apple. It's power-hungry and won't work in the background. Pass a specific service UUID array, or if the intent is to count all devices, document the trade-off explicitly.

---

### 4.4 Address autocomplete uses `title + subtitle` string concat

`ContentView.swift:408`:
```swift
let fullAddress = completion.title + " " + completion.subtitle
```

`MKLocalSearchCompletion.subtitle` already contains city/state/country, so the concatenation produces redundant tokens for many addresses (e.g. `"Main St  Springfield, IL, USA Springfield, IL"`). Use `MKLocalSearch` with the completion to resolve a canonical `CLPlacemark`:

```swift
let request = MKLocalSearch.Request(completion: completion)
let search = MKLocalSearch(request: request)
search.start { response, _ in
    guard let item = response?.mapItems.first else { return }
    // use item.placemark for a clean address
}
```

---

### 4.5 `homeLocation` `didSet` fires during `init` with unready state

`ContentView.swift:73–81`: the `didSet` on `homeLocation` calls `updateBatteryState()`, `saveState()`, and `checkGeofence()`. Because `homeLocation` is assigned during `loadState()` which is called from `init` (line 91), these three methods run before the timer, `centralManager`, and all `@Published` properties are fully initialised. This is fragile and will cause subtle bugs if the initialisation order changes.

**Fix:** guard the didSet body with an `isReady` flag set at the end of `init`, or move the initial `loadState()` call to a one-time `.onAppear` handler.

---

### 4.6 `baselineHRV` has no way to be set by the user

`ContentView.swift:56`:
```swift
@Published var baselineHRV: Double = 60.0
```

The baseline is used in `stressMultiplier = baselineHRV / hrv` (`line 286`). If the user never resets it, all stress calculations are based on an arbitrary default of `60 ms`. There is no UI control or automatic calibration. Either:
- Auto-calibrate by averaging the first N HRV readings, or
- Add a Settings row allowing the user to trigger a calibration.

---

### 4.7 Wave animation runs indefinitely off-screen

`ContentView.swift:581`:
```swift
.onAppear {
    withAnimation(.linear(duration: 1.5).repeatForever(autoreverses: false)) {
        phase = 1.0
    }
}
```

The animation loop continues to execute at full frame rate when the Settings sheet is presented (view is hidden but still in the hierarchy). Add `.onDisappear { phase = 0 }` to pause the animation and reduce GPU usage.

---

### 4.8 Hardcoded layout constants

| Location | Value | Issue |
|---|---|---|
| `ContentView.swift:544` | `.padding(.top, 80)` | Hardcoded Dynamic Island offset — wrong on SE/iPad |
| `ContentView.swift:553` | `width: 150, height: 280` | Battery view not adaptive |
| `ContentView.swift:292` | `30` (simulated device count) | Magic number |

Use `safeAreaInset`, `GeometryReader`, and named constants (`private let simulatedDeviceCount = 30`).

---

### 4.9 Accessibility — zero labels

The app has no `accessibilityLabel`, `accessibilityValue`, or `accessibilityHint` on any element. `VoltaBatteryView` renders a large percentage number inside a decorative graphic; VoiceOver users see nothing. At minimum:

```swift
VoltaBatteryView(...)
    .accessibilityLabel("Social battery")
    .accessibilityValue("\(Int(viewModel.batteryLevel.rounded())) percent")
```

---

### 4.10 Dark-mode-only colour choices

`ContentView.swift:518`:
```swift
Color.black.edgesIgnoringSafeArea(.all)
```

This forces a black background even in light mode. Replace with a semantic colour (`Color(.systemBackground)` or a custom asset) so the app respects the user's appearance preference.

---

## 5. Low Priority — Cleanup

### 5.1 Dead code

| Symbol | Location | Reason dead |
|---|---|---|
| `BatteryState` struct | `ContentView.swift:9–15` | Never decoded or referenced |
| `addressInput` binding | `ContentView.swift:513, 611` | Threaded through but never read |
| `stress` parameter in `updateVisuals` | `ContentView.swift:329` | Accepted, never used |
| `.onChange(of: viewModel.status)` | `ContentView.swift:585` | Empty closure stub |
| `// verifyHealthAccess()` | `ContentView.swift:93` | Commented-out call |

---

### 5.2 Inconsistent `UserDefaults` key strings

`kBatteryLevelKey` and `kBaselineHRVKey` are defined as private constants (`ContentView.swift:54–55`), but `"homeLat"` and `"homeLon"` are bare string literals scattered across the file. Extract all keys into one place:

```swift
private enum DefaultsKey {
    static let batteryLevel = "batteryLevel"
    static let baselineHRV  = "baselineHRV"
    static let homeLat      = "homeLat"
    static let homeLon      = "homeLon"
}
```

---

### 5.3 `Int()` truncation on battery percentage display

`ContentView.swift:593`:
```swift
Text("\(Int(viewModel.batteryLevel))%")
```

`100.0` could display as `99%` due to floating-point truncation. Use:
```swift
Text("\(Int(viewModel.batteryLevel.rounded()))%")
```

---

### 5.4 `#available` guard in UI tests uses iOS 13 — always true

`VoltUITests.swift:36`:
```swift
#if #available(macOS 10.15, iOS 13.0, watchOS 7.0, tvOS 13.0, *)
```

The deployment target is iOS 16+; this guard is always true and adds noise. Remove it.

---

### 5.5 Form with nested `List` — known layout issue

`ContentView.swift:405–424`: a `List` is embedded inside a `Section` inside a `Form`. SwiftUI has known rendering issues with this nesting (double scrolling, broken tap targets). Replace the inner `List` with `ForEach` + `Button`:

```swift
Section {
    ForEach(addressCompleter.searchResults, id: \.self) { completion in
        Button(completion.title) {
            selectAddress(completion)
        }
    }
}
```

---

## 6. Security

| Severity | Issue | Location |
|---|---|---|
| High | Plaintext HTTP POST to hardcoded LAN IP `http://192.168.0.76:8000/update` | `BatteryManager.swift:72` |
| High | HRV (health-regulated data) sent unencrypted and unauthenticated | `BatteryManager.swift:74–78` |
| Medium | No certificate pinning or auth header on backend call | `BatteryManager.swift:85` |
| Medium | `HealthKit` background delivery entitlement granted but no observer query or completion handler registered — over-entitlement | `Volt.entitlements` |
| Low | `UserDefaults` plist is included in unencrypted iCloud/iTunes backups | `ContentView.swift:125` |

If the backend integration is ever activated: migrate to HTTPS, add an auth token, and use `NSURLSession` with certificate pinning. Consider `Keychain` for any credentials.

---

## 7. Performance & Battery Drain

| Issue | Impact | Fix |
|---|---|---|
| `saveState()` on every 5s timer tick | Continuous plist write | Save on change only |
| `startUpdatingLocation()` never stopped | Continuous GPS drain | Use `requestLocation()` or stop after home is set |
| `scanForPeripherals(withServices: nil)` | High BLE power usage | Filter by service UUID |
| `Wave` path loops `stride(by: 1)` at 60/120 fps | Unnecessary CPU | `stride(by: 2)` or cache the path |
| Wave animation continues off-screen | Continuous GPU work | Pause on `.onDisappear` |
| Three `CLGeocoder` instances per address change | API throttle risk | Reuse a single instance |
| `updateBatteryState()` reads `UserDefaults` (via `saveState`) synchronously on main thread | Main-thread stall | Move writes off main |

---

## 8. Testability

The current codebase has zero meaningful test coverage. The root cause is that `BatteryViewModel` directly instantiates all system dependencies:

- `HKHealthStore()` — real HealthKit
- `CLLocationManager()` — real GPS
- `CBCentralManager()` — real Bluetooth
- `UserDefaults.standard` — real disk
- `Timer.scheduledTimer` — real time
- `Date()` — real clock

None of these can be swapped out without modifying source code, making unit tests against the actual battery algorithm impossible.

**Minimum viable fix:** introduce protocols and inject dependencies:

```swift
protocol HRVProvider {
    func fetchLatestHRV(completion: @escaping (Double?) -> Void)
}

protocol DeviceCountProvider {
    var deviceCount: Int { get }
}

class BatteryViewModel: ObservableObject {
    init(
        hrvProvider: HRVProvider = LiveHRVProvider(),
        deviceCountProvider: DeviceCountProvider = LiveBluetoothService(),
        defaults: UserDefaults = .standard,
        clock: () -> Date = Date.init
    ) { ... }
}
```

With this, the core battery math (`updateBatteryState`) — which involves clamping, HRV multipliers, geofence decay, and time deltas — can be covered by fast, deterministic unit tests.

**Currently in test files:**
- `VoltTests.swift` — one empty `@Test` placeholder, no assertions.
- `VoltUITests.swift` — boilerplate launch test only.

---

## 9. Good Patterns Worth Keeping

- **Consistent `[weak self]` in geocoder and HealthKit callbacks** — good memory hygiene.
- **`DispatchQueue.main.async` wrapping `@Published` mutations** in background callbacks — correct.
- **`@StateObject` at the root view** — correct ownership; avoids the common `@ObservedObject` mistake.
- **Clamping `batteryLevel` to [0, 100] and `stressMultiplier` to [0.5, 3.0]** — defensive math prevents impossible UI states.
- **`Wave` as a dedicated `Shape` with `animatableData`** — idiomatic SwiftUI animation.
- **`AddressCompleter` as a small `ObservableObject`** — good decoupling; just needs a canonical address resolution.
- **HealthKit availability guard** before API calls — correct platform check.

---

## 10. Prioritised Action List

### Immediate (crash / rejection risk)
1. Add all four privacy usage description strings to `Info.plist`.
2. Replace force-unwrap on `HKQuantityType.quantityType(forIdentifier:)` with `guard`.
3. Fix `nearbyPeripherals` data race — dispatch BLE inserts to main thread.
4. Delete `BatteryManager.swift` (dead code with crash-risk bugs).

### Short-term (correctness)
5. Add `deinit { timer?.invalidate() }` to `BatteryViewModel`.
6. Fix the `(0, 0)` sentinel home-location check.
7. Guard `homeLocation` `didSet` against firing during `init`.
8. Move `saveState()` off the hot 5s timer path — save on change only.
9. Replace deprecated `NavigationView`, `.navigationBarItems`, `presentationMode`.

### Medium-term (quality)
10. Split `ContentView.swift` into separate files (ViewModels, Views, Services, Models).
11. Extract `LocationService`, `BluetoothService`, `HealthService` protocols for DI.
12. Remove `SwiftUI` dependency from `BatteryViewModel` — replace `Color` with `BatteryStatus` enum.
13. Add HealthKit auto-calibration or a UI control for `baselineHRV`.
14. Stop continuous location updates once home is known.
15. Fix BLE scan to use a service UUID filter.
16. Fix address autocomplete to use `MKLocalSearch` for canonical placemarks.

### Long-term (robustness & growth)
17. Write unit tests for battery math, geofence logic, and stress multiplier.
18. Add accessibility labels and Dynamic Type support.
19. Replace hardcoded layout constants with adaptive equivalents.
20. Remove dead code (`BatteryState`, `addressInput`, unused `stress` param, empty `.onChange`).
21. Consolidate all `UserDefaults` keys into a `DefaultsKey` enum.
22. Pause wave animation on `.onDisappear`.
23. Audit the backend integration path for security (HTTPS, auth, no PII in plaintext).
