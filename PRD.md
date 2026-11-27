# Volt — Product Requirements Document
**Version:** 1.1  
**Author:** Carol Zhou  
**Date:** 2026-04-21  
**Status:** Draft

---

## 1. Problem Statement

Volt v1.0 introduced a compelling metaphor — the social battery — and backed it with real sensors (geofencing, Bluetooth crowd sensing, HRV). But user feedback reveals a core gap: **the app tells people what they already know** (you're in a crowd, you're home) rather than informing decisions they actually need to make.

Specifically:
- Introverts don't need confirmation they're tired. They need help **planning ahead**, **recovering intentionally**, and **setting limits without guilt**.
- Extroverts are an entirely unserved audience whose energy problem is the mirror image — they drain in isolation — and the current app has no language for them.
- The battery number is computed from environment proxies (location, device count) but never from how the user actually *feels*, so it drifts from reality and users stop trusting it.

This PRD defines the next phase of Volt: a shift from passive sensor dashboard to **decision-support tool for energy-aware living**, designed for both introvert and extrovert energy types.

---

## 2. Goals

| # | Goal |
|---|---|
| G1 | Increase daily active use by giving users a reason to open the app *before* a social decision, not just after |
| G2 | Make the battery reading trustworthy by anchoring it in self-reported signal, not just environmental proxies |
| G3 | Expand the addressable audience to extroverts without fragmenting the product |
| G4 | Give introverts a concrete tool for setting limits and communicating them |
| G5 | Deliver a relationship-level insight layer that no generic wellness app offers |

### Non-goals (v1.1 scope)
- Social features, sharing, or multiplayer energy comparison
- Clinical or therapeutic positioning
- Android port
- Backend sync or cross-device state (remain local-first)

---

## 3. User Personas

### Persona A — The Depleted Introvert (primary, existing)
**Name:** Maya, 28, UX designer at a mid-size tech company  
**Pattern:** Performs well in meetings but needs hours alone to recover. Frequently over-commits and then cancels last-minute, feeling guilty. Says yes when she should say no because she can't quantify how much she has left.  
**Core need:** Know in advance whether she can handle Thursday's dinner, and have language ready when she can't.

### Persona B — The Isolated Extrovert (new)
**Name:** Daniel, 34, remote software engineer  
**Pattern:** Works from home alone 5 days a week. Doesn't notice his energy dropping until he's irritable and unproductive. Schedules social events reactively (binge on weekends) rather than spreading them through the week.  
**Core need:** Be nudged before isolation becomes depletion, and track which social inputs actually refuel him.

### Persona C — The Curious Middle (secondary, new)
**Name:** Priya, 31, product manager  
**Pattern:** Thinks of herself as ambiverted — energized by some social situations, drained by others. Wants to understand her own patterns better rather than fit a label.  
**Core need:** Discover her personal energy map over time, without being boxed into introvert/extrovert.

---

## 4. Feature Specifications

---

### Feature 1: Energy Type Onboarding

**Priority:** P0  
**Persona:** All  
**Summary:** Replace the single-model "you're an introvert" assumption with an energy type selection during onboarding. All language, thresholds, alerts, and nudges adapt based on the user's type.

#### User Stories
- As a new user, I want to tell the app how I experience social energy so that the battery metaphor feels true to me.
- As an extrovert, I want the app to track isolation drain rather than crowd drain so that it reflects my actual experience.

#### Requirements
| ID | Requirement |
|---|---|
| 1.1 | Onboarding includes an energy type screen after the welcome screen, before permissions |
| 1.2 | Three options: **Introvert** ("I recharge alone"), **Extrovert** ("I recharge with people"), **Ambivert** ("Depends on the situation") |
| 1.3 | Each option shows a one-line description and a representative icon |
| 1.4 | Selection is persisted to UserDefaults and used globally to invert or blend drain/recharge logic |
| 1.5 | Energy type is changeable in Settings at any time |
| 1.6 | For Extroverts: being *home alone* drains the battery; being in a crowd or social location recharges it |
| 1.7 | For Ambiverts: drain rate is modulated by self-report check-ins (Feature 2) rather than fixed type assumptions |

