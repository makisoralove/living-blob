# Living Blob

A hand-drawn gray blob in a burgundy room that lives in an iPhone Home Screen widget (medium size). Smooth animation needs
iOS 26.1 or later; taps work from iOS 17.

In the widget you can poke him (he startles, squints at you, boops the glass back, gets dizzy if
you keep going, rarely cross), tap the bulb to switch the light off and on, tap the floor to send
him sniffing, and tap a thing on the floor so he pockets it and carries it out. The pocket only
shows while he puts something in, carries it or takes it out.

On his own he fetches things from outside in his pocket, fishes in a puddle he brings, sprays
himself the colour of the wall, and does about 25 silly things: a balloon that lifts him and pops,
bubble gum that bursts on his face, a rain cloud that follows him until he finds an umbrella, a paper
plane that comes back and hits him, an endless ribbon from his pocket, stretching up to the bulb
like a noodle, melting into a puddle, singing off-key, knocking on the glass, juggling, a cartwheel,
chasing his own shadow, a selfie, soap bubbles, a yo-yo that ties him up, blowing a raspberry,
floating while meditating, peeking in from the edge, naps on the floor at night and more.

- `Web/pet.html`: the living blob page. The app shows it full screen, and the widget is recorded from it.
- `Widget/`: the widget. `Engine.swift` runs `BlobAssets/planner.js` in JavaScriptCore to plan the next
  few minutes; `ReelView.swift` plays each timeline entry with ClockHandKit; `BlobWidget.swift` holds
  the timeline provider and the tap intents.
- `BlobAssets/`: sprites recorded from the page (WebP with alpha), room layers, words, thought bubbles,
  `manifest.json` and `planner.js`.
- `App/`: host app (full-screen page with haptics, app icon).
- `project.yml`: XcodeGen spec; `.github/workflows/build.yml` builds an unsigned IPA on GitHub Actions.

Frame rate: the blob is recorded at 60 frames per second. Long-press the widget > Edit Widget >
Smoothness to pick Ultra (60 fps, default), Smooth (30), Normal (15) or Light (10). Lower rates use
fewer layers, so pick one if your Home Screen feels slow or the battery drains faster.

Keeping the Home Screen smooth: every sprite on screen is a masked layer that iOS redraws each frame,
so each timeline entry holds a capped number of them (96 at 60 fps down to 36 at 10 fps) and at most
9 MB of pictures. Masks are thin ring slices with a few corners, filters are only added to sprites that
need them, frames that barely differ from the previous one are reused, breathing and sleeping loops
stay at 15 fps, and the widget process caps its image cache at 12 MB.

Sideload `LivingBlob.ipa` (Releases > latest) with Sideloadly and a free Apple ID.
