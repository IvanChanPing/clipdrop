# ClipDrop (working name — rename freely)

Fresh cross-platform file-share app. The seamless magic: an iPhone with **nothing installed**
taps/scans a code, an **iOS App Clip** opens instantly, the user picks photos, and they transfer
to a nearby **Android** device — no App Store install required.

**Make-or-break = iOS.** If the App Clip can't do the send flow on a real iPhone, the Android side
is pointless, so that is built and proven FIRST. See `docs/MAKE_OR_BREAK.md`.

Directions:
- **A (focus): iPhone SENDS its own media to Android, no install** — feasible (App Clip: PhotosPicker +
  Network + NEHotspotConfiguration all allowed).
- **B: iPhone RECEIVES + keeps a file, no install** — blocked by Apple design for a clip (Photos/Files
  save = "no runtime"); iPhone-receive needs the full app. (User recalls a save workaround — parked for
  the receive phase, re-verify then.)

Status: scaffold only. iOS source is written but **Mac-build-UNVERIFIED** (no Mac on the build box).
