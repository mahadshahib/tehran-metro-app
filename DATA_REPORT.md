# DATA_REPORT.md — Tehran Metro Data Assessment (Phase 0)

> Source of truth: `data/stations.json` in this repository. No values below are
> invented — every figure was derived by parsing the actual file. Where the data
> is missing, ambiguous, or self-contradictory, it is flagged explicitly as an
> **open question / data bug** rather than papered over.

---

## 1. File Inventory

| Item | Finding |
|---|---|
| Data files | A single file: **`data/stations.json`** |
| Format | JSON (a single top-level **object/dictionary**, not an array) |
| Size | ~153 KB (152,801 bytes), 4,791 pretty-printed lines |
| Encoding | UTF-8, valid JSON, Persian text stored as native Unicode |
| Other repo assets | `visualization/index.html` (a standalone D3-style force-graph web demo — **not** reusable in iOS, but useful as a reference for how edges/colors are interpreted); `readme.md`, `LICENSE.md`, tooling (`package.json`, `.prettierrc`, pnpm lockfile). |

**Organization.** The JSON is keyed by the station's **English name** (e.g. `"Tajrish"`,
`"Imam Khomeini"`). The key doubles as the station's unique ID *and* as the token
used inside other stations' `relations` arrays. There is no separate `lines.json`
or `id` field — line and adjacency information is embedded per-station.

---

## 2. Schema

### 2.1 Station object — fields actually present

Parsed across all **150** stations. "Coverage" = how many of the 150 stations have the key.

| Field | Type | Coverage | Notes |
|---|---|---|---|
| `name` | String | 150/150 | English name; equals the dictionary key. |
| `translations` | Object | 150/150 | **Only key present is `fa`.** No `en` inside (English lives in `name`). No other languages despite README implying extensibility. |
| `translations.fa` | String | 150/150 | Persian name. Present & non-empty for **every** station. |
| `lines` | Array&lt;Int&gt; | 150/150 | Line numbers (1–7). Multi-element ⇒ interchange. |
| `colors` | Array&lt;String&gt; | 150/150 | Hex colors, **positionally parallel to `lines`** (verified: 0 length mismatches). |
| `latitude` | String | 150/150 | **Stored as a string**, e.g. `"35.804501"`. Needs parsing. |
| `longitude` | String | 150/150 | Same. All 150 parse to valid coords inside the Tehran bounding box. |
| `address` | String | **147/150** | Persian address. Missing on `Allameh Jafari`, `Chaharbagh`, `Ayatollah Kashani` (all in the disabled cluster — see §4). |
| `relations` | Array&lt;String&gt; | 150/150 | Adjacency list (neighbor station keys). **This is the graph.** See §5. |
| `disabled` | Bool | 150/150 | **Means "station not in service / under construction", NOT wheelchair accessibility.** 17 stations were `true` in the original file; 6 are since the December 2026 update (§11). |

### 2.2 Facility / amenity flags (all Bool unless noted)

Present on essentially all stations, a few nullable:

`wc` (147), `elevator` (150), `blindPath` (150, tactile paving), `atm` (148),
`coffeeShop` (148), `fastFood` (147), `groceryStore` (148), `cleanFood` (150),
`bicycleParking` (150), `creditTicketSales` (150), `waitingChair` (150),
`camera` (150), `metroPolice` (150), `fireExtinguisher` (150),
`fireSuppressionSystem` (150), `trashCan` (150), `smoking` (150),
`petsAllowed` (150), `freeWifi` (150),
`prayerRoom` (Bool **or null** — null on 19), `waterCooler` (Bool **or null** — null on **145**, i.e. almost always null).

**Typo field:** `fastFoodn` appears on exactly **one** station (`Ayatollah Taleghani`) — clearly a misspelling of `fastFood`. Will be ignored/normalized.

### 2.3 Confirmation of the §3 checklist items

