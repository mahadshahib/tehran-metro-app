# Architecture

A native iOS app (Swift + SwiftUI, iOS 17+) for the Tehran Metro, built as a
daily-driver commuter app. Clean three-layer separation with the domain layer
kept free of any Apple UI frameworks so the routing engine and data logic are
unit-testable in isolation.

```mermaid
flowchart TD
  App["SwiftUI app"] --> Domain["MetroDomain"]
  App --> Data["MetroData"]
  App --> Commerce["MetroCommerce"]
  Data --> Domain
  Commerce --> SibApp["SibApp API"]
```

## Layers

### Domain — `Packages/MetroDomain` (pure Swift, no UIKit/SwiftUI/MapKit)
- **Models**: `Station`, `Line`, `Coordinate`, `Facilities`, `AppLanguage`.
- **`MetroNetwork`**: immutable graph container; search + nearest-station queries.
- **`RoutingEngine`**: line-aware Dijkstra over `(station, line)` states with a
  transfer penalty; three modes (`fewestTransfers`, `fewestStops`, `fastestEstimated`); produces
  `Route` → `RouteLeg`s with "board line X toward terminal Y" directions.
- **`PersianNormalizer`**: yeh/kaf normalization, ZWNJ, digits, diacritics.
- **`TravelEstimate`**: assumption-based time (no timetable exists), clearly
  flagged approximate. `RouteTiming` stores per-network timing assumptions. `JourneyPlan`
  composes independent rides around a stopover; `TripSession` validates and serializes progress.

### Data — `Packages/MetroData` (knows the JSON shape; nothing above it does)
- **`StationDTO`**: `Decodable` mirror of the raw file (string coords, `disabled`,
  the `fastFoodn` typo, nullable amenities).
- **`MetroDataLoader`**: loads bundled `stations.json`, **symmetrizes** adjacency
  edges (heals the `Shahid Sadr` self-edge / asymmetries), inverts `disabled` →
  `isInService`, maps DTO → domain, caches the network. The source file is never
  mutated.
- **`LineBuilder`**: reconstructs each line's station order from the relation
  chain and splits real-world forks (Line 1, Line 4) into trunk + branches.

### Presentation — `App/Sources`
- `AppModel` (network + engine), `AppSettings` (`@Observable`, persisted).
- `DesignSystem`: hex colors, tokens, `LineBadge`/`StationRow`, Vazirmatn font.
- `Localization`: bilingual `Loc` strings + locale-aware `Numerals`.
- `Persistence`: SwiftData models (`FavoriteStation`, `SavedRoute`,
  `RecentStation`) + `UserDataStore`.
- `Features`: Lines, SchematicMap, Journey, Nearby, Settings, Favorites, Places, Trips,
  Networks and Export. Trip snapshots/places use local preferences; station bookmarks and
  saved journeys use SwiftData. Existing data migration is exercised by the native test script.
- `TransitLibrary`: bounded JSON downloads/imports, validated city packs, offline storage,
  source attribution, export and rollback. OSM conversion preserves explicit direction and stop areas.
- `DepartureReminders`: system-scheduled local notifications; taps open a validated journey link.
- `JourneyPDF`: a bilingual, paginated itinerary rendered locally using UIKit.

### Commerce — `Packages/MetroCommerce`
- Direct SibApp requests using the documented Secret-Key header. No Metro backend.
- Phone-based purchase lookup with pagination; application/package checks; validate and
  subscription endpoints; cache only the returned expiry. Network errors never become
  a fabricated "no subscription" result. Keychain holds the phone and validated cache.
- The token comes from a Git-ignored Xcode configuration. See `SIBAPP_SETUP.md`.

## Key decisions
- **Offline-first**: all core features (browse, search, schematic map, routing)
  run with zero network. Only the external-maps handoff (Neshan → Apple → Google)
  and MapKit tiles use the network. SibApp checks and optional data downloads also require a
  connection; downloaded network packs and validated, unexpired access remain usable offline.
- **Per-app language override** independent of the system language; numerals and
  calendars go through locale-aware system formatters.
- **Color is data-driven** (read from each station's `colors` array) and always
  paired with a line number — never color alone.
- **Disabled stations** are shown in browse with a "not yet open" badge but are
  excluded from routing.

## Project generation & CI
- The Xcode project is generated from `project.yml` via **XcodeGen** (no fragile
  `.pbxproj` in git). The three SPM packages are referenced as local packages.
- **GitHub Actions** (`.github/workflows/ios-ci.yml`):
  - `package-tests`: `swift test` for `MetroDomain`, `MetroData` and `MetroCommerce`, plus a check
    that the bundled data matches `data/stations.json`, along with native app-state/migration checks.
  - `ios-build`: `xcodegen generate` then `xcodebuild` for the iOS Simulator.

## Testing
- Routing (synthetic network + several known real routes incl. multi-transfer),
  data decoding (150 stations, connectivity, symmetry, line/color consistency),
  Persian search normalization, and numeral formatting.