#### Logic Changes per Type

| Signal | Introvert | Extrovert | Ambivert |
|---|---|---|---|
| At home, low device count | Recharge +5%/min | Drain −1%/min (isolation) | Neutral; adjusted by check-in |
| High device count away | Drain (scaled) | Recharge (scaled) | Depends on last check-in sentiment |
| Low HRV (stress) | Multiply drain | Multiply drain | Multiply drain (universal) |

#### Acceptance Criteria
- [ ] Onboarding flow includes energy type screen between welcome and permissions
- [ ] Selecting "Extrovert" inverts the geofence logic: home = drain source, crowd = recharge source
- [ ] Battery status labels update to match type ("Recharging" → "Recharging in the crowd" for extroverts)
- [ ] Energy type persists across app restarts
- [ ] Changing energy type in Settings takes effect on the next 5-second update tick

---

### Feature 2: Quick Check-In (Self-Report Signal)

**Priority:** P0  
**Persona:** Maya, Priya  
**Summary:** Add a lightweight 2-second tap-to-rate check-in that users complete after social events. The check-in calibrates the battery model so it reflects actual felt experience, not just environmental proxy data.

#### User Stories
- As an introvert, I want to log how I felt after an event so the app learns what actually drains me, not just what a sensor guesses.
- As an ambivert, I want my battery to update based on how I actually feel, not a fixed formula.

#### Requirements
| ID | Requirement |
|---|---|
| 2.1 | A persistent but unobtrusive check-in button lives on the main battery screen (bottom area, below status message) |
| 2.2 | Tapping opens a half-sheet with a single question: *"How are you feeling right now?"* |
| 2.3 | Answer is a 5-point energy emoji scale: 😴 → 😕 → 😐 → 🙂 → ⚡ |
| 2.4 | Optional 1-tap context tag: *After work / After social event / Just woke up / Other* |
| 2.5 | Submission takes < 3 seconds and dismisses automatically |
| 2.6 | Check-in response is saved locally with timestamp, context tag, and concurrent sensor readings (device count, HRV, location-is-home boolean) |
| 2.7 | Battery level is nudged ±10% toward the check-in value if it deviates by more than 15 points |
| 2.8 | Check-in history is stored in a local SQLite table (max 365 entries, rolling) |
| 2.9 | Check-in button shows a subtle pulse animation if no check-in has been logged in the past 4 hours |

#### Data Schema
```
check_ins(
  id         INTEGER PRIMARY KEY,
  timestamp  REAL NOT NULL,
  energy     INTEGER NOT NULL,  -- 1–5
  context    TEXT,              -- "after_work" | "after_social" | "woke_up" | "other"
  device_count INTEGER,
  hrv        REAL,
  is_home    INTEGER            -- 0 or 1
)
```

#### Acceptance Criteria
- [ ] Check-in UI opens and closes in < 3 seconds total interaction time
- [ ] Submitting a check-in that is 15+ points away from current battery nudges the level
- [ ] Check-in history is queryable for pattern features (Feature 5)
- [ ] Pulse animation appears on check-in button after 4-hour gap
- [ ] Data persists across app restarts

---

### Feature 3: Event Energy Forecast ("Can I make it?")

**Priority:** P1  
**Persona:** Maya  
**Summary:** Let users enter an upcoming event and receive a prediction of energy cost and recovery time, based on their historical patterns. Converts Volt from a rear-view mirror into a planning tool.

#### User Stories
- As an introvert, I want to know if I have enough battery for Thursday's dinner before I say yes, so I stop over-committing.
- As a user with check-in history, I want the forecast to reflect my real patterns, not a generic formula.