| Required-by-brief | Present? | Detail |
|---|---|---|
| Persian (fa) name | ✅ | `translations.fa`, 150/150. |
| English (en) name | ✅ | `name` (and dict key), 150/150. |
| Line membership | ✅ | `lines`, 150/150. |
| **Station order within a line** | ⚠️ **Implicit only** | No index/sequence field. Order must be **reconstructed by walking the `relations` chain filtered to a line.** Viable but see branch caveat (§5). |
| Interchange / transfer stations | ✅ (derivable) | A station with `lines.count > 1` is an interchange. **18** such stations found. Transfers are *not* separate edges — they are implicit at the shared node. |
| Coordinates | ✅ | lat/lng (strings). 150/150 valid. |
| Accessibility | ⚠️ Partial | `elevator`, `blindPath` exist. **No** dedicated wheelchair/step-free flag. (`disabled` ≠ accessibility.) |
| Parking | ⚠️ | Only `bicycleParking`. No car-park flag. |
| Restrooms | ✅ | `wc`. |
| First/last train times | ❌ **Absent** | No timetable data at all. |
| Fare info | ❌ **Absent** | None. |
| Line colors | ✅ | Per-station `colors`, consistent per line (§3). |
| Official line identifiers | ⚠️ | Only the integer line number (1–7). No official names/codes beyond the number + color. |

---

## 3. Line ↔ Color Mapping (derived, 100% internally consistent)

Every station's `colors[i]` matches its `lines[i]`. Aggregating across all stations,
each line maps to **exactly one** color (no conflicts):

| Line | Color (hex) | Station count | Terminals (deg-1 nodes) |
|---|---|---|---|
| **1** | `#E0001F` (red) | 33 | Tajrish — Kahrizak / **Shahr-e Parand** (branch) |
| **2** | `#2F4389` (dark blue) | 22 | Farhangsara — Tehran (Sadeghiyeh) |
| **3** | `#67C5F5` (light blue) | 25 | Qa'em — Azadegan |
| **4** | `#F8E100` (yellow) | 23 | Shahid Kolahdooz — Mehrabad T4&6 / Allameh Jafari (branch) |
| **5** | `#007E46` (green) | 13 | Tehran (Sadeghiyeh) — Shahid Sepahbod Qasem Soleimani |
| **6** | `#EF639F` (pink) | 31 | Haram-e Hazrat-e Abdol Azim — Kouhsar |
| **7** | `#7F0B74` (purple) | 22 | Varzeshgah-e Takhti — Meydan-e Ketab |

This matches the brief's rough reference list (1 red, 2 dark blue, 3 light blue,
4 yellow, 5 green, 6 pink, 7 purple) — **confirmed against data, exact hex values
above will be the single source of color truth.** (Line 5 is the express/suburban line.)

**18 interchange stations:** Shahid Beheshti [1,3], Darvazeh Dolat [1,4], Imam Khomeini
[1,2], Meydan-e Mohammadiyeh [1,7], Imam Hossein [2,6], Darvazeh Shemiran [2,4],
Shahid Navab-e Safavi [2,7], Shademan [2,4], Tehran (Sadeghiyeh) [2,5], Teatr-e Shahr
[3,4], Mahdiyeh [3,7], Towhid [4,7], Eram-e Sabz [4,5], Shohada-ye Hefdah-e Shahrivar
[6,7], Meydan-e Shohada [4,6], Shohada-ye Haftom-e Tir [1,6], Meydan-e Hazrat Vali Asr
[3,6], Daneshgah-e Tarbiat Modarres [6,7]. *(All [a,b] pairs — no triple interchanges.)*

---

## 4. Data Quality

**Good news:** Persian text is already normalized to **Persian** glyphs — 0 names contain
Arabic yeh (`ي`) or Arabic kaf (`ك`). 9 names contain a ZWNJ/half-space. No duplicate
English names, no duplicate Persian names. All coordinates parse and fall inside Tehran.
The full relation graph is **a single connected component (150/150 nodes).**

**Issues found (will be handled in the data layer, source file left untouched unless you approve a fix):**

1. **Self-referential relation bug — `Shahid Sadr`** (fixed in the data, 23 December 2026)**.** Its `relations` are
   `["Gheytariyeh", "Shahid Sadr"]` — it lists **itself**. It almost certainly
   should list `Qolhak` (because `Qolhak` lists `Shahid Sadr`, but the reverse edge
   is missing). This is the source of 1 of 2 graph asymmetries. **Recommended fix:**
   treat the graph as undirected (symmetrize edges) at load time, which auto-repairs
   this; optionally also drop self-edges. → repairs cleanly.

2. **`Chaharbagh` / `Ayatollah Kashani` / `Allameh Jafari` cluster (disabled NW segment).**
   - `Chaharbagh` is tagged line **4** but its only relations point to line-6 stations,
     leaving it **isolated within line 4** and producing 3 cross-line relation edges.
   - `Ayatollah Kashani` (line 6) ↔ `Allameh Jafari` (line 4) is a cross-line edge with
     no return edge.
   - All three are in the `disabled` set and lack addresses. This looks like a
     half-entered future extension. **Recommended:** by default exclude `disabled`
     stations from routing/graph, which sidesteps the inconsistency; surface them in
     browse with a "not yet open" badge. Flag for your call (§12.7).

