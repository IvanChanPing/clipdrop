# ClipDrop — placeholder inventory (pre-substitution)

Grep-generated 2026-08-02 (`grep -rn 'TEAMID|com.example.clipdrop|example.com|group.com.example.clipdrop' ios aasa`).
Every value below must be replaced in ONE pass (checklist item 12 / IOS_IMPL_PLAN item 12's
`ios/configure.sh`) once the user supplies: **Team ID**, **bundle-id root**, **domain**.
Until then these placeholders are intentional; CI builds fine with them (signing is off).

## Team ID
| file:line | placeholder |
|---|---|
| `ios/project.yml:11` | `DEVELOPMENT_TEAM: TEAMID` |
| `aasa/apple-app-site-association:4` | `TEAMID.com.example.clipdrop` (parent appID) |
| `aasa/apple-app-site-association:8` | `TEAMID.com.example.clipdrop.Clip` (clip appID) |

## Bundle ids (`com.example.clipdrop` root)
| file:line | placeholder |
|---|---|
| `ios/project.yml:6` | `bundleIdPrefix: com.example.clipdrop` |
| `ios/project.yml:24` | `PRODUCT_BUNDLE_IDENTIFIER: com.example.clipdrop` (parent app) |
| `ios/project.yml:39` | `PRODUCT_BUNDLE_IDENTIFIER: com.example.clipdrop.Clip` (App Clip) |
| `ios/project.yml:51` | `PRODUCT_BUNDLE_IDENTIFIER: com.example.clipdrop.Spike` (spike) |
| `ios/AppClip/AppClip.entitlements:8` | `$(AppIdentifierPrefix)com.example.clipdrop` (parent-application-identifiers) |
| `ios/build-on-mac.sh:23` | `Bundle ID: com.example.clipdrop.Clip` (Local Experience) |

## Domain (`example.com`)
| file:line | placeholder |
|---|---|
| `ios/AppClip/AppClip.entitlements:17` | `appclips:example.com` (clip associated domain) |
| `ios/Parent/Parent.entitlements:8` | `applinks:example.com` (parent associated domain) |
| `ios/build-on-mac.sh:22` | `URL prefix: https://example.com/s` (Local Experience) |
| `ios/build-on-mac.sh:24` | QR URL `https://example.com/s?ssid=..…` |

## App group (`group.com.example.clipdrop`)
| file:line | placeholder |
|---|---|
| `ios/AppClip/AppClip.entitlements:23` | `group.com.example.clipdrop` |
| `ios/Parent/Parent.entitlements:14` | `group.com.example.clipdrop` |

Notes:
- `ios/Parent/*` rows are NEW placeholders introduced by the parent-app target (NEXT_STEPS item 10)
  — they were not in the original NEXT_STEPS item-11 list, which predates the Parent folder.
- `aasa/apple-app-site-association` appIDs are `TEAMID.bundleid` (prefix = team id for normal accounts).
- The `appclips:` entitlement format takes a bare domain (no `https://`).
