# ClipDrop App Clip invocation URL design

Reviewed design — 2026-12-10 02:24 UTC. An initial draft was saved first and refined from the repository and Apple sources below. Design only; no source, website or Apple account changes.

## Decision

Use the same direct HTTPS invocation URL for Android's NFC NDEF URI and ordinary QR:

```text
https://clip.example.com/s?ssid=<ssid>&pass=<pass>&host=<ipv4>&port=<port>&code=<code>&name=<name>&mode=<recv|send>&bp=<bootstrap-port>&ba=<attempt>&bt=<secret>[&sid=<session-id>][&aw=1][&n=<count>&bytes=<total>&kind=<photos|videos|files>]
```

`clip.example.com` is a host placeholder, not a deployment choice. Register one advanced experience prefix `https://clip.example.com/s`, without session queries, and serve the App Clip association at `https://clip.example.com/.well-known/apple-app-site-association`. Keep `/s` and every field the current clip consumes. `mode` describes Android's role: `recv` makes iPhone send; `send` makes iPhone receive. The clip requires `bp`, `ba`, and `bt` even though the shared parser represents them as optional.

## Repository evidence

- `ios/SharedCore/Invocation.swift`: required `ssid`, `pass`, `host`, nonzero UInt16 `port`, `code`; optional `name`, `mode`, `n`, `bytes`, `bp`, `ba`, `bt`, `aw`, `kind`. No scheme/host/path validation; duplicate keys use first value. Mode defaults to recv; kind defaults to files.
- `android/src/main/java/com/clipdrop/host/InvocationUrl.kt`: builds `https://example.invalid/s`; retains percent encoding with `%20` for spaces and `%2B` for plus; emits all existing fields and an iOS-ignored `sid`.
- `ios/AppClip/ClipApp.swift`: both launch callbacks converge on `handle`; launches only with parsed reverse bootstrap credentials. Same invocation preserves the active run.
- `ios/AppClip/AppClip.entitlements`: `appclips:example.com`; parent and group IDs are placeholders. `ios/project.yml` generates these entitlements and must be changed alongside them later.
- `aasa/apple-app-site-association`: placeholder clip application identifier and a separate parent applinks entry. App Clip association and experience matching are distinct mechanisms.
- `docs/design/ios-flows/BUILD_JOURNAL.md`: App Clip is the product; full-app tap-opening work was dropped. Do not restart the disabled link-testing workflow.

## 1. URL envelope and encoding