3. **17 `disabled` (closed / under-construction) stations**, including some tagged as
   interchanges (e.g. Shohada-ye Hefdah-e Shahrivar). Routing must **exclude** these by
   default or it will plan journeys through non-existent service.

4. **3 missing addresses** and **typo field `fastFoodn`** (1 station) — cosmetic;
   handled by optional fields + ignoring the typo key.

5. **`waterCooler` is null on 145/150**, `prayerRoom` null on 19 — model these as
   optional `Bool?` (null = "unknown", render as "no data" rather than "absent").

*(Superseded: station status in the file was corrected in December 2026, see §11.)*

None of these block the core app. **I propose to keep `data/stations.json` byte-for-byte
as shipped and do all repair/normalization in the loader**, so we stay in sync with
upstream. (Alternative: commit a corrected copy — your call, §12.7.)

---

## 5. Graph Viability (the make-or-break question for the journey planner)

**Verdict: ✅ A connected, routable transit graph CAN be built.**

- **Nodes** = stations. **Edges** = `relations` (adjacency), treated as **undirected**
  (symmetrized to auto-heal the 2 asymmetric/self edges).
- **Transfers are implicit:** an interchange is a single node carrying multiple lines,
  so a path can change lines "for free" at that node. To apply a **transfer penalty**
  and to produce "board line X toward terminal Y" directions, routing must be
  **line-aware**: expand each node into per-line states (or detect line changes along
  the path and charge a penalty + emit a transfer step). I recommend modeling routing
  over **(station, line) states** with intra-station transfer edges carrying the penalty.
- **Station order within a line is reconstructed by walking the relation chain** filtered
  to that line — verified to work: each line is a path from one terminal to another.

**Important caveat — branches (real, not a bug):**
- **Line 1** branches at `Shahed - BagherShahr` → toward **Kahrizak** vs **Shahr-e Parand**
  (3 terminals; the real southern Y-split).
- **Line 4** branches at `Bimeh` → toward **Mehrabad Airport T4&6** (3 terminals; the real
  airport spur).

Branches mean "direction toward terminal" is **not** a single terminal per line — the
planner must compute the *correct* terminal for the rider's actual travel direction along
the branch they're on, not just "the end of the line." This is handled, but it's the one
piece of genuine routing nuance, so I'm calling it out now.

**Estimated travel time:** with no timetable in the data, time can only be an
**assumption-based estimate** (fixed seconds/stop + seconds/transfer), clearly labeled
"approx." (see §12.5).

---

## 6. Proposed Swift Data Model (maps 1:1 to source; domain layer, framework-free)

```swift
// ---------- Domain (pure, no SwiftUI/MapKit) ----------

struct Station: Identifiable, Hashable, Sendable {
    let id: StationID            // = English key, stable unique id
    let nameEN: String
    let nameFA: String
    let lines: [Line.ID]         // 1...7
    let coordinate: Coordinate   // parsed from string lat/lng
    let addressFA: String?       // optional (3 missing)
    let isInService: Bool        // = !disabled
    let neighbors: [StationID]   // raw relations (symmetrized at load)
    let facilities: Facilities
    var isInterchange: Bool { lines.count > 1 }
}

struct Coordinate: Hashable, Sendable { let latitude: Double; let longitude: Double }

struct Line: Identifiable, Hashable, Sendable {
    let id: Int                  // 1...7
    let color: Hex               // exact hex from data, single source of truth
    let nameEN: String           // "Line 1"
    let nameFA: String           // "خط ۱"
    let orderedStations: [StationID] // reconstructed; branches modeled explicitly
    let terminals: [StationID]
}

// Facilities: optional Bool so null = unknown, false = absent, true = present
struct Facilities: Hashable, Sendable {
    let restroom, elevator, tactilePaving, atm, coffeeShop, fastFood,
        groceryStore, cleanFood, bicycleParking, creditTicketSales,
        waitingChair, cctv, metroPolice, fireExtinguisher,
        fireSuppression, trashCan, freeWifi: Bool?
    let prayerRoom, waterCooler: Bool?     // frequently null
    let smokingAllowed, petsAllowed: Bool?
}

// ---------- Data layer (knows the file format) ----------
// StationDTO: Decodable mirror of the raw JSON (latitude/longitude as String,
// `disabled`, `fastFoodn` tolerated, etc.) → mapped into the domain types above.
// MetroGraph: adjacency built once, cached; provides line-aware edges + transfer penalty.
```

