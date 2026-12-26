# Security and threat model

The app has no accounts, no backend, no secrets and no payments. It reads public launch data and shows it. Match the effort to that: guard the few things below and don't add ceremony elsewhere.

Lines marked *(inferred)* are Claude's reading of the code and past decisions, not something Morgs has said. Correct them or remove the mark.

## What we protect

In this order: *(inferred)*

1. **The viewer's privacy.** We collect nothing, and that should stay true.
2. **Trust in what the app says.** A wrong liftoff or a fake date is the worst thing a bad feed could do here.
3. **Access to our data sources.** Hammering a free API gets every user on that network blocked.
4. **The signing and App Store accounts.** These live in Xcode, Xcode Cloud and App Store Connect, never in the repo.

## What leaves the phone

| Goes to | Why | What it learns |
| --- | --- | --- |
| `ll.thespacedevs.com` | Flights and tests | IP address |
| `api.spaceflightnewsapi.net` | News | IP address |
| `api.open-meteo.com` | Forecast | IP address and the **pad's** coordinates, never the viewer's |
| Image hosts named by those feeds | Photos | IP address |
| `x.com`, `api.x.com`, `abs.twimg.com` and X's video hosts | In-app webcast, only after a tap | IP address, a signed-out guest token |

iOS also puts the app's name in the user agent of ordinary requests. Nothing sent identifies the viewer beyond their IP address.

Links the viewer opens go to X, Safari or the in-app Safari sheet, under those sites' own rules.

Stored on the phone: settings, saved flights and news, photos, and a manual liftoff mark. None of it is sensitive, so plain files and `UserDefaults` are fine. No Keychain or encryption is needed.

The privacy policy (docs/privacy.html, served by GitHub Pages) and the `PrivacyInfo.xcprivacy` manifests in both targets describe this. Change them in the same pull request as anything that changes what leaves the phone or which required-reason APIs the code uses.

## Rules

- **Treat every feed as untrusted.** Launch Library, news, weather and X can all send wrong, odd or missing data. Decode new or unverified fields leniently, so one bad value can't blank the flight list.
- **Put a limit on anything a feed controls.** A bad timeline offset once could have kept a flight live for weeks, which is why flights are capped at T+48h.
- **HTTPS only.** No App Transport Security exceptions.
- **No secrets in the repo.** It's public. The Apple team ID and bundle IDs are not secrets.
- **Respect rate limits.** Keep the shared cooldown and back off on a 429.
- **Ask for as few permissions as possible.** Today that is notifications only. Add to Calendar uses the system sheet so it needs no calendar access. Never ask for location: the forecast is for the pad.
- **Deep links only navigate.** Any app can open `starshipwatcher://`, so it must never change data or settings.
- **Ask Morgs first** before adding analytics, a third-party SDK, an account, a backend or a new host. Each one changes the privacy answers for the App Store. *(inferred)*

## The X player

The in-app webcast uses the same undocumented lookups as x.com does for a signed-out visitor (`XLiveStream.swift`). Morgs has weighed this and chosen to keep it. It can break or be blocked at any time, so don't remove it on principle, and don't build anything that depends on it.

- Always keep the **Open in X** fallback.
- Run it only when someone taps to watch. Never in the background, and never by polling.
- Stay signed out. Never ask for or store an X login.
- Keep the key and guest token in memory, and send them only to X.
- Play only `https` stream links.

## Not worth defending against

*(inferred)*

- Someone with the unlocked phone, or a jailbroken one.
- Reverse engineering. The source is public.
- Someone faking their own liftoff mark or practice flight. It only changes their screen.
- Certificate pinning, for public data over HTTPS.

## Known gaps

- Stream and article links from the feeds are opened without checking they are `http` or `https`. A news link with any other scheme would crash the in-app Safari sheet.
- X requests use the shared URL session, so any cookies X sets may be kept between launches.
