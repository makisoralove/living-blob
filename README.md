# Living Blob

A hand-drawn blob that lives in an iPhone widget (iOS 17+). Tap the widget to tickle him.

- `Widget/BlobWidget.swift`: interactive widget (App Intent button + timeline of poses)
- `Poses/`: pre-drawn poses (JPEG, medium widget size)
- `App/`: host app that opens the full living blob (`Web/pet.html`)
- `project.yml`: XcodeGen spec; `.github/workflows/build.yml` builds an unsigned IPA on GitHub Actions

Sideload `LivingBlob.ipa` (Releases > latest) with Sideloadly and a free Apple ID.