Rationale: keep `lat/lng` parsing, the `disabled→isInService` flip, edge symmetrization,
and the `fastFoodn` typo entirely inside the data layer so the domain stays clean and
the source file is untouched.

---

## 7. Proposed Architecture & Folder Layout

Clean 3-layer separation; domain is framework-free and unit-testable. I recommend two
**local SPM packages** to enforce the boundary, with the app target on top.

```
TehranMetro/                      (Xcode project, iOS 17+)
├─ App/                           App entry, root tabs, DI composition
├─ Packages/
│  ├─ MetroDomain/   (SPM)        Pure Swift: Station, Line, MetroGraph,
│  │                              RoutingEngine (Dijkstra, modes), search
│  │                              normalization. NO SwiftUI/MapKit. Fully tested.
│  └─ MetroData/     (SPM)        StationDTO + decoder, loads bundled stations.json,
│                                 maps DTO→domain, symmetrizes graph, caches.
├─ Features/                      SwiftUI + @Observable view models (MVVM)
│  ├─ Lines/  Stations/  SchematicMap/  Journey/  NearbyMap/  Favorites/  Settings/
├─ DesignSystem/                  Color/spacing/type tokens, reusable components,
│                                 Vazirmatn font, line badges
├─ Persistence/                   SwiftData models (favorites, recents, saved routes)
├─ Resources/                     stations.json, Vazirmatn fonts, Localizable.xcstrings
└─ Tests/                         Swift Testing: routing, loading, graph, search/numerals
```

- **Data layer:** `MetroData` — only place that knows the JSON shape.
- **Domain layer:** `MetroDomain` — models, graph, routing, Persian search normalization.
  No Apple UI frameworks → testable in isolation, fast.
- **Presentation:** `Features/*` SwiftUI views (dumb) + `@Observable` view models.
- **Persistence:** SwiftData for *user* data only; static metro data stays immutable & bundled.

---

## 8. Open Decisions (§12) — my recommendations

| # | Decision | Recommendation | Why |
|---|---|---|---|
| 1 | Min iOS | **iOS 17** | Enables `@Observable`, SwiftData, String Catalogs cleanly. |
| 2 | Devices | **iPhone first, iPad later** | Focus the core; adaptive layout comes in Stretch. |
| 3 | Schematic map RTL | **Geography fixed, surrounding chrome mirrors** | Maps shouldn't flip; UI should. Industry norm. |
| 4 | External maps priority | **Neshan → Apple → Google** | Neshan is the dominant, locally-accurate maps app in Iran. |
| 5 | Time estimates | **Assumption-based, clearly labeled "approx."** | No timetable exists in data; e.g. ~2 min/stop + ~4 min/transfer, tunable, surfaced as an explicit assumption. |
| 6 | User-data persistence | **SwiftData** | First-party, integrates with `@Observable`/SwiftUI; favorites/recents/saved-routes are simple models. Not overkill at this scope. |
| 7 | Data-bug handling | **Repair in loader (symmetrize edges, exclude `disabled` from routing), keep `stations.json` untouched** | Stays in sync with upstream fork; no fabricated values. Alternative is committing a corrected copy — your call. |

**Additional decisions surfaced by the data (need your steer):**
- **(A) Disabled stations:** exclude from routing by default and show in browse with a
  "not yet open" badge? (recommended) — or hide entirely?
- **(B) Accessibility filter:** data only has `elevator` + `blindPath` (no true step-free
  flag). OK to present "step-free" as "has elevator" with a caveat, rather than a hard
  guarantee?
- **(C) Branch direction labels:** for Line 1 / Line 4 branches, confirm we should show the
  *branch* terminal (e.g. "toward Shahr-e Parand") rather than a generic line end.

---

## 9. What I Did NOT Do

- Wrote **no app/feature code** (per Phase 0 gate).
- Did **not** modify `data/stations.json` (it was later corrected, see §11).
- Did **not** invent any station, line, coordinate, color, time, or fare.

## 10. Proposed Next Step (Phase 1 — only after your approval)

Project scaffold (iOS 17, the two SPM packages), `StationDTO` + loader with
edge-symmetrization, domain models, the first unit tests (decode 150 stations, graph is
connected, color/line consistency), localization infra (`.xcstrings`), design tokens, and
Vazirmatn integration. Stop for review at the end.

**Awaiting your approval (and answers to §8 items 1–7 + A/B/C) before writing any code.**
</content>
</invoke>

