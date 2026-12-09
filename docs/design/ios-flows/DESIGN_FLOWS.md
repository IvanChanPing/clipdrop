# ClipDrop iPhone flows — "potentially approved" design (2026-12-08)

Mockups only. Nothing here is built yet: the running app still has the original look
(see the Simulator screenshots from run 48108693548). The pictures are in this folder;
`flows.html` is their source (render each phone column to a PNG with Playwright).

Status words used below:
- **Approved**: the user said yes to it.
- **Proposed**: designed here, waiting for the user's word.
- **Unverified**: depends on something not yet seen working on a real phone.

## Flow 1 · Full app opened from the Home Screen icon
| # | Screen | Picture | Status |
|---|---|---|---|
| 1 | Home: approved option C layout (glass hero, Ready to Send, Files \| Photos capsules) with a grey "Not connected" pill until the phones touch | `01-app-home.png` | Approved layout (user 2026-12-09: keep the approved design, not the new Home mockup) |
| 2 | Connected: option C exactly — green "Connected to Pixel 8" pill, "Ready to Send", Files \| Photos (kept for the full app) | `02-app-connected.png` | Approved |
| 3 | iOS photo picker | `03-app-picker.png` | Approved |
| 4 | Sending to Pixel 8: thumbnails above the ring, ring fills, "42% · photo 2 of 3 · 5.2 of 12.3 MB", Cancel | `04-app-sending.png` | Approved |
| 5 | Sent: green tick, "3 photos sent to Pixel 8", Done (back to Home) | `05-app-sent.png` | Approved |

## Flow 2 · App Clip opened by tapping the Android (send)
| # | Screen | Picture | Status |
|---|---|---|---|
| 1 | Photo picker opens by itself. No Home and no Ready to Send screen. Cancel → picker opens again; ✕ leaves the clip | `06-clip-picker.png` | Approved (Cancel behavior proposed) |
| 2 | Sending (same page as the app) | `07-clip-sending.png` | Approved |
| 3 | Sent (Done closes the clip) | `08-clip-sent.png` | Approved |

## Flow 3 · Receive (app or clip), Android sends
| # | Screen | Picture | Status |
|---|---|---|---|
| 1 | Dark banner drops in: "ClipDrop · Pixel 8 wants to send 3 photos", Decline / Accept | `09-recv-offer.png` | Approved |
| 2 | Banner shrinks to "42% received" + ring with stop; photos fill in above the ring; Cancel | `10-recv-receiving.png` | Approved |
| 3 | "ClipDrop Complete · 3 photos received", Close / Open | `11-recv-complete.png` | Approved |

Still to do: the banner should animate in the way AirDrop's does (not designed yet).

## Flow 4 · Saving received photos
The clip cannot save to Photos: in the Simulator probe iOS refused with no prompt. So the clip keeps
the photos in the shared App Group, and the full app saves them. Apple doc "Sharing data between
your App Clip and your full app": the full app replaces the clip and reads the shared container.

| # | Screen | Picture | Status |
|---|---|---|---|
| 1 | Clip after receiving: "Install ClipDrop to save" card — "You need to install the ClipDrop app to save these photos to your Photos. Tap here to get it." + GET | `15-clip-open-install.png` | Approved (wording) |
| 2 | Reminder notification: "3 photos are waiting · Install the ClipDrop app to save them to Photos. Tap here." | `16-clip-reminder-notification.png` | Approved idea |
| 3 | Full app first open: "Welcome to ClipDrop · The 3 photos you received from Pixel 8 are here and ready to save", Save 3 to Photos / Later | `17-app-first-open-welcome.png` | Approved idea |
| 4 | Received list: grouped by sender, grey arrow = not saved, green tick = saved, "Save 3 to Photos" | `12-save-received-list.png` | Proposed |
| 5 | iOS add-only Photos permission (first time only) | `13-save-photos-permission.png` | Proposed |
| 6 | Saved: ticks turn green, "3 photos saved" + Open Photos; once saved, the clip's copies are marked saved and reminders stop | `14-save-saved.png` | Proposed |

Facts from Apple docs (read 2026-12-08):
- An App Clip may schedule notifications for up to 8 hours after each launch (`NSAppClip` → `NSAppClipRequestEphemeralUserNotification`). The user can turn this off on the App Clip card, so the code checks for `.ephemeral` authorization.
- Not found in the docs: how long iOS keeps the clip's shared data if the full app is never installed. That's why the wording is "Waiting in ClipDrop. Install the app to keep them." rather than a promise.

## Android side (user rules, 2026-12-08)
- **Receive by default.** Android is always listening for the tap in the background. Only the tap starts the network and the Android receive screen. Sending happens only when the user deliberately opens Send or uses Share.
- **Tap or QR.** Either one starts the same flow. `QrEncoder.kt` already exists on the Android side.
- **The tap carries a session ID, not live Wi-Fi details** (user's idea). Two ways to get the Wi-Fi details to the iPhone:
  - **A. Preferred: Wi-Fi Direct with details chosen in advance.** The network name (must start with `DIRECT-`) and password are chosen while idle and put in the tag with the session ID; the network starts only after the tap. Android 10+, normal permissions (earlier SHAREit research). There's no Bluetooth prompt on the iPhone.
  - **B. Backup: Bluetooth.** The clip finds the Android over Bluetooth by session ID and reads the Wi-Fi details from it. The Apple App Clip doc does not list Core Bluetooth as disabled; clips can't keep Bluetooth connections in the background or search for paired devices, neither of which is needed. Costs one extra iOS Bluetooth prompt.
- **Current code** (checked 2026-12-08): nothing starts receive yet (`ClipDropService.start` has no caller). Receive starts a LocalOnlyHotspot first, whose name and password are random. That's why the details had to exist before the tap.

## Unverified before building
1. An iPhone joining a `DIRECT-` Wi-Fi Direct network through the normal Join prompt.
2. Android starting the network within the time the clip takes to open.
3. Android receiving the tap while the app is in the background, screen on.
4. (Option B only) Bluetooth discovery from the clip on a real iPhone.
5. Real-device time for the Join prompt (logs "hotspot join requested" / "hotspot join ok").

## Future
- QR scanning as an alternative to tapping (decided: tap OR QR).
- Resume an interrupted transfer (per photo first, then mid-photo).
- Dynamic Island Live Activity for progress.