#### Requirements
| ID | Requirement |
|---|---|
| 3.1 | Accessible via a "Plan an event" button in Settings or via a dedicated tab |
| 3.2 | Event entry form: event type (picker), estimated duration (picker, 30min–8hrs), expected crowd size (Small / Medium / Large) |
| 3.3 | Event types: Work meeting / Party / Date / Family gathering / Commute / Conference / Other |
| 3.4 | Output screen shows: estimated energy cost (%), projected post-event battery level, estimated recovery time to return to current level |
| 3.5 | If fewer than 7 check-ins are recorded, use default model rates with a "Based on typical patterns — yours may differ" disclaimer |
| 3.6 | If 7+ check-ins exist, personalize cost estimate using median drain observed in similar contexts from history |
| 3.7 | Output includes a simple recommendation: green ("You're good to go"), yellow ("Go, but protect tomorrow morning"), red ("Consider rescheduling or shortening") |
| 3.8 | Forecast is not persisted; it's a stateless calculation |

#### Estimation Model
```
base_cost_per_hour = lookup(event_type)  // e.g. Party=8%, Work meeting=4%
crowd_multiplier   = {Small:0.8, Medium:1.0, Large:1.5}
personal_factor    = median(similar_check_ins) / base_cost  // 1.0 if no history
estimated_cost     = base_cost_per_hour * duration_hours * crowd_multiplier * personal_factor
recovery_hours     = estimated_cost / recharge_rate_per_hour
```

#### Acceptance Criteria
- [ ] Form takes < 30 seconds to complete
- [ ] Forecast displays within 1 second of submission
- [ ] Disclaimer shown when check-in history < 7 entries
- [ ] Recommendation color matches the three-state logic above
- [ ] Works offline (no network required)

---

### Feature 4: Intentional Recovery Tracking

**Priority:** P1  
**Persona:** Maya, Daniel  
**Summary:** Allow users to log what they're doing during recovery time. The app learns which activities actually restore energy for *this person*, and adjusts the recharge rate accordingly instead of assuming home = uniform recovery.

#### User Stories
- As an introvert, I want the app to know that reading recharges me but social media doesn't, so my recovery estimate is accurate.
- As a user who just got home, I want to quickly log my recovery activity without friction.

#### Requirements
| ID | Requirement |
|---|---|
| 4.1 | When `isHome` transitions from false → true, a non-intrusive bottom banner appears: *"You're home. What are you doing to recover?"* with a dismiss option |
| 4.2 | Quick-select recovery activity chips: 🛁 Bath / 📖 Reading / 🎮 Gaming / 📺 TV / 🎧 Music / 🧘 Meditation / 😴 Napping / Other |
| 4.3 | Selecting an activity starts a tracked recovery session with that activity label |
| 4.4 | Session ends when user leaves home, manually ends it, or starts a new activity |
| 4.5 | Session data stored: activity type, duration, battery delta (end level − start level) |
| 4.6 | After 3+ sessions per activity type, the app personalizes that activity's recharge rate: `personal_rate = observed_delta / duration` |
| 4.7 | Recovery history accessible in a "Recovery Insights" section of Settings |
| 4.8 | Recharge rate table persisted to UserDefaults (keyed by activity type) |

#### Data Schema
```
recovery_sessions(
  id            INTEGER PRIMARY KEY,
  started_at    REAL NOT NULL,
  ended_at      REAL,
  activity      TEXT NOT NULL,
  battery_start REAL,
  battery_end   REAL
)
```

#### Acceptance Criteria
- [ ] Banner appears within 10 seconds of arriving home
- [ ] Activity selection is one tap, no modal
- [ ] Personalized recharge rates take effect after 3 sessions per activity
- [ ] Battery draining (phone usage, stress) can still reduce level during a recovery session — session tracks net delta
- [ ] Banner is suppressible ("Not now" persists for 24 hours)

---

### Feature 5: Relationship Energy Map

**Priority:** P2  
**Persona:** Priya, Maya  
**Summary:** Let users tag social events with a person or group name. Over time, Volt builds a personal map of which relationships are energizing vs. draining. This is the insight layer no generic wellness app provides.

#### User Stories
- As a user with check-in history, I want to see which people in my life cost the most energy and which ones restore it.
- As an ambivert, I want to discover that certain social situations are actually restorative so I stop avoiding them.