---

## 11. Status update, 22 December 2026

`data/stations.json` was corrected where opened stations were still marked `disabled`. Station keys are unchanged
(they are saved-station IDs).

| Station | Line | Opened | Source |
|---|---|---|---|
| Shahid Sepahbod Qasem Soleimani | 5 | 10 Dey 1398 | fa.wikipedia: ایستگاه متروی شهید قاسم سلیمانی |
| Shohada-ye Hefdah-e Shahrivar | 7 only | 21 Khordad 1401 | fa.wikipedia: ایستگاه متروی شهدای هفده شهریور |
| Shahr-e Ziba, Shahran | 6 | 18 Mehr 1402 | fa.wikipedia station pages |
| Kouhsar, now Shahid Arman Aliverdi | 6 | Mehr 1402 | fa.wikipedia: خط ۶ متروی تهران |
| Shahr-e Parand | 1 | 9 Azar 1402 | fa.wikipedia: ایستگاه متروی شهر پرند |
| Ayatollah Kashani, Shohada-ye Kan | 6 | 26 Esfand 1402 | imna.ir/news/736709, iscanews.ir/news/1224697 |
| Meydan-e Khorasan | 6 | 27 Esfand 1403 | tabnak.ir/fa/news/1294683 |
| Maryam-e Moghaddas | 6 | 8 Azar 1404 | asriran.com/fa/news/1118503 |
| Sarbaz, now Sarbaz-e Vatan | 6 | 23 Dey 1404 | kayhan.ir/fa/news/326249, nournews.ir/fa/news/268656 |
| Varzeshgah-e Takhti | 7 | 22 Ordibehesht 1405 | tabnak.ir/fa/news/1372256 |

- **Hefdah-e Shahrivar** lists Line 7 only and `Amirkabir` links straight to `Meydan-e Khorasan`, because the Line 6
  platform is not open. When it opens, put line 6, its color and those two relations back.
- **Chaharbagh** is now `disabled`: fa.wikipedia (خط ۴ متروی تهران) lists it as under construction, and the Line 4
  platform at Ayatollah Kashani as inactive.
- **Still closed:** Vavan (no opening found), and the Line 6 south extension. On 28 Azar 1405 the Haram-e Abdol Azim
  station was announced for the coming month (khabaronline.ir/news/2316761).
- The result matches the operating counts on en.wikipedia for Line 6 (26) and Line 7 (22).

## 12. English names corrected (22 December 2026)

Only `name` changed; the station keys, which saved places use, keep the old spelling.

| Key | Shown name | Why |
|---|---|---|
| Payaneh Jonoub(Jonoub Terminal) | Payaneh Jonoubi (South Terminal) | Persian پایانه جنوبی; the old text repeated itself |
| Meydan-e Giyam | Meydan-e Ghiyam | قیام, with ق as "gh" like Gheytariyeh and Ghassab |
| Karagar | Kargar | کارگر |
| Shahrak-e Shariaty | Shahrak-e Shariati | Same as Doctor Shariati; en.wikipedia List of Tehran Metro stations |
| Emam Khomeini Airport | Imam Khomeini Airport | Same as the other Imam Khomeini stations |
| Shahed - BagherShahr | Shahed - Baghershahr | Stray capital |

## 13. Station positions corrected (23 December 2026)

39 stations, mostly on Lines 6 and 7, were 0.3 to 5.5 km (one: 21 km) from where they really are, which broke Nearby and walking directions
there. A position was replaced only where Wikidata (CC0) and OpenStreetMap agree within 300 m of each other and both are more than
250 m from the old one. The new values are Wikidata's. 27 of the old ones had four decimals or fewer.

Not covered, because at least one source has no match: the closed stations (Vavan and those on Lines 4 and 6). Maryam-e Moghaddas is about 250 m off but the sources differ by 170 m.

