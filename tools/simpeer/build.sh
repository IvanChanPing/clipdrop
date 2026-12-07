#!/bin/bash
# Builds tools/simpeer/simpeer.jar = SimPeerHarness + the REAL ClipDrop Android protocol sources (JVM-only files).
# Needs: kotlinc (2.x) on PATH or $KOTLINC, and org.json json-20240303.jar (same version the app's JVM tests use).
# Usage: tools/simpeer/build.sh <json.jar> [out.jar]
set -euo pipefail
cd "$(dirname "$0")/../.."
JSON=$1; OUT=${2:-tools/simpeer/simpeer.jar}
SRC=android/src/main/java/com/clipdrop
FILES=$(ls $SRC/proto/*.kt | grep -v MediaStoreSink.kt)   # MediaStoreSink is the only android.* file
"${KOTLINC:-kotlinc}" -cp "$JSON" -include-runtime -d "$OUT" $FILES $SRC/host/InvocationUrl.kt \
  $SRC/host/ReverseBootstrapServer.kt tools/simpeer/SimPeerHarness.kt 2>&1 | grep -v "^warning" || true
[ -s "$OUT" ] && echo "built $OUT"
