# Offline network packs and source updates

The bundled Tehran dataset remains the offline fallback. The app does not pretend that this
historical dataset is an up-to-date operator feed. Station status was last
corrected on 22 December 2026 (sources in DATA_REPORT.md §11); other source anomalies are
not repaired by guessing new stations, operating status or connections.

## Ways to get data

Settings → **Cities & network updates** supports:

- Importing a JSON pack from Files.
- Downloading a pack from a user-reviewed HTTPS URL, including static GitHub data. The default
  project URL depends on the public repository actually being available; it is not a private API.
- On-demand OpenStreetMap/Overpass searches for Tehran, Mashhad, Shiraz, Isfahan, Tabriz and Karaj,
  in Metro or explicitly BRT-tagged bus mode. These are search windows, not promises of coverage.

Each candidate is validated and previewed before installation. Installed packs are stored locally
for offline use. Updates retain one previous version for rollback. Packs can be exported as JSON
with source and license intact. No app-owned server, background crawler, account, or deployment
is involved. Imports are capped at 10 MB, 5,000 stations, 100 lines and 20 installed packs.

### Bundled cities (offline, no download)

`App/Resources/Networks/*.json` ships with the app and appears in **Cities & network updates**.
Built 2026-11-29 from OpenStreetMap with `scripts/osm-packs` (`swift run osm-packs <city> <metro|brt> <out.json>`):

| Pack | Lines | Stations |
| --- | --- | --- |
| Mashhad Metro (22 December 2026) | 1 (light rail), 2, 3 | 38 |
| Mashhad BRT | 2, 3, 4, 8 (loop), 9 (loop) | 216 |
| Shiraz Metro | 1, 2 | 26 |
| Isfahan Metro | 1 | 20 |
| Tabriz Metro | 1 | 18 |
| Karaj Metro | 2 (operating section) | 4 |

Mashhad Line 3 gained its Basij interchange with Line 1 (opened 9 August 2026 per
en.wikipedia.org/wiki/Mashhad_Urban_Railway); the other phase 1 stations have no confirmed opening.

Tabriz's `میدان ساعت` is misspelled `میدان ساعتت` in OpenStreetMap (22 December 2026), and so are several Mashhad BRT stops
(checked 23 December 2026), such as `بزرگره` for `بزرگراه`. The importer corrects them (`OpenTransitImporter.misspelled`);
add new ones there.

Mashhad BRT's English names lost their "bus stop" ending on 23 December 2026 (the importer now drops it too). After any
hand edit to a pack, raise its `version` (here `.1` was added, then `.2`), or phones that saved the old copy keep it.

The generator writes a pack only if every line can be ridden end to end in both directions.
A newer bundled pack replaces an older installed copy at launch; a newer download is kept.
Not available in open data: Tehran and Shiraz BRT (not mapped as ordered routes), Isfahan and
Tabriz BRT (no usable stop order). Shiraz lines 1 and 2 have no mapped shared interchange.

Tehran stays on the bundled dataset: compared with OSM on 2026-11-29 it has the same or more
stations on every line (OSM lacks Line 5, Vavan, Chaharbagh and the south of Line 6).

The in-app downloader falls back to the maps.mail.ru Overpass mirror when overpass-api.de fails.

## Format

A pack has `schemaVersion: 1`, `metadata`, a `stations` array and a `lines` array.

`metadata` contains:

| Key | Meaning |
| --- | --- |
| `id` | Stable lowercase ASCII network key, e.g. a city/mode identifier |
| `cityEN`, `cityFA` | Display names |
| `mode` | `metro` or `brt` |
| `version` | Dataset revision supplied by its publisher |
| `sourceURL` | HTTPS source/attribution URL |
| `license` | Required license/attribution string |
| `publishedAt` | Optional source timestamp |

Station objects use the Codable `MetroDomain.Station` shape: stable `id`, `nameEN`, `nameFA`,
`lines`, `coordinate: {latitude,longitude}`, optional `addressFA`, `isInService`, `neighbors`
and a `facilities` object. Facility flags are optional booleans; unknown values remain unknown.

Line objects use `id`, `colorHex`, `orderedStations`, `branches`, and `terminals`.
Relations are directed as supplied. A pack must explicitly contain reverse edges where a return
ride exists. Line membership, coordinates, references, colors, identifiers and bounds are validated.
Cross-line relations are preserved but never automatically turned into train/bus ride edges.

The original repository's legacy `stations.json` is also accepted as a Tehran-only update.
`MetroDataLoader` performs its documented normalization; `TransitPack` then validates the result.
The preview reports active stations with no usable ride connection instead of inventing links.

Every imported network except canonical `tehran-metro` scopes its station IDs as
`network-id::source-station-id`. This prevents two cities with the same station name from sharing
bookmarks, destinations or route references. Existing Tehran bookmark IDs remain unchanged.
Networks are independent: the app does not currently calculate combined Metro+BRT walking transfers.

## OpenStreetMap conversion

The importer uses explicit ordered PTv2 route relations and node stops/platforms. It:

- Rejects legacy unordered routes, missing names/coordinates, incomplete sequences and construction
  or inactive tags. A missing stop causes the whole route variant to be omitted, never bridged.
- Requires a recognizable numeric line reference; it does not invent display line numbers.
- Preserves directed edges. A return route exists only if the source maps one.
- Merges stations only through a unique explicit `stop_area`. Similar names or close coordinates
  are insufficient. Ambiguous areas do not create transfers.
- Does not infer elevators, opening hours, fares, frequencies, accessibility or live service status.
- Retains source timestamps and attribution. Missing source colors use a neutral display color.
- Rejects partial/error responses. The preview reports loaded and omitted route variants.

A downloaded result can be incomplete even when valid. Community mapping is not operator
verification, and queries may return no usable result. Large imported networks use the geographic
layout seed rather than an unbounded force simulation. Geographic map tiles may still need internet.

OSM attribution appears on maps and exported packs. Its [copyright and licensing page](https://www.openstreetmap.org/copyright)
explains ODbL attribution and share-alike obligations. The converter follows the documented
[route relation](https://wiki.openstreetmap.org/wiki/Relation:route),
[stop area](https://wiki.openstreetmap.org/wiki/Tag:public_transport%3Dstop_area), and
[Overpass QL](https://wiki.openstreetmap.org/wiki/Overpass_API/Overpass_QL) formats.

## Timing

There is no live timetable. The default estimate is two minutes per stop and four minutes per
transfer. Settings lets users change these assumptions separately for each network, including
BRT. The quickest-estimate optimizer minimizes this model. Stopover pauses and departure buffers
are added explicitly. Existing local reminders keep their scheduled time after assumptions change.
