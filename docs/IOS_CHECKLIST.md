# ClipDrop — combined iOS checklist (merged from codex gpt-5.5 + opus + fable, 2026-08-01)

Deduped union of all three panel roadmaps. Ordered by dependency. `[on-box]` = doable now on the
Linux box; `[Mac]` = needs Xcode; `[user]` = user-provided prerequisite; `[device]` = needs iPhone+Android.

## Phase 0 — Harden the spike source (code review only, no Mac) `[on-box]`
1. **FileSender.connect() double-resume guard.** `stateUpdateHandler` resumes the `CheckedContinuation`
   on every state change; `.preparing → .waiting(err) → .ready` (exactly the post-hotspot-join settle)
   resumes it twice → runtime crash. Add a one-shot "resumed" flag; treat `.waiting` as transient
   (log + keep waiting) with a connect timeout; resume only on `.ready`/`.failed`/timeout. **#1 spike-killer.**
2. **Route-pin to Wi-Fi.** `NEHotspotConfiguration` success ≠ traffic uses that Wi-Fi (iOS may prefer
   cellular; hotspot gateway isn't routable there). Set `NWParameters.requiredInterfaceType = .wifi`;
   distinguish "join ok / connect failed" from "join failed" in status.
3. **Receiver ACK before "Done".** `.contentProcessed` = handed to stack, not delivered. After the DONE
   frame, read one `OK`/`ERR` reply before declaring success; gives the wrong-`code` rejection path.
4. **Stream photos one at a time.** `var files: [Data]` accumulates every selection → jetsam on large
   HEIC/video. Load each `PhotosPickerItem` inside the send loop, release after each frame.
5. **Per-file metadata frame** (name/mime/size) before each payload — Android can't MediaStore-save
   without it; framing has no room to add later. Write `docs/PROTOCOL.md` v0 as the shared contract.
6. **Stuck "Opening…" timeout + diagnostics.** Few-second timeout → "No invocation received — check
   Local Experience URL prefix"; show parse-failure distinctly from no-activity. Only on-device
   instrument (a clip has no log bridge until it's on the hotspot with no internet).
7. Smaller, same pass: handle `onOpenURL` as well as `onContinueUserActivity`; remove
   `NWEndpoint.Port(rawValue:)!` force-unwrap; keep images-only for spike (state it in UI).

## Phase 1 — Kill "Mac-build-UNVERIFIED" for free + reference receiver `[on-box]`
8. **GitHub Actions macOS runner CI:** `xcodegen` + `xcodebuild build -destination 'generic/platform=iOS'
   CODE_SIGNING_ALLOWED=NO` — compiles the 5 Swift files with no account, no device, no signing. Green
   badge replaces "Mac-build-UNVERIFIED".
9. **Python ~60-line reference receiver** implementing PROTOCOL.md (validate `HELLO:code`, parse META+DATA
   frames, write files, reply OK). Executable spec + the §6 test listener (better than `nc` — does framing
   + ACK). The future Android receiver is tested against it.
10. **Spike entitlement fix.** A standalone spike target can't be granted `parent-application-identifiers`
    → auto-signing fails as-is. Strip spike to just `HotspotConfiguration` (`AppClipSpike.entitlements`
    variant in project.yml); keep full entitlements for the production target.

## Phase 2 — Make it a REAL App Clip (code/config; verify on Mac) `[Mac]`
11. **#1 structural gap:** `project.yml` builds `ClipDropClip` as `type: application` (plain app, not a
    clip). Add a **parent app target**; flip the clip to the app-clip type
    (`application.on-demand-install-capable`) embedded via the clip embed build phase. Parent app can be
    near-empty (also the future receive-phase host).
12. **Replace all placeholders in one pass:** `DEVELOPMENT_TEAM`, every `com.example.clipdrop*` bundle id,
    `example.com`/`appclips:example.com`, the app-group id — across `project.yml`, `AppClip.entitlements`,
    `Info.plist`, `aasa/apple-app-site-association`, `build-on-mac.sh`.
13. **Measure clip size ≤ limit** from the actual `.ipa` thinning report (all first-party frameworks, but
    verify not assume).

## Phase 3 — Provisioning + the §6 device test = GO/NO-GO `[user]` `[device]`
14. Apple Developer Program; Mac+Xcode (cloud Mac ok for build; **physical Mac+iPhone required for the
    device test**); App IDs (parent + `.Clip`) with App Clip + Associated Domains + Hotspot Configuration
    capabilities enabled.
15. **Run §6 a–e:** (a) App Clip card appears (not Safari) from the QR universal link; (b) opens with URL
    params; (c) PhotosPicker returns photos; (d) `NEHotspotConfiguration` joins the Android
    LocalOnlyHotspot (**WPA2 vs WPA3/OWE transition-mode risk on newer Android**); (e) `NWConnection`
    connects + length-prefixed frames arrive intact.
16. **Decision gate:** green → Phase 4. (d)/(e) red → evaluate fallbacks (QR web-upload, or full-app-
    required) **before any Android build**.

## Phase 4 — Harden to a product (post-green only) `[Mac]`
17. **Domain + AASA** at `https://<domain>/.well-known/apple-app-site-association` with real
    `TEAMID.com.<domain>.clipdrop.Clip` + `/s` path; re-verify the card fires from a **real** universal
    link + an NFC tag (CDN cache delay, `appclips` key format are separately-failable). NOTE: the NFC-tag
    invocation itself does **not** wait for this phase — a tag launches the dev-signed clip today via a
    local experience (no domain, no AASA, no review); this item only covers the *public* universal-link path.
18. **Protocol v1:** TLS-PSK derived from `code` (`NWProtocolTLS.Options` +
    `sec_protocol_options_add_pre_shared_key`); protocol versioning; authenticated handshake; per-chunk
    progress frames (removes the per-photo memory ceiling, gives resume a foothold); receiver
    accept/decline before bytes flow; completion + failure ACKs.
19. **UX:** per-file progress/cancel/retry; `isIdleTimerDisabled` during send; post-send "get the full
    app" `SKOverlay`; error copy; App Clip card image/metadata/action-label constraints.

## Phase 5 — Android receiver (on-box, AFTER send is green) `[on-box]`
20. LocalOnlyHotspot foreground service; emit `{ssid,pass,host,port,code,name}`; QR/NFC URL emitter;
    `ServerSocket` implementing PROTOCOL.md; verify `code`; MediaStore save; test against the same Python
    reference receiver from item 9.

## Phase 6 — Receive-to-iPhone (parked) `[Mac]`
21. Verified: a clip cannot persist to Photos/Files → durable path is clip → App Group container → full
    app (app-group entitlement already staged). Re-research the recalled "save workaround" then
    (share-sheet / `UIActivityViewController` from a clip is the first candidate). Does not affect send.

## Risk register (ordered)
R1. Card doesn't fire / falls to Safari on the production AASA path (Local Experience only proves the
    registered-prefix path). R2. `NEHotspotConfiguration` vs Android LocalOnlyHotspot (WPA2 vs WPA3/SAE/OWE
    transition modes newer Android uses) — only closable on hardware = test step (d). R3. Foreground-only
    transfer window: phone locks mid-send → connection dies (`isIdleTimerDisabled` + small batches;
    real fix = resume). R4. Compile errors in blind-written Swift — closed by Phase 1 CI.
