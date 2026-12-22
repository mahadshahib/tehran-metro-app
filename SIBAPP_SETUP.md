# SibApp-only subscriptions

This app talks directly to `https://api.sibapp.net/api/v1/`. There is no app backend,
Metro account or SMS service. Each installation can restore using the phone number used in SibApp.
SibApp handles payment, subscription duration, renewal and expiry.

## Products

Both packages are live in the SibApp panel (read via Get Application Packages, 2026-11-28):

| Panel label | Package ID | Length | Price |
| --- | --- | --- | --- |
| `1month` | `c37637af-bed3-4351-a872-148a77dd85ca` | 30 days | ۹۹٬۰۰۰ تومان |
| `12month` | `19735ced-46ec-48d7-a519-f5a90323e21e` | 360 days | ۹۹۹٬۰۰۰ تومان |

Callback scheme: `metro://sibapp`. No panel settings were changed remotely.

The paywall reads prices from **Get Application Packages** each time it opens and caches them for
offline display. Only configured, enabled packages are shown (`show_in_app` is the "buy directly in
SibApp" checkbox and is ignored). The annual plan is preselected with a savings badge computed from
the live prices and rounded down (currently 15%). Until the first fetch succeeds, the paywall shows
the panel prices built into `SubscriptionStore` (99,000 / 999,000 toman); update them there if the
panel prices change.

## Testing without a purchase

Debug builds have a **Debug: force Pro** switch in Settings (stored as `debug.forcePro`). It is
compiled out of Release builds.

## Local configuration

`Config/Metro.xcconfig` declares these settings:

```
SIBAPP_APPLICATION_ID = d9804bd9-0439-4392-bbc2-66a6e9df3202
SIBAPP_ANNUAL_PACKAGE_ID = 19735ced-46ec-48d7-a519-f5a90323e21e
SIBAPP_MONTHLY_PACKAGE_ID = c37637af-bed3-4351-a872-148a77dd85ca
```

The token supplied in the conversation is in `Config/SibApp.local.xcconfig`, which is ignored by Git.
The local include can override all settings. XcodeGen references the configuration in Debug
and Release, and writes build values to the generated Info.plist. No runtime URL configuration or
server deployment is needed. CI can supply `SIBAPP_SECRET_KEY` as an Xcode build setting.

Direct integration necessarily ships the secret in the app binary; an ignored configuration keeps
it out of source control but cannot make it extraction-proof. This is the requested SibApp-only
architecture. The entered phone is used to look up SibApp purchases; it is not SMS-verified identity.

## Purchase / restore behavior

1. The user enters the mobile number registered in SibApp. Persian digits and +98 are normalized.
2. The app fetches **every page** of `purchase/by_phone_number/{phone}`.
3. Only the configured application and configured monthly/annual packages are eligible.
4. It calls `purchase/{id}/validate`, then `purchase/{id}/subscription`.
5. Pro is granted until SibApp's returned `end`, never by adding a month locally. The longest
   valid subscription wins when there are multiple renewals.
6. Buy opens `sibapp://package_purchase?package=...&developer_payload=...`.
7. `metro://sibapp?purchase_id=...` triggers a check of all the entered phone's purchases.
   A callback alone never unlocks Pro. The documented `metro://?purchase_id=...` shape is also accepted.
8. Restore always looks up all purchases for the number, so a lost callback or reinstall is recoverable.
9. Provider failures preserve the last validated cache. Offline access lasts until its actual expiry.
   While Pro is active, foreground refresh runs at most once every five minutes. Without Pro, every return to
   the app checks again, so paying in SibApp and switching back unlocks. Explicit Restore always retries.

The phone and entitlement are stored in device-only Keychain. Keychain may survive an uninstall
on iOS; if it does not, entering the same phone restores the subscription. Changing the number
clears the local entitlement. The client never sends a phone to any service except SibApp.

No `Consume` or `Cancel Subscription` calls are used for this subscription. Auto-renewal remains
managed in SibApp. No trial or automatic extra time is invented by the app.

SibApp's official example timestamps omit offsets. The client accepts explicit ISO-8601 offsets
and interprets offset-free timestamps in Asia/Tehran; confirm this with SibApp before release.

## Validation

The MetroCommerce package tests use a stub HTTP transport to exercise the official endpoint
shapes, pagination, phone normalization, package/application mismatches, missing metadata,
expiry, callbacks and provider outages. Tests never contact SibApp or perform purchases.

Before release, test checkout and restore with a real configured package on a physical SibApp
device, including direct purchase within SibApp, renewal, expiry and a second installation.

Official references:
- https://sibapp.com/files/documents/inapp_purchase/sibapp.postman_collection.json
- https://sibapp.com/files/documents/inapp_purchase/validate_response.txt
- https://sibapp.com/files/documents/inapp_purchase/subscription_response.txt
- https://sibapp.com/files/documents/inapp_purchase/by_phone_number_response.txt
