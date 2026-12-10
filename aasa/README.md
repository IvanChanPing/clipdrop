# App Clip website resources

These are deployment templates. No production host or signed Apple identity has been selected.

Use the same controlled lowercase DNS host (maximum 63 ASCII bytes) for Android's
`-PclipLinkHost`, the clip's `CLIPDROP_LINK_HOST` Xcode setting, the HTTPS site, and the
advanced App Clip experience `https://<host>/s`. The clip's custom `ClipDropLinkHost`
plist value is validation configuration, not an OS URL-registration key.

Serve `apple-app-site-association` at `/.well-known/apple-app-site-association`
with HTTP 200, `Content-Type: application/json`, a valid public TLS certificate,
and no redirect/authentication/challenge. Replace `<APP_IDENTIFIER_PREFIX>` using
the signed clip's application-identifier prefix and confirm the actual clip bundle ID.
Preserve other deployed AASA services/apps when merging. The pre-existing parent
`applinks` template is retained, as the design requires; do not deploy its placeholder
identity or add parent web handling. This change does not add a parent association.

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

The current task explicitly forbids editing the Parent target. Apple's documented
custom-website setup also requests an `appclips:` entitlement on that target; this
is therefore an outstanding signing/deployment requirement, not a change made here.
Apple also documents that an installed parent replaces the clip for invocations.
No web address can override that OS rule. The intended clip launch acceptance case
has no parent installed; the full app's icon-only typed/QR entry stays separate.