| Station | Off by (m) | Old | New | Wikidata |
|---|---|---|---|---|
| Shahr-e Parand | 5555 | 35.489058, 50.923976 | 35.463740, 50.976500 | Q123097287 |
| Kouhsar | 3248 | 35.7800, 51.2450 | 35.770330, 51.278970 | Q123097140 |
| Shohada-ye Kan | 2366 | 35.7693, 51.2588 | 35.763228, 51.283949 | Q140790518 |
| Palayeshgah | 1664 | 35.57357, 51.406975 | 35.559707, 51.400344 | Q2371882 |
| Shahran | 1645 | 35.7585, 51.2701 | 35.753111, 51.287667 | Q123097288 |
| Shahid Sattari | 1626 | 35.7512, 51.3162 | 35.736872, 51.319928 | Q107406834 |
| Shohada-ye Hefdah-e Shahrivar | 1414 | 35.6809, 51.4491 | 35.668500, 51.445780 | Q123097286 |
| Shahid Ashrafi Esfahani | 1356 | 35.7483, 51.3287 | 35.735917, 51.331694 | Q107406822 |
| Kiyan Shahr | 1257 | 35.6392, 51.4603 | 35.632778, 51.448611 | Q85774664 |
| Shahid Rezaei | 1184 | 35.6609, 51.4514 | 35.652360, 51.444720 | Q109550671 |
| Boostan-e Goftegou | 1020 | 35.7388, 51.3755 | 35.732694, 51.382778 | Q118713171 |
| Shahr-e Ziba | 973 | 35.7437, 51.2843 | 35.746167, 51.295806 | Q123095404 |
| Aghdasiyeh | 959 | 35.795958, 51.493566 | 35.800278, 51.483667 | Q109558784 |
| Emam Khomeini Airport | 943 | 35.416111, 51.152221 | 35.407808, 51.154481 | Q28713705 |
| Helal Ahmar | 893 | 35.6666, 51.3969 | 35.667866, 51.387459 | Q65198890 |
| Modafean-e Salamat | 865 | 35.7134, 51.3811 | 35.706750, 51.377389 | Q107552476 |
| Meydan-e Khorasan | 847 | 35.6728, 51.4478 | 35.665391, 51.445608 | Q133310460 |
| Yadegar-e Imam | 794 | 35.7401, 51.3402 | 35.734760, 51.346030 | Q107406844 |
| Bahar Shiraz (Khanevadeh Hospital) | 765 | 35.7122, 51.4325 | 35.715674, 51.439748 | Q140839416 |
| Chehel Tan-e Doulab | 743 | 35.6742, 51.4654 | 35.667930, 51.462550 | Q110969514 |
| Mahdiyeh | 729 | 35.671463, 51.405474 | 35.666944, 51.399444 | Q20718111 |
| Varzeshgah-e Takhti | 690 | 35.6706, 51.5088 | 35.664581, 51.510648 | Q140455345 |
| Marzdaran | 631 | 35.7348, 51.3525 | 35.734420, 51.359460 | Q107406849 |
| Shahid Dadman | 620 | 35.7653, 51.3600 | 35.767111, 51.366139 | Q118715287 |
| Beryanak | 603 | 35.6755, 51.3868 | 35.673056, 51.380833 | Q31069765 |
| Meydan-e Ketab | 589 | 35.7777, 51.3493 | 35.777111, 51.356333 | Q122923402 |
| Be'sat | 534 | 35.6471, 51.4498 | 35.644722, 51.444250 | Q61064622 |
| Shohada-ye Dowlat Abad | 466 | 35.6230, 51.4639 | 35.618790, 51.464150 | Q63041330 |
| Ahang | 445 | 35.6681, 51.4769 | 35.669460, 51.473860 | Q109548297 |
| Shahrak-e Azmayesh | 431 | 35.7305, 51.3660 | 35.731690, 51.370509 | Q107406897 |
| Amirkabir | 407 | 35.6861, 51.44802 | 35.682560, 51.446880 | Q104579528 |
| Mowlavi | 378 | 35.6683, 51.4248 | 35.669313, 51.428500 | Q78153724 |
| Daneshgah-e Tarbiat Modarres | 371 | 35.7271, 51.3844 | 35.724139, 51.381278 | Q31069749 |
| Tehranpars | 311 | 35.7316491, 51.5285321 | 35.730889, 51.531944 | Q5907250 |
| Sarbaz | 295 | 35.7077, 51.4402 | 35.709076, 51.442977 | Q140770645 |
| Milad Tower | 458 | 35.7446, 51.3750 | 35.747750, 51.378278 | Q101957215 |
| Mehrabad Airport Terminal 1&2 | 314 | 35.690689, 51.3196823 | 35.692167, 51.322639 | Q24041752 |
| Mehrabad Airport Terminal 4&6 | 375 | 35.6886266, 51.3271795 | 35.688528, 51.331333 | Q23962255 |
| Shahid Sepahbod Qasem Soleimani | 21202 | 35.8261, 50.8881 | 35.958745, 50.719160 | Q85967553 |

