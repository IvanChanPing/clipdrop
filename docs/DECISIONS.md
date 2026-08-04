# ClipDrop — Resolved decisions (was PLAN_NFC_RECEIVE_STEPS OQ1–OQ7)

Resolved 2026-08-04 by research, not by asking (user directive: "do research to find the best ways
to do it professionally, mostly sticking to how the original O+ did"). Each answer is grounded in the
O+ Connect reference implementation (decompile / decrypted-IPA RE) or an Apple/Android doc read this
session. Where O+ genuinely had no equivalent, that is stated and the O+-consistent choice is given.

Sources:
- **O+ iOS receive RE** = memory `reference_oshare_ios_receive_protocol.md` (from the decrypted
  `oshare_ios` arm64 binary, cryptid=0, verified via disassembly 2026-06-04).
- **O+ strings** = `/root/agent-work/projects/oneplus_share_fixed/res/values/strings.xml` (read this session).
- **Apple/Android docs** = as cited in `docs/NFC_FLOW_ROADMAP.md` §A.

---

## D-OQ1 — "Tap again to send" copy  → RESOLVED (O+-styled; O+ has no exact equivalent)
O+ Connect has **no literal "tap again" string** — its in-app send action is *tap the recipient's
profile picture* (`ios_intro_detail_title3`), and its NFC copy is all "hold near" phrasing
(`nfc_share_panel_message` = "Hold near the NFC detection area of the other device…",
`ios_tips_content2` = "Turn on NFC on both devices and hold them near each other."). The NFC tap-2
"go" gesture is a ClipDrop interaction O+ did not have.
**Decision:** the ready-state primary button reuses O+ verbatim **`ios_intro_btn_start_app` = "Start
sending"**; the waiting hint under it is styled on O+'s hold-near copy →
**"Hold near the other device to send"** (new key `clip_tap_again_hint`, added to `UX_SOURCE.md` and
flagged O+-original-in-O+-style, since no source string exists). Not invented silently — this note IS
the record. On-screen button (Route 3) always works regardless of the NFC route.

## D-OQ2 — iPhone-receive transport direction (was D-NFC1)  → RESOLVED: iPhone dials, O+-faithful
**How O+ does it (reference_oshare_ios_receive_protocol.md):** iPhone RECEIVER = **CLIENT for both
channels**; the sender = SERVER. The iPhone **joins the sender's hotspot** (NEHotspotConfiguration)
and **dials the host** — `connect(host:port:)`, WebSocket `/websocket` + HTTP `GET /download?taskId=`;
there is **no bind/listen in the iPhone receive path**. The Android/host always has the known hotspot
**gateway IP**; the joined device's IP is DHCP and unknown to the other side.
**Decision (overrides fable's OQ2 rec of an iOS `NWListener`):**
- **The iPhone is the TCP client and dials the Android hotspot gateway in BOTH directions.** The
  Android is the server/listener in both. Reason: the host IP is always known; making the joined
  iPhone the listener would force the Android to discover the iPhone's DHCP address (mDNS/NSD) — more
  moving parts, exactly what O+ avoided.
- **Keep PROTOCOL v0 framing** (length-prefixed frames, `HI:<code>` HELLO auth, per-file META + raw
  bytes, DONE). Do **not** adopt O+'s WS/HTTP/ZIP transport — v0 was deliberately chosen as our own
  simpler wire and is FROZEN.
- **The only change is a v0 receive sub-mode** (`mode=send` = iPhone receives): after the iPhone dials
  and sends `HI:<code>`, and the Android validates it, **the Android (sender) pushes** the v0 META+byte
  frames and the iPhone reads them. i.e. connection-initiator (iPhone) is decoupled from data-direction
  (Android→iPhone). Send mode is unchanged (iPhone dials, iPhone pushes).
- **Preserves** every existing Python test vector (they exercise send mode) and the constant-time code
  compare / no-lockout rules. The receive sub-mode gets its own test vectors.
This keeps D-NFC1 "a protocol change" honest but scopes it to the **minimum**: same framing, same auth,
one added data-direction bit — not a re-freeze.

## D-OQ3 — Core NFC "NFC Tag Reading" entitlement on the clip App ID  → RESOLVED: not needed
**Route 0 is canonical** (ROADMAP constraint 6): tap-2 is detected on the **Android** side via the
HCE `SELECT AID` callback, and "go" is delivered by withholding the v0 HELLO reply until GO. The clip
therefore needs **no Core NFC entitlement at all** for the flagship flow. The portal probe (whether an
App Clip App ID even offers NFC Tag Reading) is **deferred to a fallback-only concern** — it matters
only if Route 2 (iOS-side re-read) is ever pursued, which it is not for v1. Removes a `[user]` blocker
from the critical path.

## D-OQ4 — Clip receives but can't save (combination 4)  → RESOLVED: app-required, exactly like O+
O+ Connect **requires the app installed to receive on an iPhone** — `ios_share_panel_message` = "The
iPhone needs to have \"%s\" installed.", `ios_intro_title2` = "Install \"%1$s\" on iPhone". O+ never
attempted a no-install receive. **Decision (O+-faithful):** iPhone RECEIVE = the **full app**
(clean Photos/Files save, `color_runtime_storage_permission_description` = "Save the files you
receive."). The clip's receive path is **receive-preview + "Install to keep"** via the App-Group
handoff (constraint 7) — a strict superset of what O+ offered, never less. No "pretend to receive"
path in a clip.

## D-OQ5 — Add a `ClipDropTests` target  → RESOLVED: yes (standard practice)
No user decision needed. Add a `ClipDropTests` unit-test target to `ios/project.yml` for the
`Invocation` `mode` parsing, `TapSession`/`InvocationRouter` idempotency, and receive-coordinator
fake-source tests. Professional default; unblocks N1/N2/R-series verification.

## D-OQ6 — Install-offer caption copy  → RESOLVED from O+ strings verbatim
Use O+'s own strings: card/sheet title **`ios_intro_title2` = "Install \"%1$s\" on iPhone"**, the
"why" line **`ios_intro_content3` = "Install the app on the iPhone to share files using the app or by
holding the iPhone near another device."**, and the link **`how_to_install` = "How to install?"**. For
the clip's post-receive "keep these" offer, reuse `ios_intro_title2` + a storage-permission-styled
subtitle (`color_runtime_storage_permission_description`). All added to `UX_SOURCE.md` with keys.

## D-OQ7 — NTAG215/216 stickers + a 2nd NFC Android for HCE device proof  → hardware, NOT a blocker
Genuinely needs hardware (a writable NTAG215/216 and a second NFC Android to read the HCE emitter).
This is a **device-test** dependency for the fallback path (N10) and the HCE proof (N8 device leg), not
a build blocker. The on-box unit tests (`Type4NdefEmulator`/`NdefUrlRecord` APDU byte-compare, N8)
prove the emulator without any hardware. Parked with the other `[device]`/`[user]` items in
`docs/DEVICE_TEST.md`; surfaced here so it is not forgotten, per the no-silent-cap rule.

---

## Net effect on the build order
D-OQ2/OQ3/OQ5 clear the critical path: the on-box chain **P1 → N1 → N2 → N3 → R1 → R2** plus the
pure-JVM `Type4NdefEmulator`/`NdefUrlRecord` tests is fully unblocked and O+-grounded. Remaining
`[user]`/`[device]` items are D-OQ7 (hardware) and the Apple account/Team-ID/domain in
`docs/PLACEHOLDERS.md` — all device-test-time, none blocking on-box build.
