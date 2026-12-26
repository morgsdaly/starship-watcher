# Product principles

Starship Watcher is a free, unofficial fan app for following SpaceX's Starship launches on iPhone. iPad gets its own layout in a later release; until then the app is iPhone-only. The bar: a fan app that people at SpaceX would want to use.

Lines marked *(inferred)* are Claude's reading of the code and past decisions, not something Morgs has said. Correct them or remove the mark.

## Who it's for

Someone who already cares about Starship and is following along on launch day, often far from Texas and in another time zone. *(inferred)*

## Principles

1. **Never claim more than we know.** This is the rule the rest of the app hangs off.
   - Only a firm date gets a ticking clock. Everything else reads "NET", at the precision Launch Library gives (`hasFirmDate`, `netText`).
   - The launch time passing is not liftoff. The clock says "Awaiting liftoff" until Launch Library confirms it or the viewer taps **Mark liftoff** (`hasLiftedOff`).
   - Times after liftoff come from the plan, not telemetry. Label them "Planned" or "Typical".
   - A flight isn't over at payload deploy. It stays live until there is a result, up to T+48h.
2. **Launch day comes first.** When a choice helps the last hour before launch but costs something on a quiet Tuesday, take it. *(inferred)*
3. **SpaceX's own feed is the main one.** **Watch live** plays the x.com feed in the app whenever a launch lists one. Other streams sit in the menu beside it. If the in-app player fails, offer **Open in X**.
4. **Old data beats an empty screen.** Keep saved data up when a refresh fails, and say so in one small line. A section with nothing to show disappears.
5. **Interrupt rarely.** Notify for things that change someone's plans: a new date, a hold, Go, the webcast, liftoff, the result. Slips under 15 minutes aren't news. Ask for notification permission only once a launch has a firm time. Each kind of reminder has its own switch.
6. **Follow the launch without opening the app.** The Live Activity, widgets and Siri matter as much as the screens. *(inferred)*
7. **Facts we add ourselves need a source.** Launch Library's data stands alone. Anything hand-written, like the Flight 16 double catch, is tied to that one flight and links to coverage. *(inferred)*

## Limits we work within

- Launch Library's free tier allows about 15 requests an hour per IP address, shared by the app, background refresh and Siri. Any new request has to fit that budget. See `pollInterval` and `FlightRepository.refresh`.
- There is no backend. The phone talks straight to the data sources. An earlier backend was removed on purpose.
- Open-Meteo's free tier is for non-commercial use, and its CC BY 4.0 licence needs the "Weather data by Open-Meteo.com" credit in Settings.
- Settings credits every data source and says the app is unofficial and not endorsed by SpaceX. A flight's page credits its photo when Launch Library names who took it.

## Not doing

- A paid app. Ads and in-app purchases are out too *(inferred)*.
- Accounts, analytics or tracking. *(inferred)*
- Other rockets. *(inferred)*
- Presenting the app as official or endorsed by SpaceX. *(inferred)*

## Still open

- The App Store name and icon: keep Starship in them, or switch.