Shahid Sepahbod Qasem Soleimani (matched by its Wikidata item and OpenStreetMap node 5230301190, 7 m apart) is in Hashtgerd New Town,
at the end of the 25.8 km extension west of Golshahr, not in Mehrshahr. Its address was corrected too; source: fa.wikipedia,
"ایستگاه متروی شهید قاسم سلیمانی" and "خط ۵ متروی تهران". That article's own coordinates are Garmdareh's and were not used.

## 14. Station added: Shahid Fakhrizadeh (Mammut), Line 5 (23 December 2026)

The original 150 stations lacked it. It lies between Golshahr and Shahid Sepahbod Qasem Soleimani (Hashtgerd).

- **Opened** 1 Mehr 1402: khabaronline.ir/news/1816680. **Still running** two years later, according to the metro operator: shahr.ir/news/72688 (1 Mehr 1404).
- **Order on the line:** fa.wikipedia, "خط ۵ متروی تهران" and "ایستگاه متروی شهید فخری‌زاده".
- **Position:** OpenStreetMap station node 11737927451, which has its own train stop node beside it. Wikidata (Q109548786) has a point about 950 m away.
- **Amenities:** no source lists them, so all are `null` (no data). The operator says it has one entrance and no ticket gates.

## 15. Addresses corrected (23 December 2026)

25 addresses named the wrong street, junction or side of a park, or were empty. Search by street uses them. The new ones come from
the station tables in fa.wikipedia's "خط ۱ متروی تهران" to "خط ۷ متروی تهران", slightly completed for Bustan-e Laleh, Shahid Dadman and
Milad Tower. Addresses that only differ in wording were left alone.

| Station | Old | New |
|---|---|---|
| Allameh Jafari | none | خیابان پروانه شمالی، تقاطع بزرگراه علامه جعفری |
| Chaharbagh | none | بلوار جنت آباد، میدان چهارباغ |
| Ayatollah Kashani | none | تقاطع بلوارهای آیت‌الله کاشانی و جنت آباد |
| Shohada-ye Hefdah-e Shahrivar | خیابان ۱۷ شهریور، تقاطع خیابان امیرکبیر | خیابان هفده شهریور، چهارراه قیام |
| Amirkabir | خیابان امیرکبیر، نرسیده به میدان شهدا | خیابان هفده شهریور، روبه‌روی خروجی تونل امیرکبیر |
| Bustan-e Laleh | بلوار کشاورز، ضلع شمالی پارک لاله | بلوار کشاورز، ضلع جنوبی بوستان لاله |
| Karagar | خیابان کارگر شمالی، تقاطع بلوار کشاورز | تقاطع خیابان‌های فاطمی و کارگر |
| Yadegar-e Imam | بزرگراه یادگار امام، تقاطع خیابان سازمان آب | بلوار مرزداران، تقاطع بزرگراه یادگار امام |
| Shahid Ashrafi Esfahani | بزرگراه شهید اشرفی اصفهانی، تقاطع بزرگراه حکیم | بزرگراه اشرفی اصفهانی، تقاطع خیابان پیامبر |
| Shahran | شهران، میدان الغدیر | تقاطع بزرگراه همت و بلوار کوهسار |
| Shohada-ye Kan | بزرگراه همت، ورودی کن | تقاطع بلوار کوهسار و خیابان نظری |
| Kouhsar | انتهای بزرگراه آبشناسان، شهران شمالی، بلوار کوهسار | کیلومتر ۲ بلوار کوهسار، روبروی شهرک شرکت نفت |
| Kiyan Shahr | کیانشهر، میدان امام رضا (ع) | کیان‌شهر، تقاطع خیابان‌های صالحی و عزیزخانی |
| Chehel Tan-e Doulab | خیابان پیروزی، خیابان دولاب | خیابان آل‌آقا، جنب بوستان آبان |
| Helal Ahmar | خیابان کارگر جنوبی، میدان رازی (گمرک)، خیابان هلال احمر | خیابان هلال احمر، تقاطع خیابان قدمی |
| Varzeshgah-e Takhti | بزرگراه بسیج، جنب ورزشگاه تختی | بلوار شهیدان ارتش، جنب ورزشگاه تختی |
| Milad Tower | بزرگراه شهید حکیم، ورودی برج میلاد | بزرگراه همت (غرب به شرق)، میدان آرش، ضلع شرقی مجموعه برج میلاد |
| Shahid Rezaei | خیابان خراسان، خیابان شهید رضایی (منصور) | خیابان هفده شهریور، تقاطع خیابان‌ رضایی (منصور) |
| Roudaki | بزرگراه نواب، تقاطع خیابان رودکی (سلسبیل) | تقاطع بزرگراه نواب صفوی و خیابان امام خمینی |
| Shahid Sattari | بزرگراه شهید ستاری، تقاطع بزرگراه حکیم | خیابان پیامبر، تقاطع بزرگراه حکیم |
| Shahr-e Ziba | شهران، بلوار شهرزیبا | شهرزیبا، میدان کانون |
| Ahang | بزرگراه شهید محلاتی، خیابان آهنگ | بزرگراه محلاتی، تقاطع خیابان شاه‌آبادی |
| Shahid Dadman | شهرک غرب، بلوار شهید دادمان | شهرک غرب، تقاطع بلوارهای دادمان و پاک‌نژاد |
| Aghdasiyeh | تقاطع خیابان پاسداران و بزرگراه ارتش، اقدسیه | خیابان موحد دانش، نبش خیابان ندا |
| Aliabad | جاده قدیم قم- سه راه پالایشگاه - خیابان شهید گلشنی | بلوار دستواره، خیابان ابریشم |