The production shape is exactly `https://<LINK_HOST>/s?<query>`. Replace `clip.example.com` everywhere with one controlled, public DNS name. Use lowercase ASCII DNS labels, valid label boundaries, no IP literal, and no more than 63 ASCII bytes for the entire chosen host (a ClipDrop budget, not the DNS standard's maximum). Prefer letters, dots and hyphens so a later App Clip Code does not conflict with Apple's restricted host alphabet. This document does not select or claim ownership of a production domain. In particular, do not silently reuse the journal's failed CDN test host or somebody else's Apple team.

- Scheme: lowercase `https`; default TLS port, with no explicit port, username or password in the authority.
- Path: exactly `/s`, case sensitive, without a trailing slash. No path-based session identifiers, extra segments, fragments, redirects or URL shortener.
- Query names: the lowercase ASCII keys in the table below. Exactly one occurrence of each supplied key. Empty required values, bare keys, malformed percent escapes, invalid UTF-8 and duplicate keys are invalid.
- Values: encode UTF-8 bytes once; leave only RFC 3986 unreserved bytes (`A-Z a-z 0-9 - . _ ~`) literal. Encode space as `%20`, literal plus as `%2B`, and separators inside data as `%26`, `%3D`, `%23`, etc. Never apply form-style plus-to-space decoding to the iOS invocation. Do not trim or normalize SSID/password bytes.
- Android's existing `enc` already preserves the important `%20`/`%2B` distinction. If making its output fully canonical, also encode the `*` that `URLEncoder` leaves literal; `%7E` versus `~` is equivalent and need not trigger a rewrite. Canonicalization must preserve decoded bytes.
- Use one deterministic query order: `ssid,pass,host,port,code,name,mode,n,bytes,kind,bp,ba,bt,sid,aw`, omitting absent optional keys. The parser must be order independent. The shape at the top groups fields for readability; this list specifies builder order.
- Do not add a version key merely to launch the clip: this retains the current contract. A future incompatible protocol needs an explicit migration design.

The public HTTPS authority identifies the App Clip experience; the query's `host`, `port` and `bp` identify the nearby Android network endpoints. They are different addresses and must never be substituted for each other.

## 2. Every query field and its bound

Bounds below are **ClipDrop design constraints**, not Apple-assigned query limits. Text bounds count decoded UTF-8 bytes. The encoded column is the maximum ASCII bytes in that value after percent encoding, excluding its key and separators. Numeric values use unsigned ASCII decimal without signs, whitespace or unnecessary leading zeroes; `code` intentionally preserves leading zeroes. A missing optional field uses the stated default; a supplied malformed value is rejected rather than silently coerced.

| Key | Required / meaning | Decoded format and maximum | Encoded maximum |
| --- | --- | --- | ---: |
| `ssid` | Required; exact Android hotspot/Wi-Fi Direct network name | 1–32 UTF-8 bytes, no NUL; preserve spaces and Unicode. ArmedCredentials currently generates ASCII `DIRECT-xy-…`. | 96 |
| `pass` | Required; WPA passphrase for that network | 8–63 printable ASCII bytes; no raw 64-digit PSK form in this contract. ArmedCredentials currently generates 12 alphanumerics. | 189 |
| `host` | Required; Android's private IPv4 endpoint for transfer/bootstrap | Canonical dotted decimal, at most 15 characters, octets 0–255 without leading zeroes; RFC1918 only: 10/8, 172.16/12, 192.168/16. No DNS, public IP, loopback, IPv6 or link-local. Use actual network address; current armed GO value is `192.168.49.1`. | 15 |
| `port` | Required; existing direct transfer TCP listener, retained for shared core | 1–65535; at most 5 digits. Does not become the public website port. | 5 |
| `code` | Required; existing one-time transfer authorization code | Exactly 6 ASCII digits, including leading zeroes. | 6 |
| `name` | Optional display name for Android | 1–64 UTF-8 bytes when supplied; no control characters. Missing = `device`. Android may truncate the display name to the largest complete Unicode scalar prefix within 64 bytes; never truncate credentials. | 192 |
| `mode` | Always emitted; Android's transfer role | `recv` or `send`, 4 characters. Missing on a legacy URL = `recv`; supplied unknown mode is invalid in the production validator. `recv`: iPhone sends; `send`: iPhone receives. | 4 |
| `n` | Optional, `mode=send` only; incoming file count | 1–2147483647, at most 10 digits; missing = nil. Require `bytes` alongside it on newly emitted send offers. This is a representable bound, not a promise the app can transfer that many files. | 10 |
| `bytes` | Optional, `mode=send` only; total incoming payload bytes | 0–9223372036854775807, at most 19 digits; missing = nil. Zero-byte files are representable. Android must detect sum overflow before building the offer. | 19 |
| `kind` | Optional, `mode=send` only; incoming summary label | `photos`, `videos` or `files`, at most 6 characters. Missing = `files`; use the existing MIME classifier. Not a trusted description of file contents. | 6 |
| `bp` | Required for this App Clip; Android HTTP reverse-bootstrap listener | 1–65535, at most 5 digits; distinct from `port`. Not an HTTPS website endpoint. | 5 |
| `ba` | Required for this App Clip; reverse-bootstrap attempt identifier | Exactly 32 lowercase hex characters encoding 16 random bytes. | 32 |
| `bt` | Required for this App Clip; HMAC bootstrap secret | Exactly 43 characters of unpadded canonical base64url (`A-Z a-z 0-9 - _`), decoding to 32 random bytes. Re-encode to check canonical form, not just decoded length. | 43 |
| `sid` | Optional; Android tap-session identifier retained on the wire | Exactly 16 lowercase hex characters encoding the existing 8-byte ID. Current iOS intentionally ignores it; it does not replace `ba`, `bt` or `code`. Do not add it to Invocation identity merely for this design. | 16 |
| `aw` | Optional; Android advertises paired Wi-Fi Aware capability | Only `1` when supplied, maximum 1 character; absent = false. It is a hint, not proof of iPhone support, pairing, consent or successful discovery. | 1 |

For `mode=recv`, omit `n`, `bytes` and `kind`. A production validator rejects those keys in that mode. New Android send URLs provide both `n` and `bytes`; preserve the shared parser's ability to represent missing legacy summaries. Require all of `bp`/`ba`/`bt` together on App Clip entry, including when `aw=1`: the existing launch handler requires reverse bootstrap before any Aware route can start. Do not strip that fallback just because the Android supports Aware.

Unknown keys: preserve shared-core forward compatibility by ignoring unknown keys within the total URL budget; reject duplicate names even if unknown. Unknown keys never override known values, choose an endpoint, or bypass authentication. Android emits only the listed keys. Reject control characters in incoming text; credential values are not interpreted as HTML or commands.

## 3. Size budget: NFC, QR and App Clip Codes

**Set `MAX_INVOCATION_URL_BYTES = 1024` on builder and production URL entry.** Count the serialized, percent-encoded ASCII URL, including scheme, authority, path, separators and values. Reject over-limit input before allocating large decoded fields or publishing it; do not truncate the finished URL.

Calculation, checked with Python's standard `urllib.parse.urlencode(..., quote_via=quote)` using the table bounds: 744 bytes with `clip.example.com`, all keys, maximal strings requiring three-byte escapes, 10-digit count and 19-digit total. With a 63-byte chosen host, that becomes **791 bytes**. The 1024-byte cap leaves 233 bytes for bounded future additions. Java's extra `%7E` encoding cannot exceed the same three-times-per-byte bound. All text is encoded, so UTF-16 character counts are not the budget.

### Ordinary NFC tag / Android NDEF emulation

Apple's background-tag-reading article specifies the URI record and recognized schemes, but does **not** give a universal numeric App Clip NFC URL-length ceiling. The App Clip invocation/encoding articles likewise do not establish a general 255-byte URL limit for ordinary NFC tags. Do not invent one or apply an App Clip Code's compression limit to ordinary NDEF.

The repository gives an exact implementation limit: `SharedNdefHceService.buildUriNdefFile` uses a short record only when URI bytes plus the identifier byte fit in 255 bytes. It switches to a four-byte payload length for longer records and rejects an NDEF message above `0x7fff` bytes. Its long-record message occupies URL bytes + 8, and its Type-4 file adds a two-byte NLEN. At the proposed cap that is **1032-byte NDEF message / 1034-byte file**, far below its advertised `0x7fff` file capacity. A 255-byte NDEF short-record payload is a representation boundary, not the full URI limit.

Publish one NFC Forum well-known `U` record containing the exact URL (the current service uses URI identifier byte `0x00` and full absolute URL). Keep long-record support and the read-session snapshot; do not republish a different credential set midway through one tag read. A physical tag must have enough **usable NDEF capacity including overhead** for the selected URL. For a tag that must support the full 1024-byte contract, choose at least 1034 usable bytes with this representation; a 2 KiB-or-larger usable NDEF allocation is a simple provisioning target. A small fixed tag is not interchangeable with Android's dynamic session tag and cannot carry permanently reusable credentials safely.

### Ordinary QR

Reuse `QrEncoder.kt` (ZXing 3.5.3, UTF-8, correction M) to encode the identical ASCII URL. This is an ordinary square QR, not Apple's circular App Clip Code. There is no App Clip Code compression test on this route. Keep the 1024-byte application cap and validate rendering/scanning at the actual displayed size before release; increasing payload density does not prove a camera can scan a particular panel.

### Apple's App Clip Code

Apple publishes content-dependent encoding constraints, not one fixed character count covering every URL. Its generator/Connect rejects URLs containing too much encodable information or invalid characters. NFC-integrated **App Clip Codes** are still App Clip Codes; adding NFC does not exempt their visual URL from those constraints. Apple's restricted host alphabet also excludes the digits used in the old sslip.io test host.

Do not promise that this credential-rich URL fits an App Clip Code. This design ships ordinary NFC/QR; a branded App Clip Code would require Apple's generator to accept every emitted URL, or a separately designed short opaque reference plus a real resolver. A hash cannot reconstruct Wi-Fi credentials without a lookup/store or another exchange. That would add provisioning, expiry, internet dependency and secret-handling infrastructure, so it is outside this design. Do not silently drop fields, truncate `bt`, use the parameterless demo link, or introduce a redirect to force a fit.

## 4. Website and Apple registration

### AASA

Serve this exact minimal service shape at `https://clip.example.com/.well-known/apple-app-site-association`:

```json
{
  "appclips": {
    "apps": ["<APP_IDENTIFIER_PREFIX>.<CLIP_BUNDLE_ID>"]
  }
}
```

Replace the placeholders before hosting. If the eventual signed clip keeps today's bundle ID, the entry is `<APP_IDENTIFIER_PREFIX>.com.example.clipdrop.Clip`; `TEAMID` and `CLPDRP0001` from old test material are not production identities. Obtain the actual Application Identifier Prefix from the signed application's `application-identifier` and use its full value here (the prefix is often the Team ID; do not assume equality for every account). There is **no** `/s` path, query-key allowlist, `details`, `components` or `paths` inside `appclips`: it associates a clip application identifier with the host. App Store Connect chooses the experience prefix; app code validates the session fields.

If the host already has an AASA, merge this `appclips.apps` entry into it without removing other services/apps. `aasa/apple-app-site-association` currently also contains parent `applinks`; that block is not required for this App Clip association and is not the scope of this design. Neither removing it nor restoring full-app tap opening is proposed. Do not deploy its placeholder parent app ID as a real identity.

Deployment requirements: public DNS, a valid HTTPS certificate, HTTP 200 on that exact extensionless path, JSON served as `application/json`, no authentication, HTML wrapper, redirect, geofence or JavaScript challenge. Permit Apple's `AASA-Bot` and `CFNetwork` clients and public crawler access. Check App Store Connect domain validation/cache/debug status as well as a direct GET: a successful curl from this box alone does not establish Apple's CDN access. The build journal records CDN timeout on the previous test host; it is not evidence that a different production host has been configured.

### Associated domains and build metadata

Apple's documented custom-website route adds **`appclips:clip.example.com` to both parent and embedded App Clip targets**. This is the App Clip association, not a proposal for a parent `applinks:` experiment. Do not include `https://`, `/s`, a wildcard, query, trailing slash or development CDN-bypass modifier in the production entitlement.

Change the canonical generated properties in `ios/project.yml` for both targets and regenerate their entitlement files; editing only `ios/AppClip/AppClip.entitlements` is insufficient because XcodeGen rewrites it. Preserve HotspotConfiguration, App Groups, the parent-application identifiers and the current Wi-Fi Aware capability. Set real bundle identifiers, provisioning capabilities and the matching parent relationship through the normal Apple/Xcode signing setup. The standalone spike's reduced entitlements are not a production substitute.

`ios/AppClip/Info.plist` has `NSAppClip`, location/ephemeral-notification flags and a local-network ATS allowance. **No invocation host/path/query registration belongs in Info.plist and no custom URL scheme is needed.** Keep those flags and the narrow bootstrap allowance; do not enable arbitrary web loads or add NFC-reader permissions merely to receive an OS-delivered invocation. Keep `project.yml` as the generated plist's owner.

### Experiences to configure in App Store Connect

1. Upload the real parent app with its embedded App Clip, and configure the required **default App Clip experience** (header image, subtitle and Open action). Associate the same website for the custom website route. A default experience exists even when the NFC/QR path uses an advanced experience.
2. Register exactly one **advanced experience invocation URL**: **`https://clip.example.com/s`**. No `?`, wildcard, credentials, session ID or per-phone entry. Choose the ClipDrop card image/text and Open action; no Maps/place association is needed for this phone-to-phone task.
3. Use Apple's prefix matching for all session URLs under it. A more-specific registered experience wins; avoid overlapping experimental prefixes. An Apple prefix match is not a security check on `/s`: the app must reject `/something`, `/s/other`, escaped path variants and another host even if an experience card was selected.
4. Handle the prefix itself gracefully. `https://clip.example.com/s` with no session parameters opens an explanation to tap/scan the Android phone's current link; it must not join a network, reuse stale secrets or show a low-level missing-port diagnostic. A malformed partial session gets a concise invalid/expired-link result; it is not the landing URL.
5. Register no new experience for every `ssid`, `mode`, `sid`, code or device name. Both transfer modes use one generic system card; `mode` and `name` specialize the UI only after the clip launches. URL query data cannot dynamically replace the configured system card metadata.

Current Apple documentation also permits **Apple-generated default links with launch parameters** for ordinary NFC and QR on supported OS versions; a custom domain/advanced experience is not universally required for all modern App Clips. That is a valid alternative, but this design deliberately uses the requested custom website route, covers the project's iOS 16 deployment target, and keeps `/s`. Copy a default link from Connect if choosing that alternative later; do not derive it from a possibly ambiguous prose example. Demo links cannot carry parameters and cannot replace this session URL.

### Browser fallback at `/s`

Serve a small HTTPS landing page at `/s`, retaining the query in the browser's page URL. Include Apple's documented banner/card metadata, replacing both placeholders:

```html
<meta name="apple-itunes-app" content="app-id=<PARENT_APP_STORE_NUMERIC_ID>, app-clip-bundle-id=<CLIP_BUNDLE_ID>, app-clip-display=card">
<meta name="referrer" content="no-referrer">
```

The numeric App Store app ID is different from the clip bundle/application identifiers. Apple delivers the website URL to the clip; `app-argument` is not available to App Clips. Do not move session data into that attribute. Return the same static HTML for all session queries without reflecting credentials. Do not redirect to `/`, strip query parameters, offer an app installation as a prerequisite, or embed the credentials in HTML, analytics, preview images or third-party requests. Set `Cache-Control: no-store`, `Referrer-Policy: no-referrer` and `X-Robots-Tag: noindex`; configure access logs to omit the query. A bare `/s` page explains that a current Android session is needed. AASA and this page are separate resources.

## 5. Required future changes in the two URL owners

These are implementation instructions, **not edits made by this task**. All existing fields/protocol bytes remain; no BLE exchange, resolver service or transfer-protocol replacement is introduced.

### `ios/SharedCore/Invocation.swift`

1. Replace the stale header URL example with the complete `/s` contract, including reverse bootstrap, `aw`, `kind` and the deliberately ignored `sid`. Document decoded byte bounds versus serialized URL bytes and Android-relative `mode`.
2. Add a strict **App Clip URL-entry API** alongside the existing shared `init?(url:)`, reusing the existing value parsing and `ReverseBootstrapParameters`. Check the 1024-byte serialized budget, exact configured HTTPS authority/path, absence of userinfo/explicit authority port/fragment, percent escapes/UTF-8, single values, field formats and ranges from §2. Use an explicit trusted host configuration; never learn the allowlist from the incoming link. Do not hardcode a deployed domain before it is selected.
3. Distinguish a valid bare prefix (`landing`) from a validated session (`Invocation`) and invalid session input. Validate the whole query before accepting a session. Production entry requires complete reverse credentials and private canonical IPv4, matching `ReverseBootstrapRequest` in `ios/SharedCore/SendConnectionProvider.swift`; keep the one-shot HMAC payload and exact `/clipdrop/v0/bootstrap` endpoint unchanged. No additional public-web fetch is needed to interpret the URL.
4. Keep every stored field and current missing-field defaults. Production entry rejects supplied invalid mode/kind/summary rather than accidentally selecting another direction or fabricating metadata. `ssid` and `pass` must retain exact decoded bytes; use UTF-8 byte counts, ASCII digit tests and range-checked integer parsing. Reject duplicate items instead of `items.first` silently choosing a value. Canonical `ba` and `bt` validation must precede cryptographic decoding. `sid` can be validated and discarded without changing `Invocation` equality.
5. Preserve shared/direct/manual behavior: `Invocation.typed` currently constructs `https://manual.invalid/s` then calls `Invocation(url:)`, and `InvocationRouter`/tests also call that initializer. Do not put an unconditional production-host or required-bootstrap gate inside it. Share field-decoding helpers, but call the strict URL-entry API only from the actual App Clip launch boundary. Keep simulator fixture hosts explicitly injected in test configuration, never a production wildcard or arbitrary-host bypass.
6. Preserve identical-invocation equality so repeat tap delivery does not reset an active transfer. Treat `aw=1` as the existing capability hint and keep `incomingKind`/count/total mapping. No new session state machine is needed to choose the URL or experience.

### `android/src/main/java/com/clipdrop/host/InvocationUrl.kt`

1. Replace `LINK_DOMAIN = "example.invalid"` with the single configured production host after domain provisioning; retain `PATH = "/s"`. The configuration must match the entitlement, AASA host and experience prefix. Fail publication on a missing/invalid production configuration; do not silently fall back to another domain.
2. Add validation for the exact table bounds and canonical ASCII formats. Validate strings before encoding and enforce the final 1024-byte budget after serialization. Sanitize/truncate only the display name at a Unicode boundary; never shorten SSID/pass/code/attempt/secret. Ensure generated decimal codes use locale-independent ASCII (the current `"%06d".format` depends on the default locale).
3. Keep the existing key names and deterministic order. Retain `enc`'s space/plus behavior; bring `*` into the defined percent-encoded set if canonicalizing it. URI construction must encode values once, not the full URL. Do not replace `%20` with a literal plus or decode/encode the result with a different query convention.
4. Retain bootstrap parameter names at the call boundary; map them to `bp`, `ba`, `bt`. Reject a partial triple. All NFC/QR App Clip producers must provide the triple; do not change a legacy shared/direct caller into a valid clip link by inventing empty credentials. Require distinct valid ports and canonical random credential lengths. Retain `newBootstrapCredentials` (16 random attempt bytes, 32 random secret bytes); retain six-digit codes.
5. Keep `mode=recv` as the builder default, explicitly emitted. For send, include bounded `n`/`bytes` together and optional MIME-derived `kind`; for receive omit them. Retain optional 16-hex `sid` and `aw=1` only when available. Guard count/byte aggregation in the caller before overflow reaches the builder.
6. Reuse the one builder for `ArmedCredentials.invocationUrl()` and both `ClipDropHostController` calls. `ClipDropService.armedUrl` and `SharedNdefHceService.publishClipDrop` must receive the exact same serialized session URL that the QR displays; never generate fresh credentials merely to render the QR. Preserve `manualConnectText`'s UI contract. URL-validation failure must be surfaced through the existing caller error path without logging its secret-bearing argument.

### Direct collaborators that must change/check at implementation time

- `ClipApp.swift`: both `.onContinueUserActivity` and `.onOpenURL` already converge on `handle`. Switch that single boundary to strict App Clip parsing, add the bare-prefix explanation and use a field/error identifier rather than echoing the full URL on parse failure. The current diagnostic redacts only `pass` and `bt`; `code` is also an authorization value. Keep the reverse connector and identical-link suppression.
- `ios/project.yml`, generated parent/clip entitlements, signing capabilities and `aasa/apple-app-site-association`: perform the matching configuration work in §4. No changes to the spike or notification flags are required for URL launching.
- Android's two host-controller callers and armed-credential producer: all currently provide reverse credentials; retain them and handle any new validation error. Check `files.sumOf { it.size }` for overflow when implementing the bounds. Keep the existing NFC service's long-record encoding rather than imposing a new short-record limit.
- Update the existing `CoreInvocationTests.swift`, `InvocationUrlTest.kt`, manual-invocation tests and reverse-bootstrap tests. Existing fixtures intentionally contain short codes/passwords and arbitrary fixture hosts; retain legacy/shared tests separately from new strict production cases instead of weakening the new contract to satisfy those fixtures.

## 6. What the URL carries, and what it does not guarantee

Apple's invocation model explicitly carries custom path/query parameters. ClipDrop uses that mechanism for nearby-network credentials, one-time authorization, bootstrap proof material and display hints. Apple does **not** assign these key names, enforce these lengths, authenticate this payload for ClipDrop, or give special confidentiality to query parameters. This is an application decision, not an Apple recommendation to put secrets in links.

Anyone who obtains the QR/NFC URL obtains `pass`, `code` and `bt`; HTTPS secures a website request in transit, not the displayed QR, a tag read, browser history or a copied link. Keep the current per-session random credentials and one-use authorization; retire them when Android stops/re-arms the session. Do not store or log full URLs, send them to analytics, or use a published static URL as permanent network credentials. No reusable secrets appear in the AASA or registered experience prefix. The all-`A` secret below is an inert documentation example, not a value to ship.

With a valid registered experience, iOS presents the system-controlled launch surface; the person confirms Open before the clip runs. The URL is not a silent-install or automatic network-join entitlement. On launch the current clip can parse the connection values and build its existing authenticated reverse request. Apple's invocation registration does not establish Wi-Fi Direct interoperability, pairing or transfer success. Preserve the existing Aware gate and hotspot/reverse fallback; no local-network policy is bypassed by choosing HTTPS for the public launch URL.

If the parent app is already installed, Apple documents that it replaces the clip and receives invocations. There is no URL field that forces the clip instead. This is an Apple platform constraint to record, not authorization to resume the dropped parent tap-opening project. The acceptance case here is a supported iPhone without the parent installed.

## 7. Worked URL and verification plan

Representative receive-mode URL, exactly **245 ASCII bytes** (all data illustrative):

```text
https://clip.example.com/s?ssid=DIRECT-ab-Pixel8&pass=A1b2C3d4E5f6&host=192.168.49.1&port=52171&code=000123&name=Pixel%208&mode=recv&bp=52172&ba=00112233445566778899aabbccddeeff&bt=AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA&sid=0123456789abcdef
```

Here iPhone sends to Pixel 8. For Android sending, use `mode=send`, add `n=3&bytes=12345678&kind=photos` in the canonical position, and mint fresh connection credentials for that session. Never change only the role of an already authenticated live session.

Proportionate checks when implementation is authorized:

1. Cross-language fixtures: both modes, every key, missing legacy defaults, private IPv4 gate, bounds exactly at/above maximum, leading-zero code, Unicode name/SSID, spaces, plus, ampersand, equal and percent. Reject duplicate/bare keys, partial bootstrap, malformed/oversize input, public host, wrong authority/path, explicit authority port, fragments, invalid numbers and canonical-base64 violations. Verify a bare prefix produces the landing outcome and typed manual connect still succeeds without reverse credentials.
2. Verify actual NDEF bytes at the short/long transition and at 1024 URL bytes, including NLEN, and round-trip the rendered ordinary QR to the same URL. Keep secrets out of assertion failure messages and test artifacts that contain real sessions.
3. With the actual domain and signed identities, GET the AASA without redirects, verify JSON/app ID and Connect domain status. Test the actual HTTPS `/s` page and its banner metadata. Do not rerun or re-enable the disabled `app-link-sim.yml` workflow for this task.
4. On a supported real iPhone with the parent absent and the published clip available, tap the armed Android NDEF surface, confirm the ClipDrop card/Open, then complete each transfer direction. Repeat through the displayed QR with the same session contract. Confirm expiry/re-arm and malformed/bare-prefix behavior. These are future implementation acceptance tests, not results from this design task.

This task checked source/configuration contracts and calculated byte sizes only. It made no build, install, deployment, Apple-account configuration or UI-flow test. Remaining deployment inputs are the controlled host, signed App Identifier Prefix and bundle IDs, numeric App Store ID, valid provisioning, and an approved app/clip experience; placeholders deliberately remain placeholders.

## 8. Apple evidence and short quotations

All articles below were personally read through `https://r.jina.ai/` prepended to the cited Apple URL on 2026-12-10. Quotes are short verbatim sentences; surrounding requirements are paraphrased above. Web search was used for discovery; source text, not search snippets, supports the design.

1. **Experiences and prefix selection** — [Configuring App Clip experiences](https://developer.apple.com/documentation/appclip/configuring-the-launch-experience-of-your-app-clip):

   > The system then chooses the App Clip experience with the URL that has the most specific matching prefix.

   Its comparison table lists NFC and ordinary QR for default links, associated websites and advanced experiences, while demo links cannot use URL parameters. It requires a default experience and explains that custom advanced URLs can include session context. This supports one `/s` prefix rather than per-session registration. It also distinguishes app binary size limits from URL capacity; do not conflate them.

2. **The `appclips` AASA section** — [Associating your App Clip with your website](https://developer.apple.com/documentation/appclip/associating-your-app-clip-with-your-website):

   > Next, add an entry for the App Clip with the `appclips` key to the file.

   The actual JSON example is `appclips` → `apps` → array of clip application identifiers. The article requires the domain entitlement on both targets, `.well-known` hosting and server access for AASA-Bot/CFNetwork, and describes Connect validation status.

3. **HTTPS hosting / redirects** — [Supporting associated domains](https://developer.apple.com/documentation/xcode/supporting-associated-domains):

   > You must host the file using `https://` with a valid certificate and with no redirects.

   It defines identifiers as Application Identifier Prefix plus Bundle Identifier; `details` belongs only to `applinks`. It also describes Apple's associated-domain CDN and developer alternate modes; none is a production-domain shortcut.

4. **App Clip Code capacity** — [Encoding a URL in an App Clip Code](https://developer.apple.com/documentation/appclip/encoding-a-url-in-an-app-clip-code):

   > The underlying encoding algorithm can encode some words efficiently, while some characters may reduce the algorithm’s efficiency.

   The article ties the limit to content, directs developers to generator/Connect acceptance, requires lowercase HTTPS and its restricted host alphabet, and suggests shorter parameters or externally expandable references for long payloads. Its constraint applies to App Clip Codes, including NFC-integrated codes; it supplies no fixed ordinary-NFC URL byte ceiling.

5. **Generator is the App Clip Code check** — [Creating App Clip Codes with the App Clip Code Generator](https://developer.apple.com/documentation/appclip/creating-app-clip-codes-with-the-app-clip-code-generator):

   > App Clip Codes can only encode a limited amount of information.

   The following text says the tool reports an error for excessive encoded information or invalid characters and documents `generate --url` plus `--type nfc`. We did not run that Mac tool or claim this full URL fits its format.

6. **Launch parameters and actual handling** — [Responding to invocations](https://developer.apple.com/documentation/appclip/responding-to-invocations):

   > You also need to add code to your App Clip that handles the invocation URL and updates its UI.

   The article describes `NSUserActivityTypeBrowsingWeb`/`webpageURL`, extra URL parameters, handling the bare registered URL, reused/no-URL invocations, and the installed full app replacing the clip. This supports retaining the shared parser and routing both entry callbacks through one validated boundary.

7. **Ordinary NFC URI selection** — [Adding Support for Background Tag Reading](https://developer.apple.com/documentation/corenfc/adding-support-for-background-tag-reading):

   > If the NDEF message contains more than one URI record, the system uses the first one.

   It specifies the well-known `U` record, HTTP/HTTPS support, user interaction and background-reading conditions. It does not publish a 255-character App Clip invocation limit. The exact numerical budget here comes from the source encoder and this design's fields, not that article.

8. **Web fallback preserves page URL** — [Supporting invocations from your website and the Messages app](https://developer.apple.com/documentation/appclip/supporting-invocations-from-your-website-and-the-messages-app):

   > Note that the value of a Smart App Banner’s `app-argument` attribute isn’t available to App Clips.

   Its documented meta tag uses app-id, app-clip-bundle-id and app-clip-display=card. The website URL is the invocation URL, so session query parameters must stay there. This is why the landing page does not redirect away or move the data into `app-argument`.

## CURRENT STATE / NEXT STEP

2026-12-10 02:24 — Design complete for ordinary NFC/QR: exact envelope, all 15 query keys and bounds, measured 1024-byte budget, AASA, registered prefix, entitlement/plist obligations, parser/builder/caller changes and acceptance checks. Existing source and dirty work preserved. Next step: choose/provision real deployment identities and implement this document in a separately authorized code change. No runtime launch or transfer result is claimed here.