#### Requirements
| ID | Requirement |
|---|---|
| 5.1 | Check-in (Feature 2) gains an optional fourth step: *"Who were you with?"* — free-text with autocomplete from previous entries |
| 5.2 | Person/group names are stored locally and never leave the device |
| 5.3 | A new "Relationships" screen (accessible from Settings) shows a ranked list of tagged people/groups |
| 5.4 | Each entry shows: average energy impact (±%), number of logged interactions, and a trend sparkline |
| 5.5 | Entries are color-coded: green (net positive), yellow (neutral), red (net negative) |
| 5.6 | Minimum 3 tagged interactions required before a person appears on the list |
| 5.7 | Users can rename or delete entries |
| 5.8 | No cloud sync; all data local |

#### Acceptance Criteria
- [ ] Person tagging is optional and skippable in < 1 second
- [ ] Relationship screen renders with ≥ 1 qualifying entry
- [ ] Color coding reflects net battery delta, not just drain
- [ ] Minimum 3 interactions enforced before surfacing an entry
- [ ] Deleting an entry removes all associated check-in tags from storage

---

### Feature 6: Limit-Setting Mode & Boundary Scripts

**Priority:** P1  
**Persona:** Maya  
**Summary:** When battery drops below a user-defined threshold, Volt enters Limit-Setting Mode: it surfaces gentle, pre-written scripts the user can send to decline invitations without guilt, and optionally activates a do-not-disturb schedule.

#### User Stories
- As an introvert, when I'm depleted I want the app to give me words to say no with, because I always struggle to find them in the moment.
- As a user below 20% battery, I want the app to actively protect my recovery time, not just show me a red battery.

#### Requirements
| ID | Requirement |
|---|---|
| 6.1 | User sets a "protection threshold" in Settings (default 25%, range 10–40%) |
| 6.2 | When battery drops to or below threshold, a persistent but dismissible banner appears at the top of the main screen |
| 6.3 | Banner text: *"You're running low. Protect this time?"* with two actions: **See Scripts** and **Dismiss** |
| 6.4 | "See Scripts" opens a sheet with 4–6 ready-to-copy message templates |
| 6.5 | Scripts are categorized: Declining a plan / Leaving early / Asking for quiet time / Postponing a call |
| 6.6 | Each script has a one-tap copy-to-clipboard action |
| 6.7 | Scripts are editable; users can personalize and save their own versions |
| 6.8 | Optionally, activating Limit-Setting Mode triggers a system Focus shortcut (via URL scheme to Shortcuts app) |
| 6.9 | Scripts and threshold setting persisted to UserDefaults |

#### Default Script Examples
- *"Hey, I'm not going to make it tonight — really need a quiet evening. Let's reschedule soon!"*
- *"I have to head out a bit early, but really glad I came."*
- *"Could we move this call to [tomorrow]? I'm a bit stretched today."*

#### Acceptance Criteria
- [ ] Banner appears within the next 5-second tick after threshold is crossed
- [ ] Scripts copy to clipboard with a single tap and show a confirmation toast
- [ ] Custom scripts save and persist across restarts
- [ ] Banner can be dismissed for 1 hour without re-appearing
- [ ] Protection threshold slider in Settings updates in real time

---

## 5. Information Architecture Changes

```
Main Screen
├── Battery graphic (existing)
├── Status message (existing)
├── Check-in button [NEW — Feature 2]
└── Limit-Setting banner [NEW — Feature 6, conditional]

Settings Sheet
├── My Home (existing)
├── Current Location (existing)
├── Sensors (existing)
├── Energy Type [NEW — Feature 1]
├── Protection Threshold [NEW — Feature 6]
├── Recovery Insights [NEW — Feature 4]
├── Relationship Map [NEW — Feature 5]
└── Plan an Event [NEW — Feature 3]

Onboarding Flow
├── Welcome (existing)
├── Energy Type Selection [NEW — Feature 1]
├── Feature Cards (existing, updated copy)
└── Permissions (existing)
```

---

## 6. Design Principles

