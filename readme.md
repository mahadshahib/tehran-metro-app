<img width="100px" src="https://upload.wikimedia.org/wikipedia/commons/thumb/7/75/Tehran_Metro_Logo.svg/200px-Tehran_Metro_Logo.svg.png"/>

# مترو همراه (Metro Hamrah) — Native iOS App

A production-quality, **offline-first** native iOS app (Swift + SwiftUI, iOS 17+)
for the Tehran Metro: browse lines and stations, plan journeys with step-by-step
directions, view a custom schematic map, and find the nearest station. Fully
bilingual (Farsi / English) with first-class RTL support. A product of **CheetahTeam**.

### Features
- **Lines & stations** — official colors, ordered stations, interchange badges,
  facilities, Persian-correct search.
- **Schematic map** — custom Canvas-drawn, pan/zoom, tappable, line-colored.
- **Journey planner** — line-aware Dijkstra; *fewest transfers* vs *fewest stops*;
  "board Line X toward terminal Y, ride N stops, transfer at Z" directions with an
  approximate time.
- **Nearby (offline-first)** — live GPS tracking with the nearest station updating
  as you move, plus an **Explore map** mode whose crosshair finds the nearest
  station to any point with no GPS/connection at all. Walking-time estimates,
  an online/offline indicator (only map *tiles* need a connection), and one-tap
  external walking directions (Neshan → Apple → Google).
- **Personalization** — favorites, saved routes, recents (SwiftData); language,
  theme, and name-display settings; route sharing.

### Commuter features

- **Stopover journeys**: an intermediate station, a pause duration and separate boarding directions.
- **Trip companion**: offline manual stop progress, automatic recovery after closing the app,
  optional spoken guidance, transfer prompts, completion history and monthly summaries.
- **Live Activity (Pro)**: the guided trip on the Lock Screen and Dynamic Island, with an
  "Arrived" button that advances the trip without opening the app.
- **Journey maps**: highlight the entire route on an offline schematic or a geographic map.
- **Home, Work and named places**: saved station shortcuts for regular destinations.
- **Station explorer**: combine line, interchange and amenity filters with proximity ordering.
- **Sharing**: openable `metro://journey` links, full text directions and paginated PDF itineraries.
- **Departure reminders**: local, one-time notifications based on the planned departure.
- **Network library**: review and install JSON updates, switch offline city/transport packs,
  export packs and roll back to the previous version.
- **OpenStreetMap downloads**: on-demand searches for Metro/BRT routes in selected Iranian cities.
  Only complete PTv2 sequences are accepted. Actual coverage depends on the public source and
  has not been verified live in this workspace. No additional city is advertised as preinstalled.

### Metro Pro and SibApp

Pro includes stopovers, line avoidance, three-way route comparison, quickest-estimate routing,
guided trips and departure planning/reminders. Core maps, search, favorites, named places,
network management and itinerary exports remain free. Time assumptions are editable per network.
All travel times remain estimates; there is no live timetable or disruption feed.

Purchases, restore by phone, validation and expiry checks talk **directly to SibApp**. No backend,
account service or SMS deployment is required. Monthly (۹۹٬۰۰۰ تومان) and yearly (۹۹۹٬۰۰۰ تومان)
plans are configured; the paywall shows live prices from SibApp.

See [SibApp configuration](SIBAPP_SETUP.md), [network data format](TRANSIT_DATA.md), and
[implementation and validation notes](DEVELOPMENT_CHECKPOINT.md).

### Build & run
```bash
brew install xcodegen          # one-time
./scripts/fetch-fonts.sh       # optional: Vazirmatn Persian font
xcodegen generate              # creates TehranMetro.xcodeproj
open TehranMetro.xcodeproj      # build the "TehranMetro" scheme (iPhone, iOS 17+)
```
Run the engine/data tests without Xcode:
```bash
swift test --package-path Packages/MetroCommerce
swift test --package-path Packages/MetroDomain
swift test --package-path Packages/MetroData
./scripts/check-app-state.sh   # macOS: persistence, data migration and offline pack checks
```

See [`ARCHITECTURE.md`](ARCHITECTURE.md) for the design and
[`DATA_REPORT.md`](DATA_REPORT.md) for the data assessment.

---

# Tehran Metro Graph Data

This repository contains data related to the Tehran Metro stations. The data is available in JSON format as a graph structure data, providing different options for utilizing the data.

## Repository Contents

1. `data/stations.json`: This file contains the Tehran Metro stations data in JSON format. It includes information such as station names, coordinates, and other relevant details.

## Data Structure (data/stations.json)

The data in this repository follows a specific structure to represent the Tehran Metro stations. Here's an overview of the structure:

### Station Properties

Each station is represented by an object containing the following properties:

- `"disabled"`: A boolean value indicating if the station is disabled or not.
- `"name"`: The name of the station in English.
- `"translations"`: An object containing translations of the station name in different languages.
  - `"fa"`: The name of the station in Persian (Farsi).
  - **_[Other Languages]_**: You can add more language translations as needed.
- `"colors"`: An array of color codes associated with the station. This can be used to represent the station on maps or in visualizations.
- `"lines"`: An array of line numbers associated with the station. This indicates the metro lines that pass through the station.

Example:

```json
{
    "Tajrish": {
        "name": "Tajrish",
        "translations":{
          "fa": "تجریش"
        },
        "lines": [1],
        "longitude": "51.433643000000004",
        "latitude": "35.804501",
        "address": "خیابان شریعتی-ضلع جنوب غربی میدان قدس",
        "wc": false,
        "coffeeShop": false,
        "groceryStore": false,
        "fastFood": false,
        "atm": false,
        "relations": ["Gheytariyeh"]
    },
    ...
}
```

### Station Relations

Each station can have relations with other stations. These relations are represented as an array of names within the station object.

Example:

```json
{
    "Gheytariyeh": {
        ...
        "relations": ["Tajrish", "Shahid Sadr"]
    },
    ...
}
```
## Projects
this is the list of project that use this data to build and developed application
- [MetroYab](https://github.com/m4tinbeigi-official/MetroYab) by m4tinbeigi-official
- [tehran-metro Android app](https://github.com/mosayeb-a/tehran-metro) by mosayeb-a
- [tehran metro Api](https://github.com/erfan-rfmhr/tehran-metro-backend) by erfan-rfmhr

## Contribution Guide

We welcome contributions to this project! To contribute, please follow these steps:

1. Open an issue describing the changes or additions you want to make.
2. Wait for the repository owner to review and accept your issue. If the issue requires significant implementation time, please ensure it is approved before starting.
3. Once approved, create a new branch from the `main` branch and commit your changes to this branch.
4. Submit a pull request (PR) from your branch to the `main` branch. If your changes require testing, create your PR to the `develop` branch instead.

**Important:** Please adhere to this workflow; otherwise, we may have to close PRs that do not follow these guidelines.

## License

The data in this repository is licensed under the [Open Data Commons License](https://opendatacommons.org/licenses/). Please refer to the license file for more details on the terms and conditions of using the data.

If you have any questions or suggestions regarding the data or this repository, feel free to open an issue or contact me.
