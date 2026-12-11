# Living Blob

A hand-drawn blob that lives in an iPhone Home Screen widget (medium size). Smooth animation needs
iOS 26.1 or later; taps work from iOS 17.

In the widget you can poke him (he gets confused, dizzy if you keep going, rarely cross), tap the
bulb to switch the light off and on, tap the floor to send him sniffing, and tap a thing on the
floor so he pockets it and carries it out. On his own he fetches things from outside in his pocket,
fishes in a puddle he brings, sprays himself the colour of the wall, bonks into the glass, sneezes,
hiccups, falls asleep standing up and more.

- `Web/pet.html`: the living blob page. The app shows it full screen, and the widget is recorded from it.
- `Widget/`: the widget. `Engine.swift` runs `BlobAssets/planner.js` in JavaScriptCore to plan the next
  few minutes; `ReelView.swift` plays each timeline entry with ClockHandKit; `BlobWidget.swift` holds
  the timeline provider and the tap intents.
- `BlobAssets/`: sprites recorded from the page (WebP with alpha), room layers, words, thought bubbles,
  `manifest.json` and `planner.js`.
- `App/`: host app.
- `project.yml`: XcodeGen spec; `.github/workflows/build.yml` builds an unsigned IPA on GitHub Actions.

Sideload `LivingBlob.ipa` (Releases > latest) with Sideloadly and a free Apple ID.
