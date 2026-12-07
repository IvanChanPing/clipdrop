# ClipProbe — what can an App Clip actually do? (Simulator test)

Question being answered (2026-12-07): inside an App Clip, can we save to Photos, use the shared
App Group storage, and does the share sheet offer a working "Save Image"?

- `ProbeClip` = real App Clip. `ProbeHost` = normal app (control). Same checks: `Shared/Probe.swift`.
- `UITests/ProbeUITests.swift` drives each one, taps permission alerts, opens the share sheet and taps
  "Save Image" if it is offered.
- CI: `.github/workflows/appclip-probe.yml` (GitHub macOS Simulator, no Apple account).
- Results: `PROBE_UI` lines in the run log, `probe` artifact (screenshots + logs), and
  `curl -s https://204-168-163-118.sslip.io/imelog/` (namespace `clipdrop-probe`).
- Limit: this is the Simulator. It may not enforce every App Clip rule a real iPhone does; the host
  vs clip difference is the signal.
