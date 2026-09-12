#!/usr/bin/env bash
# configure.sh — one-pass placeholder substitution for the ClipDrop iOS project.
#
# WHAT: replaces every TEAMID / com.example.clipdrop / example.com / example.invalid placeholder
#       across Apple project/signing/AASA files plus the shared store and Android invocation host
#       inventoried in docs/PLACEHOLDERS.md, in a single atomic pass, then verifies none are left.
# WHY:  the values are spread over project.yml, two entitlement files, the AASA, and build-on-mac.sh;
#       substituting them by hand is how a mismatched bundle id gets shipped to a device test.
#
# Usage:
#   ./configure.sh <TEAM_ID> <BUNDLE_ROOT> <DOMAIN>
#
#   TEAM_ID      required. 10-char Apple Developer team id (developer.apple.com ▸ Membership).
#   BUNDLE_ROOT  required. The clip becomes <root>.Clip, the app
#                group becomes group.<root>.
#   DOMAIN       required production associated-domain/AASA host, also used by Android's NDEF URL.
#
# Idempotent-ish: it edits the known placeholder literals, so running it twice is a no-op the
# second time (it will report that nothing matched and exit 2 rather than corrupting anything).
set -euo pipefail

TEAM_ID="${1:-}"
BUNDLE_ROOT="${2:-}"
DOMAIN="${3:-}"

if [[ -z "$TEAM_ID" || -z "$BUNDLE_ROOT" || -z "$DOMAIN" ]]; then
  echo "usage: ./configure.sh <TEAM_ID> <BUNDLE_ROOT> <DOMAIN>" >&2
  echo "  find TEAM_ID at developer.apple.com/account ▸ Membership" >&2
  exit 1
fi
if [[ ! "$BUNDLE_ROOT" =~ ^[A-Za-z0-9.-]+$ || ! "$DOMAIN" =~ ^[A-Za-z0-9.-]+$ ]]; then
  echo "bundle root and domain may contain only letters, digits, dots, and hyphens" >&2
  exit 1
fi
if [[ ! "$TEAM_ID" =~ ^[A-Z0-9]{10}$ ]]; then
  echo "warning: '$TEAM_ID' is not the usual 10-char uppercase alphanumeric team id" >&2
fi

cd "$(dirname "$0")/.."          # repo root — paths below are repo-relative
FILES=(
  ios/project.yml
  ios/AppClip/AppClip.entitlements
  ios/Parent/Parent.entitlements
  ios/SharedCore/AppGroupStore.swift
  ios/build-on-mac.sh
  android/src/main/java/com/clipdrop/host/InvocationUrl.kt
  aasa/apple-app-site-association
)

for f in "${FILES[@]}"; do
  [[ -f "$f" ]] || { echo "missing file: $f" >&2; exit 1; }
done

BEFORE="$(cksum "${FILES[@]}")"

# Order matters only in that the bundle root is replaced before the domain; the two literals do
# not overlap ('com.example.clipdrop' contains 'example.cl', never 'example.com'), so either
# order is safe — this order is the documented one.
for f in "${FILES[@]}"; do
  sed -i.bak \
    -e "s#com\.example\.clipdrop#${BUNDLE_ROOT}#g" \
    -e "s#TEAMID#${TEAM_ID}#g" \
    -e "s#example\.com#${DOMAIN}#g" \
    -e "s#example\.invalid#${DOMAIN}#g" \
    "$f"
  rm -f "$f.bak"
done

# Read the result back — the substitution is not "done" until nothing stale remains.
if grep -nHE 'TEAMID|com\.example\.clipdrop|example\.com|example\.invalid' "${FILES[@]}"; then
  echo "FAILED: placeholders survived the substitution (above)" >&2
  exit 1
fi

if [[ "$BEFORE" == "$(cksum "${FILES[@]}")" ]]; then
  echo "already configured with these values — nothing changed." >&2
  exit 2
fi

echo "configured:"
echo "  team id     : $TEAM_ID"
echo "  parent app  : $BUNDLE_ROOT"
echo "  app clip    : ${BUNDLE_ROOT}.Clip"
echo "  app group   : group.${BUNDLE_ROOT}"
echo "  domain      : $DOMAIN"
echo
echo "Register this on the iPhone — Settings > Developer > Local Experiences:"
echo "  URL prefix  : https://${DOMAIN}/s"
echo "  Bundle ID   : ${BUNDLE_ROOT}.Clip"
echo
echo "Write this to an NTAG215/216 as a single NDEF URI record (NFC Tools > Write > URL):"
echo "  https://${DOMAIN}/s?ssid=<SSID>&pass=<PASS>&host=<GATEWAY_IP>&port=9999&code=428913&name=Pixel"
echo
echo "Next: ./build-on-mac.sh   then open ClipDrop.xcodeproj and Cmd-R the ClipDropClip scheme."
