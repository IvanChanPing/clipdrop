#!/bin/bash
# Builds tools/simpeer/simpeer.jar = SimPeerHarness + the REAL ClipDrop Android protocol sources (JVM-only files).
# Needs: kotlinc (2.x) on PATH or $KOTLINC, and org.json json-20240303.jar (same version the app's JVM tests use).
# Usage: tools/simpeer/build.sh <json.jar> [out.jar]
set -euo pipefail
cd "$(dirname "$0")/../.."
JSON=$1; OUT=${2:-tools/simpeer/simpeer.jar}
SRC=android/src/main/java/com/clipdrop
FILES=$(ls $SRC/proto/*.kt | grep -v MediaStoreSink.kt)   # MediaStoreSink is the only android.* file
rm -f "$OUT"   # a failed compile must not leave an old jar behind
LOG=$(mktemp)
if ! "${KOTLINC:-kotlinc}" -cp "$JSON" -include-runtime -d "$OUT" $FILES $SRC/host/InvocationUrl.kt \
  $SRC/host/ReverseBootstrapServer.kt tools/simpeer/SimPeerHarness.kt > "$LOG" 2>&1; then
  cat "$LOG"; echo "kotlinc FAILED"; exit 1
fi
grep -v "^warning" "$LOG" || true
[ -s "$OUT" ] || { echo "no jar produced"; exit 1; }
echo "built $OUT"
