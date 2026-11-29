# Metro implementation checkpoint

The application has progressed through several implementation and verification cycles.

## Added behavior

- Stopover journeys with a configurable pause, independent boarding directions, full-plan save/share.
- Persistent guided trips: resume after termination, undo progress, optional spoken prompts, a stop
  checklist and a map. Replacing an active trip requires an in-app choice; aborted trips do not count.
- Completed-trip history, monthly summaries based on the last 100 retained trips, and route replay
  recalculated against the currently selected network.
- Offline highlighted journey maps, geographic route views, automatic fitting and reusable layout cache.
- Home/Work/named destinations, one-tap planner shortcuts and named saved journeys.
- Combined station search filters, proximity sorting and truthful unknown-amenity handling.
- Three route optimizers, including quickest estimate, line avoidance and per-network timing settings.
- Local departure reminders that reopen their journey when tapped; no live departure prediction.
- Openable journey links, full text sharing and bilingual paginated PDF itineraries.
- Reviewed JSON updates, offline city/transport packs, source attribution, export and rollback.
- Optional public OSM/Overpass Metro/BRT downloads for selected Iranian cities, with strict ordered
  route conversion and no fabricated reverse services or proximity-based interchanges.
- Direct SibApp subscriptions with the supplied application/annual IDs. No backend or SMS service.

## Validation

The Swift package suites cover routing, stopovers, session serialization, timing, filters,
journey URL validation, dataset validation, OSM conversion and SibApp response handling.
The native app-state script exercises actual application stores and SwiftData, including migration
from the original saved-route schema without losing favorites, recents or bookmarks.

Run `./scripts/check.sh` on a Mac with Xcode and simulator support. It runs the packages, native
state/migration checks, generates the project and builds the app for iOS Simulator.
CI includes the package suites, persistent-state checks and iOS compilation.

Verified at this checkpoint:

| Check | Result |
| --- | --- |
| MetroDomain | 39 tests passed |
| MetroData | 29 tests passed |
| MetroCommerce | 17 tests passed |
| Native stores and SwiftData migration | Passed |
| iOS Debug compilation | Passed |
| iOS Release compilation, unsigned | Passed |
| Secret exclusion / resolved annual configuration | Passed |
| Whitespace checks | Passed |

The final Release build includes the last presentation/callback fixes. iOS visual/device behavior
is still subject to the checks below; compilation is not an end-to-end runtime test.

## Simulator follow-up

On November 28, 2026, all 85 package tests and the native store and migration checks passed again.
The Debug build installed and launched on a slim iPhone 18 Pro simulator running iOS 27.2. In
Maestro, Persian onboarding opened, a shared link loaded the direct Tajrish–Gheytariyeh journey,
and its schematic and geographic map views displayed the same route. The geographic map showed
markers for both endpoints.

## Remaining device checks

- Real SibApp annual checkout, callbacks, renewals, expired access and restore on another installation.
- Live prices on a device with working DNS (the simulator could not resolve api.sibapp.net).
- Live Activity "Arrived" button on a real device. On the slim simulator the activity rendered and
  advanced only after `simslim enable <udid> widgets` and `simslim enable <udid> com.apple.linkd`
  plus a reboot.
- Notification permission/delivery and tapping reminders on a physical device.
- Installed speech voices and Persian/English spoken prompts.
- Visual review of RTL, Dynamic Type, geographic maps and exported PDFs on iOS.
- Actual OSM city/BRT coverage and the public update URL from a connected device.

Source data for more cities has not been claimed as preinstalled or up-to-date. The original
icon/promo changes present before this work were preserved.

## Iteration: November 28, 2026 (Claude)

- Fixed: guided trip, replace-trip choice and resume paywall could not open when the planner was
  inside a sheet (Nearby, map station, journey links). Each host now owns its presentation.
- Fixed: sheets and full-screen covers lost right-to-left layout; the window's trait now follows
  the app language. `A → B` labels use `←` in Persian.
- Monthly package configured; paywall redesigned with live SibApp prices, yearly preselected,
  savings badge and plans above the feature list.
- Home: the from/to card is first; an empty "My places" shows a compact add prompt.
- New Pro feature: guided-trip Live Activity (Lock Screen + Dynamic Island) with an interactive
  "Arrived" button (`TehranMetroWidgets` extension, `Shared/TripActivity.swift`).
- Debug-only "force Pro" switch in Settings for testing.

Verified: 86 package tests, native state checks, Debug simulator build, unsigned Release build
(debug switch absent). On the simulator: trip opened from a journey-link sheet, RTL sheets, Live
Activity rendered on the Lock Screen and the "Arrived" tap advanced the persisted trip.

Build note: `TehranMetro.xcodeproj` is gitignored, so `xcslot xcodebuild` builds a stale project.
Use `xcslot run -- sh -c "xcodegen generate && xcodebuild …"`; it holds the build queue but builds
in the repo with default DerivedData (don't rely on `--products-to`).

## Iteration: November 28, 2026, round 2 (Claude)

- Font: Yekan Bakh (Regular/Medium/Bold, from the owner's Bankino project) replaces Vazirmatn in the
  app, the PDF export and the Live Activity extension. Yekan Bakh is a commercial font; confirm the
  license covers this app.
- Paywall shows 99,000 / 999,000 toman offline (built-in defaults); live SibApp prices replace them.
- Free users see the "Quickest" route mode marked ✦; choosing it opens the paywall.
- Settings: free users get a gradient Pro banner with an Upgrade button.

Verified: Release build (fonts bundled in app and extension), 86 package tests, state checks, and
on the simulator the font, prices, savings badge, Settings banner and locked mode.