## 16. Line 5's end is shown with "Hashtgerd" (23 December 2026)

Displayed as "Shahid Soleimani (Hashtgerd)" / «شهید قاسم سلیمانی (هشتگرد)»; the key stays `Shahid Sepahbod Qasem Soleimani`. Riders know it as
Hashtgerd, and it was renamed on 14 Dey 1398: tasnimnews.com/fa/news/1398/10/14/2174746, headline «ایستگاه مترو هشتگرد به نام شهید قاسم سلیمانی
نام‌گذاری شد» (cited by fa.wikipedia, "ایستگاه متروی شهید قاسم سلیمانی"). The English name
leaves out "Qasem" so that it fits on the map.

## 17. Other names, for search only (23 December 2026)

`otherNames` holds former and everyday names. Search uses them, and shows one only under a result it found. Former names that now belong to another station were
left out (Shademan was "Azadi", Mohammadiyeh "Mowlavi", Shahid Haghani "Mirdamad").

| Station | Other names | Source |
|---|---|---|
| Teatr-e Shahr | چهارراه ولیعصر | OpenStreetMap alt_name/old_name |
| Mohammadshahr | ماهدشت, Mahdasht | OpenStreetMap alt_name/old_name |
| Karaj | فردیس, Fardis | OpenStreetMap alt_name/old_name |
| Allameh Jafari | پروانه | OpenStreetMap alt_name/old_name |
| Maryam-e Moghaddas | شهید نجات اللهی, Shahid Nejatollahi | OpenStreetMap alt_name/old_name |
| Shahid Bokharaei | خزانه | OpenStreetMap alt_name/old_name |
| Payaneh Jonoub(Jonoub Terminal) | ترمینال جنوب | OpenStreetMap alt_name/old_name |
| Janbazan | گلبرگ, Golbarg | OpenStreetMap alt_name/old_name |
| Meydan-e Jahad | فاطمی, Fatemi | OpenStreetMap alt_name/old_name |
| Ebn-e Sina | شیخ الرئیس | OpenStreetMap alt_name/old_name |
| Imam Khomeini | توپخانه, Toopkhaneh | fa.wikipedia line tables; station page |
| Meydan-e Azadi | پایانه غرب, ترمینال غرب | fa.wikipedia line tables |
| Holy Shrine of Imam Khomeini | مرقد امام خمینی | fa.wikipedia line tables |
| Meydan-e Mohammadiyeh | میدان اعدام | this file's earlier address |
| Tajrish | میدان قدس, Tajrish Square | this file's earlier address |
| Helal Ahmar | گمرک, میدان رازی | this file's earlier address |
| Roudaki | سلسبیل | this file's earlier address |
| Bustan-e Laleh | پارک لاله | this file's earlier address |
| Tehran (Sadeghiyeh) | آریاشهر, Aryashahr | fa.wikipedia: ایستگاه متروی صادقیه |
| Meydan-e Enghelab-e Eslami | دانشگاه تهران, University of Tehran | fa.wikipedia: ایستگاه متروی میدان انقلاب اسلامی |
| Panzdah-e Khordad | بازار بزرگ تهران, Grand Bazaar | fa/en.wikipedia: Grand Bazaar, Tehran |
| Khayyam | بازار بزرگ تهران, Grand Bazaar | fa/en.wikipedia: Grand Bazaar, Tehran |
| Emam Khomeini Airport | IKA | airport code |
| Rahahan | Railway Station | translation |
