# Volt — UI & UX Review

**Date:** 2026-04-21  
**Scope:** `BatteryView`, `SettingsView`, `VoltaBatteryView`, `Wave` (all in `ContentView.swift`)

---

## Table of Contents

1. [Summary](#1-summary)
2. [Main Screen Issues](#2-main-screen-issues)
3. [Settings Screen Issues](#3-settings-screen-issues)
4. [Accessibility](#4-accessibility)
5. [Missing UX Moments](#5-missing-ux-moments)
6. [Visual Design Suggestions](#6-visual-design-suggestions)
7. [Prioritised Action List](#7-prioritised-action-list)

---

## 1. Summary

The core aesthetic — dark background, animated liquid wave inside a battery outline, monochrome typography — is clean and has a clear design direction. The main problem is that the **UI is unfinished as a product**: the main screen exposes raw developer data to users, has no onboarding, no reduced-motion support, and all layout is hardcoded to one device size. The Settings screen is functional but feels disconnected from the main screen visually, and several interactions lack feedback.

---

## 2. Main Screen Issues

### 2.1 Raw debug string shown as the user-facing message

`ContentView.swift:320`:
```swift
message = String(format: "%@ | Stress: %.2fx | Devices: %d", status, stressMultiplier, deviceCount)
```

This produces strings like `"RECHARGING | Stress: 1.00x | Devices: 4"` displayed in caption text at the bottom of the screen. This is a developer diagnostic, not a user message.

**Fix:** write a human-readable message based on the app state:

```swift
// Examples of user-friendly messages
"You're home — taking a breather."
"In a crowd of \(deviceCount) — draining faster."
"Feeling stressed today — battery draining at \(Int(stressMultiplier * 100))% rate."
```

---

### 2.2 Status label is all-caps and terse

`ContentView.swift:597`:
```swift
Text(viewModel.status)   // "RECHARGING" or "DRAINING"
```

Two states with no nuance. "DRAINING" tells the user nothing about why or how fast. Consider at least three tiers:

| State | Suggested label |
|---|---|
| Home, battery < 100% | `Recharging` |
| Home, battery = 100% | `Full` |
| Away, low crowd | `Draining slowly` |
| Away, high crowd | `Draining fast` |
| Away, highly stressed | `Draining very fast` |

---

### 2.3 "INITIALIZING…" state has no explanation

On first launch, or before location/health data arrives, the status reads `"INITIALIZING..."` and the message reads `"Starting..."`. A new user has no idea what the app is doing or what to expect.

**Fix:** replace with a contextual loading state that explains the sensors being activated, or show a first-run card.

---

### 2.4 No first-run / onboarding flow

The app jumps straight to a black screen with an empty battery and `INITIALIZING...`. There is no explanation of:
- What "social battery" means in this app
- Why the app needs location, Bluetooth, and Health access
- How to set a home address

A single modal on first launch (or an inline empty state with a CTA) would significantly reduce abandonment.

---

### 2.5 Hardcoded layout breaks on other devices

`ContentView.swift:544, 553`:
```swift
.padding(.top, 80)           // "Increased to clear Dynamic Island"
.frame(width: 150, height: 280)
```

- **iPhone SE (3rd gen)** has no Dynamic Island; 80 pt top padding wastes screen space.
- **iPhone 16 Pro Max** has a larger screen; 150×280 looks small and off-center.
- **iPad** — the battery widget will be tiny and centred on a large canvas.
- **Landscape orientation** — the battery will overflow or clip.

**Fix:** use `GeometryReader` to derive battery dimensions proportionally, and replace the hardcoded top padding with `safeAreaInset` or `.padding(.top)` from the safe area:

```swift
GeometryReader { proxy in
    let batteryHeight = proxy.size.height * 0.42
    let batteryWidth  = batteryHeight * (150.0 / 280.0)
    VoltaBatteryView(width: batteryWidth, height: batteryHeight, ...)
}
```

---

### 2.6 Battery percentage can show wrong value

`ContentView.swift:593`:
```swift
Text("\(Int(viewModel.batteryLevel))%")
```

`Int()` truncates rather than rounds. `99.9%` displays as `"99%"` even when effectively full. Use `.rounded()`:

```swift
Text("\(Int(viewModel.batteryLevel.rounded()))%")
```

---

### 2.7 Battery level jumps every 5 seconds — no smooth animation

`batteryLevel` is updated inside a 5-second timer. Because it's a `@Published` property, the percentage label and wave fill jump instantaneously rather than animating smoothly. This makes the battery feel mechanical.

**Fix:** animate the wave's `percent` binding with `withAnimation`:
```swift
withAnimation(.easeInOut(duration: 1.0)) {
    batteryLevel = newLevel
}
```

---

### 2.8 Wave gradient uses the same colour twice — barely visible

`ContentView.swift:569–573`:
```swift
LinearGradient(
    gradient: Gradient(colors: [viewModel.stressColor, viewModel.stressColor.opacity(0.8)]),
    ...
)
```

A gradient from `green` to `green.opacity(0.8)` is nearly invisible. The intended depth effect doesn't register. Either use a second contrasting colour (e.g. a lighter tint), or drop the gradient and add a gloss overlay on top of the wave instead.

---

### 2.9 "VOLT" title is not truly centred

`ContentView.swift:522–543`: the title uses `Spacer()` on both sides of a `HStack`, but the gear button is applied as an `.overlay` on the same `HStack`. The title text visually appears centred but the layout engine is not constrained that way — on any device with a non-standard safe area, the alignment can drift.

**Fix:** use a proper `ZStack` or `toolbar` placement:
```swift
// Cleaner approach
.navigationTitle("VOLT")
.toolbar {
    ToolbarItem(placement: .navigationBarTrailing) {
        Button { showSettings = true } label: {
            Image(systemName: "gearshape.fill")
        }
    }
}
```

---

### 2.10 Wave animation continues while Settings is open

`ContentView.swift:581`:
```swift
.onAppear {
    withAnimation(.linear(duration: 1.5).repeatForever(autoreverses: false)) {
        self.waveOffset = Angle(degrees: 360)
    }
}
```

There is no `.onDisappear` counterpart. When the Settings sheet is presented, the wave continues to animate in the background at full frame rate (60/120 fps), consuming GPU and battery.

**Fix:**
```swift
.onDisappear {
    waveOffset = Angle(degrees: 0)
}
```

---

### 2.11 Wave speed is constant regardless of drain rate

The wave animates at a fixed `1.5s` cycle regardless of whether the battery is draining fast, slowly, or recharging. A faster wave during heavy drain and a slow, gentle wave while recharging would reinforce the app's metaphor viscerally.

```swift
// In the .onChange(of: viewModel.status) stub (currently empty):
let duration: Double = viewModel.status == "RECHARGING" ? 3.0 : 1.0
withAnimation(.linear(duration: duration).repeatForever(autoreverses: false)) {
    waveOffset = Angle(degrees: 360)
}
```

---

### 2.12 No visual distinction between "home" and "away" other than status text

When the user is home, the battery recharges. When they're away, it drains. The only indication is the text label "RECHARGING" / "DRAINING". A subtle background environment cue (e.g. a soft warm ambient glow when home vs a cooler tone when away) would make the state instantly readable at a glance.

---

### 2.13 Color is the only status indicator — not colour-blind accessible

The wave and status label use green / yellow / red to convey battery health. Users with red-green colour blindness (the most common form, affecting ~8% of males) cannot distinguish full from empty. Pair colour with a secondary cue: icon, pattern, or label.

---

### 2.14 Forced black background — no light mode support

`ContentView.swift:518`:
```swift
Color.black.edgesIgnoringSafeArea(.all)
```

The app is locked to dark mode regardless of system preference. If the user uses light mode, the main screen appears as a jarring black rectangle.

---

## 3. Settings Screen Issues

### 3.1 Visual disconnect from main screen

The main screen is dark, minimal, and monochrome. The Settings screen is a standard `Form` with a white/system background. There is no visual continuity — it looks like two unrelated apps. At minimum, tint the navigation bar and sheet handle to match the app's accent colour, or use a custom-styled settings sheet instead of a plain `Form`.

---

### 3.2 Address autocomplete dropdown pushes all form content down

`ContentView.swift:405–424`: when the user types in the address field, a fixed-height (200 pt) `List` appears inside the `Form`, pushing the rest of the form off screen. This is disorienting.

Better patterns:
- Overlay the suggestions as a floating popover anchored below the text field
- Use a dedicated fullscreen search sheet (`searchable` modifier)
- Use `.sheet` to present a `List` of results modally

---

### 3.3 Distance to home displayed in raw metres

`ContentView.swift:444`:
```swift
Text("\(Int(distance))m")
```

`"2341m"` is not how people naturally think about distance. Display in a locale-aware format:

```swift
let measurement = Measurement(value: distance, unit: UnitLength.meters)
let formatter = MeasurementFormatter()
formatter.unitOptions = .naturalScale   // auto km vs m vs miles
Text(formatter.string(from: measurement))
```

---

### 3.4 No feedback after "Set Home to Here" inside Settings

After tapping the "Set Home to Here" button, `viewModel.message` is updated — but `message` is only visible on the main screen (which is hidden behind the sheet). The user gets no in-settings confirmation that the action worked.

**Fix:** show a `.alert` or an inline `Text` confirmation within `SettingsView`.

---

### 3.5 Health section shows no actual data

Once HealthKit is connected, the only change is the icon turns green and the button label changes. The user never sees their actual HRV value, when it was last read, or whether it's influencing the battery. Showing "Last HRV: 42 ms (2 hours ago)" in the Sensors section builds trust that the sensor is working.

---

### 3.6 No visual confirmation when health is successfully connected

The transition from "Connect Health Data" → "Health Data Connected" is instantaneous with no animation or confirmation. A brief checkmark animation or a success banner would make the connection feel real.

---

### 3.7 "Simulate Crowded Room" toggle has no immediate effect

Toggling simulation mode takes up to 5 seconds to show a change (the next timer tick). The label should indicate this, or `updateBatteryState()` should be called immediately on toggle:

```swift
Toggle(isOn: $viewModel.isSimulationMode) { ... }
    .onChange(of: viewModel.isSimulationMode) { _ in
        viewModel.updateBatteryState()
    }
```

---

### 3.8 Footer section uses `EmptyView()` — visual dead space

`ContentView.swift:493`:
```swift
Section(footer: Text("Volt v1.0")) {
    EmptyView()
}
```

This renders an empty section body with only a footer caption. The version string is fine, but the `EmptyView()` creates unnecessary visual whitespace. Either place the version in the last section's footer, or add useful content (privacy policy link, rate the app, etc.):

```swift
Section(footer: Text("Volt v1.0 · Built with ❤️ for introverts")) {}
```

---

### 3.9 No way to reset or recalibrate baseline HRV

The baseline HRV (`60 ms` default) is the denominator in all stress calculations, yet there is no UI to view it, change it, or trigger a recalibration. Adding a "Recalibrate Baseline" button that averages recent HRV readings would make the stress math meaningful.

---

## 4. Accessibility

### 4.1 No `accessibilityLabel` or `accessibilityValue` anywhere

VoiceOver users navigating the main screen encounter:
- An unlabelled image (the battery graphic + wave)
- A number with `%` (announced as "percent") with no context
- "RECHARGING" or "DRAINING" — terse but at least readable
- The raw debug message string

Minimum fixes:

```swift
// Battery container
ZStack { ... }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("Social battery")
    .accessibilityValue("\(Int(viewModel.batteryLevel.rounded())) percent, \(viewModel.status.lowercased())")

// Gear button
Button { showSettings = true } label: { ... }
    .accessibilityLabel("Settings")

// Status area
VStack { ... }
    .accessibilityElement(children: .combine)
```

### 4.2 No `@Environment(\.accessibilityReduceMotion)` check

The wave animation loops forever at 60/120 fps. Users who enable Reduce Motion (a common choice for people with vestibular disorders) still see the animation. Respect the system preference:

```swift
@Environment(\.accessibilityReduceMotion) private var reduceMotion

.onAppear {
    guard !reduceMotion else { return }
    withAnimation(.linear(duration: 1.5).repeatForever(autoreverses: false)) {
        waveOffset = Angle(degrees: 360)
    }
}
```

When motion is reduced, show a static fill instead.

### 4.3 All text is hardcoded white — Dynamic Type ignored

Font sizes are all hardcoded (`60`, `20`, `16`). Users who rely on large text (accessibility setting) or small text get the same layout. Use `.font(.largeTitle)`, `.font(.title2)`, etc., and test at the largest Dynamic Type size.

### 4.4 Minimum tap target sizes not guaranteed

The gear button (`ContentView.swift:536–541`) is a 20pt SF Symbol icon. Apple's HIG recommends a minimum 44×44pt touch target. The current `.font(.system(size: 20))` + `.padding()` may not reach this on all devices. Verify, or use `.frame(minWidth: 44, minHeight: 44)`.

---

## 5. Missing UX Moments

### 5.1 No notification when battery is critically low

The app has no local notification when `batteryLevel` drops below a threshold (e.g. 20%). This is the most actionable information the app could surface — "You're getting socially drained — consider heading home."

```swift
// When batteryLevel crosses below 20:
let content = UNMutableNotificationContent()
content.title = "Low Social Battery"
content.body = "You're at \(Int(batteryLevel))% — consider taking a break."
content.sound = .default
let request = UNNotificationRequest(identifier: "lowBattery", content: content, trigger: nil)
UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
```

### 5.2 No haptic feedback on key level crossings

The app triggers haptics when the geofence state changes (`checkGeofence`), which is good. It should also fire a haptic when the battery crosses 20% (warning) and when it recovers above 60% (relief). These tactile moments reinforce the metaphor.

### 5.3 No history or trend

The app only shows the instantaneous battery level. A 24-hour sparkline or a simple "Today's low: 34%" stat in Settings would help users understand their social patterns.

### 5.4 No Lock Screen / Dynamic Island / widget presence

A social battery is most useful at a glance. The app has no widget, no Live Activity, and no Lock Screen complication. A `WidgetKit` extension showing the percentage + colour would be the single highest-impact feature addition.

### 5.5 No "full battery" celebration

When `batteryLevel` reaches 100, nothing happens. A subtle confetti effect or a brief haptic + message like "Fully recharged — ready to take on the world." would make recharging feel rewarding.

---

## 6. Visual Design Suggestions

| Area | Current | Suggestion |
|---|---|---|
| Status label | "RECHARGING" all-caps | Sentence-case, warmer copy |
| User message | Raw debug string | Context-aware friendly text |
| Wave gradient | Same colour at 2 opacities | Lighter highlight colour at top |
| Battery nub | Hardcoded offset | Tied to battery frame dimensions |
| Empty bottom space | `Spacer()` | Use for a subtle tagline or sensor status indicators |
| Screen background | Forced black | Semantic dark colour that respects system appearance |
| Settings sheet | Standard system Form | Styled to match app dark theme |
| Color-only status | Green/yellow/red | Add SF Symbol icons as a secondary indicator |

---

## 7. Prioritised Action List

### Immediate (user-facing bugs)
1. Replace raw debug message string with human-readable copy (`ContentView.swift:320`).
2. Fix `Int()` truncation on battery percentage to use `.rounded()` (`ContentView.swift:593`).
3. Call `viewModel.updateBatteryState()` immediately when simulation toggle changes (`ContentView.swift:479`).

### Short-term (polish & correctness)
4. Add `@Environment(\.accessibilityReduceMotion)` guard around wave animation.
5. Pause wave animation on `.onDisappear` (when Settings sheet is shown).
6. Add `accessibilityLabel` / `accessibilityValue` to battery widget and percentage text.
7. Format distance as locale-aware `MeasurementFormatter` output (not raw metres).
8. Show in-settings confirmation after "Set Home to Here" button.
9. Show current HRV value and last-read timestamp in the Sensors section.
10. Make wave speed adaptive to drain rate.

### Medium-term (UX completeness)
11. Replace hardcoded battery dimensions with `GeometryReader`-based proportional sizing.
12. Replace hardcoded `.padding(.top, 80)` with `safeAreaInset`-aware padding.
13. Add first-run onboarding card explaining the app concept and why permissions are needed.
14. Write user-friendly status labels with nuance (Recharging / Full / Draining slowly / etc.).
15. Style Settings sheet to visually match the dark main screen.
16. Fix address autocomplete to float as an overlay, not push Form content down.
17. Animate battery level changes with `withAnimation` instead of jumping every 5 seconds.

### Long-term (feature additions)
18. Add local notification when battery drops below 20%.
19. Add haptic feedback when battery crosses key thresholds (20%, 60%).
20. Add "fully recharged" celebration moment.
21. Add 24-hour battery history sparkline to Settings.
22. Add a WidgetKit extension (Lock Screen + Home Screen widget).
23. Add "recalibrate baseline HRV" button to Sensors section.
24. Add Live Activity / Dynamic Island support for at-a-glance level.
