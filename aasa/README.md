# App Clip website resources

These are deployment templates. No production host or signed Apple identity has been selected.

Use the same controlled lowercase DNS host (maximum 63 ASCII bytes) for Android's
`-PclipLinkHost`, both targets' `CLIPDROP_LINK_HOST` Xcode setting, the HTTPS site, and the
advanced App Clip experience `https://<host>/s`. The clip's custom `ClipDropLinkHost`
plist value is validation configuration, not an OS URL-registration key.

Serve `apple-app-site-association` at `/.well-known/apple-app-site-association`
with HTTP 200, `Content-Type: application/json`, a valid public TLS certificate,
and no redirect/authentication/challenge. Replace `<APP_IDENTIFIER_PREFIX>` using
the signed apps' application-identifier prefix and confirm both actual bundle IDs.
The template copies O+Connect's shape: `applinks.apps` is empty, the parent detail
uses one `appID` and `paths: ["*"]`, and `appclips.apps` contains the clip identity.
The same domain is claimed by the installed full app and the App Clip. Do not deploy
placeholder identities. Preserve other deployed AASA services/apps when merging.

Serve the same `s.html` bytes at exactly `/s` for every query without redirecting
or reflecting credentials. Replace `<PARENT_APP_STORE_NUMERIC_ID>` and
`<CLIP_BUNDLE_ID>` in the banner metadata. Configure these HTTP response headers:

```text
Cache-Control: no-store
Referrer-Policy: no-referrer
X-Robots-Tag: noindex
```

Omit queries from access logs. Do not add analytics, external assets or preview
requests carrying the URL. Keep queries in the browser page URL; never put them
in `app-argument`. Permit Apple's AASA-Bot/CFNetwork clients and validate Apple's
domain/CDN status in App Store Connect as well as a direct GET. Configure a default
experience and one advanced `/s` prefix, with no session parameters in registration.

The parent claims `applinks:$(CLIPDROP_LINK_HOST)` and the clip keeps its existing
`appclips:$(CLIPDROP_LINK_HOST)` entitlement. As with O+Connect, the NFC tag carries
one URL on that domain: iOS opens the installed full app, otherwise the App Clip.
The parent handles browsing-web activities with the existing Invocation parser and
the same send/receive routing as Scan QR. This is the single exception authorized
by TAP_OPENS_FULL_APP_SPEC.md; no custom URL scheme or additional opening mechanism.
