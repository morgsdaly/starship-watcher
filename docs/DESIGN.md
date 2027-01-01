# Design principles

White on black, quiet, with the countdown as the loudest thing on screen. Tokens live in `Starship Watcher/Theme.swift` and shared views in `DesignComponents.swift`. Use those before adding new ones.

Lines marked *(inferred)* are Claude's reading of the code and past decisions, not something Morgs has said. Correct them or remove the mark.

## Colour

- White text on pure black. The app is dark only.
- Three text levels: white, `Theme.secondary`, `Theme.tertiary`. Tertiary is the dimmest grey that still reaches 4.5:1 on black, so don't go below it.
- Red (`Theme.alert`) means a scrub, a failure or LIVE. Nothing else gets colour. Holds stay white.
- On a white button the label is black. Check it: the system tint has produced white on white here before.

## Type

- Labels and titles use `caps()`: uppercase, widely tracked, light. The hero's flight name is the one bold title.
- Sentences are sentence case, in light body text. Never set a paragraph in caps.
- Clocks and offsets use monospaced digits.
- One fact per line in the hero. Date, site and pad joined together wrapped mid-phrase.

## Liquid Glass

- Glass is for things you tap, never for panels behind text or data. Glass content panels were tried and removed.
- Over the launch photo, buttons are glass capsules. White-tinted glass marks the single main action, **Watch live**. Everything beside it is untinted.
- Every standalone button is glass, on black as well as over the photo. Off the photo, use the system styles: `.glassProminent` tinted white with a black label for the main action (Webcast, Watch replay, Open in X), `.glass` for the rest (Retry, Read coverage). Don't bring back outline buttons.
- Group neighbouring glass buttons in a `GlassEffectContainer`.
- The Mission Brief card is glass because the whole card is a button.

## Layout

- The launch photo sits behind the hero only, under a scrim that keeps text readable on a bright picture. Everything below it is on black.
- Lists are flat rows split by hairlines, with no cards or boxes.
- A missing photo leaves no grey box in the hero or flight details.
- Labels in a row share one size. If one has to shrink, they all do.

## Motion and haptics

- Motion marks a real change: digits rolling, a stage advancing, a photo fading in. No decoration. *(inferred)*
- One haptic at liftoff and one per stage change. None for refreshes.
- The screen stays awake from T-10m until the last planned event.

## Accessibility

- Support Dynamic Type everywhere. Use `AdaptiveRow` for side-by-side text, which stacks at accessibility sizes. Let text wrap before you truncate it.
- Hide decorative images from VoiceOver, and read each row as one element.
- Explain jargon where it appears. NET, TBC and hold open a short explainer.

## Widgets and Live Activity

- Same white on black, with a little more character: the Starship silhouette with a faint halo, a horizon, a lit stage rail.
- On the Home Screen widgets the horizon is the progress line to the ship, booster and launch tower. It is dotted without a firm date and fills over the last week with one. Keep text off it.
- Keep clear of the Dynamic Island's camera and curved edges. Only a status word sits beside the camera in the expanded view.
- Prefer system-drawn timers and progress bars, which keep moving between updates.

## Words

- Short and plain: "Awaiting liftoff", "Window closes in 42:10".
- An error says what happened and what is still on screen: "Launch Library is unavailable. Showing saved data."
- SpaceX's stream is labelled "x.com", not "X".

## Before you call it done

Look at it in **Settings > Preview a launch**, over a bright photo, and at a large text size. Preview can't show **Mark liftoff**, which is hidden for practice flights. If you couldn't run it, say so in the pull request.
