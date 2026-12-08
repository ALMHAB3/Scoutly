# Flight card on the Lock Screen and in the Dynamic Island (iOS)

From six hours before a booked flight until it lands, Scoutly shows a live
card on the iPhone Lock Screen and in the Dynamic Island: route, departure
and arrival times, a countdown ("Departs in 1:23:45"), "Boarding" from 40
minutes before departure, the seats, and "Landed" at the end. Arabic or
English follows the app's language. Needs iOS 16.1 or later.

## What is already in the repository

| Part | File |
|---|---|
| Deciding which flight to show, starting, updating and ending it | `lib/core/live/trip_live_activity.dart` |
| Called when the app opens and when the trips list loads | `lib/global_widgets/app_shell.dart`, `lib/features/trips/logic/trips_controller.dart` |
| SwiftUI design (Lock Screen, Dynamic Island compact/expanded/minimal) | `ios/ScoutlyTripWidget/ScoutlyTripLiveActivity.swift` |
| Widget extension entry point and `Info.plist` | `ios/ScoutlyTripWidget/` |
| App Group entitlements for the app and the extension | `ios/Runner/Runner.entitlements`, `ios/ScoutlyTripWidget/ScoutlyTripWidget.entitlements` |
| `NSSupportsLiveActivities` for the app | `ios/Runner/Info.plist` |

On Android and the web nothing happens: the service checks the platform first.

## One-time setup in Xcode (on a Mac)

The extension's files exist, but Xcode has to be told about them once. This
can't be done from the command line without Xcode.

1. Open `ios/Runner.xcworkspace`.
2. **File → New → Target… → Widget Extension.** Product name
   `ScoutlyTripWidget`, untick "Include Configuration App Intent", embed in
   **Runner**. When asked, click **Activate**.
3. Xcode creates a `ScoutlyTripWidget` folder with sample files. Delete the
   sample Swift files it generated, then drag the files from
   `ios/ScoutlyTripWidget/` in this repository into that group (target
   membership: **ScoutlyTripWidget** only). Use our `Info.plist`.
4. Set the extension's deployment target to **iOS 16.1**.
5. **Signing & Capabilities**, for both **Runner** and **ScoutlyTripWidget**:
   add **App Groups** and tick `group.com.scoutly.app`. Point each target's
   *Code Signing Entitlements* build setting at its `.entitlements` file
   above. Create the group in the Apple Developer account if it asks.
6. Runner only: make sure **Push Notifications** is enabled (the app
   already uses it for Firebase).
7. In `ios/Podfile`, if the build complains about the extension, add it as
   a target with `use_frameworks!` like Runner.
8. Build and run on a real iPhone (the simulator shows Live Activities, but
   the Dynamic Island needs an iPhone 14 Pro or newer, or the simulator for
   one).

## Trying it

Book a flight that departs within the next six hours (simulated payment is
fine), then lock the phone. The card appears after the trips list loads or
the next time the app opens.

## Limits worth knowing

- iOS ends a Live Activity on its own after 8 hours; the six-hour window
  plus a domestic flight stays inside that.
- The countdown runs on the phone by itself. The label (before / boarding /
  in the air) is worked out when iOS redraws the card, which happens when
  the app updates it; at landing time iOS marks the card stale and it shows
  "Landed".
- No server push yet: updates happen when the app runs. Gate changes or
  delays from the airline would need push updates through APNs.