1. **Sub-3-second interactions.** Any new input (check-in, activity tag, person tag) must be completable in under 3 seconds. Never block the user mid-task.
2. **Everything is optional.** No feature requires another. A user who never checks in still gets the base sensor experience. A user who never tags people still gets forecasting once they have enough check-ins.
3. **Local first, always.** No feature requires a network connection. All personal data (check-ins, relationships, scripts) stays on-device.
4. **Language matches energy type.** All status strings, messages, and nudges adapt to the user's energy type selection. No hardcoded introvert-only copy.
5. **No guilt, no pressure.** The app should never make users feel bad for being low. Limit-Setting Mode is framed as protection, not failure.

---

## 7. Technical Notes

### New Data Layer
- Introduce a lightweight SQLite wrapper (or use SwiftData if targeting iOS 17+) for check-ins, recovery sessions, and relationship tags
- Keep UserDefaults for scalar settings; move structured data to the database
- All database writes happen off the main thread

### Architecture
- Refactor `ContentView.swift` (currently 816 lines, all in one file) into discrete View and ViewModel files before building new features — new features layered onto the monolith will compound existing debt
- Separate `BatteryViewModel` from UI framework imports (`Color`) to enable unit testing of forecast and pattern logic
- Delete `BatteryManager.swift` (dead code with hardcoded backend IP)

### Energy Type Logic
- Introduce an `EnergyType` enum (`.introvert`, `.extrovert`, `.ambivert`) stored in UserDefaults
- Pass it into `BatteryViewModel` as a dependency so drain/recharge logic branches cleanly
- Avoid duplicating the update loop — use a single `drainDelta(for:)` function that takes energy type as a parameter

### Forecast Model
- Pure function, no side effects, fully unit-testable
- Input: event type, duration, crowd size, check-in history array, current battery
- Output: `ForecastResult` struct with `estimatedCost`, `projectedLevel`, `recoveryHours`, `recommendation`

---

## 8. Success Metrics

| Metric | Baseline (v1.0) | Target (v1.1, 90 days) |
|---|---|---|
| D7 retention | Unknown | 30% |
| Check-ins per active user per week | 0 | 5+ |
| Forecast feature opens per week (among users with 7+ check-ins) | 0 | 2+ |
| Users who edit or create a boundary script | 0 | 15% of DAU |
| Extrovert/Ambivert energy type selection | 0% | 35%+ of new users |
| Sessions where Limit-Setting banner was acted on (not dismissed) | 0 | 20% of triggers |

---

## 9. Release Scope

### v1.1 — Foundation (8–10 weeks)
- [ ] Feature 1: Energy Type Onboarding
- [ ] Feature 2: Quick Check-In
- [ ] Architecture refactor (prerequisite for all features)
- [ ] Fix Info.plist privacy strings (App Store blocker)
- [ ] Delete BatteryManager.swift dead code

### v1.2 — Planning Layer (6–8 weeks after v1.1)
- [ ] Feature 3: Event Energy Forecast
- [ ] Feature 4: Intentional Recovery Tracking
- [ ] Feature 6: Limit-Setting Mode & Boundary Scripts

### v1.3 — Insight Layer (6–8 weeks after v1.2)
- [ ] Feature 5: Relationship Energy Map
- [ ] Pattern-based personalization for forecast (requires check-in history from v1.1)

---

## 10. Open Questions

| # | Question | Owner | Due |
|---|---|---|---|
| Q1 | ~~Should Ambivert mode use a sliding scale during onboarding (rather than a single choice) to calibrate the initial model?~~ **Decided: Yes — Ambivert onboarding will use a sliding scale to set the initial introvert/extrovert blend ratio, rather than a single binary choice.** | Carol | ✅ Resolved 2026-04-21 |
| Q2 | Does the relationship tagging feature carry any privacy/sensitivity risk that requires an explicit in-app privacy notice? | Carol | Before v1.3 spec lock |
| Q3 | Is iOS Focus integration (Feature 6.8) worth the implementation complexity, or should we cut it from v1.2? | Carol | Before v1.2 dev start |
| Q4 | Should recovery activity suggestions be surfaced on the Apple Watch if a companion app is built? | Carol | Post v1.3 |
| Q5 | For the forecast model, is 7 check-ins a reasonable threshold for personalization, or should it be lower given typical usage patterns? | Carol | Before v1.2 dev start |
